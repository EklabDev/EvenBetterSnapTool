import AppKit
import SnapCore
import SwiftUI

// MARK: Model

/// Shape of the editing canvas.
enum EditorAspect: Hashable {
    case landscape
    case portrait
    case display(id: String, name: String, width: CGFloat, height: CGFloat)

    var ratio: CGFloat {
        switch self {
        case .landscape: return 16.0 / 10
        case .portrait: return 10.0 / 16
        case let .display(_, _, w, h): return h > 0 ? w / h : 16.0 / 10
        }
    }

    var title: String {
        switch self {
        case .landscape: return "Landscape 16:10"
        case .portrait: return "Portrait 10:16"
        case let .display(_, name, w, h): return "\(name) (\(Int(w))×\(Int(h)))"
        }
    }

    static var connectedDisplays: [EditorAspect] {
        NSScreen.screens.map {
            .display(id: $0.stableID, name: $0.localizedName, width: $0.frame.width, height: $0.frame.height)
        }
    }
}

final class LayoutEditorModel: ObservableObject {
    /// Every change is saved straight away, so the island always shows the latest.
    @Published var layouts: [CustomLayout] {
        didSet { if persist { CustomLayoutStore.all = layouts } }
    }
    @Published var selectedID: UUID? { didSet { if selectedID != oldValue { selectedZone = nil } } }
    @Published var selectedZone: Int?
    @Published var gridSteps = 12
    @Published var aspect: EditorAspect = .landscape
    private let persist: Bool

    init(layouts: [CustomLayout] = CustomLayoutStore.all, persist: Bool = true) {
        self.layouts = layouts
        self.persist = persist
        selectedID = layouts.first?.id
    }

    var selectedIndex: Int? { layouts.firstIndex { $0.id == selectedID } }

    var zones: [UnitRect] {
        get { selectedIndex.map { layouts[$0].zones } ?? [] }
        set { if let i = selectedIndex { layouts[i].zones = newValue } }
    }

    func newLayout() {
        var n = layouts.count + 1
        while layouts.contains(where: { $0.name == "Custom \(n)" }) { n += 1 }
        let screens: ScreenFilter = aspect.ratio < 1 ? .portrait : .all
        let layout = CustomLayout(name: "Custom \(n)", screens: screens)
        layouts.append(layout)
        selectedID = layout.id
    }

    func duplicate() {
        guard let i = selectedIndex else { return }
        var copy = layouts[i]
        copy.id = UUID()
        copy.name += " copy"
        layouts.insert(copy, at: i + 1)
        selectedID = copy.id
    }

    func deleteSelected() {
        guard let i = selectedIndex else { return }
        layouts.remove(at: i)
        selectedID = layouts.isEmpty ? nil : layouts[min(i, layouts.count - 1)].id
    }

    func deleteSelectedZone() {
        guard let z = selectedZone, zones.indices.contains(z) else { return }
        zones.remove(at: z)
        selectedZone = nil
    }

    /// Picks a sensible canvas shape for a layout that only shows on one orientation.
    func matchAspectToSelection() {
        guard let i = selectedIndex else { return }
        switch layouts[i].screens {
        case .portrait where aspect.ratio >= 1: aspect = .portrait
        case .landscape where aspect.ratio < 1: aspect = .landscape
        default: break
        }
    }
}

// MARK: Window

/// Opens the Layout Editor. The app is a menu-bar (accessory) app, so while the
/// editor is open it becomes a regular app to get a Dock icon and proper keyboard focus.
final class LayoutEditorWindowController: NSObject, NSWindowDelegate {
    static let shared = LayoutEditorWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let model = LayoutEditorModel()
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "Layout Editor"
            w.minSize = NSSize(width: 760, height: 480)
            w.contentView = NSHostingView(rootView: LayoutEditorView(model: model))
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            w.setFrameAutosaveName("LayoutEditor")
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        // Back to a menu-bar-only app once the editor is gone.
        DispatchQueue.main.async { NSApp.setActivationPolicy(.accessory) }
    }
}

// MARK: SwiftUI

struct LayoutEditorView: View {
    @ObservedObject var model: LayoutEditorModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 220)
            Divider()
            if let i = model.selectedIndex {
                detail(i)
            } else {
                VStack(spacing: 12) {
                    Text("No custom layouts yet").font(.title3)
                    Text("Click + to make one, then drag on the screen to draw its zones.")
                        .foregroundStyle(.secondary)
                    Button("New Layout") { model.newLayout() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $model.selectedID) {
                Section("Custom layouts") {
                    ForEach(model.layouts) { layout in
                        HStack {
                            Text(layout.name).lineLimit(1)
                            Spacer()
                            Text("\(layout.zones.count)").foregroundStyle(.secondary).font(.caption)
                        }
                        .tag(layout.id)
                    }
                }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 4) {
                Button { model.newLayout() } label: { Image(systemName: "plus") }
                    .help("New layout")
                Button { model.duplicate() } label: { Image(systemName: "plus.square.on.square") }
                    .help("Duplicate layout").disabled(model.selectedIndex == nil)
                Button { model.deleteSelected() } label: { Image(systemName: "minus") }
                    .help("Delete layout").disabled(model.selectedIndex == nil)
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
    }

    private func detail(_ i: Int) -> some View {
        let overlaps = ZoneGrid.overlapping(model.layouts[i].zones)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                TextField("Name", text: Binding(
                    get: { model.layouts[safe: i]?.name ?? "" },
                    set: { if model.layouts.indices.contains(i) { model.layouts[i].name = $0 } }))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                Picker("Show on", selection: Binding(
                    get: { model.layouts[safe: i]?.screens ?? .all },
                    set: { if model.layouts.indices.contains(i) { model.layouts[i].screens = $0; model.matchAspectToSelection() } })) {
                    ForEach(ScreenFilter.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .fixedSize()
            }
            HStack(spacing: 16) {
                Picker("Preview shape", selection: $model.aspect) {
                    Text(EditorAspect.landscape.title).tag(EditorAspect.landscape)
                    Text(EditorAspect.portrait.title).tag(EditorAspect.portrait)
                    Divider()
                    ForEach(EditorAspect.connectedDisplays, id: \.self) { Text($0.title).tag($0) }
                }
                .fixedSize()
                Picker("Grid", selection: $model.gridSteps) {
                    ForEach(ZoneGrid.stepChoices, id: \.self) { Text("1/\($0)").tag($0) }
                }
                .fixedSize()
                Spacer()
                Button("Delete Zone") { model.deleteSelectedZone() }
                    .disabled(model.selectedZone == nil)
                Button("Clear Zones") { model.zones = []; model.selectedZone = nil }
                    .disabled(model.layouts[i].zones.isEmpty)
            }
            LayoutCanvas(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                if !overlaps.isEmpty {
                    Label("Zones \(overlaps.sorted().map { String($0 + 1) }.joined(separator: ", ")) overlap. That's allowed, but windows snapped there will cover each other.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    Text("Drag on empty space to draw a zone. Drag a zone to move it, drag its edges or corners to resize. Delete removes the selected zone. Changes are saved as you go.")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        }
        .padding(16)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

struct LayoutCanvas: NSViewRepresentable {
    @ObservedObject var model: LayoutEditorModel

    func makeNSView(context: Context) -> LayoutCanvasView {
        LayoutCanvasView(model: model)
    }

    func updateNSView(_ view: LayoutCanvasView, context: Context) {
        view.needsDisplay = true
    }
}

// MARK: Canvas

/// The drawing surface: a screen-shaped rectangle where zones are drawn, moved and
/// resized. All maths goes through SnapCore's ZoneGrid so edges land on the grid.
final class LayoutCanvasView: NSView {
    private let model: LayoutEditorModel
    private enum Mode {
        case none
        case drawing(start: CGPoint, current: CGPoint)
        case moving(index: Int, original: UnitRect, grab: CGPoint)
        case resizing(index: Int, edges: ZoneEdges)
    }
    private var mode: Mode = .none
    private let handleSize: CGFloat = 9

    init(model: LayoutEditorModel) {
        self.model = model
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// The screen-shaped area inside the view.
    private var screenRect: CGRect {
        let inset = bounds.insetBy(dx: 12, dy: 12)
        let ratio = model.aspect.ratio
        var w = inset.width, h = w / ratio
        if h > inset.height { h = inset.height; w = h * ratio }
        return CGRect(x: inset.midX - w / 2, y: inset.midY - h / 2, width: w, height: h).integral
    }

    private func viewRect(_ z: UnitRect) -> CGRect {
        let s = screenRect
        return CGRect(x: s.minX + s.width * z.x, y: s.minY + s.height * z.y, width: s.width * z.w, height: s.height * z.h)
    }

    private func unitPoint(_ p: CGPoint) -> CGPoint {
        let s = screenRect
        return CGPoint(x: (p.x - s.minX) / max(1, s.width), y: (p.y - s.minY) / max(1, s.height))
    }

    private func handles(for r: CGRect) -> [(ZoneEdges, CGRect)] {
        let h = handleSize
        func box(_ x: CGFloat, _ y: CGFloat) -> CGRect { CGRect(x: x - h / 2, y: y - h / 2, width: h, height: h) }
        return [
            ([.top, .left], box(r.minX, r.minY)), ([.top, .right], box(r.maxX, r.minY)),
            ([.bottom, .left], box(r.minX, r.maxY)), ([.bottom, .right], box(r.maxX, r.maxY)),
            (.top, box(r.midX, r.minY)), (.bottom, box(r.midX, r.maxY)),
            (.left, box(r.minX, r.midY)), (.right, box(r.maxX, r.midY)),
        ]
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let s = screenRect
        let zones = model.zones
        let overlaps = ZoneGrid.overlapping(zones)
        let accent = NSColor.controlAccentColor

        // Screen and grid.
        let screenPath = NSBezierPath(roundedRect: s, xRadius: 6, yRadius: 6)
        NSColor.textBackgroundColor.setFill()
        screenPath.fill()
        let steps = model.gridSteps
        let grid = NSBezierPath()
        for k in 1..<steps {
            let f = CGFloat(k) / CGFloat(steps)
            grid.move(to: NSPoint(x: s.minX + s.width * f, y: s.minY))
            grid.line(to: NSPoint(x: s.minX + s.width * f, y: s.maxY))
            grid.move(to: NSPoint(x: s.minX, y: s.minY + s.height * f))
            grid.line(to: NSPoint(x: s.maxX, y: s.minY + s.height * f))
        }
        NSColor.separatorColor.withAlphaComponent(0.5).setStroke()
        grid.lineWidth = 0.5
        grid.stroke()
        NSColor.separatorColor.setStroke()
        screenPath.lineWidth = 1
        screenPath.stroke()

        // Zones, numbered in island order.
        for (i, z) in zones.enumerated() {
            let r = viewRect(z).insetBy(dx: 2, dy: 2)
            let path = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
            let selected = i == model.selectedZone
            accent.withAlphaComponent(selected ? 0.32 : 0.18).setFill()
            path.fill()
            if overlaps.contains(i) {
                NSColor.systemOrange.setStroke()
                path.lineWidth = 2
                path.setLineDash([6, 4], count: 2, phase: 0)
            } else {
                accent.withAlphaComponent(selected ? 1 : 0.7).setStroke()
                path.lineWidth = selected ? 2 : 1.5
            }
            path.stroke()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: max(12, min(40, min(r.width, r.height) / 4)), weight: .semibold),
                .foregroundColor: (overlaps.contains(i) ? NSColor.systemOrange : accent).withAlphaComponent(0.9),
            ]
            let label = "\(i + 1)" as NSString
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2), withAttributes: attrs)
        }

        // Handles on the selected zone.
        if let sel = model.selectedZone, zones.indices.contains(sel) {
            for (_, h) in handles(for: viewRect(zones[sel])) {
                let p = NSBezierPath(roundedRect: h, xRadius: 2, yRadius: 2)
                NSColor.white.setFill()
                p.fill()
                accent.setStroke()
                p.lineWidth = 1.5
                p.stroke()
            }
        }

        // Zone being drawn.
        if case let .drawing(a, b) = mode, let z = ZoneGrid.zone(from: a, to: b, steps: steps) {
            let path = NSBezierPath(roundedRect: viewRect(z).insetBy(dx: 2, dy: 2), xRadius: 5, yRadius: 5)
            accent.withAlphaComponent(0.12).setFill()
            path.fill()
            accent.setStroke()
            path.lineWidth = 1.5
            path.setLineDash([5, 3], count: 2, phase: 0)
            path.stroke()
        }
    }

    // MARK: Mouse and keys

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)
        let u = unitPoint(p)
        let zones = model.zones

        if let sel = model.selectedZone, zones.indices.contains(sel),
           let hit = handles(for: viewRect(zones[sel])).first(where: { $0.1.insetBy(dx: -3, dy: -3).contains(p) }) {
            mode = .resizing(index: sel, edges: hit.0)
        } else if let i = zones.indices.last(where: { viewRect(zones[$0]).contains(p) }) {
            model.selectedZone = i
            mode = .moving(index: i, original: zones[i], grab: u)
        } else {
            model.selectedZone = nil
            mode = .drawing(start: u, current: u)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let u = unitPoint(convert(event.locationInWindow, from: nil))
        let steps = model.gridSteps
        switch mode {
        case .drawing(let start, _):
            mode = .drawing(start: start, current: u)
        case let .moving(i, original, grab):
            guard model.zones.indices.contains(i) else { return }
            let moved = ZoneGrid.move(original, du: Double(u.x - grab.x), dv: Double(u.y - grab.y), steps: steps)
            if moved != model.zones[i] { model.zones[i] = moved }
        case let .resizing(i, edges):
            guard model.zones.indices.contains(i) else { return }
            let resized = ZoneGrid.resize(model.zones[i], edges: edges, to: u, steps: steps)
            if resized != model.zones[i] { model.zones[i] = resized }
        case .none:
            break
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if case let .drawing(a, b) = mode, let z = ZoneGrid.zone(from: a, to: b, steps: model.gridSteps) {
            model.zones.append(z)
            model.selectedZone = model.zones.count - 1
        }
        mode = .none
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        // 51 = Delete (backspace), 117 = Forward Delete.
        if event.keyCode == 51 || event.keyCode == 117 {
            model.deleteSelectedZone()
            needsDisplay = true
        } else {
            super.keyDown(with: event)
        }
    }

    override func resetCursorRects() {
        addCursorRect(screenRect, cursor: .crosshair)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        window?.invalidateCursorRects(for: self)
    }
}

#if DEBUG
/// Renders the editor offscreen with sample data (nothing is saved).
enum LayoutEditorSnapshot {
    static func render(to path: String, portrait: Bool, overlap: Bool = false) {
        let samples = [
            CustomLayout(name: "Editor + 2 docs", zones: [
                UnitRect(0, 0, 7.0 / 12, 1), UnitRect(7.0 / 12, 0, 5.0 / 12, 0.5), UnitRect(7.0 / 12, 0.5, 5.0 / 12, 0.5),
            ], screens: .landscape),
            CustomLayout(name: "Tall stack", zones: [
                UnitRect(0, 0, 1, 0.5), UnitRect(0, 0.5, 1, 0.25), UnitRect(0, 0.75, 1, 0.25),
            ], screens: .portrait),
            CustomLayout(name: "Overlap demo", zones: [
                UnitRect(0, 0, 0.5, 1), UnitRect(1.0 / 3, 0.25, 0.5, 0.5),
            ]),
        ]
        let model = LayoutEditorModel(layouts: samples, persist: false)
        if portrait {
            model.selectedID = samples[1].id
            model.aspect = .portrait
        }
        if overlap { model.selectedID = samples[2].id }
        model.selectedZone = portrait ? 1 : 0
        let view = NSHostingView(rootView: LayoutEditorView(model: model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        // Light appearance: the cached bitmap has no window background, so dark-mode
        // text would be white on transparent.
        window.appearance = NSAppearance(named: .aqua)
        // Put the window in the window server, but far off any display, so SwiftUI
        // controls render for real without anything flashing on screen.
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
