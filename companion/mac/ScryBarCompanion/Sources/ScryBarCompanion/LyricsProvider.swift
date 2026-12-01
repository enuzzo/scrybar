import Foundation

/// Track lyrics for displays that support them (Meguru), from LRCLIB (https://lrclib.net).
///
/// LRCLIB is a free, user-contributed archive with no publisher licence. Lyrics are therefore
/// display-only: they stay in memory, are never written to disk or logs, and the feature is
/// off unless the owner enables "Lyrics on displays". Lookups run only for payloads that
/// already passed `SourcePolicy`, so a blocked source never reaches LRCLIB.
/// The matching follows the Yakamoz TV app: exact signature first, then search by cleaned
/// title within 4 s of the duration, preferring synced lyrics.
struct LyricsResult: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable { case synced, plain, instrumental, missing }
    var status: Status
    var lines: [String] = []
    /// Milliseconds, parallel to `lines`, only for `.synced`.
    var timesMs: [Int] = []
}

actor LyricsProvider {
    static let enabledKey = "lyrics.enabled"
    /// Off unless enabled in Settings (the data has no publisher licence).
    nonisolated static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    private let transport: any CompanionHTTPTransport
    private let userAgent: String
    private let sleep: @Sendable (Duration) async throws -> Void
    private var cache: [String: LyricsResult] = [:]
    private var order: [String] = []
    private var retryAfter: Date?

    init(transport: any CompanionHTTPTransport = CompanionURLTransport(),
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.transport = transport
        self.sleep = sleep
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        userAgent = "ScryBarCompanion/\(version) (https://github.com/enuzzo/scrybar)"
    }

    /// `nil` means "unknown, try again later" (network error, rate limit); `.missing` is cached.
    func lyrics(artist: String, title: String, album: String, duration: Double) async -> LyricsResult? {
        let first = Self.firstArtist(artist)
        let key = "\(first)|\(title)"
        if let hit = cache[key] { return hit }
        if let retryAfter, retryAfter > .now { return nil }
        guard let result = try? await lookup(artist: first, title: title, album: album, duration: duration) else { return nil }
        cache[key] = result; order.append(key)
        if order.count > 40 { cache[order.removeFirst()] = nil }
        return result
    }

    private func lookup(artist: String, title: String, album: String, duration: Double) async throws -> LyricsResult {
        var exact = [URLQueryItem(name: "artist_name", value: artist), URLQueryItem(name: "track_name", value: title)]
        if !album.isEmpty { exact.append(.init(name: "album_name", value: album)) }
        if duration >= 1 && duration <= 3600 { exact.append(.init(name: "duration", value: String(Int(duration.rounded())))) }
        // /api/get can answer 503 for a track it lacks (Yakamoz, 2026-10-25): fall through to search.
        if let body = try? await get("api/get", exact, retry: false),
           let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
           let result = Self.parse(object) { return result }
        let search = [URLQueryItem(name: "track_name", value: Self.cleanTitle(title)), URLQueryItem(name: "artist_name", value: artist)]
        guard let body = try await get("api/search", search, retry: true) else { return .init(status: .missing) }
        let list = (try JSONSerialization.jsonObject(with: body) as? [[String: Any]]) ?? []
        let candidates = list.filter { item in
            guard duration > 0 else { return true }
            let d = (item["duration"] as? Double) ?? duration
            return abs(d - duration) <= 4
        }.sorted { a, b in Self.hasSynced(a) && !Self.hasSynced(b) }
        for item in candidates { if let result = Self.parse(item) { return result } }
        return .init(status: .missing)
    }

    /// Body, or nil for 404. 5xx retries once after 1.5 s when allowed; 429 honours Retry-After.
    private func get(_ path: String, _ query: [URLQueryItem], retry: Bool) async throws -> Data? {
        var components = URLComponents(string: "https://lrclib.net/")!
        components.path = "/" + path; components.queryItems = query
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let reply = try await transport.send(request)
        switch reply.status {
        case 200...299: return reply.data
        case 404: return nil
        case 429:
            retryAfter = Date().addingTimeInterval(60 + Double.random(in: 0...5))
            throw URLError(.resourceUnavailable)
        case 500...599 where retry:
            try await sleep(.milliseconds(1500))
            return try await get(path, query, retry: false)
        default: throw URLError(.badServerResponse)
        }
    }

    private static func hasSynced(_ o: [String: Any]) -> Bool { !((o["syncedLyrics"] as? String) ?? "").isEmpty }

    static func parse(_ o: [String: Any]) -> LyricsResult? {
        if o["instrumental"] as? Bool == true { return .init(status: .instrumental) }
        if let synced = o["syncedLyrics"] as? String, let result = parseLRC(synced) { return result }
        guard let plain = o["plainLyrics"] as? String, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return .init(status: .plain, lines: plain.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) })
    }

    /// `[mm:ss.xx]` tags; a line may carry several. Metadata tags (`[ar:…]`) are ignored.
    static func parseLRC(_ text: String) -> LyricsResult? {
        let tag = /\[(\d+):(\d+(?:\.\d+)?)\]/
        var rows: [(Int, String)] = []
        for line in text.components(separatedBy: .newlines) {
            let times = line.matches(of: tag).compactMap { m -> Int? in
                guard let minutes = Int(m.1), let seconds = Double(m.2) else { return nil }
                return Int(((Double(minutes) * 60 + seconds) * 1000).rounded())
            }
            guard !times.isEmpty else { continue }
            let words = line.replacing(tag, with: "").trimmingCharacters(in: .whitespaces)
            rows += times.map { ($0, words) }
        }
        guard !rows.isEmpty else { return nil }
        rows.sort { $0.0 < $1.0 }
        return .init(status: .synced, lines: rows.map(\.1), timesMs: rows.map(\.0))
    }

    /// Without brackets, versions and "feat.": "Get Lucky (feat. Pharrell) - Radio Edit" → "Get Lucky".
    static func cleanTitle(_ s: String) -> String {
        var t = s.replacing(/\s*[(\[].*?[)\]]/, with: "")
        t = t.replacing(/\s+-\s+.*$/, with: "")
        t = t.replacing(/(?i)\s+(feat\.?|ft\.)\s.*$/, with: "")
        t = t.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? s : t
    }

    /// First artist: players join several with "/", "," or "feat."; "&" usually names a band.
    static func firstArtist(_ s: String) -> String {
        let first = s.split(separator: try! Regex(#"\s*/\s*|, | feat\. | ft\. "#), maxSplits: 1).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return first.isEmpty ? s : first
    }
}

/// The wire body for `POST /api/now-playing/lyrics` (Meguru protocol 1, additive).
struct LyricsWirePayload: Encodable {
    let updatedAt: Date
    let title: String
    let artist: String
    let status: String
    let isDemo: Bool
    let lines: [String]
    let timesMs: [Int]?

    /// Bounded to what Meguru keeps (256 lines, 159-byte lines) and to `limit` bytes.
    static func make(_ lyrics: LyricsResult, title: String, artist: String, isDemo: Bool, limit: Int,
                     now: Date = .now) throws -> Data {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        var lines = Array(lyrics.lines.prefix(256)).map { line -> String in
            var cut = line
            while cut.utf8.count > 159 { cut.removeLast() }
            return cut
        }
        var times = lyrics.status == .synced ? Array(lyrics.timesMs.prefix(lines.count)) : nil
        while true {
            let body = LyricsWirePayload(updatedAt: now, title: title, artist: artist, status: lyrics.status.rawValue,
                                         isDemo: isDemo, lines: lines, timesMs: times)
            let data = try encoder.encode(body)
            if data.count <= limit { return data }
            guard lines.count > 1 else { throw CompanionProtocolError.oversized }
            // Keep the start of the song; Meguru marks the rest as truncated.
            let keep = max(1, lines.count * 3 / 4)
            lines = Array(lines.prefix(keep)); times = times.map { Array($0.prefix(keep)) }
        }
    }
}
