import AVFoundation
import Foundation

/// Configures kiosk audio for Anker USB with iPad fallback on route changes.
enum AudioSessionConfigurator {
    static func configureForVoice() async throws {
        try await Task.detached(priority: .userInitiated) {
            try configureForVoiceOnBackgroundQueue()
        }.value
    }

    static func deactivate() async {
        await Task.detached(priority: .userInitiated) {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }.value
    }

    static func preferExternalUSBInput() async throws {
        try await Task.detached(priority: .userInitiated) {
            try preferExternalUSBInputOnBackgroundQueue()
        }.value
    }

    private static func configureForVoiceOnBackgroundQueue() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
        )
        try session.setPreferredSampleRate(44_100)
        try session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        try preferExternalUSBInputOnBackgroundQueue()
    }

    private static func preferExternalUSBInputOnBackgroundQueue() throws {
        let session = AVAudioSession.sharedInstance()
        let inputs = session.availableInputs ?? []
        if let usb = inputs.first(where: { $0.portType == .usbAudio }) {
            try session.setPreferredInput(usb)
        } else if let builtIn = inputs.first(where: { $0.portType == .builtInMic }) {
            try session.setPreferredInput(builtIn)
        }
    }
}