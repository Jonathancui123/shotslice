import Foundation
import WhisperKit

/// Speech recognition service using WhisperKit
/// Processes VAD segments and returns transcriptions
final class WhisperRecognizer: SpeechRecognizerProtocol {

    // MARK: - Properties

    private var whisperKit: WhisperKit?
    private var isInitialized = false

    /// Progress callback: (current segment, total segments)
    var onProgress: ((Int, Int) -> Void)?

    // MARK: - Singleton

    static let shared = WhisperRecognizer()

    private init() {}

    // MARK: - Public API

    /// Initialize WhisperKit with the tiny.en model
    func initialize() async throws {
        guard !isInitialized else {
            print("[Whisper] Already initialized")
            return
        }

        print("[Whisper] Initializing WhisperKit...")

        // Initialize with whisper-tiny.en model for best performance on device
        // WhisperKit will automatically download the model if needed
        let config = WhisperKitConfig(
            model: "openai_whisper-tiny.en",
            verbose: true,
            prewarm: true
        )
        whisperKit = try await WhisperKit(config)

        isInitialized = true
        print("[Whisper] WhisperKit initialized successfully")
    }

    /// Transcribe speech segments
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
        guard let whisper = whisperKit else {
            throw WhisperError.notInitialized
        }

        print("[Whisper] Transcribing \(segments.count) segments")

        var transcriptions: [TranscriptionSegment] = []

        // Configure decoding options for word-level timestamps
        let decodeOptions = DecodingOptions(
            task: .transcribe,
            language: "en",
            wordTimestamps: true,
            clipTimestamps: [0]
        )

        // Padding in seconds to add before/after each segment for better Whisper accuracy
        let paddingSeconds = 0.5
        let paddingSamples = Int(paddingSeconds * Double(sampleRate))

        for (index, segment) in segments.enumerated() {
            print("[Whisper] Processing segment \(index + 1)/\(segments.count): \(segment.startMs)ms - \(segment.endMs)ms")

            // Report progress
            onProgress?(index + 1, segments.count)

            // Extract audio slice for this segment with padding for better Whisper accuracy
            let rawStartSample = Int((Double(segment.startMs) / 1000.0) * Double(sampleRate))
            let rawEndSample = Int((Double(segment.endMs) / 1000.0) * Double(sampleRate))
            let startSample = max(0, rawStartSample - paddingSamples)
            let endSample = min(rawEndSample + paddingSamples, audioData.count)

            guard startSample < endSample else {
                print("[Whisper]   Skipping: invalid sample range")
                continue
            }

            let audioSlice = Array(audioData[startSample..<endSample])

            do {
                // Transcribe the audio slice
                let results = try await whisper.transcribe(
                    audioArray: audioSlice,
                    decodeOptions: decodeOptions
                )

                // Process results - results is an array of TranscriptionResult
                for result in results {
                    // Check for word-level data first (preferred)
                    if !result.allWords.isEmpty {
                        let words = result.allWords
                        for word in words {
                            let text = word.word.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { continue }

                            // Adjust timestamps relative to original audio
                            let wordStartS = segment.startSeconds + Double(word.start)
                            let wordEndS = segment.startSeconds + Double(word.end)
                            let confidence = Double(word.probability)

                            let transcription = TranscriptionSegment(
                                text: text,
                                startS: wordStartS,
                                endS: wordEndS,
                                confidence: confidence
                            )
                            transcriptions.append(transcription)
                            print("[Whisper]   Word: \"\(text)\" (\(String(format: "%.2f", wordStartS))s - \(String(format: "%.2f", wordEndS))s) conf: \(String(format: "%.2f", confidence))")
                        }
                    }
                    // Fall back to segment-level data
                    else if !result.segments.isEmpty {
                        let segs = result.segments
                        for seg in segs {
                            let text = seg.text.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { continue }

                            // Adjust timestamps relative to original audio
                            let segStartS = segment.startSeconds + Double(seg.start)
                            let segEndS = segment.startSeconds + Double(seg.end)

                            let transcription = TranscriptionSegment(
                                text: text,
                                startS: segStartS,
                                endS: segEndS,
                                confidence: 0.8 // Default confidence for segment-level
                            )
                            transcriptions.append(transcription)
                            print("[Whisper]   Segment: \"\(text)\" (\(String(format: "%.2f", segStartS))s - \(String(format: "%.2f", segEndS))s)")
                        }
                    }
                    // Use the full text if no segments available
                    else {
                        let textValue = result.text
                        let cleanCandidate = textValue.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleanCandidate.isEmpty {
                            let transcription = TranscriptionSegment(
                                text: cleanCandidate,
                                startS: segment.startSeconds,
                                endS: segment.endSeconds,
                                confidence: 0.7
                            )
                            transcriptions.append(transcription)
                            print("[Whisper]   Full text: \"\(cleanCandidate)\"")
                        }
                    }
                }
            } catch {
                print("[Whisper]   Error transcribing segment: \(error.localizedDescription)")
                // Continue with next segment instead of failing entirely
            }
        }

        print("[Whisper] Total transcriptions: \(transcriptions.count)")
        return transcriptions
    }

    /// Cleanup resources
    func cleanup() {
        whisperKit = nil
        isInitialized = false
        print("[Whisper] Cleaned up")
    }
}

// MARK: - Errors

enum WhisperError: LocalizedError {
    case notInitialized
    case transcriptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .notInitialized:
            return "WhisperKit not initialized. Call initialize() first."
        case .transcriptionFailed(let reason):
            return "Transcription failed: \(reason)"
        }
    }
}

