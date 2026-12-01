import Foundation

// MARK: - Mac Stats

struct MacStatsPayload: Codable, Sendable {
    var cpuTempC:    Float?   // nil = not available on this hardware
    var gpuTempC:    Float?
    var cpuUsagePct: Float?   // 0–100, delta between consecutive host_processor_info polls
    var gpuUsagePct: Float?   // 0–100, from IOAccelerator PerformanceStatistics
    var ramUsedGB:   Float
    var ramTotalGB:  Float
    var diskUsedGB:  Float
    var diskTotalGB: Float
    var updatedAt:   Date
    // Additive live-network extension. nil means unavailable, never idle zero.
    var netDownBytesPerSec: Double? = nil
    var netUpBytesPerSec: Double? = nil
    var networkApp: String? = nil
    var networkAppDownBytesPerSec: Double? = nil
    var networkAppUpBytesPerSec: Double? = nil
    var networkAttributionAvailable: Bool? = nil
    var networkScope: String? = nil
    var networkCoveragePartial: Bool? = nil
    var hostName: String? = nil
}

// MARK: -

enum ProviderKind: String, CaseIterable, Identifiable {
    case system = "System"
    case mock = "Mock"
    case music = "Music.app"

    var id: String { rawValue }
}

enum EndpointSource: String, Codable, Sendable {
    case discovery = "Discovery"
    case manual = "Manual"
}

struct ScryBarEndpoint: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var name: String
    var host: String
    var port: Int
    var source: EndpointSource
    var product: String
    var serviceID: String?
    var aliases: [String]

    init(id: UUID = UUID(), name: String, host: String, port: Int, source: EndpointSource, product: String = "scrybar", serviceID: String? = nil, aliases: [String] = []) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.source = source
        self.product = product
        self.serviceID = serviceID
        self.aliases = aliases
    }

    var addressKey: String { "\(host.lowercased()):\(port)" }
    var stableKey: String { serviceID ?? "manual:\(addressKey)" }

    var displayName: String {
        "\(name) (\(host):\(port))"
    }

    var baseURL: URL? {
        URL(string: "http://\(host):\(port)")
    }
}

struct NowPlayingPayload: Codable, Sendable {
    var title: String
    var artist: String
    var album: String
    var source: String
    var appName: String
    var durationSec: Double
    var elapsedSec: Double
    var isPlaying: Bool
    var inSync: Bool
    var artworkURL: String?
    var artworkID: String?
    var artworkWidth: Int?
    var artworkHeight: Int?
    var artworkRGB565B64: String?
    var updatedAt: Date
    var isDemo: Bool? = nil
    // Internal binary variant; networkPayload never embeds it in JSON.
    var artworkRGB565HD: Data? = nil
    // Internal: public https URL of the cover actually used (web displays such as the studio TV); not on the wire.
    var webArtworkURL: String? = nil
    // Internal content identity; never added as a wire field.
    var artworkFingerprint: String? = nil
    // Internal: LRCLIB lyrics for this track, sent only to displays that declare `lyrics`.
    var lyrics: LyricsResult? = nil

    static func placeholder(source: String) -> Self {
        .init(
            title: "—",
            artist: "—",
            album: "",
            source: source,
            appName: "",
            durationSec: 0,
            elapsedSec: 0,
            isPlaying: false,
            inSync: false,
            artworkURL: nil,
            artworkID: nil,
            artworkWidth: nil,
            artworkHeight: nil,
            artworkRGB565B64: nil,
            updatedAt: .now
        )
    }

    var remainingPercent: Int {
        guard durationSec > 0 else { return 0 }
        let clampedElapsed = min(max(elapsedSec, 0), durationSec)
        let remaining = max(durationSec - clampedElapsed, 0)
        return Int((remaining / durationSec) * 100.0)
    }

    var prettyJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(previewPayload),
              let string = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return string
    }

    var artworkSummary: String {
        guard let artworkID = wireArtworkID, !artworkID.isEmpty else { return "none" }
        let dims: String
        if let artworkWidth, let artworkHeight {
            dims = "\(artworkWidth)x\(artworkHeight)"
        } else {
            dims = "unknown size"
        }
        if let artworkRGB565B64, !artworkRGB565B64.isEmpty {
            return "\(artworkID) (\(dims), \(artworkRGB565B64.count) b64 chars)"
        }
        return "\(artworkID) (\(dims), metadata only)"
    }

    func networkPayload(includeArtworkData: Bool, artworkKey: String? = nil) -> NowPlayingWirePayload {
        .init(
            title: title,
            artist: artist,
            album: album,
            source: source,
            appName: appName,
            durationSec: durationSec,
            elapsedSec: elapsedSec,
            isPlaying: isPlaying,
            inSync: inSync,
            artworkURL: artworkURL,
            artworkID: wireArtworkID,
            artworkWidth: artworkWidth,
            artworkHeight: artworkHeight,
            artworkRGB565B64: includeArtworkData ? artworkRGB565B64 : nil,
            artworkKey: artworkKey,
            updatedAt: updatedAt,
            isDemo: isDemo
        )
    }

    /// A device-safe, stable identifier for artwork that was resolved locally.
    ///
    /// Some players (notably TIDAL through MediaRemote) expose album metadata but
    /// no artwork identifier. The Companion can still resolve the cover through
    /// its fallback artwork search; in that case the device needs a synthetic ID
    /// so the first RGB565 payload is sent once and subsequent heartbeats retain it.
    var wireArtworkID: String? {
        if let artworkFingerprint {
            return "cover-" + Self.artworkIdentityHash([artworkID ?? artworkURL ?? "", title, artist, album, artworkFingerprint]
                .joined(separator: "\u{1F}"))
        }
        if let artworkID, !artworkID.isEmpty {
            return artworkID.utf8.count <= 255 ? artworkID : "art-" + Self.artworkIdentityHash(artworkID)
        }
        if let artworkURL, !artworkURL.isEmpty {
            return artworkURL.utf8.count <= 255 ? artworkURL : "art-" + Self.artworkIdentityHash(artworkURL)
        }
        guard let artworkRGB565B64, !artworkRGB565B64.isEmpty else { return nil }

        let identity = "\(title)\u{1F}\(artist)\u{1F}\(album)"
        return "track-" + Self.artworkIdentityHash(identity)
    }

    private static func artworkIdentityHash(_ identity: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in identity.utf8 { hash ^= UInt64(byte); hash &*= 0x100000001b3 }
        return String(format: "%016llx", hash)
    }

    private var previewPayload: NowPlayingWirePayload {
        .init(
            title: title,
            artist: artist,
            album: album,
            source: source,
            appName: appName,
            durationSec: durationSec,
            elapsedSec: elapsedSec,
            isPlaying: isPlaying,
            inSync: inSync,
            artworkURL: artworkURL,
            artworkID: artworkID,
            artworkWidth: artworkWidth,
            artworkHeight: artworkHeight,
            artworkRGB565B64: artworkRGB565B64.map { "<\($0.count) base64 chars>" },
            updatedAt: updatedAt,
            isDemo: isDemo
        )
    }
}

struct NowPlayingWirePayload: Codable {
    var title: String
    var artist: String
    var album: String
    var source: String
    var appName: String
    var durationSec: Double
    var elapsedSec: Double
    var isPlaying: Bool
    var inSync: Bool
    var artworkURL: String?
    var artworkID: String?
    var artworkWidth: Int?
    var artworkHeight: Int?
    var artworkRGB565B64: String?
    var artworkKey: String? = nil
    var updatedAt: Date
    var isDemo: Bool? = nil
}

struct MockTrack {
    var title: String
    var artist: String
    var album: String
    var source: String
    var durationSec: Double
    var elapsedSec: Double
}

enum MockLibrary {
    static let tracks: [MockTrack] = [
        MockTrack(
            title: "The City Was Electric and the Night Smelled Like Rain (Extended Skyline Rebuild Mix)",
            artist: "Marta Bellavita and the Extremely Overprepared Weather Satellites",
            album: "Paper Maps for Neon Highways and Other Late Decisions",
            source: "TIDAL",
            durationSec: 567,
            elapsedSec: 221
        ),
        MockTrack(
            title: "Archive of Warm Machines, Side B: Notes Left Inside the Last Available Drawer",
            artist: "Her Future Ghost Orchestra Featuring Alessandro From Accounting On Portable Percussion",
            album: "Faint Diagrams For Sleep-Deprived Engineers",
            source: "Podcasts",
            durationSec: 1842,
            elapsedSec: 423
        ),
        MockTrack(
            title: "Dancing Through Seven Overlapping Calendars in a Borrowed Neon Suit",
            artist: "The Committee for Loud, Unreasonable, and Surprisingly Elegant Synthesizers",
            album: "Seasonal Delays and Other Confirmed Miracles",
            source: "Spotify",
            durationSec: 412,
            elapsedSec: 103
        ),
    ]
}
