import UIKit

/// Stands in for a game, to try the buttons without one: a yard to walk and look around, and a pointer.
final class Yard: UIView {
    private var keys: Set<Int> = []
    private var buttons: Set<Int> = []
    private var x = 0.0, z = 0.0, angle = 0.0, tilt = 0.0, jump = 0.0, speed = 0.0
    private var pointer: (x: Double, y: Double)?
    private var wheel = 0, wheelUntil = 0.0, last = 0.0
    private var link: CADisplayLink?

    init() {
        super.init(frame: .zero)
        isOpaque = true
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("made only in code") }

    func take(_ input: Input) {
        switch input {
        case .key(let code, let down): if down { keys.insert(code) } else { keys.remove(code) }
        case .mouse(let button, let down): if down { buttons.insert(button) } else { buttons.remove(button) }
        case .wheel(let up): (wheel, wheelUntil) = (up ? Keys.wheelUp : Keys.wheelDown, CACurrentMediaTime() + 0.5)
        case .point(let x, let y): pointer = (x, y)
        case .turn(let dx, let dy):
            pointer = nil
            angle += Double(dx) * 0.0022
            tilt = max(-0.5, min(tilt + Double(dy) * 0.0022, 0.5))
        }
        link?.isPaused = false
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate()
        link = window == nil ? nil : CADisplayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func step(_ link: CADisplayLink) {
        let time = last == 0 ? 0 : min(link.timestamp - last, 0.1)
        last = link.timestamp
        let ahead = axis(Keys.letter("W"), Keys.arrowUp) - axis(Keys.letter("S"), Keys.arrowDown)
        let aside = axis(Keys.letter("D"), Keys.arrowRight) - axis(Keys.letter("A"), Keys.arrowLeft)
        let pace = time * (keys.contains(Keys.shift) ? 9 : 4.5)
        x += (sin(angle) * ahead + cos(angle) * aside) * pace
        z += (cos(angle) * ahead - sin(angle) * aside) * pace
        if keys.contains(Keys.space) && jump == 0 { speed = 5 }
        jump += speed * time
        speed -= 13 * time
        if jump <= 0 { (jump, speed) = (0, 0) }
        if last > wheelUntil { wheel = 0 }
        setNeedsDisplay()
        // Nothing moves until the next input, and drawing the whole screen again and again would only heat the phone.
        if keys.isEmpty && jump == 0 && wheel == 0 { (link.isPaused, last) = (true, 0) }
    }

    private func axis(_ key: Int, _ other: Int) -> Double { keys.contains(key) || keys.contains(other) ? 1 : 0 }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let w = min(bounds.width, bounds.height * 16 / 9), h = w * 9 / 16
        UIColor.black.setFill()
        context.fill(bounds)
        context.translateBy(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2)
        context.clip(to: CGRect(x: 0, y: 0, width: w, height: h))
        let horizon = h * (0.5 - tilt)
        UIColor(red: 0.106, green: 0.078, blue: 0.251, alpha: 1).setFill()
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        UIColor(red: 0.165, green: 0.137, blue: 0.314, alpha: 1).setFill()
        context.fill(CGRect(x: 0, y: horizon, width: w, height: h))

        let eye = 1.6 + jump
        for post in posts() {
            let scale = w * 0.62 / post.depth
            Self.colors[post.color].withAlphaComponent(1 - post.depth / 36).setFill()
            context.fill(CGRect(x: w / 2 + (post.side - 0.2) * scale, y: horizon + (eye - 1.4) * scale, width: 0.4 * scale, height: 1.4 * scale))
        }

        let at = CGPoint(x: (pointer?.x ?? 0.5) * w, y: (pointer?.y ?? 0.5) * h)
        let color = buttons.contains(0) ? Self.colors[4] : buttons.contains(1) ? Self.colors[0] : .white
        let radius = h / (buttons.isDisjoint(with: [0, 1]) ? 36 : 22)
        let ring = UIBezierPath(ovalIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
        ring.lineWidth = h / 150
        color.set()
        if keys.contains(Keys.letter("E")) { ring.fill() } else { ring.stroke() }

        // Names of everything pressed: not every key changes something in the yard.
        let mouse = [Keys.leftButton, Keys.rightButton, Keys.middleButton].enumerated().filter { buttons.contains($0.offset) }.map(\.element)
        let names = (keys.sorted() + mouse + (wheel == 0 ? [] : [wheel])).map(Keys.name).joined(separator: " + ")
        let text = NSAttributedString(string: names, attributes: [.font: UIFont.face(.bold, h / 16), .foregroundColor: UIColor.white])
        text.draw(at: CGPoint(x: (w - text.size().width) / 2, y: h * 0.24))
    }

    /// Posts on a grid around the player, the far ones first.
    private func posts() -> [(depth: Double, side: Double, color: Int)] {
        var found: [(depth: Double, side: Double, color: Int)] = []
        let left = Int((x / 3).rounded(.down)), near = Int((z / 3).rounded(.down))
        for i in left - 12...left + 12 {
            for j in near - 12...near + 12 {
                let dx = Double(i * 3) - x, dz = Double(j * 3) - z
                let depth = dx * sin(angle) + dz * cos(angle)
                guard depth > 0.6 && depth < 34 else { continue }
                let color = ((i * 7 + j * 3) % 5 + 5) % 5
                found.append((depth, dx * cos(angle) - dz * sin(angle), color))
            }
        }
        return found.sorted { $0.depth > $1.depth }
    }

    private static let colors = [
        UIColor(red: 1, green: 0.42, blue: 0.616, alpha: 1), UIColor(red: 0.553, green: 0.608, blue: 1, alpha: 1),
        UIColor(red: 0.18, green: 0.827, blue: 0.69, alpha: 1), UIColor(red: 1, green: 0.506, blue: 0.278, alpha: 1),
        UIColor(red: 1, green: 0.831, blue: 0.231, alpha: 1),
    ]
}
