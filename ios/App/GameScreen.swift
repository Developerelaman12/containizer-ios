import SwiftUI

/// A game, the buttons over it and everything that the player is told about it.
struct GameScreen: View {
    let session: Session
    let art: Art
    /// Where the game lies on the shelf.
    let cover: CGRect?
    /// Stars are behind the app.
    let night: Bool
    let close: () -> Void
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            Color.black
            Hosted(view: session.view)
            if session.phase == .playing { ControlsLayer(session: session).opacity(session.menu ? 0 : 1).allowsHitTesting(!session.menu) }
            if !session.numbers.isEmpty {
                Text(session.numbers).font(.face(.bold, 12)).foregroundStyle(.white).shadow(color: .black, radius: 2)
                    .padding(6).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)
            }
            if coming, let game = session.game {
                ZStack {
                    if !night { Haze() }
                    Coming(game: game, art: art, from: cover, sleeps: slow)
                }
                .transition(.opacity)
            }
            over
            if session.menu { GameMenu(session: session, exit: { if session.isYard { close() } else { session.quit() } }) }
        }
        .animation(.easeOut(duration: 0.3), value: coming)
        .ignoresSafeArea()
        .defersSystemGestures(on: .all)
        .overlay(alignment: .bottom) {
            if let message = session.message {
                Text(message).font(.strong).foregroundStyle(.white).padding(14).background(Color.panel, in: Capsule.round).padding()
                    .onTapGesture { session.message = nil }
            }
        }
        .task(id: session.attempt) { if await session.run() { close() } }
        .onChange(of: phase, initial: true) { session.away = phase != .active }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var coming: Bool {
        switch session.phase {
        case .checking, .starting: return true
        default: return false
        }
    }

    private var slow: Bool {
        if case .starting(true) = session.phase { return true }
        return false
    }

    @ViewBuilder private var over: some View {
        switch session.phase {
        case .checking, .playing: EmptyView()
        case .steps(let state): if case .game(let engine) = session.place { StartSteps(state: state, engine: engine, close: close) }
        case .starting(let slow):
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    ProgressView().tint(night ? Color.white : .ink)
                    Text(slow ? tr("Всё ещё запускаю… Первый раз бывает долгим.", "Still starting… The first time can take long.") : tr("Запускаю…", "Starting…")).font(.strong)
                }
                if slow { Button(tr("Закрыть приложение", "Close the app")) { session.quit() }.buttonStyle(Pill(filled: false, tint: night ? Color.white : Color.ink)) }
            }
            .foregroundStyle(night ? Color.white : .ink)
            .padding(.bottom, 40).frame(maxHeight: .infinity, alignment: .bottom)
        case .reopen: Reopen(session: session, close: close)
        case .failed(let failure):
            FailureView(failure: failure, isCured: session.isCured, details: session.details,
                        report: { [details = session.details, title = session.game?.title ?? ""] in await ReportSender.send(game: title, failure: failure, details: details, lastTime: false) }, retry: { session.retry() }, close: close)
                .environment(\.night, night)
        }
    }
}

/// The game that is started grows from its place on the shelf and waits in the middle of the screen.
private struct Coming: View {
    private static let size: CGFloat = 170

    let game: Game
    let art: Art
    let from: CGRect?
    /// The start takes long.
    let sleeps: Bool
    @State private var here = false

    var body: some View {
        GeometryReader { geometry in
            let middle = CGPoint(x: geometry.size.width / 2, y: geometry.size.height * 0.4)
            Tile(game: game, art: art, size: Self.size)
                .shadow(color: game.paint.field.opacity(here ? 0.7 : 0), radius: 40)
                .scaleEffect(here ? 1 : (from?.width ?? 86) / Self.size)
                .position(here ? middle : from.map { CGPoint(x: $0.midX, y: $0.midY) } ?? middle)
            // Vivo waits beside it.
            Vivo(sleeps ? .sleep : .play, size: 150).opacity(here ? 1 : 0)
                .position(x: middle.x + 172, y: middle.y + 12)
        }
        .onAppear { withAnimation(.spring(duration: 0.8, bounce: 0.15)) { here = true } }
        .accessibilityHidden(true)
    }
}

/// A view that outlives the screens where it is shown.
private struct Hosted: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ view: UIView, context: Context) {}
}

/// What the player must switch before the engine may start. The game continues by itself.
private struct StartSteps: View {
    let state: Connection
    let engine: any Engine
    let close: () -> Void
    @State private var choosing = false
    @State private var making = false
    @State private var badKey = false

    var body: some View {
        Group {
            if making { KeyScreen(engine: engine, close: { making = false }) } else { steps }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
        .keyImporter(isPresented: $choosing) { badKey = !$0 }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Осталось включить", "Almost there")).font(.title).foregroundStyle(Color.brand)
            step(1, tr("Ключ для запуска", "Key for starting games"), done: state != .noKey, badKey ? tr("Это не ключ для iPhone.", "This is not a key for an iPhone.") : PairingKey.advice(phoneMakesIt: engine.makesKeys)) {
                KeyButtons(makes: engine.makesKeys, make: { making = true }, choose: { choosing = true })
            }
            step(2, "VPN", done: state == .noAnswer) { VpnStep() }
            step(3, tr("Мобильный интернет", "Mobile data"), done: false, tr("Выключите его на минуту. Игра запустится сама, и его можно будет включить обратно. С Wi-Fi выключать не нужно, только вверху экрана должен быть его значок. Если вместо него там LTE или 5G, выключите в настройках сотовой связи «Помощь Wi-Fi».", "Turn it off for a minute. The game starts by itself, and then you can turn it back on. With Wi-Fi you can leave it on, as long as the Wi-Fi icon is at the top of the screen. If it says LTE or 5G instead, turn off “Wi-Fi Assist” in the cellular settings.")) { EmptyView() }
            Button(tr("Назад", "Back"), action: close).buttonStyle(Pill(filled: false, tint: .white)).padding(.top, 4)
        }
        .frame(width: 560, alignment: .leading)
    }

    /// Only the first step that is not done explains itself.
    private func step(_ number: Int, _ title: String, done: Bool, _ text: String = "", @ViewBuilder action: () -> some View) -> some View {
        let now = number == (state == .noKey ? 1 : state == .noVpn ? 2 : 3)
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle\(now ? ".fill" : "")")
                .font(.system(size: 26)).foregroundStyle(done || now ? Color.brand : .white.opacity(0.5))
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.heading).opacity(done || now ? 1 : 0.5).frame(minHeight: 28)
                if now {
                    if !text.isEmpty { Text(text).font(.text) }
                    action()
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Reopen: View {
    let session: Session
    let close: () -> Void
    private var title: String { session.game?.title ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Откройте приложение ещё раз", "Open the app once more")).font(.title).foregroundStyle(Color.brand)
            Text(tr("iOS разрешает приложению запустить только одну игру. Закройте Containizer и откройте снова: «\(title)» запустится сама.",
                    "iOS lets an app start only one game. Close Containizer and open it again: “\(title)” starts by itself.")).font(.text)
            HStack(spacing: 12) {
                Button(tr("Закрыть приложение", "Close the app")) { session.planReopening(); session.quit() }.buttonStyle(Pill(filled: false, tint: .brand))
                Button(tr("Назад", "Back"), action: close).buttonStyle(Pill(filled: false, tint: .white))
            }
        }
        .frame(width: 560, alignment: .leading).foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
    }
}

/// Tells in plain words why the game has ended and what to try. The technical text is one touch away.
struct FailureView: View {
    let failure: Failure
    var isCured = false
    let details: String
    /// Sends a report about this end; the number of the report comes back.
    var report: (() async -> Int?)?
    let retry: () -> Void
    let close: () -> Void
    @State private var open = false
    @Environment(\.night) private var night

    var body: some View {
        Centered {
            HStack(alignment: .center, spacing: 20) {
                Vivo(.tears, size: 170)
                VStack(alignment: .leading, spacing: 12) {
                    Text(failure.title).font(.title)
                    Text(isCured ? Failure.cured : failure.advice).font(.text)
                    HStack(spacing: 8) {
                        Button(tr("Попробовать снова", "Try again"), action: retry).buttonStyle(Pill())
                        Button(tr("Закрыть", "Close"), action: close).buttonStyle(Chip())
                        if !details.isEmpty { Button(tr("Подробности", "Details")) { open.toggle() }.buttonStyle(Chip()) }
                    }
                    .padding(.top, 8)
                    if let report { ReportButton(send: report) }
                    if open { Text(details).font(.system(size: 11, design: .monospaced)).opacity(0.7).textSelection(.enabled) }
                }
                .frame(width: 500, alignment: .leading)
            }
            .foregroundStyle(.line)
        }
        .background { if night { Color.ink.ignoresSafeArea() } else { Haze() } }
    }
}

/// In the middle of the screen, or scrolled if there is too much of it.
private struct Centered<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content.padding(.vertical, 16).frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }
}

/// What the player can do without leaving the game. The game waits while it is open.
private struct GameMenu: View {
    let session: Session
    let exit: () -> Void
    @State private var writing = false

    var body: some View {
        if writing { Writer(session: session, close: { writing = false }) } else { list }
    }

    private var list: some View {
        let choice = session.choice
        return Centered {
            VStack(spacing: 6) {
                Button(tr("Продолжить", "Continue"), action: session.closeMenu).buttonStyle(Key(chosen: true))
                HStack(spacing: 6) {
                    Button(tr("Настроить кнопки", "Edit buttons"), action: session.edit).buttonStyle(Key())
                    if !session.isYard { Button(tr("Ввести текст", "Enter text")) { writing = true }.buttonStyle(Key()) }
                }
                if !session.isYard {
                    note(tr("Кадров в секунду: меньше – холоднее", "Frames per second: fewer keep the phone cooler"))
                    HStack(spacing: 6) {
                        ForEach([0, 30, 40, 60], id: \.self) { limit in
                            Button(limit == 0 ? tr("Без предела", "No limit") : "\(limit)") { session.change(GameSettings(limit: limit, numbers: choice.numbers)) }
                                .buttonStyle(Key(chosen: limit == choice.limit))
                        }
                    }
                    Button(choice.numbers ? tr("Не показывать кадры и нагрев", "Hide frames and heat") : tr("Показывать кадры и нагрев", "Show frames and heat")) {
                        session.change(GameSettings(limit: choice.limit, numbers: !choice.numbers))
                    }
                    .buttonStyle(Key())
                }
                Button(tr("Выйти", "Exit"), action: exit).buttonStyle(Key())
                if !session.isYard { note(tr("Приложение закроется вместе с игрой. Всё, что не сохранено в игре, пропадёт.", "The app closes together with the game. Everything that is not saved in the game is lost.")) }
            }
            .frame(width: 360)
        }
        .background(Color.ink.opacity(0.8))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.face(.regular, 13)).foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }
}

/// Text for the game, a name of a hero for example. It is written here first, because the keyboard of the iPhone hides half of the game.
private struct Writer: View {
    let session: Session
    let close: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Текст попадёт туда, где в игре стоит курсор", "The text goes where the cursor is in the game")).font(.strong)
            HStack(spacing: 6) {
                TextField(tr("Текст для игры", "Text for the game"), text: $text, prompt: Text(tr("Например, имя", "A name, for example")).foregroundStyle(Color.white.opacity(0.5)))
                    .font(.strong).tint(.brand).autocorrectionDisabled().submitLabel(.done).focused($focused)
                    .onSubmit { session.write(text) }
                    .padding(.horizontal, 14).frame(minHeight: 48)
                    .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                Button(tr("Ввести", "Enter")) { session.write(text) }.buttonStyle(Key(chosen: true)).frame(width: 90)
                Button(tr("Ввести и Enter", "Enter + ⏎")) { session.write(text + "\n") }.buttonStyle(Key()).frame(width: 140)
                Button(tr("Назад", "Back"), action: close).buttonStyle(Key()).frame(width: 90)
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 60).padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ink.opacity(0.8))
        .onAppear { focused = true }
    }
}
