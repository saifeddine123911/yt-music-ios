import Foundation

struct YouTubeResult: Identifiable, Hashable {
    let id: String
    let title: String
    let channel: String
    let length: String
    let views: String

    var thumbnail: URL? {
        URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")
    }
}

enum YouTubeSearchError: LocalizedError {
    case noResults
    case failed

    var errorDescription: String? {
        switch self {
        case .noResults:
            return "No songs found. Try other words."
        case .failed:
            return "YouTube search isn't answering right now. Try again in a moment."
        }
    }
}

enum YouTubeSearch {
    static let clientVersion = "2.20261019.01.00"
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
    static let videosOnly = "EgIQAQ%3D%3D"

    static func search(_ query: String) async throws -> [YouTubeResult] {
        var answered = false
        for filtered in [true, false] {
            do {
                let results = try await apiSearch(query, filtered: filtered)
                answered = true
                if !results.isEmpty {
                    return results
                }
            } catch {
                if let urlError = error as? URLError, urlError.code == .notConnectedToInternet {
                    throw urlError
                }
            }
        }
        if let results = try? await pageSearch(query), !results.isEmpty {
            return results
        }
        throw answered ? YouTubeSearchError.noResults : YouTubeSearchError.failed
    }

    private static var region: String {
        let code = Locale.current.region?.identifier ?? "US"
        return code.count == 2 ? code : "US"
    }

    private static func apiSearch(_ query: String, filtered: Bool) async throws -> [YouTubeResult] {
        guard let url = URL(string: "https://www.youtube.com/youtubei/v1/search?prettyPrint=false") else {
            throw YouTubeSearchError.failed
        }
        var body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB",
                    "clientVersion": clientVersion,
                    "hl": "en",
                    "gl": region,
                    "platform": "DESKTOP",
                    "originalUrl": "https://www.youtube.com"
                ]
            ],
            "query": query
        ]
        if filtered {
            body["params"] = videosOnly
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("1", forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://www.youtube.com", forHTTPHeaderField: "Referer")
        request.setValue("SOCS=CAE=", forHTTPHeaderField: "Cookie")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw YouTubeSearchError.failed
        }
        let json = try JSONSerialization.jsonObject(with: data)
        return parse(json)
    }

    private static func pageSearch(_ query: String) async throws -> [YouTubeResult] {
        var components = URLComponents(string: "https://www.youtube.com/results")
        components?.queryItems = [
            URLQueryItem(name: "search_query", value: query),
            URLQueryItem(name: "sp", value: videosOnly)
        ]
        guard let url = components?.url else {
            throw YouTubeSearchError.failed
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("SOCS=CAE=", forHTTPHeaderField: "Cookie")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8),
              let json = initialData(in: html) else {
            throw YouTubeSearchError.failed
        }
        return parse(json)
    }

    static func initialData(in html: String) -> Any? {
        let markers = ["var ytInitialData = ", "window[\"ytInitialData\"] = ", "ytInitialData = "]
        for marker in markers {
            guard let start = html.range(of: marker) else { continue }
            let rest = html[start.upperBound...]
            guard let end = rest.range(of: ";</script>") else { continue }
            let text = String(rest[..<end.lowerBound])
            if let data = text.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) {
                return json
            }
        }
        return nil
    }

    static func parse(_ json: Any) -> [YouTubeResult] {
        var results: [YouTubeResult] = []
        var seen = Set<String>()
        let main = value(json, ["contents", "twoColumnSearchResultsRenderer", "primaryContents", "sectionListRenderer", "contents"])
        collect(main ?? json, into: &results, seen: &seen)
        if results.isEmpty, main != nil {
            collect(json, into: &results, seen: &seen)
        }
        return results
    }

    private static func collect(_ node: Any, into results: inout [YouTubeResult], seen: inout Set<String>) {
        if let array = node as? [Any] {
            for item in array {
                collect(item, into: &results, seen: &seen)
            }
            return
        }
        guard let dict = node as? [String: Any] else { return }
        if let renderer = dict["videoRenderer"] as? [String: Any],
           let result = fromRenderer(renderer),
           seen.insert(result.id).inserted {
            results.append(result)
        }
        if let lockup = dict["lockupViewModel"] as? [String: Any],
           let result = fromLockup(lockup),
           seen.insert(result.id).inserted {
            results.append(result)
        }
        let skipped: Set<String> = ["videoRenderer", "lockupViewModel", "reelShelfRenderer", "secondaryContents", "adSlotRenderer"]
        for key in dict.keys.sorted() where !skipped.contains(key) {
            if let child = dict[key] {
                collect(child, into: &results, seen: &seen)
            }
        }
    }

    private static func fromRenderer(_ renderer: [String: Any]) -> YouTubeResult? {
        guard let id = renderer["videoId"] as? String, isVideoID(id),
              let title = text(renderer["title"]), !title.isEmpty,
              let length = text(renderer["lengthText"]), !length.isEmpty else { return nil }
        let channel = text(value(renderer, ["ownerText"]))
            ?? text(value(renderer, ["longBylineText"]))
            ?? text(value(renderer, ["shortBylineText"]))
            ?? "YouTube"
        let views = text(renderer["shortViewCountText"]) ?? text(renderer["viewCountText"]) ?? ""
        return YouTubeResult(id: id, title: title, channel: channel, length: length, views: views)
    }

    private static func fromLockup(_ lockup: [String: Any]) -> YouTubeResult? {
        guard lockup["contentType"] as? String == "LOCKUP_CONTENT_TYPE_VIDEO",
              let id = lockup["contentId"] as? String, isVideoID(id),
              let title = text(value(lockup, ["metadata", "lockupMetadataViewModel", "title"])), !title.isEmpty else { return nil }
        let rows = value(lockup, ["metadata", "lockupMetadataViewModel", "metadata", "contentMetadataViewModel", "metadataRows"]) as? [Any] ?? []
        let channel = text(value(rows, [0, "metadataParts", 0, "text"])) ?? "YouTube"
        let views = text(value(rows, [1, "metadataParts", 0, "text"])) ?? ""
        let overlays = value(lockup, ["contentImage", "thumbnailViewModel", "overlays"])
        let length = text(value(overlays, [0, "thumbnailOverlayBadgeViewModel", "thumbnailBadges", 0, "thumbnailBadgeViewModel", "text"]))
            ?? text(value(overlays, [0, "thumbnailBottomOverlayViewModel", "badges", 0, "thumbnailBadgeViewModel", "text"]))
            ?? ""
        guard length.contains(":") else { return nil }
        return YouTubeResult(id: id, title: title, channel: channel, length: length, views: views)
    }

    private static func isVideoID(_ text: String) -> Bool {
        text.range(of: "^[0-9A-Za-z_-]{11}$", options: .regularExpression) != nil
    }

    static func value(_ node: Any?, _ path: [Any]) -> Any? {
        var current = node
        for step in path {
            if let key = step as? String {
                current = (current as? [String: Any])?[key]
            } else if let index = step as? Int {
                guard let array = current as? [Any], array.indices.contains(index) else { return nil }
                current = array[index]
            } else {
                return nil
            }
        }
        return current
    }

    static func text(_ node: Any?) -> String? {
        if let string = node as? String {
            return string
        }
        guard let dict = node as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String {
            return simple
        }
        if let runs = dict["runs"] as? [[String: Any]] {
            let joined = runs.compactMap { $0["text"] as? String }.joined()
            return joined.isEmpty ? nil : joined
        }
        if let content = dict["content"] as? String {
            return content
        }
        return nil
    }
}

final class YouTubeSearchModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var results: [YouTubeResult] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorText: String?
    @Published private(set) var recent: [String] = []
    @Published private(set) var searchedFor = ""

    private var task: Task<Void, Never>?
    private let recentKey = "recentSearches"

    init() {
        recent = UserDefaults.standard.stringArray(forKey: recentKey) ?? []
    }

    func run(_ text: String? = nil) {
        if let text {
            query = text
        }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        remember(term)
        task?.cancel()
        isLoading = true
        errorText = nil
        searchedFor = term
        task = Task { @MainActor [weak self] in
            do {
                let found = try await YouTubeSearch.search(term)
                guard !Task.isCancelled, let self else { return }
                self.results = found
                self.isLoading = false
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.results = []
                self.isLoading = false
                if let urlError = error as? URLError, urlError.code == .notConnectedToInternet {
                    self.errorText = "No internet connection."
                } else if let searchError = error as? YouTubeSearchError {
                    self.errorText = searchError.errorDescription
                } else {
                    self.errorText = YouTubeSearchError.failed.errorDescription
                }
            }
        }
    }

    func retry() {
        run(searchedFor.isEmpty ? nil : searchedFor)
    }

    func clear() {
        task?.cancel()
        query = ""
        results = []
        errorText = nil
        isLoading = false
        searchedFor = ""
    }

    func removeRecent(_ term: String) {
        recent.removeAll { $0 == term }
        UserDefaults.standard.set(recent, forKey: recentKey)
    }

    func clearRecent() {
        recent = []
        UserDefaults.standard.set(recent, forKey: recentKey)
    }

    private func remember(_ term: String) {
        recent.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
        recent.insert(term, at: 0)
        if recent.count > 8 {
            recent = Array(recent.prefix(8))
        }
        UserDefaults.standard.set(recent, forKey: recentKey)
    }
}
