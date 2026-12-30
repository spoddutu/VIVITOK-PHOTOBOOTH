import SwiftUI

struct ShareRoundItem: Identifiable, Equatable {
    let id: UUID
    let label: String
    let preview: UIImage
    var isSelected: Bool
}

struct ShareView: View {
    let galleryURL: String
    let idleSecondsRemaining: Int?
    let shareStatus: String?
    let printStatus: String?
    let isPrinting: Bool
    let printEnabled: Bool
    let printsRemaining: Int
    let roundItems: [ShareRoundItem]
    @Binding var copies: Int
    var voiceStatus: VoiceListeningDisplayStatus = .off
    let onToggleRound: (UUID) -> Void
    let onPrint: () -> Void
    let onDone: () -> Void

    private var qrImage: UIImage? {
        QRCodeGenerator.image(from: galleryURL, dimension: 220)
    }

    private var selectedCount: Int {
        roundItems.filter(\.isSelected).count
    }

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.12).ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        ListeningStatusPill(status: voiceStatus)
                        Spacer()
                    }
                    .padding(.horizontal, 24)

                    if let idleSecondsRemaining {
                        Text("Returning to start in \(idleSecondsRemaining)s")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    HStack(alignment: .top, spacing: 28) {
                        qrColumn
                        if printEnabled {
                            printColumn
                        }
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

    private var qrColumn: some View {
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
    }

    private var printColumn: some View {
        VStack(spacing: 18) {
            Text("Print")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)

            Text("Select layouts to print. \(printsRemaining) sheet(s) left this visit.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(roundItems) { item in
                        Button {
                            onToggleRound(item.id)
                        } label: {
                            VStack(spacing: 8) {
                                Image(uiImage: item.preview)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 160)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(item.isSelected ? Color.green : Color.white.opacity(0.25), lineWidth: item.isSelected ? 3 : 1)
                                    )
                                Text(item.label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)
                            }
                            .frame(width: 150)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }

            Stepper("Copies each: \(copies)", value: $copies, in: 1 ... KioskSettings.maxPrintCopies)
                .font(.title3)
                .foregroundStyle(.white)
                .padding(.horizontal, 8)

            Button(action: onPrint) {
                HStack {
                    if isPrinting {
                        ProgressView().tint(.black)
                    }
                    Text(isPrinting ? "Printing…" : "Print selected")
                }
                .font(.title2.weight(.bold))
                .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(.white, in: Capsule())
            }
            .disabled(isPrinting || selectedCount == 0 || printsRemaining < 1)

            if let printStatus {
                Text(printStatus)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}