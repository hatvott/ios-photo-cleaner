import XCTest
import CoreGraphics
@testable import PhotoCleanerCore

final class DragSelectionTests: XCTestCase {
    /// Lưới 3 cột x 3 hàng, ô 100 pt, cách nhau 10 pt: a b c / d e f / g h i.
    private var frames: [(id: String, frame: CGRect)] {
        let ids = ["a", "b", "c", "d", "e", "f", "g", "h", "i"]
        return ids.enumerated().map { i, id in
            (id, CGRect(x: CGFloat(i % 3) * 110, y: CGFloat(i / 3) * 110, width: 100, height: 100))
        }
    }

    func testDiagonalDragTouchesDiagonalCells() {
        let ids = DragSelection.touchedIds(frames: frames, path: [CGPoint(x: 50, y: 50), CGPoint(x: 270, y: 270)])
        XCTAssertEqual(ids, ["a", "e", "i"])
    }

    func testFastHorizontalDragDoesNotSkipCells() {
        let ids = DragSelection.touchedIds(frames: frames, path: [CGPoint(x: 10, y: 50), CGPoint(x: 290, y: 50)])
        XCTAssertEqual(ids, ["a", "b", "c"])
    }

    func testGapOnlyTouchesNothing() {
        XCTAssertTrue(DragSelection.touchedIds(frames: frames, path: [CGPoint(x: 105, y: 50)]).isEmpty)
    }

    func testEligibleSkipsKeepersAndFavorites() {
        XCTAssertEqual(DragSelection.eligible(ids: ["a", "b", "c"], blocked: ["b"]), ["a", "c"])
    }
}
