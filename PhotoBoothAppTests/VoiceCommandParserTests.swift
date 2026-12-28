import XCTest
@testable import PhotoBoothApp

final class VoiceCommandParserTests: XCTestCase {
    private let parser = VoiceCommandParser()
    private let context = VoiceParseContext(
        orderedSlotIds: ["slot_a", "slot_b", "slot_c"],
        styleAliases: [
            "noir": "ci-noir",
            "black and white": "ci-noir",
            "vintage": "ci-sepia",
        ],
        complimentTags: VoiceParseContext.defaultComplimentTags
    )

    func testFramingSnapPhrases() {
        for phrase in ["take photo", "Snap please", "ready"] {
            let intent = parser.parse(text: phrase, state: .framing, context: context)
            XCTAssertEqual(intent, .snap, "Expected snap for \(phrase)")
        }
    }

    func testFramingCancel() {
        XCTAssertEqual(parser.parse(text: "cancel", state: .framing, context: context), .cancel)
    }

    func testCapturingIgnoresCommands() {
        XCTAssertEqual(
            parser.parse(text: "snap", state: .capturing(.countdown(remaining: 2)), context: context),
            .none
        )
    }

    func testRetakeSlot() {
        XCTAssertEqual(
            parser.parse(text: "retake slot 2", state: .reviewEdit, context: context),
            .retake(slotNumber: 2)
        )
    }

    func testLooksGood() {
        XCTAssertEqual(
            parser.parse(text: "looks good", state: .reviewEdit, context: context),
            .looksGood
        )
    }

    func testStyleAlias() {
        XCTAssertEqual(
            parser.parse(text: "black and white", state: .reviewEdit, context: context),
            .selectStyle(id: "ci-noir")
        )
    }

    func testPrintShareFinish() {
        XCTAssertEqual(
            parser.parse(text: "finish", state: .printShare, context: context),
            .finishSession
        )
        XCTAssertEqual(
            parser.parse(text: "print", state: .printShare, context: context),
            .printCopies(1)
        )
    }

    func testFeedbackStarsAndTag() {
        XCTAssertEqual(
            parser.parse(text: "five stars", state: .feedback, context: context),
            .setRating(5)
        )
        XCTAssertEqual(
            parser.parse(text: "fun props", state: .feedback, context: context),
            .addTag("Fun props!")
        )
    }
}