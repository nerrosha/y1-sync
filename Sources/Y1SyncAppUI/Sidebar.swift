import SwiftUI
import AppKit

/// The window's sidebar: the Groove Puff + "Y1 Sync" lockup under the
/// traffic lights and one row per screen (⌘1…⌘4). Support, sounds and
/// appearance live on the Settings screen. Fixed width; it never collapses.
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
                NavIcon(symbol: item.symbol, color: active ? p.selectionIcon : p.inkSoft)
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

/// The same optical box for every row icon: each symbol is scaled to fit
/// 19 × 17 pt (so a narrow glyph is not a thin sliver beside a wide one),
/// one weight, one monochrome tint, centred in a 22 pt column.
struct NavIcon: View {
    let symbol: String
    let color: Color

    static let box = CGSize(width: 19, height: 17)

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .fontWeight(.medium)
            .symbolRenderingMode(.monochrome)
            .aspectRatio(contentMode: .fit)
            .frame(width: Self.box.width, height: Self.box.height)
            .foregroundStyle(color)
            .frame(width: 22)
            .accessibilityHidden(true)
    }
}

/// A quiet row used for the support link in Settings.
struct UtilityRow: View {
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
struct AppearancePicker: View {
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
