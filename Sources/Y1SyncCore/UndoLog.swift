import Foundation

/// One reversible filesystem action.
public enum UndoEntry: Codable, Sendable, Equatable {
    /// A plain rename — reversed by moving `to` back to `from`.
    case moved(from: String, to: String)
    /// Something that would otherwise have been deleted, moved into
    /// quarantine instead — reversed by moving it back to `originalPath`.
    case quarantined(originalPath: String, quarantineName: String)
    /// An album tag rewritten in place — reversed by writing `album` back.
    case retagged(path: String, album: String)
    /// Tags rewritten in place — reversed by writing `old` back and removing `remove`.
    case retaggedFields(path: String, old: [String: String], remove: [String])
    /// A file overwritten by sync: the previous version was moved into
    /// quarantine as `backupName` — reversed by putting it back at `path`
    /// (the newer copy that took its place is discarded once that succeeds).
    /// Older logs never contain this case, so they still decode as before.
    case replaced(path: String, backupName: String)
}

public struct UndoSession: Codable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    /// What produced this session, shown to the user — "tidy", "remove duplicates".
    public var label: String
    public var entries: [UndoEntry]
}

/// Records a reversible operation on a device as it happens.
///
/// Nothing this tool deletes is ever actually deleted here: a file that
/// would be removed is moved into a hidden quarantine folder on the device
/// instead (`.y1sync/trash/<session>`), and a plain rename is just logged as
/// a from/to pair. Call `finish` once the operation completes to persist it
/// as the device's one undoable session.
public final class UndoRecorder: @unchecked Sendable {
    private let deviceRoot: URL
    /// Identifies the session this recorder will persist.
    public let sessionID: UUID
    /// Add to the device's current session instead of replacing it.
    private let appending: Bool
    private var entries: [UndoEntry] = []
    private let lock = NSLock()

    public init(deviceRoot: URL) {
        self.deviceRoot = deviceRoot
        self.sessionID = UUID()
        self.appending = false
    }

    /// A recorder whose entries are added to the device's current undo
    /// session (if there is one) rather than starting a new session, so
    /// nothing the earlier session kept is discarded. Used by sync, which
    /// users do not think of as costing them the undo of a previous tidy.
    public init(appendingTo deviceRoot: URL) {
        self.deviceRoot = deviceRoot
        self.sessionID = UndoLog.mostRecent(deviceRoot: deviceRoot)?.id ?? UUID()
        self.appending = true
    }

    /// Where a file with quarantine name `name` lives (on the device itself,
    /// so moving a file there is a rename, not a copy).
    func quarantineURL(_ name: String) -> URL {
        quarantineDir.appendingPathComponent(name)
    }

    /// Prepare the quarantine folder and return a fresh name in it.
    func newQuarantineName() throws -> String {
        try FileManager.default.createDirectory(at: quarantineDir, withIntermediateDirectories: true)
        return UUID().uuidString
    }

    public func recordReplaced(path: String, backupName: String) {
        lock.lock()
        entries.append(.replaced(path: path, backupName: backupName))
        lock.unlock()
    }

    private var quarantineDir: URL {
        UndoLog.trashRoot(deviceRoot: deviceRoot).appendingPathComponent(sessionID.uuidString)
    }

    /// Move `url` into quarantine instead of deleting it. `path` is its
    /// device-relative location, used to restore it to the right place later.
    @discardableResult
    public func quarantine(_ url: URL, path: String) -> Bool {
        let name = UUID().uuidString
        let dest = quarantineDir.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: quarantineDir, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: url, to: dest)
        } catch {
            return false
        }
        lock.lock()
        entries.append(.quarantined(originalPath: path, quarantineName: name))
        lock.unlock()
        return true
    }

    public func recordRetag(path: String, old: [String: String], remove: [String]) {
        lock.lock()
        entries.append(.retaggedFields(path: path, old: old, remove: remove))
        lock.unlock()
    }

    public func recordMove(from: String, to: String) {
        lock.lock()
        entries.append(.moved(from: from, to: to))
        lock.unlock()
    }

    /// Persist this as the device's one undoable session. Undo only ever
    /// covers the most recent operation, so whatever the previous session
    /// had quarantined is permanently discarded here — that is what actually
    /// frees the space a deletion promised, once you've moved on.
    ///
    /// A recorder made with `init(appendingTo:)` instead adds its entries to
    /// the current session (keeping its label, plus " + label"), so the
    /// earlier session's backups stay and one Undo reverses both.
    ///
    /// Returns false when the new log could not be written. The previous
    /// session and its quarantine are then left untouched, and this run's
    /// quarantined files stay in `.y1sync/trash/<session>` on the device.
    @discardableResult
    public func finish(label: String) -> Bool {
        lock.lock()
        let snapshot = entries
        lock.unlock()
        guard !snapshot.isEmpty else { return true }
        do {
            if appending, var current = UndoLog.mostRecent(deviceRoot: deviceRoot), current.id == sessionID {
                current.entries += snapshot
                current.date = Date()
                if !current.label.hasSuffix(label) { current.label += " + " + label }
                try UndoLog.write(current, deviceRoot: deviceRoot)
                return true
            }
            try UndoLog.replace(deviceRoot: deviceRoot,
                                with: UndoSession(id: sessionID, date: Date(), label: label, entries: snapshot))
            return true
        } catch {
            return false
        }
    }
}

public enum UndoLog {
    static func logURL(deviceRoot: URL) -> URL {
        deviceRoot.appendingPathComponent(".y1sync/undo-log.json")
    }

    static func trashRoot(deviceRoot: URL) -> URL {
        deviceRoot.appendingPathComponent(".y1sync/trash")
    }

    struct LogWriteError: Error, LocalizedError {
        var errorDescription: String? { "the undo log on the player could not be saved" }
    }

    /// Make `session` the device's one undoable session.
    ///
    /// The new log is written (atomically) and read back first; only once it
    /// is safely on the card is the previous session's quarantine discarded.
    /// If the write fails, the error is thrown and the previous session —
    /// log and backups — is left exactly as it was.
    static func replace(deviceRoot: URL, with session: UndoSession) throws {
        let fm = FileManager.default
        let previous = mostRecent(deviceRoot: deviceRoot)
        try write(session, deviceRoot: deviceRoot)
        if let previous, previous.id != session.id {
            try? fm.removeItem(at: trashRoot(deviceRoot: deviceRoot).appendingPathComponent(previous.id.uuidString))
        }
    }

    /// Atomically write `session` as the log and confirm it reads back.
    static func write(_ session: UndoSession, deviceRoot: URL) throws {
        let url = logURL(deviceRoot: deviceRoot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(session)
        try data.write(to: url, options: .atomic)
        guard let back = mostRecent(deviceRoot: deviceRoot), back.id == session.id,
              back.entries == session.entries else { throw LogWriteError() }
    }

    /// The device's one undoable session, if any.
    public static func mostRecent(deviceRoot: URL) -> UndoSession? {
        guard let data = try? Data(contentsOf: logURL(deviceRoot: deviceRoot)) else { return nil }
        return try? JSONDecoder().decode(UndoSession.self, from: data)
    }

    public struct UndoOutcome: Sendable {
        public var restored = 0
        public var failed: [String] = []

        public init(restored: Int = 0, failed: [String] = []) {
            self.restored = restored
            self.failed = failed
        }
    }

    /// Reverse the most recently recorded session and remove it from the
    /// log — this is single-level undo, so it cannot itself be undone.
    ///
    /// When some entries cannot be restored (say, their original place is
    /// occupied again), only the restored ones leave the log: the failed ones
    /// stay in the session, their quarantined files still in the trash
    /// folder, so nothing is lost and undo can be tried again.
    @discardableResult
    public static func undoMostRecent(deviceRoot: URL) -> UndoOutcome? {
        undoMostRecent(deviceRoot: deviceRoot, move: { try FileManager.default.moveItem(at: $0, to: $1) })
    }

    /// `move` is the rename used to restore replaced files, replaceable in tests.
    static func undoMostRecent(deviceRoot: URL, move: (URL, URL) throws -> Void) -> UndoOutcome? {
        guard let session = mostRecent(deviceRoot: deviceRoot) else { return nil }
        var outcome = UndoOutcome()
        var remaining: [UndoEntry] = []
        let fm = FileManager.default

        func full(_ relative: String) -> URL {
            deviceRoot.appendingPathComponent(relative.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        }

        // Reverse in the opposite order actions were recorded, in case a
        // later action depended on an earlier one already having happened.
        for entry in session.entries.reversed() {
            let failedBefore = outcome.failed.count
            defer { if outcome.failed.count > failedBefore { remaining.append(entry) } }
            switch entry {
            case .moved(let from, let to):
                let src = full(to), dst = full(from)
                // A case-only rename: the old name "exists" because it is the same file.
                let caseOnly = FATName.foldedKey(from) == FATName.foldedKey(to)
                guard fm.fileExists(atPath: src.path), caseOnly || !fm.fileExists(atPath: dst.path) else {
                    outcome.failed.append(from); continue
                }
                do {
                    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.moveAllowingCaseChange(from: src, to: dst)
                    outcome.restored += 1
                } catch { outcome.failed.append(from) }

            case .retaggedFields(let path, let old, let remove):
                let file = full(path)
                var back: [String: String?] = old.mapValues { Optional($0) }
                for name in remove { back[name] = .some(nil) }
                if fm.fileExists(atPath: file.path), TagEditor.write(back, in: file) {
                    outcome.restored += 1
                } else { outcome.failed.append(path) }

            case .retagged(let path, let album):
                let file = full(path)
                if fm.fileExists(atPath: file.path), AlbumRetagger.setAlbum(album, in: file) {
                    outcome.restored += 1
                } else { outcome.failed.append(path) }

            case .quarantined(let originalPath, let quarantineName):
                let src = trashRoot(deviceRoot: deviceRoot)
                    .appendingPathComponent(session.id.uuidString).appendingPathComponent(quarantineName)
                let dst = full(originalPath)
                guard fm.fileExists(atPath: src.path), !fm.fileExists(atPath: dst.path) else {
                    outcome.failed.append(originalPath); continue
                }
                do {
                    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.moveItem(at: src, to: dst)
                    outcome.restored += 1
                } catch { outcome.failed.append(originalPath) }

            case .replaced(let path, let backupName):
                // The path is normally occupied by the newer copy sync wrote.
                // Move that aside (into the same trash folder) first, then put
                // the backup in place; if that fails, the newer copy goes
                // back, so neither version is lost and the entry stays.
                let sessionTrash = trashRoot(deviceRoot: deviceRoot).appendingPathComponent(session.id.uuidString)
                let backup = sessionTrash.appendingPathComponent(backupName)
                let dst = full(path)
                guard fm.fileExists(atPath: backup.path) else {
                    outcome.failed.append(path); continue
                }
                var displaced: URL?
                do {
                    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: dst.path) {
                        let aside = sessionTrash.appendingPathComponent("displaced-" + UUID().uuidString)
                        try move(dst, aside)
                        displaced = aside
                    }
                    do {
                        try move(backup, dst)
                    } catch {
                        if let displaced, !fm.fileExists(atPath: dst.path) {
                            try? fm.moveItem(at: displaced, to: dst)
                        }
                        throw error
                    }
                    // The newer copy came from the library and a sync can
                    // write it again, so it is only discarded once the old
                    // version is safely back.
                    if let displaced { try? fm.removeItem(at: displaced) }
                    outcome.restored += 1
                } catch { outcome.failed.append(path) }
            }
        }

        if remaining.isEmpty {
            try? fm.removeItem(at: logURL(deviceRoot: deviceRoot))
            try? fm.removeItem(at: trashRoot(deviceRoot: deviceRoot).appendingPathComponent(session.id.uuidString))
        } else {
            // Keep only the failed entries, in their original order, and
            // their backups. Restored quarantine entries were already moved
            // out of the trash folder, so there is nothing else to remove.
            // If even this write fails the old log stays, which is still
            // safe: an entry that was restored simply fails on a retry.
            var left = session
            left.entries = remaining.reversed()
            try? write(left, deviceRoot: deviceRoot)
        }
        return outcome
    }

    /// Permanently discard the most recent session without restoring it —
    /// frees the space it was holding without waiting for the next
    /// destructive operation to do it implicitly.
    @discardableResult
    public static func forgetMostRecent(deviceRoot: URL) -> Bool {
        guard let session = mostRecent(deviceRoot: deviceRoot) else { return false }
        let fm = FileManager.default
        try? fm.removeItem(at: trashRoot(deviceRoot: deviceRoot).appendingPathComponent(session.id.uuidString))
        try? fm.removeItem(at: logURL(deviceRoot: deviceRoot))
        return true
    }
}
