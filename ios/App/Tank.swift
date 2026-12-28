import SwiftUI

/// The cover of a game that is on its way. Gray at first, it fills with color from below like a tank with water,
/// and small containers fall into it as long as something comes.
struct Tank<Cover: View>: View {
    /// From 0 to 1. Nil if nothing is on its way.
    let level: Double?
    var corner: CGFloat = 14
    /// How far above the cover the containers appear. Nil for a small cover: they would only be dots there.
    var sky: CGFloat?
    @ViewBuilder let cover: Cover
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        cover
            .saturation(level == nil ? 1 : 0)
            .overlay(Color.black.opacity(level == nil ? 0 : 0.45))
            .overlay {
                if let level {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in
                        Water(level: level, time: calm ? 0 : timeline.date.timeIntervalSinceReferenceDate, cover: cover)
                    }
                    .animation(.easeOut(duration: 1), value: level)
                    .transition(.opacity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .overlay {
                if let level, let sky, !calm {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                        Rain(level: level, sky: sky, time: timeline.date.timeIntervalSinceReferenceDate)
                    }
                    .animation(.easeOut(duration: 1), value: level)
                    .padding(.top, -sky).allowsHitTesting(false).accessibilityHidden(true).transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.5), value: level == nil)
    }
}

/// The part of the cover that has come already, and the line of light on top of it.
private struct Water<Cover: View>: View, Animatable {
    var level: Double
    let time: Double
    let cover: Cover

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        cover
            .mask { Surface(level: level, time: time, open: false) }
            // Another wave behind it. Over the cover it would take the color away again.
            .background { Surface(level: min(level * 1.02 + 0.02, 1), time: time * 0.8 + 2, open: false).fill(Color.brand.opacity(level < 1 ? 0.35 : 0)) }
            .overlay {
                Surface(level: level, time: time, open: true).stroke(Color.brand, lineWidth: 2.5)
                    .shadow(color: .brand, radius: 6).opacity(level < 0.995 ? 1 : 0)
            }
    }
}

/// Everything below a waving line, or only the line itself.
private struct Surface: Shape {
    let level, time: Double
    let open: Bool

    func path(in rect: CGRect) -> Path {
        // Flat when the tank is empty or full.
        let height = min(rect.height * 0.035, 7) * min(1, level * 12, (1 - level) * 12)
        let middle = rect.maxY - rect.height * level
        var path = Path()
        for step in 0...40 {
            let way = Double(step) / 40
            let y = middle + height * (sin(way * 7 + time * 2.4) + 0.5 * sin(way * 13 - time * 1.7))
            let point = CGPoint(x: rect.minX + rect.width * way, y: y)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        if !open {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// Containers of all colors fall into the tank and leave rings on the water.
private struct Rain: View, Animatable {
    var level: Double
    let sky: Double
    let time: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let water = sky + (size.height - sky) * (1 - level)
            for number in 0..<9 {
                let turn = time / (1.7 + Self.chance(number, 1)) + Self.chance(number, 2), round = Int(turn.rounded(.down)), way = turn - Double(round)
                let x = size.width * (0.1 + 0.8 * Self.chance(number, round)), side = 7 + 5 * Self.chance(number, round + 7)
                let paint = Paint.all[abs(number + round) % Paint.all.count]
                if way < 0.7 {
                    let fall = way / 0.7, y = -side + (water + side) * fall * fall
                    // It comes out of nothing and goes under.
                    context.opacity = min(1, fall * 6, max(0, (water - y) / side + 0.4))
                    Self.container(context, CGPoint(x: x, y: y), side, paint)
                } else {
                    let ring = (way - 0.7) / 0.3, width = side * (0.8 + 2.2 * ring)
                    context.opacity = (1 - ring) * 0.8
                    context.stroke(Path(ellipseIn: CGRect(x: x - width, y: water - width * 0.22, width: width * 2, height: width * 0.44)), with: .color(.white), lineWidth: 1.5)
                }
            }
        }
    }

    /// Three sides of a box, as in the logo.
    private static func container(_ context: GraphicsContext, _ middle: CGPoint, _ side: Double, _ paint: Paint) {
        func face(_ points: (Double, Double)...) -> Path {
            var path = Path()
            path.addLines(points.map { CGPoint(x: middle.x + $0.0 * side, y: middle.y + $0.1 * side) })
            path.closeSubpath()
            return path
        }
        context.fill(face((0, -1), (0.87, -0.5), (0, 0), (-0.87, -0.5)), with: .color(paint.pale))
        context.fill(face((-0.87, -0.5), (0, 0), (0, 1), (-0.87, 0.5)), with: .color(paint.field))
        let right = face((0.87, -0.5), (0, 0), (0, 1), (0.87, 0.5))
        context.fill(right, with: .color(paint.field))
        context.fill(right, with: .color(.black.opacity(0.35)))
    }

    /// Always the same for the same numbers, from 0 to 1.
    private static func chance(_ a: Int, _ b: Int) -> Double {
        var mark = UInt64(bitPattern: Int64(a &* 7919 &+ b &* 104_729 &+ 17))
        mark = (mark ^ (mark >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mark = (mark ^ (mark >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((mark ^ (mark >> 31)) % 10_000) / 10_000
    }
}

/// A line of light runs around the cover while the archive is unpacked.
struct Ring: View {
    /// From 0 to 1.
    let share: Double
    var corner: CGFloat = 14

    var body: some View {
        RoundedRectangle(cornerRadius: corner + 5).inset(by: -5)
            .trim(from: 0, to: share).stroke(Color.brand, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .shadow(color: .brand.opacity(0.8), radius: 6)
            .animation(.easeOut(duration: 0.4), value: share)
            .accessibilityHidden(true)
    }
}

/// How much has come, as wide as the button that was pressed for it.
struct Bar: View {
    /// From 0 to 1, or nil while nobody knows.
    let share: Double?
    let text: String
    var tint = Color.brand
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        label(.white)
            .background(Color.white.opacity(0.16))
            .overlay {
                // The letters change their color where the light has come.
                label(.ink).background {
                    tint.overlay {
                        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { timeline in shine(timeline.date.timeIntervalSinceReferenceDate) }
                    }
                }
                .mask(alignment: .leading) { GeometryReader { Rectangle().frame(width: $0.size.width * (share ?? 0)) } }
                .accessibilityHidden(true)
            }
            .animation(.easeOut(duration: 1), value: share)
            .clipShape(Capsule.round)
    }

    private func label(_ color: Color) -> some View {
        Text(text).font(.heading).monospacedDigit().lineLimit(1).foregroundStyle(color).contentTransition(.numericText())
            // Faster than the light: new numbers come twice a second.
            .animation(.easeOut(duration: 0.2), value: text)
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
    }

    private func shine(_ time: Double) -> some View {
        GeometryReader { place in
            let width = place.size.width, way = calm ? 0 : (time / 2.2).truncatingRemainder(dividingBy: 1)
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.45), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: 90).offset(x: -90 + (width + 90) * way)
        }
    }
}
