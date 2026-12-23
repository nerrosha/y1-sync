import XCTest
import Foundation
@testable import Y1SyncAppUI

final class SemVerTests: XCTestCase {
    func testStripsLeadingV() {
        XCTAssertEqual(UpdateLogic.stripV("v1.2.0"), "1.2.0")
        XCTAssertEqual(UpdateLogic.stripV("V2"), "2")
        XCTAssertEqual(UpdateLogic.stripV("1.0"), "1.0")
    }

    func testNewerVersions() {
        XCTAssertTrue(UpdateLogic.isNewer("1.0.1", than: "1.0"))
        XCTAssertTrue(UpdateLogic.isNewer("v1.10.0", than: "1.9.9"))
        XCTAssertTrue(UpdateLogic.isNewer("2.0", than: "1.99.99"))
        XCTAssertTrue(UpdateLogic.isNewer("1.0.0", than: "1.0.0-beta.2"))
    }

    func testSameOrOlderIsNotNewer() {
        XCTAssertFalse(UpdateLogic.isNewer("1.0.0", than: "1.0"))   // build-app.sh's default VERSION
        XCTAssertFalse(UpdateLogic.isNewer("v1.0", than: "1.0.0"))
        XCTAssertFalse(UpdateLogic.isNewer("0.9.9", than: "1.0"))
        XCTAssertFalse(UpdateLogic.isNewer("1.0.0-beta.1", than: "1.0.0"))
    }

    func testUnparseableIsNeverNewer() {
        XCTAssertNil(SemVer("windows-beta-1"))
        XCTAssertFalse(UpdateLogic.isNewer("windows-beta-1", than: "1.0"))
        XCTAssertFalse(UpdateLogic.isNewer("2.0", than: "dev"))
    }

    func testPrereleaseOrdering() throws {
        let beta1 = try XCTUnwrap(SemVer("1.0.0-beta.1"))
        let beta2 = try XCTUnwrap(SemVer("1.0.0-beta.2"))
        XCTAssertLessThan(beta1, beta2)
        XCTAssertEqual(SemVer("1.0"), SemVer("v1.0.0"))
    }
}

final class ReleaseAssetTests: XCTestCase {
    private let json = """
    {
      "tag_name": "v1.2.0",
      "html_url": "https://github.com/nerrosha/y1-sync/releases/tag/v1.2.0",
      "prerelease": false,
      "draft": false,
      "assets": [
        {"name": "y1sync-1.2.0-macOS.zip", "browser_download_url": "https://example.invalid/cli.zip"},
        {"name": "Y1-Sync-1.2.0-macOS.zip", "browser_download_url": "https://example.invalid/app.zip"},
        {"name": "SHA256SUMS.txt", "browser_download_url": "https://example.invalid/sums.txt"}
      ]
    }
    """

    private func release(_ text: String) throws -> GitHubRelease {
        try JSONDecoder().decode(GitHubRelease.self, from: Data(text.utf8))
    }

    func testDecodesAndPicksTheAppZipAndChecksums() throws {
        let r = try release(json)
        XCTAssertEqual(r.version, "1.2.0")
        XCTAssertFalse(r.prerelease)
        let picked = try UpdateLogic.assets(in: r)
        XCTAssertEqual(picked.zip.name, "Y1-Sync-1.2.0-macOS.zip")
        XCTAssertEqual(picked.zip.browserDownloadURL.absoluteString, "https://example.invalid/app.zip")
        XCTAssertEqual(picked.sums.name, "SHA256SUMS.txt")
    }

    func testMissingZipFails() throws {
        let r = try release(json.replacingOccurrences(of: "Y1-Sync-1.2.0-macOS.zip", with: "Other.zip"))
        XCTAssertThrowsError(try UpdateLogic.assets(in: r)) { error in
            XCTAssertEqual(error as? UpdateError, .missingAsset("Y1-Sync-1.2.0-macOS.zip"))
        }
    }

    func testMissingChecksumFileFails() throws {
        let r = try release(json.replacingOccurrences(of: "SHA256SUMS.txt", with: "notes.txt"))
        XCTAssertThrowsError(try UpdateLogic.assets(in: r)) { error in
            XCTAssertEqual(error as? UpdateError, .missingAsset("SHA256SUMS.txt"))
        }
    }

    func testZipNameMatchesReleaseScript() {
        XCTAssertEqual(UpdateLogic.zipName(version: "1.0.0"), "Y1-Sync-1.0.0-macOS.zip")
    }
}

final class ChecksumTests: XCTestCase {
    private let payload = Data("Y1 Sync update payload".utf8)

    func testParsesShasumOutput() {
        let hex = String(repeating: "ab", count: 32)
        let text = """
        \(hex)  Y1-Sync-1.2.0-macOS.zip
        \(String(repeating: "CD", count: 32)) *y1sync-1.2.0-macOS.zip
        not a checksum line
        1234  short.zip
        """
        let sums = UpdateLogic.parseChecksums(text)
        XCTAssertEqual(sums.count, 2)
        XCTAssertEqual(sums["Y1-Sync-1.2.0-macOS.zip"], hex)
        XCTAssertEqual(sums["y1sync-1.2.0-macOS.zip"], String(repeating: "cd", count: 32))
    }

    func testKnownDigest() {
        XCTAssertEqual(UpdateLogic.sha256Hex(Data("abc".utf8)),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testVerifyPassesOnMatch() throws {
        let hex = UpdateLogic.sha256Hex(payload)
        let sums = UpdateLogic.parseChecksums("\(hex)  Y1-Sync-1.2.0-macOS.zip\n")
        XCTAssertNoThrow(try UpdateLogic.verify(actualHex: hex, fileName: "Y1-Sync-1.2.0-macOS.zip", checksums: sums))
    }

    func testVerifyFailsOnMismatch() {
        let sums = ["Y1-Sync-1.2.0-macOS.zip": String(repeating: "0", count: 64)]
        XCTAssertThrowsError(try UpdateLogic.verify(actualHex: UpdateLogic.sha256Hex(payload),
                                                    fileName: "Y1-Sync-1.2.0-macOS.zip", checksums: sums)) {
            XCTAssertEqual($0 as? UpdateError, .checksumMismatch)
        }
    }

    func testVerifyFailsClosedWhenEntryMissing() {
        XCTAssertThrowsError(try UpdateLogic.verify(actualHex: UpdateLogic.sha256Hex(payload),
                                                    fileName: "Y1-Sync-1.2.0-macOS.zip", checksums: [:])) {
            XCTAssertEqual($0 as? UpdateError, .missingChecksum("Y1-Sync-1.2.0-macOS.zip"))
        }
    }

    func testFileHashMatchesDataHash() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("y1sync-hash-\(UUID().uuidString)")
        try payload.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try UpdateLogic.sha256Hex(fileAt: url), UpdateLogic.sha256Hex(payload))
    }

    func testTranslocatedPathIsReadOnly() {
        let url = URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/ABC/d/Y1 Sync.app")
        XCTAssertTrue(UpdateLogic.isReadOnlyLocation(url))
    }
}

final class SummaryFormatTests: XCTestCase {
    private func mb(_ b: Int64) -> String { "\(b / 1_000_000) MB" }

    func testSyncSummaryPlural() {
        XCTAssertEqual(SyncSummary.line(toCopy: 3, bytes: 135_000_000, alreadyThere: 0, byteString: mb),
                       "3 tracks to copy, 135 MB, 0 already on player")
    }

    func testSyncSummarySingularAndBroken() {
        XCTAssertEqual(SyncSummary.line(toCopy: 1, bytes: 9_000_000, alreadyThere: 12, broken: 1, byteString: mb),
                       "1 track to copy, 9 MB, 12 already on player, 1 broken file skipped")
    }

    func testSyncSummaryNothingToCopy() {
        XCTAssertEqual(SyncSummary.line(toCopy: 0, bytes: 0, alreadyThere: 716, byteString: mb),
                       "Nothing new to copy, 716 already on player")
    }

    func testSpaceLine() {
        XCTAssertEqual(SyncSummary.space(needed: 5_000_000, free: 92_000_000, byteString: mb),
                       "92 MB free on the player")
        XCTAssertEqual(SyncSummary.space(needed: 100_000_000, free: 40_000_000, byteString: mb),
                       "Needs 60 MB more than the 40 MB free on the player")
    }

    func testFreeUpPlays() {
        let day = Date(timeIntervalSince1970: 0)
        let text: (Date) -> String = { _ in "Jan 1, 1970" }
        XCTAssertEqual(FreeUpFormat.plays(0, lastPlayed: nil, dateText: text), "never played")
        XCTAssertEqual(FreeUpFormat.plays(1, lastPlayed: day, dateText: text), "1 play · Jan 1, 1970")
        XCTAssertEqual(FreeUpFormat.plays(12, lastPlayed: nil, dateText: text), "12 plays")
    }

    func testFreeUpAlbumLabel() {
        XCTAssertEqual(FreeUpFormat.albumLabel(artist: "Кино", title: "Группа крови"), "Кино — Группа крови")
        XCTAssertEqual(FreeUpFormat.albumLabel(artist: "", title: "Untitled"), "Untitled")
    }

    func testFreeUpColumnsLeaveRoomForTheName() {
        // At the narrowest window (1040 pt, minus sidebar and padding) the name
        // column still has room once the fixed columns are taken.
        let pane: CGFloat = 1040 - 218 - 48 - 40
        XCTAssertGreaterThan(pane - FreeUpFormat.playsColumnWidth - FreeUpFormat.sizeColumnWidth - 8, 300)
    }
}
