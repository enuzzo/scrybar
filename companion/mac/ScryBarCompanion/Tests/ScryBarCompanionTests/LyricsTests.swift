import Foundation
import Testing
@testable import ScryBarCompanion

// Invented DEMO lines only; never real song text.

private actor LyricsMockHTTP: CompanionHTTPTransport {
    var requests: [URLRequest] = []
    var replies: [String: (Int, String)] = [:]
    var lyricsCapable = true
    func reply(_ path: String, _ status: Int, _ body: String = "") { replies[path] = (status, body) }
    func setCapable(_ yes: Bool) { lyricsCapable = yes }
    func send(_ request: URLRequest) async throws -> CompanionHTTPReply {
        requests.append(request)
        let path = request.url!.path
        if path == "/api/companion" {
            var caps = CompanionCapabilities(version: 1, product: "meguru", feeds: ["now-playing"], maxBodyBytes: 98304,
                                             artwork: false, camera: false)
            if lyricsCapable { caps.lyrics = true; caps.lyricsMaxBodyBytes = 32768 }
            return .init(data: try JSONEncoder().encode(caps), status: 200)
        }
        if let r = replies[path] { return .init(data: Data(r.1.utf8), status: r.0) }
        return .init(data: Data(), status: 200)
    }
    func paths() -> [String] { requests.map { $0.url!.path } }
    func bodies(_ path: String) -> [Data] { requests.filter { $0.url!.path == path }.compactMap(\.httpBody) }
}

private final class LyricsClock: @unchecked Sendable {
    private let lock = NSLock(); private var t: TimeInterval = 0
    func read() -> TimeInterval { lock.lock(); defer { lock.unlock() }; return t }
    func advance(_ s: TimeInterval) { lock.lock(); defer { lock.unlock() }; t += s }
}

@Test func lrcParsingExpandsTagsSortsAndKeepsBreaks() throws {
    let lrc = "[ar:Demo]\n[00:12.50]Second demo line\n[00:05.00][00:20.00]Repeated demo line\n[00:15.00]\n"
    let r = try #require(LyricsProvider.parseLRC(lrc))
    #expect(r.status == .synced)
    #expect(r.timesMs == [5000, 12500, 15000, 20000])
    #expect(r.lines == ["Repeated demo line", "Second demo line", "", "Repeated demo line"])
    #expect(LyricsProvider.parseLRC("no tags here") == nil)
}

@Test func lrclibRecordsMapToStatuses() {
    #expect(LyricsProvider.parse(["instrumental": true])?.status == .instrumental)
    #expect(LyricsProvider.parse(["plainLyrics": "Demo one\nDemo two"]) == .init(status: .plain, lines: ["Demo one", "Demo two"]))
    #expect(LyricsProvider.parse(["syncedLyrics": "[00:01.00]Demo", "plainLyrics": "Demo"])?.status == .synced)
    #expect(LyricsProvider.parse(["plainLyrics": NSNull()]) == nil)
}

@Test func titleAndArtistCleaningFollowsYakamoz() {
    #expect(LyricsProvider.cleanTitle("Demo Song (feat. Someone) - Radio Edit") == "Demo Song")
    #expect(LyricsProvider.cleanTitle("Demo [Live]") == "Demo")
    #expect(LyricsProvider.cleanTitle("(Only brackets)") == "(Only brackets)")
    #expect(LyricsProvider.firstArtist("Alpha/Beta") == "Alpha")
    #expect(LyricsProvider.firstArtist("Alpha, Beta") == "Alpha")
    #expect(LyricsProvider.firstArtist("Alpha feat. Beta") == "Alpha")
    #expect(LyricsProvider.firstArtist("Alpha & Beta") == "Alpha & Beta")
}

@Test func lookupFallsBackToSearchWithinFourSecondsPreferringSynced() async {
    let http = LyricsMockHTTP()
    await http.reply("/api/get", 503)
    await http.reply("/api/search", 200, """
    [{"duration":300,"syncedLyrics":"[00:01.00]Wrong length"},
     {"duration":181,"plainLyrics":"Plain demo"},
     {"duration":183,"syncedLyrics":"[00:01.00]Synced demo"}]
    """)
    let provider = LyricsProvider(transport: http, sleep: { _ in })
    let r = await provider.lyrics(artist: "Demo/Other", title: "Demo (Remix)", album: "Album", duration: 180)
    #expect(r == .init(status: .synced, lines: ["Synced demo"], timesMs: [1000]))
    let get = await http.requests.first { $0.url!.path == "/api/get" }!
    #expect(get.url!.query!.contains("artist_name=Demo&"))
    #expect(get.value(forHTTPHeaderField: "User-Agent")!.hasPrefix("ScryBarCompanion/"))
    let search = await http.requests.first { $0.url!.path == "/api/search" }!
    #expect(search.url!.query!.contains("track_name=Demo&"))
    // Cached: no further requests for the same track.
    let count = await http.requests.count
    _ = await provider.lyrics(artist: "Demo/Other", title: "Demo (Remix)", album: "Album", duration: 180)
    #expect(await http.requests.count == count)
}

@Test func missingIsCachedButErrorsAndRateLimitsAreNot() async {
    let http = LyricsMockHTTP()
    await http.reply("/api/get", 404); await http.reply("/api/search", 200, "[]")
    let provider = LyricsProvider(transport: http, sleep: { _ in })
    #expect(await provider.lyrics(artist: "A", title: "T", album: "", duration: 0)?.status == .missing)
    await http.reply("/api/get", 404); await http.reply("/api/search", 429)
    #expect(await provider.lyrics(artist: "B", title: "T", album: "", duration: 0) == nil)
    let before = await http.requests.count
    #expect(await provider.lyrics(artist: "C", title: "T", album: "", duration: 0) == nil) // backing off
    #expect(await http.requests.count == before)
}

@Test func wirePayloadIsBoundedToMeguruLimits() throws {
    let long = String(repeating: "é", count: 200) // 400 UTF-8 bytes
    let lyrics = LyricsResult(status: .synced, lines: Array(repeating: long, count: 400), timesMs: Array(0..<400))
    let data = try LyricsWirePayload.make(lyrics, title: "T", artist: "A", isDemo: true, limit: 32768)
    #expect(data.count <= 32768)
    let o = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let lines = try #require(o["lines"] as? [String])
    #expect(lines.count <= 256 && lines.allSatisfy { $0.utf8.count <= 159 })
    #expect((o["timesMs"] as? [Int])?.count == lines.count)
    #expect(o["status"] as? String == "synced" && o["isDemo"] as? Bool == true)
    let plain = try LyricsWirePayload.make(.init(status: .plain, lines: ["x"]), title: "T", artist: "A", isDemo: false, limit: 32768)
    #expect((try JSONSerialization.jsonObject(with: plain) as? [String: Any])?["timesMs"] == nil)
}

@Test func lyricsFollowMetadataOncePerTrackAndRefreshAfterThirtySeconds() async throws {
    let http = LyricsMockHTTP(), clock = LyricsClock()
    let client = ScryBarClient(transport: http, uptime: { clock.read() })
    let circle = ScryBarEndpoint(name: "c", host: "lyrics-circle", port: 80, source: .discovery, product: "meguru", serviceID: "meguru|c")
    var payload = NowPlayingPayload.placeholder(source: "fixture")
    payload.title = "Demo track"; payload.artist = "Demo artist"; payload.isDemo = true
    try await client.send(payload, to: circle)
    #expect(await http.bodies("/api/now-playing/lyrics").isEmpty) // no lyrics known yet
    payload.lyrics = .init(status: .synced, lines: ["Demo one", "Demo two"], timesMs: [0, 4000])
    payload.updatedAt = .now
    try await client.send(payload, to: circle)
    try await client.send(payload, to: circle)
    var sent = await http.bodies("/api/now-playing/lyrics")
    #expect(sent.count == 1)
    let o = try #require(try JSONSerialization.jsonObject(with: sent[0]) as? [String: Any])
    #expect(o["title"] as? String == "Demo track" && o["artist"] as? String == "Demo artist")
    let paths = await http.paths().filter { $0 != "/api/companion" }
    #expect(paths.firstIndex(of: "/api/now-playing")! < paths.firstIndex(of: "/api/now-playing/lyrics")!)
    clock.advance(30)
    try await client.send(payload, to: circle)
    sent = await http.bodies("/api/now-playing/lyrics")
    #expect(sent.count == 2)
    payload.title = "Next demo track"
    try await client.send(payload, to: circle)
    #expect(await http.bodies("/api/now-playing/lyrics").count == 3)
}

@Test func lyricsAreNotSentToDisplaysWithoutTheCapabilityAndFailuresAreHarmless() async throws {
    let http = LyricsMockHTTP()
    await http.setCapable(false)
    let client = ScryBarClient(transport: http)
    let circle = ScryBarEndpoint(name: "c", host: "old-circle", port: 80, source: .discovery, product: "meguru", serviceID: "meguru|o")
    var payload = NowPlayingPayload.placeholder(source: "fixture")
    payload.title = "Demo"; payload.artist = "Demo"; payload.lyrics = .init(status: .plain, lines: ["x"])
    try await client.send(payload, to: circle)
    #expect(await http.bodies("/api/now-playing/lyrics").isEmpty)
    let http2 = LyricsMockHTTP()
    await http2.reply("/api/now-playing/lyrics", 400)
    let client2 = ScryBarClient(transport: http2)
    try await client2.send(payload, to: circle) // a rejected lyrics post does not fail the metadata send
}
