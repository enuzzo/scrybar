import Foundation
import Testing
@testable import ScryBarCompanion

private let strictSourceStatusPolicy = SourcePolicy(
    musicOnly: true, allowBrowsers: false, allowVideoPlayers: false
)

private final class SourceStatusFrames: @unchecked Sendable {
    private let lock = NSLock()
    private var frames: [Data?]

    init(_ frames: [Data?]) { self.frames = frames }

    func next() -> Data? {
        lock.withLock {
            guard !frames.isEmpty else { return nil }
            return frames.removeFirst()
        }
    }
}

private final class SourceStatusCallCount: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func record() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}

private struct SourceStatusFallbackFixture: NowPlayingProviding {
    let calls: SourceStatusCallCount
    let payload: NowPlayingPayload?

    func snapshot() -> NowPlayingPayload? {
        calls.record()
        return payload
    }
}

private func sourceStatusFrame(bundle: String? = "com.tidal.desktop", playing: Bool = true) throws -> Data {
    var client: [String: Any] = [:]
    if let bundle { client["bundleIdentifier"] = bundle }
    return try JSONSerialization.data(withJSONObject: [
        "client": client,
        "isPlaying": playing,
        "computedElapsed": 12.0,
        "info": [
            "kMRMediaRemoteNowPlayingInfoTitle": "Fixture track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Fixture artist",
            "kMRMediaRemoteNowPlayingInfoAlbum": "Fixture edition",
            "kMRMediaRemoteNowPlayingInfoDuration": 240.0,
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": playing ? 1.0 : 0.0,
            "kMRMediaRemoteNowPlayingInfoArtworkIdentifier": "https://example.invalid/fixture-cover.jpg"
        ]
    ])
}

private func sourceStatusProvider(
    frames: SourceStatusFrames,
    artworkCache: NowPlayingArtworkCache? = nil
) -> SystemNowPlayingProvider {
    SystemNowPlayingProvider(
        artworkCache: artworkCache ?? NowPlayingArtworkCache { _ in nil },
        readSnapshot: { frames.next() },
        nativeMedia: NativeMediaRemote(configuration: nil),
        readPolicy: { strictSourceStatusPolicy }
    )
}

@Test(arguments: [false, true])
func privacyNoticeClearsWhenAllowedMusicReturns(playing: Bool) throws {
    let provider = sourceStatusProvider(frames: SourceStatusFrames([
        try sourceStatusFrame(bundle: "com.google.Chrome"),
        try sourceStatusFrame(playing: playing)
    ]))

    let blocked = provider.sourceSnapshot()
    #expect(blocked.payload == nil)
    #expect(blocked.status(policy: strictSourceStatusPolicy) == .excludedForPrivacy(.browser))

    let returned = provider.sourceSnapshot()
    #expect(returned.payload?.appName == "com.tidal.desktop")
    #expect(returned.hiddenCategory == nil)
    #expect(returned.status(policy: strictSourceStatusPolicy) == (playing ? .playing : .paused))
    #expect(returned.status(policy: strictSourceStatusPolicy).privacyMessage == nil)
}

@Test
func unavailableReadsDoNotInheritThePreviousPrivacyReason() throws {
    let blocked = try sourceStatusFrame(bundle: "com.google.Chrome")
    let unavailableFrames: [Data?] = [
        nil,
        Data("not JSON".utf8),
        Data("{}".utf8),
        Data("{\"client\":{},\"info\":{},\"isPlaying\":false}".utf8),
        try sourceStatusFrame(bundle: nil),
        try sourceStatusFrame(bundle: "")
    ]

    for unavailable in unavailableFrames {
        let provider = sourceStatusProvider(frames: SourceStatusFrames([blocked, unavailable]))
        #expect(provider.sourceSnapshot().status(policy: strictSourceStatusPolicy) == .excludedForPrivacy(.browser))

        let result = provider.sourceSnapshot()
        #expect(result.payload == nil)
        #expect(result.hiddenCategory == nil)
        #expect(result.status(policy: strictSourceStatusPolicy) == .unavailable)
        #expect(result.status(policy: strictSourceStatusPolicy).privacyMessage == nil)
    }
}

@Test
func blockedAndEmptySystemSourcesStillSuppressStaleMusicFallback() throws {
    for frame in [try sourceStatusFrame(bundle: "com.google.Chrome"), Data("{}".utf8)] {
        let calls = SourceStatusCallCount()
        var stale = NowPlayingPayload.placeholder(source: "Fixture fallback")
        stale.appName = "TIDAL"
        stale.title = "Old cached music"
        stale.inSync = true
        stale.isPlaying = true
        let system = sourceStatusProvider(frames: SourceStatusFrames([frame]))
        let provider = FallbackNowPlayingProvider([
            system,
            SourceStatusFallbackFixture(calls: calls, payload: stale)
        ])

        let result = provider.sourceSnapshot()
        #expect(result.payload == nil)
        #expect(system.suppressFallback)
        #expect(calls.value == 0)
        let expected: NowPlayingSourceStatus = frame == Data("{}".utf8) ? .unavailable : .excludedForPrivacy(.browser)
        #expect(result.status(policy: strictSourceStatusPolicy) == expected)
    }
}

@Test
func anUnavailableSeparateProviderCannotInheritSystemPrivacyState() throws {
    let system = sourceStatusProvider(frames: SourceStatusFrames([
        try sourceStatusFrame(bundle: "com.google.Chrome")
    ]))
    #expect(system.sourceSnapshot().status(policy: strictSourceStatusPolicy) == .excludedForPrivacy(.browser))

    let calls = SourceStatusCallCount()
    let other = SourceStatusFallbackFixture(calls: calls, payload: nil)
    let result = other.sourceSnapshot()
    #expect(calls.value == 1)
    #expect(result.payload == nil && result.hiddenCategory == nil)
    #expect(result.status(policy: strictSourceStatusPolicy) == .unavailable)
}

@Test
func blockedMetadataNeverReachesTheArtworkResolver() throws {
    let resolverStarted = DispatchSemaphore(value: 0)
    let cache = NowPlayingArtworkCache { _ in
        resolverStarted.signal()
        return nil
    }
    let provider = sourceStatusProvider(
        frames: SourceStatusFrames([try sourceStatusFrame(bundle: "com.google.Chrome")]),
        artworkCache: cache
    )

    let result = provider.sourceSnapshot()
    #expect(result.payload == nil)
    #expect(result.status(policy: strictSourceStatusPolicy) == .excludedForPrivacy(.browser))
    #expect(resolverStarted.wait(timeout: .now() + 0.1) == .timedOut)
}

@Test
func aCapturedPrivacyReasonIsReevaluatedWhenThePolicyChanges() throws {
    let provider = sourceStatusProvider(frames: SourceStatusFrames([
        try sourceStatusFrame(bundle: "com.google.Chrome")
    ]))
    let result = provider.sourceSnapshot()
    #expect(result.status(policy: strictSourceStatusPolicy) == .excludedForPrivacy(.browser))

    let browsersAllowed = SourcePolicy(musicOnly: false, allowBrowsers: true, allowVideoPlayers: false)
    #expect(result.status(policy: browsersAllowed) == .unavailable)
    #expect(result.status(policy: browsersAllowed).privacyMessage == nil)
    #expect(result.payload == nil)
}
