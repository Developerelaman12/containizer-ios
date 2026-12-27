import Foundation

/// A note that a game is running. If the app is closed together with the game, the note stays and tells about it next time.
struct RunningNote: Codable, Equatable {
    var folder: String
    /// The game has shown a picture.
    var shown: Bool
    /// The player has left the app: iOS or the player may close it then, and that is not a failure.
    var away: Bool
    /// The player has closed the game.
    var left = false
    /// How long it has been running, more or less.
    var seconds = 0.0

    static func keep(_ places: Places) -> Note<RunningNote> { Note(file: places.support.appendingPathComponent("running.json")) }
}

/// The game to start as soon as the app is opened again.
struct NextStart: Codable, Equatable {
    var folder: String
    var asked: Date

    /// Nobody expects a game to start by itself a day later.
    func isFresh(_ now: Date) -> Bool { (0...600).contains(now.timeIntervalSince(asked)) }

    static func keep(_ places: Places) -> Note<NextStart> { Note(file: places.support.appendingPathComponent("next.json")) }
}

/// Something small to remember.
struct Note<Value: Codable> {
    let file: URL

    func write(_ value: Value) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(value).write(to: file, options: .atomic)
    }

    func clear() { try? FileManager.default.removeItem(at: file) }

    func read() -> Value? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) } }

    /// Reads it for the last time.
    func take() -> Value? {
        defer { clear() }
        return read()
    }
}
