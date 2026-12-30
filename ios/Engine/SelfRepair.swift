import Foundation

/// The authors of the engine have learned from the logs of their players which line means which trouble and which setting
/// helps. Their file with these rules is used unchanged (AutoTuneCore.swift). It is made to work without their app.
enum SelfRepair {
    /// The release of the engine: some rules are only for newer ones.
    private static let release = "0.3.31 (331)"

    /// Without those that would change what the player sees or chose, take room on the iPhone or only write a longer log.
    private static let rules: [AutoTuneCore.Rule] = {
        let known = AutoTuneCore.builtIn.rules
        let learned = AutoTuneCore.logRules(from: Data(AutoTuneCore.logRulesJSON.utf8), taken: Set(known.map(\.id))).rules
        return AutoTuneCore.likeliestFirst(known + learned).filter {
            AutoTuneCore.mayTryItself($0, tryOn: true) && AutoTuneCore.fits($0, build: release)
        }
    }()

    /// Takes a second or two: a log has several megabytes.
    static func signs(in log: URL, after end: Run.End, of title: String) -> Signs {
        guard let scan = AutoTuneCore.scan(fileAt: log, from: 0, rules: rules) else { return Signs() }
        let ending = end == .closed ? AutoTuneCore.Ending.killed : .crashed
        let fitting = rules.filter { rule in
            scan.shows(rule) && rule.when.contains(ending.rawValue) && !(rule.notFor ?? []).contains { title.lowercased().contains($0.lowercased()) }
        }
        return Signs(
            repairs: fitting.map { Repair(id: $0.id, lines: Dictionary($0.lines.map { ($0.key, $0.value) }) { $1 }) },
            seen: Set(rules.filter(scan.showsSign).map(\.id))
        )
    }
}
