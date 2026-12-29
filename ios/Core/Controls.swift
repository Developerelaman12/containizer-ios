import Foundation

/// What the game is told.
enum Input: Equatable {
    /// 0...1 over the whole picture.
    case point(x: Double, y: Double)
    case turn(dx: Int, dy: Int)
    /// 0 left, 1 right, 2 middle.
    case mouse(button: Int, down: Bool)
    case key(Int, down: Bool)
    case wheel(up: Bool)
}

/// Always in the corner: how fingers work, hide the controls, open the menu.
enum Service: CaseIterable { case hide, touch, menu }

struct Circle: Equatable {
    var x, y, radius: Double
    func distance(_ px: Double, _ py: Double) -> Double { hypot(px - x, py - y) }
    func has(_ px: Double, _ py: Double) -> Bool { distance(px, py) <= radius }
}

/// Turns fingers into keys and mouse. Knows nothing about the phone; all sizes are in points.
final class Controls {
    private(set) var pads: [Pad]
    private(set) var touch = Touch.pointer
    private(set) var hidden = false
    /// Where the pointer is while a finger aims, on the screen.
    private(set) var target: (x: Double, y: Double)?
    private(set) var services: [Service: Circle] = [:]
    /// Grows when something looks different, so that the controls are drawn only then.
    private(set) var changes = 0
    /// Width of the picture divided by its height. It is in the middle of the screen, as large as fits.
    var picture = 16.0 / 9
    private let send: (Input) -> Void

    private final class Finger {
        enum Work { case stick(key: Int, circle: Circle), button(Int), spot, picture(Touch) }
        let work: Work
        // A stick.
        var push = (x: 0.0, y: 0.0)
        var held: Set<Int> = []
        // The picture.
        let startX, startY, start: Double
        var x, y: Double
        /// Parts of a step that were not sent yet.
        var restX = 0.0, restY = 0.0
        var dragged = false

        init(_ work: Work, _ x: Double, _ y: Double, _ time: Double) {
            (self.work, startX, startY, start, self.x, self.y) = (work, x, y, time, x, y)
        }
    }

    private var fingers: [Int: Finger] = [:]
    private(set) var width = 1.0, height = 1.0
    private var left = 0.0, right = 0.0

    init(_ pads: [Pad] = Pad.standard, send: @escaping (Input) -> Void) {
        self.pads = pads
        self.send = send
    }

    /// `left` and `right` are parts of the screen taken by the camera cutout.
    func resize(_ width: Double, _ height: Double, left: Double = 0, right: Double = 0) {
        release()
        changes += 1
        (self.width, self.height, self.left, self.right) = (width, height, left, right)
        let r = width - right - 42
        services = [.hide: Circle(x: r, y: 38, radius: 22), .touch: Circle(x: r - 60, y: 38, radius: 22), .menu: Circle(x: r - 120, y: 38, radius: 22)]
    }

    /// Replaces the layout.
    func arrange(_ pads: [Pad]) {
        release()
        changes += 1
        self.pads = pads
    }

    /// Where `pad` is on this screen, always whole.
    func circle(_ pad: Pad) -> Circle {
        let x = pad.x < 0 ? width - right + pad.x : left + pad.x
        let y = pad.y < 0 ? height + pad.y : pad.y
        return Circle(
            x: max(left + pad.radius, min(x, width - right - pad.radius)),
            y: max(pad.radius, min(y, height - pad.radius)), radius: pad.radius
        )
    }

    /// `pad` with its center at this point of the screen, but not under the buttons of the corner.
    func moved(_ pad: Pad, _ x: Double, _ y: Double) -> Pad {
        func at(_ x: Double, _ y: Double) -> Pad {
            var pad = pad
            pad.x = x < (left + width - right) / 2 ? max(x - left, 0) : min(x - (width - right), -1)
            pad.y = y < height / 2 ? max(y, 0) : min(y - height, -1)
            return pad
        }
        let c = circle(at(x, y))
        let low = services.values.filter { $0.distance(c.x, c.y) < $0.radius + c.radius }.map { $0.y + $0.radius + c.radius }.max()
        return at(c.x, low ?? c.y)
    }

    /// The controls that are on the screen now.
    var visible: [Pad] { hidden ? [] : pads.filter { $0.only == nil || $0.only == (touch == .aim ? .pointer : touch) } }

    /// Index of the nearest of `among` under the finger.
    func find(_ x: Double, _ y: Double, among: [Pad]) -> Int? {
        among.indices.filter { circle(among[$0]).has(x, y) }.min { circle(among[$0]).distance(x, y) < circle(among[$1]).distance(x, y) }
    }

    /// Where the stick is pushed, -1...1.
    func push(_ pad: Pad) -> (x: Double, y: Double) { stick(at: circle(pad))?.push ?? (0, 0) }

    /// Codes of the pressed buttons.
    var pressed: Set<Int> {
        Set(fingers.values.compactMap {
            switch $0.work {
            case .button(let key): return key
            case .spot: return Keys.spot
            default: return nil
            }
        })
    }

    /// Time is in seconds. Returns true if the player wants the menu.
    func down(_ id: Int, _ x: Double, _ y: Double, _ time: Double) -> Bool {
        changes += 1
        switch Service.allCases.first(where: { services[$0]?.has(x, y) == true && (!hidden || $0 == .hide) }) {
        case .hide: release(); hidden.toggle(); return false
        case .touch:
            release()
            switch touch {
            case .pointer: touch = .camera
            case .camera: touch = .aim
            case .aim: touch = .pointer
            }
            return false
        case .menu: release(); return true
        case nil: break
        }
        let shown = visible
        if let pad = find(x, y, among: shown).map({ shown[$0] }) {
            if Keys.isStick(pad.key) {
                guard stick(at: circle(pad)) == nil else { return false }
                let finger = Finger(.stick(key: pad.key, circle: circle(pad)), x, y, time)
                fingers[id] = finger
                push(finger, x, y)
            } else if pad.key == Keys.spot {
                // The pointer jumps there and the left button goes down, as if the finger were at that place.
                send(.point(x: pad.spotX ?? 0.5, y: pad.spotY ?? 0.5))
                send(.mouse(button: 0, down: true))
                fingers[id] = Finger(.spot, x, y, time)
            } else {
                // Two fingers on one key are one press.
                if !held.contains(pad.key) { button(pad.key, true) }
                fingers[id] = Finger(.button(pad.key), x, y, time)
            }
        } else if !fingers.values.contains(where: { if case .picture = $0.work { return true } else { return false } }) {
            // The mouse is one, so only the first finger moves it.
            fingers[id] = Finger(.picture(touch), x, y, time)
            switch touch {
            case .pointer: point(x, y); send(.mouse(button: 0, down: true))
            case .camera: break
            case .aim: aim(x, y)
            }
        }
        return false
    }

    func move(_ id: Int, _ x: Double, _ y: Double) {
        guard let finger = fingers[id] else { return }
        switch finger.work {
        case .stick: push(finger, x, y)
        case .button, .spot: break
        case .picture(let mode):
            if hypot(x - finger.startX, y - finger.startY) > Self.tapDistance { finger.dragged = true }
            if mode != .camera {
                if x != finger.x || y != finger.y { if mode == .aim { aim(x, y) } else { point(x, y) } }
            } else {
                finger.restX += (x - finger.x) * Self.turn
                finger.restY += (y - finger.y) * Self.turn
                let dx = finger.restX.rounded(.towardZero), dy = finger.restY.rounded(.towardZero)
                if dx != 0 || dy != 0 { send(.turn(dx: Int(dx), dy: Int(dy))) }
                finger.restX -= dx
                finger.restY -= dy
            }
            (finger.x, finger.y) = (x, y)
        }
    }

    func up(_ id: Int, _ time: Double) {
        guard let finger = fingers.removeValue(forKey: id) else { return }
        changes += 1
        switch finger.work {
        case .stick: hold(finger, [])
        case .button(let key): if !held.contains(key) { button(key, false) }
        case .spot: send(.mouse(button: 0, down: false))
        case .picture(.pointer): send(.mouse(button: 0, down: false))
        case .picture(.aim):
            target = nil
            // Leaving the game is not a click.
            guard time < .infinity else { return }
            send(.mouse(button: 0, down: true))
            send(.mouse(button: 0, down: false))
        case .picture(.camera):
            if !finger.dragged && time - finger.start < Self.tapTime {
                send(.mouse(button: 0, down: true))
                send(.mouse(button: 0, down: false))
            }
        }
    }

    /// Lets everything go, for example when the player leaves the game.
    func release() { for id in fingers.keys.sorted() { up(id, .infinity) } }

    /// Everything that buttons and sticks press now.
    private var held: Set<Int> { fingers.values.reduce(into: pressed) { $0.formUnion($1.held) } }

    private func stick(at circle: Circle) -> Finger? {
        fingers.values.first { if case .stick(_, circle) = $0.work { return true } else { return false } }
    }

    private func button(_ key: Int, _ down: Bool) {
        switch key {
        case Keys.leftButton: send(.mouse(button: 0, down: down))
        case Keys.rightButton: send(.mouse(button: 1, down: down))
        case Keys.middleButton: send(.mouse(button: 2, down: down))
        case Keys.wheelUp, Keys.wheelDown: if down { send(.wheel(up: key == Keys.wheelUp)) }
        default: send(.key(key, down: down))
        }
    }

    private func push(_ finger: Finger, _ x: Double, _ y: Double) {
        guard case .stick(let key, let circle) = finger.work else { return }
        let dx = (x - circle.x) / circle.radius, dy = (y - circle.y) / circle.radius
        let length = hypot(dx, dy), scale = max(length, 1)
        finger.push = (dx / scale, dy / scale)
        changes += 1
        if length < Self.deadZone { return hold(finger, []) }
        // Eight directions, clockwise from the right one.
        let part = (Int((atan2(dy, dx) / (.pi / 4)).rounded()) + 8) % 8
        let keys = key == Keys.stickWasd ? Self.letters : Self.arrows
        // Even parts are one direction, odd ones are two neighbours.
        hold(finger, part % 2 == 0 ? [keys[part / 2]] : [keys[part / 2], keys[(part / 2 + 1) % 4]])
    }

    private func hold(_ finger: Finger, _ keys: Set<Int>) {
        let before = finger.held
        finger.held = []
        // Another stick or button may still need the key.
        let others = held
        finger.held = keys
        for key in before.subtracting(keys).subtracting(others).sorted() { send(.key(key, down: false)) }
        for key in keys.subtracting(before).subtracting(others).sorted() { send(.key(key, down: true)) }
    }

    private func point(_ x: Double, _ y: Double) {
        let at = part(x, y)
        send(.point(x: at.x, y: at.y))
    }

    /// The pointer stands above the finger, and closer to it near the lower edge, so that it reaches everything.
    private func aim(_ x: Double, _ y: Double) {
        let at = (x: x, y: max(0, y - Self.lift * min((height - y) / (2 * Self.lift), 1)))
        target = at
        changes += 1
        point(at.x, at.y)
    }

    /// A point of the screen as a part of the picture, 0...1.
    func part(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        let w = min(width, height * picture), h = w / picture
        return (max(0, min((x - (width - w) / 2) / w, 1)), max(0, min((y - (height - h) / 2) / h, 1)))
    }

    /// Where on the screen a button of `Keys.spot` clicks.
    func spot(of pad: Pad) -> (x: Double, y: Double) {
        let w = min(width, height * picture), h = w / picture
        return ((width - w) / 2 + (pad.spotX ?? 0.5) * w, (height - h) / 2 + (pad.spotY ?? 0.5) * h)
    }

    private static let deadZone = 0.25, tapDistance = 10.0, tapTime = 0.25
    /// How far above the finger the pointer is while aiming.
    private static let lift = 56.0
    /// Mouse steps for one point.
    private static let turn = 2.5
    // Right, down, left, up.
    private static let letters = [Keys.letter("D"), Keys.letter("S"), Keys.letter("A"), Keys.letter("W")]
    private static let arrows = [Keys.arrowRight, Keys.arrowDown, Keys.arrowLeft, Keys.arrowUp]
}
