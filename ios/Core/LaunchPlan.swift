import Foundation

/// How much room a game takes and gets, in bytes.
struct Room: Equatable {
    /// All files of the game.
    var game: Int
    /// Free on the storage of the iPhone.
    var free: Int
    /// The video chip can read the packed pictures of Windows games. Before the A17 Pro none can: the pictures are unpacked
    /// there, and take 4 to 8 times more memory.
    var readsPacked: Bool
    /// iOS closes an app that takes more memory than this. That is about 4 GB on an iPhone with 6 GB, but only 2 GB on one
    /// with 4 GB, such as the iPhone 11, 12, 13 and SE.
    var memory = 4 << 30

    var isTight: Bool { game > 2 << 30 || isSmall }
    /// Here even a light game has to save.
    var isSmall: Bool { memory < 3 << 30 }
    /// Not enough for an Unreal game, whatever its files say.
    var isLow: Bool { memory < 5 << 30 }
}

/// Everything the engine must know to start one game. The engine reads the names below, see Engine/README.md.
struct LaunchPlan: Equatable {
    static let screen = (width: 1280, height: 720)

    let game: Game
    /// Memory for translated code, in MB. iOS counts all of it as used, so more is not better.
    let codeMemory: Int
    /// Environment of the engine.
    let environment: [String: String]
    /// Lines of the engine's settings file.
    let settings: [String: String]
    /// How hard the game saves memory: 0 is what its files and the phone ask for, more is after the memory ran out.
    let saving: Int
    static let mostSaving = 2, savingName = "saving"
    /// Lines of the game's own settings file, only for Unreal.
    let unreal: [String: String]

    /// `language` is the first one of the iPhone, such as "ru-KG".
    /// `steam` is the number of the game in Steam, `care` what the game got after its failures, `sharpness` is for Unreal,
    /// `server` are the repairs that came from our server.
    init(_ game: Game, language: String = Locale.preferredLanguages.first ?? "en", room: Room? = nil, steam: Int? = nil, care: Care = Care(), sharpness: Sharpness? = nil, server: ServerRepairs = ServerRepairs()) {
        self.game = game
        let news = server.lines(for: game)
        // The largest game so far has used 280 of them.
        let pool = care.lines["pool"].flatMap(Int.init) ?? (news.settings["pool"] ?? nil).flatMap(Int.init).map { min(max($0, 256), 1024) }
        let saving = min(max((care.lines[Self.savingName] ?? news.settings[Self.savingName] ?? nil).flatMap(Int.init) ?? 0, 0), Self.mostSaving)
        self.saving = saving
        codeMemory = pool ?? (room?.isSmall == true || saving > 1 ? 384 : 512)
        let path = "C:\\Games\\" + game.exe.replacingOccurrences(of: "/", with: "\\")
        var environment = [
            "LC_ALL": Self.locale(language),
            "MADEIRA_EXE": path,
            "MADEIRA_ARGS": news.args ?? GameRepairs.arguments(for: game),
            "MADEIRA_WORKDIR": String(path[..<path.lastIndex(of: "\\")!]),
            "MADEIRA_DESKTOP": "0",
            "MADEIRA_SCREEN_W": String(Self.screen.width),
            "MADEIRA_SCREEN_H": String(Self.screen.height),
            "MADEIRA_SCREEN_SRC": "app",
            "MADEIRA_NO_STEAM_IDENTITY": "1",
            // C:\Games is a link, and some programs do not trust those. Let it look like a usual folder.
            "MADEIRA_PLAIN_DIR_LINKS": "1",
            // Gamepads also for games that ask only the newer part of Windows for them.
            "MADEIRA_WGI_HOST_PADS": "1",
            "DXMT_CENSUS_THROTTLE": "1",
            // For so long the engine hides a window as large as the screen: usually Direct3D is about to draw there.
            // A program that does without it is seen after that.
            "MADEIRA_COVER_WINDOW_MS": "2000",
            // The engine ends a game that makes the same mistake 2000 times in a row. Some games make a harmless one in every
            // frame, such as looking for a Discord that is not there. With this only those are ended that stand still.
            "MADEIRA_FAULT_GUARD_RATE": "1",
            // The video chip may refuse a pair of shaders that Windows allows. What they draw is missing then. Without this
            // the engine drew with nothing in their place, and that ended the whole app.
            "MADEIRA_DXMT_NIL_PSO_SKIP": "1",
        ]
        var settings: [String: String] = [:]
        if game.report.architecture == .x86 {
            environment["MADEIRA_LAUNCH_32BIT"] = "1"
            // Windows gives a 32-bit game 4 GB of addresses; take them whenever they fit.
            settings["env.MADEIRA_WOW_MIN_MAP_GB"] = "1"
            settings["env.MADEIRA_WOW_MIN_FREE_GB"] = "0"
            // A thread of such a game has one alarm for the game and for the translator of its code. The translator
            // used up alarms meant for the game, which then slept forever, often right at the start. The first line
            // gives them back. The second one is for alarms lost in any other way: who sleeps without a time limit
            // looks so often whether there is something to do.
            environment["MADEIRA_WOW_KEEP_ALERT"] = "1"
            environment["MADEIRA_ALERT_RECHECK_MS"] = "200"
        }
        // Such a program copies memory with floating numbers, which must not be rounded then.
        if game.report.delphi { environment["FEX_X87REDUCEDPRECISION"] = "0" }
        switch game.report.engine {
        // The garbage collector of such a game stops all threads and looks for objects in their registers and stacks.
        // So they must really stand still, but not in the middle of the translator's own work, and the engine must read
        // their registers anew each time: usually it reads them once and repeats that. What the collector does not find
        // it throws away, and the game ends itself a little later. That was MiSide in every third start.
        case .unityIl2cpp:
            for name in ["REAL_SUSPEND", "SUSPEND_LOCK_SAFE", "CTX_REFRESH_64", "GETCTX_X18"] { environment["MADEIRA_" + name] = "1" }
        // Mono makes memory for its code, sometimes right behind a file of the game. The engine then takes that memory for
        // the end of the file and does not let Mono write into it: the game stands still soon after the start.
        case .unity:
            environment["MADEIRA_MZ_VIEW_CHECK"] = "1"
        // Its starter looks for the C++ libraries of Microsoft, which Wine has, and leaves if they are not announced.
        case .unreal:
            environment["MADEIRA_VCRT_ARM64_KEY"] = "1"
            environment["MADEIRA_VCRT_X64_KEY"] = "1"
            // While the video chip draws, such a game asks "is it ready?" without a pause: 48 thousand times for one frame
            // of Drunken Goddess, which kept a thread of the processor busy for nothing and the iPhone warm. Now the question
            // sleeps until the answer is there, half a millisecond at most. The authors of the engine switch this on for a
            // dozen games of Unreal by name.
            environment["MADEIRA_D3D11_GETDATA_PARK"] = "2"
            // While the video chip draws, such a game asks "is it ready?" without a pause: 48 thousand times for one frame
            // of Drunken Goddess, which kept a thread of the processor busy for nothing and the iPhone warm. Now the question
            // sleeps until the answer is there, half a millisecond at most. The authors of the engine switch this on for a
            // dozen games of Unreal by name.
            environment["MADEIRA_D3D11_GETDATA_PARK"] = "2"
        default: break
        }
        // Unreal packs its files, so a game of it needs much more memory than they show: one of less than 2 GB took 4 GB.
        // Godot does the same: FNaF: BLOOD & GEARS, 1.2 GB of files, held 231 packed pictures that took 2.5 GB unpacked and
        // reached the limit of 4 GB while its first night loaded (log of 2026-12-29).
        let packsFiles = game.report.engine == .unreal || game.report.engine == .godot
        if let room, room.isTight || packsFiles || saving > 0, game.report.architecture == .x64 {
            // What does not fit into the memory waits in a file. Some room is left for the iPhone itself.
            let file = min(8192, room.free >> 20 - 3072)
            if file >= 1024 { (settings["swap-mb"], settings["swap-mode"]) = (String(file), "2") }
            environment["MADEIRA_DXMT_RING_TRIM"] = "1"
            // iOS counts all of `codeMemory`, also what no code ever lies in: 260 MB of the 512 in an Unreal game and 100 in
            // FNaF: BLOOD & GEARS (logs of 2026-12-28 and 29). Now that part counts only once it is needed.
            environment["MADEIRA_POOL_ROOM"] = "1"
            // Godot loads its pictures long before it shows them, and each waited as a copy in the memory of the video chip:
            // 2265 MB when FNaF: BLOOD & GEARS was ended. These copies lie in files now, which iOS does not count.
            // Other games have not needed that yet, so there it is the last step.
            if game.report.engine == .godot || saving > 1, file >= 1024 {
                environment["CONTAINIZER_FILE_BUFFERS"] = "1"
                environment["CONTAINIZER_FILE_BUFFERS_MB"] = String(min(6144, file))
            }
            let isUnreal = game.report.engine == .unreal
            if room.isSmall || room.isLow && isUnreal || saving > 0 {
                // Unreal takes its memory in small pieces, more than a gigabyte in all, and only those of 4 MB went to the
                // file. Now they may all wait there. The game hears of less video memory. Found by the authors of the engine
                // for Deep Rock Galactic, also made with Unreal.
                if file >= 1024 { environment["MADEIRA_SWAP_MIN_KB"] = "64" }
                settings["vram-mb"] = saving > 1 ? "512" : "768"
                // The program of an Unreal game is 150 MB and was in the memory twice. Now it is there once, and in the file.
                if isUnreal {
                    environment["MADEIRA_X64_IMAGE_NOCOPY"] = "1"
                    // Films of 2560x1440 took 300 to 600 MB each. The game draws 1280x720, so more of a film is never seen,
                    // and the decoder must not run far ahead of it.
                    environment["MADEIRA_FILM_LINES"] = saving > 1 ? "540" : "720"
                    environment["MADEIRA_WG_AVC_REFUSE"] = "1"
                    if file >= 1024 { settings["swap-images"] = "1" }
                }
            }
            if !room.readsPacked {
                // Pictures are packed again in the way of the iPhone, and large ones lose the finest of their sizes, which
                // is hardly seen on such a small screen.
                environment["MADEIRA_DXMT_BC_ASTC"] = "1"
                environment["MADEIRA_DXMT_ASTC_CLAMP"] = saving > 1 ? "2" : "1"
                // With this setting only those are packed that come at once with their data. The rest stay unpacked and lose
                // two sizes to be as small. A picture with a single size cannot lose any: the menus and portraits of an Unreal
                // game with few files took 1.1 GB instead of 0.3 and ended it. There all are packed.
                if room.isTight { environment["DXMT_CONFIG"] = "d3d11.mipClampBC=\(saving > 1 ? 3 : 2)" }
            }
        } else if let room, saving > 0, !room.readsPacked {
            // A 32-bit game: only its pictures can be smaller.
            environment["MADEIRA_DXMT_BC_ASTC"] = "1"
            environment["MADEIRA_DXMT_ASTC_CLAMP"] = String(saving)
        }
        // Packing is most of a loading screen: 20 of 23 seconds in Yandere Simulator (log of 2027-01-02). What was packed
        // once waits in files for the next start.
        if environment["MADEIRA_DXMT_BC_ASTC"] == "1" { environment["MADEIRA_DXMT_ASTC_CACHE"] = "1" }
        // Here the pictures are packed already, and each step takes the finest of their sizes away.
        if saving > 0, room?.readsPacked == true { environment["DXMT_CONFIG"] = "d3d11.mipClampBC=\(saving)" }
        // What a kind of games needs is said above. This is for single games.
        environment.merge(GameRepairs.environment(for: game, steam: steam)) { ours, _ in ours }
        // The server knows what was found out after this version of the app. The engine looks for some names only in its file.
        for (name, value) in news.environment { (environment[name], settings[Self.env + name]) = (value, value) }
        for (name, value) in news.settings { settings[name] = value }
        // The log of this very game knows better. The engine looks for some of these names only in its file.
        for (name, value) in care.lines {
            settings[name] = value
            if name.hasPrefix(Self.env) { environment[String(name.dropFirst(Self.env.count))] = value }
        }
        // The engine does not know this one.
        settings[Self.savingName] = nil
        self.environment = environment
        self.settings = settings
        unreal = game.report.engine == .unreal ? Unreal.settings(percent: sharpness?.percent ?? 100, room: room) : [:]
    }

    private static let env = "env."

    /// `name` is one of the settings file.
    func has(_ name: String, _ value: String) -> Bool {
        if name == Self.savingName { return saving >= Int(value) ?? 0 }
        return settings[name] == value || (name.hasPrefix(Self.env) && environment[String(name.dropFirst(Self.env.count))] == value)
    }

    var settingsFile: String {
        "# Written by Containizer before every start.\n" + settings.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value)\n" }.joined()
    }

    /// The language of Windows: old games show their letters right only in their own one, and new ones start in it.
    /// Its main country is taken, because Windows knows no Russian of Kyrgyzstan, for example, and would speak English.
    static func locale(_ language: String) -> String {
        let own = Locale.Language(identifier: language)
        let main = Locale.Language(identifier: Locale.Language(languageCode: own.languageCode, script: own.script).maximalIdentifier)
        guard let code = main.languageCode?.identifier, let country = main.region?.identifier else { return "en_US.UTF-8" }
        return "\(code)_\(country).UTF-8"
    }

    /// How the engine names a limit of frames.
    static func pace(_ limit: Int) -> Int32 {
        switch limit {
        case 30: return 3
        case 40: return 4
        case 60: return 1
        default: return 0
        }
    }
}
