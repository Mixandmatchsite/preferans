import SwiftUI
import PreferansEngine
import CardGameUI

/// The print uses a 100 x 144 point design grid. Canvas draws directly at the
/// current display scale, including the compact talon and large iPad cards.
struct DeckArtwork: View {
    let card: ProjectedCard
    let size: PlayingCardSize
    let isSelected: Bool
    @Environment(\.deckFace) private var face
    @Environment(\.deckBack) private var back
    @Environment(\.tableTheme) private var theme

    var body: some View {
        let dim = size.dimensions(for: theme.cards)
        let radius = size.cornerRadius(for: theme.cards)
        let shape = RoundedRectangle(cornerRadius: radius)
        Canvas { context, bounds in
            context.scaleBy(x: bounds.width / 100, y: bounds.height / 144)
            if let known = card.knownCard {
                drawFace(known, in: &context)
            } else {
                drawBack(in: &context)
            }
        }
        .frame(width: dim.width, height: dim.height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(isSelected ? theme.accent : .black.opacity(0.18), lineWidth: isSelected ? 2 : 0.6)
        }
    }

    private let paper = Color(red: 1, green: 0.985, blue: 0.93)
    private let black = Color(red: 0.055, green: 0.075, blue: 0.11)
    private let scarlet = Color(red: 0.76, green: 0.045, blue: 0.14)
    private let gold = Color(red: 0.93, green: 0.69, blue: 0.27)
    private let bounds = CGRect(x: 0, y: 0, width: 100, height: 144)

    private func drawFace(_ card: Card, in context: inout GraphicsContext) {
        let bold = face == .largePrint
        let ink = card.suit == .diamonds || card.suit == .hearts ? scarlet : black
        context.fill(Path(bounds), with: .color(bold ? .white : paper))
        for half in 0...1 {
            var c = context
            if half == 1 { flip(&c) }
            let width: CGFloat = card.rank == .ten ? 31 : (bold ? 37 : 29)
            let x: CGFloat = bold ? 21 : 17
            let rank = Text(verbatim: card.rank.symbol)
                .font(.system(size: width, weight: bold ? .heavy : .bold, design: bold ? .rounded : .serif))
                .foregroundColor(ink)
            if card.rank == .ten {
                c.scaleBy(x: 0.78, y: 1)
                c.draw(rank, at: CGPoint(x: x / 0.78, y: 20))
                c.scaleBy(x: 1 / 0.78, y: 1)
            } else {
                c.draw(rank, at: CGPoint(x: x, y: 20))
            }
            pip(card.suit, x: x, y: bold ? 48 : 45, width: bold ? 25 : 21, ink: ink, in: &c)
        }
        if bold {
            pip(card.suit, x: 50, y: 72, width: 37, ink: ink, in: &context)
            return
        }
        switch card.rank {
        case .seven, .eight, .nine, .ten:
            for point in Self.pipPositions(for: card.rank) {
                pip(card.suit, x: point.x, y: point.y, width: 16, ink: ink, in: &context)
            }
        case .ace:
            var rays = context
            rays.translateBy(x: 50, y: 72)
            for _ in 0..<24 {
                rays.fill(Path(CGRect(x: -0.85, y: -30, width: 1.7, height: 5)), with: .color(gold))
                rays.rotate(by: .degrees(15))
            }
            pip(card.suit, x: 50, y: 72, width: 43, ink: ink, in: &context)
            pip(card.suit, x: 50, y: 72, width: 13, ink: paper, in: &context)
        case .jack, .queen, .king:
            court(card, ink: ink, in: &context)
        }
    }

    static func pipPositions(for rank: Rank) -> [CGPoint] {
        let rows: [CGFloat]
        let middle: [CGFloat]
        switch rank {
        case .seven: rows = [25, 72, 119]; middle = [48]
        case .eight: rows = [25, 72, 119]; middle = [48, 96]
        case .nine: rows = [23, 55, 89, 121]; middle = [72]
        case .ten: rows = [23, 55, 89, 121]; middle = [39, 105]
        default: return []
        }
        return rows.flatMap { y in [CGPoint(x: 39, y: y), CGPoint(x: 61, y: y)] }
            + middle.map { CGPoint(x: 50, y: $0) }
    }

    private func flip(_ c: inout GraphicsContext) {
        c.translateBy(x: 100, y: 144)
        c.rotate(by: .degrees(180))
    }

    private func pip(_ suit: Suit, x: CGFloat, y: CGFloat, width: CGFloat, ink: Color, in c: inout GraphicsContext) {
        let symbol: String
        switch suit {
        case .spades: symbol = "suit.spade.fill"
        case .clubs: symbol = "suit.club.fill"
        case .diamonds: symbol = "suit.diamond.fill"
        case .hearts: symbol = "suit.heart.fill"
        }
        var mark = c.resolve(Image(systemName: symbol))
        mark.shading = .color(ink)
        var oriented = c
        oriented.translateBy(x: x, y: y)
        if y > 72 { oriented.rotate(by: .degrees(180)) }
        oriented.draw(mark, in: CGRect(x: -width / 2, y: -width / 2, width: width, height: width))
    }

    /// Two mirrored portraits: a feathered cap, a veil and tiara, or a bearded king.
    private func court(_ card: Card, ink: Color, in c: inout GraphicsContext) {
        let blue = Color(red: 0.08, green: 0.27, blue: 0.48)
        let skin = Color(red: 1, green: 0.84, blue: 0.62)
        let robe = ink == black ? blue : scarlet
        let frame = CGRect(x: 31, y: 13, width: 38, height: 118)
        c.fill(Path(frame), with: .color(black))
        for half in 0...1 {
            var g = c
            if half == 1 { flip(&g) }
            func paint(_ color: Color, _ vertices: [(CGFloat, CGFloat)]) {
                var outline = Path()
                outline.addLines(vertices.map { CGPoint(x: $0.0, y: $0.1) })
                outline.closeSubpath()
                g.fill(outline, with: .color(color))
            }
            paint(robe, [(32, 72), (32, 55), (48, 44), (68, 57), (68, 72)])
            paint(gold, [(32, 55), (38, 51), (65, 72), (55, 72)])
            paint(paper, [(43, 49), (57, 48), (51, 58)])
            paint(skin, [(39, 30), (57, 27), (58, 35), (62, 40), (58, 40), (56, 47), (47, 49), (39, 41)])
            paint(black, [(49, 34), (57, 33), (54, 37)])
            paint(scarlet, [(52, 43), (58, 42), (55, 45)])
            paint(gold, [(34, 30), (45, 28), (43, 42), (38, 48), (34, 44)])
            switch card.rank {
            case .king:
                paint(gold, [(35, 30), (33, 17), (43, 23), (49, 15), (55, 23), (65, 17), (61, 30)])
                paint(robe, [(44, 25), (49, 20), (54, 25), (49, 29)])
                paint(blue, [(43, 37), (50, 44), (58, 45), (54, 54), (48, 49)])
            case .queen:
                paint(paper, [(32, 52), (33, 27), (41, 18), (44, 31), (39, 48)])
                paint(gold, [(36, 30), (49, 15), (62, 30)])
                paint(robe, [(43, 26), (49, 20), (55, 26)])
                g.fill(Path(ellipseIn: CGRect(x: 40, y: 39, width: 5, height: 6)), with: .color(paper))
            default:
                paint(scarlet, [(33, 27), (43, 18), (55, 20), (64, 30), (37, 30)])
                paint(paper, [(43, 28), (53, 17), (66, 15), (59, 22)])
                paint(gold, [(35, 27), (62, 27), (63, 31), (35, 31)])
            }
            pip(card.suit, x: 40, y: 65, width: 10, ink: paper, in: &g)
        }
        c.stroke(Path(frame), with: .color(gold), lineWidth: 1.6)
    }

    private func drawBack(in c: inout GraphicsContext) {
        let ruby = back == .ruby
        let base = ruby ? Color(red: 0.51, green: 0.023, blue: 0.095) : Color(red: 0.025, green: 0.14, blue: 0.32)
        let foil = ruby ? Color(red: 1, green: 0.82, blue: 0.59) : Color(red: 0.66, green: 0.9, blue: 1)
        c.fill(Path(bounds), with: .color(paper))
        let border = Path(roundedRect: bounds.insetBy(dx: 4, dy: 4), cornerRadius: 10)
        c.fill(border, with: .color(base))
        c.clip(to: border)
        var lattice = Path()
        for x in stride(from: -140, through: 240, by: ruby ? 14 : 22) {
            for dx in [-144, 144] {
                lattice.move(to: CGPoint(x: x, y: 0))
                lattice.addLine(to: CGPoint(x: x + dx, y: 144))
            }
        }
        c.stroke(lattice, with: .color(foil.opacity(0.34)), lineWidth: 1.25)
        for inset: CGFloat in [8, 12] {
            c.stroke(Path(roundedRect: bounds.insetBy(dx: inset, dy: inset), cornerRadius: 7),
                     with: .color(foil), lineWidth: inset == 8 ? 2 : 1)
        }
        c.translateBy(x: 50, y: 72)
        let centers: [CGFloat] = ruby ? [-27, 27] : [0]
        for y in centers {
            var medallion = c
            medallion.translateBy(x: 0, y: y)
            let r: CGFloat = ruby ? 23 : 34
            let disc = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
            medallion.fill(disc, with: .color(base))
            medallion.stroke(disc, with: .color(foil), lineWidth: 2)
            for _ in 0..<12 {
                let petal = Path(ellipseIn: CGRect(x: -r * 0.21, y: -r * 0.92, width: r * 0.42, height: r * 0.85))
                medallion.stroke(petal, with: .color(foil), lineWidth: 1.6)
                medallion.rotate(by: .degrees(30))
            }
            medallion.fill(Path(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10)), with: .color(gold))
        }
    }
}
