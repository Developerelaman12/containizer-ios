import SwiftUI

/// The opening: the container from the logo drops in, spins and opens, and the blocks inside build the name.
/// A tap skips it. With less motion chosen in the settings of iOS it ends at once.
struct Intro: View {
    let end: () -> Void
    @State private var clock = MovieClock()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = clock.time(at: timeline.date)
            Canvas(opaque: false) { context, size in IntroMovie.shared.draw(&context, size, time) }
                .opacity(1 - IntroMovie.part(time, IntroMovie.hold, IntroMovie.end))
                .onChange(of: still || time >= IntroMovie.end, initial: true) { _, over in if over { end() } }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(perform: end)
        .accessibilityHidden(true)
    }
}

/// The phone is busy while it opens the app. Every picture moves the movie by a moment at most, so none of it is lost.
@MainActor
private final class MovieClock {
    /// The first moment is black, like the launch screen, which iOS is still taking away.
    private var time = -0.3
    private var last: Date?

    /// Asked again for the same date, it gives the same time.
    func time(at date: Date) -> Double {
        if let last, date > last { time += min(date.timeIntervalSince(last), 0.05) }
        last = max(date, last ?? date)
        return time
    }
}

/// Mixed by hand: many colors are mixed for every frame.
private struct Tint {
    var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }
    init(_ rgb: UInt32) { self.init(Double(rgb >> 16 & 0xff) / 255, Double(rgb >> 8 & 0xff) / 255, Double(rgb & 0xff) / 255) }

    func to(_ other: Tint, _ x: Double) -> Tint { Tint(r + (other.r - r) * x, g + (other.g - g) * x, b + (other.b - b) * x) }
    func color(_ alpha: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(alpha) }

    static let white = Tint(1, 1, 1), black = Tint(0, 0, 0), cyan = Tint(0x00D9ED), blue = Tint(0x0050FF)
    static let names = [Tint(0xFF6B9D), Tint(0x8D9BFF), Tint(0x2ED3B0), Tint(0xFF8147), Tint(0xFFD43B)]
}

/// Draws any moment of the opening.
@MainActor
private final class IntroMovie {
    static let shared = IntroMovie()

    // Moments of the movie, in seconds.
    static let landed = 0.42, doors = 1.3, burst = 1.45, sweep = 2.5, hold = 3.3, end = 3.65

    /// How far `t` is between two moments, from 0 to 1.
    nonisolated static func part(_ t: Double, _ from: Double, _ to: Double) -> Double { max(0, min((t - from) / (to - from), 1)) }
    private static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    private static func mix(_ a: Double, _ b: Double, _ x: Double) -> Double { a + (b - a) * x }
    /// Stops a little past the end and comes back.
    private static func overshoot(_ x: Double) -> Double { 1 + 2.2 * pow(x - 1, 3) + 1.2 * pow(x - 1, 2) }

    private static let letters: [Character: String] = [
        "C": "####,#...,#...,#...,####", "O": "####,#..#,#..#,#..#,####", "N": "#...#,##..#,#.#.#,#..##,#...#",
        "T": "###,.#.,.#.,.#.,.#.", "A": "####,#..#,####,#..#,#..#", "I": "#,#,#,#,#", "Z": "####,...#,.##.,#...,####",
        "E": "####,#...,###.,#...,####", "R": "####,#..#,####,#.#.,#..#",
    ]

    /// One block of the name: its place in blocks from the middle, and a random way there.
    private struct Block {
        let x, y: Double
        let color: Tint
        let start, length, sideX, sideY, near, turnX, turnY: Double
    }

    /// The same numbers every time, unlike those of the system.
    private struct Dice {
        var state: UInt64
        mutating func roll(_ from: Double, _ to: Double) -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return from + (to - from) * Double(state >> 40) / Double(1 << 24)
        }
    }

    private let columns: Int
    private let blocks: [Block]
    private let rays: [(angle: Double, width: Double, delay: Double)]

    // The current camera and the turn of the object being drawn.
    private var middle = CGPoint.zero
    private var focus = 1.0, atX = 0.0, atY = 0.0, atZ = 0.0
    private var sinX = 0.0, cosX = 1.0, sinY = 0.0, cosY = 1.0

    private init() {
        var dice = Dice(state: 11)
        var cells: [(x: Int, y: Int, letter: Int)] = []
        var left = 0
        for (index, letter) in "CONTAINIZER".enumerated() {
            let rows = Self.letters[letter]!.split(separator: ",")
            for (y, row) in rows.enumerated() {
                for (x, mark) in row.enumerated() where mark == "#" { cells.append((left + x, y, index)) }
            }
            left += rows[0].count + 1
        }
        let columns = left - 1
        self.columns = columns
        blocks = cells.map { cell in
            Block(
                x: Double(cell.x) - Double(columns - 1) / 2, y: Double(cell.y) - 2, color: Tint.names[cell.letter % Tint.names.count],
                start: Self.burst + dice.roll(0, 0.35), length: dice.roll(0.6, 0.85), sideX: dice.roll(-1, 1), sideY: dice.roll(-1, 1),
                near: dice.roll(0.6, 1.65), turnX: dice.roll(-5, 5), turnY: dice.roll(-5, 5)
            )
        }
        rays = (0..<9).map { _ in (dice.roll(0, 2 * .pi), dice.roll(0.4, 1.4), dice.roll(0, 0.18)) }
    }

    private func place(_ x: Double, _ y: Double, _ z: Double, _ turnX: Double, _ turnY: Double) {
        (atX, atY, atZ) = (x, y, z)
        (sinX, cosX, sinY, cosY) = (sin(turnX), cos(turnX), sin(turnY), cos(turnY))
    }

    private func turned(_ x: Double, _ y: Double, _ z: Double) -> (x: Double, y: Double, z: Double) {
        let depth = z * cosY - x * sinY
        return (x * cosY + z * sinY, y * cosX - depth * sinX, y * sinX + depth * cosX)
    }

    /// Where a point of the object is on the screen.
    private func point(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
        let p = turned(x, y, z)
        let k = focus / max(focus * 0.05, focus + atZ + p.z)
        return CGPoint(x: middle.x + (atX + p.x) * k, y: middle.y + (atY + p.y) * k)
    }

    private struct Side { let index: Int; let light: Double; let corners: [CGPoint] }

    /// Sides of a box that are turned to the viewer or away from it.
    private func sides(_ x: Double, _ y: Double, _ z: Double, front: Bool) -> [Side] {
        (0..<6).compactMap { index in
            let sign = index % 2 == 0 ? -1.0 : 1.0, axis = index / 2
            let normal = turned(axis == 0 ? sign : 0, axis == 1 ? sign : 0, axis == 2 ? sign : 0)
            let size = axis == 0 ? x : axis == 1 ? y : z
            let along = normal.x * (atX + normal.x * size) + normal.y * (atY + normal.y * size) + normal.z * (atZ + normal.z * size + focus)
            guard (along < 0) == front else { return nil }
            let light = max(0, min(0.5 + 0.5 * (-0.35 * normal.x - 0.75 * normal.y - 0.55 * normal.z), 1))
            let corners: [CGPoint]
            switch axis {
            case 0: corners = [point(sign * x, -y, -z), point(sign * x, -y, z), point(sign * x, y, z), point(sign * x, y, -z)]
            case 1: corners = [point(-x, sign * y, -z), point(x, sign * y, -z), point(x, sign * y, z), point(-x, sign * y, z)]
            default: corners = [point(-x, -y, sign * z), point(x, -y, sign * z), point(x, y, sign * z), point(-x, y, sign * z)]
            }
            return Side(index: index, light: light, corners: corners)
        }
    }

    private func shape(_ corners: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(corners)
        path.closeSubpath()
        return path
    }

    func draw(_ context: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let w = size.width, h = size.height
        middle = CGPoint(x: w / 2, y: h / 2)
        focus = w
        let all = Path(CGRect(origin: .zero, size: size))
        context.fill(all, with: .color(.black))
        let sky = Gradient(colors: [Tint(0x06262E).color(Self.part(t, 0, 0.6)), .clear])
        context.fill(all, with: .radialGradient(sky, center: CGPoint(x: w / 2, y: h * 0.45), startRadius: 0, endRadius: w * 0.6))

        let up = Self.smooth(Self.part(t, 1.75, 2.35))
        let unit = h * Self.mix(0.27, 0.2, up)
        let fall = Self.part(t, 0, Self.landed)
        // Falls faster and faster, then jumps once.
        let hop = Self.part(t, Self.landed, Self.landed + 0.34)
        let y = t < Self.landed ? -h * 0.95 * (1 - fall * fall) : -h * 0.07 * 4 * hop * (1 - hop) - h * 0.17 * up
        glow(context, size, t, y)

        func spin(_ at: Double) -> Double { 0.85 - 2 * .pi * (1 - Self.smooth(Self.part(at, 0.1, 1.35))) }
        func tilt(_ at: Double) -> Double { 0.38 + 0.35 * sin(.pi * Self.part(at, 0.3, 1.3)) }
        let strength = Self.part(t, 0.4, 0.6) * (1 - Self.part(t, 1.2, 1.6))
        if strength > 0 {
            for k in stride(from: 5.0, through: 1, by: -1) {
                place(0, y, 0, tilt(t - k * 0.03), spin(t - k * 0.03))
                echo(context, unit * (1 + 0.13 * k), 0.32 * strength / k)
            }
        }
        let open = Self.smooth(Self.part(t, Self.doors, Self.doors + 0.25)) * (1 - Self.smooth(Self.part(t, 2.0, 2.35)))
        place(0, y, 0, tilt(t), spin(t))
        beams(context, size, t, from: point(unit, 0, 0))
        container(context, unit, open)
        let door = turned(unit, 0, 0)
        let from = (x: door.x, y: y + door.y, z: door.z)

        // Blocks that have arrived are behind the ones that still fly.
        for block in blocks where t >= block.start + block.length { draw(block, context, size, t, from) }
        for block in blocks where t >= block.start && t < block.start + block.length { draw(block, context, size, t, from) }
    }

    /// Light on the floor under the container, brighter when it lands.
    private func glow(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ y: Double) {
        let near = max(0, min(1 + y / size.height, 1))
        let flash = Self.part(t, Self.landed - 0.03, Self.landed) * (1 - Self.part(t, Self.landed, Self.landed + 0.5))
        let radius = size.height * (0.42 + 0.35 * flash)
        let alpha = max(0, min(near * (0.45 + 0.55 * flash) * (1 - 0.6 * Self.part(t, 1.7, 2.3)), 1))
        var floor = context
        floor.translateBy(x: size.width / 2, y: size.height * 0.8)
        floor.scaleBy(x: 1, y: 0.13)
        let light = Gradient(colors: [Tint.cyan.to(.white, flash).color(alpha), Tint.cyan.color(0.3 * alpha), .clear])
        floor.fill(
            Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(light, center: .zero, startRadius: 0, endRadius: radius)
        )
    }

    private func echo(_ context: GraphicsContext, _ unit: Double, _ alpha: Double) {
        for front in [false, true] {
            for side in sides(unit, unit * 0.44, unit * 0.44, front: front) {
                let path = shape(side.corners)
                context.fill(path, with: .color(Tint.cyan.color(alpha * 0.18)))
                context.stroke(path, with: .color(Tint.cyan.color(alpha)), lineWidth: 1.6)
            }
        }
    }

    private func container(_ context: GraphicsContext, _ unit: Double, _ open: Double) {
        let h = unit * 0.44
        for front in [false, true] {
            for side in sides(unit, h, h, front: front) {
                let path = shape(side.corners), doorway = side.index == 1
                if doorway {
                    // The inside shines through the open doors.
                    context.fill(path, with: .color(Tint.cyan.to(.white, 0.6 * open).color(0.12 + 0.8 * open)))
                } else {
                    let alpha = front ? 0.35 + 0.4 * side.light : 0.16
                    let glass = Gradient(colors: [Tint.cyan.to(.white, side.light * 0.7).color(alpha), Tint.cyan.to(.blue, 0.75).color(alpha)])
                    context.fill(path, with: .linearGradient(glass, startPoint: side.corners[0], endPoint: side.corners[2]))
                }
                edge(context, path, front ? 1 : 0.3)
                // Ribs, as on a real container.
                guard front, side.index > 1 else { continue }
                let sign = side.index % 2 == 0 ? -h : h
                var ribs = Path()
                for i in 1...9 {
                    let x = Self.mix(-unit, unit, Double(i) / 10)
                    ribs.move(to: side.index / 2 == 1 ? point(x, sign, -h) : point(x, -h * 0.86, sign))
                    ribs.addLine(to: side.index / 2 == 1 ? point(x, sign, h) : point(x, h * 0.86, sign))
                }
                context.stroke(ribs, with: .color(.white.opacity(0.3)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
        }
        let angle = open * 2
        for sign in [-1.0, 1] {
            let x = unit + h * sin(angle), z = sign * h * (1 - cos(angle))
            let path = shape([point(unit, -h, sign * h), point(x, -h, z), point(x, h, z), point(unit, h, sign * h)])
            context.fill(path, with: .color(Tint.cyan.to(.blue, 0.45).color(0.55)))
            edge(context, path, 1)
        }
    }

    /// A bright line with a soft light around it.
    private func edge(_ context: GraphicsContext, _ path: Path, _ alpha: Double) {
        context.stroke(path, with: .color(Tint.cyan.color(0.16 * alpha)), lineWidth: 8)
        context.stroke(path, with: .color(Tint(0xB8F8FF).color(0.9 * alpha)), lineWidth: 1.6)
    }

    /// Beams from the opening doors.
    private func beams(_ context: GraphicsContext, _ size: CGSize, _ t: Double, from: CGPoint) {
        for ray in rays {
            let x = Self.part(t, Self.doors + 0.05 + ray.delay, Self.doors + 0.5 + ray.delay)
            if x <= 0 || x >= 1 { continue }
            let far = size.width * (0.25 + x), near = size.width * 0.8 * x * x, spread = 0.02 + 0.05 * ray.width
            func at(_ angle: Double, _ length: Double) -> CGPoint { CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length) }
            let alpha = 0.75 * (1 - x)
            let light = Gradient(colors: [Color.white.opacity(alpha), Tint.cyan.color(alpha), Tint.blue.color(alpha)])
            context.fill(
                shape([at(ray.angle, near), at(ray.angle - spread, far), at(ray.angle + spread, far)]),
                with: .radialGradient(light, center: from, startRadius: 0, endRadius: far)
            )
        }
    }

    private func draw(_ block: Block, _ context: GraphicsContext, _ size: CGSize, _ t: Double, _ from: (x: Double, y: Double, z: Double)) {
        let step = size.width * 0.72 / Double(columns), textY = size.height * 0.2
        let way = Self.part(t, block.start, block.start + block.length)
        let s = Self.overshoot(way)
        let a = (1 - s) * (1 - s), b = 2 * s * (1 - s), c = s * s
        let x = a * from.x + b * block.sideX * size.width * 0.75 + c * block.x * step
        let y = a * from.y + b * block.sideY * size.height * 0.9 + c * (textY + block.y * step)
        let z = a * from.z - b * block.near * focus
        place(x, y, z, block.turnX * (1 - s), block.turnY * (1 - s))

        let wave = t - Self.sweep - (block.x / Double(columns) + 0.5) * 0.4
        let shine = max(0, min(1 - abs(wave - 0.08) / 0.12, 1))
        let color = block.color.to(.cyan, Self.smooth(Self.part(wave, 0, 0.16))).to(.white, shine)
        let half = step * 0.46 * (0.3 + 0.7 * Self.part(way, 0, 0.3)) * (1 + 0.25 * shine)
        for side in sides(half, half, half, front: true) {
            let lit = side.light > 0.6 ? color.to(.white, (side.light - 0.6) * 0.8) : Tint.black.to(color, min(0.25 + side.light * 1.25, 1))
            context.fill(shape(side.corners), with: .color(lit.color()))
        }
        // Reflection on the floor.
        guard way == 1 else { return }
        let bottom = middle.y + textY + step * 2.9, top = 2 * bottom - (middle.y + y) - half
        let alpha = 0.16 * max(0, min(1 - (top - bottom) / (step * 5), 1))
        context.fill(Path(CGRect(x: middle.x + x - half, y: top, width: half * 2, height: half * 2)), with: .color(color.color(alpha)))
    }
}
