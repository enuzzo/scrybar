import AppKit
import Foundation
import SwiftUI
import Testing
@testable import ScryBarCompanion

/// Optional visual fixtures render the production section without constructing
/// AppModel, changing preferences, starting discovery, or reading live music.
@MainActor @Test func renderNowPlayingSourceStatusFixturesWhenRequested() throws {
    guard let folder = ProcessInfo.processInfo.environment["SCRYBAR_SOURCE_STATUS_PREVIEW_DIR"] else { return }
    let output = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let fixtures: [(String, NowPlayingSourceStatus, Bool)] = [
        ("browser-connected", .excludedForPrivacy(.browser), true),
        ("video-connected", .excludedForPrivacy(.videoPlayer), true),
        ("unknown-disconnected", .excludedForPrivacy(.other), false),
        ("playing-connected", .playing, true),
        ("paused-connected", .paused, true),
        ("unavailable-connected", .unavailable, true),
    ]
    for (name, status, connected) in fixtures {
        let content = VStack(alignment: .leading, spacing: 10) {
            Text("NOW PLAYING")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CompanionTheme.textPrimary)
            NowPlayingStatusSection(
                sourceStatus: status,
                hasDevice: true,
                deviceConnected: connected,
                deviceStatus: connected ? "2/2 displays connected" : "Waiting"
            )
            Divider().background(CompanionTheme.dividerStrong)
            Text("MAC STATS")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CompanionTheme.textTertiary)
        }
        .frame(width: 336, alignment: .leading)
        .padding(12)
        .background(CompanionTheme.windowBackground)
        .preferredColorScheme(.dark)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        #expect(image.width == 720)
        #expect(image.height > 100 && image.height < 500)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: output.appendingPathComponent(name + ".png"))
    }
}
