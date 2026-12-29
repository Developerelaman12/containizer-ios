import Foundation

/// Repairs of single games that our server tells, so that a game can be repaired without a new version of the app.
/// The server has one text for everybody; the app takes all of it and tells nothing about the player or their games.
///
///     Containizer repairs 1
///     # Words after this sign are for people.
///     [fnafbag.exe]
///     args = --rendering-driver opengl3_angle
///     MADEIRA_DXMT_BC_ASTC = 1
///     [engine:godot]
///     MADEIRA_COVER_WINDOW_MS = 4000
///
/// A part is for a program, for an engine or for all games: `[all]`. Nothing after "=" takes a setting of the app away.
struct ServerRepairs: Equatable {
    static let address = URL(string: "https://3-109-207-130.sslip.io/repairs.txt")!
    static let head = "Containizer repairs 1"
    /// So much is more than enough, and nobody can fill the phone with it.
    static let most = 200_000

    /// What belongs to one game, all parts together.
    struct Lines: Equatable {
        var args: String?
        /// Names for the environment of the engine. Nil takes one away.
        var environment: [String: String?] = [:]
        /// Names for its settings file.
        var settings: [String: String?] = [:]
    }

    private var parts: [(name: String, lines: Lines)] = []

    static func == (one: Self, other: Self) -> Bool { one.parts.elementsEqual(other.parts) { $0.name == $1.name && $0.lines == $1.lines } }

    init() {}

    /// Nil if this is something else, such as the page of a Wi-Fi that wants a sign-in. A line that is not understood is
    /// left out, so that one slip does not take the repairs of all other games away.
    init?(_ data: Data) {
        guard data.count <= Self.most, let text = String(data: data, encoding: .utf8) else { return nil }
        let rows = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard rows.first == Self.head else { return nil }
        for row in rows.dropFirst() where !row.isEmpty && !row.hasPrefix("#") {
            if row.hasPrefix("["), row.hasSuffix("]") {
                parts.append((row.dropFirst().dropLast().trimmingCharacters(in: .whitespaces).lowercased(), Lines()))
            } else if !parts.isEmpty, let sign = row.firstIndex(of: "=") {
                let name = row[..<sign].trimmingCharacters(in: .whitespaces), value = row[row.index(after: sign)...].trimmingCharacters(in: .whitespaces)
                Self.add(name, value, to: &parts[parts.count - 1].lines)
            }
        }
    }

    private static func add(_ name: String, _ value: String, to lines: inout Lines) {
        guard value.count <= 300, value.unicodeScalars.allSatisfy({ (0x20..<0x7f).contains($0.value) }) else { return }
        if name == "args" { return lines.args = value }
        // The rest are switches and numbers. Without paths the text cannot lead the engine to other files or programs.
        guard !value.contains("/"), !value.contains("\\"), !own.contains(name) else { return }
        let new: String? = value.isEmpty ? nil : value
        if name.wholeMatch(of: #/(MADEIRA|DXMT|FEX|CONTAINIZER)_[A-Z0-9_]{1,60}/#) != nil {
            lines.environment.updateValue(new, forKey: name)
        } else if name.wholeMatch(of: #/[a-z][a-z0-9-]{1,40}/#) != nil {
            lines.settings.updateValue(new, forKey: name)
        }
    }

    /// What to start and where is for the app alone to say.
    private static let own: Set<String> = ["MADEIRA_EXE", "MADEIRA_ARGS", "MADEIRA_WORKDIR", "MADEIRA_LAUNCH_32BIT", "MADEIRA_DOCS_DIR"]

    /// From what is for all to what is for this game alone; the later one wins.
    func lines(for game: Game) -> Lines {
        let program = (game.exe as NSString).lastPathComponent.lowercased()
        var names = ["all"]
        if let engine = game.report.engine { names.append("engine:\(engine)".lowercased()) }
        names.append(program)
        var result = Lines()
        for name in names {
            for part in parts where part.name == name {
                if let args = part.lines.args { result.args = args }
                result.environment.merge(part.lines.environment) { $1 }
                result.settings.merge(part.lines.settings) { $1 }
            }
        }
        return result
    }

    // MARK: On the phone

    private static func file(_ places: Places) -> URL { places.support.appendingPathComponent("repairs.txt") }

    /// The last ones that came. Without the internet the app goes on with them.
    static func kept(_ places: Places) -> ServerRepairs { (try? Data(contentsOf: file(places))).flatMap(ServerRepairs.init) ?? ServerRepairs() }

    /// Keeps new ones. False if they are of no use.
    @discardableResult
    static func keep(_ data: Data, _ places: Places) -> Bool {
        guard ServerRepairs(data) != nil else { return false }
        try? FileManager.default.createDirectory(at: places.support, withIntermediateDirectories: true)
        return (try? data.write(to: file(places), options: .atomic)) != nil
    }
}
