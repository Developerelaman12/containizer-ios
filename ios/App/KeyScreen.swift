import SwiftUI

/// The ways to get the key that this iPhone has.
struct KeyButtons: View {
    let makes: Bool
    let make, choose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if makes { Button("Сделать ключ", action: make).buttonStyle(Pill(tint: .brand)) }
            Button("Выбрать файл", action: choose).buttonStyle(Pill(filled: false, tint: .white))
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
                Text("Ключ для запуска").font(.title).foregroundStyle(Color.brand)
                switch step {
                case .waiting:
                    line(1, "Включите Wi-Fi. Подойдёт любой, даже раздача с другого телефона.")
                    line(2, "Откройте «Настройки» → «Конфиденциальность и безопасность» → «Режим разработчика».")
                    line(3, "Прокрутите вниз и коснитесь строки с названием Containizer.")
                    line(4, "Введите код. Он придёт уведомлением, а ещё будет здесь.")
                    HStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text("Жду, приложение закрывать нельзя").font(.strong)
                    }
                    .padding(.vertical, 4)
                case .code(let code):
                    Text("Введите этот код в настройках").font(.text)
                    Text(code.prefix(3) + " " + code.dropFirst(3)).font(.face(.display, 64)).textSelection(.enabled)
                        .accessibilityLabel(code.map(String.init).joined(separator: " "))
                case .made:
                    Text("Ключ готов").font(.heading)
                    Text("Он хранится в приложении. В настройках iPhone его не видно, так и должно быть.").font(.text)
                case .failed(let why):
                    Text(why).font(.text)
                    Button("Попробовать снова", action: start).buttonStyle(Pill(tint: .brand))
                }
                if step == .made {
                    Button("Готово", action: close).buttonStyle(Pill(tint: .brand))
                } else {
                    Button("Назад", action: close).buttonStyle(Pill(filled: false, tint: .white))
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
