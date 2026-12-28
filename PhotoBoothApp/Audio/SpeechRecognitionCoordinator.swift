import AVFoundation
import Foundation
import Speech

enum VoicePauseReason: Hashable, Sendable {
    case tts
    case cooldown
    case capturing
    case print
    case disabled
}

/// On-device `SFSpeechRecognizer` with reference-counted pause reasons.
final class SpeechRecognitionCoordinator: @unchecked Sendable {
    var onPartialOrFinal: ((String, Bool) -> Void)?
    var onAvailabilityChanged: ((Bool) -> Void)?

    private let audioQueue = DispatchQueue(label: "com.vivitok.photobooth.speech", qos: .userInitiated)
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    private var pauseReasons = Set<VoicePauseReason>()
    private var sessionActive = false
    private var authorized = false
    private var retryStartWorkItem: DispatchWorkItem?

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                let ok = status == .authorized
                continuation.resume(returning: ok)
            }
        }
    }

    func markAuthorized(_ value: Bool) {
        authorized = value
    }

    func setSessionActive(_ active: Bool) {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.sessionActive = active
            if active {
                self.refreshListening()
            } else {
                self.stopEngineLocked()
            }
        }
    }

    func pause(_ reason: VoicePauseReason) {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.pauseReasons.insert(reason)
            self.refreshListening()
        }
    }

    func resume(_ reason: VoicePauseReason) {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.pauseReasons.remove(reason)
            self.refreshListening()
        }
    }

    func teardown() {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.sessionActive = false
            self.pauseReasons.removeAll()
            self.cancelRetryStartLocked()
            self.stopEngineLocked()
        }
    }

    func restartListening() {
        audioQueue.async { [weak self] in
            guard let self else { return }
            self.stopEngineLocked()
            self.refreshListening()
        }
    }

    private func shouldListen() -> Bool {
        sessionActive && authorized && pauseReasons.isEmpty && (recognizer?.isAvailable ?? false)
    }

    private func refreshListening() {
        if shouldListen() {
            startEngineLocked()
        } else {
            stopEngineLocked()
        }
    }

    private func startEngineLocked() {
        guard recognitionTask == nil else { return }
        guard let recognizer, recognizer.isAvailable else {
            onAvailabilityChanged?(false)
            return
        }
        onAvailabilityChanged?(true)

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest?.shouldReportPartialResults = true
        if #available(iOS 13, *) {
            recognitionRequest?.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        }
        recognitionRequest?.taskHint = .search

        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.reset()

        var inputNode = audioEngine.inputNode
        inputNode.removeTap(onBus: 0)
        var resolvedFormat = inputNode.outputFormat(forBus: 0)

        if resolvedFormat.sampleRate == 0 || resolvedFormat.channelCount == 0 {
            // Simulator: prime hardware format after session is active.
            audioEngine.prepare()
            try? audioEngine.start()
            audioEngine.stop()
            audioEngine.reset()
            inputNode = audioEngine.inputNode
            inputNode.removeTap(onBus: 0)
            resolvedFormat = inputNode.outputFormat(forBus: 0)
        }

        guard resolvedFormat.sampleRate > 0, resolvedFormat.channelCount > 0 else {
            onAvailabilityChanged?(false)
            recognitionRequest = nil
            scheduleRetryStartLocked()
            return
        }

        cancelRetryStartLocked()

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: resolvedFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            onAvailabilityChanged?(false)
            stopEngineLocked()
            scheduleRetryStartLocked()
            return
        }

        recognitionTask = recognizer.recognitionTask(with: recognitionRequest!) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let text = result.bestTranscription.formattedString
                self.onPartialOrFinal?(text, result.isFinal)
            }
            if error != nil || (result?.isFinal == true) {
                self.audioQueue.async {
                    self.restartAfterFinalLocked()
                }
            }
        }
    }

    private func restartAfterFinalLocked() {
        stopEngineLocked()
        if shouldListen() {
            startEngineLocked()
        }
    }

    private func stopEngineLocked() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
    }

    private func scheduleRetryStartLocked() {
        guard shouldListen() else { return }
        cancelRetryStartLocked()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard self.shouldListen(), self.recognitionTask == nil else { return }
            self.startEngineLocked()
        }
        retryStartWorkItem = work
        audioQueue.asyncAfter(deadline: .now() + 0.75, execute: work)
    }

    private func cancelRetryStartLocked() {
        retryStartWorkItem?.cancel()
        retryStartWorkItem = nil
    }
}