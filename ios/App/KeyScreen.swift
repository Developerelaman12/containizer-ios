import SwiftUI

/// The ways to get the key that this iPhone has.
struct KeyButtons: View {
    let makes: Bool
    let make, choose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if makes { Button(tr("Сделать ключ", "Make the key"), action: make).buttonStyle(Pill(tint: .brand)) }
            Button(tr("Выбрать файл", "Choose a file"), action: choose).buttonStyle(Pill(filled: false, tint: .white))
        }
        // They lie on black.
        .environment(\.night, true)
    }
}

/// Leads the player through the settings while the iPhone makes the key for itself.
struct KeyScreen: View {
    let engine: any Engine
    let close: () -> Void
    @State private var step = KeyStep.waiting

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text(tr("Ключ для запуска", "Key for starting games")).font(.title).foregroundStyle(Color.brand)
                switch step {
                case .waiting:
                    line(1, tr("Включите Wi-Fi. Подойдёт любой, даже раздача с другого телефона.", "Turn on Wi-Fi. Any will do, even a hotspot of another phone."))
                    line(2, tr("Откройте «Настройки» → «Конфиденциальность и безопасность» → «Режим разработчика».", "Open Settings → Privacy & Security → Developer Mode."))
                    line(3, tr("Прокрутите вниз и коснитесь строки с названием Containizer.", "Scroll down and tap the line that says Containizer."))
                    line(4, tr("Введите код. Он придёт уведомлением, а ещё будет здесь.", "Enter the code. It comes as a notification and is shown here too."))
                    HStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text(tr("Жду, приложение закрывать нельзя", "Waiting, do not close the app")).font(.strong)
                    }
                    .padding(.vertical, 4)
                case .code(let code):
                    Text(tr("Введите этот код в настройках", "Enter this code in Settings")).font(.text)
                    Text(code.prefix(3) + " " + code.dropFirst(3)).font(.face(.display, 64)).textSelection(.enabled)
                        .accessibilityLabel(code.map(String.init).joined(separator: " "))
                case .made:
                    Text(tr("Ключ готов", "The key is ready")).font(.heading)
                    Text(tr("Он хранится в приложении. В настройках iPhone его не видно, так и должно быть.", "It is kept in the app. The iPhone does not show it in Settings, and that is fine.")).font(.text)
                case .failed(let why):
                    Text(why).font(.text)
                    Button(tr("Попробовать снова", "Try again"), action: start).buttonStyle(Pill(tint: .brand))
                }
                if step == .made {
                    Button(tr("Готово", "Done"), action: close).buttonStyle(Pill(tint: .brand))
                } else {
                    Button(tr("Назад", "Back"), action: close).buttonStyle(Pill(filled: false, tint: .white))
                }
            }
            .frame(width: 600, alignment: .leading).padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white).environment(\.night, true)
        .onAppear(perform: start)
        .onDisappear(perform: engine.stopMakingKey)
    }

    private func start() {
        engine.makeKey { step = $0 }
    }

    private func line(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.heading).foregroundStyle(Color.brand).frame(width: 18, alignment: .leading)
            Text(text).font(.text)
        }
    }
}
