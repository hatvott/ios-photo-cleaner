import XCTest
@testable import PhotoCleanerCore

final class SwipeDeckTests: XCTestCase {
    func testDecideAdvancesAndReportsSelection() {
        var deck = SwipeDeck(ids: ["a", "b", "a"])
        XCTAssertEqual(deck.count, 2)
        XCTAssertEqual(deck.decide(.delete, wasSelected: false), SwipeDeck.Change(id: "a", isSelected: true))
        XCTAssertEqual(deck.decide(.keep, wasSelected: true), SwipeDeck.Change(id: "b", isSelected: false))
        XCTAssertNil(deck.current)
        XCTAssertNil(deck.decide(.delete, wasSelected: false))
        XCTAssertEqual(deck.markedCount, 1)
    }

    func testUndoRestoresPreviousSelectionInReverseOrder() {
        var deck = SwipeDeck(ids: ["a", "b"])
        _ = deck.decide(.keep, wasSelected: true) // ảnh được tick sẵn, vuốt giữ
        _ = deck.decide(.delete, wasSelected: false)
        XCTAssertEqual(deck.undo(), SwipeDeck.Change(id: "b", isSelected: false))
        XCTAssertEqual(deck.current, "b")
        XCTAssertEqual(deck.undo(), SwipeDeck.Change(id: "a", isSelected: true))
        XCTAssertEqual(deck.current, "a")
        XCTAssertFalse(deck.canUndo)
        XCTAssertNil(deck.undo())
    }

    func testPruneRemovesDeletedPhotosAndKeepsPosition() {
        var deck = SwipeDeck(ids: ["a", "b", "c", "d"])
        _ = deck.decide(.delete, wasSelected: false)
        _ = deck.decide(.keep, wasSelected: false)
        deck.prune { $0 != "a" && $0 != "d" }
        XCTAssertEqual(deck.count, 2)
        XCTAssertEqual(deck.reviewedCount, 1)
        XCTAssertEqual(deck.current, "c")
        XCTAssertEqual(deck.undo(), SwipeDeck.Change(id: "b", isSelected: false))
        XCTAssertNil(deck.undo())
    }

    func testEmptyDeck() {
        var deck = SwipeDeck(ids: [])
        XCTAssertNil(deck.current)
        XCTAssertNil(deck.decide(.delete, wasSelected: false))
    }
}
