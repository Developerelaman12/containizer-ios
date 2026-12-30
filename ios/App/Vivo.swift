import SwiftUI

extension Color {
    /// The color of Vivo's eyes.
    static let leaf = Color(rgb: 0x3DF0B4)
    /// The same one for words: dark enough to be read on a bright background.
    static let deep = Color(rgb: 0x04A678)
}

/// The one bright color of a screen: that of the logo at night, that of Vivo by day.
struct Glow: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.night ? .brand : .leaf }
}

/// The same for words.
struct Word: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.night ? .brand : .deep }
}

extension ShapeStyle where Self == Glow { static var glow: Glow { Glow() } }
extension ShapeStyle where Self == Word { static var word: Word { Word() } }

/// Behind everything by day: a pale haze with one green ball in the corner.
struct Haze: View {
    var body: some View {
        GeometryReader { place in
            let size = place.size.height * 0.9
            ZStack {
                LinearGradient(stops: [
                    .init(color: Color(rgb: 0xF6F8F8), location: 0), .init(color: Color(rgb: 0xEFF6F3), location: 0.46),
                    .init(color: Color(rgb: 0xCFF6E7), location: 0.84), .init(color: Color(rgb: 0xDDD6F6), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                SwiftUI.Circle()
                    .fill(RadialGradient(stops: [
                        .init(color: Color(rgb: 0xE9FFF7), location: 0), .init(color: Color(rgb: 0x8EF7D4), location: 0.34),
                        .init(color: .leaf, location: 0.68), .init(color: Color(rgb: 0x19D79A), location: 1),
                    ], center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: size * 0.75))
                    .frame(width: size, height: size).opacity(0.4)
                    .position(x: place.size.width * 0.9, y: place.size.height * 0.02)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Vivo, the rabbit of Containizer, as he feels now.
struct Vivo: View {
    enum Mood: String { case hello, tears, play, ok, point, search, sleep, offline, download }

    let mood: Mood
    var size: CGFloat = 150

    init(_ mood: Mood, size: CGFloat = 150) { (self.mood, self.size) = (mood, size) }

    var body: some View {
        Image("vivo-" + mood.rawValue).resizable().interpolation(.high).scaledToFit()
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Whether Vivo has shown the app to this player already.
enum Taught {
    private static let name = "taught"

    /// The walk through the screens says it itself.
    static var isNeeded: Bool { ProcessInfo.processInfo.environment["LESSONS"].map { $0 == "1" } ?? !UserDefaults.standard.bool(forKey: name) }
    static func remember() { UserDefaults.standard.set(true, forKey: name) }
}

/// Vivo shows a new player where everything is. One thing at a time, and it can be skipped at once.
struct Lessons: View {
    struct Lesson {
        let mood: Vivo.Mood
        /// The tab that it is about.
        let tab: AppModel.Screen?
        let title, text: String
    }

    /// The bar with the tabs stays bright above it.
    private static let bar: CGFloat = 68

    static var all: [Lesson] {
        [
            Lesson(mood: .hello, tab: nil, title: tr("Привет, я Vivo", "Hi, I am Vivo"),
                   text: tr("Здесь идут игры для компьютера, прямо на телефоне. Покажу за минуту, что где лежит.", "Computer games run here, right on the phone. Let me show you in a minute where everything is.")),
            Lesson(mood: .point, tab: .games, title: tr("Здесь ваши игры", "Your games are here"),
                   text: tr("Все игры, которые вы поставили, стоят на этой полке. Выберите игру и нажмите «Играть».", "Every game you have added stands on this shelf. Choose a game and press “Play”.")),
            Lesson(mood: .download, tab: .shop, title: tr("Тут берут игры", "Get games here"),
                   text: tr("В библиотеке тысячи бесплатных игр. Выберите игру, и я сам скачаю её и поставлю. Файлы искать не надо.", "The library has thousands of free games. Choose one, and I download and add it myself. No files to look for.")),
            Lesson(mood: .ok, tab: .add, title: tr("Своя игра", "Your own game"),
                   text: tr("Есть архив или папка с игрой для Windows? Добавьте их здесь. Нужный файл я найду сам.", "Have an archive or a folder with a Windows game? Add it here. I find the right file myself.")),
            Lesson(mood: .play, tab: nil, title: tr("Кнопки под себя", "Buttons your way"),
                   text: tr("В игре на экране есть кнопки. Нажмите «Меню», потом «Настроить кнопки», и расставьте их как удобно.", "A game has buttons on the screen. Press “Menu”, then “Edit buttons”, and put them where you like.")),
            Lesson(mood: .point, tab: .phone, title: tr("Если игра закрылась", "If a game closes"),
                   text: tr("Я скажу почему и что попробовать. А это обучение можно открыть снова на вкладке «Телефон».", "I tell you why and what to try. And these lessons can be opened again on the “Phone” tab.")),
        ]
    }

    let model: AppModel
    let step: Int

    var body: some View {
        let lesson = Self.all[min(step, Self.all.count - 1)], last = step >= Self.all.count - 1
        VStack(spacing: 0) {
            Color.clear.frame(height: Self.bar)
            ZStack {
                Color.ink.opacity(0.5)
                HStack(alignment: .center, spacing: 6) {
                    Vivo(lesson.mood, size: 180)
                    VStack(alignment: .leading, spacing: 8) {
                        if step > 0 { Text(tr("Шаг \(step) из \(Self.all.count - 1)", "Step \(step) of \(Self.all.count - 1)")).font(.face(.semibold, 13)).foregroundStyle(Color.deep) }
                        Text(lesson.title).font(.title).lineLimit(2).minimumScaleFactor(0.7)
                        Text(lesson.text).font(.text).opacity(0.72).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            Button(step == 0 ? tr("Покажи", "Show me") : last ? tr("Понятно", "Got it") : tr("Дальше", "Next")) {
                                if last { model.endLessons() } else { model.lesson = step + 1 }
                            }
                            .buttonStyle(Pill())
                            if !last { Button(tr("Пропустить", "Skip"), action: model.endLessons).buttonStyle(Chip()) }
                        }
                        .padding(.top, 4)
                    }
                    .padding(22).frame(width: 440, alignment: .leading)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 26))
                    .id(step).transition(.opacity)
                }
                .foregroundStyle(Color.ink).environment(\.night, false)
            }
        }
        .ignoresSafeArea()
        // Nothing under it answers while Vivo speaks.
        .contentShape(Rectangle()).onTapGesture {}
        .animation(.easeOut(duration: 0.25), value: step)
    }
}
