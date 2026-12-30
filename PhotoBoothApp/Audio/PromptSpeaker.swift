import AVFoundation
import AudioToolbox
import Foundation

/// Offline spoken prompts and session-start chime via `AVSpeechSynthesizer`.
final class PromptSpeaker: NSObject, @unchecked Sendable {
    var onSpeechStarted: (() -> Void)?
    var onSpeechFinished: (() -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var utteranceContinuation: CheckedContinuation<Void, Never>?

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
        enqueueSpeak(text, waitForFinish: false)
    }

    /// Speaks one phrase and suspends until synthesis finishes or `stopSpeaking()` is called.
    func speakAndWait(_ text: String) async {
        await withCheckedContinuation { continuation in
            enqueueSpeak(text, waitForFinish: true, continuation: continuation)
        }
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        resumeUtteranceWait()
    }

    private func enqueueSpeak(
        _ text: String,
        waitForFinish: Bool,
        continuation: CheckedContinuation<Void, Never>? = nil
    ) {
        lock.lock()
        if waitForFinish {
            utteranceContinuation = continuation
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0.05
        synthesizer.speak(utterance)
        lock.unlock()
    }

    private func resumeUtteranceWait() {
        lock.lock()
        let continuation = utteranceContinuation
        utteranceContinuation = nil
        lock.unlock()
        continuation?.resume()
    }
}

extension PromptSpeaker: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        onSpeechStarted?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        resumeUtteranceWait()
        onSpeechFinished?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        resumeUtteranceWait()
        onSpeechFinished?()
    }
}