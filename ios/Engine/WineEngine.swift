import AVFoundation
import Metal
import QuartzCore
import UIKit

/// Runs a Windows game inside the app: Wine and the translator of x86 code are parts of its own program.
/// iOS gives an app memory for translated code only once, so there is one game per opening of the app.
@MainActor
final class WineEngine: Engine {
    private struct Trouble: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private let picture = Picture()
    private let gamepads = Gamepads()
    private let places = Places.standard
    private(set) var used = false
    private var running = false
    private var sound: NSObjectProtocol?
    private var keyMaker: PhoneKeyMaker?
    /// The helper is busy with a request, and who waits for it.
    private var asked = false
    private var answer: ((Result<Void, Error>) -> Void)?

    var view: UIView { picture }
    var aspect: Double { Stage.now.aspect }
    var shown: Bool { frames > 0 || winios_surface_present_count() > 0 }
    var frames: UInt64 { madeira_shown_frame_count() }

    var end: GameEnd? {
        guard running, wine_process_is_running() == 0 else { return nil }
        var code: UInt32 = 0
        return GameEnd(code: wine_launched_exit_code(&code) == 1 ? code : nil)
    }

    func prepare() {
        // Wine and its server add to the same file later.
        let file = places.documents.appendingPathComponent("madeira-log.txt")
        let old = places.documents.appendingPathComponent("madeira-log.prev.txt")
        try? FileManager.default.removeItem(at: old)
        try? FileManager.default.moveItem(at: file, to: old)
        freopen(file.path, "a", stderr)

        try? FileManager.default.removeItem(at: Self.memoryFile)
        PairingStore.takeIn(from: places.documents)
        UntriedRepairs.switchOff()
        setenv("MTL_HUD_INSIGHTS_ENABLED", "0", 1)
        // iOS closes an app that draws while it is not on the screen: the game waits then.
        madeira_metal_gate_skip_system(1)
        madeira_metal_gate_install()
        winios_display_mode_changed(Int32(LaunchPlan.screen.width), Int32(LaunchPlan.screen.height))
        picture.connect()
        // A call or an alarm takes the sound away.
        sound = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            guard note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue else { return }
            try? AVAudioSession.sharedInstance().setActive(true)
            madeira_audio_resume_after_interruption()
        }
    }

    // MARK: Start

    func connection() async -> Connection {
        if StikJITHelper.ready { return .ready }
        guard PairingStore.hasKey else { return .noKey }
        // Without a VPN the address may belong to somebody in the network.
        guard LoopbackProbe.vpnInterfaceUp, await Self.apart({ Loopback.works() }) else { return .noVpn }
        return await Self.apart { LoopbackProbe.check(timeout: 0.4).reachable } ? .ready : .noAnswer
    }

    var makesKeys: Bool { PhoneKeyMaker.isPossible }

    func makeKey(_ tell: @escaping (KeyStep) -> Void) {
        stopMakingKey()
        keyMaker = PhoneKeyMaker(tell)
        keyMaker?.start()
    }

    func stopMakingKey() {
        keyMaker?.stop()
        keyMaker = nil
    }

    func start(_ plan: LaunchPlan, limit: Int) async throws {
        if !StikJITHelper.ready {
            do {
                try await allowCode()
            } catch {
                LogStore.shared.log("not allowed to run code: \(error.localizedDescription)", level: .error)
                throw Trouble(StartTrouble.advice(error.localizedDescription))
            }
        }
        setenv("MADEIRA_SESSION_HZ", String(picture.rate(limit)), 1)
        let places = places
        try await Self.apart { Result { try Self.takeMemory(plan) } }.get()
        used = true
        try await Self.apart {
            // The last sound of the app itself is over. The engine sets the sound of the phone up from the beginning.
            try? AVAudioSession.sharedInstance().setActive(false)
            return Result { try Self.startWindows(plan, places) }
        }.get()
        running = true
        setLimit(limit)
        picture.keepFast(true)
        // As soon as the engine has it open, nobody else needs to find it. Then iOS takes the room back by itself when the
        // game ends, in whatever way.
        Task {
            while !shown { try? await Task.sleep(for: .seconds(1)) }
            try? FileManager.default.removeItem(at: Self.memoryFile)
        }
    }

    /// The engine puts there what does not fit into the memory: up to 8 GB in a heavy game.
    private static let memoryFile = FileManager.default.temporaryDirectory.appendingPathComponent("madeira-swap.bin")

    /// iOS runs translated code only in an app that is being debugged. A small helper inside the app does that:
    /// it connects to this iPhone the way a computer would, with the key of `PairingKey`.
    private func allowCode() async throws {
        guard let key = PairingStore.read(), let script = StikJITHelper.scriptData else { throw Trouble("The helper is missing its files") }
        let port = await RemotePairingPort.resolve()
        StikJITHelper.jitFromBuiltIn = true
        var waiting: Timer?
        defer { waiting?.invalidate() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            answer = { [weak self] result in
                self?.answer = nil
                continuation.resume(with: result)
            }
            waiting = StikJITHelper.waitForDebugger { [weak self] in self?.answer?($0) }
            // The first time the helper gets its files from the internet, and a player may try again before it is done.
            // It would take a second request later and stop the game.
            guard !asked else { return }
            asked = true
            MadeiraBuiltInJIT.send(
                .enable(targetPID: getpid(), pairingData: key, scriptBase64: script.base64EncodedString(), rsdPort: port),
                // A good answer comes only after the helper has left, when the game runs already.
                completion: { [weak self] result in
                    self?.asked = false
                    switch result {
                    case .success(let reply): if !reply.success { self?.answer?(.failure(Trouble(reply.message))) }
                    case .failure(let error): self?.answer?(.failure(error))
                    }
                })
        }
    }

    func signs(of game: Game, after end: Run.End, lastTime: Bool) async -> Signs {
        fflush(stderr)
        let log = places.documents.appendingPathComponent(lastTime ? "madeira-log.prev.txt" : "madeira-log.txt")
        return await Self.apart {
            var signs = SelfRepair.signs(in: log, after: end, of: game.title)
            signs.add((try? Data(contentsOf: log, options: .mappedIfSafe)).flatMap(Fullness.read))
            return signs
        }
    }

    func work(lastTime: Bool) async -> [Work] {
        fflush(stderr)
        let log = places.documents.appendingPathComponent(lastTime ? "madeira-log.prev.txt" : "madeira-log.txt")
        return await Self.apart { (try? Data(contentsOf: log, options: .mappedIfSafe)).map(Work.read) ?? [] }
    }

    /// The whole app stands still while the helper prepares the memory.
    nonisolated private static func takeMemory(_ plan: LaunchPlan) throws {
        for (name, value) in plan.environment { setenv(name, value, 1) }
        LogStore.shared.log("settings of this start: \(plan.settings), for Unreal: \(plan.unreal)")
        try plan.settingsFile.write(to: MadeiraConfig.file, atomically: true, encoding: .utf8)
        // Too many messages to the system would slow the start down. The log file still has them.
        ws_log_quiet = 1

        // Some games can be only at one place in the memory. Room for them is kept before it is taken by code.
        let folder = Places.standard.games.appendingPathComponent(plan.game.folder)
        if let need = StikJITHelper.fixedBaseWindowMB(in: folder) { StikJITHelper.exeWindowAutoMB = need.mb }
        guard let pool = StikJITHelper.allocatePool(poolSize: plan.codeMemory << 20) else {
            LogStore.shared.log("no memory for code: \(StikJITHelper.poolFailure ?? "no reason")", level: .error)
            throw Trouble(tr("iOS не дала память для запуска. Закройте Containizer, откройте снова и попробуйте ещё раз.", "iOS did not give the memory for the start. Close Containizer, open it again and try once more."))
        }
        func hex(_ numbers: Int...) -> String { numbers.map { String($0, radix: 16) }.joined(separator: ":") }
        func export(_ name: String, _ value: String?) {
            if let value { setenv(name, value, 1) } else { unsetenv(name) }
        }
        export("WINE_IOS_JIT_RX", hex(Int(bitPattern: pool.rx)))
        export("WINE_IOS_JIT_RW", hex(Int(bitPattern: pool.rw)))
        export("WINE_IOS_JIT_SIZE", hex(pool.size))
        // The memory may be in several pieces.
        export("WINE_IOS_JIT_HOLE", StikJITHelper.poolHole.map { hex($0.off, $0.end) })
        export("WINE_IOS_JIT_HOLE2", StikJITHelper.poolHole2.map { hex($0.off, $0.end) })
        export("WINE_IOS_JIT_TAIL_REGION", StikJITHelper.poolLow.map { hex($0.rx, $0.size) })
        // A game is much faster without a debugger, and the VPN is not needed any more.
        StikJITHelper.detachDebugger()
    }

    nonisolated private static func startWindows(_ plan: LaunchPlan, _ places: Places) throws {
        let failed = Trouble(tr("Не запустилась Windows-часть. Закройте Containizer, откройте снова и попробуйте ещё раз.", "The Windows part did not start. Close Containizer, open it again and try once more."))
        let folder = places.windows.path
        // The engine takes its folder of Windows for a whole one as soon as the first files are there.
        // If the app was closed in the middle of that, everything is put there again.
        let whole = places.support.appendingPathComponent("windows-ready")
        if !FileManager.default.fileExists(atPath: whole.path) {
            try? FileManager.default.removeItem(at: places.windows.appendingPathComponent(".update-timestamp"))
        }
        madeira_seed_prefix_if_needed(folder)
        // Only now: the server of Wine reads the registry when it starts, and writes it itself after that.
        let registry = places.windows.appendingPathComponent("system.reg")
        if let described = (try? Data(contentsOf: registry)).flatMap(Monitor.describe) { try described.write(to: registry, options: .atomic) }
        try places.linkGames()
        try Data().write(to: whole)
        // The game starts without it too, only heavier.
        do {
            let files = try Unreal.write(plan.unreal, for: plan.game, places)
            if !files.isEmpty { LogStore.shared.log("settings for Unreal: \(files.map(\.path))") }
        } catch {
            LogStore.shared.log("no settings for Unreal: \(error)", level: .error)
        }
        if plan.game.report.engine == .unreal {
            let faster = Unreal.raiseFrames(for: plan.game, places)
            if !faster.isEmpty { LogStore.shared.log("the game's own limit of frames raised to 60: \(faster.map(\.path))") }
        }

        wine_exit_status_reset()
        guard wineserver_start(folder) == 0 else { throw failed }
        let started = Date()
        while wineserver_is_ready() == 0, wineserver_is_running() != 0, Date().timeIntervalSince(started) < 2 { usleep(10_000) }
        // Without its server Wine would wait forever.
        guard wineserver_is_running() != 0, wine_process_start(folder) == 0 else { throw failed }
    }

    /// Work that blocks its thread for long.
    nonisolated private static func apart<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
        }
    }

    // MARK: Game

    /// Where the pointer is, in pixels of Windows. Nil while the game turns its camera and has no pointer.
    private var pointer: (x: Int32, y: Int32)?

    private lazy var pace = InputPace(
        now: { ProcessInfo.processInfo.systemUptime },
        after: { seconds, work in
            // It stays on the main thread.
            nonisolated(unsafe) let work = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { work() }
        },
        send: { [weak self] input in MainActor.assumeIsolated { self?.pass(input) } })

    func send(_ input: Input) { if running { pace.take(input) } }

    private func pass(_ input: Input) {
        switch input {
        case .point(let x, let y):
            let place = Stage.now.pixel(x, y)
            pointer = place
            winios_post_touch_move(place.x, place.y)
        case .turn(let dx, let dy):
            pointer = nil
            winios_pointer(Int32(dx), Int32(dy), 0x1, 0)
        case .mouse(0, let down):
            if let pointer {
                if down { winios_post_touch_down(pointer.x, pointer.y) } else { winios_post_touch_up(pointer.x, pointer.y) }
            } else {
                winios_pointer(0, 0, down ? 0x2 : 0x4, 0)
            }
        case .mouse(1, let down): winios_pointer(0, 0, down ? 0x8 : 0x10, 0)
        case .mouse(_, let down): winios_pointer(0, 0, down ? 0x20 : 0x40, 0)
        case .wheel(let up): winios_pointer(0, 0, 0x800, UInt32(bitPattern: up ? 120 : -120))
        case .key(let key, let down): winios_post_key(Int32(key), down ? 1 : 0)
        }
    }

    func write(_ text: String) {
        Task {
            for stroke in Stroke.typing(text) {
                // Not faster than a hand could, for the same games. A long text waits until the game has read its start.
                while running, winios_try_post_text(stroke.letter, Int32(stroke.key), stroke.shift ? 1 : 0, 30) == 0 {
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
        }
    }

    func pause(_ on: Bool) {
        madeira_game_pause_set(on ? 1 : 0)
        madeira_audio_set_paused(on ? 1 : 0)
    }

    func setAway(_ away: Bool) {
        guard used else { return }
        if !away { try? AVAudioSession.sharedInstance().setActive(true) }
        madeira_audio_background(0, away ? 1 : 0, away ? 1 : 0)
        picture.keepFast(running && !away)
        gamepads.setAway(away)
        guard !away else { return }
        // Sometimes iOS says that the sound is back, but it is not.
        madeira_audio_check()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { madeira_audio_check() }
    }

    func setLimit(_ limit: Int) {
        let most = Picture.most, rate = picture.rate(limit)
        picture.setRate(rate)
        madeira_set_display_max_fps(Int32(most), Int32(rate))
        var pace = LaunchPlan.pace(limit)
        // 40 frames can be even only on a screen that shows 120.
        if pace == 4, most < 120 || madeira_dxmt_has_40_cap() == 0 { pace = 1 }
        madeira_set_vsync_locked(pace)
    }

    func log() -> String {
        fflush(stderr)
        guard let file = try? FileHandle(forReadingFrom: places.documents.appendingPathComponent("madeira-log.txt")),
              let size = try? file.seekToEnd() else { return "" }
        try? file.seek(toOffset: size - min(size, 100_000))
        return String(decoding: (try? file.readToEnd()) ?? Data(), as: UTF8.self)
    }
}

private extension Stage {
    /// The part of the height that iPhone keeps for its line at the bottom.
    @MainActor static var edgeNow = 0.0

    @MainActor static var now: Stage {
        var left: Int32 = 0, top: Int32 = 0, width: Int32 = 0, height: Int32 = 0
        winios_screen_size(&width, &height)
        var stage = Stage(screen: CGSize(width: Int(width), height: Int(height)), edge: edgeNow)
        // In a tiny window games only try out Direct3D.
        if winios_game_client_rect(&left, &top, &width, &height) != 0, width >= 160, height >= 120 {
            stage.window = CGRect(x: Int(left), y: Int(top), width: Int(width), height: Int(height))
        }
        return stage
    }
}

/// The picture of the game in the middle of a black screen, as large as fits.
private final class Picture: UIView {
    private final class Surface: UIView {
        override class var layerClass: AnyClass { CAMetalLayer.self }
        var metal: CAMetalLayer { layer as! CAMetalLayer }
    }

    /// The screen of Windows: small windows of a game, like a question, are drawn here too.
    private let stage = UIView()
    private let surface = Surface()
    /// The last known window of the game. Its picture stays as it is while a question lies over it.
    private var shape: CGRect?
    private var link: CADisplayLink?
    private var change: NSObjectProtocol?

    static var most: Int { UIScreen.main.maximumFramesPerSecond }

    init() {
        super.init(frame: .zero)
        backgroundColor = .black
        // Fingers belong to the controls over the picture.
        isUserInteractionEnabled = false
        stage.clipsToBounds = true
        addSubview(stage)
        stage.addSubview(surface)
    }

    required init?(coder: NSCoder) { nil }

    /// The engine draws into the same layer for the whole life of the app.
    func connect() {
        let layer = surface.metal
        surface.contentScaleFactor = UIScreen.main.scale
        layer.device = MTLCreateSystemDefaultDevice()
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        // The engine cannot work with an empty layer. Later it changes the size by itself.
        layer.drawableSize = CGSize(width: LaunchPlan.screen.width, height: LaunchPlan.screen.height)
        // iOS drops frames of a slow game if it paces them itself. The switch exists, but only macOS documents it.
        if layer.responds(to: NSSelectorFromString("setDisplaySyncEnabled:")) { layer.setValue(false, forKey: "displaySyncEnabled") }
        madeira_display_set_layer(layer)
        winios_compositor_set_host(Unmanaged.passUnretained(stage).toOpaque(), 1)
        change = NotificationCenter.default.addObserver(forName: .init("MadeiraDisplayModeChanged"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setNeedsLayout() }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let screen = Stage.now.screen
        let width = min(bounds.width, bounds.height * screen.width / screen.height), height = width * screen.height / screen.width
        stage.frame = CGRect(x: (bounds.width - width) / 2, y: (bounds.height - height) / 2, width: width, height: height)
        // The stage can end above the edge of the phone, and then less of it is lost.
        let bottom = (window?.safeAreaInsets.bottom ?? 0) - (bounds.height - stage.frame.maxY)
        Stage.edgeNow = height > 0 ? max(0, min(bottom / height, 0.2)) : 0
        let part = Stage(screen: screen, window: shape, edge: Stage.edgeNow).picture
        surface.frame = CGRect(x: part.minX * width, y: part.minY * height, width: part.width * width, height: part.height * height)
        winios_place_inner_layers()
        winios_compositor_set_host(Unmanaged.passUnretained(stage).toOpaque(), 1)
    }

    // MARK: How often the screen changes

    func rate(_ limit: Int) -> Int { limit == 30 || limit == 60 ? min(60, Self.most) : Self.most }

    /// iOS slows the screen down unless something asks for speed all the time.
    func keepFast(_ on: Bool) { link?.isPaused = !on }

    func setRate(_ rate: Int) {
        if link == nil {
            link = CADisplayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }
        let most = Float(rate)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, most), maximum: most, preferred: most)
    }

    @objc private func tick() {
        guard let now = Stage.now.window, now.size != shape?.size else { return }
        shape = now
        setNeedsLayout()
    }
}
