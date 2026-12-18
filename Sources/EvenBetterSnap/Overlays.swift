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

/// Islands sit above the grid overlay and the snap preview.
private let islandLevel = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
/// The grid overlay sits just under the snap preview.
private let gridLevel = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue - 1)

/// Screen-space rect for an island of `size` at the top centre of `screen`, just below the menu bar.
private func islandRect(size: CGSize, on screen: NSScreen) -> CGRect {
    let top = screen.ssFrame.minY + (screen.frame.maxY - screen.visibleFrame.maxY) + 6
    return CGRect(x: (screen.ssFrame.midX - size.width / 2).rounded(), y: top, width: size.width, height: size.height)
}

/// Floating "layout island" that drops down at the top centre of a display while a
/// window is dragged there (no layout saved yet). Hovering a thumbnail fills its
/// progress bar; when full, that layout is saved for the display.
final class LayoutPickerPanel: OverlayPanel {
    private let pickerView = LayoutPickerView()
    private(set) var targetScreen: NSScreen?

    override init() {
        super.init()
        level = islandLevel
        contentView = pickerView
    }

    var isShown: Bool { isVisible }

    func show(on screen: NSScreen) {
        if isVisible, targetScreen == screen { return }
        targetScreen = screen
        pickerView.configure(layouts: LayoutCatalog.layouts(for: screen.orientation, custom: CustomLayoutStore.all),
                             screenSize: screen.frame.size)
        setFrame(ScreenSpace.toCocoa(islandRect(size: pickerView.fittingSizeForLayouts, on: screen)), display: true)
        orderFrontRegardless()
    }

    func hide() {
        pickerView.dwell = nil
        orderOut(nil)
        targetScreen = nil
    }

    /// Screen-space frame of the island, slightly enlarged so it doesn't flicker shut.
    var hitArea: CGRect { ScreenSpace.fromCocoa(frame).insetBy(dx: -40, dy: -40) }

    /// The layout thumbnail under a screen-space point.
    func layout(at point: CGPoint) -> SnapLayout? {
        let local = CGPoint(x: point.x - ScreenSpace.fromCocoa(frame).minX, y: point.y - ScreenSpace.fromCocoa(frame).minY)
        return pickerView.layout(atFlipped: local)
    }

    /// Shows dwell progress (0...1) on one thumbnail, or none.
    func setDwell(_ layoutID: String?, progress: Double) {
        pickerView.dwell = layoutID.map { ($0, progress) }
    }
}

final class LayoutPickerView: NSView {
    private var layouts: [SnapLayout] = []
    private var thumbSize = CGSize(width: 120, height: 68)
    private let pad: CGFloat = 12
    private let footer: CGFloat = 22
    var dwell: (id: String, progress: Double)? { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    func configure(layouts: [SnapLayout], screenSize: CGSize) {
        self.layouts = layouts
        // Thumbnails keep the display's aspect ratio. Shrink them if the island
        // would be wider than 90% of the display.
        let preferred: CGFloat = screenSize.height > screenSize.width ? 60 : 110
        let count = CGFloat(max(1, layouts.count))
        let fit = ((screenSize.width * 0.9 - pad) / count - pad).rounded(.down)
        let w = max(20, min(preferred, fit))
        thumbSize = CGSize(width: w, height: (w * screenSize.height / max(1, screenSize.width)).rounded())
        frame = NSRect(origin: .zero, size: fittingSizeForLayouts)
        needsDisplay = true
    }

    var fittingSizeForLayouts: CGSize {
        CGSize(width: CGFloat(layouts.count) * (thumbSize.width + pad) + pad,
               height: thumbSize.height + pad * 2 + footer)
    }

    private func thumbRect(_ i: Int) -> CGRect {
        CGRect(x: pad + CGFloat(i) * (thumbSize.width + pad), y: pad, width: thumbSize.width, height: thumbSize.height)
    }

    /// Thumbnail plus its caption: the whole slot counts as hovering that layout.
    private func slotRect(_ i: Int) -> CGRect {
        thumbRect(i).insetBy(dx: -pad / 2, dy: -pad / 2).union(thumbRect(i).offsetBy(dx: 0, dy: footer))
    }

    private func zoneRect(_ z: UnitRect, in t: CGRect) -> CGRect {
        CGRect(x: t.minX + t.width * z.x, y: t.minY + t.height * z.y,
               width: t.width * z.w, height: t.height * z.h).insetBy(dx: 1.5, dy: 1.5)
    }

    /// `p` is in the view's flipped coordinates (top-left origin), same as screen space.
    func layout(atFlipped p: CGPoint) -> SnapLayout? {
        for (i, layout) in layouts.enumerated() where slotRect(i).contains(p) { return layout }
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        bg.fill()
        NSColor.separatorColor.setStroke()
        bg.stroke()

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: style,
        ]
        for (i, layout) in layouts.enumerated() {
            let t = thumbRect(i)
            let hovered = dwell?.id == layout.id
            for z in layout.zones {
                let path = NSBezierPath(roundedRect: zoneRect(z, in: t), xRadius: 3, yRadius: 3)
                (hovered ? NSColor.controlAccentColor.withAlphaComponent(0.55)
                         : NSColor.tertiaryLabelColor.withAlphaComponent(0.35)).setFill()
                path.fill()
            }
            // Dwell progress bar under the thumbnail.
            let track = CGRect(x: t.minX, y: t.maxY + 3, width: t.width, height: 3)
            if hovered, let p = dwell?.progress {
                NSColor.quaternaryLabelColor.setFill()
                NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
                NSColor.controlAccentColor.setFill()
                NSBezierPath(roundedRect: CGRect(x: track.minX, y: track.minY, width: track.width * CGFloat(p), height: track.height),
                             xRadius: 1.5, yRadius: 1.5).fill()
            }
            // Caption, truncated to its slot so long custom names don't overlap.
            let caption = CGRect(x: t.minX - pad / 2 + 1, y: t.maxY + 8, width: t.width + pad - 2, height: 14)
            (layout.name as NSString).draw(with: caption, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                           attributes: attrs)
        }
    }
}

/// Full-screen, click-through overlay that draws every zone of the display's saved
/// layout while a window is dragged, highlighting the zone under the cursor.
final class GridOverlayPanel: OverlayPanel {
    private let gridView = GridOverlayView()
    private(set) var targetScreen: NSScreen?
    private(set) var layout: SnapLayout?

    override init() {
        super.init()
        level = gridLevel
        contentView = gridView
    }

    var isShown: Bool { isVisible }

    func show(_ layout: SnapLayout, on screen: NSScreen, gap: CGFloat, occupants: [Int: String] = [:]) {
        if isVisible, targetScreen == screen, self.layout == layout { return }
        gridView.occupants = occupants
        targetScreen = screen
        self.layout = layout
        let area = screen.ssVisibleFrame
        setFrame(ScreenSpace.toCocoa(area), display: false)
        gridView.zones = layout.zones.map { $0.frame(in: area, gap: gap).offsetBy(dx: -area.minX, dy: -area.minY) }
        gridView.highlight = nil
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; animator().alphaValue = 1 }
    }

    /// The zone under a screen-space point (clamped into the usable area), highlighted.
    func zoneIndex(at point: CGPoint) -> Int? {
        guard let layout, let screen = targetScreen else { return nil }
        let i = layout.zoneIndex(at: point, in: screen.ssVisibleFrame)
        gridView.highlight = i
        return i
    }

    func clearHighlight() { gridView.highlight = nil }

    func hide() {
        orderOut(nil)
        targetScreen = nil
        layout = nil
        gridView.highlight = nil
    }
}

final class GridOverlayView: NSView {
    var zones: [CGRect] = [] { didSet { needsDisplay = true } }
    /// Zone index -> name of the app already snapped there.
    var occupants: [Int: String] = [:] { didSet { needsDisplay = true } }
    var highlight: Int? { didSet { if highlight != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor.controlAccentColor
        for (i, z) in zones.enumerated() {
            let r = z.insetBy(dx: 6, dy: 6)
            let path = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
            let lit = i == highlight
            let taken = occupants[i]
            if taken != nil, !lit {
                // Already holds a window: dim grey fill so free slots stand out.
                NSColor.black.withAlphaComponent(0.28).setFill()
            } else {
                accent.withAlphaComponent(lit ? 0.30 : 0.10).setFill()
            }
            path.fill()
            accent.withAlphaComponent(lit ? 1.0 : 0.6).setStroke()
            path.lineWidth = lit ? 3 : 2
            path.stroke()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: min(72, max(24, min(r.width, r.height) / 5)), weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(lit ? 0.95 : 0.6),
            ]
            let label = "\(i + 1)" as NSString
            let size = label.size(withAttributes: attrs)
            let shadow = NSShadow()
            shadow.shadowBlurRadius = 6
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
            NSGraphicsContext.saveGraphicsState()
            shadow.set()
            label.draw(at: NSPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2), withAttributes: attrs)
            if let taken {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                style.lineBreakMode = .byTruncatingTail
                let sub: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 15, weight: .medium),
                    .foregroundColor: NSColor.white.withAlphaComponent(0.85),
                    .paragraphStyle: style,
                ]
                let text = lit ? "Replace \(taken)" : taken
                (text as NSString).draw(with: CGRect(x: r.minX + 8, y: r.midY + size.height / 2 + 4, width: r.width - 16, height: 22),
                                        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: sub)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

/// Small island at the top centre shown with the grid overlay. Hovering it for a
/// second (progress bar fills) clears the display's saved layout.
final class ClearLayoutIslandPanel: OverlayPanel {
    private let islandView = ClearLayoutIslandView()
    private(set) var targetScreen: NSScreen?

    override init() {
        super.init()
        level = islandLevel
        contentView = islandView
    }

    var isShown: Bool { isVisible }

    func show(on screen: NSScreen, layoutName: String) {
        if isVisible, targetScreen == screen, islandView.layoutName == layoutName { return }
        targetScreen = screen
        islandView.layoutName = layoutName
        islandView.progress = nil
        let size = CGSize(width: 230, height: 50)
        islandView.frame = NSRect(origin: .zero, size: size)
        setFrame(ScreenSpace.toCocoa(islandRect(size: size, on: screen)), display: true)
        orderFrontRegardless()
    }

    /// Screen-space hover area.
    var hitArea: CGRect { ScreenSpace.fromCocoa(frame).insetBy(dx: -6, dy: -6) }

    func setProgress(_ p: Double?) { islandView.progress = p }

    func hide() {
        orderOut(nil)
        targetScreen = nil
        islandView.progress = nil
    }
}

final class ClearLayoutIslandView: NSView {
    var layoutName = "" { didSet { needsDisplay = true } }
    var progress: Double? { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        bg.fill()
        (progress != nil ? NSColor.systemRed.withAlphaComponent(0.7) : NSColor.separatorColor).setStroke()
        bg.stroke()

        let title: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        let sub: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        ("Clear layout" as NSString).draw(at: NSPoint(x: 14, y: 8), withAttributes: title)
        let hint = progress == nil ? "\(layoutName) · hover to reset" : "Keep holding…"
        (hint as NSString).draw(at: NSPoint(x: 14, y: 24), withAttributes: sub)

        let track = CGRect(x: 14, y: bounds.height - 9, width: bounds.width - 28, height: 3)
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
        if let p = progress {
            NSColor.systemRed.setFill()
            NSBezierPath(roundedRect: CGRect(x: track.minX, y: track.minY, width: track.width * CGFloat(p), height: track.height),
                         xRadius: 1.5, yRadius: 1.5).fill()
        }
    }
}
