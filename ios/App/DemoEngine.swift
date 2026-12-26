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
        note.text = "Это не игра: движка в этой сборке нет"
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

    func stopMakingKey() { making?.cancel() }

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
    func log() -> String { "err:seh:dispatch_exception access violation at 0000000140001000" }
}
#endif
