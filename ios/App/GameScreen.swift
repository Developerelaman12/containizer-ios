import SwiftUI

/// A game, the buttons over it and everything that the player is told about it.
struct GameScreen: View {
    let session: Session
    let art: Art
    /// Where the game lies on the shelf.
    let cover: CGRect?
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
            if coming, let game = session.game { Coming(game: game, art: art, from: cover).transition(.opacity) }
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

    @ViewBuilder private var over: some View {
        switch session.phase {
        case .checking, .playing: EmptyView()
        case .steps(let state): if case .game(let engine) = session.place { StartSteps(state: state, engine: engine, close: close) }
        case .starting(let slow):
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text(slow ? "Всё ещё запускаю… Первый раз бывает долгим." : "Запускаю…").font(.strong)
                }
                if slow { Button("Закрыть приложение") { session.quit() }.buttonStyle(Pill(filled: false, tint: .white)) }
            }
            .foregroundStyle(.white)
            .padding(.bottom, 40).frame(maxHeight: .infinity, alignment: .bottom)
        case .reopen: Reopen(session: session, close: close)
        case .failed(let failure):
            FailureView(failure: failure, isCured: session.isCured, details: session.details, retry: { session.retry() }, close: close)
        }
    }
}

/// The game that is started grows from its place on the shelf and waits in the middle of the screen.
private struct Coming: View {
    private static let size: CGFloat = 170

    let game: Game
    let art: Art
    let from: CGRect?
    @State private var here = false

    var body: some View {
        GeometryReader { geometry in
            let middle = CGPoint(x: geometry.size.width / 2, y: geometry.size.height * 0.4)
            Tile(game: game, art: art, size: Self.size)
                .shadow(color: game.paint.field.opacity(here ? 0.7 : 0), radius: 40)
                .scaleEffect(here ? 1 : (from?.width ?? 86) / Self.size)
                .position(here ? middle : from.map { CGPoint(x: $0.midX, y: $0.midY) } ?? middle)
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
            Text("Осталось включить").font(.title).foregroundStyle(Color.brand)
            step(1, "Ключ для запуска", done: state != .noKey, badKey ? "Это не ключ для iPhone." : PairingKey.advice(phoneMakesIt: engine.makesKeys)) {
                KeyButtons(makes: engine.makesKeys, make: { making = true }, choose: { choosing = true })
            }
            step(2, "VPN", done: state == .noAnswer) { VpnStep() }
            step(3, "Мобильный интернет", done: false, "Выключите его на минуту. Игра запустится сама, и его можно будет включить обратно. С Wi-Fi выключать не нужно, только вверху экрана должен быть его значок. Если вместо него там LTE или 5G, выключите в настройках сотовой связи «Помощь Wi-Fi».") { EmptyView() }
            Button("Назад", action: close).buttonStyle(Pill(filled: false, tint: .white)).padding(.top, 4)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Откройте приложение ещё раз").font(.title).foregroundStyle(Color.brand)
            Text("iOS разрешает приложению запустить только одну игру. Закройте Containizer и откройте снова: «\(session.game?.title ?? "")» запустится сама.").font(.text)
            HStack(spacing: 12) {
                Button("Закрыть приложение") { session.planReopening(); session.quit() }.buttonStyle(Pill(filled: false, tint: .brand))
                Button("Назад", action: close).buttonStyle(Pill(filled: false, tint: .white))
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
    let retry: () -> Void
    let close: () -> Void
    @State private var open = false

    var body: some View {
        Centered {
            VStack(alignment: .leading, spacing: 12) {
                Text(failure.title).font(.title)
                Text(isCured ? Failure.cured : failure.advice).font(.text)
                HStack(spacing: 8) {
                    Button("Попробовать снова", action: retry).buttonStyle(Key(chosen: true))
                    Button("Закрыть", action: close).buttonStyle(Key())
                    if !details.isEmpty { Button("Подробности") { open.toggle() }.buttonStyle(Key()) }
                }
                .padding(.top, 8)
                if open { Text(details).font(.system(size: 11, design: .monospaced)).opacity(0.7).textSelection(.enabled) }
            }
            .foregroundStyle(.white).frame(width: 520, alignment: .leading)
        }
        .background(Color.ink.ignoresSafeArea())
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
                Button("Продолжить", action: session.closeMenu).buttonStyle(Key(chosen: true))
                HStack(spacing: 6) {
                    Button("Настроить кнопки", action: session.edit).buttonStyle(Key())
                    if !session.isYard { Button("Ввести текст") { writing = true }.buttonStyle(Key()) }
                }
                if !session.isYard {
                    note("Кадров в секунду: меньше – холоднее")
                    HStack(spacing: 6) {
                        ForEach([0, 30, 40, 60], id: \.self) { limit in
                            Button(limit == 0 ? "Без предела" : "\(limit)") { session.change(GameSettings(limit: limit, numbers: choice.numbers)) }
                                .buttonStyle(Key(chosen: limit == choice.limit))
                        }
                    }
                    Button(choice.numbers ? "Не показывать кадры и нагрев" : "Показывать кадры и нагрев") {
                        session.change(GameSettings(limit: choice.limit, numbers: !choice.numbers))
                    }
                    .buttonStyle(Key())
                }
                Button("Выйти", action: exit).buttonStyle(Key())
                if !session.isYard { note("Приложение закроется вместе с игрой. Всё, что не сохранено в игре, пропадёт.") }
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
            Text("Текст попадёт туда, где в игре стоит курсор").font(.strong)
            HStack(spacing: 6) {
                TextField("Текст для игры", text: $text, prompt: Text("Например, имя").foregroundStyle(Color.white.opacity(0.5)))
                    .font(.strong).tint(.brand).autocorrectionDisabled().submitLabel(.done).focused($focused)
                    .onSubmit { session.write(text) }
                    .padding(.horizontal, 14).frame(minHeight: 48)
                    .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                Button("Ввести") { session.write(text) }.buttonStyle(Key(chosen: true)).frame(width: 90)
                Button("Ввести и Enter") { session.write(text + "\n") }.buttonStyle(Key()).frame(width: 140)
                Button("Назад", action: close).buttonStyle(Key()).frame(width: 90)
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 60).padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ink.opacity(0.8))
        .onAppear { focused = true }
    }
}
