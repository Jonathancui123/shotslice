import Foundation

/// Protocol defining the interface for speech recognition services
/// Allows switching between WhisperKit and Apple Speech implementations
protocol SpeechRecognizerProtocol {
    /// Progress callback: (current segment, total segments)
    var onProgress: ((Int, Int) -> Void)? { get set }

    /// Initialize the speech recognition engine
    func initialize() async throws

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
    ) async throws -> [TranscriptionSegment]

    /// Cleanup resources
    func cleanup()
}

/// Enum defining available speech recognition engines
enum SpeechRecognizerType: String, CaseIterable {
    case whisperKit = "WhisperKit"
    case appleSpeech = "Apple Speech"

    var displayName: String {
        rawValue
    }

    var description: String {
        switch self {
        case .whisperKit:
            return "On-device Whisper model (more accurate, slower)"
        case .appleSpeech:
            return "iOS Speech framework (faster, requires permission)"
        }
    }
}

/// Factory for creating speech recognizer instances
enum SpeechRecognizerFactory {
    /// Get the appropriate recognizer based on settings
    static func getRecognizer(for type: SpeechRecognizerType) -> SpeechRecognizerProtocol {
        switch type {
        case .whisperKit:
            return WhisperRecognizer.shared
        case .appleSpeech:
            return AppleSpeechRecognizer.shared
        }
    }

    /// Get the recognizer based on current settings
    static func getCurrentRecognizer() -> SpeechRecognizerProtocol {
        let type = DebugSettings.shared.speechRecognizerType
        return getRecognizer(for: type)
    }
}
