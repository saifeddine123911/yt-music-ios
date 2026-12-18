import Foundation
import AVFoundation
import UIKit

struct AudioMetadata {
    var title: String?
    var artist: String?
    var artwork: Data?
    var duration: Double = 0
}

@MainActor
final class Library: ObservableObject {
    @Published private(set) var songs: [Song] = []
    @Published private(set) var favoriteIDs: Set<String> = []
    @Published private(set) var playlists: [Playlist] = []

    static let audioExtensions: Set<String> = ["m4a", "mp3", "mp4", "aac", "wav", "aif", "aiff", "caf"]

    private var isRepairing = false

    init() {
        Storage.prepare()
        load()
        loadCollections()
        Task {
            await repairDownloadedSongs()
        }
    }

    var favoriteSongs: [Song] {
        songs.filter { favoriteIDs.contains($0.id) }
    }

    func isFavorite(_ song: Song) -> Bool {
        favoriteIDs.contains(song.id)
    }

    func toggleFavorite(_ song: Song) {
        if favoriteIDs.contains(song.id) {
            favoriteIDs.remove(song.id)
        } else {
            favoriteIDs.insert(song.id)
        }
        saveFavorites()
    }

    func playlist(id: String) -> Playlist? {
        playlists.first { $0.id == id }
    }

    func songs(in playlist: Playlist) -> [Song] {
        let lookup = Dictionary(songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return playlist.songIDs.compactMap { lookup[$0] }
    }

    func contains(_ song: Song, inPlaylist id: String) -> Bool {
        playlist(id: id)?.songIDs.contains(song.id) ?? false
    }

    @discardableResult
    func createPlaylist(named name: String, with songIDs: [String] = []) -> Playlist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var unique: [String] = []
        for id in songIDs where !unique.contains(id) {
            unique.append(id)
        }
        let playlist = Playlist(
            id: UUID().uuidString,
            name: trimmed.isEmpty ? "Playlist \(playlists.count + 1)" : String(trimmed.prefix(60)),
            songIDs: unique,
            createdAt: Date()
        )
        playlists.insert(playlist, at: 0)
        savePlaylists()
        return playlist
    }

    func renamePlaylist(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = String(trimmed.prefix(60))
        savePlaylists()
    }

    func deletePlaylist(_ id: String) {
        playlists.removeAll { $0.id == id }
        savePlaylists()
    }

    func add(_ song: Song, toPlaylist id: String) {
        guard let index = playlists.firstIndex(where: { $0.id == id }),
              !playlists[index].songIDs.contains(song.id) else { return }
        playlists[index].songIDs.append(song.id)
        savePlaylists()
    }

    func remove(_ song: Song, fromPlaylist id: String) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].songIDs.removeAll { $0 == song.id }
        savePlaylists()
    }

    func setSongs(_ selected: Set<String>, forPlaylist id: String) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        var ordered = playlists[index].songIDs.filter { selected.contains($0) }
        let existing = Set(ordered)
        for song in songs where selected.contains(song.id) && !existing.contains(song.id) {
            ordered.append(song.id)
        }
        playlists[index].songIDs = ordered
        savePlaylists()
    }

    func reorderPlaylist(_ id: String, order: [String]) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].songIDs = order
        savePlaylists()
    }

    func repairDownloadedSongs() async {
        let key = "audioRepairDone.v1"
        guard !isRepairing, !UserDefaults.standard.bool(forKey: key) else { return }
        isRepairing = true
        defer { isRepairing = false }
        let manager = FileManager.default
        for song in songs where song.sourceURL != nil {
            let original = Storage.songURL(song)
            guard manager.fileExists(atPath: original.path),
                  let fixed = await AudioFixer.remux(original) else { continue }
            var newName = song.fileName
            if original.pathExtension.lowercased() != "m4a" {
                newName = Storage.uniqueFileName(base: original.deletingPathExtension().lastPathComponent, ext: "m4a")
            }
            let destination = Storage.songsDir.appendingPathComponent(newName)
            do {
                if newName == song.fileName {
                    _ = try manager.replaceItemAt(original, withItemAt: fixed)
                } else {
                    try manager.moveItem(at: fixed, to: destination)
                    try? manager.removeItem(at: original)
                }
            } catch {
                try? manager.removeItem(at: fixed)
                continue
            }
            let seconds = await AudioFixer.duration(of: destination)
            if let index = songs.firstIndex(where: { $0.id == song.id }) {
                songs[index].fileName = newName
                if seconds > 0 {
                    songs[index].duration = seconds
                }
            }
        }
        save()
        UserDefaults.standard.set(true, forKey: key)
    }

    func reload() {
        load()
    }

    func contains(id: String) -> Bool {
        songs.contains { $0.id == id }
    }

    func add(_ song: Song) {
        songs.insert(song, at: 0)
        save()
    }

    func delete(_ song: Song) {
        try? FileManager.default.removeItem(at: Storage.songURL(song))
        if let artwork = Storage.artworkURL(song) {
            try? FileManager.default.removeItem(at: artwork)
        }
        ArtworkCache.shared.remove(song)
        songs.removeAll { $0.id == song.id }
        save()
        if favoriteIDs.remove(song.id) != nil {
            saveFavorites()
        }
        if playlists.contains(where: { $0.songIDs.contains(song.id) }) {
            for index in playlists.indices {
                playlists[index].songIDs.removeAll { $0 == song.id }
            }
            savePlaylists()
        }
    }

    func update(_ song: Song, title: String, artist: String) {
        guard let index = songs.firstIndex(where: { $0.id == song.id }) else { return }
        let newTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let newArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        if !newTitle.isEmpty {
            songs[index].title = newTitle
        }
        songs[index].artist = newArtist.isEmpty ? "Unknown artist" : newArtist
        save()
    }

    func importFiles(_ urls: [URL]) async -> Int {
        var count = 0
        for url in urls {
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer {
                if hasAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            let ext = url.pathExtension.lowercased()
            guard Self.audioExtensions.contains(ext) else { continue }
            let base = url.deletingPathExtension().lastPathComponent
            let fileName = Storage.uniqueFileName(base: base, ext: ext)
            let destination = Storage.songsDir.appendingPathComponent(fileName)
            do {
                try FileManager.default.copyItem(at: url, to: destination)
            } catch {
                continue
            }
            let id = UUID().uuidString
            let meta = await Self.metadata(of: destination)
            var artworkName: String?
            if let data = meta.artwork,
               let image = UIImage(data: data),
               let jpeg = image.squareArtwork(side: 600).jpegData(compressionQuality: 0.85) {
                let name = "\(id).jpg"
                if (try? jpeg.write(to: Storage.artworkDir.appendingPathComponent(name), options: .atomic)) != nil {
                    artworkName = name
                }
            }
            let song = Song(
                id: id,
                title: meta.title ?? base,
                artist: meta.artist ?? "Unknown artist",
                fileName: fileName,
                artworkFileName: artworkName,
                duration: meta.duration,
                addedAt: Date(),
                sourceURL: nil
            )
            songs.insert(song, at: 0)
            count += 1
        }
        save()
        return count
    }

    static func duration(of url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        guard let time = try? await asset.load(.duration) else { return 0 }
        let seconds = CMTimeGetSeconds(time)
        return seconds.isFinite ? seconds : 0
    }

    static func metadata(of url: URL) async -> AudioMetadata {
        var result = AudioMetadata()
        let asset = AVURLAsset(url: url)
        if let time = try? await asset.load(.duration) {
            let seconds = CMTimeGetSeconds(time)
            if seconds.isFinite {
                result.duration = seconds
            }
        }
        guard let items = try? await asset.load(.commonMetadata) else { return result }
        for item in items {
            guard let key = item.commonKey else { continue }
            if key == .commonKeyTitle {
                result.title = try? await item.load(.stringValue)
            } else if key == .commonKeyArtist {
                result.artist = try? await item.load(.stringValue)
            } else if key == .commonKeyArtwork {
                result.artwork = try? await item.load(.dataValue)
            }
        }
        return result
    }

    private func load() {
        var loaded: [Song] = []
        if let data = try? Data(contentsOf: Storage.libraryFile),
           let decoded = try? JSONDecoder().decode([Song].self, from: data) {
            loaded = decoded
        }
        let manager = FileManager.default
        loaded = loaded.filter { manager.fileExists(atPath: Storage.songURL($0).path) }
        let known = Set(loaded.map { $0.fileName })
        let files = (try? manager.contentsOfDirectory(at: Storage.songsDir, includingPropertiesForKeys: nil)) ?? []
        for file in files where Self.audioExtensions.contains(file.pathExtension.lowercased()) && !known.contains(file.lastPathComponent) {
            loaded.append(Song(
                id: UUID().uuidString,
                title: file.deletingPathExtension().lastPathComponent,
                artist: "Unknown artist",
                fileName: file.lastPathComponent,
                artworkFileName: nil,
                duration: 0,
                addedAt: Date(),
                sourceURL: nil
            ))
        }
        songs = loaded
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(songs) else { return }
        try? data.write(to: Storage.libraryFile, options: .atomic)
    }

    private func loadCollections() {
        if let data = try? Data(contentsOf: Storage.favoritesFile),
           let ids = try? JSONDecoder().decode([String].self, from: data) {
            favoriteIDs = Set(ids)
        }
        if let data = try? Data(contentsOf: Storage.playlistsFile),
           let decoded = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = decoded
        }
    }

    private func saveFavorites() {
        guard let data = try? JSONEncoder().encode(favoriteIDs.sorted()) else { return }
        try? data.write(to: Storage.favoritesFile, options: .atomic)
    }

    private func savePlaylists() {
        guard let data = try? JSONEncoder().encode(playlists) else { return }
        try? data.write(to: Storage.playlistsFile, options: .atomic)
    }
}
