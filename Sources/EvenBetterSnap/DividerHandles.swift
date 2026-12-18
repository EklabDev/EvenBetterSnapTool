import AppKit
import SnapCore

/// Shows a small grab handle on the line between snapped windows of the focused
/// window's group. Dragging it resizes every window on both sides at once.
final class DividerHandleController {
    static let shared = DividerHandleController()

    private var panels: [DividerPanel] = []
    private var timer: Timer?
    private(set) var isDragging = false
    var hiddenForDrag = false

    func start() {
        SnapGroupManager.shared.onChange = { [weak self] in self?.refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    func refresh() {
        guard !isDragging else { return }
        guard Settings.shared.dividerHandles, !hiddenForDrag, Accessibility.isTrusted,
              let focused = AXWindow.focused(),
              let display = SnapGroupManager.shared.groupID(of: focused) else {
            hideAll()
            return
        }
        let group = SnapGroupManager.shared.visibleMembers(of: display)
        let dividers = LinkedResize.dividers(frames: group, config: Settings.shared.resizeConfig)

        while panels.count < dividers.count { panels.append(DividerPanel(controller: self)) }
        for (i, panel) in panels.enumerated() {
            if i < dividers.count {
                panel.show(divider: dividers[i], display: display)
            } else {
                panel.orderOut(nil)
            }
        }
    }

    func hideAll() { panels.forEach { $0.orderOut(nil) } }

    // MARK: Dragging

    private var dragStartFrames: [AXWindow: CGRect] = [:]

    func beginDrag(display: CGDirectDisplayID) {
        isDragging = true
        SnapGroupManager.shared.prune()
        dragStartFrames = SnapGroupManager.shared.visibleMembers(of: display)
    }

    func drag(_ divider: Divider<AXWindow>, display: CGDirectDisplayID, delta: CGFloat) {
        let frames = LinkedResize.move(divider, by: delta, frames: dragStartFrames,
                                       config: Settings.shared.resizeConfig)
        SnapGroupManager.shared.apply(frames, display: display)
    }

    func endDrag() {
        isDragging = false
        dragStartFrames = [:]
        refresh()
    }
}

/// A tiny floating, non-activating panel holding one handle.
final class DividerPanel: NSPanel {
    static let thickness: CGFloat = 12
    static let length: CGFloat = 96

    private let handleView: DividerHandleView

    init(controller: DividerHandleController) {
        handleView = DividerHandleView(controller: controller)
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        contentView = handleView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(divider: Divider<AXWindow>, display: CGDirectDisplayID) {
        guard !handleView.isTracking else { return }
        handleView.divider = divider
        handleView.display = display
        let mid = (divider.start + divider.end) / 2
        let len = min(Self.length, max(24, divider.end - divider.start - 8))
        let rect: CGRect
        switch divider.axis {
        case .vertical:
            rect = CGRect(x: divider.position - Self.thickness / 2, y: mid - len / 2,
                          width: Self.thickness, height: len)
        case .horizontal:
            rect = CGRect(x: mid - len / 2, y: divider.position - Self.thickness / 2,
                          width: len, height: Self.thickness)
        }
        setFrame(ScreenSpace.toCocoa(rect), display: true)
        handleView.needsDisplay = true
        orderFrontRegardless()
    }
}

final class DividerHandleView: NSView {
    weak var controller: DividerHandleController?
    var divider: Divider<AXWindow>?
    var display: CGDirectDisplayID = 0
    private(set) var isTracking = false
    private var startMouse: CGPoint = .zero
    private var hovering = false

    init(controller: DividerHandleController) {
        self.controller = controller
        super.init(frame: .zero)
        toolTip = "Drag to resize the snapped windows on both sides"
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .cursorUpdate],
                                       owner: self, userInfo: nil))
    }

    private var cursor: NSCursor {
        divider?.axis == .horizontal ? .resizeUpDown : .resizeLeftRight
    }

    override func cursorUpdate(with event: NSEvent) { cursor.set() }
    override func mouseEntered(with event: NSEvent) { hovering = true; cursor.set(); needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; if !isTracking { NSCursor.arrow.set() }; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let inset = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: inset, xRadius: min(inset.width, inset.height) / 2,
                                yRadius: min(inset.width, inset.height) / 2)
        (hovering || isTracking ? NSColor.controlAccentColor : NSColor.windowBackgroundColor.withAlphaComponent(0.9)).setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.lineWidth = 1
        path.stroke()
        // Grip dots
        NSColor.secondaryLabelColor.setFill()
        let vertical = bounds.height > bounds.width
        for i in -1...1 {
            let c = NSPoint(x: bounds.midX + (vertical ? 0 : CGFloat(i) * 6), y: bounds.midY + (vertical ? CGFloat(i) * 6 : 0))
            NSBezierPath(ovalIn: NSRect(x: c.x - 1.5, y: c.y - 1.5, width: 3, height: 3)).fill()
        }
    }

    override func mouseDown(with event: NSEvent) {
        isTracking = true
        startMouse = ScreenSpace.mouse
        controller?.beginDrag(display: display)
        cursor.set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let divider else { return }
        let now = ScreenSpace.mouse
        let delta = divider.axis == .vertical ? now.x - startMouse.x : now.y - startMouse.y
        controller?.drag(divider, display: display, delta: delta)
        // Keep the handle under the cursor.
        if let window {
            var f = ScreenSpace.fromCocoa(window.frame)
            switch divider.axis {
            case .vertical: f.origin.x = divider.position + delta - f.width / 2
            case .horizontal: f.origin.y = divider.position + delta - f.height / 2
            }
            window.setFrame(ScreenSpace.toCocoa(f), display: true)
        }
    }

    override func mouseUp(with event: NSEvent) {
        isTracking = false
        needsDisplay = true
        controller?.endDrag()
    }
}
