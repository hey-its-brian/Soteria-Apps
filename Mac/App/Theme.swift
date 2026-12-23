import SwiftUI

/// DECK//OS for the Mac. Colors and proportions come from Soteria's web/style.css.
enum Deck {
    static let bg = Color(hex: 0x07070D), panel = Color(hex: 0x0D0F1C), panelHi = Color(hex: 0x171A30), line = Color(hex: 0x2A3050)
    static let text = Color(hex: 0xD8E1F0), dim = Color(hex: 0x5F6884), label = Color(hex: 0x8E98B5)
    static let cyan = Color(hex: 0x00F0FF), pink = Color(hex: 0xFF2A6D), yellow = Color(hex: 0xF3E600), green = Color(hex: 0x39FF14)
    static let danger = Color(hex: 0xFF3B3B), live = Color(hex: 0x4FC3F7)

    /// The accent picked in Soteria's settings, and its partner.
    static func accents(_ n: Int) -> (Color, Color) {
        switch n {
        case 1: (pink, cyan)
        case 2: (yellow, pink)
        case 3: (green, yellow)
        default: (cyan, pink)
        }
    }

    static func disp(_ size: CGFloat) -> Font { .custom("Orbitron", fixedSize: size) }
    static func mono(_ size: CGFloat) -> Font { .custom("Share Tech Mono", fixedSize: size) }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Level {
    var color: Color {
        switch self {
        case .ok: Deck.green
        case .live: Deck.live
        case .warn: Deck.yellow
        case .bad: Deck.danger
        case .off: Deck.dim
        }
    }
}

/// The panel with its top left and bottom right corners cut off.
struct Cut: InsettableShape {
    var corner: CGFloat = 10
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        return Path { p in
            p.addLines([
                CGPoint(x: r.minX + corner, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY - corner),
                CGPoint(x: r.maxX - corner, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY + corner),
            ])
            p.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> Cut { Cut(corner: corner, inset: inset + amount) }
}

struct DeckButton: ButtonStyle {
    var accent = Deck.cyan
    var primary = false

    func makeBody(configuration: Configuration) -> some View { Look(configuration: configuration, accent: accent, primary: primary) }

    private struct Look: View {
        let configuration: Configuration
        let accent: Color
        let primary: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(Deck.disp(11))
                .foregroundStyle(hover ? accent : Deck.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 28)
                .background(configuration.isPressed ? Deck.panelHi : primary ? accent.opacity(0.2) : Deck.panel, in: Cut(corner: 7))
                .overlay(Cut(corner: 7).strokeBorder(hover || primary ? accent : Deck.line, lineWidth: 1.5))
                .contentShape(Cut(corner: 7))
                .onHover { hover = $0 }
        }
    }
}
