import XCTest
@testable import PhotoCleanerCore

private struct SeqRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
}

final class GameLogicTests: XCTestCase {
    func testPickerNeverRepeatsThreeTimes() {
        var rng = SeqRNG(state: 7)
        var picker = GamePicker()
        var seq: [GameKind] = []
        for _ in 0..<500 { seq.append(picker.next(using: &rng)) }
        for i in 2..<seq.count { XCTAssertFalse(seq[i] == seq[i - 1] && seq[i] == seq[i - 2]) }
        XCTAssertTrue(seq.contains(.memory) && seq.contains(.swipe))
    }

    func testPickerForcesOtherAfterTwoSame() {
        var rng = SeqRNG(state: 1)
        var picker = GamePicker(history: [.swipe, .swipe])
        for _ in 0..<20 {
            var p = GamePicker(history: [.swipe, .swipe])
            XCTAssertEqual(p.next(using: &rng), .memory)
        }
        _ = picker.next(using: &rng)
    }

    func testScanGate() {
        XCTAssertNil(ScanGate.remainingSeconds(elapsed: 2, processedFraction: 0.1))
        XCTAssertNil(ScanGate.remainingSeconds(elapsed: 10, processedFraction: 0))
        XCTAssertEqual(ScanGate.remainingSeconds(elapsed: 10, processedFraction: 0.25) ?? 0, 30, accuracy: 0.001)
        XCTAssertTrue(ScanGate.shouldOffer(elapsed: 10, processedFraction: 0.25))
        XCTAssertFalse(ScanGate.shouldOffer(elapsed: 10, processedFraction: 0.8)) // còn 2,5 giây
        XCTAssertFalse(ScanGate.shouldOffer(elapsed: 10, processedFraction: 1))
    }

    func testMemoryMatchAndMismatch() {
        var rng = SeqRNG(state: 3)
        var game = MemoryGameEngine(pairCount: 6, using: &rng)
        XCTAssertEqual(game.cards.count, 12)
        let a = 0
        let b = game.cards.indices.first { $0 != a && game.cards[$0].pairId == game.cards[a].pairId }!
        let c = game.cards.indices.first { game.cards[$0].pairId != game.cards[a].pairId }!
        XCTAssertEqual(game.flip(a), .first)
        XCTAssertEqual(game.flip(a), .ignored)
        XCTAssertEqual(game.flip(c), .mismatch)
        XCTAssertEqual(game.flip(b), .ignored) // chờ úp lại
        game.resolveMismatch()
        XCTAssertFalse(game.cards[a].isFaceUp)
        XCTAssertEqual(game.flip(a), .first)
        XCTAssertEqual(game.flip(b), .match)
        XCTAssertEqual(game.steps, 2)
        XCTAssertTrue(game.cards[a].isMatched && game.cards[b].isMatched)
    }

    func testMemoryCompletes() {
        var rng = SeqRNG(state: 9)
        var game = MemoryGameEngine(pairCount: 6, using: &rng)
        for p in 0..<6 {
            let idx = game.cards.indices.filter { game.cards[$0].pairId == p }
            _ = game.flip(idx[0]); XCTAssertEqual(game.flip(idx[1]), .match)
        }
        XCTAssertTrue(game.isComplete)
        XCTAssertEqual(game.steps, 6)
    }

    func testSwipeScoreMarkedAndTimeout() {
        var g = SwipeGameEngine(ids: ["a", "b", "a", "c"], duration: 30)
        XCTAssertEqual(g.decide(.delete), "a")
        XCTAssertEqual(g.decide(.keep), "b")
        g.tick(29)
        XCTAssertFalse(g.isFinished)
        g.tick(5)
        XCTAssertTrue(g.isFinished)
        XCTAssertNil(g.decide(.delete))
        XCTAssertEqual(g.score, 2)
        XCTAssertEqual(g.marked, ["a"])
        XCTAssertEqual(g.remaining, 0)
    }

    func testSwipeFinishesWhenOutOfPhotos() {
        var g = SwipeGameEngine(ids: ["a"])
        g.decide(.keep)
        XCTAssertTrue(g.isFinished)
        XCTAssertNil(g.current)
    }

    func testStatsStreakAndRecords() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let d0 = Date(timeIntervalSince1970: 1_800_000_000)
        var s = GameStats()
        s.recordPlay(on: d0, calendar: cal); XCTAssertEqual(s.streakDays, 1)
        s.recordPlay(on: d0.addingTimeInterval(3600), calendar: cal); XCTAssertEqual(s.streakDays, 1)
        s.recordPlay(on: d0.addingTimeInterval(86_400), calendar: cal); XCTAssertEqual(s.streakDays, 2)
        s.recordPlay(on: d0.addingTimeInterval(86_400 * 4), calendar: cal); XCTAssertEqual(s.streakDays, 1)
        XCTAssertTrue(s.recordMemory(steps: 20)); XCTAssertFalse(s.recordMemory(steps: 25)); XCTAssertTrue(s.recordMemory(steps: 15))
        XCTAssertEqual(s.bestMemorySteps, 15)
        XCTAssertTrue(s.recordSwipe(score: 10)); XCTAssertFalse(s.recordSwipe(score: 10))
        let data = try! JSONEncoder().encode(s)
        XCTAssertEqual(try! JSONDecoder().decode(GameStats.self, from: data), s)
    }
}
