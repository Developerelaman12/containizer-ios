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
    enum Screen { case games, details, phone, add, shop }
    enum Adding: Equatable {
        case folder
        /// How much is unpacked, in percent.
        case archive(Int)
    }

    private(set) var games: [Game] = []
    private(set) var selected: String?
    /// The list of games has not been read yet.
    private(set) var loading = true
    /// A game is being copied or unpacked.
    private(set) var adding: Adding?
    /// The site is being asked for this one.
    private(set) var asking: Parcel?
    /// This one has come from the library and is being unpacked.
    private(set) var unpacking: Parcel?
    /// It is on the shelf, and its page may say goodbye.
    private(set) var landed = false
    /// Grows when a preview is replaced, so that screens read it again.
    private(set) var previews = 0
    private(set) var phone: Phone?
    /// What is played now.
    private(set) var session: Session?
    /// The app was closed together with this game the last time.
    private(set) var accident: Game?
    /// Its next start will be another one, see `Care`.
    private(set) var isCured = false
    /// Stars and music, from evening to morning.
    private(set) var night = Night.now
    private(set) var language = Language.now
    /// Where the cover of the chosen game lies on the screen. The game comes forward from there.
    @ObservationIgnored var cover: CGRect?
    @ObservationIgnored private var stop: (() -> Void)?
    /// An archive that came before the list of games was read.
    @ObservationIgnored private var early: URL?
    var screen = Screen.games
    /// The lesson that Vivo gives now.
    var lesson: Int? = Taught.isNeeded ? 0 : nil
    /// Shown at the bottom for a few seconds.
    var message: String?

    let places = Places.standard
    let art = Art(places: .standard)
    let engine = EngineChoice.engine
    let sounds = Sounds()
    let shop = Shop()
    let downloads = Downloads(.standard)
    private let repairs = RepairsLoader()
    let renewal = Renewal(signer: EngineChoice.signer, engine: EngineChoice.engine, places: .standard)
    private let pads = PadStore(.standard)
    private let settings = PerGame<GameSettings>(folder: Places.standard.support.appendingPathComponent("settings"))

    var game: Game? { games.first { $0.id == selected } }

    func start() async {
        phone = Phone.read()
        downloads.arrived = { self.takeDownloaded() }
        downloads.refused = { self.message = $0 }
        downloads.expired = { self.bring($0) }
        engine.prepare()
        await refresh()
        loading = false
        let next = NextStart.keep(places).take(), note = RunningNote.keep(places).take()
        if let note, let game = games.first(where: { $0.folder == note.folder }) {
            let run = Run(end: note.left || note.away ? .left : .closed, seconds: note.seconds, shown: note.shown)
            let plan = LaunchPlan(
                game, steam: GameRepairs.steamNumber(of: game, places), care: Care.keep(places).read(game) ?? Care(), server: ServerRepairs.kept(places))
            isCured = await engine.care(for: game, after: run, plan, lastTime: true, places)
        }
        if let early {
            add(early)
            self.early = nil
        } else if let next, next.isFresh(Date()), let game = games.first(where: { $0.folder == next.folder }) {
            select(game)
            play(game)
        } else if let note, !note.away, !note.left {
            accident = games.first { $0.folder == note.folder }
        }
        takeDownloaded()
        await renewal.look()
        if session == nil, message == nil { message = renewal.warning }
    }

    /// Asks for new repairs of games. Nothing waits for them.
    func askForRepairs() { Task { await repairs.look(places) } }

    /// Games may also be copied from a computer or with the Files app.
    func refresh() async {
        if session == nil && adding == nil { await change { $0 } }
    }

    func select(_ game: Game) { selected = game.id }

    /// The player goes to another game.
    func choose(_ game: Game) {
        sounds.play(.next)
        select(game)
    }

    /// Another app has passed an archive on.
    func open(_ file: URL) {
        if loading { early = file } else { add(file) }
    }

    /// Starts to bring an archive from a site. Says why it cannot.
    func download(_ request: URLRequest, _ parcel: Parcel, size: Int64) -> String? {
        guard downloads.coming == nil else { return Self.busy }
        // The archive and the game that is unpacked from it lie side by side for a while.
        if let free = Phone.free(places), size > 0, Int(size) * 2 > free {
            let need = (Int(size) * 2 - free) / 1_000_000_000 + 1
            return tr("Не хватает места: освободите ещё \(need) ГБ", "Not enough space: free \(need) GB more")
        }
        downloads.start(request, parcel, size: size)
        return nil
    }

    private static var busy: String { tr("Одна игра уже скачивается. Подождите её или отмените", "One game is being downloaded already. Wait for it or cancel it") }

    /// Brings a game of the library. Its site is asked for the file first.
    func bring(_ parcel: Parcel, _ visit: ShopVisit? = nil) {
        guard asking == nil, let page = parcel.page, let file = parcel.file else { return }
        guard downloads.coming == nil else {
            message = Self.busy
            return
        }
        asking = parcel
        Task {
            do {
                let found = try await (visit ?? ShopVisit(page)).find(file)
                message = found.offer.trouble ?? download(found.request, parcel, size: found.size)
            } catch is URLError {
                message = tr("Нет связи с сайтом игры. Проверьте интернет и попробуйте ещё раз", "The site of the game does not answer. Check the internet and try again")
            } catch {
                message = tr("Сайт не отдал файл. Попробуйте ещё раз или скачайте со страницы автора, ссылка внизу", "The site did not give the file. Try again or get it from the author's page, the link is below")
            }
            asking = nil
        }
    }

    /// Goes on with what broke off.
    func goOn() { downloads.goOn() }

    /// The page of the game has said goodbye.
    func settle() {
        landed = false
        shop.chosen = nil
        message = Self.done
    }

    private static var done: String { tr("Готово, игра на полке", "Done, the game is on the shelf") }

    /// Puts what has been downloaded on the shelf, as soon as nothing else is going on.
    private func takeDownloaded() {
        if !loading, session == nil, adding == nil, let archive = downloads.ready { add(archive, isDownloaded: true) }
    }

    /// Takes a folder with a game or an archive.
    func add(_ source: URL, isDownloaded: Bool = false) {
        guard session == nil, adding == nil else {
            session?.message = tr("Сначала выйдите из игры", "Leave the game first")
            return Self.forget(source)
        }
        let isFolder = source.hasDirectoryPath, places = places
        // One that came through the app itself is of no use to anybody else.
        func finish() { if isDownloaded { downloads.clear(source) } }
        let parcel = isDownloaded ? downloads.parcel(of: source) : nil
        unpacking = parcel
        adding = isFolder ? .folder : .archive(0)
        let work = Task.detached {
            try Self.bring(source, places) { percent in
                Task { @MainActor in if self.adding != nil { self.adding = .archive(percent) } }
            }
        }
        stop = work.cancel
        Task {
            var isDone = false
            do {
                var new = try await work.value
                // The library knows its name better than its files do.
                if let title = parcel?.title { new.title = title }
                let game = new
                isDone = true
                await change { [game] + $0.filter { $0.id != game.id } }
                select(game)
                finish()
                if isDownloaded {
                    // The page of this game says goodbye itself, and that of another one stays.
                    if let page = parcel?.page, shop.chosen?.page == page { landed = true } else { message = Self.done }
                    if landed || shop.chosen == nil { screen = .games }
                } else {
                    shop.chosen = nil
                    screen = .details
                }
                if !isDownloaded, !isFolder { message = tr("Готово. Сам архив больше не нужен, его можно удалить", "Done. The archive is not needed any more, you can delete it") }
            } catch is CancellationError {
                finish()
            } catch Library.AddError.noGame {
                finish()
                message = tr("Здесь нет Windows-игры, готовой к запуску. Установщики не подходят", "There is no Windows game here that is ready to run. Installers do not work")
            } catch Library.AddError.archive {
                finish()
                message = Issue.archive.text
            } catch Zip.Trouble.broken {
                finish()
                message = tr("Архив повреждён или скачался не до конца. Скачайте его ещё раз", "The archive is damaged or was not fully downloaded. Download it again")
            } catch is Zip.Trouble {
                finish()
                message = isDownloaded ? tr("Этот архив приложение не откроет. Попробуйте другую игру", "The app cannot open this archive. Try another game")
                    : tr("Этот архив приложение не откроет. Распакуйте его в «Файлах» и добавьте папку", "The app cannot open this archive. Unpack it in Files and add the folder")
            } catch CocoaError.fileWriteOutOfSpace {
                // A downloaded one stays: the app tries again when it is opened the next time.
                message = isDownloaded ? tr("Не хватает места, чтобы распаковать игру. Освободите его и откройте приложение снова", "There is not enough space to unpack the game. Free some and open the app again")
                    : tr("На iPhone не хватает места для этой игры", "There is not enough space on the iPhone for this game")
            } catch {
                finish()
                message = tr("Не удалось добавить игру: \(error.localizedDescription)", "Could not add the game: \(error.localizedDescription)")
            }
            (adding, unpacking) = (nil, nil)
            // One more may have come meanwhile. One that did not fit would only fail again.
            if isDone { takeDownloaded() }
        }
    }

    func stopAdding() { stop?() }

    /// What another app has passed on is a copy, and nobody would see it here.
    nonisolated private static func forget(_ source: URL) {
        if source.deletingLastPathComponent().lastPathComponent == "Inbox" { try? FileManager.default.removeItem(at: source) }
    }

    /// The game may be in iCloud or on a USB drive: the system must prepare it first.
    nonisolated private static func bring(_ source: URL, _ places: Places, progress: (Int) -> Void) throws -> Game {
        let opened = source.startAccessingSecurityScopedResource()
        defer {
            if opened { source.stopAccessingSecurityScopedResource() }
            forget(source)
        }
        var problem: NSError?
        var result: Result<Game, Error>?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &problem) { url in
            result = Result {
                if source.hasDirectoryPath { return try Library.add(url, places) }
                let zip = try Zip(url)
                if let free = Phone.free(places), zip.size > free { throw CocoaError(.fileWriteOutOfSpace) }
                var last = 0
                return try Library.add(zip, name: url.deletingPathExtension().lastPathComponent, places) { ready in
                    let percent = ready * 100 / max(zip.size, 1)
                    if percent > last { progress(percent) }
                    last = percent
                }
            }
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
                Care.keep(places).remove(game)
                Sharpness.keep(places).remove(game)
                screen = .games
            } catch {
                message = tr("Не удалось удалить игру: \(error.localizedDescription)", "Could not delete the game: \(error.localizedDescription)")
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
            message = tr("Не удалось открыть эту картинку", "Could not open this picture")
        }
    }

    // MARK: Playing

    func play(_ game: Game) {
        guard session == nil else { return }
        // The engine would only show a black screen.
        if game.report.archive == true {
            message = Issue.archive.text
            return
        }
        accident = nil
        shop.rest()
        sounds.play(.play)
        renewal.hold = true
        session = Session(game, place: .game(engine), pads: pads, settings: settings, places: places, ready: renewal.handOver)
    }

    /// A place to try the buttons without a game; `game` means its own buttons, which are changed at once.
    func practice(_ game: Game? = nil) {
        guard session == nil else { return }
        session = Session(game, place: .yard(Yard()), pads: pads, settings: settings, places: places)
        if game != nil { session?.edit() }
    }

    func endSession() {
        session = nil
        renewal.hold = engine.used
        takeDownloaded()
    }

    func forgetAccident() { accident = nil }

    // MARK: The night

    /// The app may stay open until the evening.
    func lookAtClock() { if night != Night.now { night = Night.now } }

    func endLessons() {
        lesson = nil
        Taught.remember()
    }

    /// Once more, for those who skipped them.
    func teach() {
        screen = .games
        lesson = 0
    }

    func speak(_ language: Language) {
        Language.choose(language)
        self.language = language
    }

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
        case .failure: message = tr("Не удалось прочитать или сохранить список игр", "Could not read or save the list of games")
        }
    }
}
