import SwiftUI

/// Behind everything at night: clouds of light, stars that pass by slowly, and a planet that rises in the corner.
/// The clouds and the planet take the color of the game.
struct Sky: View {
    let color: Color
    /// Nobody sees it now, so it must not heat the phone.
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Canvas(opaque: true) { context, size in Self.clouds(context, size, color) }.id(color).transition(.opacity)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || calm)) { timeline in
                Canvas { context, size in Self.stars(context, size, timeline.date.timeIntervalSinceReferenceDate) }
            }
            Canvas { context, size in Self.planet(context, size, color) }.id(color).transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.8), value: color)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private static func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Clouds

    private static func clouds(_ context: GraphicsContext, _ size: CGSize, _ color: Color) {
        var context = context
        let dark = Gradient(colors: [Color(rgb: 0x04020C), Color(rgb: 0x0B0722), Color(rgb: 0x1A0F3C)])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(dark, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        context.blendMode = .plusLighter
        cloud(context, size, x: 0.52, y: 0.50, radius: 0.62, height: 0.30, Color(rgb: 0x5B36E8), 0.34)
        cloud(context, size, x: 0.30, y: 0.72, radius: 0.34, height: 0.45, Color(rgb: 0x0E7FB8), 0.20)
        cloud(context, size, x: 0.80, y: 0.30, radius: 0.42, height: 0.50, color, 0.26)
        cloud(context, size, x: 0.62, y: 0.44, radius: 0.26, height: 0.34, color, 0.20)
    }

    /// Lies across the sky and has no edge.
    private static func cloud(_ context: GraphicsContext, _ size: CGSize, x: Double, y: Double, radius: Double, height: Double, _ color: Color, _ light: Double) {
        var context = context
        context.translateBy(x: x * size.width, y: y * size.height)
        context.rotate(by: .radians(-0.4))
        context.scaleBy(x: 1, y: height)
        let stops = (0...8).map { step in
            let way = Double(step) / 8
            return Gradient.Stop(color: color.opacity(light * pow(1 - way * way, 2.2)), location: way)
        }
        let radius = radius * size.width
        context.fill(circle(0, 0, radius), with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: radius))
    }

    // MARK: Stars

    private static func stars(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        for star in Star.all {
            let x = star.x(time) * size.width, y = star.y * size.height, light = star.light(time)
            let color = star.hue == .warm ? Color(rgb: 0xFFD9B0) : star.hue == .blue ? Color(rgb: 0xBFD4FF) : .white
            if star.near > 0.55 {
                let glow = Gradient(stops: [
                    .init(color: color.opacity(0.45 * light), location: 0), .init(color: color.opacity(0.12 * light), location: 0.35),
                    .init(color: color.opacity(0), location: 1),
                ])
                let radius = star.radius * 7
                context.fill(circle(x, y, radius), with: .radialGradient(glow, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius))
            }
            if star.near > 0.8 {
                let long = star.radius * 9 * light
                for (dx, dy) in [(long, 0.45), (0.45, long)] {
                    var ray = Path()
                    ray.addLines([CGPoint(x: x - dx, y: y), CGPoint(x: x, y: y - dy), CGPoint(x: x + dx, y: y), CGPoint(x: x, y: y + dy)])
                    ray.closeSubpath()
                    context.fill(ray, with: .color(color.opacity(0.7 * light)))
                }
            }
            context.fill(circle(x, y, star.radius), with: .color(color.opacity(light)))
        }
        if let star = FallingStar(time) {
            let head = CGPoint(x: star.head.x * size.width, y: star.head.y * size.height)
            let tail = CGPoint(x: star.tail.x * size.width, y: star.tail.y * size.height)
            var way = Path()
            way.move(to: tail)
            way.addLine(to: head)
            let light = Gradient(colors: [.white.opacity(0), .white.opacity(0.95 * star.light)])
            context.stroke(way, with: .linearGradient(light, startPoint: tail, endPoint: head), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }

    // MARK: The planet

    private static func planet(_ context: GraphicsContext, _ size: CGSize, _ color: Color) {
        let x = 0.86 * size.width, y = 1.62 * size.height, radius = 0.98 * size.height
        let air = Gradient(stops: [
            .init(color: color.opacity(0.55), location: 0), .init(color: color.opacity(0.26), location: 0.18), .init(color: color.opacity(0), location: 1),
        ])
        context.fill(circle(x, y, radius * 1.22), with: .radialGradient(air, center: CGPoint(x: x, y: y), startRadius: radius * 0.96, endRadius: radius * 1.22))
        context.fill(circle(x, y, radius), with: .color(Color(rgb: 0x06040F)))
        // Light comes from the left above.
        let day = Gradient(stops: [
            .init(color: color.opacity(0), location: 0.80), .init(color: color.opacity(0.22), location: 0.93), .init(color: color, location: 1),
        ])
        context.fill(circle(x, y, radius), with: .radialGradient(day, center: CGPoint(x: x + 0.06 * radius, y: y + 0.10 * radius), startRadius: 0, endRadius: radius * 1.116))
    }
}
