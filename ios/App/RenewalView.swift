import Observation
import SwiftUI

/// On the page of the phone: until when the app opens, and what to do about it.
struct RenewalView: View {
    let renewal: Renewal
    let signIn: () -> Void

    var body: some View {
        // An app from a paid account does not run out so soon.
        if let note = renewal.note {
            VStack(alignment: .leading, spacing: 10) {
                Text("Срок работы").font(.heading).foregroundStyle(Color.brand).padding(.top, 10)
                Text(state(note)).font(.text)
                if let trouble = renewal.trouble, trouble != .stopped { Text(trouble.advice).font(.strong) }
                if renewal.asking || renewal.handing {
                    HStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text(renewal.asking ? "Прошу у Apple новый срок…" : "Передаю новый срок iPhone…").font(.strong)
                    }
                    .frame(minHeight: 50)
                } else {
                    HStack(spacing: 12) {
                        if renewal.appleId == nil || renewal.trouble == .signInAgain {
                            Button("Войти в Apple ID", action: signIn).buttonStyle(Pill(tint: .brand))
                        } else {
                            Button("Продлить сейчас", action: renewal.renewNow).buttonStyle(Pill(filled: false, tint: .white))
                        }
                        if renewal.appleId != nil { Button("Выйти", action: renewal.signOut).buttonStyle(Pill(filled: false, tint: .white)) }
                    }
                    .environment(\.night, true)
                }
            }
        }
    }

    private func state(_ note: RenewalNote) -> String {
        let day = note.until.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ru_RU")))
        let until = note.until > Date() ? "Containizer откроется до \(day). " : ""
        guard let appleId = renewal.appleId else {
            return until + "Потом iPhone его не пустит. Войдите один раз в Apple ID, с которым его устанавливали, и дальше он будет продлевать себя сам."
        }
        if renewal.waits { return until + "Новый срок уже получен. Он начнёт действовать, когда вы включите VPN: здесь или перед следующей игрой." }
        return until + "Дальше он продлевает себя сам, когда вы его открываете. Apple ID: \(Self.hidden(appleId))."
    }

    /// Somebody may look over the shoulder.
    private static func hidden(_ name: String) -> String {
        guard let at = name.firstIndex(of: "@"), at > name.startIndex else { return name.prefix(2) + "•••" }
        return "\(name.prefix(1))•••\(name[at...])"
    }
}

/// Signs in to Apple. The fields lie at the very top: the keyboard with its line of suggestions leaves only a third of the screen.
struct SignInScreen: View {
    let renewal: Renewal
    let close: () -> Void
    @State private var talk = AppleTalk()
    @State private var name = ""
    @State private var password = ""
    @State private var code = ""
    @FocusState private var field: Field?

    private enum Field { case name, password, code }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    switch talk.step {
                    case .name: names
                    case .code(let question): codeField(question)
                    case .waiting:
                        ProgressView().tint(.white)
                        Text("Спрашиваю Apple…").font(.strong)
                    }
                    Spacer(minLength: 0)
                    Button("Назад") { talk.stop(); close() }.buttonStyle(Pill(filled: false, tint: .white))
                }
                .frame(minHeight: 50)
                switch talk.step {
                case .name:
                    if let trouble = talk.trouble, trouble != .stopped { Text(trouble.advice).font(.strong) }
                    Text("Нужен тот Apple ID, с которым ставили Containizer. Пароль нужен только для входа в Apple: программа его не сохраняет и никому не передаёт.").font(.text)
                case .code(let question): ways(question)
                case .waiting: EmptyView()
                }
            }
            .frame(width: 680, alignment: .leading).padding(.vertical, 6)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.white).environment(\.night, true)
        // No keyboard before a touch: it would hide what is written below.
        .onDisappear { talk.stop() }
    }

    @ViewBuilder private var names: some View {
        TextField("Apple ID", text: $name, prompt: hint("Почта или номер"))
            .textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            .submitLabel(.next).focused($field, equals: .name).onSubmit { field = .password }.modifier(Entry())
        SecureField("Пароль", text: $password, prompt: hint("Пароль"))
            .textContentType(.password).submitLabel(.go).focused($field, equals: .password).onSubmit(enter).modifier(Entry())
        Button("Войти", action: enter).buttonStyle(Pill(tint: .brand)).disabled(name.isEmpty || password.isEmpty)
    }

    @ViewBuilder private func codeField(_ question: AppleQuestion) -> some View {
        if question.way != .choose {
            TextField("Код", text: $code, prompt: hint("Код от Apple")).keyboardType(.numberPad).textContentType(.oneTimeCode)
                .focused($field, equals: .code).modifier(Entry()).frame(width: 220)
                .onAppear { code = "" }
            Button("Готово") { talk.reply(AppleAnswer(code: code)) }.buttonStyle(Pill(tint: .brand)).disabled(code.count < 6)
        }
    }

    @ViewBuilder private func ways(_ question: AppleQuestion) -> some View {
        Text(explanation(question)).font(.text)
        HStack(spacing: 8) {
            ForEach(question.numbers, id: \.id) { number in
                Button("SMS на \(number.text)") { talk.reply(AppleAnswer(sms: number.id)) }.buttonStyle(Pill(filled: false, tint: .white))
            }
            if question.way != .device { Button("На мои устройства") { talk.reply(AppleAnswer(devices: true)) }.buttonStyle(Pill(filled: false, tint: .white)) }
        }
    }

    private func explanation(_ question: AppleQuestion) -> String {
        let wrong = question.wrong == nil || question.way == .choose ? "" : "Код не подошёл. "
        switch question.way {
        case .device: return wrong + "Apple показала код на этом iPhone или на других ваших устройствах. Нажмите там «Разрешить» и введите код сюда."
        case .sms: return wrong + "Код пришёл в SMS."
        case .choose: return "Этот способ не сработал. Выберите, куда прислать код."
        }
    }

    private func hint(_ text: String) -> Text { Text(text).foregroundStyle(Color.white.opacity(0.5)) }

    private func enter() {
        guard !name.isEmpty, !password.isEmpty else { return }
        field = nil
        talk.start(renewal, name.trimmingCharacters(in: .whitespaces), password) {
            password = ""
            close()
        }
    }
}

/// How a field for text looks on black.
private struct Entry: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.strong).tint(.brand).padding(.horizontal, 14).frame(minHeight: 50)
            .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// One attempt to sign in after another.
@MainActor @Observable
private final class AppleTalk {
    enum Step: Equatable { case name, waiting, code(AppleQuestion) }

    private(set) var step = Step.name
    private(set) var trouble: AppleTrouble?
    @ObservationIgnored private var asked: CheckedContinuation<AppleAnswer, Never>?
    /// Grows with every attempt. What comes for an old one is not wanted any more.
    @ObservationIgnored private var attempt = 0

    func start(_ renewal: Renewal, _ name: String, _ password: String, done: @escaping () -> Void) {
        attempt += 1
        let mine = attempt
        (step, trouble) = (.waiting, nil)
        Task {
            do {
                let account = try await renewal.signer.signIn(name, password, team: renewal.team) { [weak self] question in
                    guard let self, attempt == mine else { return AppleAnswer() }
                    step = .code(question)
                    return await withCheckedContinuation { self.asked = $0 }
                }
                guard attempt == mine else { return }
                renewal.signedIn(account)
                done()
            } catch {
                guard attempt == mine else { return }
                (step, trouble) = (.name, error as? AppleTrouble ?? .other)
            }
        }
    }

    func reply(_ answer: AppleAnswer) {
        step = .waiting
        asked?.resume(returning: answer)
        asked = nil
    }

    func stop() {
        attempt += 1
        asked?.resume(returning: AppleAnswer())
        asked = nil
    }
}
