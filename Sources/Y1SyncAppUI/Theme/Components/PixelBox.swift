import SwiftUI

// MARK: - Frame

/// Filled rounded card with a 1 pt hairline border. The name is kept from the
/// pixel-art days so every caller stays the same: a `width` of `Pixel.unit`
/// or more means a card (big radius, soft shadow); thinner means a control
/// (field, tag, inner panel). An ink border is softened to the hairline.
struct PixelFrame: View {
    var fill: Color
    var border: Color
    var width: CGFloat = Pixel.unit
    @Environment(\.palette) private var p

    var body: some View {
        let card = width >= Pixel.unit
        let shape = RoundedRectangle(cornerRadius: card ? Pixel.cardRadius : Pixel.controlRadius,
                                     style: .continuous)
        shape.fill(fill)
            .overlay(shape.strokeBorder(border == p.ink ? p.hairline : border, lineWidth: Pixel.hairline))
            .shadow(color: card ? p.shadow : .clear, radius: card ? 3 : 0, y: card ? 1 : 0)
            .accessibilityHidden(true)
    }
}

extension View {
    func pixelFrame(fill: Color, border: Color, width: CGFloat = Pixel.unit) -> some View {
        background(PixelFrame(fill: fill, border: border, width: width))
    }
}

// MARK: - Box

/// The standard content block: a rounded card with an optional numbered
/// heading ("1  Player") so the order of things is obvious at a glance.
struct PixelBox<Content: View, Accessory: View>: View {
    var title: String?
    var step: Int?
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 10) {
                    if let step {
                        Text("\(step)")
                            .font(.pixel(13, bold: true))
                            .foregroundStyle(p.card)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(p.ink))
                            .accessibilityLabel("Step \(step)")
                    }
                    Text(title).font(.pixel(18, bold: true))
                    Spacer(minLength: 8)
                    accessory
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(p.ink)
        .pixelFrame(fill: p.card, border: p.ink)
    }
}

extension PixelBox where Accessory == EmptyView {
    init(title: String? = nil, step: Int? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.step = step
        self.accessory = EmptyView()
        self.content = content()
    }
}

// MARK: - Small pieces

enum Kind { case good, warn, bad, info }

extension Palette {
    func color(for kind: Kind) -> Color {
        switch kind {
        case .good: good
        case .warn: warn
        case .bad: bad
        case .info: inkSoft
        }
    }
}

/// One line of status: an icon plus text in the status colour. Colour is
/// never the only signal — the icon says it too.
struct Notice: View {
    let kind: Kind
    let text: String
    @Environment(\.palette) private var p

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold))
                .accessibilityHidden(true)
            Text(text).font(.system(size: 14))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(p.color(for: kind))
    }

    private var icon: String {
        switch kind {
        case .good: "checkmark.square.fill"
        case .warn: "exclamationmark.square.fill"
        case .bad: "xmark.square.fill"
        case .info: "info.square.fill"
        }
    }
}

/// Tiny bordered label: "lyrics added", "keep", "3 new".
struct Tag: View {
    let text: String
    var kind: Kind = .info
    @Environment(\.palette) private var p

    var body: some View {
        Text(text)
            .font(.pixel(12))
            .lineLimit(1)
            .foregroundStyle(kind == .info ? p.ink : p.color(for: kind))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(
                Capsule().fill(p.card)
                    .overlay(Capsule().strokeBorder(kind == .info ? p.line : p.color(for: kind),
                                                    lineWidth: Pixel.hairline))
                    .accessibilityHidden(true))
    }
}

/// Big number with a caption under it.
struct Stat: View {
    let value: String
    let caption: String
    var kind: Kind?
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.pixel(28, bold: true))
                .foregroundStyle(kind.map { p.color(for: $0) } ?? p.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).font(.system(size: 13)).foregroundStyle(p.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A list row; the selected one is a solid ink pill with a ">" marker,
/// like a menu on the player itself.
struct ListRow<Content: View>: View {
    let selected: Bool
    @ViewBuilder var content: Content
    @Environment(\.palette) private var p

    var body: some View {
        HStack(spacing: 6) {
            Text(">").font(.pixel(14, bold: true)).opacity(selected ? 1 : 0)
                .accessibilityHidden(true)
            content
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(selected ? p.card : p.ink)
        .background(selected
            ? RoundedRectangle(cornerRadius: 7, style: .continuous).fill(p.ink)
            : nil)
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Centered message for a screen with nothing to show yet, optionally with
/// the click-wheel player drawing and a few doodles above the title
/// (decoration only).
struct EmptyState: View {
    let title: String
    let message: String
    /// The plain player drawing between the doodles (no caption).
    var drawing = false
    /// Show the click-wheel player drawing with its "plug in" caption and its
    /// own cord and sparkle, instead of `drawing` and `doodles`.
    var player = false
    var doodles: [Doodle] = []
    @Environment(\.palette) private var p

    /// Fits two 24 pt doodles side by side.
    private static let slotWidth: CGFloat = 56

    var body: some View {
        VStack(spacing: 10) {
            if player {
                // The player drawing brings its own cord and sparkle.
                PlayerIllustration(caption: true, flanked: true)
                    .padding(.bottom, 6)
            } else if drawing || !doodles.isEmpty {
                // Equal side slots keep the drawing dead-centre whatever the
                // doodles are, so it sits in the same spot on every tab.
                HStack(alignment: .center, spacing: 16) {
                    HStack(spacing: 0) {
                        if let first = doodles.first { DoodleView(doodle: first, size: 26) }
                    }
                    .frame(width: Self.slotWidth, alignment: .trailing)
                    if drawing { PlayerIllustration() }
                    HStack(spacing: 8) {
                        ForEach(Array(doodles.dropFirst().prefix(2).enumerated()), id: \.offset) { _, d in
                            DoodleView(doodle: d, size: 24)
                        }
                    }
                    .frame(width: Self.slotWidth, alignment: .leading)
                }
                .padding(.bottom, 6)
            }
            Text(title).font(.pixel(22, bold: true))
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(p.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(30)
        // One card size on every tab, whether the message wraps to 1 or 2 lines.
        .frame(width: 460)
        .frame(minHeight: 272)
        .foregroundStyle(p.ink)
        .pixelFrame(fill: p.card, border: p.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
