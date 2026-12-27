import Foundation

func careTests() {
    let report = GameReport(architecture: .x64, engine: nil, graphicsApi: nil, findings: [])
    let game = Game(title: "A", folder: "A", exe: "A/a.exe", report: report)
    let net = Repair(id: "net", lines: ["env.NET": "1"]), film = Repair(id: "film", lines: ["env.FILM": "1", "pool": "896"])
    let crash = Run(end: .failed, seconds: 50, shown: true), good = Run(end: .left, seconds: 600, shown: true)
    func plan(_ care: Care) -> LaunchPlan { LaunchPlan(game, care: care) }
    func after(_ runs: (Run, Signs)...) -> Care {
        runs.reduce(into: Care()) { care, run in care.learn(run.0, run.1, plan(care)) }
    }
    let both = Signs(repairs: [net, film], seen: ["net", "film"])

    test("a game that has failed starts with other settings") {
        let care = after((crash, both))
        equal(care.trial, net)
        equal(plan(care).environment["NET"], "1")
        equal(plan(care).settings["env.NET"], "1")
        equal(plan(care).codeMemory, 512)
        equal(plan(Care()).settings, [:])
        // Nothing to learn from a game that works, and nothing to try without a sign.
        equal(after((good, both)), Care())
        equal(after((crash, Signs())), Care())
    }
    test("what has helped stays") {
        let care = after((crash, both), (good, Signs()), (good, Signs()))
        equal(care.kept, [net])
        equal(care.trial, nil)
        equal(care.lines, ["env.NET": "1"])
    }
    test("a short visit tells nothing") {
        equal(after((crash, both), (Run(end: .left, seconds: 20, shown: true), Signs())).trial, net)
    }
    test("what has not helped is never tried again") {
        var care = after((crash, both), (crash, both))
        equal(care.tried, [net])
        equal(care.trial, film)
        equal(plan(care).codeMemory, 896)
        equal(plan(care).environment["NET"], nil)
        care.learn(crash, both, plan(care))
        equal(care.trial, nil)
        equal(care.lines, [:])
    }
    test("a game that gets further may have two troubles") {
        let later = Run(end: .failed, seconds: 300, shown: true)
        var care = after((crash, both), (later, Signs(repairs: [film], seen: ["film"])))
        equal(care.kept, [net])
        equal(care.trial, film)
        equal(care.lines.count, 3)
        // The same trouble again, only later: it did not help.
        care = after((crash, both), (later, both))
        equal(care.kept, [])
        equal(care.trial, film)
    }
    test("a black screen is a failure too") {
        equal(after((Run(end: .left, seconds: 90, shown: false), both)).trial, net)
        equal(after((Run(end: .left, seconds: 20, shown: false), both)).trial, nil)
        equal(after((Run(end: .closed, seconds: 5, shown: false), both)).trial, net)
        // Now it is on the screen.
        equal(after((Run(end: .closed, seconds: 90, shown: false), both), (Run(end: .closed, seconds: 40, shown: true), Signs())).kept, [net])
    }
    test("what was on already cannot help") {
        var ddlc = game
        ddlc.exe = "A/DDLC.exe"
        var care = Care()
        care.learn(crash, Signs(repairs: [Repair(id: "a", lines: ["env.MADEIRA_IMPORT_APPDIR": "1"]), film], seen: []), LaunchPlan(ddlc))
        equal(care.trial, film)
    }
    test("a game keeps its repairs") {
        let store = Care.keep(Places(documents: folder("care-d"), support: folder("care-s")))
        let care = after((crash, both), (good, Signs()), (crash, both))
        try store.write(care, game)
        equal(store.read(game), care)
        store.remove(game)
        equal(store.read(game), nil)
    }
}
