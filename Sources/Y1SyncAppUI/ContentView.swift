import SwiftUI
import Y1SyncCore

/// The window shell: a fixed sidebar (brand and the four screens: Sync,
/// Listening, Player, Settings) beside the dotted paper, which holds whichever
/// screen is selected and a bottom status bar with the player state and the
/// live activity of both models.
struct ContentView: View {
    @State private var model: AppModel
    @State private var deviceModel: DeviceModel
    @State private var tab: Tab
    @State private var showAlbumPicker = false
    @State private var soundsOn = AppSettings.soundsEnabled
    @State private var updater = UpdateChecker()
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .auto
    /// False for offscreen renders (screenshots): never look at mounted volumes.
    private let live: Bool
    private let playerSection: DeviceView.Section

    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Tab: Hashable { case sync, listening, player, settings }

    init(model: AppModel = AppModel(), deviceModel: DeviceModel = DeviceModel(), tab: Tab = .sync,
         playerSection: DeviceView.Section = .fix, live: Bool = true) {
        _model = State(initialValue: model)
        _deviceModel = State(initialValue: deviceModel)
        _tab = State(initialValue: tab)
        self.playerSection = playerSection
        self.live = live
    }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(tab: $tab, items: sidebarItems)
                .frame(width: Sidebar.width)
            Rectangle().fill(p.hairline).frame(width: Pixel.hairline)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                // A quick cross-fade between screens; none with Reduce Motion.
                // The animation sits on the ZStack, which stays, so the
                // outgoing and incoming screens both get the transition.
                ZStack {
                    screen
                        .id(tab)
                        .transition(.opacity)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: tab)
                    .padding(.horizontal, 24)
                    // Equal top and bottom, so a centred empty card sits in
                    // the true middle of the pane. The top still clears the
                    // hidden title bar: the window drags from the strip above.
                    .padding(.vertical, 32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                rule
                statusBar
            }
            // Only the paper shows dots; the sidebar, cards, lists and the
            // status bar stay solid.
            .background(DotGrid().ignoresSafeArea())
        }
        // Start at the very top of the window, under the traffic lights,
        // instead of below the (hidden) title bar's safe area.
        .ignoresSafeArea(.container, edges: .top)
        .foregroundStyle(p.ink)
        .frame(minWidth: 1040, minHeight: 700)
        .onAppear {
            guard live else { return }
            model.refreshDevices()
            // Notice the player being plugged in or out without Refresh.
            model.startWatchingVolumes()
            deviceModel.deviceChanged(to: model.selectedDevice?.url)
        }
        .onChange(of: model.libraryTracks.count) { deviceModel.libraryTracks = model.libraryTracks }
        .onAppear {
            // Albums removed to free space must not come back on the next sync.
            deviceModel.onAlbumsRemoved = { albums in model.setIncluded(false, albums: albums) }
        }
        .onChange(of: model.selectedDevice?.url) { _, url in
            // Listening and Player hold a scan of one specific player;
            // never let it act on a different one.
            deviceModel.deviceChanged(to: url)
        }
        .onChange(of: model.phase) { _, phase in
            switch phase {
            case .done: UISound.success.play()
            case .failed: UISound.error.play()
            default: break
            }
        }
        .modifier(SettingsSaver(model: model))
        .sheet(isPresented: $showAlbumPicker) {
            AlbumPickerView(model: model).themed()
        }
    }

    /// A hairline between the chrome and the screen.
    private var rule: some View {
        Rectangle().fill(p.hairline).frame(height: Pixel.hairline)
            .accessibilityHidden(true)
    }

    private var sidebarItems: [Sidebar.Item] {
        [
            Sidebar.Item(tab: .sync, title: "Sync", symbol: "arrow.triangle.2.circlepath"),
            Sidebar.Item(tab: .listening, title: "Listening", symbol: "headphones"),
            Sidebar.Item(tab: .player, title: "Player", symbol: "wrench.and.screwdriver",
                         badge: deviceModel.duplicates.isEmpty ? nil : deviceModel.duplicates.count),
            Sidebar.Item(tab: .settings, title: "Settings", symbol: "gearshape"),
        ]
    }

    // MARK: - Status bar

    private var statusBar: some View {
        HStack(spacing: 16) {
            playerState
            Spacer(minLength: 0)
            activity
                .accessibilityElement(children: .combine)
        }
        // Inset past the window's rounded bottom-right corner.
        .padding(.leading, 24)
        .padding(.trailing, 22)
        .padding(.vertical, 9)
        .frame(minHeight: 44)
        .frame(maxWidth: .infinity)
        .background(p.paper)
    }

    /// Straight stickers only: the bar is too narrow for a tilt.
    private var playerState: some View {
        HStack(spacing: 8) {
            if let device = model.selectedDevice {
                Sticker(text: "\(device.name) connected", tone: .lime, tilt: 0)
                Text("· \(device.details)")
                    .font(.pixel(13))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
            } else {
                Sticker(text: Wording.notConnected, tone: .ink, tilt: 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.selectedDevice.map { "\($0.name) connected · \($0.details)" }
                            ?? Wording.notConnected)
        .layoutPriority(1)
    }

    @ViewBuilder
    private var activity: some View {
        if model.phase == .syncing {
            HStack(spacing: 10) {
                activityRow(model.progressLabel.isEmpty ? "Copying…" : model.progressLabel,
                            progress: model.progressFraction)
                Button("Stop") { model.stopSync() }
                    .buttonStyle(PixelButtonStyle(compact: true))
                    .fixedSize()
                    .disabled(model.isStopping)
                    .help("Stop after the current file. What is already copied stays on the player.")
            }
        } else if model.phase == .scanning {
            activityRow(model.progressLabel.isEmpty ? "Scanning library…" : model.progressLabel,
                        progress: nil)
        } else if deviceModel.isBusy {
            activityRow(deviceModel.status.isEmpty ? "Working…" : deviceModel.status,
                        progress: deviceModel.progress)
        }
    }

    private func activityRow(_ label: String, progress: Double?) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(p.inkSoft)
                .lineLimit(1)
                .truncationMode(.tail)
            if let progress {
                PixelProgress(value: progress).frame(width: 180)
            }
        }
    }

    // MARK: - Screens

    @ViewBuilder
    private var screen: some View {
        switch tab {
        case .sync:
            SyncScreen(model: model, showAlbumPicker: $showAlbumPicker,
                       openSettings: { tab = .settings })
        case .listening:
            DeviceView(model: deviceModel, device: model.selectedDevice, mode: .listening)
        case .player:
            DeviceView(model: deviceModel, device: model.selectedDevice, mode: .player,
                       section: playerSection)
        case .settings:
            SettingsView(model: model, deviceModel: deviceModel,
                         appearance: $appearance, soundsOn: $soundsOn,
                         chooseAlbums: { showAlbumPicker = true }, updater: updater)
        }
    }
}

// Previews use PreviewProvider rather than #Preview: the #Preview macro
// needs a plugin that only ships with full Xcode, so with just the Command
// Line Tools installed it breaks `swift build`. PreviewProvider works with both.
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ContentView().themed().frame(width: 980, height: 720)
                .preferredColorScheme(.light)
            ContentView().themed().frame(width: 980, height: 720)
                .preferredColorScheme(.dark)
        }
    }
}

/// Remember the toggles and text fields between launches. A separate modifier
/// keeps `ContentView.body` short enough for every compiler to type-check.
private struct SettingsSaver: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        content
            .onChange(of: model.playlistName) { model.saveSettings() }
            .onChange(of: model.resizeArtwork) { model.saveSettings() }
            .onChange(of: model.fetchLyrics) { model.saveSettings() }
            .onChange(of: model.fetchCovers) { model.saveSettings() }
            .onChange(of: model.autoCompare) { model.saveSettings() }
            .onChange(of: model.maxArtDimension) { model.saveSettings() }
    }
}
