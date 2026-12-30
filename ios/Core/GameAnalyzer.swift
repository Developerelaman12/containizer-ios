import Foundation

/// Describes a game from its files. Never runs or changes anything.
enum GameAnalyzer {
    private static let engineDlls: Set<String> = ["unityplayer.dll"]

    /// Throws if `exe` cannot be read or is not a Windows program.
    static func analyze(_ exe: URL) throws -> GameReport {
        let pe = try PeFile.read(exe)
        let dir = exe.deletingLastPathComponent()
        let local = Dictionary(files(in: dir).map { ($0.lastPathComponent.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })

        // The program and the DLLs of the game that it loads at the start.
        var modules = [exe: pe]
        var queue = [pe]
        while let module = queue.popLast() {
            for name in module.imports + module.delayImports where GraphicsApi.of(dll: name) == nil {
                guard let file = local[name], modules[file] == nil, let found = try? PeFile.read(file) else { continue }
                modules[file] = found
                queue.append(found)
            }
        }

        let imported = Set(modules.values.flatMap(\.imports).compactMap(GraphicsApi.of))
        // A name in the text of a program means that it may choose another one when it starts.
        var possible = imported.union(modules.values.flatMap(\.delayImports).compactMap(GraphicsApi.of))
        for file in modules.keys where file == exe || engineDlls.contains(file.lastPathComponent.lowercased()) {
            possible.formUnion(try graphicsNames(in: file))
        }

        var findings: [Finding] = []
        if pe.isDll { findings.append(.notAProgram) }
        if startsAnother(exe) { findings.append(.launcher) }
        if hasAntiCheat(dir) { findings.append(.antiCheat) }
        let required = Set(modules.values.flatMap(\.imports))
        if engineDlls.contains(where: { required.contains($0) && local[$0] == nil }) { findings.append(.missingFile) }
        if local.keys.contains(where: { GraphicsApi.of(dll: $0) != nil || $0 == "dxgi.dll" }) { findings.append(.graphicsMod) }

        return GameReport(
            architecture: architecture(pe), engine: engine(exe, pe, local),
            graphicsApi: primary(imported: imported, possible: possible), findings: findings,
            delphi: try pe.machine == PeFile.i386 && isDelphi(exe), archive: isArchive(exe, pe) ? true : nil
        )
    }

    /// "Game.part01.exe", or a program with nothing but a RAR or 7z behind it. A ZIP there says nothing: some engines keep the game in one.
    static func isArchive(_ exe: URL, _ pe: PeFile? = nil) -> Bool {
        if exe.lastPathComponent.lowercased().range(of: #"\.part\d+\.exe$"#, options: .regularExpression) != nil { return true }
        guard let tail = (pe ?? (try? PeFile.read(exe)))?.tail else { return false }
        return [Array("Rar!".utf8), [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c], Array(";!@Inst".utf8)].contains { tail.starts(with: $0) }
    }

    private static func architecture(_ pe: PeFile) -> Architecture {
        switch pe.machine {
        case PeFile.amd64: return .x64
        case PeFile.arm64: return .arm64
        case PeFile.i386:
            // .NET "AnyCPU" is stored as 32-bit but runs as 64-bit: only the first of these two flags is set.
            if let flags = pe.clrFlags, flags & 3 == 1 { return .x64 }
            return .x86
        default: return .unknown
        }
    }

    /// Games often link ddraw or opengl32 for one helper call, so Direct3D wins over them.
    private static func primary(imported: Set<GraphicsApi>, possible: Set<GraphicsApi>) -> GraphicsApi? {
        let direct3D = imported.filter(\.isDirect3D)
        if possible.filter(\.isDirect3D).count > 1 || possible.contains(.vulkan) && !direct3D.isEmpty { return nil }
        if let only = direct3D.first { return only }
        return possible.contains(where: \.isDirect3D) || imported.count != 1 ? nil : imported.first
    }

    private static func engine(_ exe: URL, _ pe: PeFile, _ local: [String: URL]) -> GameEngine? {
        let names = Set(local.keys)
        let dir = exe.deletingLastPathComponent()
        let base = exe.deletingPathExtension().lastPathComponent
        func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: dir.appendingPathComponent(path).path) }
        if names.contains("unityplayer.dll") || has("\(base)_Data/globalgamemanagers") || has("\(base)_Data/mainData") {
            return names.contains("gameassembly.dll") ? .unityIl2cpp : .unity
        }
        if isUnreal(exe) || has("Engine/Binaries") { return .unreal }
        if names.contains(base.lowercased() + ".pck") { return .godot }
        if names.contains("data.win") { return .gamemaker }
        if has("bin/engine.dll") || has("bin/win64/engine2.dll") { return .source }
        if names.contains(where: { $0.hasPrefix("game.rgss") }) || has("www/js/rpg_core.js") || has("js/rmmz_core.js") { return .rpgMaker }
        if has("renpy") { return .renpy }
        if !names.isDisjoint(with: ["monogame.framework.dll", "fna.dll", "microsoft.xna.framework.dll"]) { return .xna }
        // Clickteam puts the game behind the program or into a file next to it: a mark, or the game itself.
        let data = local[base.lowercased() + ".dat"].flatMap { try? FileHandle(forReadingFrom: $0).read(upToCount: 8) }
        for start in [pe.tail, [UInt8](data ?? Data())]
        where start == [0x77, 0x77, 0x77, 0x77, 0x49, 0x87, 0x47, 0x12] || ["PAME", "PAMU"].contains(String(decoding: start.prefix(4), as: UTF8.self)) {
            return .clickteam
        }
        return nil
    }

    static func isUnreal(_ exe: URL) -> Bool {
        let name = exe.lastPathComponent.lowercased()
        return ["win64", "win32", "wingdk"].contains { name.hasSuffix("-\($0)-shipping.exe") }
    }

    /// Unreal puts a small starter in the root and the game in <Project>/Binaries/Win64.
    private static func startsAnother(_ exe: URL) -> Bool {
        if isUnreal(exe) { return false }
        let projects = contents(of: exe.deletingLastPathComponent()).filter { $0.hasDirectoryPath && $0.lastPathComponent != "Engine" }
        return projects.contains { project in
            ["Win64", "WinGDK", "Win32"].contains { contents(of: project.appendingPathComponent("Binaries/\($0)")).contains(where: isUnreal) }
        }
    }

    private static func hasAntiCheat(_ dir: URL) -> Bool {
        contents(of: dir).map { $0.lastPathComponent.lowercased() }.contains {
            $0.hasPrefix("easyanticheat") || $0 == "start_protected_game.exe" || $0 == "battleye" || $0.hasPrefix("beclient")
        }
    }

    /// Every program made with Delphi has this code near its start: it copies memory.
    private static func isDelphi(_ exe: URL) throws -> Bool {
        let code = Data([0xdf, 0x28, 0xdf, 0x68, 0x08, 0xdf, 0x68, 0x10, 0xdf, 0x68, 0x18])
        return try Data(contentsOf: exe, options: .mappedIfSafe).prefix(24 << 20).range(of: code) != nil
    }

    /// Graphics DLLs that the program names in its text, in ASCII or UTF-16.
    private static func graphicsNames(in file: URL) throws -> Set<GraphicsApi> {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        var names = Set<GraphicsApi>()
        data.withUnsafeBytes { (text: UnsafeRawBufferPointer) in
            let end = text.count
            var next = 0
            // memchr, because a loop over every byte takes seconds in a debug build.
            while next < end, let found = memchr(text.baseAddress! + next, 0x2e, end - next) {
                let dot = found - UnsafeMutableRawPointer(mutating: text.baseAddress!)
                next = dot + 1
                let step = dot + 1 < end && text[dot + 1] == 0 ? 2 : 1
                guard dot + 3 * step < end, text[dot + step] | 0x20 == 0x64, text[dot + 2 * step] | 0x20 == 0x6c, text[dot + 3 * step] | 0x20 == 0x6c else { continue }
                var name: [UInt8] = []
                var at = dot - step
                while at >= 0, name.count < 20 {
                    let c = text[at] >= 0x41 && text[at] <= 0x5a ? text[at] | 0x20 : text[at]
                    guard (0x61...0x7a).contains(c) || (0x30...0x39).contains(c) || c == 0x5f || c == 0x2d else { break }
                    name.append(c)
                    at -= step
                }
                if let api = GraphicsApi.of(dll: String(decoding: name.reversed(), as: UTF8.self) + ".dll") { names.insert(api) }
            }
        }
        return names
    }

    private static func files(in dir: URL) -> [URL] { contents(of: dir).filter { !$0.hasDirectoryPath } }
}

/// What a folder holds, in a fixed order; folders know that they are folders.
func contents(of folder: URL) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
}
