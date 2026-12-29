import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

func controlsTests() {
    var sent: [Input] = []
    func take() -> [Input] { defer { sent = [] }; return sent }
    func make() -> Controls {
        sent = []
        let controls = Controls { sent.append($0) }
        controls.resize(866, 390)
        return controls
    }
    func at(_ c: Controls, _ key: Int) -> Circle { c.circle(c.pads.first { $0.key == key }!) }
    func press(_ c: Controls, _ s: Service) { let at = c.services[s]!; _ = c.down(99, at.x, at.y, 0) }
    func down(_ c: Controls, _ id: Int, _ x: Double, _ y: Double, _ time: Double = 0) { _ = c.down(id, x, y, time) }
    let w = Keys.letter("W"), d = Keys.letter("D")

    test("a finger on the picture is the pointer and its button") {
        let c = make()
        down(c, 1, 433, 195)
        c.move(1, 433 + 390 * 16.0 / 9 / 2, 390)
        c.up(1, 0.9)
        equal(take(), [.point(x: 0.5, y: 0.5), .mouse(button: 0, down: true), .point(x: 1, y: 1), .mouse(button: 0, down: false)])
    }
    test("the pointer stays inside the picture, whatever its shape") {
        let c = make()
        down(c, 1, 1, 195)
        equal(take().first, .point(x: 0, y: 0.5))
        c.up(1, 1)
        c.picture = 4.0 / 3
        _ = take()
        down(c, 1, 433 + 390 * 4.0 / 3 / 2, 195)
        equal(take().first, .point(x: 1, y: 0.5))
    }
    test("a game in a window is seen in its own shape, and touches find it") {
        var stage = Stage(screen: CGSize(width: 1280, height: 720))
        func at(_ x: Double, _ y: Double, _ pixel: (x: Int32, y: Int32), line: Int = #line) {
            check(stage.pixel(x, y) == pixel, "\(stage.pixel(x, y)) is not \(pixel)", line: line)
        }
        equal(stage.picture, CGRect(x: 0, y: 0, width: 1, height: 1))
        at(0, 0, (0, 0))
        at(1, 1, (1279, 719))
        // A game made for old screens.
        stage.window = CGRect(x: 182, y: 29, width: 912, height: 684)
        equal(stage.picture, CGRect(x: 0.125, y: 0, width: 0.75, height: 1))
        at(0.125, 0, (182, 29))
        at(0.5, 0.5, (637, 370))
        at(0.875, 1, (1093, 712))
        // The black sides belong to its edges.
        at(0, 0.5, (182, 370))
        at(1, 0.5, (1093, 370))
        stage.window = CGRect(x: 0, y: 100, width: 1280, height: 360)
        equal(stage.picture, CGRect(x: 0, y: 0.25, width: 1, height: 0.5))
        at(0.5, 0.75, (639, 459))
    }
    test("a window keeps its lowest buttons away from the edge that belongs to iPhone") {
        var stage = Stage(screen: CGSize(width: 1280, height: 720), window: CGRect(x: 460, y: 115, width: 360, height: 480), edge: 0.0625)
        let picture = stage.picture
        equal(picture.minY, 0)
        equal(picture.maxY, 0.9375)
        check(abs(picture.midX - 0.5) < 1e-9 && abs(picture.width * 1280 / (picture.height * 720) - 0.75) < 1e-9, "\(picture)")
        let low = stage.pixel(0.5, 0.9375), below = stage.pixel(0.5, 1)
        check(low == (639, 594) && below == low, "\(low), \(below)")
        // It fits over the edge without becoming smaller.
        stage.window = CGRect(x: 0, y: 100, width: 1280, height: 360)
        equal(stage.picture, CGRect(x: 0, y: 0.21875, width: 1, height: 0.5))
        // A game on the whole screen fills it.
        stage.window = CGRect(x: 0, y: 0, width: 1280, height: 720)
        equal(stage.picture, CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    test("the camera turns by dragging and clicks by a tap") {
        let c = make()
        press(c, .touch)
        equal(c.touch, .camera)
        down(c, 2, 400, 150)
        c.move(2, 420, 150)
        c.up(2, 0.1)
        equal(take(), [.turn(dx: 50, dy: 0)])
        down(c, 2, 400, 150)
        c.up(2, 0.1)
        equal(take(), [.mouse(button: 0, down: true), .mouse(button: 0, down: false)])
    }
    test("aiming moves the pointer above the finger and clicks when it leaves") {
        let c = make()
        press(c, .touch)
        press(c, .touch)
        equal(c.touch, .aim)
        equal(c.visible.map(\.key), { c.pads.filter { $0.only != .camera }.map(\.key) }())
        down(c, 2, 433, 251)
        equal(take(), [.point(x: 0.5, y: 0.5)])
        check(c.target! == (433, 195), "\(c.target!)")
        let changes = c.changes
        c.move(2, 433, 153.5)
        check(c.changes > changes, "the ring stays behind")
        equal(take(), [.point(x: 0.5, y: 0.25)])
        // Every place can be reached, also at the edges.
        c.move(2, 433, 20)
        c.move(2, 433, 390)
        equal(take(), [.point(x: 0.5, y: 0), .point(x: 0.5, y: 1)])
        var last = -1.0
        for y in stride(from: 0.0, through: 390, by: 1) {
            c.move(2, 433, y)
            check(c.target!.y >= last && c.target!.y <= y, "\(y): \(c.target!)")
            last = c.target!.y
        }
        _ = take()
        c.up(2, 1.5)
        equal(take(), [.mouse(button: 0, down: true), .mouse(button: 0, down: false)])
        check(c.target == nil, "the ring stays")
        // Opening the menu or leaving the app is not a click.
        down(c, 2, 433, 251)
        _ = take()
        c.release()
        equal(take(), [])
        check(c.target == nil, "the ring stays")
        press(c, .touch)
        equal(c.touch, .pointer)
    }
    test("a game that looks seldom sees every press") {
        // Time goes only here; whatever is due comes in its order.
        var time = 0.0
        var due: [(at: Double, work: () -> Void)] = []
        var told: [(Double, Input)] = []
        func wait(until end: Double) {
            while let next = due.indices.min(by: { due[$0].at < due[$1].at }), due[next].at <= end {
                let item = due.remove(at: next)
                time = item.at
                item.work()
            }
            time = end
        }
        func check(_ list: [(Double, Input)], line: Int = #line) {
            wait(until: time + 1)
            equal(told.map { ($0.0 * 1000).rounded() }, list.map { $0.0 }, line: line)
            equal(told.map(\.1), list.map(\.1), line: line)
            (told, time) = ([], 0)
        }
        func pace() -> InputPace {
            InputPace(now: { time }, after: { due.append((time + $0, $1)) }, send: { told.append((time, $0)) })
        }
        let here = Input.point(x: 0.5, y: 0.5), there = Input.point(x: 0.6, y: 0.5)
        let press = Input.mouse(button: 0, down: true), lift = Input.mouse(button: 0, down: false)

        var line = pace()
        [here, press, lift].forEach(line.take)
        check([(0, here), (60, press), (120, lift)])

        // The way of a finger begins where it has touched, and the camera does not wait for a button.
        line = pace()
        [here, press, there, .turn(dx: 1, dy: 0)].forEach(line.take)
        wait(until: 0.5)
        line.take(lift)
        check([(0, here), (0, .turn(dx: 1, dy: 0)), (60, press), (60, there), (500, lift)])

        // Other buttons do not wait, and a long press ends at once.
        line = pace()
        [.key(w, down: true), .key(d, down: true)].forEach(line.take)
        wait(until: 0.01)
        line.take(.key(w, down: false))
        wait(until: 0.3)
        [.key(d, down: false), .key(w, down: true)].forEach(line.take)
        check([(0, .key(w, down: true)), (0, .key(d, down: true)), (60, .key(w, down: false)), (300, .key(d, down: false)), (300, .key(w, down: true))])
    }
    test("slow dragging is not lost") {
        let c = make()
        press(c, .touch)
        down(c, 2, 400, 150)
        for i in 1...100 { c.move(2, 400 + Double(i) * 0.1, 150) }
        let total = take().reduce(0) { if case .turn(let dx, _) = $1 { return $0 + dx } else { return $0 } }
        check((24...25).contains(total), "\(total)")
    }
    test("the stick holds the keys of its direction") {
        let c = make()
        press(c, .touch)
        let s = at(c, Keys.stickWasd)
        down(c, 1, s.x, s.y)
        equal(take(), [])
        c.move(1, s.x, s.y - 60)
        equal(take(), [.key(w, down: true)])
        c.move(1, s.x + 50, s.y - 50)
        equal(take(), [.key(d, down: true)])
        c.move(1, s.x + 300, s.y)
        equal(take(), [.key(w, down: false)])
        equal(c.push(c.pads[0]).x, 1)
        c.up(1, 0)
        equal(take(), [.key(d, down: false)])
        for (angle, keys) in [(0, "D"), (45, "DS"), (90, "S"), (135, "SA"), (180, "A"), (225, "AW"), (270, "W"), (315, "WD")] {
            let a = Double(angle) * .pi / 180
            down(c, 1, s.x + 60 * cos(a), s.y + 60 * sin(a))
            equal(Set(take()), Set(keys.map { .key(Keys.letter($0), down: true) }))
            c.up(1, 0)
            _ = take()
        }
    }
    test("walking, turning and jumping go together") {
        let c = make()
        press(c, .touch)
        let s = at(c, Keys.stickWasd), space = at(c, Keys.space)
        down(c, 1, s.x, s.y - 60)
        down(c, 2, 450, 150)
        down(c, 3, space.x, space.y)
        c.move(2, 440, 150)
        equal(take(), [.key(w, down: true), .key(Keys.space, down: true), .turn(dx: -25, dy: 0)])
        c.release()
        equal(Set(take()), [.key(w, down: false), .key(Keys.space, down: false)])
    }
    test("two fingers on one button are one press") {
        let c = make()
        press(c, .touch)
        let e = Keys.letter("E"), b = at(c, e)
        down(c, 1, b.x, b.y)
        down(c, 2, b.x + 5, b.y)
        c.up(1, 0)
        equal(take(), [.key(e, down: true)])
        c.up(2, 0)
        equal(take(), [.key(e, down: false)])
    }
    test("hidden controls leave the whole picture to the pointer") {
        let c = make()
        press(c, .hide)
        let s = at(c, Keys.stickWasd)
        down(c, 2, s.x, s.y)
        if case .point = take().first {} else { check(false, "no pointer") }
        equal(c.visible, [])
    }
    test("nothing overlaps or leaves the screen") {
        // An iPhone SE, 13 mini, 13 Pro, 17 Pro Max and an iPad.
        for (w, h) in [(667.0, 375.0), (812, 375), (844, 390), (956, 440), (1180, 820)] {
            let c = make()
            c.resize(w, h, left: 47, right: 47)
            let all = Array(c.services.values) + c.pads.map(c.circle)
            for (i, a) in all.enumerated() {
                check(a.x - a.radius >= 47 && a.x + a.radius <= w - 47 && a.y - a.radius >= 0 && a.y + a.radius <= h, "\(w) x \(h): \(a)")
                for b in all[(i + 1)...] { check(a.distance(b.x, b.y) >= a.radius + b.radius, "\(w) x \(h): \(a) and \(b)") }
            }
        }
    }
    test("controls of the camera are not there while the finger is a pointer") {
        let c = make()
        equal(Set(c.visible.map(\.key)), [Keys.space, Keys.rightButton, Keys.escape])
    }
    test("a key held by the stick and a button is let go by the last of them") {
        let c = make()
        c.arrange([Pad(Keys.stickArrows, 92, -92, 72), Pad(Keys.arrowUp, -64, -84, 40)])
        let s = at(c, Keys.stickArrows), b = at(c, Keys.arrowUp)
        down(c, 1, s.x, s.y - 60)
        down(c, 2, b.x, b.y)
        c.up(2, 0)
        equal(take(), [.key(Keys.arrowUp, down: true)])
        c.up(1, 0)
        equal(take(), [.key(Keys.arrowUp, down: false)])
    }
    test("the wheel turns once for a press") {
        let c = make()
        c.arrange([Pad(Keys.wheelDown, 100, 200, 30)])
        down(c, 1, 100, 200)
        c.up(1, 0.1)
        equal(take(), [.wheel(up: false)])
    }
    test("a moved control stays on the screen, free of the corner, and near its side on another screen") {
        let c = make()
        for x in stride(from: -50.0, through: 900, by: 25) {
            for y in stride(from: -50.0, through: 450, by: 25) {
                let at = c.circle(c.moved(Pad(Keys.space, 0, 0, 32), x, y))
                check((32...834).contains(at.x) && (32...358).contains(at.y), "\(x) \(y): \(at)")
                check(c.services.values.allSatisfy { $0.distance(at.x, at.y) >= $0.radius + at.radius - 0.01 }, "\(x) \(y): \(at)")
                check(abs(at.x - max(32, min(x, 834))) < 0.01, "\(x) \(y): \(at)")
            }
        }
        let pad = c.moved(Pad(Keys.space, 0, 0, 32), 800, 300)
        c.resize(1000, 600)
        equal(c.circle(pad), Circle(x: 934, y: 510, radius: 32))
    }
    test("the editor selects, moves, changes, adds and removes") {
        let c = make()
        let editor = PadEditor(c) {}
        let space = at(c, Keys.space)
        editor.down(1, space.x + 5, space.y)
        editor.move(1, space.x + 8, space.y)
        equal(at(c, Keys.space), space)
        editor.move(1, space.x - 95, space.y - 50)
        check(editor.moving, "does not move")
        editor.up(1)
        equal(at(c, Keys.space), Circle(x: space.x - 100, y: space.y - 50, radius: space.radius))
        editor.setKey(Keys.letter("F"))
        editor.resize(8)
        editor.showOnly(.pointer)
        equal(editor.pad?.key, Keys.letter("F"))
        equal(editor.pad?.radius, 40)
        equal(editor.pad?.only, .pointer)
        editor.add(Keys.wheelUp)
        equal(editor.pad?.key, Keys.wheelUp)
        editor.add(Keys.wheelUp)
        let two = c.pads.suffix(2).map(c.circle)
        check(two[0].distance(two[1].x, two[1].y) >= 64, "new buttons overlap: \(two)")
        editor.remove()
        editor.remove()
        equal(editor.pad, nil)
        equal(c.pads.count, Pad.standard.count + 1)
        equal(take(), [])
    }
    test("a text is typed like on a keyboard") {
        let shift = [false, true, false, true, false, true]
        equal(Stroke.typing("aZ1!\\?").map(\.key), [0x41, 0x5A, 0x31, 0x31, 0xDC, 0xBF])
        equal(Stroke.typing("aZ1!\\?").map(\.shift), shift)
        // Letters that an American keyboard has not are given as they are.
        equal(Stroke.typing("Яé🙂"), [0x42F, 0xE9, 0x1F642].map { Stroke(letter: $0, key: 0, shift: false) })
        equal(Stroke.typing("a \r\n").map(\.key), [0x41, Keys.space, 0x0D])
    }
    test("a reset can be taken back until the next change") {
        let c = make()
        let editor = PadEditor(c) {}
        editor.add(Keys.letter("Q"))
        let own = c.pads
        editor.reset(Pad.standard)
        equal(c.pads, Pad.standard)
        editor.undoReset()
        equal(c.pads, own)
        editor.reset(Pad.standard)
        editor.add(Keys.letter("R"))
        check(!editor.canReturn, "can still return")
    }
    test("a button clicks at the place of the picture that the player has chosen") {
        let c = make()
        let editor = PadEditor(c) {}
        editor.add(Keys.spot)
        let button = at(c, Keys.spot)
        // Until a place is chosen it is the middle of the picture.
        down(c, 1, button.x, button.y)
        c.up(1, 0.1)
        equal(take(), [.point(x: 0.5, y: 0.5), .mouse(button: 0, down: true), .mouse(button: 0, down: false)])
        // The picture of 16:9 is 693 points wide here and begins 86.5 points from the left.
        editor.down(1, button.x, button.y)
        editor.up(1)
        editor.aim()
        check(editor.aiming, "waits for the place")
        editor.down(2, 86.5 + 693.0 / 4, 390.0 * 3 / 4)
        editor.up(2)
        check(!editor.aiming, "the place is taken")
        let pad = c.pads.first { $0.key == Keys.spot }!
        check(abs(pad.spotX! - 0.25) < 0.01 && abs(pad.spotY! - 0.75) < 0.001, "the place is \(pad.spotX!), \(pad.spotY!)")
        check(abs(c.spot(of: pad).x - (86.5 + 693.0 / 4)) < 1 && abs(c.spot(of: pad).y - 292.5) < 1, "it is drawn where it was chosen")
        // The button itself has not moved, and it clicks there now.
        equal(at(c, Keys.spot), button)
        down(c, 3, button.x, button.y)
        equal(take().last, .mouse(button: 0, down: true))
        check(c.pressed.contains(Keys.spot), "the button looks pressed")
        c.up(3, 0.2)
        equal(take(), [.mouse(button: 0, down: false)])
        // It is kept with the layout, and an old layout without places still opens.
        let kept = try JSONDecoder().decode([Pad].self, from: JSONEncoder().encode(c.pads))
        equal(kept, c.pads)
        let old = try JSONDecoder().decode([Pad].self, from: Data("[{\"key\":32,\"x\":10,\"y\":10,\"radius\":30}]".utf8))
        equal(old, [Pad(Keys.space, 10, 10, 30)])
        // Another key forgets the place.
        editor.down(4, button.x, button.y)
        editor.up(4)
        editor.setKey(Keys.space)
        equal(c.pads.last?.spotX, nil)
    }
}

extension Input: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine("\(self)") }
}
