import SwiftUI

/// What the phone can do, the engine and the common buttons.
struct PhoneScreen: View {
    let model: AppModel
    @State private var hasKey = PairingStore.hasKey
    @State private var choosing = false
    @State private var making = false
    @State private var signingIn = false
    @State private var keyMessage: String?

    var body: some View {
        if making {
            KeyScreen(engine: model.engine) {
                making = false
                hasKey = PairingStore.hasKey
            }
        } else if signingIn {
            SignInScreen(renewal: model.renewal) { signingIn = false }
        } else {
            page
        }
    }

    private var page: some View {
        let limits = model.phone.map(issues(of:))
        return HStack(alignment: .top, spacing: 28) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    if let limits {
                        Text(limits.isEmpty ? tr("iPhone подходит для игр", "This iPhone is good for games") : tr("Есть ограничения", "There are limits")).font(.title).foregroundStyle(Color.brand)
                        if limits.isEmpty { Text(tr("Видеокарта поддерживается, памяти хватает.", "The graphics chip is supported and there is enough memory.")).font(.text) }
                        ForEach(limits, id: \.self) { Text("• " + $0.text).font(.text) }
                    }
                    Text(tr("Движок игр", "Game engine")).font(.heading).foregroundStyle(Color.brand).padding(.top, 10)
                    Text(hasKey ? tr("Встроен. Ключ для запуска есть.", "Built in. The key for starting games is there.") : tr("Встроен. Для запуска нужен ключ. ", "Built in. Starting games needs a key. ") + PairingKey.advice(phoneMakesIt: model.engine.makesKeys)).font(.text)
                    KeyButtons(makes: model.engine.makesKeys, make: { making = true }, choose: { choosing = true })
                    if let keyMessage { Text(keyMessage).font(.strong) }
                    RenewalView(renewal: model.renewal) { signingIn = true }
                    Text(tr("Управление", "Controls")).font(.heading).foregroundStyle(Color.brand).padding(.top, 10)
                    Text(tr("Кнопки поверх игры. Попробуйте их на тестовой площадке и настройте под себя: так они будут выглядеть во всех играх, где вы не меняли их отдельно.", "The buttons over a game. Try them on the test ground and arrange them as you like: they look like this in every game where you have not changed them separately.")).font(.text)
                    Button(tr("Попробовать", "Try them")) { model.practice() }.buttonStyle(Pill(filled: false, tint: .white))
                    Text(tr("Обучение", "Lessons")).font(.heading).foregroundStyle(Color.brand).padding(.top, 10)
                    Text(tr("Vivo ещё раз покажет, что где лежит.", "Vivo shows once more where everything is.")).font(.text)
                    Button(tr("Показать обучение", "Show the lessons")) { model.teach() }.buttonStyle(Pill(filled: false, tint: .white))
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 24)
            }
            ScrollView(showsIndicators: false) {
                if let phone = model.phone {
                    VStack(spacing: 0) {
                        Fact(tr("Процессор", "Processor"), phone.chip.isEmpty ? tr("Не определено", "Unknown") : phone.chip)
                        Fact(tr("Оперативная память", "Memory"), tr("\(phone.ramGb) ГБ", "\(phone.ramGb) GB"))
                        Fact(tr("Место для больших игр", "Room for large games"), phone.addressesGb < 32 ? tr("мало", "little") : tr("достаточно", "enough"))
                        Fact(tr("Свободно на iPhone", "Free on the iPhone"), Phone.free(model.places).map { tr("\($0 / 1_000_000_000) ГБ", "\($0 / 1_000_000_000) GB") } ?? tr("Не определено", "Unknown"))
                        Fact("iOS", phone.system, last: true)
                        languages.padding(.top, 14)
                    }
                }
            }
        }
        .foregroundStyle(.white).padding(.top, 14)
        .keyImporter(isPresented: $choosing) { good in
            hasKey = PairingStore.hasKey
            keyMessage = good ? tr("Ключ сохранён", "The key is saved") : tr("Это не ключ для iPhone", "This is not a key for an iPhone")
        }
    }

    /// Each in its own words, so that it is found from any other one.
    private var languages: some View {
        HStack(spacing: 12) {
            ForEach(Language.allCases, id: \.self) { language in
                let chosen = language == model.language
                Button(language.name) { model.speak(language) }.buttonStyle(Pill(filled: chosen, tint: chosen ? .brand : .white))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .environment(\.night, true)
    }
}
