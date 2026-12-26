import Foundation

func nightTests() {
    test("night is from 8 in the evening to 6 in the morning by the clock of the phone") {
        var here = Calendar(identifier: .gregorian)
        here.timeZone = TimeZone(secondsFromGMT: 6 * 3600)!
        func at(_ hour: Int, _ minute: Int) -> Bool {
            Night.has(here.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: hour, minute: minute))!, here)
        }
        equal([at(6, 0), at(12, 0), at(19, 59)], [false, false, false])
        equal([at(20, 0), at(23, 59), at(0, 0), at(5, 59)], [true, true, true, true])
    }
    test("stars pass by to the left, stay in the sky and twinkle") {
        for time in stride(from: 0.0, to: 900_000_000, by: 77_777_777.7) {
            for star in Star.all {
                check((-0.04...1.04).contains(star.x(time)), "a star is at \(star.x(time))")
                check((0...1).contains(star.light(time)), "a star shines with \(star.light(time))")
            }
        }
        let star = Star.all.first { $0.near > 0.5 && $0.x(0) > 0.5 }!
        check(star.x(10) < star.x(0) && star.x(10) > star.x(0) - 0.05, "from \(star.x(0)) to \(star.x(10))")
        check(Set((0..<20).map { star.light(Double($0)) }).count > 10, "it does not twinkle")
        let seen = Star.all.filter { (0...1).contains($0.y) }
        check(seen.count > 330, "only \(seen.count) stars")
        check((8...60).contains(seen.filter { $0.near > 0.8 }.count), "\(seen.filter { $0.near > 0.8 }.count) bright stars")
    }
    test("a star falls now and then, across the picture and not for long") {
        let step = 1.0 / 30, start = 820_000_000.0
        let falls = stride(from: start, to: start + 110, by: step).map { FallingStar($0) }
        let share = Double(falls.compactMap { $0 }.count) / Double(falls.count)
        check((0.07...0.09).contains(share), "\(share) of the time")
        for star in falls.compactMap({ $0 }) {
            check(star.head.x <= star.tail.x && star.head.y >= star.tail.y, "it flies backwards")
            check((-0.1...1).contains(star.head.x) && (0...1).contains(star.head.y), "it is at \(star.head)")
            check((0...1).contains(star.light), "it shines with \(star.light)")
        }
        check(Set(falls.compactMap { $0.map { Int($0.tail.x * 1000) } }).count > 50, "always at the same place")
    }
}
