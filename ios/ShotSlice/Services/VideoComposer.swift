import Foundation
import AVFoundation
import CoreImage
import Photos
import CoreText
import UIKit

/// Video composition service
/// Creates highlight reels organized by keyword with section headers
final class VideoComposer {

    // MARK: - Configuration

    /// Duration of section header overlays in seconds
    static let headerDuration: Double = 3.0

    /// Duration of each clip (before keyword end time)
    static let clipDuration: Double = 4.0

    /// Progress callback: (progress 0-1, message)
    var onProgress: ((Double, String) -> Void)?

    // MARK: - Public API

    /// Create highlight video from detections
    /// - Parameters:
    ///   - videoURL: Source video URL
    ///   - detections: Keyword detections to include
    /// - Returns: URL of the composed video (in temp directory)
    func createHighlightVideo(
        from videoURL: URL,
        detections: [KeywordDetection]
    ) async throws -> URL {
        print("[Composer] Starting composition from \(videoURL.lastPathComponent)")
        print("[Composer] Total detections: \(detections.count)")

        // Group detections by keyword in fixed order
        let groupedClips = groupDetectionsByKeyword(detections)

        // Count total clips
        let totalClips = groupedClips.reduce(0) { $0 + $1.clips.count }
        print("[Composer] Total clips to include: \(totalClips)")

        guard totalClips > 0 else {
            throw ComposerError.noClips
        }

        // Load source asset
        let sourceAsset = AVURLAsset(url: videoURL)
        let duration = try await sourceAsset.load(.duration)
        let videoDuration = CMTimeGetSeconds(duration)
        print("[Composer] Source video duration: \(String(format: "%.2f", videoDuration))s")

        // Load tracks
        let videoTracks = try await sourceAsset.loadTracks(withMediaType: .video)
        let audioTracks = try await sourceAsset.loadTracks(withMediaType: .audio)

        guard let sourceVideoTrack = videoTracks.first else {
            throw ComposerError.noVideoTrack
        }

        let sourceAudioTrack = audioTracks.first

        // Get video properties
        let naturalSize = try await sourceVideoTrack.load(.naturalSize)
        let preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
        let transformedSize = naturalSize.applying(preferredTransform)
        let videoSize = CGSize(
            width: abs(transformedSize.width),
            height: abs(transformedSize.height)
        )
        print("[Composer] Video size: \(Int(videoSize.width))x\(Int(videoSize.height))")

        // Create composition
        let composition = AVMutableComposition()

        guard let compositionVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw ComposerError.trackCreationFailed
        }

        var compositionAudioTrack: AVMutableCompositionTrack?
        if sourceAudioTrack != nil {
            compositionAudioTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        }

        // Track current time in composition
        var currentTime = CMTime.zero
        var layerInstructions: [AVMutableVideoCompositionLayerInstruction] = []
        var headerTimes: [(keyword: TargetKeyword, time: CMTime, duration: CMTime)] = []

        let timescale: CMTimeScale = 600

        // Process each keyword section
        var clipIndex = 0
        for section in groupedClips {
            guard !section.clips.isEmpty else { continue }

            print("[Composer] Processing section: \(section.keyword.displayName) with \(section.clips.count) clips")

            // Add header placeholder time (actual overlay added via video composition)
            let headerTime = currentTime
            let headerCMDuration = CMTime(seconds: Self.headerDuration, preferredTimescale: timescale)
            headerTimes.append((keyword: section.keyword, time: headerTime, duration: headerCMDuration))

            // We need to insert video content for the header duration
            // Use the beginning of the first clip as background (no scaling - just use actual footage)
            if let firstClip = section.clips.first {
                let clipStartTime = CMTime(seconds: max(0, firstClip.startTime), preferredTimescale: timescale)
                // Insert actual video content for the header duration (avoids scaleTimeRange issues)
                let headerSourceRange = CMTimeRange(start: clipStartTime, duration: headerCMDuration)

                do {
                    try compositionVideoTrack.insertTimeRange(
                        headerSourceRange,
                        of: sourceVideoTrack,
                        at: currentTime
                    )
                    // No audio for header section - keeps it clean with just the text overlay
                } catch {
                    print("[Composer] Warning: Could not insert header background: \(error)")
                }
            }

            currentTime = CMTimeAdd(currentTime, headerCMDuration)

            // Add clips for this section
            for clip in section.clips {
                clipIndex += 1
                let progress = Double(clipIndex) / Double(totalClips)
                onProgress?(progress * 0.8, "Adding clip \(clipIndex)/\(totalClips)")

                let clipStartTime = CMTime(seconds: max(0, clip.startTime), preferredTimescale: timescale)
                let clipEndTime = CMTime(seconds: min(videoDuration, clip.endTime), preferredTimescale: timescale)
                let clipDuration = CMTimeSubtract(clipEndTime, clipStartTime)

                let sourceRange = CMTimeRange(start: clipStartTime, duration: clipDuration)

                do {
                    try compositionVideoTrack.insertTimeRange(
                        sourceRange,
                        of: sourceVideoTrack,
                        at: currentTime
                    )

                    if let audioTrack = sourceAudioTrack, let compAudioTrack = compositionAudioTrack {
                        try compAudioTrack.insertTimeRange(
                            sourceRange,
                            of: audioTrack,
                            at: currentTime
                        )
                    }

                    currentTime = CMTimeAdd(currentTime, clipDuration)
                } catch {
                    print("[Composer] Warning: Could not insert clip: \(error)")
                }
            }
        }

        // Apply video transform
        compositionVideoTrack.preferredTransform = preferredTransform

        // Create video composition with text overlays
        // Note: AVVideoCompositionCoreAnimationTool crashes on Simulator due to XPC memory sharing issues
        #if targetEnvironment(simulator)
        let videoComposition = createSimpleVideoComposition(
            composition: composition,
            videoTrack: compositionVideoTrack,
            videoSize: videoSize,
            transform: preferredTransform
        )
        print("[Composer] Running on Simulator - text overlays disabled")
        #else
        let videoComposition = try await createVideoComposition(
            composition: composition,
            videoTrack: compositionVideoTrack,
            videoSize: videoSize,
            transform: preferredTransform,
            headerTimes: headerTimes
        )
        #endif

        // Export
        onProgress?(0.85, "Exporting video...")
        let outputURL = try await exportVideo(
            composition: composition,
            videoComposition: videoComposition
        )

        print("[Composer] Composition complete: \(outputURL.lastPathComponent)")
        return outputURL
    }

    /// Save video to camera roll
    /// - Parameter videoURL: URL of video to save
    static func saveToPhotoLibrary(videoURL: URL) async throws {
        print("[Composer] Saving to photo library...")

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: videoURL)
        }

        print("[Composer] Saved to photo library successfully")
    }

    // MARK: - Private Helpers

    /// Group detections by keyword and extract clips
    private func groupDetectionsByKeyword(_ detections: [KeywordDetection]) -> [(keyword: TargetKeyword, clips: [VideoClip])] {
        var result: [(keyword: TargetKeyword, clips: [VideoClip])] = []

        for keyword in KEYWORD_ORDER {
            let keywordDetections = detections.filter { $0.keyword == keyword }

            let clips = keywordDetections.map { detection -> VideoClip in
                // Clip ends at keyword end time, starts 4 seconds before
                let endTime = detection.tEndS
                let startTime = max(0, endTime - Self.clipDuration)
                return VideoClip(keyword: keyword, startTime: startTime, endTime: endTime)
            }

            if !clips.isEmpty {
                result.append((keyword: keyword, clips: clips))
            }
        }

        return result
    }

    /// Create simple video composition without text overlays (for Simulator compatibility)
    private func createSimpleVideoComposition(
        composition: AVMutableComposition,
        videoTrack: AVMutableCompositionTrack,
        videoSize: CGSize,
        transform: CGAffineTransform
    ) -> AVMutableVideoComposition {
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = videoSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(transform, at: .zero)

        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        return videoComposition
    }

    /// Create video composition with text overlays for headers
    private func createVideoComposition(
        composition: AVMutableComposition,
        videoTrack: AVMutableCompositionTrack,
        videoSize: CGSize,
        transform: CGAffineTransform,
        headerTimes: [(keyword: TargetKeyword, time: CMTime, duration: CMTime)]
    ) async throws -> AVMutableVideoComposition {
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = videoSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        // Create parent layer and video layer
        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: videoSize)

        let videoLayer = CALayer()
        videoLayer.frame = CGRect(origin: .zero, size: videoSize)
        parentLayer.addSublayer(videoLayer)

        // Add text layers for each header
        // AVCoreAnimationBeginTimeAtZero is required when using AVVideoCompositionCoreAnimationTool
        // All animation beginTime values must be offset by this constant (1.0)
        let animationStartTime = AVCoreAnimationBeginTimeAtZero

        for header in headerTimes {
            let textLayer = createTextLayer(
                text: header.keyword.displayName,
                size: videoSize
            )

            // Create animation to show/hide the text
            // beginTime must be offset by AVCoreAnimationBeginTimeAtZero for proper sync
            let showAnimation = CABasicAnimation(keyPath: "opacity")
            showAnimation.fromValue = 0
            showAnimation.toValue = 1
            showAnimation.beginTime = animationStartTime + CMTimeGetSeconds(header.time)
            showAnimation.duration = 0.1
            showAnimation.fillMode = .forwards
            showAnimation.isRemovedOnCompletion = false

            let hideAnimation = CABasicAnimation(keyPath: "opacity")
            hideAnimation.fromValue = 1
            hideAnimation.toValue = 0
            hideAnimation.beginTime = animationStartTime + CMTimeGetSeconds(header.time) + CMTimeGetSeconds(header.duration)
            hideAnimation.duration = 0.1
            hideAnimation.fillMode = .forwards
            hideAnimation.isRemovedOnCompletion = false

            let animationGroup = CAAnimationGroup()
            animationGroup.animations = [showAnimation, hideAnimation]
            animationGroup.beginTime = animationStartTime
            animationGroup.duration = CMTimeGetSeconds(composition.duration) + 1.0
            animationGroup.isRemovedOnCompletion = false
            animationGroup.fillMode = .both

            textLayer.opacity = 0
            textLayer.add(animationGroup, forKey: "visibility")

            parentLayer.addSublayer(textLayer)
        }

        // Apply animation tool
        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )

        // Create instruction
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(transform, at: .zero)

        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        return videoComposition
    }

    /// Create centered text layer for section header
    private func createTextLayer(text: String, size: CGSize) -> CATextLayer {
        let textLayer = CATextLayer()
        textLayer.string = text
        textLayer.font = CTFontCreateWithName("Helvetica-Bold" as CFString, 72, nil)
        textLayer.fontSize = 72
        textLayer.foregroundColor = UIColor.white.cgColor
        textLayer.backgroundColor = UIColor.black.withAlphaComponent(0.5).cgColor
        textLayer.alignmentMode = .center
        textLayer.contentsScale = UIScreen.main.scale

        // Size and position
        let textHeight: CGFloat = 100
        textLayer.frame = CGRect(
            x: 0,
            y: (size.height - textHeight) / 2,
            width: size.width,
            height: textHeight
        )

        return textLayer
    }

    /// Export composed video to file
    private func exportVideo(
        composition: AVMutableComposition,
        videoComposition: AVMutableVideoComposition
    ) async throws -> URL {
        // Create output URL
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShotSlice_\(Int(Date().timeIntervalSince1970)).mp4")

        // Remove existing file if any
        try? FileManager.default.removeItem(at: outputURL)

        // Create export session
        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw ComposerError.exportSessionFailed
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.videoComposition = videoComposition
        exportSession.shouldOptimizeForNetworkUse = true

        // Export
        await exportSession.export()

        guard exportSession.status == .completed else {
            throw ComposerError.exportFailed(exportSession.error?.localizedDescription ?? "Unknown error")
        }

        return outputURL
    }
}

// MARK: - Errors

enum ComposerError: LocalizedError {
    case noClips
    case noVideoTrack
    case trackCreationFailed
    case exportSessionFailed
    case exportFailed(String)
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .noClips:
            return "No clips to include in video"
        case .noVideoTrack:
            return "Source video has no video track"
        case .trackCreationFailed:
            return "Failed to create composition track"
        case .exportSessionFailed:
            return "Failed to create export session"
        case .exportFailed(let reason):
            return "Export failed: \(reason)"
        case .saveFailed(let reason):
            return "Failed to save to camera roll: \(reason)"
        }
    }
}

