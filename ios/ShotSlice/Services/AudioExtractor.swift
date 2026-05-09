import Foundation
import AVFoundation

/// Audio extraction service using AVFoundation
/// Extracts mono 16kHz PCM audio from video files
final class AudioExtractor {

    /// Target sample rate for Whisper
    static let targetSampleRate: Int = 16000

    // MARK: - Public API

    /// Extract audio from video URL
    /// - Parameter videoURL: URL of the video file
    /// - Returns: Audio samples as Float array (mono, 16kHz)
    static func extractAudio(from videoURL: URL) async throws -> [Float] {
        print("[AudioExtractor] Starting extraction from: \(videoURL.lastPathComponent)")

        let asset = AVURLAsset(url: videoURL)

        // Load audio track
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else {
            throw AudioExtractorError.noAudioTrack
        }

        print("[AudioExtractor] Found audio track")

        // Get duration
        let duration = try await asset.load(.duration)
        let durationSeconds = CMTimeGetSeconds(duration)
        print("[AudioExtractor] Video duration: \(String(format: "%.2f", durationSeconds)) seconds")

        // Create reader
        let reader = try AVAssetReader(asset: asset)

        // Configure output settings for mono 16kHz PCM
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: targetSampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]

        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false

        reader.add(output)

        guard reader.startReading() else {
            throw AudioExtractorError.readerFailed(reader.error?.localizedDescription ?? "Unknown error")
        }

        // Read all samples
        var audioSamples: [Float] = []
        let expectedSamples = Int(durationSeconds * Double(targetSampleRate))
        audioSamples.reserveCapacity(expectedSamples)

        while let sampleBuffer = output.copyNextSampleBuffer() {
            let samples = try extractSamples(from: sampleBuffer)
            audioSamples.append(contentsOf: samples)
            CMSampleBufferInvalidate(sampleBuffer)
        }

        guard reader.status == .completed else {
            throw AudioExtractorError.readerFailed(reader.error?.localizedDescription ?? "Incomplete reading")
        }

        print("[AudioExtractor] Extracted \(audioSamples.count) samples")
        print("[AudioExtractor] Audio duration: \(String(format: "%.2f", Double(audioSamples.count) / Double(targetSampleRate))) seconds")

        return audioSamples
    }

    // MARK: - Private Helpers

    /// Extract Float samples from CMSampleBuffer
    private static func extractSamples(from sampleBuffer: CMSampleBuffer) throws -> [Float] {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            return []
        }

        var length = 0
        var dataPointer: UnsafeMutablePointer<Int8>?

        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: nil,
            totalLengthOut: &length,
            dataPointerOut: &dataPointer
        )

        guard status == kCMBlockBufferNoErr, let data = dataPointer else {
            throw AudioExtractorError.bufferReadFailed
        }

        // Convert to Float array
        let floatCount = length / MemoryLayout<Float>.size
        var samples = [Float](repeating: 0, count: floatCount)

        data.withMemoryRebound(to: Float.self, capacity: floatCount) { floatPtr in
            for i in 0..<floatCount {
                samples[i] = floatPtr[i]
            }
        }

        return samples
    }
}

// MARK: - Errors

enum AudioExtractorError: LocalizedError {
    case noAudioTrack
    case readerFailed(String)
    case bufferReadFailed

    var errorDescription: String? {
        switch self {
        case .noAudioTrack:
            return "No audio track found in video"
        case .readerFailed(let reason):
            return "Audio reader failed: \(reason)"
        case .bufferReadFailed:
            return "Failed to read audio buffer"
        }
    }
}
