import UIKit

/// What the iPhone still needs before a game can start.
enum Connection: Equatable {
    case noKey
    case noVpn
    /// The VPN is on, but the iPhone does not reach itself: mobile data gets in the way.
    case noAnswer
    case ready
}

/// How the iPhone makes the key by itself.
enum KeyStep: Equatable {
    /// The player must go to the settings.
    case waiting
    /// What to type there.
    case code(String)
    case made
    /// The text is for the player.
    case failed(String)
}

struct GameEnd: Equatable {
    /// Nil if it is not known.
    var code: UInt32?
}

/// What runs Windows games. The rest of the app knows nothing else about it.
@MainActor
protocol Engine: AnyObject {
    /// The picture of the game. There is one for the whole life of the app.
    var view: UIView { get }
    /// Width of the picture divided by its height.
    var aspect: Double { get }
    /// A game was started already, and iOS does not allow another one.
    var used: Bool { get }
    /// Something of the game is on the screen: its picture or a usual window, like a question or its settings.
    var shown: Bool { get }
    /// Pictures shown since the start.
    var frames: UInt64 { get }
    /// Nil while the game runs.
    var end: GameEnd? { get }

    /// Once, when the app opens.
    func prepare()
    func connection() async -> Connection
    /// Whether this iPhone can make the key without a computer.
    var makesKeys: Bool { get }
    /// Tells every step, `made` or `failed` is the last one.
    func makeKey(_ tell: @escaping (KeyStep) -> Void)
    func stopMakingKey()
    /// Returns when the game is running. The text of an error is for the player.
    func start(_ plan: LaunchPlan, limit: Int) async throws
    func send(_ input: Input)
    /// The text goes to the place in the game where the cursor is.
    func write(_ text: String)
    func pause(_ on: Bool)
    /// The app is not on the screen: nothing may be drawn or heard.
    func setAway(_ away: Bool)
    /// The most frames per second, 0 for no limit.
    func setLimit(_ limit: Int)
    /// The end of the technical log.
    func log() -> String
    /// What the whole log tells about a game that has ended so; `lastTime` is before the app was opened.
    func signs(of game: Game, after end: Run.End, lastTime: Bool) async -> Signs
    /// How hard the video chip worked, from the same log.
    func work(lastTime: Bool) async -> [Work]
}

extension Engine {
    /// A game learns from how it went. True if its next start will be another one.
    func care(for game: Game, after run: Run, _ plan: LaunchPlan, lastTime: Bool = false, _ places: Places) async -> Bool {
        let sharpness = Sharpness.keep(places)
        if game.report.engine == .unreal, var known = sharpness.read(game) {
            known.learn(await work(lastTime: lastTime))
            try? sharpness.write(known, game)
        }
        let store = Care.keep(places)
        var care = store.read(game) ?? Care()
        guard run.isBad || care.trial != nil else { return false }
        care.learn(run, await signs(of: game, after: run.end, lastTime: lastTime), plan)
        try? store.write(care, game)
        return care.trial != nil
    }
}

@MainActor
enum EngineChoice {
    #if ENGINE
    static let engine: any Engine = WineEngine()
    static let signer: any Signer = PhoneSigner()
    #else
    static let engine: any Engine = DemoEngine()
    static let signer: any Signer = DemoSigner()
    #endif
}
