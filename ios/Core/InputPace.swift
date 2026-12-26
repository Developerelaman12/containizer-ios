import Foundation

/// Many games look at the mouse and the keyboard only once per picture. They miss a tap that is shorter, and a press
/// that comes together with the pointer. So a button changes only when its last change, or the way of the pointer to
/// this place, is two pictures of a slow game old. What cannot be told yet waits, and nothing changes places with it.
final class InputPace {
    static let step = 0.06

    private enum Button: Hashable { case mouse(Int), key(Int) }

    private struct Line {
        var waiting: [Input] = []
        var last = -Double.infinity
        var timer = false
    }

    private var lines: [Button: Line] = [:]
    private let now: () -> Double
    private let after: (Double, @escaping () -> Void) -> Void
    private let send: (Input) -> Void

    /// `after` does something later, in seconds.
    init(now: @escaping () -> Double, after: @escaping (Double, @escaping () -> Void) -> Void, send: @escaping (Input) -> Void) {
        (self.now, self.after, self.send) = (now, after, send)
    }

    func take(_ input: Input) {
        let button: Button
        switch input {
        // A press belongs to the place where the pointer came for it.
        case .point: button = .mouse(0)
        case .mouse(let number, _): button = .mouse(number)
        case .key(let key, _): button = .key(key)
        case .turn, .wheel: return send(input)
        }
        lines[button, default: Line()].waiting.append(input)
        go(button)
    }

    private func go(_ button: Button) {
        while let next = lines[button]?.waiting.first {
            let time = now(), early = lines[button]!.last + Self.step - time
            if case .point = next {} else if early > 0 {
                guard !lines[button]!.timer else { return }
                lines[button]!.timer = true
                return after(early) { [weak self] in
                    self?.lines[button]?.timer = false
                    self?.go(button)
                }
            }
            lines[button]!.waiting.removeFirst()
            lines[button]!.last = time
            send(next)
        }
    }
}
