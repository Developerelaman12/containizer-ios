import Foundation

func fullnessTests() {
    func slow(_ used: Int, _ left: Int) -> String { "[footprint] rev=ml358 phys=\(used) MB (peak 4000) internal=9 MB graphics=1 MB purgeable=0 MB left=\(left) MB unnamed=1 MB\n" }
    func fast(_ used: Int) -> String { "[footprint] rev=ml1060 fast phys=\(used) MB compressed=1 MB\n" }
    func read(_ log: String) -> Fullness? { Fullness.read(Data(log.utf8)) }
    let game = Game(title: "A", folder: "A", exe: "A/a.exe", report: GameReport(architecture: .x64, engine: .unity, graphicsApi: nil, findings: []))
    let room = Room(game: 1 << 30, free: 50 << 30, readsPacked: false)
    func plan(_ care: Care, _ game: Game = game, _ room: Room = room, _ server: ServerRepairs = ServerRepairs()) -> LaunchPlan { LaunchPlan(game, room: room, care: care, server: server) }
    var full = Signs(repairs: [Repair(id: "net", lines: ["env.NET": "1"])], seen: ["net"])
    full.add(Fullness(used: 4066, limit: 4096))
    func run(_ seconds: Double, _ end: Run.End = .closed) -> Run { Run(end: end, seconds: seconds, shown: true) }

    test("the log tells how full the memory was") {
        equal(read("a\n" + slow(2100, 1996) + fast(3000) + fast(4066) + "b"), Fullness(used: 4066, limit: 4096))
        equal(read(slow(3983, 113) + "[footprint] rev=detail-2 phone free=171 MB wired=1376 MB (cycle=44)\n"), Fullness(used: 3983, limit: 4096))
        // These were the last numbers of real games: closed by iOS, stood still, failed in the engine.
        equal([slow(4047, 48), slow(3327, 768), slow(2111, 1984)].map { read($0)?.isFull }, [true, false, false])
        equal(read(slow(1900, 148))?.isFull, true)
        // The limit is not known everywhere.
        equal([read(""), read(fast(4000)), read(slow(4000, -1)), read("[footprint] rev=ml")], [nil, nil, nil, nil])
    }
    test("a game that has filled the memory saves more of it next time") {
        var care = Care()
        care.learn(run(80), full, plan(care))
        equal(care.trial?.id, "memory-1")
        let first = plan(care)
        equal([first.settings["swap-mb"], first.settings["vram-mb"], first.settings["saving"]], ["8192", "768", nil])
        equal(["MADEIRA_DXMT_BC_ASTC", "MADEIRA_DXMT_ASTC_CLAMP", "CONTAINIZER_FILE_BUFFERS", "DXMT_CONFIG"].map { first.environment[$0] }, ["1", "1", nil, nil])
        // Much further, but full again: the first step stays, and the second one comes.
        care.learn(run(400), full, first)
        equal(care.kept.map(\.id), ["memory-1"])
        let second = plan(care)
        equal([second.saving, second.codeMemory], [2, 384])
        equal(["MADEIRA_DXMT_ASTC_CLAMP", "CONTAINIZER_FILE_BUFFERS"].map { second.environment[$0] }, ["2", "1"])
        equal(second.settings["vram-mb"], "512")
        care.learn(run(900, .left), Signs(), second)
        equal([care.kept.map(\.id), care.tried.map(\.id)], [["memory-1", "memory-2"], []])
        equal(plan(care).saving, 2)
        // Nothing more can be saved: another sign gets its turn.
        care.learn(run(900), full, plan(care))
        equal(care.trial?.id, "net")
        equal(plan(care).saving, 2)
    }
    test("saving that does not help is taken back") {
        var care = Care()
        for _ in 0..<3 { care.learn(run(80), full, plan(care)) }
        equal(care.tried.map(\.id), ["memory-1", "memory-2"])
        equal([care.trial?.id, String(plan(care).saving)], ["net", "0"])
    }
    test("a game with enough memory is left as it is") {
        var signs = Signs()
        signs.add(Fullness(used: 2111, limit: 4095))
        signs.add(nil)
        equal(signs, Signs())
        equal(plan(Care()).environment["MADEIRA_DXMT_BC_ASTC"], nil)
        equal(plan(Care()).codeMemory, 512)
    }
    test("each kind of game saves in its own way") {
        let server = ServerRepairs(Data("Containizer repairs 1\n[a.exe]\nsaving = 2".utf8))!
        equal(plan(Care(), game, room, server).saving, 2)
        equal(plan(Care(), game, room, ServerRepairs(Data("Containizer repairs 1\n[all]\nsaving = 99".utf8))!).saving, 2)
        var old = game
        old.report.architecture = .x86
        let small = plan(Care(), old, room, server)
        equal([small.settings["swap-mb"], small.environment["CONTAINIZER_FILE_BUFFERS"], small.environment["MADEIRA_DXMT_ASTC_CLAMP"]], [nil, nil, "2"])
        // The iPhone 15 Pro and later read packed pictures as they are.
        let new = plan(Care(), game, Room(game: 1 << 30, free: 50 << 30, readsPacked: true), server)
        equal([new.environment["MADEIRA_DXMT_BC_ASTC"], new.environment["DXMT_CONFIG"]], [nil, "d3d11.mipClampBC=2"])
        let heavy = plan(Care(), game, Room(game: 4 << 30, free: 50 << 30, readsPacked: false), server)
        equal(heavy.environment["DXMT_CONFIG"], "d3d11.mipClampBC=3")
        var unreal = game
        unreal.report.engine = .unreal
        equal([plan(Care(), unreal), plan(Care(), unreal, room, server)].map { $0.environment["MADEIRA_FILM_LINES"] }, ["720", "540"])
    }
}
