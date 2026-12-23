import Y1SyncCore

// Shared wording so every screen says the same thing the same way.

/// "1 file" / "3 files". Pass `plural` for irregular words.
func countLabel(_ n: Int, _ singular: String, plural: String? = nil) -> String {
    "\(n) " + (n == 1 ? singular : (plural ?? singular + "s"))
}

enum Wording {
    /// Heading wherever no player is mounted (said once per screen).
    static let connectHeading = "Connect your player"
    /// The line under that heading.
    static let connectPlayer = "Turn on USB storage on the Y1. It shows up here by itself."
    /// The status bar while no player is mounted.
    static let notConnected = "Not connected"
}

extension Device {
    /// "Y1 · 3.2 GB free · Rockbox": how a player is named everywhere.
    var displayLabel: String { name + " · " + details }

    /// "3.2 GB free · Rockbox" — also used by the status bar's "Y1 connected · …".
    var details: String {
        "\(ByteFormat.string(freeBytes)) free" + (hasRockbox ? " · Rockbox" : "")
    }
}
