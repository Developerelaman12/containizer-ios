import Foundation

/// From evening to morning the app shows stars behind the games and plays its music.
enum Night {
    /// By the clock of the phone: from 8 in the evening to 6 in the morning.
    static func has(_ date: Date, _ calendar: Calendar = .current) -> Bool {
        !(6..<20).contains(calendar.component(.hour, from: date))
    }

    /// NIGHT=1 or 0 decides it for a look at the screens.
    static var now: Bool { ProcessInfo.processInfo.environment["NIGHT"].map { $0 == "1" } ?? has(Date()) }
}

/// The same numbers every time, unlike those of the system.
struct Dice {
    var state: UInt64

    mutating func roll(_ from: Double, _ to: Double) -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return from + (to - from) * Double(state >> 40) / Double(1 << 24)
    }
}

/// Places are parts of the screen, times are seconds.
struct Star {
    enum Hue { case white, blue, warm }

    /// From 0, very far, to 1. Near ones are larger, brighter and pass by faster.
    let near: Double
    let y: Double
    let hue: Hue
    private let start, full, pace, phase: Double

    /// The same sky every night.
    static let all: [Star] = {
        var dice = Dice(state: 7)
        return (0..<420).map { _ in Star(&dice) }
    }()

    private init(_ dice: inout Dice) {
        near = pow(dice.roll(0, 1), 3.2)
        start = dice.roll(0, 1)
        // Most of the far ones lie in a band across the sky.
        let banded = near < 0.35 && dice.roll(0, 1) < 0.6
        let aside = dice.roll(0, 1) + dice.roll(0, 1) + dice.roll(0, 1) - 1.5
        y = banded ? 0.98 - 0.86 * start + 0.34 * aside : dice.roll(0, 1)
        full = (0.4 + 0.6 * near) * dice.roll(0.55, 1)
        (pace, phase) = (dice.roll(0.5, 1.6), dice.roll(0, 2 * .pi))
        let color = dice.roll(0, 1)
        hue = color < 0.16 ? .warm : color < 0.45 ? .blue : .white
    }

    /// In points.
    var radius: Double { 0.5 + 1.2 * near }

    /// Leaves at the left and comes back at the right, a little outside of the screen.
    func x(_ time: Double) -> Double {
        let way = start - time * (0.0006 + 0.0034 * near)
        return (way - way.rounded(.down)) * 1.08 - 0.04
    }

    /// It twinkles, from 0 to 1.
    func light(_ time: Double) -> Double {
        full * (1 - (0.25 + 0.35 * near) * (0.5 + 0.5 * sin(time * pace + phase)))
    }
}

/// A falling star, one every 11 seconds.
struct FallingStar {
    let head, tail: (x: Double, y: Double)
    let light: Double

    /// Nil while there is none in the sky.
    init?(_ time: Double) {
        let turn = (time / 11).rounded(.down), way = (time - turn * 11) / 0.9
        guard way < 1 else { return nil }
        var dice = Dice(state: UInt64(bitPattern: Int64(turn)))
        _ = dice.roll(0, 1)
        let x = dice.roll(0.3, 0.95), y = dice.roll(0.02, 0.3), left = dice.roll(0.2, 0.31), down = dice.roll(0.18, 0.31)
        func at(_ part: Double) -> (x: Double, y: Double) { (x - left * part, y + down * part) }
        (head, tail) = (at(min(1, way * 1.15)), at(max(0, way * 1.15 - 0.35)))
        light = sin(.pi * way)
    }
}
