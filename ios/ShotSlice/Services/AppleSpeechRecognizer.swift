import Foundation
import Speech
import AVFoundation

/// Speech recognition service using Apple's Speech framework
/// Processes VAD segments and returns transcriptions
final class AppleSpeechRecognizer: SpeechRecognizerProtocol {

    // MARK: - Properties

    private var speechRecognizer: SFSpeechRecognizer?
    private var isInitialized = false

    /// Progress callback: (current segment, total segments)
    var onProgress: ((Int, Int) -> Void)?

    // MARK: - Singleton

    static let shared = AppleSpeechRecognizer()

    private init() {}

    // MARK: - Public API

    /// Initialize Apple Speech recognizer and request authorization
    func initialize() async throws {
        guard !isInitialized else {
            print("[AppleSpeech] Already initialized")
            return
        }

        print("[AppleSpeech] Initializing Apple Speech recognizer...")

        // Request authorization
        let authStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        guard authStatus == .authorized else {
            throw AppleSpeechError.notAuthorized(authStatus)
        }

        // Create recognizer for English
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) else {
            throw AppleSpeechError.recognizerUnavailable
        }

        guard recognizer.isAvailable else {
            throw AppleSpeechError.recognizerNotAvailable
        }

        speechRecognizer = recognizer
        isInitialized = true
        print("[AppleSpeech] Apple Speech recognizer initialized successfully")
    }

    /// Transcribe speech segments using Apple Speech framework
    /// - Parameters:
    ///   - audioData: Full audio data (mono, 16kHz)
    ///   - sampleRate: Sample rate
    ///   - segments: VAD speech segments to transcribe
    /// - Returns: Array of transcription segments
    func transcribe(
        audioData: [Float],
        sampleRate: Int,
        segments: [SpeechSegment]
    ) async throws -> [TranscriptionSegment] {
        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            throw AppleSpeechError.recognizerNotAvailable
        }

        print("[AppleSpeech] Transcribing \(segments.count) segments")

        var transcriptions: [TranscriptionSegment] = []

        // Padding in seconds to add before/after each segment for better accuracy
        let paddingSeconds = 0.5
        let paddingSamples = Int(paddingSeconds * Double(sampleRate))

        for (index, segment) in segments.enumerated() {
            print("[AppleSpeech] Processing segment \(index + 1)/\(segments.count): \(segment.startMs)ms - \(segment.endMs)ms")

            // Report progress
            onProgress?(index + 1, segments.count)

            // Extract audio slice for this segment with padding
            let rawStartSample = Int((Double(segment.startMs) / 1000.0) * Double(sampleRate))
            let rawEndSample = Int((Double(segment.endMs) / 1000.0) * Double(sampleRate))
            let startSample = max(0, rawStartSample - paddingSamples)
            let endSample = min(rawEndSample + paddingSamples, audioData.count)

            guard startSample < endSample else {
                print("[AppleSpeech]   Skipping: invalid sample range")
                continue
            }

            let audioSlice = Array(audioData[startSample..<endSample])

            do {
                // Create a temporary audio file from the slice
                let tempURL = try createTemporaryAudioFile(from: audioSlice, sampleRate: sampleRate)
                defer {
                    try? FileManager.default.removeItem(at: tempURL)
                }

                // Recognize speech from the audio file
                let result = try await recognizeSpeech(from: tempURL, recognizer: recognizer)

                if let result = result {
                    // Process the result
                    let segmentTranscriptions = processResult(
                        result,
                        segmentStartS: segment.startSeconds
                    )
                    transcriptions.append(contentsOf: segmentTranscriptions)

                    for trans in segmentTranscriptions {
                        print("[AppleSpeech]   Word: \"\(trans.text)\" (\(String(format: "%.2f", trans.startS))s - \(String(format: "%.2f", trans.endS))s) conf: \(String(format: "%.2f", trans.confidence))")
                    }
                } else {
                    print("[AppleSpeech]   No result for segment")
                }
            } catch {
                print("[AppleSpeech]   Error transcribing segment: \(error.localizedDescription)")
                // Continue with next segment instead of failing entirely
            }
        }

        print("[AppleSpeech] Total transcriptions: \(transcriptions.count)")
        return transcriptions
    }

    /// Cleanup resources
    func cleanup() {
        speechRecognizer = nil
        isInitialized = false
        print("[AppleSpeech] Cleaned up")
    }

    // MARK: - Private Methods

    /// Create a temporary WAV audio file from Float audio data
    private func createTemporaryAudioFile(from audioData: [Float], sampleRate: Int) throws -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let tempURL = tempDir.appendingPathComponent(UUID().uuidString + ".wav")

        // Create audio format for 16kHz mono Float32
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(sampleRate),
            channels: 1,
            interleaved: false
        )!

        // Create audio file
        let audioFile = try AVAudioFile(
            forWriting: tempURL,
            settings: format.settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )

        // Create buffer and copy data
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(audioData.count)
        )!
        buffer.frameLength = AVAudioFrameCount(audioData.count)

        // Copy audio data to buffer
        let channelData = buffer.floatChannelData![0]
        for i in 0..<audioData.count {
            channelData[i] = audioData[i]
        }

        try audioFile.write(from: buffer)

        return tempURL
    }

    /// Recognize speech from an audio file URL
    private func recognizeSpeech(
        from url: URL,
        recognizer: SFSpeechRecognizer
    ) async throws -> SFSpeechRecognitionResult? {
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false

        // Request word-level timestamps if available
        if #available(iOS 16.0, *) {
            request.addsPunctuation = false
        }

        return try await withCheckedThrowingContinuation { continuation in
            var hasResumed = false

            recognizer.recognitionTask(with: request) { result, error in
                // Ensure we only resume once
                guard !hasResumed else { return }

                if let error = error {
                    hasResumed = true
                    // Check for specific errors that indicate no speech detected
                    let nsError = error as NSError
                    if nsError.domain == "kAFAssistantErrorDomain" && nsError.code == 1110 {
                        // No speech detected - return nil result instead of error
                        continuation.resume(returning: nil)
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }

                guard let result = result else {
                    return
                }

                if result.isFinal {
                    hasResumed = true
                    continuation.resume(returning: result)
                }
            }
        }
    }

    /// Process a speech recognition result into TranscriptionSegments
    private func processResult(
        _ result: SFSpeechRecognitionResult,
        segmentStartS: Double
    ) -> [TranscriptionSegment] {
        var transcriptions: [TranscriptionSegment] = []

        let bestTranscription = result.bestTranscription

        // Check for word-level segments with timestamps
        if !bestTranscription.segments.isEmpty {
            for segment in bestTranscription.segments {
                let text = segment.substring.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }

                // Adjust timestamps relative to original audio
                let wordStartS = segmentStartS + segment.timestamp
                let wordEndS = segmentStartS + segment.timestamp + segment.duration
                let confidence = Double(segment.confidence)

                let transcription = TranscriptionSegment(
                    text: text,
                    startS: wordStartS,
                    endS: wordEndS,
                    confidence: confidence > 0 ? confidence : 0.8 // Default if not available
                )
                transcriptions.append(transcription)
            }
        } else {
            // Fall back to full text if no segments
            let text = bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let transcription = TranscriptionSegment(
                    text: text,
                    startS: segmentStartS,
                    endS: segmentStartS + 1.0, // Estimate duration
                    confidence: 0.7
                )
                transcriptions.append(transcription)
            }
        }

        return transcriptions
    }
}

// MARK: - Errors

enum AppleSpeechError: LocalizedError {
    case notAuthorized(SFSpeechRecognizerAuthorizationStatus)
    case recognizerUnavailable
    case recognizerNotAvailable
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAuthorized(let status):
            switch status {
            case .denied:
                return "Speech recognition permission denied. Please enable it in Settings."
            case .restricted:
                return "Speech recognition is restricted on this device."
            case .notDetermined:
                return "Speech recognition permission not determined."
            @unknown default:
                return "Speech recognition not authorized."
            }
        case .recognizerUnavailable:
            return "Speech recognizer is not available for English."
        case .recognizerNotAvailable:
            return "Speech recognizer is currently unavailable. Try again later."
        case .recognitionFailed(let reason):
            return "Speech recognition failed: \(reason)"
        }
    }
}
