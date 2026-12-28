import SwiftUI

struct BoothRootView: View {
    @State private var viewModel = BoothViewModel()

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle:
                AttractView(eventName: viewModel.eventConfig.displayName) {
                    Task { await viewModel.tapStart() }
                }

            case .framing, .capturing:
                LiveCaptureView(viewModel: viewModel)

            case .reviewEdit:
                EditReviewView(viewModel: viewModel)

            case .printShare:
                ShareView(sessionId: viewModel.captureSession?.sessionId ?? UUID()) {
                    viewModel.donePrintShare()
                }

            case .feedback:
                FeedbackView {
                    Task { await viewModel.finishFeedback() }
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: viewModel.stateDescription)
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
    }
}

private extension BoothViewModel {
    var stateDescription: String {
        String(describing: state)
    }
}