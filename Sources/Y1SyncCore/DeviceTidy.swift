import Foundation

/// A file on the device that should move or go away.
public struct TidyAction: Sendable, Identifiable {
    public enum Kind: Sendable {
        /// Rename/move into the standard Artist/Album/NN Title layout.
        case move(to: String)
        /// macOS metadata sidecar, safe to delete.
        case junk
        /// Directory left empty afterwards.
        case emptyDirectory
        /// A pre-tidy album folder whose tracks have all moved to this one
        /// destination album folder, leaving only non-audio companions
        /// (cover art, rip logs, lyric files) behind. Whichever cover image
        /// is found there at apply time is copied across before this folder
        /// is removed.
        case leftoverFolder(destinationAlbum: String)
    }

    public var id: String { path }
    public var path: String
    public var kind: Kind
    public var bytes: Int64

    public init(path: String, kind: Kind, bytes: Int64) {
        self.path = path
        self.kind = kind
        self.bytes = bytes
    }

    public var describe: String {
        switch kind {
        case .move(let to): return "\(path)  →  \(to)"
        case .junk: return "delete \(path)"
        case .emptyDirectory: return "remove empty folder \(path)"
        case .leftoverFolder(let dest):
            return "remove leftover folder \(path) (moving any cover art to \(dest))"
        }
    }
}

public struct TidyPlan: Sendable {
    public var moves: [TidyAction]
    public var junk: [TidyAction]
    public var emptyDirectories: [TidyAction]
    public var leftoverFolders: [TidyAction]

    public init(moves: [TidyAction] = [], junk: [TidyAction] = [],
                emptyDirectories: [TidyAction] = [], leftoverFolders: [TidyAction] = []) {
        self.moves = moves
        self.junk = junk
        self.emptyDirectories = emptyDirectories
        self.leftoverFolders = leftoverFolders
    }

    public var junkBytes: Int64 { junk.reduce(0) { $0 + $1.bytes } }
    public var isEmpty: Bool {
        moves.isEmpty && junk.isEmpty && emptyDirectories.isEmpty && leftoverFolders.isEmpty
    }
}

/// Reorganises files that are already on the player.
///
/// This matters more than it sounds: stock Innioasis firmware displays the
/// *filename*, not the title tag, so inconsistent names are exactly what you
/// see while browsing. Tidying renames in place using the tags already in
/// each file — no source library needed.
public struct DeviceTidy: Sendable {
    public var layout: DeviceLayout

    public init(layout: DeviceLayout = DeviceLayout()) {
        self.layout = layout
    }

    /// macOS writes these onto FAT volumes; they are not music and the player
    /// may list them as phantom tracks.
    public static func isJunk(_ name: String) -> Bool {
        name.hasPrefix("._") || name == ".DS_Store" || name == ".Spotlight-V100"
            || name == ".Trashes" || name == ".fseventsd"
    }

    /// Work out what to rename and what to delete.
    public func plan(deviceRoot: URL, tracks: [Track]) -> TidyPlan {
        var plan = TidyPlan()
        let fm = FileManager.default
        let engine = SyncEngine()

        // Renames, driven by each file's own tags.
        for track in tracks {
            let current = engine.devicePath(of: track.sourceURL, root: deviceRoot)
            let target = layout.path(for: track)
            guard current != target else { continue }
            if FATName.foldedKey(current) == FATName.foldedKey(target) {
                // Same file on FAT/APFS, spelled with different letter case.
                // Only a change in the file name itself is a file rename;
                // a folder spelled differently is renamed once, below,
                // rather than "moving" every file inside it onto itself.
                guard (current as NSString).lastPathComponent != (target as NSString).lastPathComponent
                else { continue }
            }
            plan.moves.append(TidyAction(path: current, kind: .move(to: target),
                                         bytes: track.fileSize))
        }

        // Leftover folders: once every track that used to live in a pre-tidy
        // folder has moved to one single destination album, whatever is left
        // (cover art, rip logs, lyric files) is orphaned clutter — salvage a
        // cover into the new album folder, then the whole thing can go.
        // Skipped when a folder's tracks scattered to more than one
        // destination, since there is no single obvious place to salvage to.
        var tracksBySourceDir: [String: [String]] = [:]
        var moveTarget: [String: String] = [:]
        for track in tracks {
            let current = engine.devicePath(of: track.sourceURL, root: deviceRoot)
            let dir = (current as NSString).deletingLastPathComponent
            tracksBySourceDir[dir, default: []].append(current)
        }
        for action in plan.moves {
            guard case .move(let to) = action.kind else { continue }
            moveTarget[FATName.foldedKey(action.path)] = to
        }

        for (dir, paths) in tracksBySourceDir {
            // Every track that used to live here must have an actual move —
            // if even one stayed put (already correctly placed, or blocked
            // by a duplicate at the destination), the folder still has music.
            let destParents = paths.map { path in
                moveTarget[FATName.foldedKey(path)].map { ($0 as NSString).deletingLastPathComponent }
            }
            guard destParents.allSatisfy({ $0 != nil }) else { continue }
            let uniqueDestinations = Set(destParents.compactMap { $0 })
            guard uniqueDestinations.count == 1, let dest = uniqueDestinations.first else { continue }
            // Tracks moving *down* into a subfolder (/Music/x.mp3 →
            // /Music/Artist/Album/x.mp3) leave their old folder as an
            // ancestor of the new one: removing it would take the tracks too.
            guard !Self.isSameOrAncestor(dir, of: dest) else { continue }

            plan.leftoverFolders.append(TidyAction(
                path: dir, kind: .leftoverFolder(destinationAlbum: dest), bytes: 0))
        }

        plan.moves += Self.folderCaseRenames(
            current: tracks.map { engine.devicePath(of: $0.sourceURL, root: deviceRoot) },
            targets: tracks.map { layout.path(for: $0) },
            musicRoot: layout.musicRoot)

        guard let walker = fm.enumerator(at: deviceRoot,
                                         includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                                         options: []) else { return plan }

        var directories: [URL] = []
        for case let url as URL in walker {
            // The undo store's own quarantine folder — never treat its
            // contents as junk, empty, or a leftover shell to clean up.
            if url.pathComponents.contains(".y1sync") {
                walker.skipDescendants()
                continue
            }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
            if values?.isDirectory == true {
                directories.append(url)
            } else if Self.isJunk(url.lastPathComponent) {
                plan.junk.append(TidyAction(
                    path: engine.devicePath(of: url, root: deviceRoot),
                    kind: .junk,
                    bytes: values?.fileSize.map(Int64.init) ?? 0))
            }

            // macOS presents "._X" as the resource fork of "X" and hides it
            // from readdir, so these can never be found by walking a
            // directory — only by probing the exact sibling path. The player
            // reads raw FAT and does see them.
            if let sidecar = Self.appleDoubleSibling(of: url) {
                plan.junk.append(TidyAction(
                    path: engine.devicePath(of: sidecar, root: deviceRoot),
                    kind: .junk,
                    bytes: Self.size(of: sidecar)))
            }
        }

        // Deepest first, so a folder emptied by clearing its children is seen.
        for dir in directories.sorted(by: { $0.pathComponents.count > $1.pathComponents.count }) {
            let contents = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
            let meaningful = contents.filter { !Self.isJunk($0) }
            if meaningful.isEmpty && !contents.isEmpty || contents.isEmpty {
                plan.emptyDirectories.append(TidyAction(
                    path: engine.devicePath(of: dir, root: deviceRoot),
                    kind: .emptyDirectory, bytes: 0))
            }
        }

        return plan
    }

    public struct TidyResult: Sendable {
        public var moved = 0
        public var junkRemoved = 0
        public var directoriesRemoved = 0
        public var leftoverFoldersRemoved = 0
        public var coversSalvaged = 0
        public var playlistsRepaired = 0
        public var bytesFreed: Int64 = 0
        public var failures: [String] = []
    }

    /// Apply a plan. Renames happen first so that folders emptied by the moves
    /// are then eligible for removal.
    public func apply(_ plan: TidyPlan, deviceRoot: URL,
                      removeJunk: Bool = true,
                      progress: (@Sendable (Int, Int) -> Void)? = nil) -> TidyResult {
        let fm = FileManager.default
        var result = TidyResult()
        let total = plan.moves.count + (removeJunk ? plan.junk.count : 0)
        var done = 0
        var successfulMoves: [(from: String, to: String)] = []
        let undo = UndoRecorder(deviceRoot: deviceRoot)

        for action in plan.moves {
            guard case .move(let target) = action.kind else { continue }
            let from = deviceRoot.appendingPathComponent(
                action.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
            let to = deviceRoot.appendingPathComponent(
                target.trimmingCharacters(in: CharacterSet(charactersIn: "/")))

            done += 1
            progress?(done, total)
            guard from != to, fm.fileExists(atPath: from.path) else { continue }

            do {
                try fm.createDirectory(at: to.deletingLastPathComponent(),
                                       withIntermediateDirectories: true)
                // A change of letter case only: on FAT/APFS the target "exists"
                // because it is the same file, so rename via a temporary name.
                let caseOnly = FATName.foldedKey(action.path) == FATName.foldedKey(target)
                // Never clobber an existing file; report instead.
                if !caseOnly, fm.fileExists(atPath: to.path) {
                    result.failures.append("\(target) already exists")
                    continue
                }
                try fm.moveAllowingCaseChange(from: from, to: to)
                result.moved += 1
                successfulMoves.append((from: action.path, to: target))
                undo.recordMove(from: action.path, to: target)
            } catch {
                result.failures.append("\(action.path): \(error.localizedDescription)")
            }
        }

        if removeJunk {
            for action in plan.junk {
                let url = deviceRoot.appendingPathComponent(
                    action.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
                done += 1
                progress?(done, total)
                if (try? fm.removeItem(at: url)) != nil {
                    result.junkRemoved += 1
                    result.bytesFreed += action.bytes
                }
            }
        }

        for action in plan.leftoverFolders {
            guard case .leftoverFolder(let destinationAlbum) = action.kind else { continue }
            let dir = deviceRoot.appendingPathComponent(
                action.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
            guard fm.fileExists(atPath: dir.path) else { continue }
            // Never remove a folder the tracks moved into (or below).
            guard !Self.isSameOrAncestor(action.path, of: destinationAlbum) else { continue }
            // Never touch the undo store itself.
            guard !action.path.split(separator: "/").contains(".y1sync") else { continue }

            // The plan assumed every track here would move, but a collision
            // above may have left one behind — re-check against the real
            // filesystem rather than trusting that assumption.
            let stillHasAudio = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? [])
                .contains { SupportedFormat.isSupported(($0 as NSString).pathExtension) }
            guard !stillHasAudio else { continue }

            if let cover = Self.firstCoverImage(in: dir) {
                let destDir = deviceRoot.appendingPathComponent(
                    destinationAlbum.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
                let destCover = destDir.appendingPathComponent("cover." + cover.pathExtension.lowercased())
                if !fm.fileExists(atPath: destCover.path) {
                    try? fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                    if (try? fm.copyItem(at: cover, to: destCover)) != nil {
                        result.coversSalvaged += 1
                    }
                }
            }

            if undo.quarantine(dir, path: action.path) {
                result.leftoverFoldersRemoved += 1
            }
        }

        if !undo.finish(label: "tidy") {
            result.failures.append("The undo log could not be saved; the removed folders are kept in .y1sync/trash on the player.")
        }

        result.playlistsRepaired = Self.repairPlaylists(
            movedFrom: successfulMoves, deviceRoot: deviceRoot)

        // The plan's list is stale by now — the moves above emptied folders
        // that were still occupied when it was built — so rediscover them.
        result.directoriesRemoved = removeEmptyDirectories(under: deviceRoot,
                                                           removingJunk: removeJunk)
        return result
    }
}

extension DeviceTidy {
    /// The hidden `._name` sidecar beside `url`, if one exists.
    ///
    /// These cannot be discovered by enumeration — macOS folds them into the
    /// file they belong to — so each candidate path is probed directly.
    static func appleDoubleSibling(of url: URL) -> URL? {
        let name = url.lastPathComponent
        guard !name.hasPrefix("._") else { return nil }
        let sidecar = url.deletingLastPathComponent().appendingPathComponent("._" + name)
        return FileManager.default.fileExists(atPath: sidecar.path) ? sidecar : nil
    }

    /// True when `dir` is `path` itself or one of its parent folders
    /// (device-absolute paths, compared the way FAT does: ignoring case).
    static func isSameOrAncestor(_ dir: String, of path: String) -> Bool {
        let d = FATName.foldedKey(normalized(dir))
        let p = FATName.foldedKey(normalized(path))
        return p == d || d == "/" || p.hasPrefix(d + "/")
    }

    /// Folders below the music root whose spelling on the card differs from
    /// the layout's only in letter case ("/Music/abba" vs "/Music/ABBA").
    ///
    /// FAT and APFS treat both spellings as the same folder, so moving a file
    /// "into" the new spelling leaves it in the old folder; the folder itself
    /// has to be renamed. A folder is only renamed when every track headed
    /// for it agrees on one spelling — otherwise each tidy would flip it back
    /// and forth. Deepest first, and each rename keeps its parent as it is
    /// currently spelled, so the renames do not depend on one another.
    static func folderCaseRenames(current: [String], targets: [String], musicRoot: String) -> [TidyAction] {
        func parent(_ path: String) -> String { (path as NSString).deletingLastPathComponent }
        func name(_ path: String) -> String { (path as NSString).lastPathComponent }
        let rootKey = FATName.foldedKey(normalized(musicRoot))
        func walkUp(_ file: String, _ body: (String) -> Void) {
            var dir = normalized(parent(file))
            while FATName.foldedKey(dir).hasPrefix(rootKey + "/") {
                body(dir)
                dir = parent(dir)
            }
        }

        // How each folder holding a track is spelled on the card now.
        var onDisk: [String: String] = [:]
        for path in current {
            walkUp(path) { dir in
                let key = FATName.foldedKey(dir)
                if onDisk[key] == nil { onDisk[key] = dir }
            }
        }
        // How the tracks headed for each folder want it spelled.
        var wanted: [String: Set<String>] = [:]
        for path in targets {
            walkUp(path) { dir in wanted[FATName.foldedKey(dir), default: []].insert(name(dir)) }
        }

        var renames: [TidyAction] = []
        for (key, names) in wanted where names.count == 1 {
            guard let existing = onDisk[key], let newName = names.first,
                  name(existing) != newName else { continue }
            renames.append(TidyAction(path: existing, kind: .move(to: parent(existing) + "/" + newName),
                                      bytes: 0))
        }
        return renames.sorted {
            let a = $0.path.split(separator: "/").count, b = $1.path.split(separator: "/").count
            return a != b ? a > b : $0.path < $1.path
        }
    }

    /// "/Music//A/./B/../C/" → "/Music/A/C".
    static func normalized(_ path: String) -> String {
        var parts: [Substring] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: true) {
            switch part {
            case ".": continue
            case "..": if !parts.isEmpty { parts.removeLast() }
            default: parts.append(part)
            }
        }
        return "/" + parts.joined(separator: "/")
    }

    /// `path` written relative to the folder `dir` (both device-absolute).
    static func relative(_ path: String, from dir: String) -> String {
        let p = normalized(path).split(separator: "/")
        let d = normalized(dir).split(separator: "/")
        var common = 0
        while common < p.count, common < d.count,
              FATName.foldedKey(String(p[common])) == FATName.foldedKey(String(d[common])) { common += 1 }
        let ups = Array(repeating: "..", count: d.count - common)
        return (ups + p[common...].map(String.init)).joined(separator: "/")
    }

    /// Rewrite any `.m3u` / `.m3u8` playlist entry that pointed at a file this
    /// tidy run just renamed.
    ///
    /// A playlist references tracks by path; renaming a track without
    /// updating any playlist that named it would leave the playlist silently
    /// pointing at nothing. Device-absolute entries are rewritten as absolute
    /// paths, relative ones (resolved against the playlist's own folder) stay
    /// relative. Line endings (LF or CRLF) are kept as they were. A playlist
    /// that is not valid UTF-8 is left alone rather than risk garbling it.
    /// Playlists are searched for wherever they live, since a playlist folder
    /// is a naming convention the firmware chooses, not something this tool
    /// should assume.
    static func repairPlaylists(movedFrom moves: [(from: String, to: String)],
                                deviceRoot: URL) -> Int {
        guard !moves.isEmpty else { return 0 }
        let rename = Dictionary(moves.map { (FATName.foldedKey(normalized($0.from)), $0.to) },
                                uniquingKeysWith: { _, last in last })

        let fm = FileManager.default
        let engine = SyncEngine()
        guard let walker = fm.enumerator(at: deviceRoot,
                                         includingPropertiesForKeys: nil, options: []) else { return 0 }

        var repaired = 0
        for case let url as URL in walker {
            if url.lastPathComponent == ".y1sync" { walker.skipDescendants(); continue }
            guard ["m3u", "m3u8"].contains(url.pathExtension.lowercased()) else { continue }
            guard let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .utf8) else { continue }
            let playlistDir = (engine.devicePath(of: url, root: deviceRoot) as NSString).deletingLastPathComponent

            var changed = false
            // Split on the "\n" scalar: on Windows "\r\n" is one Character, so
            // components(separatedBy: "\n") would never split CRLF playlists.
            let lines = text.unicodeScalars
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { String(String.UnicodeScalarView($0)) }
                .map { line -> String in
                let hasCR = line.hasSuffix("\r")
                let body = hasCR ? String(line.dropLast()) : line
                let entry = body.trimmingCharacters(in: .whitespaces)
                guard !entry.isEmpty, !entry.hasPrefix("#"), !entry.contains("://") else { return line }

                let isAbsolute = entry.hasPrefix("/")
                let resolved = isAbsolute ? entry : playlistDir + "/" + entry
                guard let newPath = rename[FATName.foldedKey(normalized(resolved))] else { return line }
                changed = true
                let written = isAbsolute ? newPath : relative(newPath, from: playlistDir)
                return written + (hasCR ? "\r" : "")
            }

            guard changed, let out = lines.joined(separator: "\n").data(using: .utf8) else { continue }
            if (try? out.write(to: url, options: .atomic)) != nil {
                repaired += 1
            }
        }
        return repaired
    }

    /// The first image file directly inside `dir`, preferring an obvious
    /// "cover" name if there is one — picked at apply time, not plan time,
    /// since the plan only needs to know a folder is a leftover, not what's
    /// in it.
    static func firstCoverImage(in dir: URL) -> URL? {
        let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "bmp", "gif"]
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return nil }
        let images = names.filter { imageExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
        let preferred = images.first { $0.lowercased().contains("cover") || $0.lowercased().contains("front") }
        guard let name = preferred ?? images.first else { return nil }
        return dir.appendingPathComponent(name)
    }

    static func size(of url: URL) -> Int64 {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
    }
}

extension FileManager {
    /// Move `from` to `to`. When the two differ only in letter case (the same
    /// file on a case-insensitive FAT or APFS volume), go through a temporary
    /// name in the same folder, putting the file back if the second step fails.
    func moveAllowingCaseChange(from: URL, to: URL) throws {
        guard from.path != to.path,
              FATName.foldedKey(from.path) == FATName.foldedKey(to.path) else {
            try moveItem(at: from, to: to)
            return
        }
        let temp = from.deletingLastPathComponent()
            .appendingPathComponent(".y1sync-rename-\(UUID().uuidString)")
        try moveItem(at: from, to: temp)
        do {
            try moveItem(at: temp, to: to)
        } catch {
            try? moveItem(at: temp, to: from)
            throw error
        }
    }
}

extension DeviceTidy {
    /// Remove directories that hold nothing worth keeping, deepest first so a
    /// parent emptied by clearing its children is also collected.
    ///
    /// The device root itself is never removed.
    func removeEmptyDirectories(under root: URL, removingJunk: Bool) -> Int {
        let fm = FileManager.default
        guard let walker = fm.enumerator(at: root,
                                         includingPropertiesForKeys: [.isDirectoryKey],
                                         options: []) else { return 0 }

        var directories: [URL] = []
        for case let url as URL in walker {
            // The undo store (its log and quarantined backups) is never
            // cleaned up here, not even an empty trash folder inside it.
            if url.lastPathComponent == ".y1sync" {
                walker.skipDescendants()
                continue
            }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                directories.append(url)
            }
        }

        var removed = 0
        for dir in directories.sorted(by: { $0.pathComponents.count > $1.pathComponents.count }) {
            guard dir != root, !dir.pathComponents.contains(".y1sync") else { continue }
            let contents = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? ["keep"]

            // With junk removal off, a folder holding a .DS_Store is still in
            // use — deleting it would take the file the caller asked to keep.
            let disposable = removingJunk
                ? contents.allSatisfy(Self.isJunk)
                : contents.isEmpty

            guard disposable else { continue }
            if (try? fm.removeItem(at: dir)) != nil { removed += 1 }
        }
        return removed
    }
}
