import Foundation
import UIKit
import YouTubeKit

struct DownloadJob: Identifiable {
    enum State: Equatable {
        case waiting
        case fetching
        case downloading
        case finishing
        case done
        case failed(String)
    }

    let id = UUID()
    let videoID: String
    var title: String
    var progress: Double = 0
    var state: State = .waiting

    var isFinished: Bool {
        switch state {
        case .done, .failed:
            return true
        default:
            return false
        }
    }

    var isFailed: Bool {
        if case .failed = state {
            return true
        }
        return false
    }
}

enum DownloadError: LocalizedError {
    case noAudio
    case badResponse(Int)
    case empty

    var errorDescription: String? {
        switch self {
        case .noAudio:
            return "No playable audio was found for this video."
        case .badResponse(let code):
            return "YouTube refused the download (error \(code))."
        case .empty:
            return "The download was empty."
        }
    }
}

private struct OEmbed: Decodable {
    let title: String
    let authorName: String?
}

@MainActor
final class Downloader: ObservableObject {
    @Published private(set) var jobs: [DownloadJob] = []
    private let library: Library
    private var isRunning = false

    init(library: Library) {
        self.library = library
    }

    func enqueue(_ text: String, title: String? = nil) -> String? {
        let link = Self.firstLink(in: text) ?? text
        guard let videoID = Self.videoID(from: link) else {
            return "That doesn't look like a YouTube link."
        }
        if library.contains(id: videoID) {
            return "This song is already in your library."
        }
        if jobs.contains(where: { $0.videoID == videoID && !$0.isFinished }) {
            return "This song is already downloading."
        }
        jobs.removeAll { $0.videoID == videoID }
        jobs.insert(DownloadJob(videoID: videoID, title: title ?? "Getting song info…"), at: 0)
        runQueue()
        return nil
    }

    func retry(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].state = .waiting
        jobs[index].progress = 0
        runQueue()
    }

    func clearFinished() {
        jobs.removeAll { $0.isFinished }
    }

    private func runQueue() {
        guard !isRunning else { return }
        isRunning = true
        Task {
            while let job = jobs.last(where: { $0.state == .waiting }) {
                await process(job)
            }
            isRunning = false
        }
    }

    private func update(_ id: UUID, _ change: (inout DownloadJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        change(&jobs[index])
    }

    private func process(_ job: DownloadJob) async {
        let jobID = job.id
        let videoID = job.videoID
        update(jobID) { $0.state = .fetching }
        do {
            let video = YouTube(videoID: videoID, methods: [.local, .remote])
            var rawTitle: String?
            var channel: String?
            if let info = await Self.fetchInfo(videoID: videoID) {
                rawTitle = info.title
                channel = info.authorName
            }
            if rawTitle == nil {
                let meta = try? await video.metadata
                rawTitle = meta?.title
            }
            let names = Self.splitTitle(rawTitle ?? "YouTube \(videoID)", channel: channel)
            update(jobID) { $0.title = names.title }

            let streams = try await video.streams
            let audioOnly = streams.filterAudioOnly().filter { $0.fileExtension == .m4a }.highestAudioBitrateStream()
            let combined = streams.filterVideoAndAudio().filter { $0.fileExtension == .mp4 }.lowestResolutionStream()
            guard let stream = audioOnly ?? combined else {
                throw DownloadError.noAudio
            }
            try await stream.waitUntilAvailable()
            let ext = stream.fileExtension == .m4a ? "m4a" : "mp4"

            update(jobID) { $0.state = .downloading }
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(ext)
            try await Self.download(from: stream.url, to: temp) { value in
                self.update(jobID) { $0.progress = value }
            }

            update(jobID) {
                $0.state = .finishing
                $0.progress = 1
            }
            var finalFile = temp
            var finalExt = ext
            if let fixed = await AudioFixer.remux(temp) {
                try? FileManager.default.removeItem(at: temp)
                finalFile = fixed
                finalExt = "m4a"
            }
            let fileName = Storage.uniqueFileName(base: "\(names.artist) - \(names.title)", ext: finalExt)
            let destination = Storage.songsDir.appendingPathComponent(fileName)
            try FileManager.default.moveItem(at: finalFile, to: destination)
            let artwork = await Self.saveArtwork(videoID: videoID)
            let duration = await AudioFixer.duration(of: destination)
            let song = Song(
                id: videoID,
                title: names.title,
                artist: names.artist,
                fileName: fileName,
                artworkFileName: artwork,
                duration: duration,
                addedAt: Date(),
                sourceURL: "https://youtu.be/\(videoID)"
            )
            library.add(song)
            update(jobID) { $0.state = .done }
        } catch {
            let text = Self.describe(error)
            update(jobID) { $0.state = .failed(text) }
        }
    }

    static func firstLink(in text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.firstMatch(in: text, options: [], range: range)?.url?.absoluteString
    }

    static func videoID(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isVideoID(trimmed) {
            return trimmed
        }
        guard let components = URLComponents(string: trimmed),
              let host = components.host?.lowercased() else { return nil }
        let parts = components.path.split(separator: "/").map(String.init)
        if host.hasSuffix("youtu.be") {
            guard let first = parts.first, isVideoID(first) else { return nil }
            return first
        }
        guard host.hasSuffix("youtube.com") || host.hasSuffix("youtube-nocookie.com") else { return nil }
        if let value = components.queryItems?.first(where: { $0.name == "v" })?.value, isVideoID(value) {
            return value
        }
        let markers: Set<String> = ["shorts", "embed", "live", "v", "e"]
        if let index = parts.firstIndex(where: { markers.contains($0) }), index + 1 < parts.count, isVideoID(parts[index + 1]) {
            return parts[index + 1]
        }
        return nil
    }

    private static func isVideoID(_ text: String) -> Bool {
        text.range(of: "^[0-9A-Za-z_-]{11}$", options: .regularExpression) != nil
    }

    private static func describe(_ error: Error) -> String {
        if let downloadError = error as? DownloadError, let text = downloadError.errorDescription {
            return text
        }
        if let urlError = error as? URLError, urlError.code == .notConnectedToInternet {
            return "No internet connection."
        }
        return "Download failed: \(error.localizedDescription)"
    }

    private static func fetchInfo(videoID: String) async -> OEmbed? {
        var components = URLComponents(string: "https://www.youtube.com/oembed")
        components?.queryItems = [
            URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=\(videoID)"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url,
              let result = try? await URLSession.shared.data(from: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(OEmbed.self, from: result.0)
    }

    static func splitTitle(_ raw: String, channel: String?) -> (title: String, artist: String) {
        var title = raw.replacingOccurrences(
            of: #"\s*[\(\[][^\)\]]*\b(official|video|audio|lyrics?|visualizer|clip|hd|4k|mv)\b[^\)\]]*[\)\]]"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        var artist = (channel ?? "YouTube")
            .replacingOccurrences(of: " - Topic", with: "")
            .replacingOccurrences(of: "VEVO", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let separator = title.range(of: #"\s[-–—]\s"#, options: .regularExpression) {
            let left = title[..<separator.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            let right = title[separator.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !left.isEmpty && !right.isEmpty {
                artist = left
                title = right
            }
        }
        if title.isEmpty {
            title = raw
        }
        if artist.isEmpty {
            artist = "YouTube"
        }
        return (title, artist)
    }

    private static func saveArtwork(videoID: String) async -> String? {
        for size in ["maxresdefault", "sddefault", "hqdefault"] {
            guard let url = URL(string: "https://i.ytimg.com/vi/\(videoID)/\(size).jpg"),
                  let result = try? await URLSession.shared.data(from: url),
                  (result.1 as? HTTPURLResponse)?.statusCode == 200,
                  let image = UIImage(data: result.0),
                  let jpeg = image.squareArtwork(side: 600).jpegData(compressionQuality: 0.85) else { continue }
            let fileName = "\(videoID).jpg"
            do {
                try jpeg.write(to: Storage.artworkDir.appendingPathComponent(fileName), options: .atomic)
                return fileName
            } catch {
                return nil
            }
        }
        return nil
    }

    private static func download(from url: URL, to destination: URL, progress: (Double) -> Void) async throws {
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer {
            try? handle.close()
        }
        let chunkSize = 2_000_000
        var offset = 0
        var total: Int?
        while true {
            var request = URLRequest(url: url)
            request.timeoutInterval = 60
            request.setValue("bytes=\(offset)-\(offset + chunkSize - 1)", forHTTPHeaderField: "Range")
            let (data, response) = try await fetchWithRetry(request)
            guard let http = response as? HTTPURLResponse else {
                throw DownloadError.empty
            }
            guard http.statusCode == 200 || http.statusCode == 206 else {
                throw DownloadError.badResponse(http.statusCode)
            }
            if total == nil {
                if let range = http.value(forHTTPHeaderField: "Content-Range"), let slash = range.lastIndex(of: "/") {
                    total = Int(range[range.index(after: slash)...])
                } else if http.statusCode == 200 {
                    total = data.count
                }
            }
            try handle.write(contentsOf: data)
            offset += data.count
            if let total, total > 0 {
                progress(min(1, Double(offset) / Double(total)))
            }
            if http.statusCode == 200 || data.isEmpty || data.count < chunkSize {
                break
            }
            if let total, offset >= total {
                break
            }
        }
        if offset == 0 {
            throw DownloadError.empty
        }
    }

    private static func fetchWithRetry(_ request: URLRequest) async throws -> (Data, URLResponse) {
        var lastError: Error = DownloadError.empty
        for attempt in 0..<3 {
            do {
                return try await URLSession.shared.data(for: request)
            } catch {
                lastError = error
                try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000)
            }
        }
        throw lastError
    }
}
