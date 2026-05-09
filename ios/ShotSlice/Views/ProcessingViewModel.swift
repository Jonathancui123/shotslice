import SwiftUI
import PhotosUI
import Photos
import UniformTypeIdentifiers

@MainActor
final class ProcessingViewModel: ObservableObject {

    // MARK: - Published Properties

    @Published var showingPicker = false
    @Published var selectedItem: PhotosPickerItem?
    @Published var selectedVideoURL: URL?
    @Published var isLoadingVideo = false

    @Published var isProcessing = false
    @Published var isComplete = false
    @Published var currentStep: ProcessingStep = .idle
    @Published var progress: Double = 0
    @Published var statusMessage: String = ""

    @Published var detections: [KeywordDetection] = []
    @Published var error: String?

    @Published var isSaving = false
    @Published var saveError: String?
    @Published var saveSuccess = false

    // MARK: - Private Properties

    private var outputVideoURL: URL?
    private var processingTask: Task<Void, Never>?
    private let composer = VideoComposer()

    // Debug data for export
    private var lastVADSegments: [SpeechSegment] = []
    private var lastTranscriptions: [TranscriptionSegment] = []

    // MARK: - Public Methods

    /// Load video from PhotosPickerItem
    func loadVideo(from item: PhotosPickerItem?) async {
        guard let item = item else { return }

        // Set loading state immediately when selection is made
        isLoadingVideo = true

        do {
            // Load video using Transferable
            // The file copy happens on a background thread via loadTransferable
            if let video = try await item.loadTransferable(type: VideoFileTransferable.self) {
                selectedVideoURL = video.url
                print("[ViewModel] Loaded video: \(video.url.lastPathComponent)")
            }
        } catch {
            self.error = "Failed to load video: \(error.localizedDescription)"
        }

        // Clear loading state when done
        isLoadingVideo = false
    }

    /// Process the selected video
    func processVideo() async {
        guard let videoURL = selectedVideoURL else {
            error = "No video selected"
            return
        }

        // Reset state
        isProcessing = true
        isComplete = false
        error = nil
        progress = 0
        detections = []
        outputVideoURL = nil
        lastVADSegments = []
        lastTranscriptions = []

        let settings = DebugSettings.shared

        print("[ViewModel] ========================================")
        print("[ViewModel] Starting video processing")
        print("[ViewModel] ========================================")
        print("[ViewModel] Video: \(videoURL.lastPathComponent)")
        print("[ViewModel] Debug settings:")
        print("[ViewModel]   - Speech recognizer: \(settings.speechRecognizerType.displayName)")
        print("[ViewModel]   - VAD energy threshold: \(String(format: "%.4f", settings.vadEnergyThreshold))")
        print("[ViewModel]   - Keyword confidence threshold: \(String(format: "%.2f", settings.keywordConfidenceThreshold))")
        print("[ViewModel]   - Max words per segment: \(settings.maxWordsPerSegment)")
        print("[ViewModel]   - Deduplication: \(settings.enableDeduplication ? "ON" : "OFF")")
        print("[ViewModel]   - Export debug data: \(settings.exportDebugData ? "ON" : "OFF")")
        print("[ViewModel] ----------------------------------------")

        processingTask = Task {
            do {
                // Step 1: Extract audio
                updateStep(.extractingAudio, message: "Extracting audio from video...")
                let audioData = try await AudioExtractor.extractAudio(from: videoURL)
                progress = 0.15
                print("[ViewModel] Audio extraction complete: \(audioData.count) samples")

                // Step 2: Detect speech segments
                updateStep(.detectingSpeech, message: "Detecting speech segments...")
                let segments = VADProcessor.detectSpeechSegments(
                    audioData: audioData,
                    sampleRate: AudioExtractor.targetSampleRate
                )
                lastVADSegments = segments
                progress = 0.25
                print("[ViewModel] VAD complete: \(segments.count) speech segments detected")

                guard !segments.isEmpty else {
                    // Export debug data even on failure
                    if settings.exportDebugData {
                        exportDebugData(videoFilename: videoURL.lastPathComponent)
                    }
                    throw ProcessingError.noSpeechDetected
                }

                // Step 3: Initialize speech recognizer
                let recognizerType = settings.speechRecognizerType
                var recognizer = SpeechRecognizerFactory.getRecognizer(for: recognizerType)
                print("[ViewModel] Using speech recognizer: \(recognizerType.displayName)")
                updateStep(.loadingModel, message: "Loading \(recognizerType.displayName) model...")
                try await recognizer.initialize()
                progress = 0.35

                // Step 4: Transcribe
                updateStep(.transcribing, message: "Transcribing speech...")
                recognizer.onProgress = { [weak self] current, total in
                    Task { @MainActor in
                        self?.statusMessage = "Transcribing segment \(current) of \(total)..."
                        self?.progress = 0.35 + (Double(current) / Double(total)) * 0.3
                    }
                }

                let transcriptions = try await recognizer.transcribe(
                    audioData: audioData,
                    sampleRate: AudioExtractor.targetSampleRate,
                    segments: segments
                )
                lastTranscriptions = transcriptions
                progress = 0.65
                print("[ViewModel] Transcription complete: \(transcriptions.count) transcription segments")

                // Step 5: Match keywords (uses DebugSettings internally)
                updateStep(.matching, message: "Matching keywords...")
                let matchedDetections = KeywordMatcher.matchKeywords(
                    transcriptions: transcriptions
                )
                detections = matchedDetections
                progress = 0.70
                print("[ViewModel] Keyword matching complete: \(detections.count) keywords detected")

                // Export debug data if enabled
                if settings.exportDebugData {
                    exportDebugData(videoFilename: videoURL.lastPathComponent)
                }

                guard !detections.isEmpty else {
                    throw ProcessingError.noKeywordsFound
                }

                // Print detection summary
                print("[ViewModel] ----------------------------------------")
                print("[ViewModel] Detected keywords:")
                for detection in detections {
                    print("[ViewModel]   \(detection.keyword.rawValue.uppercased()) at \(String(format: "%.2f", detection.tStartS))s (confidence: \(String(format: "%.2f", detection.confidence)))")
                }
                print("[ViewModel] ----------------------------------------")

                // Step 6: Compose video
                updateStep(.composingVideo, message: "Creating highlight video...")
                composer.onProgress = { [weak self] progressValue, message in
                    Task { @MainActor in
                        self?.progress = 0.70 + progressValue * 0.25
                        self?.statusMessage = message
                    }
                }

                let output = try await composer.createHighlightVideo(
                    from: videoURL,
                    detections: detections
                )
                outputVideoURL = output
                progress = 1.0

                // Complete
                updateStep(.complete, message: "Processing complete!")
                isComplete = true
                isProcessing = false

                print("[ViewModel] ========================================")
                print("[ViewModel] Processing complete!")
                print("[ViewModel] ========================================")

            } catch is CancellationError {
                print("[ViewModel] Processing cancelled")
                reset()
            } catch {
                print("[ViewModel] ========================================")
                print("[ViewModel] Error: \(error)")
                print("[ViewModel] ========================================")
                self.error = error.localizedDescription
                currentStep = .error
                isProcessing = false
            }
        }
    }

    /// Export intermediate debug data as JSON
    private func exportDebugData(videoFilename: String) {
        let settings = DebugSettings.shared
        let timestamp = ISO8601DateFormatter().string(from: Date())

        // Create settings snapshot
        let settingsExport = DebugSettingsExport(
            speechRecognizerType: settings.speechRecognizerType.rawValue,
            vadEnergyThreshold: settings.vadEnergyThreshold,
            keywordConfidenceThreshold: settings.keywordConfidenceThreshold,
            maxWordsPerSegment: settings.maxWordsPerSegment,
            enableDeduplication: settings.enableDeduplication,
            deduplicationWindowSeconds: settings.deduplicationWindowSeconds
        )

        // Convert VAD segments
        let vadExport = lastVADSegments.enumerated().map { index, seg in
            VADSegmentExport(
                index: index,
                startMs: seg.startMs,
                endMs: seg.endMs,
                durationMs: seg.durationMs
            )
        }

        // Convert transcriptions
        let transcriptionExport = lastTranscriptions.map { seg in
            TranscriptionExport(
                text: seg.text,
                startS: seg.startS,
                endS: seg.endS,
                confidence: seg.confidence
            )
        }

        // Convert detections
        let detectionExport = detections.map { det in
            KeywordDetectionExport(
                keyword: det.keyword.rawValue,
                startS: det.tStartS,
                endS: det.tEndS,
                confidence: det.confidence,
                rawText: det.rawText
            )
        }

        // Create full export
        let exportData = DebugExportData(
            timestamp: timestamp,
            settings: settingsExport,
            vadSegments: vadExport,
            transcriptions: transcriptionExport,
            keywordDetections: detectionExport
        )

        // Generate filename with timestamp
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let dateString = dateFormatter.string(from: Date())
        let filename = "debug_\(dateString).json"

        DebugSettings.exportJSON(exportData, filename: filename)
        print("[ViewModel] Debug data exported to \(filename)")
    }

    /// Cancel ongoing processing
    func cancelProcessing() {
        processingTask?.cancel()
        processingTask = nil
        reset()
    }

    /// Save the output video to camera roll
    func saveVideo() async {
        guard let outputURL = outputVideoURL else {
            saveError = "No video to save"
            return
        }

        isSaving = true
        saveError = nil

        do {
            // Request permission if needed
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                throw ProcessingError.photoLibraryAccessDenied
            }

            try await VideoComposer.saveToPhotoLibrary(videoURL: outputURL)
            saveSuccess = true
        } catch {
            saveError = error.localizedDescription
        }

        isSaving = false
    }

    /// Reset to initial state
    func reset() {
        isProcessing = false
        isComplete = false
        currentStep = .idle
        progress = 0
        statusMessage = ""
        detections = []
        error = nil
        outputVideoURL = nil
        saveError = nil
        saveSuccess = false
        selectedVideoURL = nil
        selectedItem = nil
        isLoadingVideo = false
    }

    // MARK: - Private Methods

    private func updateStep(_ step: ProcessingStep, message: String) {
        currentStep = step
        statusMessage = message
        print("[ViewModel] Step: \(step.rawValue) - \(message)")
    }
}

// MARK: - Supporting Types

struct VideoFileTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            // Copy to a persistent temp location
            // The file from PhotosPicker is temporary and will be deleted
            // Note: This closure runs on a background thread
            let fileExtension = received.file.pathExtension
            let destinationURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(fileExtension)

            try FileManager.default.copyItem(at: received.file, to: destinationURL)
            print("[VideoTransferable] Copied video to: \(destinationURL.lastPathComponent)")

            return Self(url: destinationURL)
        }
    }
}

enum ProcessingError: LocalizedError {
    case noSpeechDetected
    case noKeywordsFound
    case photoLibraryAccessDenied

    var errorDescription: String? {
        switch self {
        case .noSpeechDetected:
            return "No speech detected in the video. Make sure the video has clear audio."
        case .noKeywordsFound:
            return "No keywords (make, right, left, long, short) were detected in the speech."
        case .photoLibraryAccessDenied:
            return "Photo library access denied. Please enable access in Settings."
        }
    }
}
