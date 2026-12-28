#if !ENGINE
import UIKit

/// Stands in for the engine in the simulator, where Windows games cannot run, so that every screen can be seen.
/// Goes through all the steps of a real start, then shows the yard as a game. Its Esc ends the game with an error.
/// Every step lasts 5 seconds, or as many as STEP says. With KEY=0 it is an iPhone that cannot make the key.
@MainActor
final class DemoEngine: Engine {
    private let yard = Yard()
    private let note = UILabel(frame: CGRect(x: 0, y: 60, width: 0, height: 24))
    private let step = Int(ProcessInfo.processInfo.environment["STEP"] ?? "") ?? 5
    let makesKeys = ProcessInfo.processInfo.environment["KEY"] != "0"
    private var hasKey = false
    private var making: Task<Void, Never>?
    private var asked = 0
    private var started: Date?
    private(set) var used = false
    private(set) var end: GameEnd?

    init() {
        note.text = tr("Это не игра: движка в этой сборке нет", "This is not a game: this build has no engine")
        note.font = UIFont.face(.semibold, 14)
        note.textColor = .white
        note.textAlignment = .center
        note.autoresizingMask = .flexibleWidth
        yard.addSubview(note)
        yard.isHidden = true
    }

    var view: UIView { yard }
    var aspect: Double { 16.0 / 9 }
    var shown: Bool { started != nil }
    var frames: UInt64 { started.map { UInt64(max(0, Date().timeIntervalSince($0)) * 60) } ?? 0 }

    func prepare() {}

    /// Asked once a second.
    func connection() async -> Connection {
        if makesKeys && !hasKey && step > 0 { return .noKey }
        asked += 1
        return asked <= step ? .noKey : asked <= step * 2 ? .noVpn : asked <= step * 3 ? .noAnswer : .ready
    }

    func makeKey(_ tell: @escaping (KeyStep) -> Void) {
        tell(.waiting)
        making = Task {
            try? await Task.sleep(for: .seconds(step))
            if !Task.isCancelled { tell(.code("204816")) }
            try? await Task.sleep(for: .seconds(step))
            guard !Task.isCancelled else { return }
            (hasKey, asked) = (true, step)
            tell(.made)
        }
    }

    func stopMakingKey() {
        making?.cancel()
        // The other steps wait until the player has seen that the key is there.
        if hasKey { asked = step }
    }

    func start(_ plan: LaunchPlan, limit: Int) async throws {
        used = true
        Task {
            try? await Task.sleep(for: .seconds(step))
            yard.isHidden = false
            started = Date()
        }
    }

    func send(_ input: Input) {
        if input == .key(Keys.escape, down: true) { end = GameEnd(code: 0xC000_0005) }
        yard.take(input)
    }

    func write(_ text: String) { note.text = text }
    func pause(_ on: Bool) {}
    func setAway(_ away: Bool) {}
    func setLimit(_ limit: Int) {}
    func signs(of game: Game, after end: Run.End, lastTime: Bool) async -> Signs {
        Signs(repairs: [Repair(id: "demo", lines: ["env.DEMO": "1"])], seen: ["demo"])
    }
    func work(lastTime: Bool) async -> [Work] { [] }
    func log() -> String { "err:seh:dispatch_exception access violation at 0000000140001000" }
}

/// Plays Apple and an app that has DAYS left. Any name and password are good, and so is the code 123456.
@MainActor
final class DemoSigner: Signer {
    private(set) var permissions: [Data] = []

    init() {
        if let days = Double(ProcessInfo.processInfo.environment["DAYS"] ?? "") { permissions = [Self.permission(days, id: "in the app")] }
    }

    private static func permission(_ days: Double, id: String) -> Data {
        let list: [String: Any] = [
            "UUID": id, "CreationDate": Date(timeIntervalSinceNow: (days - 7) * 86_400), "ExpirationDate": Date(timeIntervalSinceNow: days * 86_400),
            "Entitlements": ["application-identifier": "TEAM.app.containizer"],
        ]
        return (try? PropertyListSerialization.data(fromPropertyList: list, format: .xml, options: 0)) ?? Data()
    }

    func signIn(_ appleId: String, _ password: String, team: String, ask: @escaping @MainActor (AppleQuestion) async -> AppleAnswer) async throws -> Data {
        try? await Task.sleep(for: .seconds(2))
        var wrong: String?
        while true {
            let answer = await ask(AppleQuestion(way: .device, numbers: [.init(id: 1, text: "+996 ••• ••• •12")], wrong: wrong))
            guard let code = answer.code else { throw AppleTrouble.stopped }
            if code == "123456" { return Data(#"{"apple_id":"\#(appleId)","team":"\#(team)","token":{"expiry":1}}"#.utf8) }
            wrong = "Wrong code"
        }
    }

    func renew(_ permission: Data, with account: Data) async throws -> Data {
        try? await Task.sleep(for: .seconds(2))
        return Self.permission(7, id: "new")
    }

    func install(_ permission: Data) async throws { try? await Task.sleep(for: .seconds(1)) }
}
#endif
