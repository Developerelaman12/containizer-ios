import Foundation

/// How full the memory of the app was when a game has ended, in MB. iOS closes an app at its limit without a word, but the
/// engine writes both numbers into its log all the time.
struct Fullness: Equatable {
    var used: Int
    var limit: Int

    /// Two thousand megabytes were free when the engine itself had failed, and less than 60 when iOS closed the app. Between
    /// two lines of the log a game that loads takes some hundreds.
    var isFull: Bool { limit > 0 && limit - used < limit / 8 }

    /// The last lines count. Nil if the log says nothing.
    ///
    ///     [footprint] rev=ml358 phys=3327 MB (peak 3341) … left=768 MB unnamed=12 MB
    ///     [footprint] rev=ml1060 fast phys=4084 MB compressed=2764 MB
    static func read(_ log: Data) -> Fullness? {
        let mark = Data("[footprint] rev=ml".utf8)
        var used: Int?, limit: Int?, end = log.endIndex
        // Many lines a minute, so the end of the log is enough.
        let start = log.index(end, offsetBy: -min(log.count, 4 << 20))
        while limit == nil, let found = log.range(of: mark, options: .backwards, in: start..<end) {
            end = found.lowerBound
            let line = String(decoding: log[found.upperBound...].prefix(400).prefix { $0 != 0x0A }, as: UTF8.self)
            guard let now = number("phys=", line) else { continue }
            used = used ?? now
            if let left = number("left=", line), left >= 0 { limit = now + left }
        }
        guard let used, let limit else { return nil }
        return Fullness(used: used, limit: limit)
    }

    private static func number(_ name: String, _ line: String) -> Int? {
        guard let found = line.range(of: name) else { return nil }
        return Int(line[found.upperBound...].prefix { $0 == "-" || $0.isNumber })
    }

    /// A game that has filled the memory saves more of it next time, step by step. `LaunchPlan` says what a step means.
    static let steps = (1...LaunchPlan.mostSaving).map { Repair(id: "memory-\($0)", lines: [LaunchPlan.savingName: String($0)]) }
}

extension Signs {
    /// This is surer than any other sign. It is not among the `seen` ones: a game that fills the memory again, only much
    /// later, was helped all the same.
    mutating func add(_ fullness: Fullness?) {
        if fullness?.isFull == true { repairs = Fullness.steps + repairs }
    }
}
