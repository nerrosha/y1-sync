import SwiftUI

// MARK: - Buttons

/// Rounded button. `.primary` is the single acid-lime action on a screen;
/// everything else is `.normal`. A thin lip sits under the face; pressing
/// drops the face onto it.
struct PixelButtonStyle: ButtonStyle {
    enum Kind { case primary, normal }
    var kind: Kind = .normal
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, kind: kind, compact: compact)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        let compact: Bool
        @Environment(\.palette) private var p
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed && isEnabled
            let primary = kind == .primary
            let lip: CGFloat = 2
            let shape = RoundedRectangle(cornerRadius: compact ? 8 : Pixel.controlRadius, style: .continuous)
            let edge = primary ? StickerTone.outline.opacity(0.85) : p.hairline
            configuration.label
                .font(.pixel(compact ? 13 : 15, bold: primary))
                .foregroundStyle(primary ? StickerTone.onAction : p.ink)
                .padding(.horizontal, compact ? 10 : 16)
                .padding(.vertical, compact ? 4 : 7)
                .background(shape.fill(primary ? StickerTone.action : p.card))
                .overlay(shape.strokeBorder(edge, lineWidth: Pixel.hairline))
                .offset(y: pressed ? lip : 0)
                .background(shape.fill(primary ? StickerTone.outline.opacity(0.85) : p.line)
                    .offset(y: lip)
                    .accessibilityHidden(true))
                .padding(.bottom, lip)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
        }
    }
}

// MARK: - Checkbox

enum CheckState: Equatable { case on, off, mixed }

/// Rounded checkbox; can show "some but not all" for an artist with only part
/// of their albums ticked.
struct PixelCheckbox: View {
    let state: CheckState
    var label: String?
    /// Smaller, soft-ink label for a footer setting.
    var quiet = false
    let action: () -> Void

    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(state == .off ? p.card : p.ink)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(state == .off ? p.inkSoft : p.ink, lineWidth: 1.5)
                    switch state {
                    case .on:
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(p.card)
                    case .mixed:
                        Capsule().fill(p.card).frame(height: 2.5).padding(.horizontal, 4)
                    case .off: EmptyView()
                    }
                }
                .frame(width: quiet ? 14 : 16, height: quiet ? 14 : 16)
                if let label {
                    Text(label).font(.system(size: quiet ? 12.5 : 14))
                        .foregroundStyle(quiet ? p.inkSoft : p.ink).lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label ?? "")
        .accessibilityValue(state == .on ? "On" : state == .mixed ? "Partly selected" : "Off")
    }
}

/// `PixelCheckbox` bound to a Bool.
struct PixelToggle: View {
    let title: String
    @Binding var isOn: Bool
    var quiet = false

    init(_ title: String, isOn: Binding<Bool>, quiet: Bool = false) {
        self.title = title
        self._isOn = isOn
        self.quiet = quiet
    }

    var body: some View {
        PixelCheckbox(state: isOn ? .on : .off, label: title, quiet: quiet) { isOn.toggle() }
    }
}

// MARK: - Fields

/// Rounded frame around an input or a value (device picker, search, paths).
struct PixelField<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 6) { content }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minHeight: 30)
            .pixelFrame(fill: p.card, border: p.ink, width: 2)
    }
}

struct PixelTextField: View {
    let placeholder: String
    @Binding var text: String
    var systemImage: String?
    @Environment(\.palette) private var p

    var body: some View {
        PixelField {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(p.inkSoft)
                    .accessibilityHidden(true)
            }
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(p.ink)
        }
    }
}

// MARK: - Tabs

struct PixelTab<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    var badge: Int?
}

/// Plain tabs: the active one is a solid ink pill. ⌘1…⌘4 switch.
struct PixelTabBar<ID: Hashable>: View {
    let tabs: [PixelTab<ID>]
    @Binding var selection: ID
    /// ⌘1…⌘n switch tabs; off for a second tab bar on the same screen.
    var shortcuts = true
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                let active = tab.id == selection
                Button {
                    guard !active else { return }
                    selection = tab.id
                    UISound.cursor.play()
                } label: {
                    HStack(spacing: 6) {
                        Text(tab.title).font(.pixel(16, bold: active))
                        if let badge = tab.badge, badge > 0 {
                            Text("\(badge)").font(.pixel(12, bold: true))
                                .foregroundStyle(active ? p.ink : p.card)
                                .padding(.horizontal, 5)
                                .background(Capsule().fill(active ? p.card : p.ink))
                        }
                    }
                    .foregroundStyle(active ? p.card : p.ink)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(active ? RoundedRectangle(cornerRadius: Pixel.controlRadius, style: .continuous).fill(p.ink) : nil)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(shortcuts ? Button("") { selection = tab.id }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    .opacity(0).accessibilityHidden(true) : nil)
                .help(shortcuts ? "\(tab.title) (⌘\(index + 1))" : tab.title)
                .accessibilityLabel(tab.title)
                // The badge is otherwise visual only.
                .accessibilityValue(tab.badge.map { $0 > 0 ? "\($0)" : "" } ?? "")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

// MARK: - Progress

/// A row of rounded segments filled left to right.
struct PixelProgress: View {
    var value: Double
    var blocks = 20
    @Environment(\.palette) private var p

    var body: some View {
        let filled = Int((min(max(value, 0), 1) * Double(blocks)).rounded(.down))
        HStack(spacing: 2) {
            ForEach(0..<blocks, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(i < filled ? p.accent : p.line)
                    .frame(height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
    }
}
