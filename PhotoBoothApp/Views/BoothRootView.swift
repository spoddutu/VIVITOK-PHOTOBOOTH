import SwiftUI

struct BoothRootView: View {
    @State private var viewModel = BoothViewModel()
    @State private var showAdminPin = false
    @State private var showAdminShell = false

    var body: some View {
        ZStack {
            Group {
                switch viewModel.state {
                case .idle:
                    AttractView(
                        eventName: viewModel.eventConfig.displayName,
                        rentalContactInfo: viewModel.attractRentalContactInfo
                    ) {
                        Task { await viewModel.tapStart() }
                    }

                case .sessionSetup(let step):
                    if step == .pose {
                        PoseInspirationView(viewModel: viewModel)
                    } else {
                        SessionSetupView(viewModel: viewModel, step: step)
                    }

                case .framing, .capturing:
                    LiveCaptureView(viewModel: viewModel)

                case .reviewEdit:
                    EditReviewView(viewModel: viewModel)

                case .roundComplete:
                    RoundCompleteView(viewModel: viewModel)

                case .printShare:
                    ShareView(
                        galleryURL: viewModel.galleryURLForSession ?? viewModel.eventConfig.galleryBaseURL,
                        idleSecondsRemaining: viewModel.printShareSecondsRemaining,
                        shareStatus: viewModel.shareStatusMessage,
                        printStatus: viewModel.silentPrintManager.lastErrorMessage,
                        isPrinting: viewModel.silentPrintManager.isPrinting,
                        printEnabled: viewModel.activeManifest.printEnabled,
                        printsRemaining: viewModel.printsRemainingThisSession,
                        roundItems: viewModel.shareRoundItems,
                        copies: $viewModel.printCopies,
                        voiceStatus: viewModel.voiceSession.displayStatus,
                        onToggleRound: { viewModel.togglePrintRoundSelection($0) },
                        onPrint: { viewModel.requestPrint() },
                        onDone: { viewModel.donePrintShare() }
                    )

                case .feedback:
                    FeedbackView(
                        googleReviewURL: viewModel.eventConfig.googleReviewURL,
                        secondsRemaining: viewModel.feedbackSecondsRemaining,
                        voiceStatus: viewModel.voiceSession.displayStatus,
                        rating: $viewModel.voiceFeedbackRating,
                        selectedTags: $viewModel.voiceFeedbackTags,
                        onSubmit: { rating, tags in
                            viewModel.submitFeedback(rating: rating, tags: tags)
                        },
                        onFinish: {
                            Task { await viewModel.finishFeedback() }
                        }
                    )
                }
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.stateDescription)
            .overlay(alignment: .bottomTrailing) {
                Color.clear
                    .frame(width: 120, height: 120)
                    .contentShape(Rectangle())
                    .accessibilityHidden(true)
                    .onTapGesture(count: 3) {
                        showAdminPin = true
                    }
            }
            .overlay(alignment: .top) {
                if let notice = viewModel.sessionNotice {
                    Text(notice)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(.black.opacity(0.72), in: Capsule())
                        .padding(.top, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.sessionNotice)
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { viewModel.lastErrorMessage != nil },
                set: { if !$0 { viewModel.clearError() }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.lastErrorMessage ?? "")
        }
        .sheet(isPresented: $showAdminPin) {
            AdminPinView {
                showAdminShell = true
            }
        }
        .sheet(isPresented: $showAdminShell) {
            AdminShellView(viewModel: viewModel)
        }
    }
}

private extension BoothViewModel {
    var stateDescription: String {
        String(describing: state)
    }
}