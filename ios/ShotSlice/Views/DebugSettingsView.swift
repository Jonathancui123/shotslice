import SwiftUI

/// Debug settings view for adjusting processing thresholds
struct DebugSettingsView: View {
    @ObservedObject var settings = DebugSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var exportedFiles: [URL] = []

    var body: some View {
        NavigationStack {
            Form {
                // Speech Recognizer Selection
                Section {
                    Picker("Engine", selection: $settings.speechRecognizerType) {
                        ForEach(SpeechRecognizerType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(settings.speechRecognizerType.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                } header: {
                    Text("Speech Recognition Engine")
                } footer: {
                    Text("WhisperKit uses an on-device Whisper model. Apple Speech uses the built-in iOS speech recognizer.")
                }

                // VAD Settings
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Energy Threshold")
                            Spacer()
                            Text(String(format: "%.4f", settings.vadEnergyThreshold))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $settings.vadEnergyThreshold,
                            in: 0.0001...0.01,
                            step: 0.0001
                        )
                        Text("Lower values detect quieter speech. Default: 0.001")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("Voice Activity Detection")
                } footer: {
                    Text("Controls how sensitive the speech detection is to audio energy levels.")
                }

                // Keyword Matching Settings
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Confidence Threshold")
                            Spacer()
                            Text(String(format: "%.2f", settings.keywordConfidenceThreshold))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $settings.keywordConfidenceThreshold,
                            in: 0.1...0.9,
                            step: 0.05
                        )
                        Text("Lower values accept more uncertain matches. Default: 0.15")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Max Words Per Segment")
                            Spacer()
                            Text("\(settings.maxWordsPerSegment)")
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Stepper(
                            "",
                            value: $settings.maxWordsPerSegment,
                            in: 1...10
                        )
                        Text("Segments with more words are skipped. Default: 3")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("Keyword Matching")
                }

                // Deduplication Settings
                Section {
                    Toggle("Enable Deduplication", isOn: $settings.enableDeduplication)

                    if settings.enableDeduplication {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Window (seconds)")
                                Spacer()
                                Text(String(format: "%.1f", settings.deduplicationWindowSeconds))
                                    .foregroundColor(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(
                                value: $settings.deduplicationWindowSeconds,
                                in: 0.5...3.0,
                                step: 0.5
                            )
                            Text("Same keywords within this window are merged. Default: 1.0s")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Deduplication")
                } footer: {
                    Text("Removes duplicate detections of the same keyword within the time window.")
                }

                // Debug Export Settings
                Section {
                    Toggle("Export Debug Data", isOn: $settings.exportDebugData)

                    if settings.exportDebugData {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Export Location:")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(DebugSettings.debugExportDirectory.path)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                    }

                    if !exportedFiles.isEmpty {
                        DisclosureGroup("Exported Files (\(exportedFiles.count))") {
                            ForEach(exportedFiles, id: \.absoluteString) { file in
                                Text(file.lastPathComponent)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Button(role: .destructive) {
                            DebugSettings.clearExportedFiles()
                            refreshExportedFiles()
                        } label: {
                            Label("Clear Exported Files", systemImage: "trash")
                        }
                    }
                } header: {
                    Text("Debug Export")
                } footer: {
                    Text("When enabled, saves VAD segments, transcriptions, and keyword detections as JSON files.")
                }

                // Current Values Summary
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        SummaryRow(label: "Recognizer", value: settings.speechRecognizerType.displayName)
                        SummaryRow(label: "VAD Threshold", value: String(format: "%.4f", settings.vadEnergyThreshold))
                        SummaryRow(label: "Confidence", value: String(format: "%.2f", settings.keywordConfidenceThreshold))
                        SummaryRow(label: "Max Words", value: "\(settings.maxWordsPerSegment)")
                        SummaryRow(label: "Dedup", value: settings.enableDeduplication ? "On (\(String(format: "%.1f", settings.deduplicationWindowSeconds))s)" : "Off")
                        SummaryRow(label: "Export", value: settings.exportDebugData ? "On" : "Off")
                    }
                } header: {
                    Text("Current Settings")
                }

                // Reset Button
                Section {
                    Button(role: .destructive) {
                        settings.resetToDefaults()
                    } label: {
                        HStack {
                            Spacer()
                            Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Debug Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                refreshExportedFiles()
            }
        }
    }

    private func refreshExportedFiles() {
        exportedFiles = DebugSettings.listExportedFiles()
    }
}

// MARK: - Summary Row

private struct SummaryRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
        .font(.caption)
    }
}

// MARK: - Preview

#Preview {
    DebugSettingsView()
}
