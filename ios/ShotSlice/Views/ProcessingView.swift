import SwiftUI

struct ProcessingView: View {
    let step: ProcessingStep
    let progress: Double
    let message: String
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            // Progress indicator
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                    .frame(width: 120, height: 120)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: 120, height: 120)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.3), value: progress)

                Text("\(Int(progress * 100))%")
                    .font(.title2)
                    .fontWeight(.semibold)
            }

            // Step indicator
            VStack(spacing: 8) {
                Text(step.rawValue)
                    .font(.headline)

                Text(message)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            // Step list
            VStack(alignment: .leading, spacing: 12) {
                StepRow(
                    title: "Extracting audio",
                    isActive: step == .extractingAudio,
                    isComplete: isStepComplete(.extractingAudio)
                )

                StepRow(
                    title: "Detecting speech",
                    isActive: step == .detectingSpeech,
                    isComplete: isStepComplete(.detectingSpeech)
                )

                StepRow(
                    title: "Transcribing",
                    isActive: step == .transcribing || step == .loadingModel,
                    isComplete: isStepComplete(.transcribing)
                )

                StepRow(
                    title: "Matching keywords",
                    isActive: step == .matching,
                    isComplete: isStepComplete(.matching)
                )

                StepRow(
                    title: "Creating video",
                    isActive: step == .composingVideo,
                    isComplete: isStepComplete(.composingVideo)
                )
            }
            .padding(.horizontal, 40)

            // Cancel button
            Button(action: onCancel) {
                Text("Cancel")
                    .font(.subheadline)
                    .foregroundColor(.red)
            }
            .padding(.top, 8)
        }
        .padding()
    }

    private func isStepComplete(_ targetStep: ProcessingStep) -> Bool {
        let stepOrder: [ProcessingStep] = [
            .extractingAudio,
            .detectingSpeech,
            .loadingModel,
            .transcribing,
            .matching,
            .composingVideo,
            .saving,
            .complete
        ]

        guard let currentIndex = stepOrder.firstIndex(of: step),
              let targetIndex = stepOrder.firstIndex(of: targetStep) else {
            return false
        }

        return currentIndex > targetIndex
    }
}

struct StepRow: View {
    let title: String
    let isActive: Bool
    let isComplete: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if isComplete {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else if isActive {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Circle()
                        .stroke(Color.gray.opacity(0.3), lineWidth: 2)
                        .frame(width: 20, height: 20)
                }
            }
            .frame(width: 24, height: 24)

            Text(title)
                .font(.subheadline)
                .foregroundColor(isActive ? .primary : (isComplete ? .secondary : .gray))

            Spacer()
        }
    }
}

// MARK: - Preview

#Preview {
    ProcessingView(
        step: .transcribing,
        progress: 0.45,
        message: "Processing segment 3 of 7...",
        onCancel: {}
    )
}
