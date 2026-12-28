import AVFoundation
import AudioToolbox
import Foundation

/// Offline spoken prompts and session-start chime via `AVSpeechSynthesizer`.
final class PromptSpeaker: NSObject, @unchecked Sendable {
    var onSpeechStarted: (() -> Void)?
    var onSpeechFinished: (() -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let lock = NSLock()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func playSessionChime() {
        DispatchQueue.main.async {
            AudioServicesPlaySystemSound(1103)
        }
    }

    func speak(_ text: String) {
        lock.lock()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0.05
        synthesizer.speak(utterance)
        lock.unlock()
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}

extension PromptSpeaker: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        onSpeechStarted?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        onSpeechFinished?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        onSpeechFinished?()
    }
}