import Foundation

/// Finds the program that starts the game among everything in its folder.
enum GameFinder {
    /// Programs in `folder`, the most likely game first. Installers and helpers are left out,
    /// and so is everything deeper than a certain game.
    static func find(in folder: URL) -> [URL] {
        var found: [(url: URL, sure: Bool, packed: Bool, depth: Int, size: Int)] = []
        var level = [folder]
        for depth in 0..<6 {
            let all = level.flatMap(contents)
            for exe in all where !exe.hasDirectoryPath && exe.pathExtension.lowercased() == "exe" && !isHelper(exe) {
                let size = (try? exe.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                found.append((exe, looksLikeGame(exe), GameAnalyzer.isArchive(exe), depth, size))
            }
            if found.contains(where: \.sure) { break }
            level = all.filter { $0.hasDirectoryPath && !skipped.contains($0.lastPathComponent.lowercased()) }
        }
        return found.sorted {
            if $0.sure != $1.sure { return $0.sure }
            if $0.packed != $1.packed { return $1.packed }
            if $0.depth != $1.depth { return $0.depth < $1.depth }
            return $0.size != $1.size ? $0.size > $1.size : $0.url.path < $1.url.path
        }.map(\.url)
    }

    /// The name that the developer gave the game, or the name of its folder.
    static func title(of folder: URL, exe: URL) -> String {
        let info = exe.deletingPathExtension().path + "_Data/app.info"
        let lines = (try? String(contentsOfFile: info, encoding: .utf8))?.components(separatedBy: .newlines) ?? []
        let product = lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespaces) : ""
        return product.isEmpty ? folder.lastPathComponent : product
    }

    private static func looksLikeGame(_ exe: URL) -> Bool {
        let base = exe.deletingPathExtension().path
        return GameAnalyzer.isUnreal(exe) || FileManager.default.fileExists(atPath: base + "_Data") || FileManager.default.fileExists(atPath: base + ".pck")
    }

    private static func isHelper(_ exe: URL) -> Bool {
        let name = exe.lastPathComponent.lowercased()
        return helpers.contains(where: name.hasPrefix) || ["crashhandler", "crashreport", "crashsender"].contains(where: name.contains)
    }

    private static let helpers = [
        "unins", "setup", "install", "vcredist", "vc_redist", "dxsetup", "dxwebsetup", "dotnet", "oalinst", "physx",
        "ue4prereq", "ueprereq", "crashpad", "start_protected_game",
    ]
    private static let skipped: Set<String> = [
        "_commonredist", "redist", "_redist", "redistributables", "directx", "dotnet", "easyanticheat", "battleye",
    ]
}
