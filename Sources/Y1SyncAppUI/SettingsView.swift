import SwiftUI
import AppKit
import Y1SyncCore

/// Everything the app remembers, in one place: sync defaults (art size,
/// lyrics, covers), the player's limits and tidy option, the Extras defaults,
/// appearance and sounds, support, and the manual update check.
struct SettingsView: View {
    @Bindable var model: AppModel
    @Bindable var deviceModel: DeviceModel
    @Binding var appearance: Appearance
    @Binding var soundsOn: Bool
    var chooseAlbums: () -> Void = {}
    var updater: UpdateChecker

    // Extras defaults, shared with the Player tab's Extras section.
    @AppStorage("deviceWantLyrics") private var wantLyrics = true
    @AppStorage("deviceWantCovers") private var wantCovers = true
    @AppStorage("playlistsMood") private var wantMoodPlaylists = true
    @AppStorage("playlistsTempo") private var wantTempoPlaylists = true
    @AppStorage("playlistsGenre") private var wantGenrePlaylists = true

    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: Pixel.gap) {
            Text("Settings")
                .font(.pixel(18, bold: true))
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(spacing: Pixel.gap) {
                    syncDefaults
                    playerBox
                    extrasBox
                    appearanceBox
                    updatesBox
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 4)
            }
        }
        .foregroundStyle(p.ink)
        .onChange(of: deviceModel.removeJunk) { AppSettings.removeJunk = deviceModel.removeJunk }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13)).foregroundStyle(p.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A label on the left and its control on the right.
    private func row<C: View>(_ title: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13.5, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 12)
            control()
        }
        .frame(minHeight: 28)
    }

    // MARK: - Sync defaults

    private var syncDefaults: some View {
        PixelBox(title: "Sync defaults") {
            note("Used every time you press Sync. Your library files are never changed.")

            row("Music folder") {
                Text(model.libraryFolder?.path ?? "Not chosen")
                    .font(.system(size: 12.5)).foregroundStyle(p.inkSoft)
                    .lineLimit(1).truncationMode(.middle)
                    .help(model.libraryFolder?.path ?? "")
                Button("Change…") { chooseFolder() }
                    .buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
                    .disabled(model.isBusy)
            }
            row("Albums") {
                Text(model.excludedAlbums.isEmpty
                     ? "All albums sync"
                     : "\(countLabel(model.excludedAlbums.count, "album")) left out")
                    .font(.system(size: 12.5)).foregroundStyle(p.inkSoft)
                Button("Choose albums…") { chooseAlbums() }
                    .buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
                    .disabled(model.albumCount == 0 || model.isBusy)
            }
            row("Playlist name") {
                PixelTextField(placeholder: "Optional", text: $model.playlistName,
                               systemImage: "music.note.list")
                    .frame(width: 240)
            }

            hairline

            row("Shrink cover art") {
                PixelToggle(model.resizeArtwork ? "On" : "Off", isOn: $model.resizeArtwork).fixedSize()
                Menu {
                    ForEach([500, 800, 1000, 1400], id: \.self) { px in
                        Button("\(px) px") { model.maxArtDimension = px }
                    }
                } label: { Text("≤ \(model.maxArtDimension) px") }
                    .menuStyle(.button).buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
                    .disabled(!model.resizeArtwork)
            }
            note("Stock Innioasis firmware reads cover art from each file's tags and lags on large images, "
                 + "so copies get a smaller cover. The originals are never modified.")
            row("Synced lyrics (LRCLIB)") {
                PixelToggle(model.fetchLyrics ? "On" : "Off", isOn: $model.fetchLyrics).fixedSize()
            }
            row("Find missing covers (MusicBrainz)") {
                PixelToggle(model.fetchCovers ? "On" : "Off", isOn: $model.fetchCovers).fixedSize()
            }
            note("Lyrics and covers send artist, album and track names to lrclib.net and musicbrainz.org.")
            row("Compare when the player connects") {
                PixelToggle(model.autoCompare ? "On" : "Off", isOn: $model.autoCompare).fixedSize()
            }
        }
    }

    private var hairline: some View {
        Rectangle().fill(p.hairline).frame(height: Pixel.hairline)
            .accessibilityHidden(true)
    }

    // MARK: - Player

    private var playerBox: some View {
        PixelBox(title: "Player") {
            row("Firmware") {
                if model.selectedDevice != nil {
                    Menu {
                        Button("Detect automatically (\(model.detectedFirmware.title))") { model.chooseFirmware(nil) }
                        Divider()
                        ForEach(Firmware.allCases) { f in
                            Button(f.title) { model.chooseFirmware(f) }
                        }
                    } label: {
                        Text(model.firmware.title + (model.firmwareOverride == nil ? "" : " (chosen)"))
                    }
                    .menuStyle(.button).buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
                } else {
                    Text("Connect the player to choose")
                        .font(.system(size: 12.5)).foregroundStyle(p.inkSoft)
                }
            }
            row("Highest sample rate") {
                Menu {
                    Button("No limit") { deviceModel.limits.maxSampleRate = nil }
                    ForEach([44_100, 48_000, 96_000, 192_000], id: \.self) { hz in
                        Button("Up to \(PlayerLimits.kHz(hz))") { deviceModel.limits.maxSampleRate = hz }
                    }
                } label: {
                    Text(deviceModel.limits.maxSampleRate.map { "≤ " + PlayerLimits.kHz($0) } ?? "Any")
                }
                .menuStyle(.button).buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
            }
            row("Highest bit depth") {
                Menu {
                    Button("No limit") { deviceModel.limits.maxBitDepth = nil }
                    ForEach([16, 24], id: \.self) { b in
                        Button("Up to \(b)-bit") { deviceModel.limits.maxBitDepth = b }
                    }
                } label: {
                    Text(deviceModel.limits.maxBitDepth.map { "≤ \($0)-bit" } ?? "Any")
                }
                .menuStyle(.button).buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
            }
            row("Allow ALAC") {
                PixelToggle(deviceModel.limits.allowALAC ? "On" : "Off", isOn: $deviceModel.limits.allowALAC)
                    .fixedSize()
            }
            row("Tidy also removes hidden macOS files") {
                PixelToggle(deviceModel.removeJunk ? "On" : "Off", isOn: $deviceModel.removeJunk).fixedSize()
            }
            row("Remembered merges") {
                Text(deviceModel.mergeRules.isEmpty
                     ? "None yet"
                     : countLabel(deviceModel.mergeRules.count, "merge") + " · manage on Player › Fix")
                    .font(.system(size: 12.5)).foregroundStyle(p.inkSoft)
            }
        }
    }

    // MARK: - Extras

    private var extrasBox: some View {
        PixelBox(title: "Extras defaults") {
            note("What Player › Extras fetches or builds when you press Fetch or Build.")
            HStack(spacing: 16) {
                PixelToggle("Synced lyrics", isOn: $wantLyrics).fixedSize()
                PixelToggle("Missing covers", isOn: $wantCovers).fixedSize()
                Spacer(minLength: 0)
            }
            HStack(spacing: 16) {
                PixelToggle("Mood playlists", isOn: $wantMoodPlaylists).fixedSize()
                PixelToggle("Tempo playlists", isOn: $wantTempoPlaylists).fixedSize()
                PixelToggle("Genre playlists", isOn: $wantGenrePlaylists).fixedSize()
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Appearance, sounds, support

    private var appearanceBox: some View {
        PixelBox(title: "Look and sound") {
            row("Appearance") {
                AppearancePicker(selection: $appearance).frame(width: 210)
            }
            row("Interface sounds") {
                PixelToggle(soundsOn ? "On" : "Off", isOn: Binding(
                    get: { soundsOn },
                    set: { on in
                        soundsOn = on
                        AppSettings.soundsEnabled = on
                        if on { UISound.confirm.play() }
                    }))
                    .fixedSize()
            }
            if !Support.links.isEmpty {
                row("Support the author") {
                    ForEach(Support.links, id: \.title) { link in
                        Button {
                            NSWorkspace.shared.open(link.url)
                        } label: {
                            Label(link.title, systemImage: "heart.fill")
                        }
                        .buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
                    }
                }
            }
        }
    }

    // MARK: - Updates

    private var updatesBox: some View {
        PixelBox(title: "Updates") {
            row("Version \(updater.currentVersion)") {
                Button {
                    UISound.cursor.play()
                    Task { await updater.check() }
                } label: {
                    Label("Check for updates", systemImage: "arrow.down.circle")
                }
                .buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
                .disabled(updater.isBusy)
            }
            updateStatus
        }
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updater.status {
        case .idle:
            note("Checks GitHub for a newer release only when you ask.")
        case .checking:
            note("Checking GitHub…")
        case .upToDate:
            Notice(kind: .good, text: "Y1 Sync \(updater.currentVersion) is the latest version.")
        case .available(let release):
            Notice(kind: .info, text: "Version \(release.version) is available. The download is checked "
                   + "against its SHA-256 before anything is replaced, then the app restarts.")
            HStack(spacing: 10) {
                Button {
                    UISound.confirm.play()
                    Task { await updater.install() }
                } label: {
                    Label("Install \(release.version)", systemImage: "arrow.down.app")
                }
                .buttonStyle(PixelButtonStyle(kind: .primary)).fixedSize()
                releasePageButton
            }
        case .installing(let step):
            note(step)
        case .failed(let message):
            Notice(kind: .bad, text: message)
            releasePageButton
        }
    }

    private var releasePageButton: some View {
        Button("Open release page") { NSWorkspace.shared.open(updater.releasePage) }
            .buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            model.setLibraryFolder(url)
        }
    }
}
