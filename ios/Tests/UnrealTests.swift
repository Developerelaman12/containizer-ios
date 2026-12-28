import Foundation

func unrealTests() {
    let report = GameReport(architecture: .x64, engine: .unreal, graphicsApi: nil, findings: [])
    let game = Game(title: "A", folder: "A", exe: "A/Night/Binaries/Win64/Night-Win64-Shipping.exe", report: report)
    let old = Room(game: 1 << 30, free: 50 << 30, readsPacked: false), new = Room(game: 1 << 30, free: 50 << 30, readsPacked: true)
    func after(_ runs: [Work]..., from room: Room = old) -> Sharpness { runs.reduce(into: Sharpness(room: room)) { $0.learn($1) } }

    test("the work of the video chip is read from the log") {
        let log = """
        err:   [gpu-perf] ml1254 64 frames in 2889 ms (22.2 fps): GPU busy 2871 ms = 99% (44.9 ms/frame), 10.0 cmdbufs/frame | readback Map waits 0.00/frame, 0.0 ms/frame (0.00/frame on unsubmitted work) | draws/frame 446
        err:   [gpu-perf] something else
        err:   [gpu-perf] ml1254 64 frames in 1070 ms (59.8 fps): GPU busy 320 ms = 30% (5.0 ms/frame), 5.8 cmdbufs/frame
        err:   [gpu-perf] ml1254 64 fra
        """
        equal(Work.read(Data(log.utf8)), [Work(seconds: 2.889, frame: 2871.0 / 64), Work(seconds: 1.07, frame: 5)])
        // The player had a long break.
        equal(Work.read(Data("[gpu-perf] ml1254 64 frames in 900000 ms (0.1 fps): GPU busy 640 ms = 0%".utf8)), [Work(seconds: 12.8, frame: 10)])
        // Also from the middle of a longer one, whose numbers do not start at 0.
        equal(Work.read(Data(("x" + log).utf8).dropFirst()).count, 2)
        equal(Work.read(Data()), [])
    }
    test("a heavy game draws fewer pixels the next time") {
        equal([after().percent, after(from: new).percent], [80, 100])
        let heavy = [Work(seconds: 60, frame: 6), Work(seconds: 60, frame: 45)]
        equal(after(heavy, from: new).percent, 70)
        equal(after(heavy).percent, 60)
        // Not smaller than that.
        equal(after(heavy, heavy, heavy).percent, 60)
        // One hard minute of ten is no reason, and neither is a short look.
        equal(after([Work(seconds: 540, frame: 16), Work(seconds: 60, frame: 45)]).percent, 80)
        equal(after([Work(seconds: 50, frame: 45)]).percent, 80)
        equal(after([]).percent, 80)
        // A light game gets all its pixels, but not one that was too slow with them.
        let light = [Work(seconds: 100, frame: 8)]
        equal(after(light).percent, 100)
        equal(after(heavy, light).percent, 60)
        equal(after(light, heavy, light).percent, 70)
    }
    test("a game made with Unreal is told about the phone") {
        func plan(_ room: Room, _ sharpness: Sharpness, _ engine: GameEngine = .unreal) -> [String: String] {
            var other = game
            other.report.engine = engine
            return LaunchPlan(other, room: room, sharpness: sharpness).unreal
        }
        equal(plan(old, after())["r.ScreenPercentage"], "80")
        equal(plan(old, after())["r.RenderTargetPoolMin"], "200")
        equal(plan(new, after(from: new)), [:])
        equal(plan(old, after(), .unity), [:])
        let small = Room(game: 1 << 30, free: 50 << 30, readsPacked: false, memory: 2 << 30)
        equal(["r.ScreenPercentage", "r.Streaming.PoolSize"].map { plan(small, after(from: small))[$0] }, ["65", "400"])
        equal(Unreal.project(of: game), "Night")
        equal(Unreal.project(of: Game(title: "B", folder: "B", exe: "B/b.exe", report: report)), nil)
    }
    test("an Unreal game is not held at 30 frames") {
        equal(Unreal.faster("[A]\r\nFrameRateLimit=30.000000\r\nB=1\r\n"), "[A]\r\nFrameRateLimit=60.000000\r\nB=1\r\n")
        equal(Unreal.faster("FrameRateLimit=30.000000\nB=1"), "FrameRateLimit=60.000000\nB=1")
        // No limit, a higher one and other lines stay.
        for text in ["FrameRateLimit=0.000000\r\n", "FrameRateLimit=120.000000\r\n", "FrameRateLimit=60.000000", "MyFrameRateLimit=30\r\n", ""] { equal(Unreal.faster(text), text) }
    }
    test("the settings of an Unreal game keep what the player wrote") {
        let ours = ["r.A": "1", "r.B": "2"]
        equal(Unreal.merged("", ours, before: [:]), "[SystemSettings]\r\nr.A=1\r\nr.B=2\r\n")
        let whole = "[Core.System]\r\nPaths=../../x\r\n\r\n[SystemSettings]\r\nr.b=5\r\nr.C=3\r\n\r\n[Other]\r\nr.A=9\r\n"
        let merged = Unreal.merged(whole, ours, before: [:])
        equal(merged, "[Core.System]\r\nPaths=../../x\r\n\r\n[SystemSettings]\r\nr.A=1\r\nr.b=5\r\nr.C=3\r\n\r\n[Other]\r\nr.A=9\r\n")
        // Nothing to do the second time. Then other values, and one that is not needed any more.
        equal(Unreal.merged(merged, ours, before: ours), merged)
        equal(Unreal.merged("[SystemSettings]\nr.A=1\nr.B=2\n", ["r.A": "7"], before: ours), "[SystemSettings]\r\nr.A=7\r\n")
        equal(Unreal.merged("[Core.System]\r\nPaths=x", ours, before: [:]), "[Core.System]\r\nPaths=x\r\n\r\n[SystemSettings]\r\nr.A=1\r\nr.B=2\r\n")
    }
    test("the settings lie where the game looks for them") {
        let root = folder("unreal")
        let places = Places(documents: root.appendingPathComponent("documents"), support: root.appendingPathComponent("support"))
        // As on the iPhone: only one of them is in use.
        for other in ["Public", "madeira", "mythic"] { _ = folder("unreal/documents/wine/drive_c/users/" + other) }
        let user = folder("unreal/documents/wine/drive_c/users/mobile")
        let config = user.appendingPathComponent("AppData/Local/Night/Saved/Config")
        func text(_ path: String) -> String? { try? String(contentsOf: config.appendingPathComponent(path), encoding: .utf8) }
        let lines = ["r.ScreenPercentage": "80", "r.X": "1"]
        try Unreal.write(lines, for: game, places, user: "mobile")
        // Before its first start nobody knows which Unreal it is.
        equal([text("Windows/Engine.ini"), text("WindowsNoEditor/Engine.ini")], Array(repeating: "[SystemSettings]\r\nr.ScreenPercentage=80\r\nr.X=1\r\n", count: 2))
        equal(Sharpness.keep(places).read(game)?.written, lines)
        func rights(_ path: String) -> Int? {
            (try? FileManager.default.attributesOfItem(atPath: config.appendingPathComponent(path).path))?[.posixPermissions] as? Int
        }
        // A new game would throw it away otherwise.
        equal(rights("Windows/Engine.ini"), 0o444)
        equal(contents(of: root.appendingPathComponent("documents/wine/drive_c/users/madeira")), [])
        // The game has made its folder, and the player has chosen a size in its menu.
        try FileManager.default.removeItem(at: config.appendingPathComponent("Windows"))
        put(Data("[ScalabilityGroups]\r\nsg.ResolutionQuality=70.000000\r\n".utf8), "WindowsNoEditor/GameUserSettings.ini", in: config)
        try Unreal.write(lines, for: game, places, user: "mobile")
        equal([text("Windows/Engine.ini"), text("WindowsNoEditor/Engine.ini")], [nil, "[SystemSettings]\r\nr.X=1\r\n"])
        put(Data("sg.ResolutionQuality=100\r\n".utf8), "WindowsNoEditor/GameUserSettings.ini", in: config)
        try Unreal.write(lines, for: game, places, user: "mobile")
        equal(text("WindowsNoEditor/Engine.ini"), "[SystemSettings]\r\nr.ScreenPercentage=80\r\nr.X=1\r\n")
        // Nothing is needed any more.
        try Unreal.write([:], for: game, places, user: "mobile")
        equal(text("WindowsNoEditor/Engine.ini"), "[SystemSettings]\r\n")
        equal(rights("WindowsNoEditor/Engine.ini"), 0o644)
        // Some games write their settings with two bytes for a letter.
        let wide = config.appendingPathComponent("WindowsNoEditor/Engine.ini")
        try "[Ночь]\r\na=1\r\n".data(using: .utf16)!.write(to: wide)
        try Unreal.write(lines, for: game, places, user: "mobile")
        equal(String(data: try Data(contentsOf: wide), encoding: .utf16), "[Ночь]\r\na=1\r\n\r\n[SystemSettings]\r\nr.ScreenPercentage=80\r\nr.X=1\r\n")
    }
}
