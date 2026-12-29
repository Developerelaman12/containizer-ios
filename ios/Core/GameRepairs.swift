import Foundation

/// The engine has repairs that only certain games need and that could harm others. Its authors found out from the logs of
/// their players which game needs which one. Without this such a game crashes, stays black or has no sound here,
/// although the cure lies ready in the engine.
enum GameRepairs {
    /// What the engine must be told for this game. `steam` is its number in the shop, if a file of the game tells it.
    static func environment(for game: Game, steam: Int? = nil) -> [String: String] {
        let path = "/" + game.exe.lowercased()
        let names = names(of: path.split(separator: "/").last.map(String.init) ?? "")
        var result: [String: String] = [:]
        for line in list.split(separator: "\n") {
            let words = line.split(separator: " ")
            let isMeant = words.dropFirst(2).contains { word in
                let parts = word.split(separator: ":", maxSplits: 1)
                let wanted = parts[1].replacingOccurrences(of: "%20", with: " ")
                switch parts[0] {
                case "exe": return names.contains(wanted)
                case "steam": return steam.map(String.init) == wanted
                default: return path.contains("/" + wanted + "/")
                }
            }
            if isMeant { result[String(words[0])] = String(words[1]) }
        }
        return result
    }

    /// Unity takes half a gigabyte of addresses for each of its stores and never gives them back. The addresses of an iPhone
    /// run out then, and these games crash. With this argument they ask Windows for memory instead, which takes a quarter.
    /// Found by the authors of the engine too (`unitySystemAllocator` in Library.swift), on an iPhone 13 Pro among others.
    static func arguments(for game: Game) -> String {
        let names = [
            "drift racing online.exe", "make way.exe", "cozygrove.exe", "touhoufumoracing.exe", "sex empire - episode 1.exe",
            "peepinghg2.exe", "muck.exe",
        ]
        let name = (game.exe as NSString).lastPathComponent.lowercased()
        if godotThroughDirectX.contains(name) { return "--rendering-driver opengl3_angle" }
        return names.contains(name) ? "-systemallocator" : ""
    }

    /// Godot games that draw with OpenGL filled the whole memory of the phone here while they loaded a level: FNaF: BLOOD &
    /// GEARS went from 2100 to 4066 MB in six seconds, 1500 MB of it pictures, and iOS closed it (log of 2026-12-29). Godot
    /// carries a second way inside, OpenGL on top of DirectX 11, and that is the way our Unreal and Unity games draw. Only
    /// games seen to need it are named: a game where that way fails would not start at all.
    private static let godotThroughDirectX: Set<String> = ["fnafbag.exe"]

    /// Unreal games have a small starter in front, and the list knows many of them only by that one.
    private static func names(of program: String) -> Set<String> {
        let starter = ["-win64-shipping", "-wingdk-shipping", "-win32-shipping"].reduce(program) { $0.replacingOccurrences(of: $1, with: "") }
        return [program, starter]
    }

    /// Many games have a small file with their number in Steam, next to the program or in their main folder.
    static func steamNumber(of game: Game, _ places: Places) -> Int? {
        let folders = [places.file(of: game).deletingLastPathComponent(), places.games.appendingPathComponent(game.folder)]
        for folder in folders {
            guard let text = try? String(contentsOf: folder.appendingPathComponent("steam_appid.txt"), encoding: .utf8) else { continue }
            if let number = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) { return number }
        }
        return nil
    }
}
