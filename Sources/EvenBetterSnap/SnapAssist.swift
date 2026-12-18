import AppKit
import SnapCore
import SwiftUI

/// Windows-style Snap Assist: after a window is dropped into a zone of a grid layout,
/// the layout's empty zones on that display (and desktop) each offer the other open
/// windows. Click one to snap it there; carry on until every zone is filled, or press
/// Esc / Skip / click outside to stop. Uses app icons, names and window titles only,
/// so no Screen Recording permission is needed.
final class SnapAssistController {
    static let shared = SnapAssistController()

    private var panel: SnapAssistPanel?
    private var model: SnapAssistModel?
    private var outsideClickMonitor: Any?
    private var returnFocusTo: AXWindow?

    var isShown: Bool { panel?.isVisible == true }

    /// Called after `snapped` was dropped into a zone of `layout` on `screen`.
    func offer(layout: SnapLayout, screen: NSScreen, after snapped: AXWindow) {
        guard Settings.shared.snapAssist else { return }
        close(refocus: false)
        let gap = Settings.shared.gap
        let area = screen.ssVisibleFrame
        let list = WindowList.onScreen()
        let members = SnapGroupManager.shared.visibleMembers(of: screen.displayID, list: list)
        let occupied = layout.occupiedZones(by: Array(members.values), in: area, gap: gap)
        let empty = layout.zones.indices.filter { occupied[$0] == nil }
        guard !empty.isEmpty else { return }

        let entries = Self.candidates(list: list, excluding: Set(members.keys).union([snapped]), screen: screen)
        guard !entries.isEmpty else {
            if DragLog.enabled { DragLog.write("snap assist: \(empty.count) empty zone(s) but no other windows to offer") }
            return
        }

        let model = SnapAssistModel(
            zones: empty.map { i in
                SnapAssistModel.Zone(index: i, frame: layout.zones[i].frame(in: area, gap: gap))
            },
            area: area, entries: entries)
        model.onPick = { [weak self] entry, zone in self?.pick(entry, into: zone, screen: screen) }
        model.onClose = { [weak self] in self?.close(refocus: true) }

        let panel = SnapAssistPanel(contentRect: ScreenSpace.toCocoa(area))
        panel.onCancel = { [weak self] in self?.close(refocus: true) }
        panel.contentView = NSHostingView(rootView: SnapAssistView(model: model))
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()

        self.panel = panel
        self.model = model
        returnFocusTo = snapped
        // Clicking anywhere outside the assist (another display, the menu bar) dismisses it.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.close(refocus: false)
        }
        if DragLog.enabled { DragLog.write("snap assist: offering \(entries.count) window(s) for zones \(empty.map { $0 + 1 })") }
    }

    /// Other windows on the current desktops that could fill a zone, this display's first.
    private static func candidates(list: [OnScreenWindow], excluding: Set<AXWindow>, screen: NSScreen) -> [SnapAssistModel.Entry] {
        let raw = WindowMatching.assistCandidates(list, ownPID: getpid(), excluding: [])
        var seen = Set<AXWindow>()
        var entries: [SnapAssistModel.Entry] = []
        for c in raw {
            guard let ax = WindowList.axWindow(for: c), ax.isStandardWindow,
                  !excluding.contains(ax), !seen.contains(ax) else { continue }
            seen.insert(ax)
            let app = NSRunningApplication(processIdentifier: c.pid)
            let title = ax.title.flatMap { $0.isEmpty ? nil : $0 } ?? ""
            entries.append(.init(windowID: c.windowID, window: ax,
                                 appName: app?.localizedName ?? c.ownerName,
                                 title: title,
                                 icon: app?.icon ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil) ?? NSImage(),
                                 onThisScreen: screen.ssFrame.intersects(c.bounds)))
        }
        // Stable order: windows on this display first, then by app name.
        return entries.sorted { ($0.onThisScreen ? 0 : 1, $0.appName) < ($1.onThisScreen ? 0 : 1, $1.appName) }
    }

    private func pick(_ entry: SnapAssistModel.Entry, into zone: SnapAssistModel.Zone, screen: NSScreen) {
        Snapper.snap(entry.window, to: zone.frame, on: screen)
        returnFocusTo = entry.window
        guard let model else { return }
        model.zones.removeAll { $0.index == zone.index }
        model.entries.removeAll { $0.window == entry.window }
        if model.zones.isEmpty || model.entries.isEmpty { close(refocus: true) }
    }

    func close(refocus: Bool) {
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m) }
        outsideClickMonitor = nil
        panel?.orderOut(nil)
        panel = nil
        model = nil
        if refocus { returnFocusTo?.raise() }
        returnFocusTo = nil
    }
}

/// Click-accepting, non-activating overlay that can become key (for Esc) without
/// pulling focus away from the app the user is working in.
final class SnapAssistPanel: NSPanel {
    var onCancel: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() } else { super.keyDown(with: event) } // 53 = Esc
    }
}

final class SnapAssistModel: ObservableObject {
    struct Zone: Identifiable, Equatable {
        let index: Int
        let frame: CGRect // screen space
        var id: Int { index }
    }

    struct Entry: Identifiable {
        let windowID: UInt32
        let window: AXWindow
        let appName: String
        let title: String
        let icon: NSImage
        let onThisScreen: Bool
        var id: UInt32 { windowID }
    }

    @Published var zones: [Zone]
    @Published var entries: [Entry]
    @Published var hoveredZone: Int?
    let area: CGRect
    var onPick: ((Entry, Zone) -> Void)?
    var onClose: (() -> Void)?

    init(zones: [Zone], area: CGRect, entries: [Entry]) {
        self.zones = zones; self.area = area; self.entries = entries
    }
}

struct SnapAssistView: View {
    @ObservedObject var model: SnapAssistModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Dim backdrop; clicking it closes the assist.
            Color.black.opacity(0.28)
                .contentShape(Rectangle())
                .onTapGesture { model.onClose?() }

            ForEach(model.zones) { zone in
                zoneView(zone)
                    .frame(width: zone.frame.width - 16, height: zone.frame.height - 16)
                    .position(x: zone.frame.midX - model.area.minX, y: zone.frame.midY - model.area.minY)
            }

            HStack(spacing: 12) {
                Image(systemName: "square.grid.2x2")
                Text("Snap Assist: pick a window for each empty slot").font(.headline)
                Button("Skip") { model.onClose?() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .position(x: model.area.width / 2, y: 34)
        }
        .frame(width: model.area.width, height: model.area.height)
    }

    private func zoneView(_ zone: SnapAssistModel.Zone) -> some View {
        let hot = model.hoveredZone == zone.index
        return VStack(alignment: .leading, spacing: 8) {
            Text("Slot \(zone.index + 1)").font(.title3.bold()).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(model.entries) { entry in
                        Button { model.onPick?(entry, zone) } label: {
                            HStack(spacing: 10) {
                                Image(nsImage: entry.icon).resizable().frame(width: 28, height: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.appName).font(.body.weight(.semibold)).lineLimit(1)
                                    if !entry.title.isEmpty {
                                        Text(entry.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(AssistRowStyle())
                        .onHover { inside in
                            if inside { model.hoveredZone = zone.index }
                            else if model.hoveredZone == zone.index { model.hoveredZone = nil }
                        }
                    }
                }
            }
        }
        .padding(14)
        // Slots along the top edge leave room for the Snap Assist header capsule.
        .padding(.top, zone.frame.minY - model.area.minY < 60 ? 48 : 0)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .strokeBorder(Color.accentColor.opacity(hot ? 1 : 0.5), lineWidth: hot ? 3 : 1.5))
        .shadow(color: .black.opacity(hot ? 0.35 : 0.2), radius: hot ? 14 : 8)
        .animation(.easeOut(duration: 0.12), value: hot)
    }
}

private struct AssistRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        AssistRow(configuration: configuration)
    }

    private struct AssistRow: View {
        let configuration: ButtonStyle.Configuration
        @State private var hovering = false
        var body: some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor.opacity(configuration.isPressed ? 0.35 : hovering ? 0.18 : 0)))
                .onHover { hovering = $0 }
        }
    }
}

#if DEBUG
/// Renders Snap Assist with sample windows to a PNG (debug builds only).
enum SnapAssistSnapshot {
    static func render(to path: String) {
        let area = CGRect(x: 0, y: 0, width: 1512, height: 949)
        let quad = LayoutCatalog.layout(id: "quad", for: .landscape)!
        let dummy = AXWindow(element: AXUIElementCreateApplication(getpid()), pid: getpid())
        func icon(_ app: String) -> NSImage { NSWorkspace.shared.icon(forFile: app) }
        let entries: [SnapAssistModel.Entry] = [
            .init(windowID: 1, window: dummy, appName: "Safari", title: "Apple Developer Documentation",
                  icon: icon("/Applications/Safari.app"), onThisScreen: true),
            .init(windowID: 2, window: dummy, appName: "Terminal", title: "zsh — 120×40",
                  icon: icon("/System/Applications/Utilities/Terminal.app"), onThisScreen: true),
            .init(windowID: 3, window: dummy, appName: "Notes", title: "Release checklist",
                  icon: icon("/System/Applications/Notes.app"), onThisScreen: false),
            .init(windowID: 4, window: dummy, appName: "Finder", title: "EvenBetterSnapTool",
                  icon: icon("/System/Library/CoreServices/Finder.app"), onThisScreen: false),
        ]
        let model = SnapAssistModel(zones: [1, 2, 3].map { .init(index: $0, frame: quad.zones[$0].frame(in: area)) },
                                    area: area, entries: entries)
        model.hoveredZone = 1
        let view = NSHostingView(rootView: SnapAssistView(model: model))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: area.size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(calibratedRed: 0.35, green: 0.45, blue: 0.6, alpha: 1) // stands in for the desktop
        window.contentView = view
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        guard let content = window.contentView?.superview ?? window.contentView,
              let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
        content.cacheDisplay(in: content.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
