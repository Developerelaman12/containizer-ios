import XCTest

/// Plays with real Windows programs the way a player would. Started by windows.sh, which then reads what they have noticed.
final class Program: Walk {
    @MainActor
    func testProgram() throws {
        try play(nil)
        touch(app.frame.midX, app.frame.midY)
        touch(key: Keys.space)
        touch(.menu)
        try tap("Ввести текст")
        app.typeText("Аня 1")
        try tap("Ввести")
        try picture("played")
        touch(key: Keys.escape)
        try see("Об игре", "end")

        // One opening of the app is enough for one game.
        try play("Проба 32")
        touch(app.frame.midX, app.frame.midY)
        touch(.menu)
        try tap("Ввести текст")
        app.typeText("c")
        try tap("Ввести")
        try tap("Подробности")
        try see("Игра вылетела", "crash")
    }

    /// Without a name it is the game that lies first on the shelf.
    @MainActor
    private func play(_ name: String?) throws {
        try open(arguments: ["-AppleLanguages", "(ru)"])
        if let name { try tap(name) }
        try tap("Играть")
        let wheel = app.activityIndicators.firstMatch
        try wait(for: wheel)
        try picture("start")
        try wait(without: wheel, for: 180)
        try picture("program")
    }
}
