import XCTest
@testable import SnapCore

final class LayoutTests: XCTestCase {
    let portraitArea = CGRect(x: 0, y: 25, width: 1440, height: 2535)
    let landscapeArea = CGRect(x: 0, y: 25, width: 2560, height: 1415)

    func testOrientation() {
        XCTAssertEqual(Orientation(size: CGSize(width: 1440, height: 2560)), .portrait)
        XCTAssertEqual(Orientation(size: CGSize(width: 2560, height: 1440)), .landscape)
    }

    func testRowsShareExactEdges() {
        let layout = LayoutCatalog.defaults.first { $0.id == "rows3" }!
        let frames = layout.zones.map { $0.frame(in: portraitArea) }
        XCTAssertEqual(frames.count, 3)
        XCTAssertEqual(frames[0].maxY, frames[1].minY)
        XCTAssertEqual(frames[1].maxY, frames[2].minY)
        XCTAssertEqual(frames[0].minY, portraitArea.minY)
        XCTAssertEqual(frames[2].maxY, portraitArea.maxY)
        XCTAssertTrue(frames.allSatisfy { $0.width == portraitArea.width })
    }

    func testFourRowsWithGap() {
        let layout = LayoutCatalog.defaults.first { $0.id == "rows4" }!
        let frames = layout.zones.map { $0.frame(in: portraitArea, gap: 8) }
        for i in 0..<3 {
            XCTAssertEqual(frames[i + 1].minY - frames[i].maxY, 8, accuracy: 1)
        }
        XCTAssertEqual(frames[0].minY, portraitArea.minY + 8)
    }

    func testThirdsAreOrientationAware() {
        XCTAssertEqual(SnapAction.firstThird.unitRect(for: .portrait), UnitRect(0, 0, 1, 1.0 / 3))
        XCTAssertEqual(SnapAction.firstThird.unitRect(for: .landscape), UnitRect(0, 0, 1.0 / 3, 1))
    }

    func testEdgeRegions() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 2560)
        XCTAssertEqual(DragSnapResolver.region(cursor: CGPoint(x: 700, y: 0), screen: screen), .top)
        XCTAssertEqual(DragSnapResolver.region(cursor: CGPoint(x: 0, y: 1000), screen: screen), .left)
        XCTAssertEqual(DragSnapResolver.region(cursor: CGPoint(x: 1439, y: 2559), screen: screen), .bottomRight)
        XCTAssertNil(DragSnapResolver.region(cursor: CGPoint(x: 700, y: 1000), screen: screen))
        XCTAssertEqual(DragSnapResolver.unitRect(for: .top, orientation: .portrait), UnitRect(0, 0, 1, 0.5))
        XCTAssertEqual(DragSnapResolver.unitRect(for: .top, orientation: .landscape), .full)
    }
}

final class LinkedResizeTests: XCTestCase {
    // Browser on the left, editor on the right.
    let sideBySide: [String: CGRect] = [
        "browser": CGRect(x: 0, y: 25, width: 1280, height: 1415),
        "editor": CGRect(x: 1280, y: 25, width: 1280, height: 1415),
    ]

    func testResizingOneWindowResizesItsNeighbour() {
        let newBrowser = CGRect(x: 0, y: 25, width: 1500, height: 1415)
        let out = LinkedResize.propagate(frames: sideBySide, changed: "browser", to: newBrowser)
        XCTAssertEqual(out["editor"], CGRect(x: 1500, y: 25, width: 1060, height: 1415))
    }

    func testRowsCoResize() {
        let rows: [Int: CGRect] = [
            0: CGRect(x: 0, y: 0, width: 1440, height: 800),
            1: CGRect(x: 0, y: 800, width: 1440, height: 800),
            2: CGRect(x: 0, y: 1600, width: 1440, height: 800),
        ]
        // Drag the bottom edge of the middle row down by 200.
        let out = LinkedResize.propagate(frames: rows, changed: 1, to: CGRect(x: 0, y: 800, width: 1440, height: 1000))
        XCTAssertEqual(out[2], CGRect(x: 0, y: 1800, width: 1440, height: 600))
        XCTAssertNil(out[0])
    }

    func testMinimumSizeIsRespected() {
        let newBrowser = CGRect(x: 0, y: 25, width: 2500, height: 1415)
        let out = LinkedResize.propagate(frames: sideBySide, changed: "browser", to: newBrowser,
                                         config: .init(minSize: CGSize(width: 200, height: 100)))
        XCTAssertEqual(out["editor"]!.width, 200)
    }

    func testPlainMoveDetaches() {
        let a = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertTrue(LinkedResize.isPlainMove(from: a, to: a.offsetBy(dx: 50, dy: 10)))
        XCTAssertFalse(LinkedResize.isPlainMove(from: a, to: CGRect(x: 20, y: 0, width: 80, height: 100)))
    }

    func testDividerFoundAndMoved() {
        let dividers = LinkedResize.dividers(frames: sideBySide)
        XCTAssertEqual(dividers.count, 1)
        let d = dividers[0]
        XCTAssertEqual(d.axis, .vertical)
        XCTAssertEqual(d.position, 1280)
        XCTAssertEqual(d.leading, ["browser"])
        XCTAssertEqual(d.trailing, ["editor"])
        let out = LinkedResize.move(d, by: -300, frames: sideBySide)
        XCTAssertEqual(out["browser"]!.width, 980)
        XCTAssertEqual(out["editor"]!.minX, 980)
        XCTAssertEqual(out["editor"]!.width, 1580)
    }

    func testQuadrantCentreLinesMerge() {
        let quad = LayoutCatalog.defaults.first { $0.id == "quad" }!
        var frames: [Int: CGRect] = [:]
        for (i, z) in quad.zones.enumerated() { frames[i] = z.frame(in: CGRect(x: 0, y: 0, width: 2000, height: 1000)) }
        let dividers = LinkedResize.dividers(frames: frames)
        XCTAssertEqual(dividers.count, 2)
        XCTAssertEqual(dividers.first { $0.axis == .vertical }?.leading, [0, 2])
    }

    func testDividerWithGap() {
        let frames: [String: CGRect] = [
            "a": CGRect(x: 8, y: 8, width: 1000, height: 500),
            "b": CGRect(x: 1016, y: 8, width: 1000, height: 500),
        ]
        let cfg = LinkedResizeConfig(gap: 8)
        let d = LinkedResize.dividers(frames: frames, config: cfg)
        XCTAssertEqual(d.count, 1)
        let out = LinkedResize.move(d[0], by: 100, frames: frames, config: cfg)
        XCTAssertEqual(out["b"]!.minX - out["a"]!.maxX, 8)
    }

    func testNudgeGrowsFocusedWindow() {
        let out = LinkedResize.nudge("editor", step: 100, frames: sideBySide)
        XCTAssertEqual(out["editor"]!.minX, 1180)
        XCTAssertEqual(out["browser"]!.width, 1180)
    }
}

final class HoverDwellTests: XCTestCase {
    func testFiresOnceAfterDuration() {
        var d = HoverDwell(duration: 0.5)
        XCTAssertEqual(d.update(target: "rows3", now: 10).progress, 0)
        let mid = d.update(target: "rows3", now: 10.25)
        XCTAssertEqual(mid.progress, 0.5, accuracy: 1e-9)
        XCTAssertFalse(mid.fired)
        let done = d.update(target: "rows3", now: 10.5)
        XCTAssertEqual(done.progress, 1)
        XCTAssertTrue(done.fired)
        let after = d.update(target: "rows3", now: 11)
        XCTAssertEqual(after.progress, 1)
        XCTAssertFalse(after.fired, "fires only once per hover")
    }

    func testChangingTargetRestarts() {
        var d = HoverDwell(duration: 0.5)
        _ = d.update(target: "rows2", now: 0)
        _ = d.update(target: "rows2", now: 0.4)
        let switched = d.update(target: "rows3", now: 0.45)
        XCTAssertEqual(switched.progress, 0)
        XCTAssertFalse(d.update(target: "rows3", now: 0.9).fired)
        XCTAssertTrue(d.update(target: "rows3", now: 1.0).fired)
    }

    func testLeavingResets() {
        var d = HoverDwell(duration: 1.0)
        _ = d.update(target: "clear", now: 0)
        _ = d.update(target: "clear", now: 0.9)
        XCTAssertEqual(d.update(target: nil, now: 0.95).progress, 0)
        XCTAssertNil(d.target)
        XCTAssertEqual(d.update(target: "clear", now: 1.0).progress, 0)
        XCTAssertFalse(d.update(target: "clear", now: 1.5).fired)
        XCTAssertTrue(d.update(target: "clear", now: 2.0).fired)
    }

    func testRefiresAfterLeavingAndReturning() {
        var d = HoverDwell(duration: 0.5)
        _ = d.update(target: "a", now: 0)
        XCTAssertTrue(d.update(target: "a", now: 0.6).fired)
        _ = d.update(target: nil, now: 0.7)
        _ = d.update(target: "a", now: 0.8)
        XCTAssertTrue(d.update(target: "a", now: 1.3).fired)
    }
}

final class SavedLayoutLookupTests: XCTestCase {
    func testDefaultSetIsTheSameOnEveryDisplay() {
        XCTAssertEqual(LayoutCatalog.defaults.map(\.id), ["quad", "cols2", "cols121", "cols3", "rows2", "rows3", "rows4"])
        XCTAssertEqual(LayoutCatalog.layouts(for: .portrait), LayoutCatalog.defaults)
        XCTAssertEqual(LayoutCatalog.layouts(for: .landscape), LayoutCatalog.defaults)
        let quarterHalfQuarter = LayoutCatalog.layout(id: "cols121", for: .landscape)!
        XCTAssertEqual(quarterHalfQuarter.zones.map(\.w), [0.25, 0.5, 0.25])
    }

    func testLookup() {
        XCTAssertEqual(LayoutCatalog.layout(id: "rows3", for: .portrait)?.name, "3 rows")
        XCTAssertNotNil(LayoutCatalog.layout(id: "rows3", for: .landscape))
        XCTAssertNotNil(LayoutCatalog.layout(id: "quad", for: .portrait))
        // Layouts saved by an earlier version that are no longer offered fall back to the island.
        XCTAssertNil(LayoutCatalog.layout(id: "top1bottom2", for: .portrait))
        XCTAssertNil(LayoutCatalog.layout(id: "six", for: .landscape))
    }

    func testZoneHitTest() {
        let area = CGRect(x: 0, y: 25, width: 1440, height: 2535)
        let rows4 = LayoutCatalog.layout(id: "rows4", for: .portrait)!
        XCTAssertEqual(rows4.zoneIndex(at: CGPoint(x: 700, y: 30), in: area), 0)
        XCTAssertEqual(rows4.zoneIndex(at: CGPoint(x: 700, y: 25 + 2535 * 0.6), in: area), 2)
        XCTAssertEqual(rows4.zoneIndex(at: CGPoint(x: 700, y: 2559), in: area), 3)
        // Cursor up in the menu bar is clamped onto the top row.
        XCTAssertEqual(rows4.zoneIndex(at: CGPoint(x: 700, y: 2), in: area), 0)

        let quad = LayoutCatalog.layout(id: "quad", for: .portrait)!
        XCTAssertEqual(quad.zoneIndex(at: CGPoint(x: 100, y: 2000), in: area), 2)
        XCTAssertEqual(quad.zoneIndex(at: CGPoint(x: 1400, y: 2000), in: area), 3)
    }
}

final class CustomLayoutTests: XCTestCase {
    func testDrawnRectSnapsToGrid() {
        // Drag from roughly 1/12 to roughly 5/12 across, top to 30% down, on a 12-step grid.
        let z = ZoneGrid.zone(from: CGPoint(x: 0.09, y: 0.02), to: CGPoint(x: 0.40, y: 0.30), steps: 12)!
        XCTAssertEqual(z.x, 1.0 / 12, accuracy: 1e-12)
        XCTAssertEqual(z.x + z.w, 5.0 / 12, accuracy: 1e-12)
        XCTAssertEqual(z.y, 0, accuracy: 1e-12)
        XCTAssertEqual(z.y + z.h, 4.0 / 12, accuracy: 1e-12)
        // Dragging backwards gives the same zone.
        XCTAssertEqual(ZoneGrid.zone(from: CGPoint(x: 0.40, y: 0.30), to: CGPoint(x: 0.09, y: 0.02), steps: 12), z)
    }

    func testDrawnRectIsClampedToScreen() {
        let z = ZoneGrid.zone(from: CGPoint(x: -0.3, y: -1), to: CGPoint(x: 1.4, y: 0.5), steps: 4)!
        XCTAssertEqual(z, UnitRect(0, 0, 1, 0.5))
    }

    func testTinyDragCollapses() {
        XCTAssertNil(ZoneGrid.zone(from: CGPoint(x: 0.5, y: 0.5), to: CGPoint(x: 0.52, y: 0.9), steps: 4))
    }

    func testNeighboursShareExactPixelEdges() {
        let a = ZoneGrid.zone(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0.34, y: 1), steps: 12)!
        let b = ZoneGrid.zone(from: CGPoint(x: 0.33, y: 0), to: CGPoint(x: 1, y: 1), steps: 12)!
        let area = CGRect(x: 0, y: 25, width: 2560, height: 1415)
        XCTAssertEqual(a.frame(in: area).maxX, b.frame(in: area).minX)
    }

    func testMoveStaysInsideAndOnGrid() {
        let z = UnitRect(0.25, 0.25, 0.5, 0.5)
        XCTAssertEqual(ZoneGrid.move(z, du: 0.9, dv: -0.9, steps: 4), UnitRect(0.5, 0, 0.5, 0.5))
        let nudged = ZoneGrid.move(z, du: 0.1, dv: 0, steps: 12)
        XCTAssertEqual(nudged.x, 4.0 / 12, accuracy: 1e-12)
    }

    func testResizeKeepsMinimumStep() {
        let z = UnitRect(0.25, 0, 0.5, 1)
        let wider = ZoneGrid.resize(z, edges: .right, to: CGPoint(x: 0.97, y: 0.5), steps: 4)
        XCTAssertEqual(wider, UnitRect(0.25, 0, 0.75, 1))
        let crushed = ZoneGrid.resize(z, edges: .left, to: CGPoint(x: 0.99, y: 0.5), steps: 4)
        XCTAssertEqual(crushed.w, 0.25, accuracy: 1e-12)
        XCTAssertEqual(crushed.x + crushed.w, 0.75, accuracy: 1e-12)
        let corner = ZoneGrid.resize(z, edges: [.top, .left], to: CGPoint(x: 0, y: 0.5), steps: 4)
        XCTAssertEqual(corner, UnitRect(0, 0.5, 0.75, 0.5))
    }

    func testOverlapDetection() {
        let zones = [UnitRect(0, 0, 0.5, 1), UnitRect(0.5, 0, 0.5, 1), UnitRect(0.25, 0.25, 0.5, 0.5)]
        XCTAssertEqual(ZoneGrid.overlapping(zones), [0, 1, 2])
        XCTAssertEqual(ZoneGrid.overlapping(Array(zones.prefix(2))), [], "touching edges are not overlaps")
    }

    func testCodableRoundTrip() throws {
        let layouts = [
            CustomLayout(name: "Editor + 2", zones: [UnitRect(0, 0, 2.0 / 3, 1), UnitRect(2.0 / 3, 0, 1.0 / 3, 0.5),
                                                     UnitRect(2.0 / 3, 0.5, 1.0 / 3, 0.5)], screens: .landscape),
            CustomLayout(name: "Tall", zones: [UnitRect(0, 0, 1, 0.6)], screens: .portrait),
        ]
        let decoded = try CustomLayout.decode(CustomLayout.encode(layouts))
        XCTAssertEqual(decoded, layouts)
    }

    func testIslandIncludesCustomLayoutsByOrientation() {
        let wide = CustomLayout(name: "Wide", zones: [UnitRect(0, 0, 0.7, 1), UnitRect(0.7, 0, 0.3, 1)], screens: .landscape)
        let tall = CustomLayout(name: "Tall", zones: [UnitRect(0, 0, 1, 0.7), UnitRect(0, 0.7, 1, 0.3)], screens: .portrait)
        let any = CustomLayout(name: "Any", zones: [UnitRect(0, 0, 1, 1)], screens: .all)
        let empty = CustomLayout(name: "Empty", zones: [], screens: .all)
        let custom = [wide, tall, any, empty]

        let land = LayoutCatalog.layouts(for: .landscape, custom: custom).map(\.name)
        XCTAssertEqual(Array(land.prefix(7)), LayoutCatalog.defaults.map(\.name), "defaults come first")
        XCTAssertEqual(Array(land.dropFirst(7)), ["Wide", "Any"])
        let port = LayoutCatalog.layouts(for: .portrait, custom: custom).map(\.name)
        XCTAssertEqual(Array(port.dropFirst(7)), ["Tall", "Any"])

        XCTAssertNotNil(LayoutCatalog.layout(id: wide.layoutID, for: .landscape, custom: custom))
        XCTAssertNil(LayoutCatalog.layout(id: wide.layoutID, for: .portrait, custom: custom))
        // Deleted custom layout: the saved id no longer resolves, so the island comes back.
        XCTAssertNil(LayoutCatalog.layout(id: wide.layoutID, for: .landscape, custom: [tall]))
    }
}

final class MultiScreenTriggerTests: XCTestCase {
    // Screen-space frames (top-left origin of the primary display), as macOS reports them
    // for a MacBook (primary, notch, 33 pt menu bar), an ultrawide to its left with the
    // Dock, a portrait monitor further left, and a display stacked above the MacBook.
    struct Display { let frame: CGRect; let visible: CGRect }
    let macBook = Display(frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                          visible: CGRect(x: 0, y: 33, width: 1512, height: 949))
    let ultrawide = Display(frame: CGRect(x: -3440, y: -85, width: 3440, height: 1440),
                            visible: CGRect(x: -3440, y: -85, width: 3440, height: 1365))
    let portrait = Display(frame: CGRect(x: -4520, y: -434, width: 1080, height: 1920),
                           visible: CGRect(x: -4520, y: -434, width: 1080, height: 1920))
    let above = Display(frame: CGRect(x: 0, y: -1440, width: 2560, height: 1440),
                        visible: CGRect(x: 0, y: -1415, width: 2560, height: 1415))

    func trigger(_ d: Display) -> CGRect {
        DragSnapResolver.layoutPickerTrigger(screen: d.frame, visible: d.visible)
    }

    func testEveryDisplayHasItsOwnTopCentreTrigger() {
        let all = [macBook, ultrawide, portrait, above]
        for d in all {
            let t = trigger(d)
            XCTAssertTrue(d.frame.contains(t), "trigger stays on its own display")
            XCTAssertEqual(t.midX, d.frame.midX, accuracy: 0.5, "centred")
            XCTAssertEqual(t.minY, d.frame.minY, "starts at the top edge")
            // Reachable just under the menu bar, where a dragged window's title bar stops.
            XCTAssertTrue(t.contains(CGPoint(x: d.frame.midX, y: d.visible.minY + 20)))
            for other in all where other.frame != d.frame {
                XCTAssertFalse(t.intersects(other.frame), "doesn't spill onto a neighbour")
            }
        }
    }

    func testBandCoversMenuBarAndNotch() {
        let t = trigger(macBook)
        XCTAssertEqual(t.height, 33 + 24)
        // A cursor stopped just below the notch / menu bar is inside.
        XCTAssertTrue(t.contains(CGPoint(x: 756, y: 40)))
        // Displays without a menu bar still get a 24 pt band.
        XCTAssertEqual(trigger(ultrawide).height, 24)
        XCTAssertEqual(trigger(portrait).minX, -4520 + (1080 - 360) / 2)
    }

    func testWidthIsClampedOnNarrowDisplays() {
        let narrow = DragSnapResolver.layoutPickerTrigger(screen: CGRect(x: 100, y: 0, width: 300, height: 600),
                                                          visible: CGRect(x: 100, y: 0, width: 300, height: 600))
        XCTAssertEqual(narrow.width, 300)
        XCTAssertEqual(narrow.minX, 100)
    }
}

final class LaterWindowTests: XCTestCase {
    let ultrawide = CGRect(x: -3440, y: -85, width: 3440, height: 1440)
    let ultrawideVisible = CGRect(x: -3440, y: -55, width: 3440, height: 1335)

    func testDwellTimes() {
        XCTAssertEqual(DwellTimes.pickLayout, 0.6)
        XCTAssertEqual(DwellTimes.clearLayout, 1.0)
        var d = HoverDwell(duration: DwellTimes.pickLayout)
        _ = d.update(target: "quad", now: 0)
        XCTAssertFalse(d.update(target: "quad", now: 0.5).fired, "0.5 s is not enough")
        XCTAssertTrue(d.update(target: "quad", now: 0.6).fired)
    }

    func testProximityIsWiderAndDeeperThanTrigger() {
        let trigger = DragSnapResolver.layoutPickerTrigger(screen: ultrawide, visible: ultrawideVisible)
        let near = DragSnapResolver.layoutGridProximity(screen: ultrawide, visible: ultrawideVisible)
        XCTAssertTrue(near.contains(trigger))
        XCTAssertEqual(near.width, 720)
        XCTAssertEqual(near.midX, ultrawide.midX, accuracy: 0.5)
        XCTAssertEqual(near.maxY, ultrawideVisible.minY + 120)
        // A cursor 100 pt under the menu bar and 300 pt off centre summons the grid...
        XCTAssertTrue(near.contains(CGPoint(x: ultrawide.midX + 300, y: ultrawideVisible.minY + 100)))
        // ...but isn't in the trigger, and the middle of the screen is in neither.
        XCTAssertFalse(trigger.contains(CGPoint(x: ultrawide.midX + 300, y: ultrawideVisible.minY + 100)))
        XCTAssertFalse(near.contains(CGPoint(x: ultrawide.midX, y: ultrawide.midY)))
    }

    func testProximityClampedOnNarrowPortrait() {
        let portrait = CGRect(x: -4520, y: -434, width: 1080, height: 1920)
        let visible = CGRect(x: -4520, y: -404, width: 1080, height: 1890)
        let near = DragSnapResolver.layoutGridProximity(screen: portrait, visible: visible)
        XCTAssertEqual(near.width, 720)
        XCTAssertTrue(portrait.contains(near))
    }

    func testOccupiedZones() {
        let rows3 = LayoutCatalog.layout(id: "rows3", for: .portrait)!
        let area = CGRect(x: 0, y: 0, width: 1080, height: 1890)
        let snappedTop = rows3.zones[0].frame(in: area)
        // An app that wouldn't shrink fully still counts for the zone it mostly covers.
        let snappedBottom = rows3.zones[2].frame(in: area).insetBy(dx: 0, dy: -20)
        let floating = CGRect(x: 100, y: 800, width: 200, height: 150) // small window inside zone 1 (630...1260)
        let occupied = rows3.occupiedZones(by: [snappedTop, floating, snappedBottom], in: area)
        XCTAssertEqual(occupied[0], 0)
        XCTAssertEqual(occupied[2], 2)
        XCTAssertEqual(occupied[1], 1, "a small window inside a zone counts as occupying it")
        XCTAssertTrue(rows3.occupiedZones(by: [], in: area).isEmpty)
    }
}

final class SpacesTests: XCTestCase {
    let editorFrame = CGRect(x: 0, y: 33, width: 756, height: 949)
    let browserFrame = CGRect(x: 756, y: 33, width: 756, height: 949)

    func testMatchingByPidAndBounds() {
        let list = [OnScreenWindow(windowID: 10, pid: 100, bounds: editorFrame),
                    OnScreenWindow(windowID: 11, pid: 200, bounds: browserFrame.insetBy(dx: 0.5, dy: 0.5))]
        XCTAssertEqual(WindowMatching.match(pid: 100, frame: editorFrame, in: list)?.windowID, 10)
        XCTAssertEqual(WindowMatching.match(pid: 200, frame: browserFrame, in: list)?.windowID, 11, "half-point rounding is tolerated")
        XCTAssertNil(WindowMatching.match(pid: 200, frame: editorFrame, in: list), "same frame, other app")
        XCTAssertNil(WindowMatching.match(pid: 100, frame: editorFrame.offsetBy(dx: 40, dy: 0), in: list))
    }

    func testOnlyMembersOnTheActiveSpaceCount() {
        // Desktop 1: editor (pid 100) + browser (pid 200). Desktop 2: terminal (pid 300) in the left half.
        let members: [String: (pid: Int32, frame: CGRect)] = [
            "editor": (100, editorFrame), "browser": (200, browserFrame), "terminal": (300, editorFrame),
        ]
        let frames = members.mapValues(\.frame)
        let pid: (String) -> Int32 = { members[$0]!.pid }
        let desktop1 = [OnScreenWindow(windowID: 1, pid: 100, bounds: editorFrame),
                        OnScreenWindow(windowID: 2, pid: 200, bounds: browserFrame)]
        let desktop2 = [OnScreenWindow(windowID: 3, pid: 300, bounds: editorFrame)]
        XCTAssertEqual(Set(WindowMatching.visible(frames, pid: pid, in: desktop1).keys), ["editor", "browser"])
        XCTAssertEqual(Set(WindowMatching.visible(frames, pid: pid, in: desktop2).keys), ["terminal"])
        // So the divider is only between editor and browser on desktop 1.
        let d = LinkedResize.dividers(frames: WindowMatching.visible(frames, pid: pid, in: desktop1))
        XCTAssertEqual(d.count, 1)
    }

    func testAssistCandidates() {
        let list = [
            OnScreenWindow(windowID: 1, pid: 100, bounds: editorFrame),
            OnScreenWindow(windowID: 2, pid: 200, bounds: browserFrame),
            OnScreenWindow(windowID: 3, pid: 999, bounds: editorFrame),                      // our own app
            OnScreenWindow(windowID: 4, pid: 300, bounds: CGRect(x: 0, y: 0, width: 1512, height: 33), layer: 25), // menu bar extra
            OnScreenWindow(windowID: 5, pid: 400, bounds: CGRect(x: 10, y: 10, width: 30, height: 30)),           // tiny
            OnScreenWindow(windowID: 6, pid: 500, bounds: editorFrame, alpha: 0),                                  // invisible
        ]
        let c = WindowMatching.assistCandidates(list, ownPID: 999, excluding: [1])
        XCTAssertEqual(c.map(\.windowID), [2])
    }

    func testSpaceChangeSuppressesDetach() {
        var guardrail = SpaceChangeGuard(grace: 1.0)
        XCTAssertTrue(guardrail.shouldDetach(isPlainMove: true, mouseButtonDown: true, now: 5))
        XCTAssertFalse(guardrail.shouldDetach(isPlainMove: true, mouseButtonDown: false, now: 5),
                       "a move nobody is dragging (app or system moved it) keeps the group")
        XCTAssertFalse(guardrail.shouldDetach(isPlainMove: false, mouseButtonDown: true, now: 5))
        guardrail.spaceDidChange(at: 10)
        XCTAssertTrue(guardrail.isSettling(at: 10.5))
        XCTAssertFalse(guardrail.shouldDetach(isPlainMove: true, mouseButtonDown: true, now: 10.5))
        XCTAssertFalse(guardrail.isSettling(at: 11.1))
        XCTAssertTrue(guardrail.shouldDetach(isPlainMove: true, mouseButtonDown: true, now: 11.1))
    }
}
