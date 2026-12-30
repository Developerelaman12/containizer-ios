import Darwin
import Foundation

// Four files of the engine are Swift and were written for another app. They are used unchanged,
// so this file has what they expect from an app around them, under the names they know.

/// Everything goes to stderr, which is the log of the engine.
final class LogStore: Sendable {
    static let shared = LogStore()

    enum LogEntry {
        enum Level: String { case info, success, error, debug }
    }

    func log(_ message: String, level: LogEntry.Level = .info) {
        fputs("[\(level.rawValue)] \(message)\n", stderr)
    }
}

/// Reads the settings file that is written before every start, see `LaunchPlan.settingsFile`.
enum MadeiraConfig {
    static let file = URL.documentsDirectory.appendingPathComponent("madeira.cfg")

    /// The last line with this name counts.
    static func get(_ key: String) -> String? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        var found: String?
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts[0] == key { found = parts[1] }
        }
        return found
    }

    /// A game has no settings file of its own here: there is one file, and it is made for the game.
    static func gameValue(_ key: String) -> String? { nil }

    static func early(_ name: String, old: @autoclosure () -> String?) -> String? {
        get("env." + name) ?? getenv(name).map { String(cString: $0) }
    }

    static func flag(_ name: String, fallback: Bool = true) -> Bool { isOn(early(name, old: nil), fallback) }
    static func bool(_ key: String, default fallback: Bool = false) -> Bool { isOn(get(key), fallback) }

    /// Only `LaunchPlan` decides about the settings.
    @discardableResult
    static func set(_ key: String, _ value: String?) -> Bool { false }

    private static func isOn(_ value: String?, _ fallback: Bool) -> Bool {
        guard let value, !value.isEmpty else { return fallback }
        return !["0", "off", "no", "false"].contains(value.lowercased())
    }
}

/// Whether iOS lets this app run translated code.
struct SigningStatus {
    let known: Bool
    let flags: UInt32
    var debuggable: Bool { !known || flags & 0x4 != 0 }
    var debugged: Bool { known && flags & 0x1000_0000 != 0 }

    static var current: SigningStatus {
        var flags: UInt32 = 0
        let known = jit_cs_status(&flags)
        return SigningStatus(known: known, flags: flags)
    }
}

func isDebuggerAttached() -> Bool {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    return sysctl(&name, UInt32(name.count), &info, &size, nil, 0) == 0 && info.kp_proc.p_flag & P_TRACED != 0
}

enum HuntJITSetup {
    nonisolated static var on: Bool { true }
}

/// The app of the engine can also be reached through another VPN.
enum JITVPN {
    static let usesWireGuard = false
}

/// The engine can open its app again after a game. Containizer does not ask for that yet (MADEIRA_SELF_REOPEN is not set),
/// so of all this only the names are needed.
enum JITMethod { case builtIn }

@MainActor
final class JITCoordinator {
    static let shared = JITCoordinator()
    let resolvedMethod = JITMethod.builtIn
    var pairingImported: Bool { PairingStore.hasKey }
}

enum JITPairingFileStore {
    static func data() throws -> Data { try PairingStore.read() ?? { throw CocoaError(.fileNoSuchFile) }() }
}

func L(_ text: String) -> String { text }

// The native part of the engine asks the app about features that Containizer does not have.

/// A mouse connected to the iPhone.
@_cdecl("winios_mouse_routing_enabled")
func winiosMouseRoutingEnabled() -> Int32 { 0 }

/// A web page in a window of a game.
@_cdecl("madeira_web_window_start")
func madeiraWebWindowStart(_ port: UnsafeMutablePointer<Int32>?, _ key: UnsafeMutablePointer<CChar>?, _ size: Int32) -> Int32 { 0 }

@_cdecl("madeira_web_window_stop")
func madeiraWebWindowStop() {}
