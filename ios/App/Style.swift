import CoreText
import SwiftUI
import UIKit

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xff) / 255, green: Double(rgb >> 8 & 0xff) / 255, blue: Double(rgb & 0xff) / 255)
    }

    static let ink = Color(rgb: 0x0B0710)
    /// The color of the logo.
    static let brand = Color(rgb: 0x00D9ED)
    /// Tools over a game.
    static let panel = Color.ink.opacity(0.95)
}

private struct NightKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Stars are behind the screen.
    var night: Bool {
        get { self[NightKey.self] }
        set { self[NightKey.self] = newValue }
    }
}

/// The color of text and lines on the background: dark on the bright colors of the day, white at night.
struct Line: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.night ? .white : .ink }
}

extension ShapeStyle where Self == Line { static var line: Line { Line() } }

/// Every game gets one of these as its screen color, and the pale one behind its cover.
struct Paint {
    let field, pale: Color

    static let all = [
        Paint(field: Color(rgb: 0xFF6B9D), pale: Color(rgb: 0xFFE1EB)),
        Paint(field: Color(rgb: 0x8D9BFF), pale: Color(rgb: 0xDFE3FF)),
        Paint(field: Color(rgb: 0x2ED3B0), pale: Color(rgb: 0xC9FFF2)),
        Paint(field: Color(rgb: 0xFF8147), pale: Color(rgb: 0xFFE0CF)),
        Paint(field: Color(rgb: 0xFFD43B), pale: Color(rgb: 0xFFF5C9)),
    ]
}

extension Game {
    /// Depends only on the game itself, so the color stays when other games come and go.
    var paint: Paint { Paint.all[Int(mark % UInt64(Paint.all.count))] }
    var letter: String { String(title.prefix(1)).uppercased() }
}

extension Font {
    static let title = face(.display, 30)
    static let heading = face(.semibold, 17)
    static let text = face(.regular, 16)
    static let strong = face(.semibold, 16)

    static func face(_ face: Face, _ size: CGFloat) -> Font { Font(UIFont.face(face, size) as CTFont) }
}

/// Every font is one file with all its weights.
enum Face {
    case regular, semibold, bold
    /// For titles.
    case display
    /// For the name in the opening.
    case logo

    fileprivate var name: String { self == .logo ? "Unbounded-Regular" : "Onest-Regular" }
    fileprivate var weight: Int {
        switch self {
        case .regular: return 400
        case .semibold, .display: return 600
        case .bold, .logo: return 700
        }
    }
}

extension UIFont {
    static func face(_ face: Face, _ size: CGFloat) -> UIFont {
        let weights = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
        let weight = 0x7767_6874 // "wght"
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: [.name: face.name, weights: [weight: face.weight]]), size: size)
    }
}

extension Capsule {
    /// With true half circles at the ends. The usual ones are flatter, and a line around them gets a step.
    static let round = Capsule(style: .circular)
}

/// A pill. Filled ones carry the main action of the screen.
struct Pill: ButtonStyle {
    var filled = true
    /// Nil for the color of text on the background.
    var tint: Color?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.night) private var night

    func makeBody(configuration: Configuration) -> some View {
        let tint = tint ?? (night ? .white : .ink)
        let line = enabled ? tint : tint.opacity(0.55)
        let solid = filled && enabled
        configuration.label
            .font(filled ? .heading : .strong).lineLimit(1).fixedSize()
            .foregroundStyle(!solid ? line : night ? Color.ink : .white)
            .padding(.horizontal, 26).frame(minHeight: 50)
            .background(solid ? tint : Color.clear, in: Capsule.round)
            .overlay(Capsule.round.strokeBorder(line, lineWidth: 2))
            .contentShape(Capsule.round)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A small pill, for one choice of many.
struct Chip: ButtonStyle {
    var chosen = false
    /// Nil for the color of text on the background.
    var tint: Color?
    @Environment(\.night) private var night

    func makeBody(configuration: Configuration) -> some View {
        let tint = tint ?? (night ? .white : .ink)
        configuration.label
            .font(.strong).lineLimit(1).fixedSize()
            .foregroundStyle(!chosen ? tint : tint == .white ? Color.ink : .white)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(chosen ? tint : Color.clear, in: Capsule.round)
            .overlay(Capsule.round.strokeBorder(tint, lineWidth: 2))
            .contentShape(Capsule.round)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A button over a game. Chosen ones are bright.
struct Key: ButtonStyle {
    var chosen = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.face(.bold, 14)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(chosen ? Color.black : Color.white)
            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 48)
            .background(chosen ? Color.brand : Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The container from the logo, without the name.
struct Mark: View {
    let color: Color

    private static let lines: [[(Double, Double)]] = [
        [(341, 432), (624, 459), (624, 732), (340, 710), (341, 432)], [(481, 446), (480, 721)], [(341, 579), (624, 593)],
        [(341, 432), (702, 318)], [(650, 458), (838, 383), (691, 285), (948, 285), (948, 618), (624, 732)], [(624, 600), (948, 483)],
    ]

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 670, size.height / 500)
            let left = (size.width - 670 * scale) / 2, top = (size.height - 500 * scale) / 2
            var path = Path()
            for line in Self.lines {
                path.addLines(line.map { CGPoint(x: left + ($0.0 - 310) * scale, y: top + ($0.1 - 258) * scale) })
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 16 * scale, lineCap: .square))
        }
        .accessibilityHidden(true)
    }
}
