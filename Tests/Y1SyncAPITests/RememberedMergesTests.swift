import XCTest
import Foundation
@testable import Y1SyncAPI
import Y1SyncCore

/// The command-line plan/sync replays the merges saved by the app.
final class RememberedMergesTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("y1merges-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func testNoSettingsFileMeansNoRulesAndNothingIsCreated() {
        let missing = dir.appendingPathComponent("nowhere")
        XCTAssertTrue(RememberedMerges.load(dataDirectory: missing, includeMacApp: false).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }

    func testSavedRulesAreLoadedAndApplyToTheLibrary() throws {
        var s = Settings()
        s.mergeRules = [MergeRule(kind: .artist, from: "Malcom Todd", to: "Malcolm Todd")]
        try JSONEncoder().encode(s).write(to: dir.appendingPathComponent("settings.json"))

        let rules = RememberedMerges.load(dataDirectory: dir, includeMacApp: false)
        XCTAssertEqual(rules.count, 1)

        let track = Track(sourceURL: URL(fileURLWithPath: "/lib/a.mp3"), title: "Song",
                          artist: "Malcom Todd", album: "Album", trackNumber: 1, fileSize: 1)
        let merged = MergeRules.apply(rules, to: [track])
        XCTAssertEqual(merged.first?.effectiveArtist, "Malcolm Todd")
        XCTAssertFalse(merged.first?.tagEdits.isEmpty ?? true, "the copy gets the merged spelling")
    }
}
