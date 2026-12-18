import AppKit
import SnapCore

/// Watches mouse drags system-wide. When the user drags a window to a screen edge
/// or corner, shows a preview and snaps on release. Dragging to the top centre
/// opens the layout picker (rows for portrait displays, columns/grids for landscape).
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

    func start() {
        guard monitors.isEmpty else { return }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in self?.mouseDown() }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in self?.mouseDragged() }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in self?.mouseUp() }) { monitors.append(m) }
    }

    private func mouseDown() {
        drag = nil
        guard Settings.shared.dragSnapping else { return }
        let p = ScreenSpace.mouse
        guard let w = AXWindow.at(p), w.isStandardWindow, let f = w.frame else { return }
        // Only consider presses in the title-bar area; that's where window drags start.
        guard p.y - f.minY <= 64 else { return }
        drag = Drag(window: w, startFrame: f)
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

        // Layout picker at the top centre of the display.
        if Settings.shared.layoutPicker {
            let trigger = DragSnapResolver.layoutPickerTrigger(screen: screen.ssFrame)
            if picker.isShown && picker.targetScreen == screen && picker.hitArea.contains(p) || trigger.contains(p) {
                picker.show(on: screen)
                if let hit = picker.zone(at: p) {
                    let frame = hit.0.zones[hit.1].frame(in: screen.ssVisibleFrame, gap: gap)
                    setTarget(frame, screen)
                } else {
                    clearTarget()
                }
                return
            } else if picker.isShown {
                picker.hide()
            }
        }

        // Edges and corners.
        if let region = DragSnapResolver.region(cursor: p, screen: screen.ssFrame),
           let unit = DragSnapResolver.unitRect(for: region, orientation: screen.orientation) {
            setTarget(unit.frame(in: screen.ssVisibleFrame, gap: gap), screen)
        } else {
            clearTarget()
        }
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
            picker.hide()
            DividerHandleController.shared.hiddenForDrag = false
        }
        guard let d = drag, d.isWindowMove == true, let t = target else { return }
        let window = d.window
        let isMaximize = t.frame == UnitRect.full.frame(in: t.screen.ssVisibleFrame, gap: Settings.shared.gap)
        // Let the system finish its own drag before we move the window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            Snapper.snap(window, to: t.frame, on: t.screen, joinGroup: !isMaximize)
        }
    }
}
