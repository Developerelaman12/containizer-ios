import Foundation

func gamesTests() {
    func report(_ exe: URL) throws -> GameReport { try GameAnalyzer.analyze(exe) }

    test("a program tells its processor and graphics") {
        let dir = folder("plain")
        equal(try report(put(program(imports: ["KERNEL32.dll", "d3d11.dll"]), "a.exe", in: dir)),
              GameReport(architecture: .x64, engine: nil, graphicsApi: .d3d11, findings: []))
        equal(try report(put(program(machine: PeFile.i386, imports: ["d3d9.dll"]), "b.exe", in: dir)).architecture, .x86)
        equal(try report(put(program(machine: PeFile.arm64), "c.exe", in: dir)).architecture, .arm64)
        equal(try report(put(program(dll: true), "d.exe", in: dir)).findings, [.notAProgram])
    }
    test("graphics are not promised when a program may choose") {
        let dir = folder("choice")
        equal(try report(put(program(imports: ["d3d11.dll"], text: "x D3D12.dll x"), "a.exe", in: dir)).graphicsApi, nil)
        equal(try report(put(program(imports: ["opengl32.dll"]), "b.exe", in: dir)).graphicsApi, .opengl)
        equal(try report(put(program(imports: ["d3d9.dll", "ddraw.dll"]), "c.exe", in: dir)).graphicsApi, .d3d9)
        let wide = String("d3d11.dll".flatMap { [$0, "\0"] })
        equal(try report(put(program(imports: ["d3d9.dll"], text: "\0\0" + wide), "d.exe", in: dir)).graphicsApi, nil)
    }
    test("a file that is not a program is refused, whatever is inside") {
        let dir = folder("broken")
        let good = program(imports: ["d3d11.dll"], icon: Data([1, 2, 3]))
        for size in stride(from: 0, to: good.count, by: 7) {
            let exe = put(good.prefix(size), "a.exe", in: dir)
            _ = try? report(exe)
            _ = try? PeFile.icon(exe)
        }
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            var bad = good
            for _ in 0..<8 { bad[Int.random(in: 0..<bad.count, using: &random)] = UInt8.random(in: 0...255, using: &random) }
            let exe = put(bad, "b.exe", in: dir)
            _ = try? report(exe)
            _ = try? PeFile.icon(exe)
        }
        check((try? report(put(Data("hello".utf8), "c.exe", in: dir))) == nil, "text was taken for a program")
    }
    test("the icon of a program is found") {
        let dir = folder("icon")
        let png = Data([0x89, 0x50, 0x4e, 0x47, 1, 2, 3])
        equal(try PeFile.icon(put(program(icon: png), "a.exe", in: dir)), png)
        let bitmap = try PeFile.icon(put(program(imports: ["d3d9.dll"], icon: Data([40, 0, 0, 0])), "b.exe", in: dir))
        equal(bitmap.map { [UInt8]($0) }, [0, 0, 1, 0, 1, 0, 32, 32, 0, 0, 1, 0, 32, 0, 4, 0, 0, 0, 22, 0, 0, 0, 40, 0, 0, 0])
        equal(try PeFile.icon(put(program(), "c.exe", in: dir)), nil)
    }
    test("engines are recognised") {
        let unity = folder("unity")
        put("UnityPlayer.dll", in: unity)
        equal(try report(put(program(imports: ["unityplayer.dll"]), "Game.exe", in: unity)).engine, .unity)
        let gone = folder("unity-gone")
        equal(try report(put(program(imports: ["unityplayer.dll"]), "Game.exe", in: gone)).findings, [.missingFile])
        let click = folder("click")
        let mark: [UInt8] = [0x77, 0x77, 0x77, 0x77, 0x49, 0x87, 0x47, 0x12, 0, 0]
        equal(try report(put(program(machine: PeFile.i386, tail: mark), "a.exe", in: click)).engine, .clickteam)
        equal(try report(put(program(machine: PeFile.i386, tail: Array("PAMU....".utf8)), "b.exe", in: click)).engine, .clickteam)
        equal(try report(put(program(tail: [1, 2, 3]), "c.exe", in: click)).engine, nil)
        put(Data(mark), "D.dat", in: click)
        equal(try report(put(program(machine: PeFile.i386), "d.exe", in: click)).engine, .clickteam)
    }
    test("Delphi is known by its code") {
        let dir = folder("delphi")
        let code: [UInt8] = [0xdf, 0x28, 0xdf, 0x68, 0x08, 0xdf, 0x68, 0x10, 0xdf, 0x68, 0x18]
        equal(try report(put(program(machine: PeFile.i386, tail: [0] + code), "a.exe", in: dir)).delphi, true)
        equal(try report(put(program(machine: PeFile.i386, tail: code.reversed()), "b.exe", in: dir)).delphi, false)
        // A 64-bit program does not copy like this.
        equal(try report(put(program(tail: code), "c.exe", in: dir)).delphi, false)
    }
    test("mods, starters and anti-cheat are noticed") {
        let dir = folder("extra")
        put("dxgi.dll", in: dir)
        put("EasyAntiCheat/x.txt", in: dir)
        put("Project/Binaries/Win64/Project-Win64-Shipping.exe", in: dir)
        equal(try report(put(program(), "Project.exe", in: dir)).findings, [.launcher, .antiCheat, .graphicsMod])
    }
    test("a packed game is told from a game") {
        let dir = folder("packed")
        let rar: [UInt8] = Array("Rar!".utf8) + [0x1a, 7, 1, 0], seven: [UInt8] = [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c, 0, 4]
        equal(try report(put(program(), "Big Game.part01.exe", in: dir)).archive, true)
        equal(try report(put(program(tail: rar), "a.exe", in: dir)).archive, true)
        equal(try report(put(program(tail: seven), "b.exe", in: dir)).archive, true)
        // LOVE and others keep the game itself in a ZIP behind the program.
        equal(try report(put(program(tail: [0x50, 0x4b, 3, 4, 0, 0, 0, 0]), "c.exe", in: dir)).archive, nil)
        equal(try report(put(program(), "counterpart2.exe", in: dir)).archive, nil)
        // The game beside its archive is the one to start, however small it is.
        let both = folder("both")
        put(program(text: String(repeating: "x", count: 999), tail: rar), "All.exe", in: both)
        put(program(), "Play.exe", in: both)
        equal(GameFinder.find(in: both).map(\.lastPathComponent), ["Play.exe", "All.exe"])
    }
    test("a list of an older version is still read") {
        let old = #"{"architecture":"x64","findings":[],"delphi":false}"#
        equal(try JSONDecoder().decode(GameReport.self, from: Data(old.utf8)).archive, nil)
    }
    test("the program of the game is found among helpers") {
        let dir = folder("My Game")
        put(program(), "UnityCrashHandler64.exe", in: dir)
        put(program(text: String(repeating: "x", count: 999)), "setup.exe", in: dir)
        put(program(), "bin/tool.exe", in: dir)
        put(program(), "Play.EXE", in: dir)
        equal(GameFinder.find(in: dir).map(\.lastPathComponent), ["Play.EXE", "tool.exe"])
        put(Data("Company\nNice Name\n".utf8), "bin/tool_Data/app.info", in: dir)
        let exe = GameFinder.find(in: dir)[0]
        equal(exe.lastPathComponent, "tool.exe")
        equal(GameFinder.title(of: dir, exe: exe), "Nice Name")
    }

    let places = Places(documents: folder("Documents"), support: temporary.appendingPathComponent("Support", isDirectory: true))
    test("the list follows the folder of games") {
        try places.linkGames()
        try places.linkGames()
        put(program(imports: ["d3d11.dll"]), "One/bin/one.exe", in: places.games)
        put(Data(), "Empty/readme.txt", in: places.games)
        // Windows must see the same file through its drive.
        check(FileManager.default.fileExists(atPath: places.windows.path + "/drive_c/Games/One/bin/one.exe"), "the link does not work")
        var games = Library.refresh(try Library.load(places), places)
        equal(games.map(\.exe), ["One/bin/one.exe"])
        try Library.save(games, places)
        put(program(), "Two/two.exe", in: places.games)
        games = Library.refresh(try Library.load(places), places)
        equal(games.map(\.title), ["Two", "One"])
        // The rest of a game has been copied since.
        put("One/bin/UnityPlayer.dll", in: places.games)
        equal(Library.refresh(games, places).last?.report.engine, .unity)
        try FileManager.default.removeItem(at: places.games.appendingPathComponent("One"))
        equal(Library.refresh(games, places).map(\.title), ["Two"])
    }
    test("a game is copied whole or not at all") {
        let from = folder("Downloads/New: game?")
        put("game.exe", in: from)
        put(Data("save".utf8), "data/level.txt", in: from)
        let game = try Library.add(from, places)
        equal(game.exe, "New_ game_/game.exe")
        check(FileManager.default.fileExists(atPath: places.games.path + "/New_ game_/data/level.txt"), "a file is lost")
        equal(try Library.add(from, places).folder, "New_ game_ 2")
        // Chosen right in "Games": it is there already.
        equal(try Library.add(places.games.appendingPathComponent("Two", isDirectory: true), places).folder, "Two")
        let before = contents(of: places.games).count
        check((try? Library.add(folder("Downloads/Photos"), places)) == nil, "a folder without programs is taken")
        equal(contents(of: places.games).count, before)
        equal(contents(of: places.support).filter { $0.lastPathComponent == "adding" }, [])
        for name in ["New_ game_", "New_ game_ 2"] { try FileManager.default.removeItem(at: places.games.appendingPathComponent(name)) }
    }
    test("a damaged list is not taken for an empty one") {
        put(Data("{".utf8), "games.json", in: places.support)
        check((try? Library.load(places)) == nil, "read a damaged list")
    }
    test("a new folder gets a free name that Windows accepts") {
        equal(Library.freeName("New: game?", places).lastPathComponent, "New_ game_")
        equal(Library.freeName("Two", places).lastPathComponent, "Two 2")
        equal(Library.freeName("..", places).lastPathComponent, "Game")
    }

    let game = Game(title: "T", folder: "My Game", exe: "My Game/bin/a.exe", report: GameReport(architecture: .x64, engine: nil, graphicsApi: nil, findings: []))
    test("settings and controls are kept for every game") {
        let settings = PerGame<GameSettings>(folder: places.support.appendingPathComponent("settings"))
        equal(settings.read(game), nil)
        try settings.write(GameSettings(limit: 30, numbers: true), game)
        equal(settings.read(game), GameSettings(limit: 30, numbers: true))
        equal(settings.read(nil), nil)

        let store = PadStore(places)
        let common = [Pad(Keys.space, 1, 2, 30)], own = [Pad(Keys.escape, 1, 2, 30, .camera)]
        equal(store.load(game), Pad.standard)
        try store.save(common, nil)
        equal(store.load(game), common)
        try store.save(own, game)
        equal(store.load(game), own)
        try store.save(common, game)
        try store.save(Pad.standard, nil)
        equal(store.load(game), Pad.standard)
    }
    test("the engine is told what to start") {
        let plan = LaunchPlan(game)
        equal(plan.environment["MADEIRA_EXE"], "C:\\Games\\My Game\\bin\\a.exe")
        equal(plan.environment["MADEIRA_WORKDIR"], "C:\\Games\\My Game\\bin")
        equal(plan.environment["MADEIRA_LAUNCH_32BIT"], nil)
        equal(plan.environment["MADEIRA_WOW_KEEP_ALERT"], nil)
        equal(plan.environment["FEX_X87REDUCEDPRECISION"], nil)
        equal(plan.environment["MADEIRA_DXMT_NIL_PSO_SKIP"], "1")
        equal(plan.settings, [:])
        var unity = game
        unity.report.engine = .unityIl2cpp
        // Only together: without the last one the collector is told a wrong stack, and then it never runs by itself again.
        for name in ["MADEIRA_REAL_SUSPEND", "MADEIRA_SUSPEND_LOCK_SAFE", "MADEIRA_CTX_REFRESH_64", "MADEIRA_GETCTX_X18"] {
            equal(plan.environment[name], nil)
            equal(LaunchPlan(unity).environment[name], "1")
        }
        equal(LaunchPlan(unity).environment["MADEIRA_MZ_VIEW_CHECK"], nil)
        unity.report.engine = .unity
        equal(LaunchPlan(unity).environment["MADEIRA_MZ_VIEW_CHECK"], "1")
        equal(LaunchPlan(unity).environment["MADEIRA_REAL_SUSPEND"], nil)
        var old = game
        old.report.architecture = .x86
        old.report.delphi = true
        equal(LaunchPlan(old).environment["MADEIRA_LAUNCH_32BIT"], "1")
        equal(LaunchPlan(old).environment["MADEIRA_WOW_KEEP_ALERT"], "1")
        equal(LaunchPlan(old).environment["FEX_X87REDUCEDPRECISION"], "0")
        equal(LaunchPlan(old).settingsFile, """
        # Written by Containizer before every start.
        env.MADEIRA_WOW_MIN_FREE_GB = 0
        env.MADEIRA_WOW_MIN_MAP_GB = 1

        """)
        equal([0, 30, 40, 60].map(LaunchPlan.pace), [0, 3, 4, 1])
    }
    // The Glitched Attraction was ended after 12 minutes: it looks for Discord in every frame and stumbles each time.
    test("a game that lives with a mistake is not ended") {
        for architecture in [Architecture.x64, .x86] {
            var stumbling = game
            stumbling.report.architecture = architecture
            equal(LaunchPlan(stumbling).environment["MADEIRA_FAULT_GUARD_RATE"], "1")
        }
    }
    test("a game gets the repairs that were made for it") {
        func repairs(_ exe: String, steam: Int? = nil) -> [String: String] {
            var other = game
            other.exe = exe
            return GameRepairs.environment(for: other, steam: steam)
        }
        equal(repairs("My Game/bin/a.exe"), [:])
        equal(repairs("DDLC/DDLC.exe"), ["MADEIRA_HIDE_HOST_VERSION_PLIST": "1", "MADEIRA_IMPORT_APPDIR": "1"])
        // By the starter of an Unreal game, by a name with a space, by the number in Steam, by the folder.
        equal(repairs("Pal/Binaries/Win64/Palworld-Win64-Shipping.exe")["MADEIRA_D3D11_GETDATA_PARK"], "2")
        equal(repairs("Potion/Potion Craft.exe")["MADEIRA_FEX_TRACKER_OWN_HEAP"], "1")
        equal(repairs("Hello/a.exe", steam: 521890), ["MADEIRA_OPENSSL_OLD_SHA": "1"])
        equal(repairs("RocketLeague/Binaries/Win64/a.exe")["MADEIRA_HEAP_TAIL_KEEP"], "1")
        // They reach the engine, and never against what the kind of the game needs.
        var ddlc = game
        ddlc.exe = "DDLC/DDLC.exe"
        equal(LaunchPlan(ddlc).environment["MADEIRA_IMPORT_APPDIR"], "1")
        let known = Set(LaunchPlan(game).environment.keys).subtracting(["MADEIRA_FAULT_GUARD_RATE"])
        for line in GameRepairs.list.split(separator: "\n") {
            let words = line.split(separator: " ")
            equal(words.count > 2 && !known.contains(String(words[0])), true)
            for word in words.dropFirst(2) { equal(["exe", "steam", "dir"].contains(word.split(separator: ":")[0]) && word.contains(":"), true) }
        }

        equal(LaunchPlan(game).environment["MADEIRA_ARGS"], "")
        var muck = game
        muck.exe = "Muck/Muck.exe"
        equal(LaunchPlan(muck).environment["MADEIRA_ARGS"], "-systemallocator")
        var gears = game
        gears.exe = "bag_night_shift_windows/fnafbag.exe"
        equal(LaunchPlan(gears).environment["MADEIRA_ARGS"], "--rendering-driver opengl3_angle")

        equal(GameRepairs.steamNumber(of: game, places), nil)
        put(Data("480\r\n".utf8), "My Game/steam_appid.txt", in: places.games)
        equal(GameRepairs.steamNumber(of: game, places), 480)
        put(Data("521890".utf8), "My Game/bin/steam_appid.txt", in: places.games)
        equal(GameRepairs.steamNumber(of: game, places), 521890)
        try FileManager.default.removeItem(at: places.games.appendingPathComponent("My Game/steam_appid.txt"))
        try FileManager.default.removeItem(at: places.games.appendingPathComponent("My Game/bin/steam_appid.txt"))
    }
    test("a heavy game gets by with less memory") {
        let gb = 1 << 30
        func plan(_ size: Int, free: Int = 50 << 30, packed: Bool = false, _ architecture: Architecture = .x64, engine: GameEngine? = nil) -> LaunchPlan {
            var heavy = game
            heavy.report.architecture = architecture
            if let engine { heavy.report.engine = engine }
            return LaunchPlan(heavy, room: Room(game: size, free: free, readsPacked: packed))
        }
        // MiSide has 0.6 GB and runs well as it is.
        for light in [plan(gb), plan(4 * gb, .x86)] {
            equal(light.settings["swap-mb"], nil)
            equal([light.environment["DXMT_CONFIG"], light.environment["MADEIRA_POOL_ROOM"]], [nil, nil])
        }
        let heavy = plan(4 * gb)
        equal([heavy.settings["swap-mb"], heavy.settings["swap-mode"]], ["8192", "2"])
        equal(["MADEIRA_POOL_ROOM", "MADEIRA_DXMT_RING_TRIM", "MADEIRA_DXMT_BC_ASTC", "MADEIRA_DXMT_ASTC_CLAMP", "DXMT_CONFIG"].map { heavy.environment[$0] }, ["1", "1", "1", "1", "d3d11.mipClampBC=2"])
        // What is packed is kept for the next start, and nothing is kept where nothing is packed.
        equal([heavy.environment["MADEIRA_DXMT_ASTC_CACHE"], plan(gb).environment["MADEIRA_DXMT_ASTC_CACHE"]], ["1", nil])
        // Unreal packs its files.
        let packed = plan(gb, engine: .unreal)
        equal(packed.settings["swap-mode"], "2")
        // With the other setting the engine would leave pictures unpacked.
        equal(["MADEIRA_DXMT_BC_ASTC", "MADEIRA_DXMT_ASTC_CLAMP", "DXMT_CONFIG"].map { packed.environment[$0] }, ["1", "1", nil])
        equal(plan(4 * gb, engine: .unreal).environment["DXMT_CONFIG"], "d3d11.mipClampBC=2")
        // Godot packs its files too.
        let godot = plan(gb, engine: .godot)
        equal([godot.settings["swap-mode"], godot.environment["MADEIRA_DXMT_BC_ASTC"], godot.environment["DXMT_CONFIG"]], ["2", "1", nil])
        equal(godot.environment["MADEIRA_D3D11_GETDATA_PARK"], nil)
        equal([godot.environment["CONTAINIZER_FILE_BUFFERS"], godot.environment["CONTAINIZER_FILE_BUFFERS_MB"]], ["1", "6144"])
        equal(packed.environment["CONTAINIZER_FILE_BUFFERS"], nil)
        equal(plan(gb, free: 4 * gb, engine: .godot).environment["CONTAINIZER_FILE_BUFFERS_MB"], "1024")
        equal(plan(gb, free: 3 * gb, engine: .godot).environment["CONTAINIZER_FILE_BUFFERS"], nil)
        // An Unreal game does not ask the video chip without a pause; other games are left as they are.
        equal(packed.environment["MADEIRA_D3D11_GETDATA_PARK"], "2")
        equal(plan(gb, engine: .unity).environment["MADEIRA_D3D11_GETDATA_PARK"], nil)
        equal(plan(gb, .x86, engine: .unreal).settings["swap-mb"], nil)
        // The iPhone must not run out of storage.
        equal([3, 4, 6, 100].map { plan(4 * gb, free: $0 * gb).settings["swap-mb"] }, [nil, "1024", "3072", "8192"])
        // It takes its memory in small pieces.
        equal(["swap-images", "vram-mb"].map { packed.settings[$0] }, ["1", "768"])
        equal(["MADEIRA_SWAP_MIN_KB", "MADEIRA_X64_IMAGE_NOCOPY", "MADEIRA_FILM_LINES", "MADEIRA_WG_AVC_REFUSE"].map { packed.environment[$0] }, ["64", "1", "720", "1"])
        equal(packed.codeMemory, 512)
        var roomy = game
        (roomy.report.architecture, roomy.report.engine) = (.x64, .unreal)
        equal(LaunchPlan(roomy, room: Room(game: gb, free: 50 * gb, readsPacked: true, memory: 6 * gb)).environment["MADEIRA_SWAP_MIN_KB"], nil)
        // An iPhone with 4 GB lets an app take only 2 of them. There a light game saves as well, and no other iPhone notices.
        var weak = game
        weak.report.architecture = .x64
        let small = LaunchPlan(weak, room: Room(game: gb / 2, free: 50 * gb, readsPacked: false, memory: 2 * gb))
        equal(small.codeMemory, 384)
        equal(["swap-mb", "swap-mode", "vram-mb"].map { small.settings[$0] }, ["8192", "2", "768"])
        equal(["MADEIRA_SWAP_MIN_KB", "DXMT_CONFIG"].map { small.environment[$0] }, ["64", "d3d11.mipClampBC=2"])
        equal([heavy.codeMemory, plan(gb).codeMemory], [512, 512])
        equal([heavy.settings["vram-mb"], heavy.environment["MADEIRA_SWAP_MIN_KB"]], [nil, nil])
        // Pictures stay as they are where they fit.
        equal(plan(4 * gb, packed: true).environment["MADEIRA_DXMT_ASTC_CLAMP"], nil)
        equal(plan(4 * gb, packed: true).environment["DXMT_CONFIG"], nil)
        equal(plan(4 * gb, packed: true).settings["swap-mode"], "2")

        put(Data(count: 700), "My Game/bin/a.exe", in: places.games)
        put(Data(count: 41), "My Game/data/deep/b", in: places.games)
        equal(Library.size(of: game, places), 741)
    }
    test("Windows speaks the language of the iPhone") {
        let languages = ["ru-KG": "ru_RU", "ru": "ru_RU", "en-KG": "en_US", "zh-Hans-KG": "zh_CN", "zh-Hant-HK": "zh_TW", "": "en_US"]
        for (language, locale) in languages { equal(LaunchPlan.locale(language), locale + ".UTF-8") }
        equal(LaunchPlan(game, language: "ru-KG").environment["LC_ALL"], "ru_RU.UTF-8")
    }
}

@discardableResult
private func put(_ path: String, in folder: URL) -> URL { put(program(), path, in: folder) }
