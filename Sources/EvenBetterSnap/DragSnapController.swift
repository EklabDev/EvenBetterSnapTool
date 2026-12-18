import AppKit
import os
import SnapCore

/// Watches mouse drags system-wide. When the user drags a window to a screen edge
/// or corner, shows a preview and snaps on release. Dragging to the top centre
/// opens the layout island (the same default layouts on every display);
/// the picked layout is saved per display and shown as a full-screen grid next time.
final class DragSnapController {
    static let shared = DragSnapController()

    private struct Drag {
        let window: AXWindow
        let startFrame: CGRect
        var isWindowMove: Bool?
        var samples = 0
    }

    private var monitors: [Any] = []
    private var drag: Drag?
    private var target: (frame: CGRect, screen: NSScreen)?
    private let preview = SnapPreviewPanel()
    private let picker = LayoutPickerPanel()
    private let grid = GridOverlayPanel()
    private let clearIsland = ClearLayoutIslandPanel()
    private var flowScreen: NSScreen?
    private var pickerDwell = HoverDwell(duration: DwellTimes.pickLayout)
    private var clearDwell = HoverDwell(duration: DwellTimes.clearLayout)
    private var pickerBlockedID: String?
    private var clearBlocked = false
    private var ticker: Timer?

    func start() {
        guard monitors.isEmpty else { return }
        if DragLog.enabled { DragLog.logScreens("start") }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in self?.mouseDown() }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in self?.mouseDragged() }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in self?.mouseUp() }) { monitors.append(m) }
    }

    private func mouseDown() {
        drag = nil
        if SnapAssistController.shared.isShown { return }
        guard Settings.shared.dragSnapping else { return }
        let p = ScreenSpace.mouse
        guard let w = AXWindow.at(p) else {
            if DragLog.enabled { DragLog.write("mouseDown at \(p) ignored: no window under cursor (AX)") }
            return
        }
        guard w.isStandardWindow, let f = w.frame else {
            if DragLog.enabled { DragLog.write("mouseDown at \(p) ignored: \(w) is not a standard window or has no frame") }
            return
        }
        // Only consider presses in the title-bar area; that's where window drags start.
        guard p.y - f.minY <= 64 else {
            if DragLog.enabled { DragLog.write("mouseDown at \(p) ignored: \(Int(p.y - f.minY)) pt below the top of \(w) \(f)") }
            return
        }
        drag = Drag(window: w, startFrame: f)
        if DragLog.enabled { DragLog.logScreens("mouseDown at \(p) on window frame \(f)") }
    }

    private func mouseDragged() {
        guard var d = drag else { return }
        if d.isWindowMove == nil {
            d.samples += 1
            if let f = d.window.frame {
                if abs(f.width - d.startFrame.width) > 1 || abs(f.height - d.startFrame.height) > 1 {
                    d.isWindowMove = false // resizing, not moving
                } else if abs(f.minX - d.startFrame.minX) > 2 || abs(f.minY - d.startFrame.minY) > 2 {
                    d.isWindowMove = true
                    DividerHandleController.shared.hiddenForDrag = true
                    DividerHandleController.shared.hideAll()
                }
            }
            if d.samples > 30, d.isWindowMove == nil { d.isWindowMove = false }
            drag = d
        }
        guard d.isWindowMove == true else { return }
        updateTarget()
    }

    private func updateTarget() {
        let p = ScreenSpace.mouse
        guard let screen = NSScreen.at(p) else { return }
        let gap = Settings.shared.gap
        if DragLog.enabled {
            let trigger = DragSnapResolver.layoutPickerTrigger(screen: screen.ssFrame, visible: screen.ssVisibleFrame)
            DragLog.write("drag cursor=\(p) screen=\(screen.localizedName) id=\(screen.displayID) inTrigger=\(trigger.contains(p)) island=\(picker.isShown) grid=\(grid.isShown) window=\(drag?.window.frame.map { "\($0)" } ?? "?")")
        }

        if Settings.shared.layoutPicker, updateLayoutFlow(p, screen: screen, gap: gap) {
            updateTicker()
            return
        }
        updateTicker()

        // Edges and corners.
        if let region = DragSnapResolver.region(cursor: p, screen: screen.ssFrame),
           let unit = DragSnapResolver.unitRect(for: region, orientation: screen.orientation) {
            setTarget(unit.frame(in: screen.ssVisibleFrame, gap: gap), screen)
        } else {
            clearTarget()
        }
    }

    // MARK: Layout island → saved grid overlay

    /// Drives the top-of-screen flow. Returns true when it owns the cursor (edge and
    /// corner snapping are skipped).
    ///
    /// State A (no saved layout): the layout island appears at the top centre; hover a
    /// thumbnail for 0.6 s to save that layout for this display and go to state B.
    /// State B (saved layout): the grid overlay covers the display for the rest of the
    /// drag and the zone under the cursor is the drop target. A "Clear layout" island
    /// sits at the top centre; hover it for 1 s to forget the layout and go back to A.
    private func updateLayoutFlow(_ p: CGPoint, screen: NSScreen, gap: CGFloat) -> Bool {
        // Moved to another display: drop the old display's island/overlay.
        if let s = flowScreen, s != screen { hideLayoutFlow() }
        let now = ProcessInfo.processInfo.systemUptime
        let trigger = DragSnapResolver.layoutPickerTrigger(screen: screen.ssFrame, visible: screen.ssVisibleFrame)

        // State B: overlay is up and stays up until mouse up.
        if grid.isShown, let layout = grid.layout {
            let onClear = clearIsland.hitArea.contains(p)
            if !onClear { clearBlocked = false }
            let dwell = clearDwell.update(target: onClear && !clearBlocked ? "clear" : nil, now: now)
            clearIsland.setProgress(clearDwell.target == nil ? nil : dwell.progress)
            if dwell.fired {
                SavedLayouts.clear(screen)
                grid.hide()
                clearIsland.hide()
                clearDwell.reset()
                clearTarget()
                showPicker(on: screen, at: p)
                return true
            }
            if onClear {
                grid.clearHighlight()
                clearTarget()
            } else if let i = grid.zoneIndex(at: p) {
                setTarget(layout.zones[i].frame(in: screen.ssVisibleFrame, gap: gap), screen)
            } else {
                clearTarget()
            }
            return true
        }

        // State A: island is up while the cursor stays near it.
        if picker.isShown {
            if picker.hitArea.contains(p) || trigger.contains(p) {
                clearTarget()
                var hovered = picker.layout(at: p)
                if hovered?.id != pickerBlockedID { pickerBlockedID = nil }
                if hovered?.id == pickerBlockedID { hovered = nil }
                let dwell = pickerDwell.update(target: hovered?.id, now: now)
                picker.setDwell(hovered?.id, progress: dwell.progress)
                if dwell.fired, let layout = hovered {
                    SavedLayouts.save(layout, for: screen)
                    picker.hide()
                    pickerDwell.reset()
                    showGrid(layout, on: screen, at: p, gap: gap)
                    _ = grid.zoneIndex(at: p)
                }
                return true
            }
            picker.hide()
            pickerDwell.reset()
            flowScreen = nil
        }

        // Entering the top-centre trigger. With a saved layout, getting near it is enough.
        let saved = SavedLayouts.layout(for: screen)
        let nearIsland = saved != nil
            && DragSnapResolver.layoutGridProximity(screen: screen.ssFrame, visible: screen.ssVisibleFrame).contains(p)
        if trigger.contains(p) || nearIsland {
            if let saved {
                showGrid(saved, on: screen, at: p, gap: gap)
                if let i = grid.zoneIndex(at: p) {
                    setTarget(saved.zones[i].frame(in: screen.ssVisibleFrame, gap: gap), screen)
                }
            } else {
                clearTarget()
                showPicker(on: screen, at: p)
            }
            return true
        }
        return false
    }

    private func showPicker(on screen: NSScreen, at p: CGPoint) {
        flowScreen = screen
        pickerDwell.reset()
        picker.show(on: screen)
        // Don't start a dwell on whatever thumbnail happens to be under the cursor
        // when the island appears (e.g. right after clearing); the user must move onto it.
        pickerBlockedID = picker.layout(at: p)?.id
    }

    private func showGrid(_ layout: SnapLayout, on screen: NSScreen, at p: CGPoint, gap: CGFloat) {
        flowScreen = screen
        clearDwell.reset()
        grid.show(layout, on: screen, gap: gap, occupants: occupants(of: layout, on: screen, gap: gap))
        clearIsland.show(on: screen, layoutName: layout.name)
        // Same idea: if the clear island appears under the cursor, it only arms once the cursor leaves it.
        clearBlocked = clearIsland.hitArea.contains(p)
    }

    /// Labels for zones already holding a snapped window on this display, so the grid
    /// shows which slots are free. The window being dragged doesn't count.
    private func occupants(of layout: SnapLayout, on screen: NSScreen, gap: CGFloat) -> [Int: String] {
        let members = SnapGroupManager.shared.visibleMembers(of: screen.displayID)
            .filter { $0.key != drag?.window }
        let windows = Array(members.keys)
        let frames = windows.map { $0.frame ?? members[$0]! }
        return layout.occupiedZones(by: frames, in: screen.ssVisibleFrame, gap: gap).mapValues { i in
            let w = windows[i]
            let app = NSRunningApplication(processIdentifier: w.pid)?.localizedName ?? "Window"
            return app
        }
    }

    private func hideLayoutFlow() {
        picker.hide()
        grid.hide()
        clearIsland.hide()
        pickerDwell.reset()
        clearDwell.reset()
        pickerBlockedID = nil
        clearBlocked = false
        flowScreen = nil
        stopTicker()
    }

    /// Dwells must progress while the mouse is still, when no drag events arrive.
    private func updateTicker() {
        let needed = picker.isShown || clearIsland.isShown
        if needed, ticker == nil {
            let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                guard let self, self.drag?.isWindowMove == true else { self?.stopTicker(); return }
                self.updateTarget()
            }
            RunLoop.main.add(t, forMode: .common)
            ticker = t
        } else if !needed {
            stopTicker()
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func setTarget(_ frame: CGRect, _ screen: NSScreen) {
        target = (frame, screen)
        preview.show(frame)
    }

    private func clearTarget() {
        target = nil
        preview.hide()
    }

    private func mouseUp() {
        defer {
            drag = nil
            target = nil
            preview.hide()
            hideLayoutFlow()
            DividerHandleController.shared.hiddenForDrag = false
        }
        guard let d = drag, d.isWindowMove == true, let t = target else { return }
        let window = d.window
        let isMaximize = t.frame == UnitRect.full.frame(in: t.screen.ssVisibleFrame, gap: Settings.shared.gap)
        // Dropped into a zone of the grid overlay: Snap Assist may offer windows for the rest.
        let gridLayout = grid.isShown ? grid.layout : nil
        // Let the system finish its own drag before we move the window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            Snapper.snap(window, to: t.frame, on: t.screen, joinGroup: !isMaximize)
            if let gridLayout {
                // Give the window server a moment to report the new frame.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    SnapAssistController.shared.offer(layout: gridLayout, screen: t.screen, after: window)
                }
            }
        }
    }
}

/// Diagnostic logging for window drags, off by default. Turn on with
///   defaults write app.evenbettersnap.EvenBetterSnap debugLogging -bool YES
/// and read with
///   log show --last 5m --predicate 'subsystem == "app.evenbettersnap"' --info
enum DragLog {
    private static let logger = Logger(subsystem: "app.evenbettersnap", category: "drag")
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "debugLogging") }
    static func logScreens(_ context: String) {
        write(context)
        for s in NSScreen.screens {
            write("screen \(s.localizedName) id=\(s.displayID) cocoa=\(s.frame) ssFrame=\(s.ssFrame) ssVisible=\(s.ssVisibleFrame) trigger=\(DragSnapResolver.layoutPickerTrigger(screen: s.ssFrame, visible: s.ssVisibleFrame))")
        }
    }

    static func write(_ message: String) {
        logger.notice("\(message, privacy: .public)")
    }
}
