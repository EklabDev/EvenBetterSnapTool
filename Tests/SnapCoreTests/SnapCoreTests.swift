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
