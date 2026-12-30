import XCTest

/// Walks through the whole app and takes a picture of every screen. Started by run.sh, which puts a few games on the shelf.
final class Tour: XCTestCase {
    @MainActor
    func testTour() throws {
        // Long enough for a slow Mac to take a picture of every step before a game.
        open(["STEP": "20", "NIGHT": "0"])
        try picture("opening")
        // A touch skips what is left of it.
        app.tap()
        try picture("games")
        try tap("Старый маяк")
        try picture("another game")
        try tap("Об игре")
        try see("Файл запуска", "game")

        // The buttons over a game are drawn, so they are found by their place. The sides are cut by the camera.
        let controls = Controls { _ in }
        let screen = app.frame.size
        controls.resize(screen.width, screen.height, left: 47, right: 47)
        func touch(_ circle: Circle) {
            sleep(1)
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: circle.x, dy: circle.y)).tap()
        }
        func pad(_ key: Int) -> Circle { controls.circle(Pad.standard.first { $0.key == key }!) }

        try tap("Настроить кнопки")
        try see("Готово", "buttons")
        touch(pad(Keys.leftButton))
        try see("Больше", "one button")
        try tap("Готово")
        touch(controls.services[.menu]!)
        try see("Продолжить", "menu of the yard")
        try tap("Выйти")

        try tap("Добавить")
        try see("Открыть библиотеку", "adding")
        try tap("Телефон")
        try see("Процессор", "phone")
        try tap("Попробовать")
        touch(controls.services[.touch]!)
        try picture("yard")
        touch(controls.services[.menu]!)
        try tap("Выйти")

        try tap("Игры")
        try tap("Играть")
        try see("iPhone сделает его сам", "step 1")
        try tap("Сделать ключ")
        try see("Включите Wi-Fi", "key")
        // It is read out digit by digit.
        try see("2 0 4 8 1 6", "code")
        try see("Ключ готов", "made")
        try tap("Готово")
        try see("Скачать Clash Mi", "step 2")
        try see("Выключите его на минуту", "step 3")
        try see("Запускаю", "start")
        // The game lies under that text already, and a touch would come too early.
        XCTAssert(app.staticTexts["Запускаю…"].waitForNonExistence(timeout: 60))
        try see("Это не игра", "play")
        touch(controls.services[.menu]!)
        try tap("30")
        try tap("Показывать кадры и нагрев")
        try see("Не показывать", "menu")
        try tap("Продолжить")
        try see("кадр/с", "numbers")
        touch(controls.services[.menu]!)
        try tap("Ввести текст")
        try see("Текст попадёт туда", "writing")
        app.typeText("Anna")
        try tap("Ввести")
        try see("Anna", "written")
        touch(pad(Keys.escape))
        try tap("Подробности")
        try see("Игра вылетела", "failure")
        try tap("Попробовать снова")
        try see("Откройте приложение ещё раз", "open again")
    }

    /// An archive comes from another app, and the game in it goes to the shelf.
    @MainActor
    func testArchive() throws {
        // The first start in a new simulator takes longer than a message stays.
        open(["STEP": "0", "NIGHT": "0", "ARCHIVE": "Inbox/polar.zip", "MESSAGE": "300"])
        pictures = 40
        app.tap()
        try see("Готово. Сам архив", "game from an archive")
        try see("Полярная ночь", "its page")
        try tap("Игры")
        try picture("it is on the shelf")
    }

    /// The app has four days left. The player signs in to Apple once, and the app gets a week more.
    @MainActor
    func testRenewal() throws {
        open(["STEP": "0", "NIGHT": "0", "DAYS": "4.5"])
        pictures = 60
        app.tap()
        try tap("Телефон")
        try see("Срок работы", "four days left")
        try tap("Войти в Apple ID")
        try see("Нужен тот Apple ID", "signing in")
        try write("anna@example.com", in: app.textFields.firstMatch)
        try write("secret", in: app.secureTextFields.firstMatch)
        try tap("Войти")
        try see("Нажмите там «Разрешить»", "Apple wants a code")
        // iOS offers to keep the password, and its window lies over the field for a moment.
        let no = app.buttons["Not Now"].firstMatch
        if no.waitForExistence(timeout: 10) { no.tap() }
        try write("111111", in: app.textFields.firstMatch)
        // On a slow Mac it comes later, even between the look at the button and the touch.
        let done = app.buttons["Готово"].firstMatch
        try wait(for: done)
        let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Код не подошёл")).firstMatch
        for _ in 0..<6 where !wrong.exists {
            if no.exists { no.tap() }
            // The window may have come while the code was typed and taken it away.
            if done.exists, !done.isEnabled { try write("111111", in: app.textFields.firstMatch) }
            if done.exists, done.isHittable { done.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            if wrong.waitForExistence(timeout: 10) { break }
        }
        try see("Код не подошёл", "a wrong code")
        try write("123456", in: app.textFields.firstMatch)
        try tap("Готово")
        try see("Дальше он продлевает себя сам", "renewed")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'anna@'")).firstMatch.exists, "The whole Apple ID is on the screen")
        try tap("Выйти")
        try see("Войдите один раз", "signed out")
    }

    /// Nobody has renewed it in time.
    @MainActor
    func testLastDay() throws {
        open(["STEP": "0", "NIGHT": "0", "DAYS": "0.5"])
        pictures = 80
        app.tap()
        try see("меньше чем через сутки", "last day")
        // It leads to the page where this can be changed.
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'меньше чем через сутки'")).firstMatch.tap()
        try see("Войти в Apple ID", "last day, phone")
    }

    /// Vivo shows a new player the app.
    @MainActor
    func testLessons() throws {
        open(["STEP": "0", "NIGHT": "0", "LESSONS": "1"])
        pictures = 30
        app.tap()
        try see("Привет, я Vivo", "hello")
        try tap("Покажи")
        try see("Шаг 1 из 5", "lesson 1")
        for step in 2...5 {
            try tap("Дальше")
            try see("Шаг \(step) из 5", "lesson \(step)")
        }
        try tap("Понятно")
        try picture("after the lessons")
    }

    /// The same screens under the stars.
    @MainActor
    func testNight() throws {
        open(["STEP": "0", "NIGHT": "1", "KEY": "0"])
        pictures = 50
        app.tap()
        try picture("night")
        try tap("Старый маяк")
        try picture("another game at night")
        try tap("Об игре")
        try see("Файл запуска", "game at night")
        try tap("Телефон")
        // This one is an iPhone with an older iOS.
        try see("Его один раз делает компьютер", "phone at night")
        try tap("Добавить")
        try see("Выбрать архив", "adding at night")
    }

    /// The simulator speaks English, and so does the app until the player chooses another language.
    @MainActor
    func testEnglish() throws {
        open(["STEP": "0", "NIGHT": "0"], language: nil)
        pictures = 70
        app.tap()
        try see("Play", "games in English")
        try tap("About")
        try see("Program", "game in English")
        try tap("Add")
        try see("Choose archive", "adding in English")
        try tap("Phone")
        try see("Processor", "phone in English")
        try tap("Русский")
        try see("Процессор", "phone in Russian")
        try tap("English")
        try see("Processor", "phone in English again")
    }

    /// A game comes from the library to the shelf. By its name the last one: the others count on the shelf as it was.
    @MainActor
    func testVisitToTheLibrary() throws {
        open(["STEP": "0", "NIGHT": "0", "SHOP": "http://127.0.0.1:8123/catalogue.json", "MESSAGE": "300"])
        pictures = 90
        app.tap()
        try tap("Библиотека")
        try see("Полярная ночь", "library")
        try tap("18+")
        try see("Вам есть 18 лет", "for adults")
        XCTAssertFalse(app.buttons["Only for adults"].exists, "A game for adults is shown before the answer")
        try tap("Нет")
        try write("Only", in: app.textFields.firstMatch)
        try see("Здесь такой игры нет", "nothing found")
        app.textFields.firstMatch.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "\n")
        try tap("Хорроры")
        try see("Бумажная комета", "a genre")
        try tap("Все")
        app.swipeUp()
        try see("Полярная ночь", "shelves")

        // The page of this one is unlike the others, so the player gets the site itself.
        try tap("Бумажная комета")
        try see("Откроется страница автора", "a game that only the site gives")
        try tap("Скачать у автора")
        let link = app.webViews.links["Download for Mac"].firstMatch
        try wait(for: link)
        link.tap()
        try see("не для Windows", "wrong file")
        try tap("Закрыть")
        try tap("Назад в библиотеку")

        try tap("Полярная ночь")
        let start = app.buttons["Скачать"].firstMatch
        try wait(for: start)
        // Its pictures are on their way.
        sleep(3)
        try picture("page of a game")
        app.swipeUp()
        try picture("page of a game, below")
        app.swipeDown()
        start.tap()
        try wait(for: app.buttons["Отменить"].firstMatch)
        sleep(4)
        try picture("downloading")
        try tap("Назад в библиотеку")
        try picture("library while a game is coming")
        try tap("Игры")
        try picture("games while a game is coming")
        try tap("Библиотека")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Скачивается'")).firstMatch.tap()
        for number in 1...24 {
            // The end is short: whatever it shows is taken.
            if app.staticTexts["Готово, игра на полке"].exists { break }
            try picture("the end \(number)")
        }
        try see("Готово, игра на полке", "downloaded")
    }

    @MainActor private var app: XCUIApplication!
    @MainActor private var pictures = 0

    @MainActor
    private func open(_ environment: [String: String], language: String? = "ru") {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication()
        // Vivo meets only those who ask for him.
        app.launchEnvironment = ["LESSONS": "0"].merging(environment) { $1 }
        // Without it the app speaks as the iPhone does or as the player has chosen.
        if let language { app.launchArguments = ["-language", language] }
        app.launch()
    }

    /// Waits for a button and presses it.
    @MainActor
    private func tap(_ name: String) throws {
        let button = app.buttons[name].firstMatch
        try wait(for: button)
        button.tap()
    }

    @MainActor
    private func write(_ text: String, in field: XCUIElement) throws {
        try wait(for: field)
        field.tap()
        field.typeText(text)
    }

    /// Waits for a part of any text and takes a picture.
    @MainActor
    private func see(_ text: String, _ name: String) throws {
        try wait(for: app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch)
        try picture(name)
    }

    @MainActor
    private func wait(for element: XCUIElement) throws {
        guard !element.waitForExistence(timeout: 60) else { return }
        try picture("stopped here")
        XCTFail("There is no \(element)")
    }

    @MainActor
    private func picture(_ name: String) throws {
        // Let everything that moves come to its place.
        sleep(1)
        pictures += 1
        let image = XCUIScreen.main.screenshot().image
        // Drawn again: the file by itself does not know how the phone is turned.
        let data = UIGraphicsImageRenderer(size: image.size).pngData { _ in image.draw(at: .zero) }
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["PICTURES"])
        try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(String(format: "%02d %@.png", pictures, name)))
    }
}
