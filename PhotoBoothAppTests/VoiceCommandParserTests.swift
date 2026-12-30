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
        complimentTags: VoiceParseContext.defaultComplimentTags,
        setupStep: nil,
        setupChoiceLabels: [],
        setupAliases: [:]
    )

    private var setupContext: VoiceParseContext {
        VoiceParseContext(
            orderedSlotIds: [],
            styleAliases: [:],
            complimentTags: VoiceParseContext.defaultComplimentTags,
            setupStep: .captureMode,
            setupChoiceLabels: ["Single 4×6 Postcard", "4×6 Multi-Photo Grid"],
            setupAliases: [
                "postcard": "mode-single_4x6",
                "grid": "mode-grid_4x6",
                "option 1": "mode-single_4x6",
            ]
        )
    }

    func testFramingSnapPhrases() {
        for phrase in ["take photo", "Snap please", "ready", "capture", "capture photo"] {
            let intent = parser.parse(text: phrase, state: .framing, context: context)
            XCTAssertEqual(intent, .snap, "Expected snap for \(phrase)")
        }
    }

    func testFramingIgnoresCancel() {
        XCTAssertEqual(parser.parse(text: "cancel", state: .framing, context: context), .none)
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

    func testBeginEditOnCompositeReview() {
        XCTAssertEqual(
            parser.parse(text: "edit", state: .reviewEdit, context: context),
            .beginEdit
        )
    }

    func testCommitSlotEditWhileEditing() {
        var editing = context
        editing.isEditingSlot = true
        XCTAssertEqual(
            parser.parse(text: "done editing", state: .reviewEdit, context: editing),
            .commitSlotEdit
        )
        XCTAssertEqual(
            parser.parse(text: "cancel", state: .reviewEdit, context: editing),
            .cancelSlotEdit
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

    func testSessionSetupAliases() {
        let intent = parser.parse(
            text: "postcard",
            state: .sessionSetup(.captureMode),
            context: setupContext
        )
        XCTAssertEqual(intent, .selectSetupChoice(choiceId: "mode-single_4x6"))
    }

    func testSessionSetupBack() {
        XCTAssertEqual(
            parser.parse(text: "go back", state: .sessionSetup(.template), context: setupContext),
            .setupBack
        )
    }

    func testPoseGalleryContinue() {
        var poseContext = setupContext
        poseContext.setupStep = .pose
        XCTAssertEqual(
            parser.parse(text: "continue", state: .sessionSetup(.pose), context: poseContext),
            .continuePoseGallery
        )
    }

    func testRoundCompleteIntents() {
        XCTAssertEqual(
            parser.parse(text: "take more", state: .roundComplete, context: context),
            .takeMorePhotos
        )
        XCTAssertEqual(
            parser.parse(text: "yes", state: .roundComplete, context: context),
            .takeMorePhotos
        )
        XCTAssertEqual(
            parser.parse(text: "no", state: .roundComplete, context: context),
            .finishSharing
        )
        XCTAssertEqual(
            parser.parse(text: "download", state: .roundComplete, context: context),
            .finishSharing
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