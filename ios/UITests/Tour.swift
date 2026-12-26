import XCTest

/// Walks through the whole app and takes a picture of every screen. Started by run.sh, which puts a few games on the shelf.
final class Tour: Walk {
    @MainActor
    func testTour() throws {
        // Long enough for a slow Mac to take a picture of every step before a game.
        try open(environment: ["STEP": "20"])
        try picture("games")
        try tap("Старый маяк")
        try picture("another game")
        try tap("Об игре")
        try see("Файл запуска", "game")

        try tap("Настроить кнопки")
        try see("Готово", "buttons")
        touch(key: Keys.leftButton)
        try see("Больше", "one button")
        try tap("Готово")
        touch(.menu)
        try see("Продолжить", "menu of the yard")
        try tap("Выйти")

        try tap("Телефон")
        try see("Процессор", "phone")
        try tap("Попробовать")
        touch(.touch)
        try picture("yard")
        touch(.menu)
        try tap("Выйти")

        try tap("Игры")
        try tap("Играть")
        try see("Его один раз делает", "step 1")
        try see("Включите Clash Mi", "step 2")
        try see("Выключите его на минуту", "step 3")
        try see("Запускаю", "start")
        // The game lies under that text already, and a touch would come too early.
        try wait(without: app.staticTexts["Запускаю…"])
        try see("Это не игра", "play")
        touch(.menu)
        try tap("30")
        try tap("Показывать кадры и нагрев")
        try see("Не показывать", "menu")
        try tap("Продолжить")
        try see("кадр/с", "numbers")
        touch(.menu)
        try tap("Ввести текст")
        try see("Текст попадёт туда", "writing")
        app.typeText("Anna")
        try tap("Ввести")
        try see("Anna", "written")
        touch(key: Keys.escape)
        try tap("Подробности")
        try see("Игра вылетела", "failure")
        try tap("Попробовать снова")
        try see("Откройте приложение ещё раз", "open again")
    }
}
