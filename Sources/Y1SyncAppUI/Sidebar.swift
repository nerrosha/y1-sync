import SwiftUI
import AppKit

/// The window's sidebar: the Groove Puff + "Y1 Sync" lockup under the
/// traffic lights, one row per screen (⌘1…⌘4), and the support, sound and
/// appearance toggles at the bottom. Fixed width; it never collapses.
struct Sidebar: View {
    static let width: CGFloat = 218

    struct Item: Identifiable {
        let tab: ContentView.Tab
        let title: String
        let symbol: String
        var badge: Int?
        var id: ContentView.Tab { tab }
    }

    @Binding var tab: ContentView.Tab
    let items: [Item]
    @Binding var appearance: Appearance
    @Binding var soundsOn: Bool

    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                // Below the traffic lights (they sit ~14 pt from the top).
                .padding(.top, 50)
                .padding(.horizontal, 18)
                .padding(.bottom, 24)

            VStack(spacing: 3) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    NavRow(item: item, index: index, active: item.tab == tab) {
                        guard item.tab != tab else { return }
                        tab = item.tab
                        UISound.cursor.play()
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 20)

            utilities
                .padding(.horizontal, 10)
                .padding(.bottom, 16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(p.sidebar.ignoresSafeArea())
    }

    // MARK: - Brand

    private var brand: some View {
        HStack(spacing: 11) {
            MascotMark(size: 34)
                .shadow(color: p.shadow, radius: 2, y: 1)
            VStack(alignment: .leading, spacing: 1) {
                Text("Y1 Sync")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(p.ink)
                Text("Innioasis Y1")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(p.inkSoft)
            }
            .lineLimit(1)
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Y1 Sync")
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Utilities

    private var utilities: some View {
        VStack(alignment: .leading, spacing: 3) {
            supportRow

            UtilityRow(symbol: soundsOn ? "speaker.wave.2.fill" : "speaker.slash.fill",
                       title: "Sounds", value: soundsOn ? "On" : "Off") {
                soundsOn.toggle()
                AppSettings.soundsEnabled = soundsOn
                if soundsOn { UISound.confirm.play() }
            }
            .help(soundsOn ? "Turn interface sounds off" : "Turn interface sounds on")
            .accessibilityLabel(soundsOn ? "Sounds on" : "Sounds off")

            AppearancePicker(selection: $appearance)
                .padding(.top, 10)
                .padding(.horizontal, 2)
        }
    }

    /// "Support the author": a heart row that opens the donation page(s).
    @ViewBuilder
    private var supportRow: some View {
        if Support.links.count == 1, let link = Support.links.first {
            UtilityRow(symbol: "heart.fill", title: "Support", value: nil) {
                NSWorkspace.shared.open(link.url)
            }
            .help("Support the author (\(link.title))")
            .accessibilityLabel("Support the author")
        } else if Support.links.count > 1 {
            Menu {
                ForEach(Support.links, id: \.title) { link in
                    Button(link.title) { NSWorkspace.shared.open(link.url) }
                }
            } label: {
                Label("Support", systemImage: "heart.fill")
            }
            .menuStyle(.borderlessButton)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .help("Support the author")
            .accessibilityLabel("Support the author")
        }
    }
}

// MARK: - Rows

/// One screen in the sidebar: icon, title, optional count, a cloud-blue pill
/// when selected and a faint one on hover.
private struct NavRow: View {
    let item: Sidebar.Item
    let index: Int
    let active: Bool
    let select: () -> Void

    @State private var hovering = false
    @Environment(\.palette) private var p

    var body: some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(active ? p.selectionIcon : p.inkSoft)
                    .frame(width: 22)
                Text(item.title)
                    .font(.system(size: 14, weight: active ? .semibold : .medium))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let badge = item.badge, badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(active ? p.selectionIcon : p.inkSoft)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(p.ink.opacity(p.isNight ? 0.10 : 0.07)))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? p.selection : hovering ? p.ink.opacity(p.isNight ? 0.08 : 0.055) : .clear))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        // ⌘1…⌘4, as the old tab bar had.
        .background(Button("", action: select)
            .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            .opacity(0)
            .accessibilityHidden(true))
        .help("\(item.title) (⌘\(index + 1))")
        .accessibilityLabel(item.title)
        // The count is otherwise visual only.
        .accessibilityValue(item.badge.map { $0 > 0 ? "\($0)" : "" } ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// A quieter row for the toggles at the bottom of the sidebar.
private struct UtilityRow: View {
    let symbol: String
    let title: String
    let value: String?
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.palette) private var p

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.inkSoft)
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.ink)
                Spacer(minLength: 4)
                if let value {
                    Text(value)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(p.inkSoft)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovering ? p.ink.opacity(p.isNight ? 0.08 : 0.055) : .clear))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Auto / Day / Night as a small segmented control.
private struct AppearancePicker: View {
    @Binding var selection: Appearance
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Appearance.allCases, id: \.self) { option in
                let active = option == selection
                Button {
                    guard !active else { return }
                    selection = option
                    UISound.cursor.play()
                } label: {
                    Text(option.title)
                        .font(.system(size: 12, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? p.ink : p.inkSoft)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(active ? p.card : .clear)
                                .shadow(color: active ? p.shadow.opacity(2) : .clear, radius: 1, y: 0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(active ? p.hairline : .clear, lineWidth: Pixel.hairline))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Appearance: \(option.title)")
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(p.ink.opacity(p.isNight ? 0.08 : 0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Appearance")
    }
}
