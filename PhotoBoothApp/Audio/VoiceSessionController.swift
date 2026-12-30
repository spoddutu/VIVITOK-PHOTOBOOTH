import AVFoundation
import Foundation
import Observation
import UIKit

/// Facade for session-scoped voice: audio session, TTS, and on-device recognition.
@Observable
@MainActor
final class VoiceSessionController {
    private(set) var displayStatus: VoiceListeningDisplayStatus = .off
    private(set) var lastHeardPhrase: String?

    var onRecognizedText: ((String, Bool) -> Void)?

    private let speaker = PromptSpeaker()
    private let speechCoordinator = SpeechRecognitionCoordinator()
    private let parser = VoiceCommandParser()
    private var activeSessionId: UUID?
    private var cooldownTask: Task<Void, Never>?
    private var audioSessionTeardownTask: Task<Void, Never>?
    private var routeObserver: NSObjectProtocol?

    private var pauseReasons = Set<VoicePauseReason>()
    private var speechEngineAvailable = false
    private var boothState: BoothState = .idle
    private var voiceEnabled = true

    static let postTTSCooldownMs: UInt64 = 300

    init() {
        wireSpeaker()
        wireSpeech()
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.ensureListeningReady()
            }
        }
    }

    func stopObservingRouteChanges() {
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
            self.routeObserver = nil
        }
    }

    func parse(text: String, state: BoothState, context: VoiceParseContext) -> VoiceIntent {
        parser.parse(text: text, state: state, context: context)
    }

    func startSession(sessionId: UUID, voiceEnabled: Bool) async {
        self.voiceEnabled = voiceEnabled
        guard voiceEnabled else {
            displayStatus = .off
            return
        }

        activeSessionId = sessionId
        pauseReasons.removeAll()
        cancelCooldown()

        let speechOK = await speechCoordinator.requestAuthorization()
        speechCoordinator.markAuthorized(speechOK)

        let micOK = await Self.requestMicrophonePermission()
        guard speechOK, micOK else {
            displayStatus = .off
            return
        }

        if let audioSessionTeardownTask {
            await audioSessionTeardownTask.value
            self.audioSessionTeardownTask = nil
        }

        do {
            try await AudioSessionConfigurator.configureForVoice()
        } catch {
            displayStatus = .off
            return
        }

        speaker.playSessionChime()
        speechCoordinator.setSessionActive(true)
        speechCoordinator.restartListening()
        refreshDisplayStatus()
    }

    func teardown() {
        cancelCooldown()
        pauseReasons.removeAll()
        activeSessionId = nil
        speechCoordinator.teardown()
        speaker.stopSpeaking()
        audioSessionTeardownTask = Task {
            await AudioSessionConfigurator.deactivate()
        }
        displayStatus = .off
        lastHeardPhrase = nil
    }

    func sync(boothState: BoothState, voiceEnabled: Bool) {
        self.boothState = boothState
        self.voiceEnabled = voiceEnabled

        guard activeSessionId != nil, voiceEnabled else {
            if boothState == .idle {
                teardown()
            }
            return
        }

        if case .capturing = boothState {
            pause(.capturing)
        } else {
            resume(.capturing)
        }

        if boothState == .idle {
            teardown()
        } else {
            refreshDisplayStatus()
        }
    }

    func pauseForPrint() {
        pause(.print)
    }

    func resumeAfterPrint() {
        resume(.print)
    }

    func setDisabled(_ disabled: Bool) {
        if disabled {
            pause(.disabled)
        } else {
            resume(.disabled)
        }
        refreshDisplayStatus()
    }

    func speakGuestHint(_ text: String) {
        guard activeSessionId != nil, voiceEnabled, !text.isEmpty else { return }
        speaker.speak(text)
    }

    /// Spoken countdown for every capture (touch, voice, or auto-capture); not gated on voice commands toggle.
    func announceCaptureCountdown(eachTick: @escaping (Int) -> Void) async {
        guard activeSessionId != nil else { return }
        guard !Task.isCancelled else { return }
        await speaker.speakAndWait("Smile")
        for remaining in [3, 2, 1] {
            guard !Task.isCancelled else { return }
            eachTick(remaining)
            await speaker.speakAndWait("\(remaining)")
        }
    }

    func cancelCaptureAnnouncement() {
        speaker.stopSpeaking()
    }

    /// Re-apply voice audio session and restart recognition (after camera start or setup step changes).
    func ensureListeningReady() async {
        guard activeSessionId != nil, voiceEnabled else { return }
        do {
            try await AudioSessionConfigurator.configureForVoice()
        } catch {
            speechEngineAvailable = false
            refreshDisplayStatus()
            return
        }
        speechCoordinator.restartListening()
        refreshDisplayStatus()
    }

    // MARK: - Private

    private func wireSpeaker() {
        speaker.onSpeechStarted = { [weak self] in
            Task { @MainActor in self?.pause(.tts) }
        }
        speaker.onSpeechFinished = { [weak self] in
            Task { @MainActor in self?.handleTTSFinished() }
        }
    }

    private func wireSpeech() {
        speechCoordinator.onPartialOrFinal = { [weak self] text, isFinal in
            Task { @MainActor in
                self?.lastHeardPhrase = text
                self?.onRecognizedText?(text, isFinal)
            }
        }
        speechCoordinator.onAvailabilityChanged = { [weak self] available in
            Task { @MainActor in
                self?.speechEngineAvailable = available
                self?.refreshDisplayStatus()
            }
        }
    }

    private func handleTTSFinished() {
        resume(.tts)
        pause(.cooldown)
        cancelCooldown()
        cooldownTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Self.postTTSCooldownMs))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.resume(.cooldown)
            }
        }
    }

    private func pause(_ reason: VoicePauseReason) {
        pauseReasons.insert(reason)
        speechCoordinator.pause(reason)
        refreshDisplayStatus()
    }

    private func resume(_ reason: VoicePauseReason) {
        pauseReasons.remove(reason)
        speechCoordinator.resume(reason)
        refreshDisplayStatus()
    }

    private func refreshDisplayStatus() {
        guard activeSessionId != nil, voiceEnabled else {
            displayStatus = .off
            return
        }
        if pauseReasons.isEmpty, speechEngineAvailable {
            displayStatus = .listening
        } else {
            displayStatus = .paused
        }
    }

    private func cancelCooldown() {
        cooldownTask?.cancel()
        cooldownTask = nil
        pauseReasons.remove(.cooldown)
    }

    private static func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}