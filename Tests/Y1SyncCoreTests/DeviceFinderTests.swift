import XCTest
@testable import Y1SyncCore

/// The command-line tool must never pick a drive that is not the player.
final class DeviceFinderTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("finder-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func device(_ name: String, rockbox: Bool = false) -> Device {
        Device(name: name, url: root.appendingPathComponent(name), totalBytes: 0, freeBytes: 0, hasRockbox: rockbox)
    }

    private func resolve(_ name: String?, _ found: [Device], marked: Set<String>,
                         allowUnmarked: Bool = false) throws -> Device {
        try DeviceFinder.resolve(preferredName: name, from: found, allowUnmarked: allowUnmarked,
                                 isMarked: { marked.contains($0.name) })
    }

    func testEachMarkerCountsAndAnEmptyFolderDoesNot() throws {
        let fm = FileManager.default
        XCTAssertFalse(DeviceFinder.looksLikeY1(root))
        for marker in ["Music", ".rockbox", "Y1_Themes"] {
            let dir = root.appendingPathComponent("v-\(marker)")
            try fm.createDirectory(at: dir.appendingPathComponent(marker), withIntermediateDirectories: true)
            XCTAssertTrue(DeviceFinder.looksLikeY1(dir), marker)
        }
        let cacheOnly = root.appendingPathComponent("v-cache")
        try fm.createDirectory(at: cacheOnly, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: cacheOnly.appendingPathComponent(".y1_library_cache.json"))
        XCTAssertTrue(DeviceFinder.looksLikeY1(cacheOnly))
    }

    func testAutoSelectSkipsAnUnmarkedBackupDrive() throws {
        let found = [device("BACKUP"), device("MP3PLAYER")]
        XCTAssertEqual(try resolve(nil, found, marked: ["MP3PLAYER"]).name, "MP3PLAYER")
    }

    func testAutoSelectRefusesWhenOnlyUnmarkedDrivesAreConnected() {
        XCTAssertThrowsError(try resolve(nil, [device("BACKUP")], marked: [])) { error in
            guard case DeviceError.noPlayerFound = error else { return XCTFail("\(error)") }
        }
        // ...unless the user says so explicitly.
        XCTAssertEqual(try resolve(nil, [device("BACKUP")], marked: [], allowUnmarked: true).name, "BACKUP")
    }

    func testNamedUnmarkedDriveNeedsExplicitPermission() throws {
        let found = [device("BACKUP"), device("MP3PLAYER")]
        XCTAssertThrowsError(try resolve("backup", found, marked: ["MP3PLAYER"])) { error in
            guard case DeviceError.notAPlayer = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try resolve("backup", found, marked: ["MP3PLAYER"], allowUnmarked: true).name, "BACKUP")
        XCTAssertEqual(try resolve("mp3player", found, marked: ["MP3PLAYER"]).name, "MP3PLAYER")
    }

    func testSeveralPlayersStillPreferRockboxOrAsk() throws {
        let found = [device("ONE"), device("TWO", rockbox: true), device("DISK")]
        XCTAssertEqual(try resolve(nil, found, marked: ["ONE", "TWO"]).name, "TWO")
        XCTAssertThrowsError(try resolve(nil, [device("ONE"), device("TWO")], marked: ["ONE", "TWO"])) { error in
            guard case DeviceError.ambiguous(let list) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(list.map(\.name), ["ONE", "TWO"])
        }
    }
}
