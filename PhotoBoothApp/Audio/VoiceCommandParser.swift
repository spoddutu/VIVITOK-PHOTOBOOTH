import Foundation

/// Maps normalized speech to intents per `BoothState` (requirements §2.C).
struct VoiceCommandParser: Sendable {
    func parse(text: String, state: BoothState, context: VoiceParseContext) -> VoiceIntent {
        let phrase = VoiceParseContext.normalize(text)
        guard !phrase.isEmpty else { return .none }

        switch state {
        case .idle:
            return .none
        case .sessionSetup:
            return parseSessionSetup(phrase, context: context)
        case .framing:
            return parseFraming(phrase)
        case .capturing:
            return .none
        case .reviewEdit:
            return parseReviewEdit(phrase, context: context)
        case .roundComplete:
            return parseRoundComplete(phrase)
        case .printShare:
            return parsePrintShare(phrase)
        case .feedback:
            return parseFeedback(phrase, context: context)
        }
    }

    private func parseSessionSetup(_ phrase: String, context: VoiceParseContext) -> VoiceIntent {
        if matches(phrase, any: ["cancel", "stop", "exit", "never mind", "nevermind"]) {
            return .cancel
        }
        if context.setupStep == .pose {
            if matches(phrase, any: ["next pose", "next", "swipe"]) {
                return .poseGalleryNext
            }
            if matches(phrase, any: ["previous pose", "previous", "go back pose"]) {
                return .poseGalleryPrevious
            }
            if matches(phrase, any: ["continue", "start photos", "take photos", "ready", "start"]) {
                return .continuePoseGallery
            }
        }
        if matches(phrase, any: ["back", "go back", "previous"]) {
            return .setupBack
        }
        if let choiceId = matchSetupChoice(phrase, context: context) {
            return .selectSetupChoice(choiceId: choiceId)
        }
        return .none
    }

    private func matchSetupChoice(_ phrase: String, context: VoiceParseContext) -> String? {
        if let exact = context.setupAliases[phrase] { return exact }
        let sorted = context.setupAliases.keys.sorted { $0.count > $1.count }
        for key in sorted where phrase.contains(key) {
            return context.setupAliases[key]
        }
        return nil
    }

    private func parseFraming(_ phrase: String) -> VoiceIntent {
        if matches(
            phrase,
            any: [
                "take photo", "take picture", "take a photo",
                "snap", "capture", "capture photo",
                "ready", "cheese",
            ]
        ) {
            return .snap
        }
        return .none
    }

    private func parseReviewEdit(_ phrase: String, context: VoiceParseContext) -> VoiceIntent {
        if context.isEditingSlot {
            if matches(phrase, any: ["done editing", "done", "apply", "save"]) {
                return .commitSlotEdit
            }
            if matches(phrase, any: ["cancel", "discard", "never mind", "nevermind"]) {
                return .cancelSlotEdit
            }
            if matches(phrase, any: ["auto enhance", "autoenhance", "enhance", "auto fix"]) {
                return .autoEnhance
            }
            if matches(phrase, any: ["undo"]) {
                return .undo
            }
            if let styleId = matchStyle(phrase, context: context) {
                return .selectStyle(id: styleId)
            }
            return .none
        }

        if context.isAnimatedRoundReview {
            if matches(phrase, any: ["retake", "again", "do over", "redo"]) {
                return .retake(slotNumber: 1)
            }
            if matches(phrase, any: ["looks good", "look good", "next", "continue"]) {
                return .looksGood
            }
            return .none
        }

        if let slot = retakeSlotNumber(from: phrase) {
            return .retake(slotNumber: slot)
        }
        if matches(phrase, any: ["edit", "edit photo", "adjust photo"]) {
            return .beginEdit
        }
        if matches(phrase, any: ["looks good", "look good", "next", "continue"]) {
            return .looksGood
        }
        if matches(phrase, any: ["auto enhance", "autoenhance", "enhance", "auto fix"]) {
            return .autoEnhance
        }
        if matches(phrase, any: ["undo"]) {
            return .undo
        }
        if let styleId = matchStyle(phrase, context: context) {
            return .selectStyle(id: styleId)
        }
        return .none
    }

    private func parseRoundComplete(_ phrase: String) -> VoiceIntent {
        if matchesAffirmativeMorePhotos(phrase) {
            return .takeMorePhotos
        }
        if matchesNegativeOrShare(phrase) {
            return .finishSharing
        }
        return .none
    }

    private func matchesAffirmativeMorePhotos(_ phrase: String) -> Bool {
        if matches(phrase, any: [
            "more photos", "more pictures", "more pics", "take more", "another photo", "one more", "another",
        ]) {
            return true
        }
        if phrase == "more" || phrase == "yes" || phrase == "yeah" || phrase == "yep" || phrase == "sure" || phrase == "please" {
            return true
        }
        return false
    }

    private func matchesNegativeOrShare(_ phrase: String) -> Bool {
        if phrase == "no" || phrase == "nope" || phrase == "not now" {
            return true
        }
        return matches(phrase, any: ["download", "share", "qr", "print", "done", "finish"])
    }

    private func parsePrintShare(_ phrase: String) -> VoiceIntent {
        if matches(phrase, any: ["print one more", "one more print", "another print"]) {
            return .printCopies(1)
        }
        if matches(phrase, any: ["print", "print it", "print photo", "print please"]) {
            return .printCopies(1)
        }
        if matches(phrase, any: ["finish", "done", "all done", "im done", "i am done"]) {
            return .finishSession
        }
        return .none
    }

    private func parseFeedback(_ phrase: String, context: VoiceParseContext) -> VoiceIntent {
        if let rating = rating(from: phrase) {
            return .setRating(rating)
        }
        for tag in context.complimentTags {
            if phrase.contains(VoiceParseContext.normalize(tag)) {
                return .addTag(tag)
            }
        }
        if matches(phrase, any: ["finish", "done", "all done", "submit"]) {
            return .finishSession
        }
        return .none
    }

    private func matches(_ phrase: String, any candidates: [String]) -> Bool {
        candidates.contains { phrase == $0 || phrase.contains($0) }
    }

    private func retakeSlotNumber(from phrase: String) -> Int? {
        if phrase.contains("retake") {
            let tokens = phrase.split(separator: " ")
            if let last = tokens.last, let n = Int(last) { return n }
            if let idx = tokens.firstIndex(of: "slot"), idx + 1 < tokens.count,
               let n = Int(tokens[idx + 1]) {
                return n
            }
        }
        return nil
    }

    private func rating(from phrase: String) -> Int? {
        let wordMap: [String: Int] = [
            "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
            "1": 1, "2": 2, "3": 3, "4": 4, "5": 5,
        ]
        if phrase.contains("star") {
            for (word, value) in wordMap {
                if phrase.contains(word) { return value }
            }
        }
        if phrase == "five stars" || phrase.contains("five star") { return 5 }
        if phrase == "four stars" || phrase.contains("four star") { return 4 }
        if phrase == "three stars" || phrase.contains("three star") { return 3 }
        if phrase == "two stars" || phrase.contains("two star") { return 2 }
        if phrase == "one star" || phrase.contains("one star") { return 1 }
        return nil
    }

    private func matchStyle(_ phrase: String, context: VoiceParseContext) -> String? {
        if let exact = context.styleAliases[phrase] { return exact }
        let sortedKeys = context.styleAliases.keys.sorted { $0.count > $1.count }
        for key in sortedKeys where phrase.contains(key) {
            return context.styleAliases[key]
        }
        return nil
    }
}