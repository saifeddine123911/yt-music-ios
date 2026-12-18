import Foundation
import AVFoundation

enum AudioFixer {
    static func remux(_ source: URL) async -> URL? {
        let isAudioOnly = source.pathExtension.lowercased() == "m4a"
        let presets = isAudioOnly
            ? [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A]
            : [AVAssetExportPresetAppleM4A]
        for preset in presets {
            if let output = await export(source, preset: preset) {
                return output
            }
        }
        return nil
    }

    private static func export(_ source: URL, preset: String) async -> URL? {
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { return nil }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")
        session.outputURL = output
        session.outputFileType = .m4a
        session.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously {
                continuation.resume()
            }
        }
        guard session.status == .completed, FileManager.default.fileExists(atPath: output.path) else {
            try? FileManager.default.removeItem(at: output)
            return nil
        }
        return output
    }

    static func duration(of url: URL) async -> Double {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        if let tracks = try? await asset.loadTracks(withMediaType: .audio),
           let track = tracks.first,
           let range = try? await track.load(.timeRange) {
            let seconds = CMTimeGetSeconds(range.duration)
            if seconds.isFinite && seconds > 0 {
                return seconds
            }
        }
        if let time = try? await asset.load(.duration) {
            let seconds = CMTimeGetSeconds(time)
            if seconds.isFinite && seconds > 0 {
                return seconds
            }
        }
        return 0
    }
}
