import Foundation
import Accelerate

/// Voice Activity Detection processor
/// Ported from workers/vadWorker.ts
final class VADProcessor {

    // MARK: - Public API

    /// Detect speech segments in audio data
    /// - Parameters:
    ///   - audioData: Audio samples as Float array (mono)
    ///   - sampleRate: Sample rate in Hz (typically 16000)
    ///   - params: VAD parameters (optional, uses defaults with DebugSettings override for energy threshold)
    /// - Returns: Array of speech segments with timestamps
    static func detectSpeechSegments(
        audioData: [Float],
        sampleRate: Int,
        params: VADParams? = nil
    ) -> [SpeechSegment] {
        // Use provided params or create defaults with DebugSettings energy threshold
        var vadParams = params ?? VADParams()
        vadParams.energyThreshold = DebugSettings.shared.vadEnergyThreshold

        let frameSamples = Int((Double(vadParams.frameSizeMs) / 1000.0) * Double(sampleRate))
        let numFrames = audioData.count / frameSamples

        print("[VAD] ========================================")
        print("[VAD] Starting Voice Activity Detection")
        print("[VAD] ========================================")
        print("[VAD] Input: \(audioData.count) samples at \(sampleRate) Hz")
        print("[VAD] Audio duration: \(String(format: "%.2f", Double(audioData.count) / Double(sampleRate))) seconds")
        print("[VAD] Frame size: \(vadParams.frameSizeMs)ms (\(frameSamples) samples), \(numFrames) frames")
        print("[VAD] Settings:")
        print("[VAD]   - Base energy threshold: \(String(format: "%.6f", vadParams.energyThreshold))")
        print("[VAD]   - Min speech duration: \(vadParams.minSpeechMs)ms")
        print("[VAD]   - Min silence duration: \(vadParams.minSilenceMs)ms")
        print("[VAD]   - Speech padding: \(vadParams.speechPadMs)ms")
        print("[VAD]   - Merge gap: \(vadParams.mergeGapMs)ms")
        print("[VAD] ----------------------------------------")

        // Check audio levels
        var maxAmp: Float = 0
        var minAmp: Float = Float.greatestFiniteMagnitude
        var sumAmp: Float = 0
        for sample in audioData {
            let abs = Swift.abs(sample)
            if abs > maxAmp { maxAmp = abs }
            if abs < minAmp && abs > 0 { minAmp = abs }
            sumAmp += abs
        }
        let avgAmp = sumAmp / Float(audioData.count)
        print("[VAD] Audio amplitude stats:")
        print("[VAD]   - Max: \(String(format: "%.4f", maxAmp))")
        print("[VAD]   - Min (non-zero): \(String(format: "%.6f", minAmp))")
        print("[VAD]   - Average: \(String(format: "%.6f", avgAmp))")

        // Check if audio is too quiet
        if maxAmp < 0.01 {
            print("[VAD] WARNING: Audio appears very quiet (max amplitude \(String(format: "%.4f", maxAmp)) < 0.01)")
        }

        // Compute energy for each frame
        var energies: [Double] = []
        for i in 0..<numFrames {
            let start = i * frameSamples
            let end = min(start + frameSamples, audioData.count)
            let frame = Array(audioData[start..<end])
            energies.append(computeEnergy(frame))
        }

        // Adaptive threshold: use percentile of energies
        let sortedEnergies = energies.sorted()
        let noiseFloorIndex = Int(Double(sortedEnergies.count) * 0.3)
        let noiseFloor = noiseFloorIndex < sortedEnergies.count ? sortedEnergies[noiseFloorIndex] : 0
        let threshold = max(vadParams.energyThreshold, noiseFloor * 3)

        let maxEnergy = sortedEnergies.last ?? 0
        let minEnergy = sortedEnergies.first ?? 0
        let medianIndex = sortedEnergies.count / 2
        let medianEnergy = medianIndex < sortedEnergies.count ? sortedEnergies[medianIndex] : 0
        let p10Index = Int(Double(sortedEnergies.count) * 0.1)
        let p90Index = Int(Double(sortedEnergies.count) * 0.9)
        let p10Energy = p10Index < sortedEnergies.count ? sortedEnergies[p10Index] : 0
        let p90Energy = p90Index < sortedEnergies.count ? sortedEnergies[p90Index] : 0

        print("[VAD] Frame energy stats:")
        print("[VAD]   - Min: \(String(format: "%.6f", minEnergy))")
        print("[VAD]   - P10: \(String(format: "%.6f", p10Energy))")
        print("[VAD]   - Median: \(String(format: "%.6f", medianEnergy))")
        print("[VAD]   - P90: \(String(format: "%.6f", p90Energy))")
        print("[VAD]   - Max: \(String(format: "%.4f", maxEnergy))")
        print("[VAD]   - Noise floor (P30): \(String(format: "%.6f", noiseFloor))")
        print("[VAD] Threshold calculation:")
        print("[VAD]   - Base threshold: \(String(format: "%.6f", vadParams.energyThreshold))")
        print("[VAD]   - Adaptive (noise floor * 3): \(String(format: "%.6f", noiseFloor * 3))")
        print("[VAD]   - Final threshold: \(String(format: "%.6f", threshold))")

        // Mark speech frames
        let isSpeech = energies.map { $0 > threshold }
        let speechFrameCount = isSpeech.filter { $0 }.count
        let speechPercentage = Double(speechFrameCount) / Double(numFrames) * 100
        print("[VAD] ----------------------------------------")
        print("[VAD] Speech detection:")
        print("[VAD]   - Speech frames: \(speechFrameCount) of \(numFrames) (\(String(format: "%.1f", speechPercentage))%)")

        if speechFrameCount == 0 {
            print("[VAD] WARNING: No speech frames detected!")
            print("[VAD] Suggestion: Try lowering the energy threshold in Debug Settings")
        } else if speechPercentage > 80 {
            print("[VAD] WARNING: Very high speech percentage - threshold may be too low")
        }

        // Apply minimum speech duration
        let minSpeechFrames = Int(ceil(Double(vadParams.minSpeechMs) / Double(vadParams.frameSizeMs)))
        let minSilenceFrames = Int(ceil(Double(vadParams.minSilenceMs) / Double(vadParams.frameSizeMs)))

        // Find raw segments
        var rawSegments: [(startFrame: Int, endFrame: Int)] = []
        var inSpeech = false
        var speechStart = 0
        var silenceCount = 0

        for i in 0..<isSpeech.count {
            if isSpeech[i] {
                if !inSpeech {
                    inSpeech = true
                    speechStart = i
                }
                silenceCount = 0
            } else if inSpeech {
                silenceCount += 1
                if silenceCount >= minSilenceFrames {
                    let speechEnd = i - silenceCount
                    if speechEnd - speechStart >= minSpeechFrames {
                        rawSegments.append((startFrame: speechStart, endFrame: speechEnd))
                    }
                    inSpeech = false
                    silenceCount = 0
                }
            }
        }

        // Handle end of audio
        if inSpeech {
            let speechEnd = isSpeech.count - silenceCount
            if speechEnd - speechStart >= minSpeechFrames {
                rawSegments.append((startFrame: speechStart, endFrame: speechEnd))
            }
        }

        // Merge close segments
        let mergeGapFrames = Int(ceil(Double(vadParams.mergeGapMs) / Double(vadParams.frameSizeMs)))
        var mergedSegments: [(startFrame: Int, endFrame: Int)] = []

        for seg in rawSegments {
            if mergedSegments.isEmpty {
                mergedSegments.append(seg)
            } else {
                var last = mergedSegments[mergedSegments.count - 1]
                if seg.startFrame - last.endFrame <= mergeGapFrames {
                    last.endFrame = seg.endFrame
                    mergedSegments[mergedSegments.count - 1] = last
                } else {
                    mergedSegments.append(seg)
                }
            }
        }

        // Convert to milliseconds with padding
        let padFrames = Int(ceil(Double(vadParams.speechPadMs) / Double(vadParams.frameSizeMs)))
        let audioDurationMs = Int((Double(audioData.count) / Double(sampleRate)) * 1000)

        let segments = mergedSegments.map { seg -> SpeechSegment in
            let startMs = max(0, (seg.startFrame - padFrames) * vadParams.frameSizeMs)
            let endMs = min(audioDurationMs, (seg.endFrame + padFrames) * vadParams.frameSizeMs)
            return SpeechSegment(startMs: startMs, endMs: endMs)
        }

        // Calculate total speech duration
        let totalSpeechMs = segments.reduce(0) { $0 + $1.durationMs }
        let totalSpeechPercent = Double(totalSpeechMs) / Double(audioDurationMs) * 100

        print("[VAD] ========================================")
        print("[VAD] SUMMARY")
        print("[VAD] ========================================")
        print("[VAD] Detected \(segments.count) speech segments")
        print("[VAD] Total speech duration: \(totalSpeechMs)ms (\(String(format: "%.1f", totalSpeechPercent))% of audio)")
        print("[VAD] ----------------------------------------")
        for (i, seg) in segments.enumerated() {
            let startSec = String(format: "%.2f", Double(seg.startMs) / 1000.0)
            let endSec = String(format: "%.2f", Double(seg.endMs) / 1000.0)
            print("[VAD]   Segment \(i + 1): \(startSec)s - \(endSec)s (\(seg.durationMs)ms)")
        }
        print("[VAD] ========================================")

        if segments.isEmpty {
            print("[VAD] WARNING: No speech segments detected!")
            print("[VAD] Possible causes:")
            print("[VAD]   1. Audio is too quiet - try lowering VAD energy threshold")
            print("[VAD]   2. Speech is too short - check min speech duration")
            print("[VAD]   3. Too much background noise")
        }

        return segments
    }

    // MARK: - Private Helpers

    /// Compute RMS energy of audio frame
    private static func computeEnergy(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0 }

        var sum: Float = 0
        for sample in samples {
            sum += sample * sample
        }
        return Double(sqrt(sum / Float(samples.count)))
    }
}
