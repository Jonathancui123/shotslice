import Foundation

/// Match type for keyword detection - determines confidence adjustments
enum MatchType {
    case exact
    case confusionMap
    case levenshtein1
    case levenshtein2
    case metaphone

    var confidenceBoost: Double {
        switch self {
        case .exact: return 0.15
        case .confusionMap: return 0.10
        case .levenshtein1: return 0.10
        case .levenshtein2: return 0.10
        case .metaphone: return 0.0
        }
    }

    var confidenceMultiplier: Double {
        switch self {
        case .exact: return 1.0
        case .confusionMap: return 1
        case .levenshtein1: return 0.95
        case .levenshtein2: return 0.95
        case .metaphone: return 0.95
        }
    }

    var description: String {
        switch self {
        case .exact: return "exact match"
        case .confusionMap: return "confusion map"
        case .levenshtein1: return "Levenshtein ≤1"
        case .levenshtein2: return "Levenshtein 2"
        case .metaphone: return "Metaphone"
        }
    }
}

/// Keyword matching service with hybrid matching support
/// Uses exact match → confusion map → Levenshtein → Metaphone
final class KeywordMatcher {

    // MARK: - Confusion Mappings

    /// Common ASR errors mapped to target keywords
    private static let confusionMap: [String: TargetKeyword] = [
        // "make" variations
        "mak": .make,
        "makes": .make,
        "made": .make,
        "meeek": .make,
        "meek": .make,
        "meak": .make,
        "maek": .make,
        "mayke": .make,
        "maik": .make,
        "mic": .make,
        "mike": .make,
        "mick": .make,
        "mek": .make,
        "meke": .make,
        "makey": .make,
        "makе": .make, // cyrillic 'е'
        "may": .make,
        "mace": .make,
        "main": .make,
        "mate": .make,
        "makk": .make,

        // "right" variations
        "rite": .right,
        "wright": .right,
        "write": .right,
        "richt": .right,
        "righ": .right,
        "rait": .right,
        "riight": .right,
        "righte": .right,
        "rit": .right,
        "ryte": .right,
        "ryght": .right,

        // "left" variations
        "lite": .left,
        "lift": .left,
        "loft": .left,
        "lef": .left,
        "lef t": .left,
        "lefft": .left,
        "lefte": .left,
        "lft": .left,
        "leftt": .left,

        // "long" variations
        "lng": .long,
        "longer": .long,
        "lon": .long,
        "longg": .long,
        "lawng": .long,
        "loong": .long,
        "lung": .long,
        "longe": .long,

        // "short" variations
        "shrt": .short,
        "shorter": .short,
        "shot": .short,
        "shor": .short,
        "shortt": .short,
        "shourt": .short,
        "shoort": .short,
        "shrot": .short,
        "shorte": .short,
        "sure": .short,      // Common Whisper mishearing
        "shirt": .short,
        "sharp": .short,
        "shore": .short,

        // "make" additional variations (Whisper mishearings)
        "mink": .make,
        "ming": .make,
    ]

    // MARK: - Public API

    /// Match keywords in transcription segments
    /// - Parameters:
    ///   - transcriptions: Array of transcription segments from ASR
    ///   - confidenceThreshold: Minimum confidence to accept (uses DebugSettings if nil)
    ///   - maxWords: Maximum words per segment (uses DebugSettings if nil)
    /// - Returns: Array of keyword detections
    static func matchKeywords(
        transcriptions: [TranscriptionSegment],
        confidenceThreshold: Double? = nil,
        maxWords: Int? = nil
    ) -> [KeywordDetection] {
        let settings = DebugSettings.shared
        let threshold = confidenceThreshold ?? settings.keywordConfidenceThreshold
        let maxWordsLimit = maxWords ?? settings.maxWordsPerSegment

        print("[Matcher] ========================================")
        print("[Matcher] Starting keyword matching")
        print("[Matcher] ========================================")
        print("[Matcher] Input: \(transcriptions.count) transcription segments")
        print("[Matcher] Target keywords: \(TargetKeyword.allCases.map { $0.rawValue })")
        print("[Matcher] Settings:")
        print("[Matcher]   - Confidence threshold: \(String(format: "%.2f", threshold))")
        print("[Matcher]   - Max words per segment: \(maxWordsLimit)")
        print("[Matcher]   - Deduplication: \(settings.enableDeduplication ? "ON (\(String(format: "%.1f", settings.deduplicationWindowSeconds))s window)" : "OFF")")
        print("[Matcher] ----------------------------------------")

        var detections: [KeywordDetection] = []

        // Statistics tracking
        var stats = MatchingStats()

        for (index, segment) in transcriptions.enumerated() {
            stats.totalSegments += 1
            let normalized = normalizeText(segment.text)
            let words = normalized.split(separator: " ")
                .map { String($0) }
                .filter { !$0.isEmpty }

            print("[Matcher] Segment \(index + 1)/\(transcriptions.count):")
            print("[Matcher]   Text: \"\(segment.text)\"")
            print("[Matcher]   Normalized: \"\(normalized)\"")
            print("[Matcher]   Words (\(words.count)): \(words)")
            print("[Matcher]   Time: \(String(format: "%.2f", segment.startS))s - \(String(format: "%.2f", segment.endS))s")
            print("[Matcher]   Base confidence: \(String(format: "%.2f", segment.confidence))")

            // Skip if too many words (likely noise/background)
            if words.count > maxWordsLimit {
                stats.skippedTooManyWords += 1
                print("[Matcher]   SKIPPED: Too many words (\(words.count) > \(maxWordsLimit))")
                continue
            }

            for word in words {
                stats.totalWords += 1
                let matchResult = getMatchedKeyword(word)

                if let (matchedKeyword, matchType) = matchResult {
                    stats.wordsMatched += 1
                    let confidence = computeConfidence(
                        segment: segment,
                        matchedKeyword: matchedKeyword,
                        matchType: matchType
                    )
                    print("[Matcher]   Word \"\(word)\" -> \(matchedKeyword.rawValue) (\(matchType.description))")
                    print("[Matcher]     Computed confidence: \(String(format: "%.2f", confidence))")

                    if confidence >= threshold {
                        let detection = KeywordDetection(
                            keyword: matchedKeyword,
                            tStartS: segment.startS,
                            tEndS: segment.endS,
                            confidence: confidence,
                            rawText: segment.text
                        )
                        detections.append(detection)
                        stats.detectionsAdded += 1
                        print("[Matcher]     ACCEPTED: Added to detections")
                    } else {
                        stats.rejectedLowConfidence += 1
                        print("[Matcher]     REJECTED: Confidence \(String(format: "%.2f", confidence)) < threshold \(String(format: "%.2f", threshold))")
                    }
                } else {
                    print("[Matcher]   Word \"\(word)\" -> no match")
                }
            }
        }

        print("[Matcher] ----------------------------------------")
        print("[Matcher] Before deduplication: \(detections.count) detections")

        let result: [KeywordDetection]
        if settings.enableDeduplication {
            result = deduplicateDetections(detections, windowSeconds: settings.deduplicationWindowSeconds)
            stats.deduplicated = detections.count - result.count
            print("[Matcher] After deduplication: \(result.count) detections (\(stats.deduplicated) removed)")
        } else {
            result = detections
            print("[Matcher] Deduplication disabled, keeping all \(detections.count) detections")
        }

        // Print final summary
        print("[Matcher] ========================================")
        print("[Matcher] SUMMARY")
        print("[Matcher] ========================================")
        print("[Matcher] Total segments processed: \(stats.totalSegments)")
        print("[Matcher] Segments skipped (too many words): \(stats.skippedTooManyWords)")
        print("[Matcher] Total words analyzed: \(stats.totalWords)")
        print("[Matcher] Words matched to keywords: \(stats.wordsMatched)")
        print("[Matcher] Detections added: \(stats.detectionsAdded)")
        print("[Matcher] Rejected (low confidence): \(stats.rejectedLowConfidence)")
        print("[Matcher] Deduplicated: \(stats.deduplicated)")
        print("[Matcher] Final detections: \(result.count)")

        if !result.isEmpty {
            print("[Matcher] ----------------------------------------")
            print("[Matcher] Final keyword detections:")
            for (i, detection) in result.enumerated() {
                print("[Matcher]   \(i + 1). \(detection.keyword.rawValue.uppercased()) at \(String(format: "%.2f", detection.tStartS))s (conf: \(String(format: "%.2f", detection.confidence)), raw: \"\(detection.rawText)\")")
            }
        }
        print("[Matcher] ========================================")

        return result
    }

    /// Statistics for keyword matching
    private struct MatchingStats {
        var totalSegments = 0
        var skippedTooManyWords = 0
        var totalWords = 0
        var wordsMatched = 0
        var detectionsAdded = 0
        var rejectedLowConfidence = 0
        var deduplicated = 0
    }

    // MARK: - Private Helpers

    /// Normalize text for matching
    private static func normalizeText(_ text: String) -> String {
        let lowercased = text.lowercased()
        // Remove punctuation, keep only letters, numbers, and spaces
        let cleaned = lowercased.unicodeScalars.filter { char in
            CharacterSet.alphanumerics.contains(char) || CharacterSet.whitespaces.contains(char)
        }
        return String(String.UnicodeScalarView(cleaned)).trimmingCharacters(in: .whitespaces)
    }

    /// Get matched keyword for a word using hybrid matching
    /// Priority: Exact → Confusion Map → Levenshtein → Metaphone
    private static func getMatchedKeyword(_ word: String) -> (keyword: TargetKeyword, matchType: MatchType)? {
        let normalized = normalizeText(word)

        // Tier 1: Exact match (highest confidence)
        if let keyword = TargetKeyword(rawValue: normalized) {
            return (keyword, .exact)
        }

        // Tier 2: Confusion map (manual overrides for known Whisper errors)
        if let keyword = confusionMap[normalized] {
            return (keyword, .confusionMap)
        }

        // Tier 3: Levenshtein distance (catches typos/similar spellings)
        for keyword in TargetKeyword.allCases {
            let distance = StringMatching.levenshteinDistance(normalized, keyword.rawValue)

            if distance == 1 {
                return (keyword, .levenshtein1)
            }
            if distance == 2 && normalized.count >= 3 {
                return (keyword, .levenshtein2)
            }
        }

        // Tier 4: Double Metaphone (catches phonetic matches like "write"→"right")
        for keyword in TargetKeyword.allCases {
            if StringMatching.phoneticMatch(normalized, keyword.rawValue) {
                return (keyword, .metaphone)
            }
        }

        return nil
    }

    /// Compute confidence score for a match based on match type
    private static func computeConfidence(
        segment: TranscriptionSegment,
        matchedKeyword: TargetKeyword,
        matchType: MatchType
    ) -> Double {
        let normalized = normalizeText(segment.text)
        let words = normalized.split(separator: " ")
            .map { String($0) }
            .filter { !$0.isEmpty }

        var confidence = segment.confidence

        // Apply match type confidence boost for single-word matches
        if words.count == 1 {
            confidence = min(0.95, confidence + matchType.confidenceBoost)
        }
        // Two words still acceptable but cap confidence
        else if words.count == 2 {
            confidence = min(0.85, confidence)
        }
        // More than 2 words, reduce confidence
        else if words.count > 2 {
            confidence *= 0.7
        }

        // Apply match type multiplier (penalty for non-exact matches)
        confidence *= matchType.confidenceMultiplier

        return (confidence * 100).rounded() / 100
    }

    /// Remove duplicate detections of same keyword within window
    /// - Parameters:
    ///   - detections: Array of keyword detections
    ///   - windowSeconds: Time window for deduplication (uses DebugSettings if nil)
    private static func deduplicateDetections(
        _ detections: [KeywordDetection],
        windowSeconds: Double? = nil
    ) -> [KeywordDetection] {
        guard !detections.isEmpty else { return [] }

        let window = windowSeconds ?? DebugSettings.shared.deduplicationWindowSeconds

        // Sort by start time
        let sorted = detections.sorted { $0.tStartS < $1.tStartS }

        var result: [KeywordDetection] = []

        for detection in sorted {
            // Find if there's a recent detection of the same keyword within window
            if let existingIndex = result.firstIndex(where: { existing in
                existing.keyword == detection.keyword &&
                abs(existing.tStartS - detection.tStartS) < window
            }) {
                // Keep the one with higher confidence
                if detection.confidence > result[existingIndex].confidence {
                    print("[Matcher] Dedup: Replacing \(detection.keyword.rawValue) at \(String(format: "%.2f", result[existingIndex].tStartS))s with better match at \(String(format: "%.2f", detection.tStartS))s")
                    result[existingIndex] = detection
                } else {
                    print("[Matcher] Dedup: Removing duplicate \(detection.keyword.rawValue) at \(String(format: "%.2f", detection.tStartS))s (within \(String(format: "%.1f", window))s of \(String(format: "%.2f", result[existingIndex].tStartS))s)")
                }
            } else {
                result.append(detection)
            }
        }

        return result
    }
}
