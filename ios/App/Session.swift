import Observation
import os
import SwiftUI

/// One game on the screen, or the yard where the buttons are tried.
@MainActor @Observable
final class Session {
    enum Place { case game(any Engine), yard(Yard) }

    enum Phase: Equatable {
        case checking
        /// Something must be switched on the iPhone first.
        case steps(Connection)
        case starting(slow: Bool)
        case playing
        /// iOS lets the app start only one game, and it was started already.
        case reopen
        case failed(Failure)
    }

    /// Nil only in the yard.
    let game: Game?
    let place: Place
    let controls: Controls
    private(set) var phase = Phase.checking
    /// Technical text about a failure.
    private(set) var details = ""
    /// The next start will be another one, see `Care`.
    private(set) var isCured = false
    /// Frames per second, heat and memory.
    private(set) var numbers = ""
    private(set) var choice = GameSettings()
    private(set) var editor: PadEditor?
    /// Grows with every step of the editor, which is not observable itself.
    private(set) var edits = 0
    private(set) var menu = false
    var message: String?
    /// The player is not looking at the game.
    var away = false { didSet { if away != oldValue { stepAway() } } }

    private let pads: PadStore
    private let settings: PerGame<GameSettings>
    private let places: Places
    private let note: Note<RunningNote>
    private var running: RunningNote?
    private var began = Date()
    /// What else must be done as soon as the iPhone can reach itself.
    private let ready: () async -> Void
    private var frozen = false

    init(_ game: Game?, place: Place, pads: PadStore, settings: PerGame<GameSettings>, places: Places, ready: @escaping () async -> Void = {}) {
        self.ready = ready
        (self.game, self.place, self.pads, self.settings, self.places) = (game, place, pads, settings, places)
        note = RunningNote.keep(places)
        controls = Controls(pads.load(game)) { input in
            switch place {
            case .game(let engine): engine.send(input)
            case .yard(let yard): yard.take(input)
            }
        }
        if case .game = place { choice = settings.read(game) ?? GameSettings() } else { phase = .playing }
    }

    var view: UIView {
        switch place {
        case .game(let engine): return engine.view
        case .yard(let yard): return yard
        }
    }

    /// Width of the picture divided by its height.
    var aspect: Double {
        if case .game(let engine) = place { return engine.aspect } else { return 16.0 / 9 }
    }

    var isYard: Bool { if case .yard = place { return true } else { return false } }

    // MARK: The way of a game

    /// Lasts from the check of the phone to the end of the game. True if the player has left the game by themselves.
    func run() async -> Bool {
        guard case .game(let engine) = place, let game else { return false }
        if engine.used { phase = .reopen; return false }
        while true {
            let state = await engine.connection()
            if Task.isCancelled { return false }
            if state == .noAnswer || state == .ready { UserDefaults.standard.set(true, forKey: VpnStep.worked) }
            if state == .ready { break }
            phase = .steps(state)
            try? await Task.sleep(for: .seconds(1))
        }
        guard FileManager.default.isReadableFile(atPath: places.file(of: game).path) else { return fail(.filesGone) }
        phase = .starting(slow: false)
        await ready()
        let room = await Phone.room(for: game, places)
        if Task.isCancelled { return false }
        var sharpness: Sharpness?
        if game.report.engine == .unreal {
            let store = Sharpness.keep(places), known = store.read(game) ?? Sharpness(room: room)
            try? store.write(known, game)
            sharpness = known
        }
        let plan = LaunchPlan(
            game, room: room, steam: GameRepairs.steamNumber(of: game, places), care: Care.keep(places).read(game) ?? Care(), sharpness: sharpness,
            server: ServerRepairs.kept(places))
        began = Date()
        running = RunningNote(folder: game.folder, shown: false, away: away)
        remember()
        do {
            try await engine.start(plan, limit: choice.limit)
        } catch {
            return fail(.engine(error.localizedDescription), Self.end(of: engine.log()))
        }
        await watch(engine)
        running = nil
        note.clear()
        let end = engine.end
        let log = engine.log()
        let code = end?.code.map { String($0, radix: 16) } ?? tr("неизвестен", "unknown")
        details = tr("Код \(code), кадров: \(engine.frames)", "Code \(code), frames: \(engine.frames)") + "\n" + Self.end(of: log)
        let failure = Failure.of(code: end?.code, log: log, shown: engine.shown)
        let run = Run(end: failure == nil ? .left : .failed, seconds: Date().timeIntervalSince(began), shown: engine.shown)
        // No setting makes room on the iPhone.
        if failure != .noSpace { isCured = await engine.care(for: game, after: run, plan, places) }
        guard let failure else { return true }
        return fail(failure, details)
    }

    /// As much as anybody would read on a phone.
    private static func end(of log: String) -> String { String(log.suffix(8_000)) }

    private func watch(_ engine: any Engine) async {
        var counted: (frames: UInt64, at: Date)?
        while engine.end == nil, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(phase == .playing ? 1000 : 100))
            let now = Date(), frames = engine.frames
            if phase != .playing {
                if engine.shown {
                    phase = .playing
                    remember()
                    freezeIfNeeded()
                } else if now.timeIntervalSince(began) > 60, phase != .starting(slow: true) {
                    phase = .starting(slow: true)
                }
            }
            if let running, now.timeIntervalSince(began) > running.seconds + 30 { remember() }
            // The time of a pause must not count.
            if let counted, choice.numbers, !frozen {
                let rate = Double(frames &- counted.frames) / now.timeIntervalSince(counted.at)
                numbers = tr("\(Int(rate.rounded())) кадр/с · \(Self.heat) · свободно \(Self.memory) ГБ", "\(Int(rate.rounded())) fps · \(Self.heat) · \(Self.memory) GB free")
            }
            counted = frozen ? nil : (frames, now)
        }
    }

    /// Writes down how it goes, in case that the app is closed together with the game.
    private func remember(left: Bool = false) {
        guard var note = running else { return }
        (note.shown, note.away, note.left, note.seconds) = (phase == .playing, away, left, Date().timeIntervalSince(began))
        running = note
        self.note.write(note)
    }

    private func fail(_ failure: Failure, _ text: String = "") -> Bool {
        running = nil
        note.clear()
        controls.release()
        (menu, editor, numbers, details) = (false, nil, "", text)
        phase = .failed(failure)
        return false
    }

    /// The game starts by itself when the app is opened again.
    func planReopening() {
        if let game { NextStart.keep(places).write(NextStart(folder: game.folder, asked: Date())) }
    }

    /// Grows with every try to start the game.
    private(set) var attempt = 0

    /// Only one start is allowed. If it has not come to that, the game may be tried again at once.
    func retry() {
        guard case .game(let engine) = place, !engine.used else { phase = .reopen; return }
        phase = .checking
        attempt += 1
    }

    /// The game cannot be ended without the app.
    func quit() -> Never {
        remember(left: true)
        exit(0)
    }

    // MARK: Menu and buttons

    func openMenu() { controls.release(); menu = true; freezeIfNeeded() }
    func closeMenu() { menu = false; freezeIfNeeded() }

    func write(_ text: String) {
        closeMenu()
        if case .game(let engine) = place { engine.write(text) }
    }

    func change(_ choice: GameSettings) {
        self.choice = choice
        if !choice.numbers { numbers = "" }
        if case .game(let engine) = place { engine.setLimit(choice.limit) }
        do { try settings.write(choice, game) } catch { message = tr("Не удалось сохранить настройки игры", "Could not save the settings of the game") }
    }

    func edit() {
        editor = PadEditor(controls) { [weak self] in self?.edits += 1 }
        menu = false
        freezeIfNeeded()
    }

    func endEditing() {
        editor = nil
        savePads()
        freezeIfNeeded()
    }

    func resetPads() { editor?.reset(pads.base(game)) }

    private func savePads() {
        do { try pads.save(controls.pads, game) } catch { message = tr("Не удалось сохранить кнопки", "Could not save the buttons") }
    }

    // MARK: Pauses

    private func stepAway() {
        controls.release()
        // The player may not come back.
        if away && editor != nil { savePads() }
        if case .game(let engine) = place { engine.setAway(away) }
        if phase == .playing { remember() }
        freezeIfNeeded()
    }

    /// The game waits while the player is away, in the menu or changes the buttons.
    /// Not before the first picture: Wine must not run out of time while it starts.
    private func freezeIfNeeded() {
        guard case .game(let engine) = place else { return }
        let freeze = (away || menu || editor != nil) && phase == .playing
        if freeze != frozen { frozen = freeze; engine.pause(freeze) }
    }

    // MARK: Numbers

    /// iOS does not tell the temperature, only how bad it is.
    private static var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return tr("прохладно", "cool")
        case .fair: return tr("тепло", "warm")
        case .serious: return tr("горячо", "hot")
        case .critical: return tr("перегрев", "overheated")
        @unknown default: return "—"
        }
    }

    private static var memory: String { String(format: "%.1f", Double(os_proc_available_memory()) / 1_073_741_824) }
}
