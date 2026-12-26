import SwiftUI

/// What the phone can do, the engine and the common buttons.
struct PhoneScreen: View {
    let model: AppModel
    @State private var hasKey = PairingStore.hasKey
    @State private var choosing = false
    @State private var keyMessage: String?

    var body: some View {
        let limits = model.phone.map(issues(of:))
        HStack(alignment: .top, spacing: 28) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    if let limits {
                        Text(limits.isEmpty ? "iPhone подходит для игр" : "Есть ограничения").font(.title).foregroundStyle(Color.brand)
                        if limits.isEmpty { Text("Видеокарта поддерживается, памяти хватает.").font(.text) }
                        ForEach(limits, id: \.self) { Text("• " + $0.text).font(.text) }
                    }
                    Text("Движок игр").font(.heading).foregroundStyle(Color.brand).padding(.top, 10)
                    Text(hasKey ? "Встроен. Ключ для запуска есть." : "Встроен. Для запуска нужен ключ: его один раз делает компьютер, к которому подключён iPhone.").font(.text)
                    Button(hasKey ? "Заменить ключ" : "Добавить ключ") { choosing = true }.buttonStyle(Pill(filled: false, tint: .white))
                    if let keyMessage { Text(keyMessage).font(.strong) }
                    Text("Управление").font(.heading).foregroundStyle(Color.brand).padding(.top, 10)
                    Text("Кнопки поверх игры. Попробуйте их на тестовой площадке и настройте под себя: так они будут выглядеть во всех играх, где вы не меняли их отдельно.").font(.text)
                    Button("Попробовать") { model.practice() }.buttonStyle(Pill(filled: false, tint: .white))
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 24)
            }
            ScrollView(showsIndicators: false) {
                if let phone = model.phone {
                    VStack(spacing: 0) {
                        Fact("Процессор", phone.chip.isEmpty ? "Не определено" : phone.chip)
                        Fact("Оперативная память", "\(phone.ramGb) ГБ")
                        Fact("Место для больших игр", phone.addressesGb < 32 ? "мало" : "достаточно")
                        Fact("Свободно на iPhone", Phone.free(model.places).map { "\($0 / 1_000_000_000) ГБ" } ?? "Не определено")
                        Fact("iOS", phone.system, last: true)
                    }
                }
            }
        }
        .foregroundStyle(.white).padding(.top, 14)
        .keyImporter(isPresented: $choosing) { good in
            hasKey = PairingStore.hasKey
            keyMessage = good ? "Ключ сохранён" : "Это не ключ для iPhone"
        }
    }
}
