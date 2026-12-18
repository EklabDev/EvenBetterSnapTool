import AppKit
import SnapCore

/// Base class for click-through overlay panels.
class OverlayPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
    }
    override var canBecomeKey: Bool { false }
}

/// The translucent rectangle that shows where a window will land.
final class SnapPreviewPanel: OverlayPanel {
    private var current: CGRect?

    override init() {
        super.init()
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = 10
        view.layer?.borderWidth = 2
        view.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.9).cgColor
        view.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor
        contentView = view
    }

    func show(_ rect: CGRect) {
        guard rect != current else { return }
        let cocoa = ScreenSpace.toCocoa(rect.insetBy(dx: 4, dy: 4))
        if current == nil {
            setFrame(cocoa, display: true)
            alphaValue = 0
            orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.12; animator().alphaValue = 1 }
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.1
                animator().setFrame(cocoa, display: true)
            }
        }
        current = rect
    }

    func hide() {
        current = nil
        orderOut(nil)
    }
}

/// Windows-11-style layout picker that drops down at the top centre of a display
/// while a window is dragged there. Each thumbnail's zones are drop targets.
final class LayoutPickerPanel: OverlayPanel {
    private let pickerView = LayoutPickerView()
    private(set) var targetScreen: NSScreen?

    override init() {
        super.init()
        contentView = pickerView
    }

    var isShown: Bool { isVisible }

    func show(on screen: NSScreen) {
        if isVisible, targetScreen == screen { return }
        targetScreen = screen
        pickerView.configure(layouts: LayoutCatalog.layouts(for: screen.orientation), screenSize: screen.frame.size)
        let size = pickerView.fittingSizeForLayouts
        let top = screen.ssFrame.minY + (screen.frame.maxY - screen.visibleFrame.maxY) + 6 // below the menu bar
        let rect = CGRect(x: screen.ssFrame.midX - size.width / 2, y: top, width: size.width, height: size.height)
        setFrame(ScreenSpace.toCocoa(rect), display: true)
        orderFrontRegardless()
    }

    func hide() {
        pickerView.highlight = nil
        orderOut(nil)
        targetScreen = nil
    }

    /// Screen-space frame of the picker, slightly enlarged so it doesn't flicker shut.
    var hitArea: CGRect { ScreenSpace.fromCocoa(frame).insetBy(dx: -40, dy: -40) }

    /// The zone under a screen-space point, highlighted for feedback.
    func zone(at point: CGPoint) -> (SnapLayout, Int)? {
        let cocoa = NSPoint(x: point.x, y: ScreenSpace.primaryHeight - point.y)
        let local = NSPoint(x: cocoa.x - frame.minX, y: cocoa.y - frame.minY)
        let hit = pickerView.hit(local)
        pickerView.highlight = hit.map { ($0.0.id, $0.1) }
        return hit
    }
}

final class LayoutPickerView: NSView {
    private var layouts: [SnapLayout] = []
    private var thumbSize = CGSize(width: 120, height: 68)
    private let pad: CGFloat = 12
    private let caption: CGFloat = 16
    var highlight: (String, Int)? { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    func configure(layouts: [SnapLayout], screenSize: CGSize) {
        self.layouts = layouts
        if screenSize.height > screenSize.width {
            thumbSize = CGSize(width: 54, height: (54 * screenSize.height / screenSize.width).rounded())
        } else {
            thumbSize = CGSize(width: 110, height: (110 * screenSize.height / screenSize.width).rounded())
        }
        frame = NSRect(origin: .zero, size: fittingSizeForLayouts)
        needsDisplay = true
    }

    var fittingSizeForLayouts: CGSize {
        CGSize(width: CGFloat(layouts.count) * (thumbSize.width + pad) + pad,
               height: thumbSize.height + pad * 2 + caption)
    }

    private func thumbRect(_ i: Int) -> CGRect {
        CGRect(x: pad + CGFloat(i) * (thumbSize.width + pad), y: pad, width: thumbSize.width, height: thumbSize.height)
    }

    private func zoneRect(_ z: UnitRect, in t: CGRect) -> CGRect {
        CGRect(x: t.minX + t.width * z.x, y: t.minY + t.height * z.y,
               width: t.width * z.w, height: t.height * z.h).insetBy(dx: 1.5, dy: 1.5)
    }

    /// `p` is in the view's unflipped (window) coordinates.
    func hit(_ p: NSPoint) -> (SnapLayout, Int)? {
        let flipped = NSPoint(x: p.x, y: bounds.height - p.y)
        for (i, layout) in layouts.enumerated() {
            let t = thumbRect(i)
            guard t.contains(flipped) else { continue }
            for (zi, z) in layout.zones.enumerated() where zoneRect(z, in: t).contains(flipped) {
                return (layout, zi)
            }
        }
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        bg.fill()
        NSColor.separatorColor.setStroke()
        bg.stroke()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        for (i, layout) in layouts.enumerated() {
            let t = thumbRect(i)
            for (zi, z) in layout.zones.enumerated() {
                let r = zoneRect(z, in: t)
                let path = NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3)
                let lit = highlight?.0 == layout.id && highlight?.1 == zi
                (lit ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor.withAlphaComponent(0.35)).setFill()
                path.fill()
            }
            let text = layout.name as NSString
            let size = text.size(withAttributes: attrs)
            text.draw(at: NSPoint(x: t.midX - size.width / 2, y: t.maxY + 3), withAttributes: attrs)
        }
    }
}
