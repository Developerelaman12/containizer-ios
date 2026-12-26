import Observation
import SwiftUI

extension Places {
    static let standard: Places = {
        func url(_ folder: FileManager.SearchPathDirectory) -> URL { FileManager.default.urls(for: folder, in: .userDomainMask)[0] }
        return Places(documents: url(.documentDirectory), support: url(.applicationSupportDirectory))
    }()
}

@MainActor @Observable
final class AppModel {
    enum Screen { case games, details, phone }

    private(set) var games: [Game] = []
    private(set) var selected: String?
    /// The list of games has not been read yet.
    private(set) var loading = true
    /// A game is being copied.
    private(set) var adding = false
    /// Grows when a preview is replaced, so that screens read it again.
    private(set) var previews = 0
    private(set) var phone: Phone?
    /// What is played now.
    private(set) var session: Session?
    /// The app was closed together with this game the last time.
    private(set) var accident: Game?
    /// Stars and music, from evening to morning.
    private(set) var night = Night.now
    /// Where the cover of the chosen game lies on the screen. The game comes forward from there.
    @ObservationIgnored var cover: CGRect?
    var screen = Screen.games
    /// Shown at the bottom for a few seconds.
    var message: String?

    let places = Places.standard
    let art = Art(places: .standard)
    let engine = EngineChoice.engine
    let sounds = Sounds()
    private let pads = PadStore(.standard)
    private let settings = PerGame<GameSettings>(folder: Places.standard.support.appendingPathComponent("settings"))

    var game: Game? { games.first { $0.id == selected } }

    func start() async {
        phone = Phone.read()
        engine.prepare()
        await refresh()
        loading = false
        let next = NextStart.keep(places).take(), note = RunningNote.keep(places).take()
        if let next, next.isFresh(Date()), let game = games.first(where: { $0.folder == next.folder }) {
            select(game)
            play(game)
        } else if let note, !note.away {
            accident = games.first { $0.folder == note.folder }
        }
    }

    /// Games may also be copied from a computer or with the Files app.
    func refresh() async {
        if session == nil && !adding { await change { $0 } }
    }

    func select(_ game: Game) { selected = game.id }

    /// The player goes to another game.
    func choose(_ game: Game) {
        sounds.play(.next)
        select(game)
    }

    func add(_ folder: URL) {
        guard !adding else { return }
        adding = true
        Task {
            do {
                let places = places
                let game = try await Task.detached { try Self.copy(folder, places) }.value
                await change { [game] + $0.filter { $0.id != game.id } }
                select(game)
                screen = .details
            } catch Library.AddError.noGame {
                message = "В этой папке нет Windows-программ"
            } catch CocoaError.fileWriteOutOfSpace {
                message = "На iPhone не хватает места для этой игры"
            } catch {
                message = "Не удалось скопировать игру: \(error.localizedDescription)"
            }
            adding = false
        }
    }

    /// The folder may be in iCloud or on a USB drive: the system must prepare it first.
    nonisolated private static func copy(_ folder: URL, _ places: Places) throws -> Game {
        let opened = folder.startAccessingSecurityScopedResource()
        defer { if opened { folder.stopAccessingSecurityScopedResource() } }
        var problem: NSError?
        var result: Result<Game, Error>?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: [], error: &problem) { url in
            result = Result { try Library.add(url, places) }
        }
        guard let result else { throw problem ?? CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    /// Deletes the game with all its files.
    func remove(_ game: Game) {
        Task {
            let folder = places.games.appendingPathComponent(game.folder)
            do {
                try await Task.detached { try FileManager.default.removeItem(at: folder) }.value
                art.remove(game)
                pads.remove(game)
                settings.remove(game)
                screen = .games
            } catch {
                message = "Не удалось удалить игру: \(error.localizedDescription)"
            }
            await change { $0 }
        }
    }

    /// Another program of the same folder starts the game.
    func setProgram(_ exe: URL, of game: Game) {
        Task {
            let folder = places.games.appendingPathComponent(game.folder, isDirectory: true)
            await change { games in try games.map { $0.id == game.id ? try Library.describe(folder, exe: exe) ?? $0 : $0 } }
        }
    }

    func programs(of game: Game) async -> [URL] {
        let folder = places.games.appendingPathComponent(game.folder, isDirectory: true)
        return await Task.detached { GameFinder.find(in: folder) }.value
    }

    func setPreview(_ data: Data?, of game: Game) async {
        do {
            guard let data else { throw CocoaError(.fileReadUnknown) }
            try await art.setPreview(data, game)
            previews += 1
            screen = .games
        } catch {
            message = "Не удалось открыть эту картинку"
        }
    }

    // MARK: Playing

    func play(_ game: Game) {
        guard session == nil else { return }
        accident = nil
        sounds.play(.play)
        session = Session(game, place: .game(engine), pads: pads, settings: settings, places: places)
    }

    /// A place to try the buttons without a game; `game` means its own buttons, which are changed at once.
    func practice(_ game: Game? = nil) {
        guard session == nil else { return }
        session = Session(game, place: .yard(Yard()), pads: pads, settings: settings, places: places)
        if game != nil { session?.edit() }
    }

    func endSession() { session = nil }
    func forgetAccident() { accident = nil }

    // MARK: The night

    /// The app may stay open until the evening.
    func lookAtClock() { if night != Night.now { night = Night.now } }
    /// A game has its own sound.
    var hasMusic: Bool { night && (session?.isYard ?? true) }

    // MARK: The list

    /// Changes the list in its file, so that a list that cannot be read is never replaced by an empty one.
    private func change(_ how: @escaping @Sendable ([Game]) throws -> [Game]) async {
        let places = places
        let result = await Task.detached {
            Result<[Game], Error> {
                try FileManager.default.createDirectory(at: places.games, withIntermediateDirectories: true)
                let known = try Library.load(places)
                let games = Library.refresh(try how(known), places)
                if games != known { try Library.save(games, places) }
                return games
            }
        }.value
        switch result {
        case .success(let list):
            games = list
            if game == nil { selected = list.first?.id }
        case .failure: message = "Не удалось прочитать или сохранить список игр"
        }
    }
}
