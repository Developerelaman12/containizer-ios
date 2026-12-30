import Foundation

enum Architecture: String, Codable { case x86, x64, arm64, unknown }

enum GraphicsApi: String, Codable, CaseIterable {
    case ddraw, d3d8, d3d9, d3d10, d3d11, d3d12, opengl, vulkan

    var isDirect3D: Bool { rawValue.hasPrefix("d3d") }

    var title: String {
        switch self {
        case .ddraw: return "DirectDraw"
        case .opengl: return "OpenGL"
        case .vulkan: return "Vulkan"
        default: return "DirectX " + rawValue.dropFirst(3)
        }
    }

    static func of(dll: String) -> GraphicsApi? {
        switch dll {
        case "opengl32.dll": return .opengl
        case "vulkan-1.dll": return .vulkan
        case "d3d10_1.dll", "d3d10core.dll": return .d3d10
        default: return dll.hasSuffix(".dll") ? GraphicsApi(rawValue: String(dll.dropLast(4))).flatMap { $0 == .opengl || $0 == .vulkan ? nil : $0 } : nil
        }
    }
}

enum GameEngine: String, Codable {
    case unity, unityIl2cpp, unreal, godot, gamemaker, source, rpgMaker, renpy, xna, clickteam

    var title: String {
        switch self {
        case .unity, .unityIl2cpp: return "Unity"
        case .unreal: return "Unreal Engine"
        case .godot: return "Godot"
        case .gamemaker: return "GameMaker"
        case .source: return "Source"
        case .rpgMaker: return "RPG Maker"
        case .renpy: return "Ren'Py"
        case .xna: return "XNA / MonoGame"
        case .clickteam: return "Clickteam Fusion"
        }
    }
}

enum Finding: String, Codable {
    /// The program only starts another one.
    case launcher
    case antiCheat
    /// A DLL the game cannot start without is absent: the copy is incomplete.
    case missingFile
    /// A graphics DLL beside the game replaces ours (a mod, ReShade).
    case graphicsMod
    case notAProgram
}

/// What is known about a game from its files alone.
struct GameReport: Codable, Equatable {
    var architecture: Architecture
    var engine: GameEngine?
    /// Set only when the files point to exactly one. Otherwise the first launch decides.
    var graphicsApi: GraphicsApi?
    var findings: [Finding]
    /// A 32-bit program made with Delphi, like the old GameMaker.
    var delphi = false
    /// A packed copy that opens itself, or one part of it. Nil in the lists of older versions.
    var archive: Bool?
}
