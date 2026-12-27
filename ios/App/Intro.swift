import CoreText
import SwiftUI
import UIKit

/// The opening: a point of light draws the logo, the drawing rises from its sheet and turns around, the dark room
/// folds into the icon of the app, and the name comes out from behind it.
/// A tap skips it. With less motion chosen in the settings of iOS it ends at once.
struct Intro: View {
    let night: Bool
    let end: () -> Void
    @State private var clock = MovieClock()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = clock.time(at: timeline.date)
            Canvas(opaque: false) { context, size in IntroMovie.shared.draw(&context, size, time, night) }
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
    private var time = IntroMovie.start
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

    static let white = Tint(1, 1, 1), black = Tint(0, 0, 0), cyan = Tint(0x00D9ED), blue = Tint(0x0050FF), ink = Tint(0x0B0710)
    static let room = Tint(0x04060D), lamp = Tint(0x0A4A63), chalk = Tint(0xD9F8FF)
}

/// Points of the logo around its middle.
private func points(_ list: [(Double, Double)]) -> [CGPoint] { list.map { CGPoint(x: $0.0 - 644.5, y: $0.1 - 508.5) } }

/// Draws any moment of the opening.
@MainActor
private final class IntroMovie {
    static let shared = IntroMovie()

    // Moments of the movie, in seconds.
    static let start = -0.3, rise = 0.34, solid = 1.18, turn = 1.28, fold = 2.14, folded = 2.6, slide = 2.62, slid = 3.15, shine = 3.2, hold = 3.9, end = 4.25

    /// How far `t` is between two moments, from 0 to 1.
    nonisolated static func part(_ t: Double, _ from: Double, _ to: Double) -> Double { max(0, min((t - from) / (to - from), 1)) }
    private func part(_ t: Double, _ from: Double, _ to: Double) -> Double { Self.part(t, from, to) }
    private func mix(_ a: Double, _ b: Double, _ x: Double) -> Double { a + (b - a) * x }
    private func mix(_ a: CGPoint, _ b: CGPoint, _ x: Double) -> CGPoint { CGPoint(x: mix(a.x, b.x, x), y: mix(a.y, b.y, x)) }
    private func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    /// Starts and stops softly; a higher `power` is faster in the middle.
    private func soft(_ x: Double, _ power: Double = 3) -> Double { x < 0.5 ? pow(2 * x, power) / 2 : 1 - pow(2 - 2 * x, power) / 2 }
    private func slowing(_ x: Double) -> Double { 1 - pow(1 - x, 4) }
    private func braking(_ x: Double) -> Double { x >= 1 ? 1 : 1 - pow(2, -10 * x) }
    /// Goes a little too far and comes back.
    private func springy(_ x: Double) -> Double { 1 + 2.4 * pow(x - 1, 3) + 1.4 * pow(x - 1, 2) }

    // MARK: The logo

    /// The lines of the logo, each with the moments at which it is drawn, from its first point to the last.
    private let lines: [(points: [CGPoint], from: Double, to: Double)] = [
        (points([(340, 710), (624, 732), (624, 459), (341, 432), (340, 710)]), 0.30, 0.92),
        (points([(481, 446), (480, 721)]), 0.72, 0.98),
        (points([(341, 579), (624, 593)]), 0.78, 1.02),
        (points([(341, 432), (702, 318)]), 0.62, 0.95),
        (points([(624, 732), (948, 618), (948, 285), (691, 285), (838, 383), (650, 458)]), 0.42, 1.12),
        (points([(624, 600), (948, 483)]), 0.86, 1.14),
    ]
    /// The glass between the lines.
    private let panes: [(points: [CGPoint], alpha: Double)] = [
        (points([(341, 432), (481, 446), (480.5, 586), (341, 579)]), 0.42), (points([(481, 446), (624, 459), (624, 593), (480.5, 586)]), 0.32),
        (points([(341, 579), (480.5, 586), (480, 721), (340, 710)]), 0.32), (points([(480.5, 586), (624, 593), (624, 732), (480, 721)]), 0.24),
        (points([(341, 432), (702, 318), (740, 318), (838, 383), (650, 458), (624, 459)]), 0.5),
        (points([(624, 459), (650, 458), (838, 383), (691, 285), (948, 285), (948, 483), (624, 600)]), 0.36),
        (points([(624, 600), (948, 483), (948, 618), (624, 732)]), 0.2),
    ]
    /// Circles of the drawing: middle, radius and the moment at which each begins.
    private let rings: [(middle: CGPoint, radius: Double, from: Double)] = [
        (CGPoint(x: -20.5, y: 223.5), 64, 0.55), (CGPoint(x: -20.5, y: -49.5), 64, 0.62), (CGPoint(x: -20.5, y: 87), 64, 0.7),
        (CGPoint(x: 303.5, y: -223.5), 92, 0.6), (CGPoint(x: -303.5, y: -76.5), 48, 0.75), (CGPoint(x: 303.5, y: 109.5), 58, 0.8),
        (CGPoint(x: -162, y: 77), 206, 0.5),
    ]
    /// Thin lines that go on past the lines of the logo.
    private let guides: [(from: CGPoint, to: CGPoint, start: Double)]
    /// Every straight piece of the logo as a bar, by its corners.
    private let bars: [[CGPoint]]
    private let letters: [(shape: Path, x: Double, width: Double)]

    // MARK: The picture

    /// The movie is drawn as if a screen were 780 high, and is scaled as a whole.
    private var size = CGSize.zero
    private var middle: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }
    private let tile = 234.0, font = 121.0, gap = 48.0
    private let drawn = 0.967, small = 0.2514

    private init() {
        var dice = Dice(state: 11)
        var guides: [(CGPoint, CGPoint, Double)] = []
        var bars: [[CGPoint]] = []
        for line in lines {
            for (a, b) in zip(line.points, line.points.dropFirst()) {
                let length = hypot(b.x - a.x, b.y - a.y), x = (b.x - a.x) / length, y = (b.y - a.y) / length
                let before = dice.roll(50, 190), after = dice.roll(50, 190)
                guides.append((CGPoint(x: a.x - x * before, y: a.y - y * before), CGPoint(x: b.x + x * after, y: b.y + y * after), dice.roll(0.42, 0.75)))
                let u = x * 8.5, v = y * 8.5
                bars.append([
                    CGPoint(x: a.x - u + v, y: a.y - v - u), CGPoint(x: b.x + u + v, y: b.y + v - u),
                    CGPoint(x: b.x + u - v, y: b.y + v + u), CGPoint(x: a.x - u - v, y: a.y - v + u),
                ])
            }
        }
        self.guides = guides
        self.bars = bars

        let face = UIFont.face(.display, 100) as CTFont
        var letters: [(Path, Double, Double)] = []
        var x = 0.0
        for unit in "Containizer".utf16 {
            var unit = unit, glyph = CGGlyph(), step = CGSize.zero, flip = CGAffineTransform(scaleX: 0.01, y: -0.01)
            CTFontGetGlyphsForCharacters(face, &unit, &glyph, 1)
            CTFontGetAdvancesForGlyphs(face, .horizontal, &glyph, &step, 1)
            letters.append((CTFontCreatePathForGlyph(face, glyph, &flip).map { Path($0) } ?? Path(), x, step.width / 100))
            x += step.width / 100
        }
        self.letters = letters
    }

    func draw(_ context: inout GraphicsContext, _ real: CGSize, _ t: Double, _ night: Bool) {
        let scale = min(real.height, real.width / 1.9) / 780
        guard scale > 0 else { return }
        context.scaleBy(x: scale, y: scale)
        size = CGSize(width: real.width / scale, height: real.height / scale)
        if t < 0 { rehearse(context, t, night) } else { scene(context, t, night) }
    }

    /// The phone needs long for everything that it draws for the first time. Later moments are drawn under the black of
    /// the beginning, so that the movie does not stand still when it comes to them.
    private func rehearse(_ context: GraphicsContext, _ t: Double, _ night: Bool) {
        let later = [Self.fold - 0.4, Self.fold + 0.03, Self.fold + 0.2, Self.slide + 0.25, Self.shine + 0.1]
        let index = Int(part(t, Self.start, 0) * Double(later.count))
        scene(context, later[min(index, later.count - 1)], night)
        // Two halves: what lies under one black that fills the screen need not be drawn at all.
        let half = size.width / 2
        for x in [0, half - 1] { context.fill(Path(CGRect(x: x, y: 0, width: half + 1, height: size.height)), with: .color(Tint.black.color())) }
    }

    private func scene(_ context: GraphicsContext, _ t: Double, _ night: Bool) {
        if t < Self.fold {
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Tint.black.to(.room, part(t, 0, 0.3)).color()))
            glow(context, middle, size.width * 0.55, .lamp, 0.55 * part(t, 0.1, 1))
            drawing(context, t)
            guard t > Self.solid else { return }
            glow(context, middle, 585, .cyan, 0.16 * part(t, Self.solid, Self.solid + 0.14))
            blurred(context, t, t > 1.4 && t < 2.06 ? 5 : 1) { self.logo($0, $1) }
        } else {
            sky(context, t, night)
            threads(context, t)
            icon(context, t, night, t < Self.fold + 0.1 ? 9 : t < Self.fold + 0.25 || t > Self.slide && t < Self.slid + 0.1 ? 5 : 1)
        }
    }

    /// Fast things are drawn at several moments of one picture. The mean of them is the blur of a camera.
    private func blurred(_ context: GraphicsContext, _ t: Double, _ count: Int, _ draw: (GraphicsContext, Double) -> Void) {
        guard count > 1 else { return draw(context, t) }
        context.drawLayer { sum in
            sum.blendMode = .plusLighter
            sum.opacity = 1 / Double(count)
            for index in 0..<count { sum.drawLayer { draw($0, moment(t, index, count)) } }
        }
    }

    /// The same for a thing of one piece. It is much faster, because no moment needs a layer of its own.
    private func smeared(_ context: GraphicsContext, _ t: Double, _ count: Int, _ draw: (GraphicsContext, Double) -> Void) {
        guard count > 1 else { return draw(context, t) }
        context.drawLayer { sum in
            sum.blendMode = .plusLighter
            sum.opacity = 1 / Double(count)
            for index in 0..<count { draw(sum, moment(t, index, count)) }
        }
    }

    private func moment(_ t: Double, _ index: Int, _ count: Int) -> Double { t + (Double(index) / Double(count) - 0.5) * 0.011 }

    private func glow(_ context: GraphicsContext, _ at: CGPoint, _ radius: Double, _ tint: Tint, _ alpha: Double) {
        guard alpha > 0 else { return }
        let light = Gradient(stops: [
            .init(color: tint.color(alpha), location: 0), .init(color: tint.color(0.55 * alpha), location: 0.25),
            .init(color: tint.color(0.17 * alpha), location: 0.55), .init(color: tint.color(0), location: 1),
        ])
        context.fill(circle(at, radius), with: .radialGradient(light, center: at, startRadius: 0, endRadius: radius))
    }

    private func circle(_ at: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func shape(_ corners: [CGPoint], closed: Bool = true) -> Path {
        var path = Path()
        path.addLines(corners)
        if closed { path.closeSubpath() }
        return path
    }

    // MARK: The drawing and the solid logo

    /// Looks at the sheet. It leans back while the logo is being drawn, and the logo turns around once on its way to the front.
    private struct Eye {
        let middle: CGPoint
        let zoom: Double
        static let far = 1500.0
        private let sinX, cosX, sinY, cosY, sinZ, cosZ: Double

        init(middle: CGPoint, zoom: Double, lean: Double, spin: Double) {
            (self.middle, self.zoom) = (CGPoint(x: middle.x, y: middle.y + 10 * lean), zoom)
            (sinX, cosX) = (sin(-0.98 * lean), cos(-0.98 * lean))
            (sinY, cosY) = (sin(spin), cos(spin))
            (sinZ, cosZ) = (sin(-0.42 * lean), cos(-0.42 * lean))
        }

        func turned(_ x: Double, _ y: Double, _ z: Double) -> (x: Double, y: Double, z: Double) {
            let x1 = x * cosZ - y * sinZ, y1 = x * sinZ + y * cosZ
            let y2 = y1 * cosX - z * sinX, z2 = y1 * sinX + z * cosX
            return (x1 * cosY + z2 * sinY, y2, z2 * cosY - x1 * sinY)
        }

        /// Where a point is on the screen.
        func at(_ point: CGPoint, _ z: Double = 0) -> CGPoint {
            let p = turned(point.x, point.y, z)
            let k = Self.far / (Self.far + p.z) * zoom
            return CGPoint(x: middle.x + p.x * k, y: middle.y + p.y * k)
        }

        /// A surface that looks along `normal` shows its face.
        func sees(_ normal: (x: Double, y: Double, z: Double), _ at: (x: Double, y: Double, z: Double)) -> Bool {
            normal.x * at.x + normal.y * at.y + normal.z * (at.z + Self.far) < 0
        }
    }

    private func eye(_ t: Double) -> Eye {
        let around = part(t, Self.turn, Self.fold)
        let lean = soft(part(t, 0.36, 1.25)) * (1 - soft(around))
        let near = mix(1.12, 1, smooth(part(t, 0, 1.2))) * (1 + 0.16 * sin(.pi * around))
        return Eye(middle: middle, zoom: drawn * near, lean: lean, spin: 2 * .pi * soft(around, 5))
    }

    /// The beginning of a line up to a share of its length.
    private func beginning(_ line: [CGPoint], _ share: Double) -> [CGPoint] {
        var left = share * zip(line, line.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        var result = [line[0]]
        for (a, b) in zip(line, line.dropFirst()) {
            let length = hypot(b.x - a.x, b.y - a.y)
            result.append(mix(a, b, min(left / length, 1)))
            left -= length
            if left <= 0 { break }
        }
        return result
    }

    private func drawing(_ context: GraphicsContext, _ t: Double) {
        let eye = eye(t)
        let there = part(t, 0.3, 0.7) * (1 - smooth(part(t, 1.35, 1.75)))
        if there > 0 { sheet(context, eye, t, there) }

        let fresh = 1 - part(t, Self.solid, Self.solid + 0.12)
        for line in lines where fresh > 0 {
            let done = soft(part(t, line.from, line.to))
            guard done > 0 else { continue }
            let points = beginning(line.points, done).map { eye.at($0) }
            let path = shape(points, closed: false)
            context.stroke(path, with: .color(Tint.cyan.color(0.13 * fresh)), style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(Tint.cyan.to(.white, 0.55).color(fresh)), style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
            if done < 1, let tip = points.last {
                glow(context, tip, 34, .cyan, 0.9)
                context.fill(circle(tip, 5), with: .color(.white))
            }
        }

        // The point that flies in and begins.
        guard t < Self.rise + 0.12 else { return }
        let goal = eye.at(lines[0].points[0])
        let at = CGPoint(x: goal.x, y: mix(size.height * 1.15, goal.y, slowing(part(t, 0.02, Self.rise))))
        let tail = mix(585, 0, slowing(part(t, 0.1, Self.rise + 0.08))), radius = mix(17, 6, part(t, Self.rise - 0.08, Self.rise + 0.12))
        let trail = Gradient(colors: [Tint.cyan.color(0.85), Tint.blue.color(0)])
        context.fill(
            Path(CGRect(x: at.x - radius, y: at.y, width: 2 * radius, height: tail)),
            with: .linearGradient(trail, startPoint: at, endPoint: CGPoint(x: at.x, y: at.y + tail + 1))
        )
        glow(context, at, radius * 6, .cyan, 0.7)
        context.fill(circle(at, radius), with: .color(Tint.cyan.to(.white, 0.5).color()))
    }

    /// The sheet with its points, helping lines and circles.
    private func sheet(_ context: GraphicsContext, _ eye: Eye, _ t: Double, _ alpha: Double) {
        let come = mix(1.35, 1, smooth(part(t, 0.3, 0.62))), x = 430 * come, y = 322 * come
        let paper = shape([CGPoint(x: -x, y: -y), CGPoint(x: x, y: -y), CGPoint(x: x, y: y), CGPoint(x: -x, y: y)].map { eye.at($0) })
        context.fill(paper, with: .color(Tint.chalk.color(0.03 * alpha)))
        context.stroke(paper, with: .color(Tint.chalk.color(0.42 * alpha)), lineWidth: 1.6)
        var dots = Path()
        for i in -7...7 {
            for j in -5...5 { dots.addPath(circle(eye.at(CGPoint(x: Double(i) * x / 7.5, y: Double(j) * y / 5.5)), 1.25)) }
        }
        context.fill(dots, with: .color(Tint.chalk.color(0.22 * alpha)))

        var thin = Path(), ends = Path(), round = Path()
        for guide in guides {
            let grown = slowing(part(t, guide.start, guide.start + 0.38))
            guard grown > 0 else { continue }
            let half = mix(guide.from, guide.to, 0.5)
            let from = eye.at(mix(half, guide.from, grown)), to = eye.at(mix(half, guide.to, grown))
            thin.move(to: from)
            thin.addLine(to: to)
            ends.addPath(circle(from, 2.6))
            ends.addPath(circle(to, 2.6))
        }
        for (index, ring) in rings.enumerated() {
            let grown = soft(part(t, ring.from, ring.from + 0.5))
            guard grown > 0 else { continue }
            round.addLines((0...48).map { step in
                let angle = Double(index) * 1.3 + 2 * .pi * grown * Double(step) / 48
                return eye.at(CGPoint(x: ring.middle.x + ring.radius * cos(angle), y: ring.middle.y + ring.radius * sin(angle)))
            })
        }
        context.stroke(thin, with: .color(Tint.chalk.color(0.36 * alpha)), lineWidth: 1.3)
        context.fill(ends, with: .color(Tint.chalk.color(0.7 * alpha)))
        context.stroke(round, with: .color(Tint.chalk.color(0.62 * alpha)), lineWidth: 1.7)
    }

    /// The logo as a thick thing over its drawing.
    private func logo(_ context: GraphicsContext, _ t: Double) {
        let eye = eye(t), last = Self.fold - 0.02
        let alpha = part(t, Self.solid, Self.solid + 0.14)
        let up = 46 * soft(part(t, Self.solid + 0.05, Self.turn + 0.35)) * (1 - soft(part(t, 1.75, last)))
        let depth = 74 * springy(part(t, Self.solid + 0.02, Self.solid + 0.3)) * (1 - smooth(part(t, 1.9, last)))
        if depth > 1 { walls(context, eye, up, depth, alpha) }

        let glass = alpha * part(t, Self.solid + 0.1, Self.solid + 0.4) * (1 - part(t, 1.95, 2.12))
        if glass > 0 {
            for pane in panes {
                let path = shape(pane.points.map { eye.at($0, -up) }), box = path.boundingRect, a = pane.alpha * glass
                let light = Gradient(colors: [Tint.cyan.to(.white, 0.55).color(a), Tint.cyan.color(0.6 * a), Tint.blue.color(a)])
                context.fill(path, with: .linearGradient(light, startPoint: box.origin, endPoint: CGPoint(x: box.maxX, y: box.maxY)))
            }
        }

        let front = eye.sees(eye.turned(0, 0, -1), eye.turned(0, 0, -up))
        let level = -up + (front ? -depth / 2 : depth / 2)
        var face = Path()
        for bar in bars {
            face.addLines(bar.map { eye.at($0, level) })
            face.closeSubpath()
        }
        context.fill(face, with: shading(eye.middle, eye.zoom, alpha, 0))
    }

    /// From light to dark over the whole logo. `plain` of 1 is the single color of the icon.
    private func shading(_ middle: CGPoint, _ zoom: Double, _ alpha: Double, _ plain: Double) -> GraphicsContext.Shading {
        let light = Gradient(stops: [
            .init(color: Tint(0x7DF3FF).to(.cyan, plain).color(alpha), location: 0), .init(color: Tint.cyan.color(alpha), location: 0.45),
            .init(color: Tint(0x00B9E6).to(.cyan, plain).color(alpha), location: 1),
        ])
        return .linearGradient(
            light, startPoint: CGPoint(x: middle.x - 200 * zoom, y: middle.y - 220 * zoom), endPoint: CGPoint(x: middle.x + 200 * zoom, y: middle.y + 220 * zoom)
        )
    }

    private func walls(_ context: GraphicsContext, _ eye: Eye, _ up: Double, _ depth: Double, _ alpha: Double) {
        var walls: [(z: Double, light: Double, a: CGPoint, b: CGPoint)] = []
        for bar in bars {
            for (index, a) in bar.enumerated() {
                let b = bar[(index + 1) % 4], length = hypot(b.x - a.x, b.y - a.y)
                let normal = eye.turned((b.y - a.y) / length, (a.x - b.x) / length, 0)
                let at = eye.turned((a.x + b.x) / 2, (a.y + b.y) / 2, -up)
                guard eye.sees(normal, at) else { continue }
                let toLight = normal.y * 0.8 + normal.x * 0.35 + normal.z * 0.4
                walls.append((at.z, max(0, min(0.5 - 0.5 * toLight, 1)), a, b))
            }
        }
        let near = -up - depth / 2, far = -up + depth / 2
        for wall in walls.sorted(by: { $0.z > $1.z }) {
            let path = shape([eye.at(wall.a, near), eye.at(wall.b, near), eye.at(wall.b, far), eye.at(wall.a, far)])
            let color = GraphicsContext.Shading.color(Tint(0x00357F).to(Tint(0x0A9FD6), wall.light).color(alpha))
            context.fill(path, with: color)
            // Closes the seam to the next one.
            if alpha == 1 { context.stroke(path, with: color, lineWidth: 0.8) }
        }
    }

    // MARK: The icon and the name

    /// Soft clouds of color: light by day, dark at night.
    private func sky(_ context: GraphicsContext, _ t: Double, _ night: Bool) {
        let all = Path(CGRect(origin: .zero, size: size)), s = t - Self.fold
        context.fill(all, with: .color(Tint(night ? 0x080A1F : 0xF3FAFD).color()))
        let clouds: [(x: Double, y: Double, radius: Double, tint: Tint, alpha: Double)] = [
            (0.95 - 0.05 * s, 1.05, 0.62, Tint(night ? 0x0B7C96 : 0x8DEBF5), 0.75), (0.05 + 0.05 * s, -0.1, 0.55, Tint(night ? 0x43209E : 0xBFD2FF), 0.6),
            (0.62 + 0.04 * s, 1.2, 0.4, Tint(night ? 0x1B49C4 : 0x9DB9FF), 0.5), (0.3, 1.1, 0.45, Tint(night ? 0x0E2A66 : 0xD4F6FF), 0.7),
        ]
        for cloud in clouds {
            let stops = (0...8).map { step in
                let x = Double(step) / 8
                return Gradient.Stop(color: cloud.tint.color(cloud.alpha * (1 - smooth(x))), location: x)
            }
            let at = CGPoint(x: size.width * cloud.x, y: size.height * cloud.y)
            context.fill(all, with: .radialGradient(Gradient(stops: stops), center: at, startRadius: 0, endRadius: size.width * cloud.radius))
        }
    }

    /// Two thin lines that fly by.
    private func threads(_ context: GraphicsContext, _ t: Double) {
        for (up, start) in [(true, 2.42), (false, 2.5)] {
            let way = part(t, start, start + 0.95)
            guard way > 0, way < 1 else { continue }
            let along = mix(-0.1, 1.1, soft(way)), x = size.width * (up ? along : 1 - along)
            let half = size.width * 0.16 * sin(.pi * way) + 1, y = middle.y + (up ? -234 : 234)
            let from = CGPoint(x: x - half, y: y), to = CGPoint(x: x + half, y: y)
            let light = Gradient(stops: [
                .init(color: Tint.cyan.color(0), location: 0), .init(color: Tint.cyan.color(), location: 0.3),
                .init(color: Tint.blue.color(), location: 0.7), .init(color: Tint.blue.color(0), location: 1),
            ])
            context.stroke(shape([from, to], closed: false), with: .linearGradient(light, startPoint: from, endPoint: to), lineWidth: 2.4)
        }
    }

    /// The middle of the icon when the name stands beside it.
    private var side: Double {
        let last = letters[letters.count - 1]
        return middle.x - (tile + gap + (last.x + last.width) * font) / 2 + tile / 2
    }

    private func iconX(_ t: Double) -> Double { mix(middle.x, side, soft(part(t, Self.slide, Self.slid))) }

    private func name(_ context: GraphicsContext, _ t: Double, _ night: Bool) {
        guard t > Self.slide else { return }
        let left = side + tile / 2 + gap, icon = iconX(t)
        for (index, letter) in letters.enumerated() {
            // The last letter leaves first, so that the others do not run through it.
            let late = Self.slide + 0.04 + 0.0165 * Double(letters.count - 1 - index)
            let out = braking(part(t, late, late + 0.71))
            let order = 0.03 * Double(index)
            let dry = part(t, Self.slide + 0.35 + order, Self.slide + 0.8 + order)
            let wave = smooth(max(0, 1 - abs(t - Self.shine - 0.028 * Double(index) - 0.1) / 0.13))
            var tint = Tint.cyan.to(night ? Tint(0x5C9DFF) : .blue, min(2 * dry, 1))
            tint = tint.to(night ? .white : .ink, max(0, 2 * dry - 1)).to(.cyan, 0.9 * wave)
            var place = context
            place.translateBy(x: mix(icon - letter.width * font / 2, left + letter.x * font, out), y: middle.y + font * 0.355 - 9 * wave)
            place.scaleBy(x: font, y: font)
            place.fill(letter.shape, with: .color(tint.color(min(1, 3 * out))))
        }
    }

    /// Where the dark room is on its way into the icon.
    private struct Frame {
        let way, folded, beat: Double
        let box: CGRect
        let corner: Double
        var middle: CGPoint { CGPoint(x: box.midX, y: box.midY) }
        var path: Path { Path(roundedRect: box, cornerRadius: corner, style: .continuous) }
    }

    private func frame(_ t: Double) -> Frame {
        let way = part(t, Self.fold, Self.folded), folded = way < 1 ? braking(1.05 * way) : 1
        // It swings a little after the fall.
        let swing = part(t, Self.fold + 0.14, Self.fold + 0.62)
        let beat = 1 - 0.13 * sin(2 * .pi * swing) * pow(1 - swing, 1.2)
        let w = mix(size.width * 1.02, tile, folded) * beat, h = mix(size.height * 1.02, tile, folded) * beat
        let box = CGRect(x: iconX(t) - w / 2, y: middle.y - h / 2, width: w, height: h)
        return Frame(way: way, folded: folded, beat: beat, box: box, corner: tile * 0.23 * beat * min(1, 1.3 * folded))
    }

    /// The dark room, which folds into the icon, and the name behind it. `count` is the number of moments in one picture.
    private func icon(_ context: GraphicsContext, _ t: Double, _ night: Bool, _ count: Int) {
        let now = frame(t), box = now.box
        // While the room still fills the screen, its shadow is hardly seen.
        if t > Self.fold + 0.05 {
            for step in 1...6 {
                let grow = Double(step) * 8.6
                let shadow = CGRect(x: box.minX - 0.4 * grow, y: box.minY - 0.2 * grow + 9.4, width: box.width + 0.8 * grow, height: box.height + 0.9 * grow)
                let dark = night ? Tint.black.color(0.06) : Tint(0x06343F).color(0.035)
                context.fill(Path(roundedRect: shadow, cornerRadius: now.corner + 0.4 * grow, style: .continuous), with: .color(dark))
            }
        }
        smeared(context, t, count) { self.name($0, $1, night) }
        smeared(context, t, count) { layer, t in
            let frame = self.frame(t)
            layer.fill(frame.path, with: .color(Tint.room.to(.black, frame.way).color()))
        }
        // A mean of many moments is not exact in such dark colors. This part of the room is dark in all of them.
        if t < Self.slide { context.fill(frame(t + 0.006).path, with: .color(Tint.room.to(.black, now.way).color())) }
        var inside = context
        inside.clip(to: now.path)
        glow(inside, now.middle, size.width * 0.55, .lamp, 0.55 * (1 - now.way))
        smeared(context, t, count) { self.mark($0, self.frame($1)) }

        let gleam = part(t, Self.shine - 0.25, Self.shine + 0.3)
        if gleam > 0, gleam < 1 {
            let x = box.midX + mix(-tile, tile, gleam)
            let light = Gradient(colors: [.white.opacity(0), .white.opacity(0.42), .white.opacity(0)])
            let from = CGPoint(x: x - 0.35 * tile, y: box.midY - 0.12 * tile), to = CGPoint(x: x + 0.35 * tile, y: box.midY + 0.12 * tile)
            inside.fill(now.path, with: .linearGradient(light, startPoint: from, endPoint: to))
        }
        // The edge of a black icon in the dark.
        if night { context.stroke(now.path, with: .color(.white.opacity(0.18 * now.folded)), lineWidth: 2) }
    }

    /// The logo in the room and in the icon.
    private func mark(_ context: GraphicsContext, _ frame: Frame) {
        var logo = Path()
        for line in lines {
            // The front is a closed line.
            let closed = line.points.first == line.points.last
            logo.addLines(closed ? line.points.dropLast() : line.points)
            if closed { logo.closeSubpath() }
        }
        let zoom = mix(drawn, small, frame.folded) * frame.beat
        var place = context
        place.translateBy(x: frame.middle.x, y: frame.middle.y)
        place.scaleBy(x: zoom, y: zoom)
        place.stroke(logo, with: shading(.zero, 1, 1, frame.folded), style: StrokeStyle(lineWidth: mix(17, 24, frame.folded), lineCap: .square, lineJoin: .miter))
    }
}
