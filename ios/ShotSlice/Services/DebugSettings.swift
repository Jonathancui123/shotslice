import Foundation
import Combine

/// Debug settings manager for runtime-configurable thresholds
/// All settings are backed by UserDefaults for persistence
final class DebugSettings: ObservableObject {

    // MARK: - Singleton

    static let shared = DebugSettings()

    // MARK: - UserDefaults Keys

    private enum Keys {
        static let vadEnergyThreshold = "debug_vadEnergyThreshold"
        static let keywordConfidenceThreshold = "debug_keywordConfidenceThreshold"
        static let maxWordsPerSegment = "debug_maxWordsPerSegment"
        static let enableDeduplication = "debug_enableDeduplication"
        static let exportDebugData = "debug_exportDebugData"
        static let deduplicationWindowSeconds = "debug_deduplicationWindowSeconds"
        static let speechRecognizerType = "debug_speechRecognizerType"
    }

    // MARK: - Default Values

    enum Defaults {
        static let vadEnergyThreshold: Double = 0.001
        static let keywordConfidenceThreshold: Double = 0.15
        static let maxWordsPerSegment: Int = 3
        static let enableDeduplication: Bool = true
        static let exportDebugData: Bool = false
        static let deduplicationWindowSeconds: Double = 1.0
        static let speechRecognizerType: SpeechRecognizerType = .appleSpeech
    }

    // MARK: - Published Properties

    /// VAD energy threshold - lower values detect quieter speech
    @Published var vadEnergyThreshold: Double {
        didSet {
            UserDefaults.standard.set(vadEnergyThreshold, forKey: Keys.vadEnergyThreshold)
        }
    }

    /// Keyword matching confidence threshold - lower values accept more uncertain matches
    @Published var keywordConfidenceThreshold: Double {
        didSet {
            UserDefaults.standard.set(keywordConfidenceThreshold, forKey: Keys.keywordConfidenceThreshold)
        }
    }

    /// Maximum words per segment to consider for keyword matching
    @Published var maxWordsPerSegment: Int {
        didSet {
            UserDefaults.standard.set(maxWordsPerSegment, forKey: Keys.maxWordsPerSegment)
        }
    }

    /// Whether to enable deduplication of keywords within window
    @Published var enableDeduplication: Bool {
        didSet {
            UserDefaults.standard.set(enableDeduplication, forKey: Keys.enableDeduplication)
        }
    }

    /// Whether to export intermediate debug data as JSON files
    @Published var exportDebugData: Bool {
        didSet {
            UserDefaults.standard.set(exportDebugData, forKey: Keys.exportDebugData)
        }
    }

    /// Deduplication window in seconds
    @Published var deduplicationWindowSeconds: Double {
        didSet {
            UserDefaults.standard.set(deduplicationWindowSeconds, forKey: Keys.deduplicationWindowSeconds)
        }
    }

    /// Speech recognizer type (WhisperKit or Apple Speech)
    @Published var speechRecognizerType: SpeechRecognizerType {
        didSet {
            UserDefaults.standard.set(speechRecognizerType.rawValue, forKey: Keys.speechRecognizerType)
        }
    }

    // MARK: - Initialization

    private init() {
        let defaults = UserDefaults.standard

        // Load from UserDefaults or use defaults
        if defaults.object(forKey: Keys.vadEnergyThreshold) != nil {
            self.vadEnergyThreshold = defaults.double(forKey: Keys.vadEnergyThreshold)
        } else {
            self.vadEnergyThreshold = Defaults.vadEnergyThreshold
        }

        if defaults.object(forKey: Keys.keywordConfidenceThreshold) != nil {
            self.keywordConfidenceThreshold = defaults.double(forKey: Keys.keywordConfidenceThreshold)
        } else {
            self.keywordConfidenceThreshold = Defaults.keywordConfidenceThreshold
        }

        if defaults.object(forKey: Keys.maxWordsPerSegment) != nil {
            self.maxWordsPerSegment = defaults.integer(forKey: Keys.maxWordsPerSegment)
        } else {
            self.maxWordsPerSegment = Defaults.maxWordsPerSegment
        }

        if defaults.object(forKey: Keys.enableDeduplication) != nil {
            self.enableDeduplication = defaults.bool(forKey: Keys.enableDeduplication)
        } else {
            self.enableDeduplication = Defaults.enableDeduplication
        }

        if defaults.object(forKey: Keys.exportDebugData) != nil {
            self.exportDebugData = defaults.bool(forKey: Keys.exportDebugData)
        } else {
            self.exportDebugData = Defaults.exportDebugData
        }

        if defaults.object(forKey: Keys.deduplicationWindowSeconds) != nil {
            self.deduplicationWindowSeconds = defaults.double(forKey: Keys.deduplicationWindowSeconds)
        } else {
            self.deduplicationWindowSeconds = Defaults.deduplicationWindowSeconds
        }

        if let typeString = defaults.string(forKey: Keys.speechRecognizerType),
           let type = SpeechRecognizerType(rawValue: typeString) {
            self.speechRecognizerType = type
        } else {
            self.speechRecognizerType = Defaults.speechRecognizerType
        }
    }

    // MARK: - Public Methods

    /// Reset all settings to defaults
    func resetToDefaults() {
        vadEnergyThreshold = Defaults.vadEnergyThreshold
        keywordConfidenceThreshold = Defaults.keywordConfidenceThreshold
        maxWordsPerSegment = Defaults.maxWordsPerSegment
        enableDeduplication = Defaults.enableDeduplication
        exportDebugData = Defaults.exportDebugData
        deduplicationWindowSeconds = Defaults.deduplicationWindowSeconds
        speechRecognizerType = Defaults.speechRecognizerType
        print("[DebugSettings] Reset all settings to defaults")
    }

    /// Get the documents directory for debug exports
    static var debugExportDirectory: URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let debugDir = documentsPath.appendingPathComponent("DebugExports")

        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(at: debugDir, withIntermediateDirectories: true)

        return debugDir
    }

    /// Export data to JSON file in debug directory
    static func exportJSON<T: Encodable>(_ data: T, filename: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        do {
            let jsonData = try encoder.encode(data)
            let fileURL = debugExportDirectory.appendingPathComponent(filename)
            try jsonData.write(to: fileURL)
            print("[DebugSettings] Exported \(filename) to \(fileURL.path)")
        } catch {
            print("[DebugSettings] Failed to export \(filename): \(error)")
        }
    }

    /// List all exported debug files
    static func listExportedFiles() -> [URL] {
        do {
            let files = try FileManager.default.contentsOfDirectory(
                at: debugExportDirectory,
                includingPropertiesForKeys: [.creationDateKey],
                options: .skipsHiddenFiles
            )
            return files.sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            print("[DebugSettings] Failed to list exported files: \(error)")
            return []
        }
    }

    /// Clear all exported debug files
    static func clearExportedFiles() {
        do {
            let files = try FileManager.default.contentsOfDirectory(
                at: debugExportDirectory,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
            for file in files {
                try FileManager.default.removeItem(at: file)
            }
            print("[DebugSettings] Cleared all exported files")
        } catch {
            print("[DebugSettings] Failed to clear exported files: \(error)")
        }
    }
}

// MARK: - Codable Types for Export

/// VAD segment data for JSON export
struct VADSegmentExport: Codable {
    let index: Int
    let startMs: Int
    let endMs: Int
    let durationMs: Int
}

/// Transcription data for JSON export
struct TranscriptionExport: Codable {
    let text: String
    let startS: Double
    let endS: Double
    let confidence: Double
}

/// Keyword detection data for JSON export
struct KeywordDetectionExport: Codable {
    let keyword: String
    let startS: Double
    let endS: Double
    let confidence: Double
    let rawText: String
}

/// Complete debug export data
struct DebugExportData: Codable {
    let timestamp: String
    let settings: DebugSettingsExport
    let vadSegments: [VADSegmentExport]
    let transcriptions: [TranscriptionExport]
    let keywordDetections: [KeywordDetectionExport]
}

/// Settings snapshot for export
struct DebugSettingsExport: Codable {
    let speechRecognizerType: String
    let vadEnergyThreshold: Double
    let keywordConfidenceThreshold: Double
    let maxWordsPerSegment: Int
    let enableDeduplication: Bool
    let deduplicationWindowSeconds: Double
}
