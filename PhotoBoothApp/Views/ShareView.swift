import SwiftUI

/// Phase 5 will add QR upload and gallery URL. Phase 1 stub to complete the flow.
struct ShareView: View {
    let sessionId: UUID
    var voiceStatus: VoiceListeningDisplayStatus = .off
    let onDone: () -> Void

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.12).ignoresSafeArea()

            VStack(spacing: 28) {
                HStack {
                    ListeningStatusPill(status: voiceStatus)
                    Spacer()
                }
                .padding(.horizontal, 24)
                Image(systemName: "qrcode")
                    .font(.system(size: 80))
                    .foregroundStyle(.white.opacity(0.35))

                Text("Print & Share")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)

                Text("Silent AirPrint and group QR sharing arrive in Phase 5.")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)

                Text("Session \(sessionId.uuidString.prefix(8))…")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.white.opacity(0.5))

                Button(action: onDone) {
                    Text("Done")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                        .frame(maxWidth: 320)
                        .padding(.vertical, 18)
                        .background(.white, in: Capsule())
                }
                .padding(.top, 16)
            }
        }
    }
}