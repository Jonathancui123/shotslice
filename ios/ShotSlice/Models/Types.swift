import Foundation

// MARK: - Target Keywords

/// The keywords we're detecting in speech
enum TargetKeyword: String, CaseIterable {
    case make
    case right
    case left
    case long
    case short

    /// Display name for section headers (uppercase)
    var displayName: String {
        rawValue.uppercased()
    }
}

/// Fixed order for final video sections
let KEYWORD_ORDER: [TargetKeyword] = [.make, .right, .left, .long, .short]

// MARK: - Processing Status

/// Current step in the processing pipeline
enum ProcessingStep: String {
    case idle = "Ready"
    case loadingModel = "Loading model..."
    case extractingAudio = "Extracting audio..."
    case detectingSpeech = "Detecting speech..."
    case transcribing = "Transcribing..."
    case matching = "Matching keywords..."
    case composingVideo = "Creating video..."
    case saving = "Saving to camera roll..."
    case complete = "Complete"
    case error = "Error"
}

// MARK: - VAD Segment

/// Voice Activity Detection segment (milliseconds)
struct SpeechSegment {
    let startMs: Int
    let endMs: Int

    var startSeconds: Double {
        Double(startMs) / 1000.0
    }

    var endSeconds: Double {
        Double(endMs) / 1000.0
    }

    var durationMs: Int {
        endMs - startMs
    }
}

// MARK: - ASR Result

/// Automatic Speech Recognition transcription result
struct TranscriptionSegment {
    let text: String
    let startS: Double
    let endS: Double
    let confidence: Double

    init(text: String, startS: Double, endS: Double, confidence: Double = 0.7) {
        self.text = text
        self.startS = startS
        self.endS = endS
        self.confidence = confidence
    }
}

// MARK: - Keyword Detection

/// Final keyword detection result
struct KeywordDetection: Identifiable {
    let id = UUID()
    let keyword: TargetKeyword
    let tStartS: Double
    let tEndS: Double
    let confidence: Double
    let source: String
    let rawText: String

    init(keyword: TargetKeyword, tStartS: Double, tEndS: Double, confidence: Double, rawText: String) {
        self.keyword = keyword
        self.tStartS = tStartS
        self.tEndS = tEndS
        self.confidence = confidence
        self.source = "asr"
        self.rawText = rawText
    }
}

// MARK: - Video Clip

/// A clip to be included in the final video
struct VideoClip {
    let keyword: TargetKeyword
    let startTime: Double
    let endTime: Double

    /// Duration in seconds
    var duration: Double {
        endTime - startTime
    }
}

// MARK: - VAD Parameters

/// Parameters for Voice Activity Detection
struct VADParams {
    var frameSizeMs: Int = 30
    var energyThreshold: Double = 0.001
    var minSpeechMs: Int = 100
    var minSilenceMs: Int = 200
    var speechPadMs: Int = 150
    var mergeGapMs: Int = 300
}

// MARK: - Export Metadata

/// Metadata for exported results
struct ExportMetadata {
    let modelName: String
    let sampleRate: Int
    let vadParams: VADParams
    let confidenceThreshold: Double
    let appVersion: String
    let processedAt: Date
    let videoFilename: String
}
