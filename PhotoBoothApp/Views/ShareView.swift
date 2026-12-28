import SwiftUI

struct ShareView: View {
    let compositePreview: UIImage?
    let galleryURL: String
    let shareStatus: String?
    let printStatus: String?
    let isPrinting: Bool
  @Binding var copies: Int
    var voiceStatus: VoiceListeningDisplayStatus = .off
    let onPrint: () -> Void
    let onDone: () -> Void

    private var qrImage: UIImage? {
        QRCodeGenerator.image(from: galleryURL, dimension: 220)
    }

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.12).ignoresSafeArea()

            VStack(spacing: 20) {
                HStack {
                    ListeningStatusPill(status: voiceStatus)
                    Spacer()
                }
                .padding(.horizontal, 24)

                HStack(alignment: .top, spacing: 28) {
                    VStack(spacing: 16) {
                        Text("Scan to download")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.white)

                        if let qrImage {
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 220, height: 220)
                                .padding(12)
                                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                        }

                        Text(galleryURL)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .padding(.horizontal, 8)

                        if let shareStatus {
                            Text(shareStatus)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.75))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 18) {
                        Text("Print")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.white)

                        if let compositePreview {
                            Image(uiImage: compositePreview)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 280)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.2)))
                        }

                        Stepper("Copies: \(copies)", value: $copies, in: 1 ... KioskSettings.maxPrintCopies)
                            .font(.title3)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)

                        Button(action: onPrint) {
                            HStack {
                                if isPrinting {
                                    ProgressView().tint(.black)
                                }
                                Text(isPrinting ? "Printing…" : "Print")
                            }
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(.white, in: Capsule())
                        }
                        .disabled(isPrinting || compositePreview == nil)

                        if let printStatus {
                            Text(printStatus)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 32)

                Button(action: onDone) {
                    Text("Done")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: 320)
                        .padding(.vertical, 16)
                        .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 2))
                }
                .padding(.top, 8)
            }
            .padding(.vertical, 24)
        }
    }
}