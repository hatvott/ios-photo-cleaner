import XCTest
@testable import PhotoCleanerCore

final class DocumentClassifierTests: XCTestCase {
    private func sig(_ labels: [(String, Float)] = [], chars: Int = 0, w: Int = 4032, h: Int = 3024, shot: Bool = false) -> DocumentSignals {
        DocumentSignals(labels: labels.map { (name: $0.0, confidence: $0.1) }, textCharCount: chars,
                        pixelWidth: w, pixelHeight: h, isScreenshot: shot)
    }

    func testReceipt() { XCTAssertEqual(DocumentClassifier.classify(sig([("receipt", 0.8)], chars: 200)), .receipt) }
    func testReceiptLowConfidenceNil() { XCTAssertNil(DocumentClassifier.classify(sig([("receipt", 0.3)], chars: 200))) }
    func testDocumentNeedsText() {
        XCTAssertEqual(DocumentClassifier.classify(sig([("document", 0.9)], chars: 300)), .document)
        XCTAssertNil(DocumentClassifier.classify(sig([("document", 0.9)], chars: 10)))
    }
    func testScreenshotExcluded() { XCTAssertNil(DocumentClassifier.classify(sig([("receipt", 0.9)], chars: 300, shot: true))) }
    func testChatBySize() { XCTAssertEqual(DocumentClassifier.classify(sig(w: 1280, h: 960)), .chat) }
    func testBigCameraPhotoNotChat() { XCTAssertNil(DocumentClassifier.classify(sig(w: 4032, h: 3024))) }
    func testChatSizeWithLotsOfTextNotChat() { XCTAssertNil(DocumentClassifier.classify(sig(chars: 500, w: 1280, h: 960))) }
}
