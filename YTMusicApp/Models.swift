import Foundation
import UIKit

struct Song: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var artist: String
    var fileName: String
    var artworkFileName: String?
    var duration: Double
    var addedAt: Date
    var sourceURL: String?
}

struct Playlist: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var songIDs: [String]
    var createdAt: Date
}

enum Storage {
    static let songsDir: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let supportDir: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("YTMusicApp", isDirectory: true)
    static let artworkDir: URL = supportDir.appendingPathComponent("Artwork", isDirectory: true)
    static let libraryFile: URL = supportDir.appendingPathComponent("library.json")
    static let favoritesFile: URL = supportDir.appendingPathComponent("favorites.json")
    static let playlistsFile: URL = supportDir.appendingPathComponent("playlists.json")

    static func prepare() {
        try? FileManager.default.createDirectory(at: artworkDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: songsDir, withIntermediateDirectories: true)
    }

    static func songURL(_ song: Song) -> URL {
        songsDir.appendingPathComponent(song.fileName)
    }

    static func artworkURL(_ song: Song) -> URL? {
        guard let name = song.artworkFileName else { return nil }
        return artworkDir.appendingPathComponent(name)
    }

    static func uniqueFileName(base: String, ext: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = base.components(separatedBy: forbidden).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = cleaned.isEmpty ? "Song" : String(cleaned.prefix(80))
        var name = "\(stem).\(ext)"
        var counter = 2
        while FileManager.default.fileExists(atPath: songsDir.appendingPathComponent(name).path) {
            name = "\(stem) \(counter).\(ext)"
            counter += 1
        }
        return name
    }
}

final class ArtworkCache {
    static let shared = ArtworkCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(for song: Song) -> UIImage? {
        guard let url = Storage.artworkURL(song) else { return nil }
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    func remove(_ song: Song) {
        guard let url = Storage.artworkURL(song) else { return }
        cache.removeObject(forKey: url.path as NSString)
    }
}

extension UIImage {
    func squareArtwork(side output: CGFloat) -> UIImage {
        let width = size.width
        let height = size.height
        var side = min(width, height)
        if height > 0, abs(width / height - 4.0 / 3.0) < 0.05 {
            side = width * 9.0 / 16.0
        }
        let originX = (width - side) / 2
        let originY = (height - side) / 2
        let scale = output / side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: output, height: output), format: format)
        return renderer.image { _ in
            draw(in: CGRect(x: -originX * scale, y: -originY * scale, width: width * scale, height: height * scale))
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0:00" }
    let total = Int(seconds.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}

func formatLongTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0 min" }
    let minutes = max(1, Int((seconds / 60).rounded()))
    if minutes < 60 {
        return "\(minutes) min"
    }
    return "\(minutes / 60) h \(minutes % 60) min"
}
