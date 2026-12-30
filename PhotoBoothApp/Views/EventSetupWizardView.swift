import SwiftUI

struct EventSetupWizardView: View {
    @Bindable var setupModel: EventSetupViewModel
    var onFinish: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                stepIndicator
                Group {
                    switch setupModel.currentStep {
                    case 0: EventSetupBasicsStepView(setupModel: setupModel)
                    case 1: EventSetupModesStepView(setupModel: setupModel)
                    case 2: EventSetupTemplatesStepView(setupModel: setupModel)
                    case 3: EventSetupPosesStepView(setupModel: setupModel)
                    case 4: EventSetupStickersStepView(setupModel: setupModel)
                    case 5: EventSetupReviewStepView(setupModel: setupModel)
                    default: EmptyView()
                    }
                }
                .frame(maxHeight: .infinity)

                wizardFooter
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        onFinish()
                        dismiss()
                    }
                }
            }
        }
    }

    private var navigationTitle: String {
        if setupModel.draft.isEditingExisting {
            return "Edit: \(setupModel.draft.displayName)"
        }
        return "New event"
    }

    private var stepIndicator: some View {
        VStack(spacing: 8) {
            Text("Step \(setupModel.currentStep + 1) of \(EventSetupViewModel.stepCount)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(0..<EventSetupViewModel.stepCount, id: \.self) { index in
                    Circle()
                        .fill(index <= setupModel.currentStep ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private var wizardFooter: some View {
        HStack {
            if setupModel.currentStep > 0 {
                Button("Back") {
                    setupModel.currentStep -= 1
                }
            }

            Spacer()

            if setupModel.currentStep < EventSetupViewModel.stepCount - 1 {
                Button("Next") {
                    setupModel.ensureDefaultTemplates()
                    setupModel.refreshValidation()
                    setupModel.currentStep += 1
                }
                .disabled(!setupModel.canProceedFromCurrentStep)
            } else {
                Button {
                    Task {
                        if await setupModel.save() {
                            onFinish()
                            dismiss()
                        }
                    }
                } label: {
                    if setupModel.isSaving {
                        ProgressView()
                    } else {
                        Text("Save event")
                    }
                }
                .disabled(!setupModel.validationIsRunnable || setupModel.isSaving)
            }
        }
        .padding()
        .background(.bar)
    }
}