import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Y1SyncCore

/// Sync tab as one calm step at a time: connect the player, choose the music
/// folder, compare, then review and copy. Only the current step gets a card;
/// what is already set sits in a slim line at the top, and the last sync's
/// copied and skipped files fold in below the compare card.
struct SyncScreen: View {
    @Bindable var model: AppModel
    @Binding var showAlbumPicker: Bool
    /// Switches the window to the Settings tab (art size, lyrics, covers).
    var openSettings: () -> Void = {}

    @State private var isDropTarget = false
    @State private var showFiles = false
    @State private var showAlbums = true
    @State private var showLastSync = false
    @Environment(\.palette) private var p

    enum Step: Equatable { case connect, folder, compare, review }

    /// Which step to show, from the existing state only.
    var step: Step {
        if model.selectedDevice == nil { return .connect }
        if model.libraryFolder == nil { return .folder }
        if model.plan != nil { return .review }
        switch model.phase {
        case .syncing, .done: return .review
        default: return .compare
        }
    }

    var body: some View {
        Group {
            switch step {
            case .connect:
                centered { connectCard }
            case .folder:
                VStack(spacing: Pixel.gap) {
                    contextBar
                    centered { folderCard }
                }
            case .compare:
                VStack(spacing: Pixel.gap) {
                    contextBar
                    centered {
                        VStack(spacing: Pixel.gap) {
                            compareCard
                            lastSyncCard
                        }
                    }
                }
            case .review:
                VStack(spacing: Pixel.gap) {
                    contextBar
                    copyBox
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // A music folder can be dropped anywhere on the tab, at any step.
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget) { handleDrop($0) }
        .sheet(isPresented: $showLastSync) { lastSyncSheet }
    }

    /// A step card in the middle of the free space.
    private func centered<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The rounded card every single step uses.
    private func stepCard<C: View>(width: CGFloat, @ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 14) { content() }
            .padding(.horizontal, 28).padding(.vertical, 26)
            .frame(maxWidth: width)
            .foregroundStyle(p.ink)
            .pixelFrame(fill: p.card, border: p.ink)
    }

    private func stepHeading(_ text: String) -> some View {
        Text(text)
            .font(.pixel(22, bold: true))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    private func stepLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(p.inkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var hairline: some View {
        Rectangle().fill(p.hairline).frame(height: Pixel.hairline)
            .accessibilityHidden(true)
    }

    // MARK: - Step 1: connect

    private var connectCard: some View {
        stepCard(width: 460) {
            PlayerIllustration(caption: true, flanked: true)
                .padding(.bottom, 4)

            stepHeading(Wording.connectHeading)
            stepLine(Wording.connectPlayer)

            // Volumes were found but none is chosen yet: let the user pick.
            if !model.devices.isEmpty {
                devicePicker.frame(maxWidth: 280)
            }

            if let notice = model.connectionNotice {
                // "… disconnected." is not a success.
                Notice(kind: notice.hasSuffix("disconnected.") ? .warn : .good, text: notice)
            }

            Button("Refresh") { model.refreshDevices() }
                .buttonStyle(PixelButtonStyle(compact: true))
                .fixedSize()

            hairline.padding(.top, 4)

            VStack(spacing: 8) {
                compareOnConnectToggle
                if let folder = model.libraryFolder {
                    savedFolderLine(folder)
                }
            }
        }
    }

    /// "Music folder: Music · Change" — the remembered folder, quietly.
    private func savedFolderLine(_ folder: URL) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill").font(.system(size: 11))
                .accessibilityHidden(true)
            Text("Music folder: \(folder.lastPathComponent)")
                .lineLimit(1).truncationMode(.middle)
                .help(folder.path)
            Text("·").accessibilityHidden(true)
            Button("Change") { chooseFolder() }
                .buttonStyle(.plain)
                .underline()
                .fixedSize()
        }
        .font(.system(size: 12.5))
        .foregroundStyle(p.inkSoft)
    }

    private var compareOnConnectToggle: some View {
        PixelToggle("Compare on connect", isOn: $model.autoCompare, quiet: true)
            .fixedSize()
            .help("As soon as the player mounts, scan the music library and show "
                  + "what would be copied. Nothing is written until you press Sync.")
    }

    private var devicePicker: some View {
        PixelField {
            Menu {
                ForEach(model.devices, id: \.url) { d in
                    Button(d.displayLabel) { model.choose(d) }
                }
            } label: {
                Text(model.selectedDevice?.displayLabel ?? "Choose a player")
                    .font(.system(size: 14))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
        }
    }

    // MARK: - Context bar (steps 2-4)

    /// One slim line with what is already set: the player (switch, firmware,
    /// Refresh) and the music folder (Change). Wraps to two lines when narrow.
    private var contextBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    playerContext
                    divider
                    folderContext
                    Spacer(minLength: 8)
                    compareOnConnectToggle
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 14) {
                        playerContext
                        Spacer(minLength: 8)
                        compareOnConnectToggle
                    }
                    HStack(spacing: 14) {
                        folderContext
                        Spacer(minLength: 0)
                    }
                }
            }
            if let notice = model.connectionNotice {
                Notice(kind: notice.hasSuffix("disconnected.") ? .warn : .good, text: notice)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(p.ink)
        .pixelFrame(fill: p.card, border: p.ink, width: 2)
    }

    private var divider: some View {
        Rectangle().fill(p.hairline).frame(width: Pixel.hairline, height: 20)
            .accessibilityHidden(true)
    }

    private var playerContext: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(p.good)
                .accessibilityHidden(true)
            if model.devices.count > 1 {
                Menu {
                    ForEach(model.devices, id: \.url) { d in
                        Button(d.displayLabel) { model.choose(d) }
                    }
                } label: {
                    Text(model.selectedDevice?.displayLabel ?? "Choose a player")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.visible)
                .fixedSize()
                .accessibilityLabel("Player")
            } else if let device = model.selectedDevice {
                Text(device.displayLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle)
            }
            Text("Firmware").font(.system(size: 13)).foregroundStyle(p.inkSoft)
                .accessibilityHidden(true)
            firmwareMenu
            Button("Refresh") { model.refreshDevices() }
                .buttonStyle(PixelButtonStyle(compact: true))
                .fixedSize()
        }
    }

    /// Which software the player runs: detected from the card, changeable by hand.
    private var firmwareMenu: some View {
        Menu {
            Button("Detect automatically (\(model.detectedFirmware.title))") { model.chooseFirmware(nil) }
            Divider()
            ForEach(Firmware.allCases) { f in
                Button(f.title) { model.chooseFirmware(f) }
            }
        } label: {
            Text(model.firmware.title + (model.firmwareOverride == nil ? "" : " (chosen)"))
                .font(.system(size: 13, weight: .semibold))
        }
        .menuStyle(.button).buttonStyle(PixelButtonStyle(compact: true)).fixedSize()
        .help(model.firmware.summary)
        .accessibilityLabel("Firmware: " + model.firmware.title)
    }

    @ViewBuilder
    private var folderContext: some View {
        if let folder = model.libraryFolder {
            HStack(spacing: 10) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isDropTarget ? p.accent : p.ink)
                    .accessibilityHidden(true)
                Text(folder.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle)
                    .help(folder.path)
                Button("Change…") { chooseFolder() }
                    .buttonStyle(PixelButtonStyle(compact: true))
                    .fixedSize()
            }
            .accessibilityElement(children: .contain)
        } else {
            Text("No music folder yet")
                .font(.system(size: 13))
                .foregroundStyle(p.inkSoft)
        }
    }

    // MARK: - Step 2: music folder

    private var folderCard: some View {
        stepCard(width: 460) {
            stepHeading("Choose your music folder")
            stepLine("The folder with your albums. Nothing in it is changed.")

            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isDropTarget ? p.accent : p.ink)
                    .accessibilityHidden(true)
                Text("Drop a music folder here")
                    .font(.pixel(15, bold: true))
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 110)
            .pixelFrame(fill: isDropTarget ? p.paper : p.card,
                        border: isDropTarget ? p.accent : p.line, width: 2)
            .onDrop(of: [.fileURL], isTargeted: $isDropTarget) { handleDrop($0) }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Drop a folder of music here")

            Button("Choose…") { chooseFolder() }
                .buttonStyle(PixelButtonStyle(kind: .primary))
                .fixedSize()
                .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: - Step 3: compare

    private var compareCard: some View {
        stepCard(width: 580) {
            stepHeading("Ready to compare")
            stepLine("See what is new in your music folder. Nothing is written until you press Sync.")

            VStack(spacing: 10) {
                PixelTextField(placeholder: "Playlist name (optional)", text: $model.playlistName,
                               systemImage: "music.note.list")
                    .frame(maxWidth: 320)
                settingsLink
            }
            .padding(.vertical, 4)

            Button {
                UISound.cursor.play()
                Task { await model.scanAndPlan() }
            } label: {
                Label("Scan and compare", systemImage: "magnifyingglass").lineLimit(1)
            }
            .buttonStyle(PixelButtonStyle(kind: .primary))
            .fixedSize()
            .keyboardShortcut(.defaultAction)
            .disabled(!model.canScan || model.selectedDevice == nil)
            .help("Scan the music folder and compare it with the player — nothing is written")

            if model.phase == .scanning {
                Text(nextStepHint)
                    .font(.system(size: 13))
                    .foregroundStyle(p.inkSoft)
            }
            if case .failed(let message) = model.phase {
                Notice(kind: .bad, text: message)
            }
        }
    }

    // MARK: - Step 4: review and copy

    private var copyBox: some View {
        PixelBox(title: "Review") {
            HStack(spacing: 10) {
                headlineSticker
                rescanButton
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    summary
                    if case .done = model.phase, !model.lastChanges.isEmpty {
                        lastSyncCard
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 6).padding(.bottom, 4)
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: .infinity)

            hairline

            options
            action
        }
    }

    /// Refreshes the result. Stays put while scanning (canScan is false then);
    /// the live activity is in the status bar.
    private var rescanButton: some View {
        Button {
            UISound.cursor.play()
            Task { await model.scanAndPlan() }
        } label: {
            Label("Rescan", systemImage: "magnifyingglass")
                .lineLimit(1)
        }
        .buttonStyle(PixelButtonStyle(compact: true))
        .fixedSize()
        .disabled(!model.canScan || model.selectedDevice == nil)
        .keyboardShortcut("r", modifiers: .command)
        .help("Scan the music folder and compare it with the player — nothing is written")
    }

    // MARK: Headline sticker

    /// At most one sticker, for the headline state of the Copy box. Derived
    /// only from the existing phase and plan; warnings stay as notices.
    @ViewBuilder
    private var headlineSticker: some View {
        switch model.phase {
        case .done(let message):
            if message.hasPrefix("Stopped.") {
                Sticker(text: "Stopped", tone: .butter, tilt: 3)
            } else if message.contains("was checked on the player") {
                Sticker(text: "Read back ✓", tone: .lavender, tilt: -3)
            } else {
                Sticker(text: "Synced", tone: .lime, tilt: -3)
            }
        case .planned:
            if let plan = model.plan, !plan.actions.isEmpty {
                Sticker(text: "Plan ready · \(plan.actions.count) to copy", tone: .sky, tilt: -2)
            }
        default:
            EmptyView()
        }
    }

    /// Completion accent beside the "done" notice (not for a stopped sync).
    private var syncedAccent: some View {
        HStack(alignment: .bottom, spacing: 8) {
            DoodleView(doodle: .quarterNote, size: 24)
            AsciiArt(Ascii.synced)
            DoodleView(doodle: .sparkle, size: 20)
        }
    }

    // MARK: Summary

    @ViewBuilder
    private var summary: some View {
        if let plan = model.plan {
            summaryLine(plan)
            albumSelection

            if let device = model.selectedDevice, plan.bytesToCopy > device.freeBytes {
                Notice(kind: .bad, text: "Not enough free space on the player.")
            }
            if !plan.collisions.isEmpty {
                // Silently overwriting would lose files, so surface it.
                Notice(kind: .warn,
                       text: "\(countLabel(plan.collisions.count, "name collision")) — only the first file "
                           + "of each is copied. Fix the tags to keep both.")
            }

            issues

            if !plan.actions.isEmpty {
                albumReport(plan)
                DisclosureGroup(isExpanded: $showFiles) {
                    fileList(plan)
                        .padding(.top, 6)
                } label: {
                    Text("Files to copy (\(plan.actions.count))")
                        .font(.pixel(15, bold: true))
                        .lineLimit(1)
                }
                .tint(p.ink)
            } else {
                Notice(kind: .good, text: "Everything selected is already on the player.")
            }
        }
    }

    private static func reportSummary(_ report: SyncReport) -> String {
        var text = "Will add \(countLabel(report.added, "track"))"
        if report.replaced > 0 { text += ", replace \(report.replaced)" }
        text += " (\(ByteFormat.string(report.bytes))). "
        text += "\(report.unchanged) already there stay as they are. "
        text += report.replaced > 0
            ? "Replaced files are backed up on the player and can be restored with Undo; nothing on the player is deleted."
            : "Nothing on the player is deleted."
        return text
    }

    /// "What will change", per album — nothing is written until Sync.
    private func albumReport(_ plan: SyncPlan) -> some View {
        let report = SyncReport(plan: plan)
        return VStack(alignment: .leading, spacing: 8) {
            Text(Self.reportSummary(report))
                .font(.system(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            let renamed = plan.actions.filter { !$0.track.tagEdits.isEmpty }.count
            if renamed > 0 {
                Notice(kind: .info, text: "\(countLabel(renamed, "track")) will get the spelling from your "
                       + "remembered merges as they are copied. Your library files are not changed.")
            }
            DisclosureGroup(isExpanded: $showAlbums) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(report.albums.prefix(300)) { a in
                        HStack(spacing: 8) {
                            Text("\(a.artist) — \(a.album)")
                                .font(.system(size: 13)).lineLimit(1).truncationMode(.tail)
                            Spacer(minLength: 6)
                            if a.added > 0 { Tag(text: "+\(a.added)", kind: .good) }
                            if a.replaced > 0 {
                                Tag(text: "replace \(a.replaced)", kind: .warn)
                                    .help(a.reasons.sorted().joined(separator: ", "))
                            }
                            Text(ByteFormat.string(a.bytes))
                                .font(.system(size: 12)).foregroundStyle(p.inkSoft)
                                .frame(width: 70, alignment: .trailing)
                        }
                    }
                    if report.albums.count > 300 {
                        Text("… and \(report.albums.count - 300) more albums")
                            .font(.system(size: 12)).foregroundStyle(p.inkSoft)
                    }
                    Button("Copy report") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(report.text, forType: .string)
                        UISound.success.play()
                    }
                    .buttonStyle(PixelButtonStyle(compact: true)).fixedSize().padding(.top, 4)
                }
                .padding(.top, 6)
            } label: {
                Text("By album (\(report.albums.count))").font(.pixel(15, bold: true)).lineLimit(1)
            }
            .tint(p.ink)
        }
    }

    /// One labeled line instead of bare numbers: "3 tracks to copy, 135.7 MB,
    /// 12 already on player", then the free space underneath.
    private func summaryLine(_ plan: SyncPlan) -> some View {
        let tooBig = model.selectedDevice.map { plan.bytesToCopy > $0.freeBytes } ?? false
        return VStack(alignment: .leading, spacing: 3) {
            Text(SyncSummary.line(toCopy: plan.actions.count, bytes: plan.bytesToCopy,
                                  alreadyThere: plan.upToDate.count, broken: model.brokenCount))
                .font(.system(size: 17, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            if let device = model.selectedDevice {
                Text(SyncSummary.space(needed: plan.bytesToCopy, free: device.freeBytes))
                    .font(.system(size: 13))
                    .foregroundStyle(tooBig ? p.bad : p.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var albumSelection: some View {
        let newAlbums = model.libraryArtists.flatMap(\.albums)
            .filter { (model.pendingByAlbum[$0.id] ?? 0) > 0 }.count

        return HStack(spacing: 10) {
            Text(model.hasExclusions
                 ? "Syncing \(model.selectedAlbumCount) of \(model.albumCount) albums"
                 : "Syncing all \(model.albumCount) albums")
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            if newAlbums > 0 {
                Tag(text: "\(newAlbums) new", kind: .good)
            }
            Spacer(minLength: 8)
            Button("Choose albums…") {
                UISound.open.play()
                showAlbumPicker = true
            }
            .buttonStyle(PixelButtonStyle(compact: true))
            .fixedSize()
            .disabled(model.albumCount == 0 || model.isBusy)
        }
    }

    /// Why a file that is already on the player is being copied again.
    static func reasonText(_ reason: SyncAction.Reason) -> String? {
        switch reason {
        case .new: nil
        case .truncated: "cut off — will be replaced"
        case .changed: "differs from the library"
        }
    }

    private func fileList(_ plan: SyncPlan) -> some View {
        LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(plan.actions.prefix(200), id: \.devicePath) { action in
                let replace = action.kind == .replace
                HStack(spacing: 6) {
                    Text(replace ? "↻" : "+")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(replace ? p.warn : p.inkSoft)
                        .frame(width: 12)
                        .accessibilityLabel(replace ? "Replace" : "Copy")
                    Text(action.devicePath)
                        .font(.system(size: 13, design: .monospaced))
                        .lineLimit(1).truncationMode(.head)
                    Spacer(minLength: 4)
                    if let why = Self.reasonText(action.reason) {
                        Text(why).font(.system(size: 13)).foregroundStyle(p.warn)
                            .lineLimit(1).fixedSize()
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if plan.actions.count > 200 {
                Text("… and \(plan.actions.count - 200) more")
                    .font(.system(size: 13)).foregroundStyle(p.inkSoft)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelFrame(fill: p.card, border: p.line, width: 2)
    }

    // MARK: Issues

    @ViewBuilder
    private var issues: some View {
        let broken = model.reports.filter { !$0.isPlayable }
        let warned = model.reports.filter { $0.isPlayable && !$0.issues.isEmpty }

        if !broken.isEmpty {
            DisclosureGroup {
                issueList(brokenLines(broken))
            } label: {
                Notice(kind: .bad, text: "\(countLabel(broken.count, "file")) won't play — skipped")
            }
            .tint(p.ink)
        }

        if !warned.isEmpty || !model.albumIssues.isEmpty {
            DisclosureGroup {
                issueList(worthFixingLines(warned))
            } label: {
                Notice(kind: .warn, text: "Worth fixing")
            }
            .tint(p.ink)
        }

        if !model.strayTracks.isEmpty {
            DisclosureGroup {
                issueList(model.strayTracks.map { s in "\(s.path) — \(s.describe)" })
            } label: {
                Notice(kind: .warn,
                       text: "\(countLabel(model.strayTracks.count, "file")) possibly in the wrong folder")
            }
            .tint(p.ink)
        }
    }

    private func brokenLines(_ broken: [TrackReport]) -> [String] {
        broken.map { r in
            let what = r.issues.filter(\.isBlocking).map(\.describe).joined(separator: "; ")
            return "\(r.track.sourceURL.lastPathComponent) — \(what)"
        }
    }

    private func worthFixingLines(_ warned: [TrackReport]) -> [String] {
        var lines: [String] = []
        for r in warned.prefix(30) {
            let what = r.issues.map(\.describe).joined(separator: "; ")
            lines.append("\(r.track.sourceURL.lastPathComponent) — \(what)")
        }
        for a in model.albumIssues.prefix(20) {
            let what = a.issues.map(\.describe).joined(separator: "; ")
            lines.append("\(a.albumArtist) — \(a.album): \(what)")
        }
        return lines
    }

    private func issueList(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 13))
                    .foregroundStyle(p.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 6)
    }

    // MARK: Pinned bottom

    private var options: some View {
        HStack(spacing: 14) {
            PixelTextField(placeholder: "Playlist name (optional)", text: $model.playlistName,
                           systemImage: "music.note.list")
                .frame(minWidth: 220, maxWidth: 320)
            Spacer(minLength: 8)
            settingsLink
        }
    }

    /// Art size, lyrics and covers live in Settings; this says what is on and
    /// goes there.
    private var settingsLink: some View {
        Button {
            UISound.cursor.play()
            openSettings()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .semibold))
                Text("Sync defaults in Settings")
                    .underline()
            }
            .font(.system(size: 12.5))
            .foregroundStyle(p.inkSoft)
            .lineLimit(1)
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(syncDefaultsSummary)
        .accessibilityHint("Opens Settings")
    }

    /// "Art ≤ 1000px · Lyrics off · Find art off" for the link's tooltip.
    private var syncDefaultsSummary: String {
        [model.resizeArtwork ? "Art ≤ \(model.maxArtDimension)px" : "Art kept as is",
         "Lyrics " + (model.fetchLyrics ? "on" : "off"),
         "Find art " + (model.fetchCovers ? "on" : "off")].joined(separator: " · ")
    }

    // MARK: - Last sync

    /// What the last sync copied and skipped, folded in under the compare
    /// card; a quiet hint until the first sync of this session.
    @ViewBuilder
    private var lastSyncCard: some View {
        let changes = model.lastChanges
        let skipped = model.reports.filter { !$0.isPlayable }
        if changes.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 11))
                    .accessibilityHidden(true)
                Text("After a sync, what was copied and skipped shows up here.")
            }
            .font(.system(size: 12.5))
            .foregroundStyle(p.inkSoft)
            .frame(maxWidth: 580)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("Last sync").font(.pixel(15, bold: true))
                        .accessibilityAddTraits(.isHeader)
                    Tag(text: countLabel(changes.count, "copied", plural: "copied"), kind: .good)
                    if !skipped.isEmpty {
                        Tag(text: "\(skipped.count) skipped", kind: .warn)
                    }
                    Spacer(minLength: 8)
                    if model.lastDeviceRoot != nil {
                        Button("Details…") {
                            UISound.open.play()
                            showLastSync = true
                        }
                        .buttonStyle(PixelButtonStyle(compact: true))
                        .fixedSize()
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(changes.prefix(4)) { change in
                        Text(change.devicePath.split(separator: "/").suffix(2).joined(separator: " / "))
                            .font(.system(size: 12.5))
                            .lineLimit(1).truncationMode(.middle)
                    }
                    if changes.count > 4 {
                        Text("… and \(changes.count - 4) more")
                            .font(.system(size: 12)).foregroundStyle(p.inkSoft)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(maxWidth: 580, alignment: .leading)
            .foregroundStyle(p.ink)
            .pixelFrame(fill: p.card, border: p.ink, width: 2)
        }
    }

    /// The full results: every copied file, playable straight off the player.
    @ViewBuilder
    private var lastSyncSheet: some View {
        VStack(alignment: .leading, spacing: Pixel.gap) {
            HStack {
                Text("Last sync").font(.pixel(18, bold: true))
                Spacer()
                Button("Done") { showLastSync = false }
                    .buttonStyle(PixelButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            if let root = model.lastDeviceRoot {
                ResultsView(changes: model.lastChanges,
                            skipped: model.reports.filter { !$0.isPlayable },
                            deviceRoot: root)
            }
        }
        .padding(24)
        .frame(width: 920, height: 600)
        .background(p.paper)
        .themed()
    }

    private var action: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.plan == nil {
                Button {
                    UISound.cursor.play()
                    Task { await model.scanAndPlan() }
                } label: {
                    Label("Scan and compare", systemImage: "magnifyingglass").lineLimit(1)
                }
                .buttonStyle(PixelButtonStyle(kind: .primary))
                .fixedSize()
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canScan || model.selectedDevice == nil)
                .help("Scan the music folder and compare it with the player — nothing is written")
            } else {
                Button {
                    UISound.confirm.play()
                    Task { await model.sync() }
                } label: {
                    Label(syncTitle, systemImage: "arrow.triangle.2.circlepath")
                        .lineLimit(1)
                }
                .buttonStyle(PixelButtonStyle(kind: .primary))
                .fixedSize()
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canSync)
            }

            Text(nextStepHint)
                .font(.system(size: 13))
                .foregroundStyle(p.inkSoft)
                .lineLimit(2)

            switch model.phase {
            case .done(let message):
                HStack(alignment: .bottom, spacing: 16) {
                    Notice(kind: .good, text: message + "  Eject the player before unplugging.")
                    if !message.hasPrefix("Stopped.") {
                        Spacer(minLength: 0)
                        syncedAccent
                    }
                }
            case .failed(let message) where model.plan != nil:
                Notice(kind: .bad, text: message)
            default:
                EmptyView()
            }
        }
    }

    private var syncTitle: String {
        if let plan = model.plan, !plan.actions.isEmpty {
            let n = plan.actions.count
            return "Sync \(n) " + (n == 1 ? "track" : "tracks")
        }
        return "Sync"
    }

    /// Says what to do next — and so why the Sync button may be disabled.
    private var nextStepHint: String {
        guard let device = model.selectedDevice else { return "Connect the player first" }
        if model.libraryFolder == nil { return "Choose a music folder" }
        if model.phase == .scanning { return "Wait for the scan to finish" }
        guard let plan = model.plan else { return "Press “Scan and compare”" }
        if model.phase == .syncing { return "Keep the player connected" }
        if !plan.actions.isEmpty && plan.bytesToCopy > device.freeBytes {
            return "Not enough free space on the player"
        }
        if plan.actions.isEmpty {
            return model.playlistName.isEmpty
                ? "Everything is already on the player"
                : "Writes the playlist only — nothing to copy"
        }
        return plan.actions.contains { $0.kind == .replace }
            ? "Copies what's missing and replaces the marked files, keeping the old versions for Undo."
            : "Copies only what's missing. Nothing on the player is deleted."
    }

    // MARK: - Folder input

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

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
                  isDir.boolValue else { return }
            Task { @MainActor in
                model.setLibraryFolder(url)
                UISound.confirm.play()
            }
        }
        return true
    }
}
