import SwiftUI

struct SummaryView: View {
    let detections: [KeywordDetection]
    let onSave: () -> Void
    let onReset: () -> Void
    let isSaving: Bool
    let saveError: String?
    let saveSuccess: Bool

    var body: some View {
        VStack(spacing: 24) {
            // Success icon
            if saveSuccess {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.green)

                Text("Saved to Camera Roll!")
                    .font(.title2)
                    .fontWeight(.semibold)
            } else {
                Image(systemName: "film.stack")
                    .font(.system(size: 64))
                    .foregroundColor(.blue)

                Text("Highlight Video Ready")
                    .font(.title2)
                    .fontWeight(.semibold)
            }

            // Keyword counts
            VStack(spacing: 12) {
                Text("Keywords Detected")
                    .font(.headline)

                HStack(spacing: 16) {
                    ForEach(KEYWORD_ORDER, id: \.self) { keyword in
                        let count = detections.filter { $0.keyword == keyword }.count
                        KeywordCountBadge(keyword: keyword, count: count)
                    }
                }

                Text("\(detections.count) total clips")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)

            // Detection list
            if !detections.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Detections")
                        .font(.headline)
                        .padding(.horizontal)

                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(detections) { detection in
                                DetectionRow(detection: detection)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .frame(maxHeight: 200)
                }
            }

            // Error display
            if let error = saveError {
                Text(error)
                    .font(.subheadline)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(Color.red.opacity(0.1))
                    .cornerRadius(8)
            }

            // Action buttons
            VStack(spacing: 12) {
                if !saveSuccess {
                    Button(action: onSave) {
                        if isSaving {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .tint(.white)
                                Text("Saving...")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue.opacity(0.7))
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        } else {
                            Label("Save to Camera Roll", systemImage: "square.and.arrow.down")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(12)
                        }
                    }
                    .disabled(isSaving)
                }

                Button(action: onReset) {
                    Text(saveSuccess ? "Process Another Video" : "Start Over")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 40)
        }
        .padding()
    }
}

struct KeywordCountBadge: View {
    let keyword: TargetKeyword
    let count: Int

    var body: some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.title3)
                .fontWeight(.bold)
                .foregroundColor(count > 0 ? .primary : .secondary)

            Text(keyword.rawValue.capitalized)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(minWidth: 50)
    }
}

struct DetectionRow: View {
    let detection: KeywordDetection

    var body: some View {
        HStack {
            Text(detection.keyword.rawValue.uppercased())
                .font(.caption)
                .fontWeight(.semibold)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(keywordColor.opacity(0.2))
                .foregroundColor(keywordColor)
                .cornerRadius(4)

            Text("\"\(detection.rawText)\"")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .lineLimit(1)

            Spacer()

            Text(formatTime(detection.tEndS))
                .font(.caption)
                .foregroundColor(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }

    private var keywordColor: Color {
        switch detection.keyword {
        case .make: return .green
        case .right: return .blue
        case .left: return .orange
        case .long: return .purple
        case .short: return .red
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        let ms = Int((seconds.truncatingRemainder(dividingBy: 1)) * 10)
        return String(format: "%d:%02d.%d", mins, secs, ms)
    }
}

// MARK: - Preview

#Preview {
    SummaryView(
        detections: [
            KeywordDetection(keyword: .make, tStartS: 1.0, tEndS: 1.5, confidence: 0.9, rawText: "make"),
            KeywordDetection(keyword: .right, tStartS: 5.0, tEndS: 5.5, confidence: 0.85, rawText: "right"),
            KeywordDetection(keyword: .make, tStartS: 10.0, tEndS: 10.5, confidence: 0.88, rawText: "meeek"),
        ],
        onSave: {},
        onReset: {},
        isSaving: false,
        saveError: nil,
        saveSuccess: false
    )
}
