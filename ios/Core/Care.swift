import Foundation

/// Other settings of the engine that may help a game after a failure.
struct Repair: Codable, Equatable {
    /// Its name in the list of the engine.
    var id: String
    /// As in the settings file of the engine: "env.NAME" is for its environment.
    var lines: [String: String]

    /// More of the same, such as the next step of saving memory.
    func goesOn(from other: Repair) -> Bool {
        guard lines.count == 1, other.lines.count == 1, let (name, value) = lines.first, let more = Int(value), let less = other.lines[name].flatMap(Int.init) else { return false }
        return more > less
    }
}

/// What the log of a game tells.
struct Signs: Equatable {
    /// What may help, the likeliest first.
    var repairs: [Repair] = []
    /// Every trouble that was seen, by the names of the repairs. Also if its repair was on.
    var seen: Set<String> = []
}

/// One try to play a game.
struct Run: Codable, Equatable {
    enum End: String, Codable {
        /// The player has left.
        case left
        /// The game has ended by itself with an error.
        case failed
        /// The whole app was closed together with the game.
        case closed
    }

    var end: End
    var seconds: Double
    /// Something of the game was on the screen.
    var shown: Bool

    /// Long enough to say that it works, or that nothing will come any more.
    var isLong: Bool { seconds >= 60 }
    /// A player who leaves a black screen after a minute has not left a game that works.
    var isBad: Bool { end != .left || (!shown && isLong) }

    func isFurther(than other: Run) -> Bool {
        shown == other.shown ? seconds >= max(other.seconds + 30, other.seconds * 1.5) : shown
    }
}

/// A game that has failed gets another start with settings that fit its log. What helps stays, what does not is never tried
/// again. So many games get well without a new version of the app.
struct Care: Codable, Equatable {
    /// These have helped.
    private(set) var kept: [Repair] = []
    /// For the next start.
    private(set) var trial: Repair?
    /// These have not helped.
    private(set) var tried: [Repair] = []
    /// The failure because of which there is a trial.
    private var before: Run?

    /// All settings for the next start.
    var lines: [String: String] { (kept + [trial].compactMap { $0 }).reduce(into: [:]) { $0.merge($1.lines) { _, new in new } } }

    /// `plan` is how the game was started: what was on already cannot help.
    mutating func learn(_ run: Run, _ signs: Signs, _ plan: LaunchPlan) {
        if let repair = trial {
            // Too short to tell.
            if !run.isBad, !run.isLong { return }
            // The game may fail for another reason later. If it got further, this one was still right.
            let helps = !signs.seen.contains(repair.id) && (!run.isBad || before.map(run.isFurther) == true)
            if helps { kept.append(repair) } else { tried.append(repair) }
            (trial, before) = (nil, nil)
        }
        guard run.isBad else { return }
        trial = signs.repairs.first { repair in
            kept.allSatisfy { repair.goesOn(from: $0) || Set($0.lines.keys).isDisjoint(with: repair.lines.keys) } && !tried.contains { $0.id == repair.id || $0.lines == repair.lines }
                && !repair.lines.allSatisfy { plan.has($0.key, $0.value) }
        }
        before = trial == nil ? nil : run
    }

    static func keep(_ places: Places) -> PerGame<Care> { PerGame(folder: places.support.appendingPathComponent("care")) }
}
