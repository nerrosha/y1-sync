import SwiftUI

// Decoration only: the dot-grid paper, die-cut status stickers, ASCII
// pictures, line doodles and the little mascot. Everything here is static
// drawing (no animation, no shaders) and hidden from VoiceOver unless it
// carries a status word.

// MARK: - Dot grid

/// The paper: dots every `Pixel.dotSpacing` pt. Drawn once behind the window
/// content; SwiftUI only redraws a Canvas when its size or palette changes.
struct DotGrid: View {
    @Environment(\.palette) private var p

    var body: some View {
        Canvas { context, size in
            let s = Pixel.dotSpacing
            let r = Pixel.dotRadius
            var dots = Path()
            var y = s / 2
            while y < size.height {
                var x = s / 2
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                    x += s
                }
                y += s
            }
            context.fill(dots, with: .color(p.dot))
        }
        .background(p.paper)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Sticker

/// A die-cut pill sticker for one headline state ("Synced", "Stopped"…):
/// tone fill, a white die-cut edge, a thin dark outline and a slight tilt.
/// Never used inside rows or lists, and never instead of a warning.
struct Sticker: View {
    let text: String
    let tone: StickerTone
    var tilt: Double = -3

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(tone.text)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 3.5)
            .background(Capsule().fill(tone.background))
            .padding(2.5)
            .background(Capsule().fill(StickerTone.edge))
            .overlay(Capsule().strokeBorder(StickerTone.outline.opacity(0.85), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.14), radius: 1.5, y: 1)
            .rotationEffect(.degrees(min(max(tilt, -4), 4)))
            .padding(.vertical, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }
}

// MARK: - ASCII

/// The ASCII pictures, verbatim (raw strings so backslashes survive).
enum Ascii {
    /// Caption under the player drawing while no player is connected.
    static let plugInCaption = "~ plug in your Y1 ~  + . +"

    /// After a finished sync.
    static let synced = #"""
    ▁▃▅▂▆▄▂▅▃▁▂▄▆▃▅▂▁
    +--+--+--+--+--+
        * synced *
    """#
}

/// Monospaced ASCII picture in the soft ink colour. Decoration only.
struct AsciiArt: View {
    let art: String
    var size: CGFloat = 11
    @Environment(\.palette) private var p

    init(_ art: String, size: CGFloat = 11) {
        self.art = art
        self.size = size
    }

    var body: some View {
        Text(verbatim: art)
            .font(.system(size: size, design: .monospaced))
            .lineSpacing(1)
            .multilineTextAlignment(.leading)
            .foregroundStyle(p.inkSoft)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

// MARK: - Doodles

enum Doodle: CaseIterable {
    case cordLoop, quarterNote, clickWheel, sparkle, handArrow
}

/// A small one-colour line drawing (rounded 1.75 pt strokes, soft ink).
struct DoodleView: View {
    let doodle: Doodle
    var size: CGFloat = 24
    @Environment(\.palette) private var p

    var body: some View {
        DoodleShape(doodle: doodle)
            .stroke(p.inkSoft, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Paths in a unit square, scaled to the frame.
struct DoodleShape: Shape {
    let doodle: Doodle

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        switch doodle {
        case .sparkle:
            path.move(to: pt(0.5, 0.04))
            path.addQuadCurve(to: pt(0.96, 0.5), control: pt(0.56, 0.44))
            path.addQuadCurve(to: pt(0.5, 0.96), control: pt(0.56, 0.56))
            path.addQuadCurve(to: pt(0.04, 0.5), control: pt(0.44, 0.56))
            path.addQuadCurve(to: pt(0.5, 0.04), control: pt(0.44, 0.44))
            path.closeSubpath()
        case .quarterNote:
            let head = CGRect(x: rect.minX + 0.14 * w, y: rect.minY + 0.68 * h, width: 0.42 * w, height: 0.28 * h)
            path.addEllipse(in: head, transform: .identity)
            path.move(to: pt(0.56, 0.80))
            path.addLine(to: pt(0.56, 0.06))
            path.addQuadCurve(to: pt(0.88, 0.40), control: pt(0.62, 0.26))
        case .clickWheel:
            path.addEllipse(in: rect.insetBy(dx: 0.05 * w, dy: 0.05 * h))
            path.addEllipse(in: CGRect(x: rect.minX + 0.34 * w, y: rect.minY + 0.34 * h,
                                       width: 0.32 * w, height: 0.32 * h))
            for (a, b) in [(pt(0.44, 0.17), pt(0.56, 0.17)), (pt(0.44, 0.83), pt(0.56, 0.83)),
                           (pt(0.17, 0.44), pt(0.17, 0.56)), (pt(0.83, 0.44), pt(0.83, 0.56))] {
                path.move(to: a)
                path.addLine(to: b)
            }
        case .cordLoop:
            path.move(to: pt(0.02, 0.88))
            path.addCurve(to: pt(0.58, 0.60), control1: pt(0.28, 0.98), control2: pt(0.52, 0.86))
            path.addCurve(to: pt(0.36, 0.22), control1: pt(0.66, 0.32), control2: pt(0.44, 0.08))
            path.addCurve(to: pt(0.78, 0.44), control1: pt(0.26, 0.40), control2: pt(0.56, 0.56))
            // The plug.
            path.addRoundedRect(in: CGRect(x: rect.minX + 0.78 * w, y: rect.minY + 0.34 * h,
                                           width: 0.18 * w, height: 0.20 * h),
                                cornerSize: CGSize(width: 0.04 * w, height: 0.04 * h))
        case .handArrow:
            path.move(to: pt(0.06, 0.86))
            path.addQuadCurve(to: pt(0.88, 0.24), control: pt(0.24, 0.14))
            path.move(to: pt(0.62, 0.16))
            path.addLine(to: pt(0.88, 0.24))
            path.addLine(to: pt(0.80, 0.50))
        }
        return path
    }
}

// MARK: - Player

/// A click-wheel music player drawn in the doodle line style: portrait body,
/// a screen with a play mark and two track lines, and a click wheel with a
/// centre button. Symmetric left to right. Decoration only.
struct PlayerIllustration: View {
    /// Adds the "plug in your Y1" line under the drawing.
    var caption: Bool = false
    /// Adds a matched cord and sparkle either side of the player (same size
    /// and height, so the player stays centred).
    var flanked: Bool = false
    @Environment(\.palette) private var p

    /// Design size in points; the shape is drawn on a 56 × 88 grid.
    static let size = CGSize(width: 56, height: 88)

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                if flanked { DoodleView(doodle: .cordLoop, size: EmptyArtView.flankSize) }
                PlayerShape()
                    .stroke(p.inkSoft, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                    .frame(width: Self.size.width, height: Self.size.height)
                if flanked { DoodleView(doodle: .sparkle, size: EmptyArtView.flankSize) }
            }
            if caption {
                Text(verbatim: Ascii.plugInCaption)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(p.inkSoft)
                    .fixedSize()
            }
        }
        .accessibilityHidden(true)
    }
}

/// Paths on a 56 × 88 grid, scaled to the frame.
struct PlayerShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 56, sy = rect.height / 88
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }
        var path = Path()

        // Body (inset so the stroke stays inside the frame).
        path.addRoundedRect(in: box(1, 1, 54, 86), cornerSize: CGSize(width: 11 * sx, height: 11 * sy),
                            style: .continuous)
        // Screen.
        path.addRoundedRect(in: box(8, 8, 40, 30), cornerSize: CGSize(width: 4 * sx, height: 4 * sy),
                            style: .continuous)
        // Play mark and two short track lines.
        path.move(to: pt(14, 15.5))
        path.addLine(to: pt(14, 22.5))
        path.addLine(to: pt(19.5, 19))
        path.closeSubpath()
        path.move(to: pt(24, 16.5)); path.addLine(to: pt(41, 16.5))
        path.move(to: pt(24, 21.5)); path.addLine(to: pt(35, 21.5))
        // Progress bar with a small knob.
        path.move(to: pt(14, 31)); path.addLine(to: pt(42, 31))
        path.addEllipse(in: box(22, 29.25, 3.5, 3.5))

        // Click wheel and its centre button.
        let c = pt(28, 63)
        path.addEllipse(in: CGRect(x: c.x - 16 * sx, y: c.y - 16 * sy, width: 32 * sx, height: 32 * sy))
        path.addEllipse(in: CGRect(x: c.x - 5.5 * sx, y: c.y - 5.5 * sy, width: 11 * sx, height: 11 * sy))
        // Four tiny ticks on the wheel, top/bottom/left/right.
        for (a, b) in [(pt(26.5, 51.5), pt(29.5, 51.5)), (pt(26.5, 74.5), pt(29.5, 74.5)),
                       (pt(16.5, 61.5), pt(16.5, 64.5)), (pt(39.5, 61.5), pt(39.5, 64.5))] {
            path.move(to: a)
            path.addLine(to: b)
        }
        return path
    }
}

// MARK: - Mascot

/// The app-icon mascot (Groove Puff) drawn from the same vector geometry as
/// assets/icon/AppIcon.svg. Both appearances use the sky squircle, as the
/// Dock icon does: day is a black cloud with white eyes and note; night is a
/// white cloud with dark eyes and note, crisp on a dark sidebar.
struct MascotMark: View {
    var size: CGFloat = 20
    @Environment(\.palette) private var p

    static let sky = Color(hex: 0x7CC6F2)
    static let cloudInk = Color(hex: 0x141414)

    var body: some View {
        let night = p.isNight
        let cloud = night ? Color.white : Self.cloudInk
        let detail = night ? Self.cloudInk : Color.white
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / 256, y: canvas.height / 256)
            let squircle = Path(roundedRect: CGRect(x: 8, y: 8, width: 240, height: 240),
                                cornerRadius: 54, style: .continuous)
            context.fill(squircle, with: .color(Self.sky))
            context.fill(Self.cloud, with: .color(cloud))

            // Eyes: centred on the cloud, a slight friendly slant.
            var eyes = context
            eyes.translateBy(x: 134, y: 136)
            eyes.rotate(by: .degrees(-6))
            eyes.translateBy(x: -134, y: -136)
            for cx in [111.0, 157.0] {
                eyes.fill(Path(ellipseIn: CGRect(x: cx - 12.5, y: 115, width: 25, height: 42)), with: .color(detail))
            }

            // The note is tucked half onto the cloud (Option B, matching the app icon).
            var note = context
            note.translateBy(x: -18, y: 30)
            var stem = Path()
            stem.move(to: CGPoint(x: 188, y: 60))
            stem.addLine(to: CGPoint(x: 188, y: 32))
            stem.addLine(to: CGPoint(x: 210, y: 26))
            stem.addLine(to: CGPoint(x: 210, y: 54))
            note.stroke(stem, with: .color(detail),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            for (cx, cy) in [(182.0, 62.0), (204.0, 56.0)] {
                var head = note
                head.translateBy(x: cx, y: cy)
                head.rotate(by: .degrees(-20))
                head.fill(Path(ellipseIn: CGRect(x: -9, y: -7, width: 18, height: 14)), with: .color(detail))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// `M52 156 C36 140 40 112 62 106 C60 80 …` from the icon SVG.
    private static let cloud: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 52, y: 156))
        let curves: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (36, 140, 40, 112, 62, 106), (60, 80, 90, 64, 110, 78), (122, 52, 166, 54, 174, 82),
            (202, 76, 222, 100, 212, 122), (232, 134, 228, 166, 206, 172), (200, 196, 164, 204, 146, 190),
            (128, 206, 92, 202, 84, 182), (64, 186, 46, 172, 52, 156),
        ]
        for c in curves {
            p.addCurve(to: CGPoint(x: c.4, y: c.5), control1: CGPoint(x: c.0, y: c.1),
                       control2: CGPoint(x: c.2, y: c.3))
        }
        p.closeSubpath()
        return p
    }()
}

// MARK: - Empty-state art

/// One line drawing per screen, so no two empty states look alike: the player
/// on Sync, headphones on Listening, a magnifier over a track list on Player,
/// and two stacked copies on Dupes. All share the doodle stroke.
enum EmptyArt: Hashable {
    case player, headphones, scan, twins

    /// Design size in points.
    var size: CGSize {
        switch self {
        case .player: CGSize(width: 56, height: 88)   // PlayerIllustration.size
        case .headphones: CGSize(width: 72, height: 72)
        case .scan: CGSize(width: 76, height: 76)
        case .twins: CGSize(width: 76, height: 76)
        }
    }
}

/// An `EmptyArt` drawing with an optional matched pair of doodles, one either
/// side at the same size and height so the drawing stays dead centre.
struct EmptyArtView: View {
    let art: EmptyArt
    var flanks: (Doodle, Doodle)?
    @Environment(\.palette) private var p

    static let flankSize: CGFloat = 22

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            if let flanks { DoodleView(doodle: flanks.0, size: Self.flankSize) }
            drawing
                .frame(width: art.size.width, height: art.size.height)
            if let flanks { DoodleView(doodle: flanks.1, size: Self.flankSize) }
        }
        .accessibilityHidden(true)
    }

    private var stroke: StrokeStyle {
        StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
    }

    @ViewBuilder
    private var drawing: some View {
        switch art {
        case .player: PlayerShape().stroke(p.inkSoft, style: stroke)
        case .headphones: HeadphonesShape().stroke(p.inkSoft, style: stroke)
        case .scan: ScanShape().stroke(p.inkSoft, style: stroke)
        case .twins: TwinsShape().stroke(p.inkSoft, style: stroke)
        }
    }
}

/// Over-ear headphones with a little note between the cups (on a 72 × 72 grid).
struct HeadphonesShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 72, sy = rect.height / 72
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }
        var path = Path()
        // Headband: outer and inner arcs.
        path.move(to: pt(10, 44))
        path.addCurve(to: pt(62, 44), control1: pt(8, 2), control2: pt(64, 2))
        path.move(to: pt(16, 42))
        path.addCurve(to: pt(56, 42), control1: pt(15, 12), control2: pt(57, 12))
        // Ear cups.
        path.addRoundedRect(in: box(5, 40, 15, 26), cornerSize: CGSize(width: 6 * sx, height: 6 * sy), style: .continuous)
        path.addRoundedRect(in: box(52, 40, 15, 26), cornerSize: CGSize(width: 6 * sx, height: 6 * sy), style: .continuous)
        // Cushion lines.
        path.move(to: pt(20, 45)); path.addLine(to: pt(20, 61))
        path.move(to: pt(52, 45)); path.addLine(to: pt(52, 61))
        // A small note in the middle.
        path.addEllipse(in: box(29, 54, 8, 6))
        path.move(to: pt(37, 57)); path.addLine(to: pt(37, 40))
        path.addQuadCurve(to: pt(43, 47), control: pt(39, 44))
        return path
    }
}

/// A track list with a magnifying glass over it (on a 76 × 76 grid).
struct ScanShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 76, sy = rect.height / 76
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }
        var path = Path()
        // The list card.
        path.addRoundedRect(in: box(4, 6, 52, 60), cornerSize: CGSize(width: 8 * sx, height: 8 * sy), style: .continuous)
        for (i, len) in [CGFloat(30), 22, 26, 16].enumerated() {
            let y = 18 + CGFloat(i) * 11
            path.addEllipse(in: box(12, y - 2, 4, 4))
            path.move(to: pt(21, y)); path.addLine(to: pt(21 + len, y))
        }
        // Magnifier over the lower-right corner.
        path.addEllipse(in: box(38, 36, 24, 24))
        path.move(to: pt(58.5, 56.5)); path.addLine(to: pt(70, 68))
        return path
    }
}

/// Two copies of the same song card, the back one offset (on a 76 × 76 grid).
struct TwinsShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 76, sy = rect.height / 76
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }
        var path = Path()
        // Back card: only the parts not hidden by the front one.
        path.move(to: pt(14, 18))
        path.addLine(to: pt(14, 10))
        path.addQuadCurve(to: pt(20, 4), control: pt(14, 4))
        path.addLine(to: pt(64, 4))
        path.addQuadCurve(to: pt(70, 10), control: pt(70, 4))
        path.addLine(to: pt(70, 52))
        path.addQuadCurve(to: pt(64, 58), control: pt(70, 58))
        path.addLine(to: pt(62, 58))
        // Front card.
        path.addRoundedRect(in: box(6, 18, 56, 54), cornerSize: CGSize(width: 6 * sx, height: 6 * sy), style: .continuous)
        // A note on the front card.
        path.addEllipse(in: box(22, 50, 12, 9))
        path.move(to: pt(34, 54)); path.addLine(to: pt(34, 30))
        path.addQuadCurve(to: pt(44, 40), control: pt(37, 36))
        return path
    }
}
