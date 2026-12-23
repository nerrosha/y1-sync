import XCTest
import AppKit
import SwiftUI
@testable import Y1SyncAppUI
import Y1SyncCore

/// Renders the main screens to PNG for visual review. Opt-in only:
///
///     Y1SYNC_SHOT_DIR=/tmp/shots swift test --filter ScreenshotTests
///
/// Built from fixtures in memory: no volume is listed, watched or read.
@MainActor
final class ScreenshotTests: XCTestCase {
    private static let size = NSSize(width: 1040, height: 700)

    func testRenderScreens() throws {
        guard let dir = ProcessInfo.processInfo.environment["Y1SYNC_SHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("Set Y1SYNC_SHOT_DIR to render screenshots")
        }
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            try render(syncEmpty(), dark: dark, to: out.appendingPathComponent("sync-empty-\(suffix).png"))
            try render(syncCompare(), dark: dark, to: out.appendingPathComponent("sync-compare-\(suffix).png"))
            try render(screen(.listening), dark: dark, to: out.appendingPathComponent("listening-populated-\(suffix).png"))
            try render(screen(.player, section: .fix), dark: dark, to: out.appendingPathComponent("player-fix-\(suffix).png"))
            try render(screen(.player, section: .dupes), dark: dark, to: out.appendingPathComponent("player-dupes-\(suffix).png"))
            try render(screen(.settings), dark: dark, to: out.appendingPathComponent("settings-\(suffix).png"))
        }
        let pngs = try FileManager.default.contentsOfDirectory(atPath: out.path).filter { $0.hasSuffix(".png") }
        XCTAssertGreaterThanOrEqual(pngs.count, 12)
    }

    // MARK: - Screens

    private func syncEmpty() -> ContentView {
        let model = AppModel()
        model.libraryFolder = nil
        return ContentView(model: model, deviceModel: DeviceModel(), tab: .sync, live: false)
    }

    private func syncCompare() -> ContentView {
        let model = AppModel()
        let device = PreviewData.device
        model.devices = [device]
        model.selectedDevice = device
        model.libraryFolder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Music")
        let tracks = Fixtures.libraryTracks
        model.libraryTracks = tracks
        model.libraryArtists = Fixtures.artists(from: tracks)
        let toCopy = Array(tracks.prefix(3))
        model.plan = SyncPlan(
            actions: toCopy.map { t in
                SyncAction(kind: .copy, track: t,
                           devicePath: "/Music/\(t.effectiveAlbumArtist)/\(t.effectiveAlbum)/\(t.title).flac")
            },
            upToDate: Array(tracks.dropFirst(3)))
        model.phase = .planned
        model.resizeArtwork = true
        return ContentView(model: model, deviceModel: DeviceModel(), tab: .sync, live: false)
    }

    private func screen(_ tab: ContentView.Tab, section: DeviceView.Section = .fix) -> ContentView {
        let model = AppModel()
        let device = PreviewData.device
        model.devices = [device]
        model.selectedDevice = device
        let deviceModel = DeviceModel()
        let tracks = Fixtures.libraryTracks
        deviceModel.tracks = tracks
        deviceModel.tidyPlan = PreviewData.tidyPlan
        deviceModel.duplicates = PreviewData.duplicateGroups
        deviceModel.stats = ListeningStats(entries: ScrobbleLog.parse(Fixtures.scrobbleLog), deviceTracks: tracks)
        if let stats = deviceModel.stats {
            deviceModel.removalPicks = Set(stats.leastListened(freeing: 150_000_000).map(\.id))
        }
        return ContentView(model: model, deviceModel: deviceModel, tab: tab, playerSection: section, live: false)
    }

    // MARK: - Rendering

    private func render(_ view: ContentView, dark: Bool, to url: URL) throws {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let root = view
            .themed()
            .environment(\.colorScheme, dark ? .dark : .light)
            .frame(width: Self.size.width, height: Self.size.height)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: Self.size)
        host.appearance = appearance

        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false   // ARC owns it; a close must not free it too
        window.appearance = appearance
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        host.layoutSubtreeIfNeeded()

        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(Self.size.width * 2), pixelsHigh: Int(Self.size.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw XCTSkip("Could not allocate a bitmap")
        }
        rep.size = Self.size
        appearance?.performAsCurrentDrawingAppearance {
            host.cacheDisplay(in: host.bounds, to: rep)
        }
        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("PNG encoding failed for \(url.lastPathComponent)")
            return
        }
        try png.write(to: url)
        window.contentView = nil
        window.close()
    }
}

/// In-memory library, play log and their derived values for the screenshots.
enum Fixtures {
    static let albums: [(artist: String, album: String, songs: [String])] = [
        ("Radiohead", "OK Computer", ["Airbag", "Paranoid Android", "Karma Police"]),
        ("Кино", "Группа крови", ["Группа крови", "Закрой за мной дверь", "Спокойная ночь"]),
        ("Mac DeMarco", "2", ["Cooking Up Something Good", "Ode to Viceroy", "Freaking Out the Neighborhood"]),
        ("The Strokes", "Is This It", ["Someday", "Last Nite", "Hard to Explain"]),
        ("Boards of Canada", "Music Has the Right to Children with a Very Long Edition Name", ["Roygbiv", "Aquarius"]),
        ("Slowdive", "Souvlaki", ["Alison", "Machine Gun", "40 Days"]),
        ("Grouper", "Dragging a Dead Deer Up a Hill", ["Heavy Water", "Disengaged"]),
    ]

    static var libraryTracks: [Track] {
        albums.flatMap { a in
            a.songs.enumerated().map { i, s in PreviewData.track(s, artist: a.artist, album: a.album, n: i + 1) }
        }
    }

    static func artists(from tracks: [Track]) -> [LibraryArtist] {
        Dictionary(grouping: tracks, by: \.effectiveAlbumArtist).map { name, list in
            let albums = Dictionary(grouping: list, by: \.effectiveAlbum).map { title, t in
                LibraryAlbum(id: "\(name)|\(title)", artist: name, title: title,
                             trackCount: t.count, bytes: t.reduce(0) { $0 + $1.fileSize })
            }
            return LibraryArtist(id: name, name: name, albums: albums.sorted { $0.title < $1.title })
        }
        .sorted { $0.name < $1.name }
    }

    /// AudioScrobbler 1.1 lines: artist, album, title, #, seconds, L/S, unix time.
    static var scrobbleLog: String {
        let plays: [(Int, Int, Int)] = [   // album index, song index, times
            (0, 0, 14), (0, 1, 11), (0, 2, 9), (1, 0, 7), (1, 1, 5), (2, 0, 4), (3, 1, 2),
        ]
        var lines = ["#AUDIOSCROBBLER/1.1", "#TZ/UNKNOWN", "#CLIENT/Rockbox"]
        var t = 1_765_000_000
        for (a, s, n) in plays {
            let album = albums[a]
            for _ in 0..<n {
                t += 3_600
                lines.append([album.artist, album.album, album.songs[s], "\(s + 1)", "214", "L", "\(t)"]
                    .joined(separator: "\t"))
            }
        }
        return lines.joined(separator: "\n")
    }
}
