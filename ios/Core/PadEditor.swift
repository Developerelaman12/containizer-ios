import Foundation

/// Changes the layout of `controls` while the player drags and taps them.
final class PadEditor {
    private let controls: Controls
    private let changed: () -> Void
    private(set) var selected: Int?
    var pad: Pad? { selected.flatMap { controls.pads.indices.contains($0) ? controls.pads[$0] : nil } }

    /// The next touch tells where the selected button of `Keys.spot` clicks.
    private(set) var aiming = false
    /// The selected control follows the finger now.
    private(set) var moving = false
    /// The layout before `reset`, until something else is changed.
    private var before: [Pad]?
    var canReturn: Bool { before != nil }

    private var finger: Int?
    private var start = (x: 0.0, y: 0.0), grab = (x: 0.0, y: 0.0)

    init(_ controls: Controls, changed: @escaping () -> Void) {
        self.controls = controls
        self.changed = changed
    }

    func aim() {
        guard pad?.key == Keys.spot else { return }
        aiming = true
        changed()
    }

    func down(_ id: Int, _ x: Double, _ y: Double) {
        guard finger == nil else { return }
        if aiming {
            aiming = false
            let at = controls.part(x, y)
            return change { var pad = $0; (pad.spotX, pad.spotY) = (at.x, at.y); return pad }
        }
        selected = controls.find(x, y, among: controls.pads)
        if let pad {
            let c = controls.circle(pad)
            (finger, start, grab) = (id, (x, y), (c.x - x, c.y - y))
        }
        changed()
    }

    func move(_ id: Int, _ x: Double, _ y: Double) {
        guard id == finger else { return }
        // A tap only selects, even if the finger trembles.
        if hypot(x - start.x, y - start.y) > 6 { moving = true }
        if moving { change { controls.moved($0, x + grab.x, y + grab.y) } }
    }

    func up(_ id: Int) { if id == finger { stop() } }

    func stop() {
        finger = nil
        moving = false
        changed()
    }

    /// A new button appears in the middle, or beside it if the place is taken.
    func add(_ key: Int) {
        let radius = Self.radius(key), w = controls.width, h = controls.height
        // From the middle to the sides: 0, -1, 1, -2, 2...
        let spots: [Double] = (0...8).map { (i: Int) -> Double in
            let step = i % 2 == 0 ? i / 2 : -(i + 1) / 2
            return w / 2 + Double(step) * (radius * 2 + 8)
        }
        let free = spots.first { x in
            controls.pads.allSatisfy { let c = controls.circle($0); return c.distance(x, h / 2) >= c.radius + radius }
        }
        controls.arrange(controls.pads + [controls.moved(Pad(key, 0, 0, radius), free ?? w / 2, h / 2)])
        selected = controls.pads.count - 1
        before = nil
        changed()
    }

    func setKey(_ key: Int) {
        change {
            var pad = $0
            if Keys.isStick(key) != Keys.isStick(pad.key) { pad.radius = Self.radius(key) }
            pad.key = key
            if key != Keys.spot { (pad.spotX, pad.spotY) = (nil, nil) }
            return pad
        }
    }

    func resize(_ step: Double) {
        change {
            let c = controls.circle($0)
            var pad = $0
            pad.radius = max(Keys.isStick(pad.key) ? 48 : 20, min(pad.radius + step, 110))
            return controls.moved(pad, c.x, c.y)
        }
    }

    func showOnly(_ touch: Touch?) {
        change { var pad = $0; pad.only = touch; return pad }
    }

    func remove() {
        guard let at = selected else { return }
        aiming = false
        var pads = controls.pads
        pads.remove(at: at)
        (selected, before) = (nil, nil)
        controls.arrange(pads)
        changed()
    }

    func reset(_ pads: [Pad]) {
        (selected, before) = (nil, controls.pads)
        controls.arrange(pads)
        changed()
    }

    func undoReset() {
        guard let pads = before else { return }
        controls.arrange(pads)
        before = nil
        changed()
    }

    private func change(_ how: (Pad) -> Pad) {
        guard let at = selected else { return }
        var pads = controls.pads
        pads[at] = how(pads[at])
        controls.arrange(pads)
        before = nil
        changed()
    }

    private static func radius(_ key: Int) -> Double { Keys.isStick(key) ? 72 : 32 }
}
