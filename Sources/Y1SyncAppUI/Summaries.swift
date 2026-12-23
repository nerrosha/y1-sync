import Foundation
import Y1SyncCore

/// The one readable line at the top of the Sync review, instead of a row of
/// bare numbers: "3 tracks to copy, 135.7 MB, 12 already on player".
enum SyncSummary {
    static func line(toCopy: Int, bytes: Int64, alreadyThere: Int, broken: Int = 0,
                     byteString: (Int64) -> String = ByteFormat.string) -> String {
        var parts = toCopy == 0
            ? ["Nothing new to copy"]
            : ["\(countLabel(toCopy, "track")) to copy", byteString(bytes)]
        parts.append("\(alreadyThere) already on player")
        if broken > 0 {
            parts.append("\(countLabel(broken, "broken file")) skipped")
        }
        return parts.joined(separator: ", ")
    }

    /// "12 GB free on the player", or the shortfall when the copy does not fit.
    static func space(needed: Int64, free: Int64, byteString: (Int64) -> String = ByteFormat.string) -> String {
        needed > free
            ? "Needs \(byteString(needed - free)) more than the \(byteString(free)) free on the player"
            : "\(byteString(free)) free on the player"
    }
}

/// Wording and column widths for the rows of "Free up space" on Listening.
enum FreeUpFormat {
    /// Fixed trailing columns, so a long album name truncates instead of
    /// running under the numbers.
    static let playsColumnWidth: CGFloat = 150
    static let sizeColumnWidth: CGFloat = 70

    /// "never played", "1 play · Dec 1, 2026", "12 plays".
    static func plays(_ plays: Int, lastPlayed: Date?, dateText: (Date) -> String) -> String {
        guard plays > 0 else { return "never played" }
        let count = countLabel(plays, "play")
        guard let lastPlayed else { return count }
        return count + " · " + dateText(lastPlayed)
    }

    /// "Artist — Album", or just the album when the artist is missing.
    static func albumLabel(artist: String, title: String) -> String {
        artist.isEmpty ? title : "\(artist) — \(title)"
    }
}
