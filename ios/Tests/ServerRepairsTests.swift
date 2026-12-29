import Foundation

func serverRepairsTests() {
    var game = Game(title: "A", folder: "A", exe: "A/Bin/FnafBag.exe", report: GameReport(architecture: .x64, engine: .godot, graphicsApi: nil, findings: []))
    func read(_ text: String) -> ServerRepairs? { ServerRepairs(Data((ServerRepairs.head + "\n" + text).utf8)) }

    test("the server repairs single games, engines and all games") {
        let server = try given(read("""
        # For people.
        [FNAFBAG.exe]
        args = --one two=2
        MADEIRA_B = game
        swap-mb = 2048
        [engine:godot]
        MADEIRA_A = engine
        MADEIRA_B = engine
        [engine:unity]
        MADEIRA_C = 1
        [all]
        MADEIRA_A = all
        MADEIRA_D = all
        """))
        let plan = LaunchPlan(game, server: server)
        equal(["MADEIRA_A", "MADEIRA_B", "MADEIRA_C", "MADEIRA_D", "MADEIRA_ARGS"].map { plan.environment[$0] }, ["engine", "game", nil, "all", "--one two=2"])
        equal([plan.settings["env.MADEIRA_B"], plan.settings["swap-mb"]], ["game", "2048"])
        game.exe = "A/other.exe"
        equal(LaunchPlan(game, server: server).environment["MADEIRA_B"], "engine")
        equal(LaunchPlan(game, server: ServerRepairs()), LaunchPlan(game))
        game.exe = "A/Bin/FnafBag.exe"
    }
    test("the server wins over the app, and the game's own log over the server") {
        let server = try given(read("[all]\nMADEIRA_DXMT_NIL_PSO_SKIP =\nMADEIRA_COVER_WINDOW_MS = 9\npool = 640\nargs ="))
        let plan = LaunchPlan(game, server: server)
        equal([plan.environment["MADEIRA_DXMT_NIL_PSO_SKIP"], plan.environment["MADEIRA_COVER_WINDOW_MS"], plan.environment["MADEIRA_ARGS"]], [nil, "9", ""])
        equal(plan.codeMemory, 640)
        equal(LaunchPlan(game, server: try given(read("[all]\npool = 99999"))).codeMemory, 1024)
        var care = Care()
        care.learn(Run(end: .failed, seconds: 5, shown: true), Signs(repairs: [Repair(id: "a", lines: ["env.MADEIRA_COVER_WINDOW_MS": "7"])], seen: []), plan)
        equal(LaunchPlan(game, care: care, server: server).environment["MADEIRA_COVER_WINDOW_MS"], "7")
    }
    test("the server cannot say what to start, and nothing strange gets through") {
        let server = try given(read("""
        MADEIRA_BEFORE = 1
        [all]
        MADEIRA_EXE = evil.exe
        MADEIRA_WORKDIR = x
        MADEIRA_PATH = ../x
        MADEIRA_BACK = C:\\x
        DYLD_INSERT_LIBRARIES = x
        PATH = x
        MADEIRA_lower = 1
        MADEIRA_WORD = привет
        no sign here
        MADEIRA_LONG = \(String(repeating: "x", count: 301))
        MADEIRA_FINE = 1
        """))
        let plain = LaunchPlan(game), plan = LaunchPlan(game, server: server)
        equal(plan.environment, plain.environment.merging(["MADEIRA_FINE": "1"]) { $1 })
        equal(plan.settings, plain.settings.merging(["env.MADEIRA_FINE": "1"]) { $1 })
    }
    test("something else from the server does not replace good repairs") {
        let places = Places(documents: folder("repairs/documents"), support: folder("repairs/support"))
        equal(ServerRepairs.kept(places), ServerRepairs())
        check(ServerRepairs.keep(Data((ServerRepairs.head + "\r\n[all]\r\nMADEIRA_A = 1\r\n").utf8), places), "good ones were refused")
        for bad in ["", "<html>Sign in</html>", "Containizer repairs 2\n[all]\nMADEIRA_A = 2", ServerRepairs.head + String(repeating: "\n#", count: ServerRepairs.most)] {
            check(!ServerRepairs.keep(Data(bad.utf8), places), "took something else")
        }
        check(!ServerRepairs.keep(Data([0xff, 0xfe, 0x00]), places), "took what is not a text")
        equal(LaunchPlan(game, server: ServerRepairs.kept(places)).environment["MADEIRA_A"], "1")
    }
}

private func given<T>(_ value: T?) throws -> T {
    guard let value else { throw CocoaError(.fileReadCorruptFile) }
    return value
}
