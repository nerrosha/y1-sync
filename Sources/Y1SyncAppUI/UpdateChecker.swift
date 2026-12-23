import Foundation
import AppKit
import CryptoKit
import Observation

// A small, dependency-free updater for the GitHub release builds: check the
// latest release, and on the user's say-so download it, verify its SHA-256
// against the release's SHA256SUMS.txt, swap the app bundle and relaunch.
// Nothing runs on its own: the user presses "Check for updates" in Settings.

// MARK: - Pure logic (unit-tested)

/// A dotted numeric version ("1.2.3", "v1.2", "1.0.0-beta.2").
struct SemVer: Comparable, CustomStringConvertible {
    var parts: [Int]
    /// Anything after a "-": a pre-release, which sorts before the release.
    var prerelease: String?

    init?(_ text: String) {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.first == "v" || t.first == "V" { t.removeFirst() }
        if let plus = t.firstIndex(of: "+") { t = String(t[..<plus]) }   // build metadata is ignored
        var pre: String?
        if let dash = t.firstIndex(of: "-") {
            pre = String(t[t.index(after: dash)...])
            t = String(t[..<dash])
        }
        let nums = t.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !nums.isEmpty, nums.count <= 4, nums.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        parts = nums.map { $0! }
        prerelease = (pre?.isEmpty ?? true) ? nil : pre
    }

    var description: String {
        parts.map(String.init).joined(separator: ".") + (prerelease.map { "-" + $0 } ?? "")
    }

    static func < (a: SemVer, b: SemVer) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        for i in 0..<n {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        switch (a.prerelease, b.prerelease) {
        case (nil, nil), (nil, _?): return false
        case (_?, nil): return true
        case let (x?, y?): return x.compare(y, options: .numeric) == .orderedAscending
        }
    }

    static func == (a: SemVer, b: SemVer) -> Bool { !(a < b) && !(b < a) }
}

/// The parts of GitHub's release JSON the updater reads.
struct GitHubRelease: Decodable, Equatable {
    struct Asset: Decodable, Equatable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let htmlURL: URL
    let prerelease: Bool
    let draft: Bool
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case prerelease, draft, assets
    }

    /// The tag without a leading "v": "v1.2.0" → "1.2.0".
    var version: String { UpdateLogic.stripV(tagName) }
}

enum UpdateError: LocalizedError, Equatable {
    case noRelease
    case badResponse(Int)
    case missingAsset(String)
    case missingChecksum(String)
    case checksumMismatch
    case notAnApp
    case wrongBundle(String?)
    case readOnlyLocation(String)
    case toolFailed(String)

    var errorDescription: String? {
        switch self {
        case .noRelease: "No published release was found."
        case .badResponse(let code): "GitHub answered with status \(code)."
        case .missingAsset(let name): "The release has no \(name)."
        case .missingChecksum(let name): "SHA256SUMS.txt has no checksum for \(name), so the download can't be trusted."
        case .checksumMismatch: "The download does not match its SHA-256 checksum. Nothing was changed."
        case .notAnApp: "The download does not contain Y1 Sync.app."
        case .wrongBundle(let id): "The downloaded app is not Y1 Sync (bundle id \(id ?? "missing"))."
        case .readOnlyLocation(let path): "Y1 Sync can't replace itself at \(path). Move it to Applications, or update by hand."
        case .toolFailed(let what): "\(what) failed."
        }
    }
}

enum UpdateLogic {
    static let repo = "nerrosha/y1-sync"
    static let latestURL = URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!
    static let releasesPage = URL(string: "https://github.com/\(repo)/releases/latest")!
    static let bundleID = "local.y1sync"
    static let checksumsName = "SHA256SUMS.txt"

    static func stripV(_ tag: String) -> String {
        let t = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t.first == "v" || t.first == "V") ? String(t.dropFirst()) : t
    }

    /// True only when both parse and `remote` is strictly newer.
    static func isNewer(_ remote: String, than local: String) -> Bool {
        guard let r = SemVer(remote), let l = SemVer(local) else { return false }
        return l < r
    }

    /// "Y1-Sync-1.2.0-macOS.zip", as release.sh names it.
    static func zipName(version: String) -> String { "Y1-Sync-\(version)-macOS.zip" }

    /// The app zip and the checksum file of a release; fails if either is missing.
    static func assets(in release: GitHubRelease) throws -> (zip: GitHubRelease.Asset, sums: GitHubRelease.Asset) {
        let name = zipName(version: release.version)
        guard let zip = release.assets.first(where: { $0.name == name }) else {
            throw UpdateError.missingAsset(name)
        }
        guard let sums = release.assets.first(where: { $0.name == checksumsName }) else {
            throw UpdateError.missingAsset(checksumsName)
        }
        return (zip, sums)
    }

    /// `shasum -a 256` output: "<64 hex>  <name>" (a "*" before the name
    /// marks binary mode). Returns file name → lowercase hex.
    static func parseChecksums(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let space = trimmed.firstIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            let hash = trimmed[..<space].lowercased()
            var name = trimmed[space...].trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") { name.removeFirst() }
            guard hash.count == 64, hash.allSatisfy(\.isHexDigit), !name.isEmpty else { continue }
            out[name] = hash
        }
        return out
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(fileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Fails closed: a missing entry is as bad as a wrong one.
    static func verify(actualHex: String, fileName: String, checksums: [String: String]) throws {
        guard let expected = checksums[fileName] else { throw UpdateError.missingChecksum(fileName) }
        guard expected == actualHex.lowercased() else { throw UpdateError.checksumMismatch }
    }

    /// Where the app can't be swapped: inside a translocated (quarantined,
    /// never moved) copy, a mounted disk image, or a folder we can't write.
    static func isReadOnlyLocation(_ appURL: URL, fileManager: FileManager = .default) -> Bool {
        let path = appURL.path
        if path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/") { return true }
        return !fileManager.isWritableFile(atPath: appURL.deletingLastPathComponent().path)
    }
}

// MARK: - Checker

@MainActor
@Observable
final class UpdateChecker {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(GitHubRelease)
        case installing(String)
        case failed(String)
    }

    var status: Status = .idle
    let currentVersion: String

    init(currentVersion: String = UpdateChecker.bundleVersion) {
        self.currentVersion = currentVersion
    }

    static var bundleVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var isBusy: Bool {
        switch status {
        case .checking, .installing: true
        default: false
        }
    }

    /// The release page for "Open release page", when there is one.
    var releasePage: URL {
        if case .available(let r) = status { return r.htmlURL }
        return UpdateLogic.releasesPage
    }

    func check() async {
        guard !isBusy else { return }
        status = .checking
        do {
            let release = try await Self.fetchLatest()
            // /releases/latest never returns pre-releases or drafts; belt and braces.
            guard !release.prerelease, !release.draft else { status = .upToDate; return }
            status = UpdateLogic.isNewer(release.version, than: currentVersion) ? .available(release) : .upToDate
        } catch {
            status = .failed(Self.describe(error))
        }
    }

    func install() async {
        guard case .available(let release) = status else { return }
        let appURL = Bundle.main.bundleURL
        do {
            guard appURL.pathExtension == "app" else { throw UpdateError.readOnlyLocation(appURL.path) }
            if UpdateLogic.isReadOnlyLocation(appURL) { throw UpdateError.readOnlyLocation(appURL.path) }
            let (zipAsset, sumsAsset) = try UpdateLogic.assets(in: release)

            status = .installing("Downloading \(release.version)…")
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("y1sync-update-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: work) }

            let zipURL = work.appendingPathComponent(zipAsset.name)
            try await Self.download(zipAsset.browserDownloadURL, to: zipURL)
            let sumsURL = work.appendingPathComponent(sumsAsset.name)
            try await Self.download(sumsAsset.browserDownloadURL, to: sumsURL)

            status = .installing("Checking the download…")
            let sums = UpdateLogic.parseChecksums(String(decoding: try Data(contentsOf: sumsURL), as: UTF8.self))
            try UpdateLogic.verify(actualHex: try UpdateLogic.sha256Hex(fileAt: zipURL),
                                   fileName: zipAsset.name, checksums: sums)

            let unpacked = work.appendingPathComponent("unpacked", isDirectory: true)
            try Self.run("/usr/bin/ditto", ["-x", "-k", zipURL.path, unpacked.path], what: "Unzipping")
            let contents = try FileManager.default.contentsOfDirectory(at: unpacked, includingPropertiesForKeys: nil)
            guard let newApp = contents.first(where: { $0.pathExtension == "app" }) else { throw UpdateError.notAnApp }
            let id = Bundle(url: newApp)?.bundleIdentifier
            guard id == UpdateLogic.bundleID else { throw UpdateError.wrongBundle(id) }

            status = .installing("Installing…")
            var trashed: NSURL?
            try FileManager.default.trashItem(at: appURL, resultingItemURL: &trashed)
            do {
                try FileManager.default.copyItem(at: newApp, to: appURL)
            } catch {
                // Put the old app back rather than leave nothing behind.
                if let old = trashed as URL? { try? FileManager.default.moveItem(at: old, to: appURL) }
                throw error
            }
            try? Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", appURL.path], what: "Clearing quarantine")
            try Self.run("/usr/bin/open", ["-n", appURL.path], what: "Relaunching")
            NSApp.terminate(nil)
        } catch {
            status = .failed(Self.describe(error))
        }
    }

    // MARK: Plumbing

    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 30)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("Y1Sync-Updater", forHTTPHeaderField: "User-Agent")
        return r
    }

    private static func fetchLatest() async throws -> GitHubRelease {
        let (data, response) = try await URLSession.shared.data(for: request(UpdateLogic.latestURL))
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { throw UpdateError.noRelease }
        guard code == 200 else { throw UpdateError.badResponse(code) }
        return try JSONDecoder().decode(GitHubRelease.self, from: data)
    }

    private static func download(_ url: URL, to destination: URL) async throws {
        let (temp, response) = try await URLSession.shared.download(for: request(url))
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw UpdateError.badResponse(code) }
        try FileManager.default.moveItem(at: temp, to: destination)
    }

    private static func run(_ tool: String, _ args: [String], what: String) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw UpdateError.toolFailed(what) }
    }

    private static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
