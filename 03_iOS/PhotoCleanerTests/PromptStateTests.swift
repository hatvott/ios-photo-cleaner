import XCTest
@testable import PhotoCleaner

@MainActor
final class PromptStateTests: XCTestCase {
    private func make() -> PromptState {
        PromptState(defaults: UserDefaults(suiteName: "prompt.\(UUID().uuidString)")!)
    }

    func testReviewThenSupportOnlyOnce() {
        let p = make()
        XCTAssertEqual(p.recordSuccessfulDeletion(), .review)
        XCTAssertEqual(p.recordSuccessfulDeletion(), .support)
        for _ in 0..<5 { XCTAssertNil(p.recordSuccessfulDeletion()) }
        XCTAssertEqual(p.deletionRuns, 7)
    }

    func testStatePersists() {
        let d = UserDefaults(suiteName: "prompt.\(UUID().uuidString)")!
        XCTAssertEqual(PromptState(defaults: d).recordSuccessfulDeletion(), .review)
        XCTAssertEqual(PromptState(defaults: d).recordSuccessfulDeletion(), .support)
        XCTAssertNil(PromptState(defaults: d).recordSuccessfulDeletion())
    }
}
