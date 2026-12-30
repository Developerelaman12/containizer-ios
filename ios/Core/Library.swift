import Foundation

struct Game: Codable, Equatable, Identifiable {
    var title: String
    /// Folder of the game inside "Games".
    var folder: String
    /// Path of the program from "Games", with "/".
    var exe: String
    var report: GameReport

    var id: String { folder }

    /// The same for the same game after every restart, unlike `hashValue`.
    var mark: UInt64 { folder.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 } }
}

/// The places where the app keeps things. Everything a player may want to see is in Documents.
struct Places {
    /// Shown in the Files app.
    let documents: URL
    /// The app's own notes.
    let support: URL

    /// A game is a folder here. Also a game copied from a computer or the Files app.
    var games: URL { documents.appendingPathComponent("Games", isDirectory: true) }
    /// The C: drive of Windows and its registry.
    var windows: URL { documents.appendingPathComponent("wine", isDirectory: true) }
    var list: URL { support.appendingPathComponent("games.json") }

    func file(of game: Game) -> URL { games.appendingPathComponent(game.exe) }

    /// Windows sees the games as C:\Games. A link lets them stay in plain sight.
    func linkGames() throws {
        let drive = windows.appendingPathComponent("drive_c", isDirectory: true)
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: games, withIntermediateDirectories: true)
        let link = drive.appendingPathComponent("Games").path
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == "../../Games" { return }
        guard !FileManager.default.fileExists(atPath: link) else { throw CocoaError(.fileWriteFileExists) }
        try? FileManager.default.removeItem(atPath: link) // A link to nowhere.
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "../../Games")
    }
}

/// The list of games, always in step with the folder where they are.
enum Library {
    /// Throws if the list exists but cannot be read, so that it is not replaced by an empty one.
    static func load(_ places: Places) throws -> [Game] {
        guard FileManager.default.fileExists(atPath: places.list.path) else { return [] }
        return try JSONDecoder().decode([Game].self, from: Data(contentsOf: places.list))
    }

    static func save(_ games: [Game], _ places: Places) throws {
        try FileManager.default.createDirectory(at: places.support, withIntermediateDirectories: true)
        try JSONEncoder().encode(games).write(to: places.list, options: .atomic)
    }

    /// New folders become games at the top, games without files leave.
    /// The rest is looked at again: a game may have been copied only in part the last time.
    static func refresh(_ known: [Game], _ places: Places) -> [Game] {
        let folders = contents(of: places.games).filter(\.hasDirectoryPath)
        let present = known.compactMap { (game: Game) -> Game? in
            guard let report = try? GameAnalyzer.analyze(places.file(of: game)) else { return nil }
            var game = game
            game.report = report
            return game
        }
        let taken = Set(present.map(\.folder))
        return folders.filter { !taken.contains($0.lastPathComponent) }.compactMap { try? describe($0) } + present
    }

    /// Nil if there is no program in the folder. `exe` is the likeliest one if it is not given.
    static func describe(_ folder: URL, exe: URL? = nil) throws -> Game? {
        guard let exe = exe ?? GameFinder.find(in: folder).first else { return nil }
        let inside = exe.standardizedFileURL.pathComponents.dropFirst(folder.standardizedFileURL.pathComponents.count)
        let name = folder.lastPathComponent
        return Game(
            title: GameFinder.title(of: folder, exe: exe), folder: name,
            exe: ([name] + inside).joined(separator: "/"), report: try GameAnalyzer.analyze(exe)
        )
    }

    enum AddError: Error { case noGame, archive }

    /// Tells before anything is copied that there is nothing to play.
    private static func check(_ folder: URL) throws {
        guard let exe = GameFinder.find(in: folder).first else { throw AddError.noGame }
        if GameAnalyzer.isArchive(exe) { throw AddError.archive }
    }

    /// Copies a folder with a game to "Games".
    /// Files on the same disk are not doubled: iOS lets both copies share them.
    static func add(_ folder: URL, _ places: Places) throws -> Game {
        try check(folder)
        if folder.deletingLastPathComponent().standardizedFileURL.path == places.games.standardizedFileURL.path {
            guard let game = try describe(folder) else { throw AddError.noGame }
            return game
        }
        return try bring(places) { draft in
            try FileManager.default.copyItem(at: folder, to: draft)
            return (draft, folder.lastPathComponent)
        }
    }

    /// Unpacks an archive with a game to "Games". `progress` is told how many bytes are ready.
    static func add(_ zip: Zip, name: String, _ places: Places, progress: (Int) -> Void = { _ in }) throws -> Game {
        try bring(places) { draft in
            try zip.unpack(to: draft, progress: progress)
            // Often everything lies in one more folder, and its name is the better one.
            var folder = draft, best = name
            while case let inside = contents(of: folder), inside.count == 1, inside[0].hasDirectoryPath {
                folder = inside[0]
                if !dull.contains(folder.lastPathComponent.lowercased()) { best = folder.lastPathComponent }
            }
            return (folder, best)
        }
    }

    /// Folders are called so for many games.
    private static let dull: Set<String> = [
        "windows", "win", "win32", "win64", "windows32", "windows64", "x64", "x86", "windowsnoeditor", "build", "builds", "release", "game", "bin",
    ]

    /// A game is made aside, so an unfinished one never looks like a game.
    /// `fill` puts it into the given folder, and tells what of it to keep and under which name.
    private static func bring(_ places: Places, _ fill: (URL) throws -> (folder: URL, name: String)) throws -> Game {
        let files = FileManager.default
        let draft = places.support.appendingPathComponent("adding", isDirectory: true)
        try files.createDirectory(at: places.support, withIntermediateDirectories: true)
        try files.createDirectory(at: places.games, withIntermediateDirectories: true)
        try? files.removeItem(at: draft)
        defer { try? files.removeItem(at: draft) }
        let (folder, name) = try fill(draft)
        try check(folder)
        let target = freeName(name, places)
        try files.moveItem(at: folder, to: target)
        guard let game = try describe(target) else { throw AddError.noGame }
        return game
    }

    /// How many bytes the files of a game take. Slow for a game with many files.
    static func size(of game: Game, _ places: Places) -> Int {
        let files = FileManager.default.enumerator(at: places.games.appendingPathComponent(game.folder), includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        var size = 0
        while let file = files?.nextObject() as? URL {
            guard let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), values.isRegularFile == true else { continue }
            size += values.fileSize ?? 0
        }
        return size
    }

    /// A free name in "Games" for a folder that is being added.
    static func freeName(_ name: String, _ places: Places) -> URL {
        // Windows does not accept these characters.
        let clean = String(name.map { "<>:\"/\\|?*".contains($0) ? "_" : $0 }).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        let base = clean.isEmpty ? "Game" : clean
        for number in 1... {
            let url = places.games.appendingPathComponent(number == 1 ? base : "\(base) \(number)", isDirectory: true)
            if !FileManager.default.fileExists(atPath: url.path) { return url }
        }
        fatalError("unreachable")
    }
}

/// What the player chose in the menu of a game.
struct GameSettings: Codable, Equatable {
    /// The most frames per second, 0 for no limit.
    var limit = 0
    /// Frames per second, memory and heat are on the screen.
    var numbers = false
}

/// Keeps something for every game in `folder`; a nil game means all games.
struct PerGame<Value: Codable> {
    let folder: URL

    /// Nil if nothing is kept, or if it is damaged: then the game starts as a new one.
    func read(_ game: Game?) -> Value? {
        (try? Data(contentsOf: file(game))).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func write(_ value: Value, _ game: Game?) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file(game), options: .atomic)
    }

    func remove(_ game: Game?) { try? FileManager.default.removeItem(at: file(game)) }

    private func file(_ game: Game?) -> URL {
        folder.appendingPathComponent((game.map { String($0.mark, radix: 16) } ?? "all") + ".json")
    }
}
