import AppKit
import ServiceManagement
import SnapCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?
    private var started = false
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // Debug builds only: `EvenBetterSnap --snapshot-layout-editor out.png [portrait|overlap]`
        // renders the editor with sample layouts to a PNG and quits. Used to check the UI
        // without driving the real screen.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot-layout-editor"), i + 1 < args.count {
            LayoutEditorSnapshot.render(to: args[i + 1], portrait: args.contains("portrait"), overlap: args.contains("overlap"))
            exit(0)
        }
        if let i = args.firstIndex(of: "--snapshot-snap-assist"), i + 1 < args.count {
            SnapAssistSnapshot.render(to: args[i + 1])
            exit(0)
        }
        #endif
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "EvenBetterSnap")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        Shortcut.registerAll()

        if Accessibility.requestIfNeeded() {
            startServices()
        } else {
            // Wait until the user grants Accessibility in System Settings.
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                if Accessibility.isTrusted { self?.startServices() }
            }
        }
    }

    private func startServices() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        guard !started else { return }
        started = true
        DragSnapController.shared.start()
        DividerHandleController.shared.start()
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let settings = Settings.shared

        if !Accessibility.isTrusted {
            menu.addItem(item("⚠️ Grant Accessibility Access…", #selector(openAccessibility)))
            menu.addItem(.separator())
        }

        let snapMenu = NSMenu()
        let groups: [[SnapAction]] = [
            [.leftHalf, .rightHalf, .topHalf, .bottomHalf],
            [.topLeft, .topRight, .bottomLeft, .bottomRight],
            [.firstThird, .middleThird, .lastThird, .firstTwoThirds, .lastTwoThirds],
            [.row1of4, .row2of4, .row3of4, .row4of4],
            [.maximize, .center, .restore, .nextDisplay],
            [.growFocused, .shrinkFocused],
        ]
        for (i, group) in groups.enumerated() {
            if i > 0 { snapMenu.addItem(.separator()) }
            for action in group {
                let title = [action.title, Shortcut.display(for: action)].compactMap { $0 }.joined(separator: "    ")
                let it = item(title, #selector(runAction(_:)))
                it.representedObject = action.rawValue
                snapMenu.addItem(it)
            }
        }
        let snapItem = NSMenuItem(title: "Snap Focused Window", action: nil, keyEquivalent: "")
        snapItem.submenu = snapMenu
        menu.addItem(snapItem)
        menu.addItem(.separator())

        menu.addItem(toggle("Drag to Edges to Snap", settings.dragSnapping, #selector(toggleDrag)))
        menu.addItem(toggle("Layout Picker at Top of Screen", settings.layoutPicker, #selector(togglePicker)))
        menu.addItem(savedLayoutsItem())
        menu.addItem(item("Layout Editor…", #selector(showLayoutEditor)))
        menu.addItem(toggle("Snap Assist (offer windows for empty slots)", settings.snapAssist, #selector(toggleSnapAssist)))
        menu.addItem(toggle("Resize Snapped Windows Together", settings.linkedResize, #selector(toggleLinked)))
        menu.addItem(toggle("Show Divider Handles", settings.dividerHandles, #selector(toggleHandles)))
        menu.addItem(toggle("Keyboard Shortcuts", settings.hotkeys, #selector(toggleHotkeys)))

        let gapMenu = NSMenu()
        for g in [0, 4, 8, 12, 16] {
            let it = item(g == 0 ? "None" : "\(g) pt", #selector(setGap(_:)))
            it.tag = g
            it.state = Int(settings.gap) == g ? .on : .off
            gapMenu.addItem(it)
        }
        let gapItem = NSMenuItem(title: "Gap Between Windows", action: nil, keyEquivalent: "")
        gapItem.submenu = gapMenu
        menu.addItem(gapItem)

        menu.addItem(.separator())
        menu.addItem(toggle("Launch at Login", SMAppService.mainApp.status == .enabled, #selector(toggleLogin)))
        menu.addItem(item("Shortcuts & Help…", #selector(showSettings)))
        menu.addItem(.separator())
        menu.addItem(item("Quit EvenBetterSnap", #selector(quit), key: "q"))
    }

    /// "Saved Layouts" submenu: each connected display with its saved layout and a Clear item.
    private func savedLayoutsItem() -> NSMenuItem {
        let sub = NSMenu()
        sub.autoenablesItems = false
        var anySaved = false
        for (i, screen) in NSScreen.screens.enumerated() {
            if i > 0 { sub.addItem(.separator()) }
            let saved = SavedLayouts.layout(for: screen)
            let orientation = screen.orientation == .portrait ? "portrait" : "landscape"
            let label = NSMenuItem(title: "\(screen.localizedName) (\(orientation)): \(saved?.name ?? "None")",
                                   action: nil, keyEquivalent: "")
            label.isEnabled = false
            sub.addItem(label)
            let clear = item("Clear", #selector(clearSavedLayout(_:)))
            clear.indentationLevel = 1
            clear.representedObject = screen.stableID
            clear.isEnabled = saved != nil
            sub.addItem(clear)
            anySaved = anySaved || saved != nil
        }
        sub.addItem(.separator())
        let all = item("Clear All", #selector(clearAllSavedLayouts))
        all.isEnabled = anySaved
        sub.addItem(all)
        let it = NSMenuItem(title: "Saved Layouts", action: nil, keyEquivalent: "")
        it.submenu = sub
        return it
    }

    @objc private func clearSavedLayout(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        SavedLayouts.clear(screenID: id)
    }

    @objc private func clearAllSavedLayouts() { SavedLayouts.clearAll() }

    @objc private func toggleSnapAssist() { Settings.shared.snapAssist.toggle() }
    @objc private func showLayoutEditor() { LayoutEditorWindowController.shared.show() }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    private func toggle(_ title: String, _ on: Bool, _ action: Selector) -> NSMenuItem {
        let it = item(title, action)
        it.state = on ? .on : .off
        return it
    }

    @objc private func runAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let action = SnapAction(rawValue: raw) else { return }
        // Give the menu time to close so the previously focused app is frontmost again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { Snapper.perform(action) }
    }

    @objc private func toggleDrag() { Settings.shared.dragSnapping.toggle() }
    @objc private func togglePicker() { Settings.shared.layoutPicker.toggle() }
    @objc private func toggleLinked() { Settings.shared.linkedResize.toggle() }
    @objc private func toggleHandles() {
        Settings.shared.dividerHandles.toggle()
        DividerHandleController.shared.refresh()
    }
    @objc private func toggleHotkeys() {
        Settings.shared.hotkeys.toggle()
        Shortcut.registerAll()
    }
    @objc private func setGap(_ sender: NSMenuItem) { Settings.shared.gap = CGFloat(sender.tag) }
    @objc private func openAccessibility() {
        Accessibility.requestIfNeeded()
        Accessibility.openSettings()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nMove EvenBetterSnap.app to /Applications and try again."
            alert.runModal()
        }
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.title = "EvenBetterSnap"
            window.contentView = NSHostingView(rootView: HelpView())
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
