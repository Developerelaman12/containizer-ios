import Foundation

/// Why a game has ended against the will of the player, in plain words.
enum Failure: Equatable {
    case filesGone, missingFile(String), noSpace, memory, graphics, noPicture, notStarted, crashed
    /// The app itself was closed by iOS together with the game.
    case closedBySystem
    /// The engine did not start; the text comes from it.
    case engine(String)

    var title: String {
        switch self {
        case .filesGone, .missingFile, .noSpace, .notStarted, .engine: return tr("Игра не запустилась", "The game did not start")
        case .memory, .graphics, .crashed: return tr("Игра вылетела", "The game crashed")
        case .noPicture: return tr("Игра закрылась, ничего не показав", "The game closed without showing anything")
        case .closedBySystem: return tr("В прошлый раз игра вылетела", "The game crashed last time")
        }
    }

    /// Instead of the advice if `Care` has found something.
    static var cured: String { tr("Containizer прочитал журнал игры и нашёл вероятную причину. В следующий раз игра запустится с другими настройками. Попробуйте снова.", "Containizer read the log of the game and found a likely cause. Next time the game starts with other settings. Try again.") }

    var advice: String {
        switch self {
        case .filesGone: return tr("Файл игры не открывается. Возможно, её папку удалили или переименовали. Верните её на место или добавьте игру заново.", "The file of the game does not open. Its folder may have been deleted or renamed. Put it back or add the game again.")
        case .missingFile(let file): return tr("Не хватает файла \(file). Возможно, игра скопирована не полностью или ей нужна дополнительная программа Windows. Скопируйте папку игры ещё раз целиком.", "The file \(file) is missing. The game may be copied only in part, or it needs another Windows program. Copy the whole folder of the game again.")
        case .noSpace: return tr("На iPhone закончилось место. Освободите хотя бы 2 ГБ и попробуйте снова.", "The iPhone is out of space. Free at least 2 GB and try again.")
        case .memory: return tr("Похоже, не хватило памяти. Закройте другие приложения, а в настройках игры уменьшите качество текстур.", "It looks like the memory ran out. Close other apps and lower the texture quality in the settings of the game.")
        case .graphics: return tr("Ошибка видеокарты. Попробуйте снова, а если повторится, уменьшите качество графики в игре.", "A graphics error. Try again, and if it happens once more, lower the graphics quality in the game.")
        case .noPicture: return tr("Возможно, вы добавили программу настроек или запуска вместо самой игры. Проверьте файл запуска в разделе «Об игре».", "You may have added a settings program or a launcher instead of the game itself. Check the program under “About”.")
        case .notStarted: return tr("Точную причину определить не удалось. Попробуйте ещё раз. Если повторится, возможно, игра пока не поддерживается.", "The exact cause is unknown. Try again. If it happens once more, the game may not be supported yet.")
        case .crashed: return tr("Точную причину определить не удалось. Попробуйте ещё раз и продолжите с последнего сохранения.", "The exact cause is unknown. Try again and go on from your last save.")
        case .closedBySystem: return tr("Приложение закрылось вместе с игрой. Чаще всего так бывает, когда не хватает памяти: закройте другие приложения, а в игре уменьшите качество текстур.", "The app closed together with the game. Mostly this happens when the memory runs out: close other apps and lower the texture quality in the game.")
        case .engine(let text): return text
        }
    }

    /// Reads the end of a game: its exit code (nil if it is not known), the log and whether it has shown anything.
    /// Nil if the player has just left the game.
    static func of(code: UInt32?, log: String, shown: Bool) -> Failure? {
        // Games often leave with any code. If the player has seen something, only clear signs count.
        let crashed = (code ?? 0) >= 0xC000_0000 || log.contains("Unhandled ")
        if shown && !crashed { return nil }
        let words = log.lowercased()
        func has(_ signs: String...) -> Bool { signs.contains { words.contains($0) } }
        if has("no space left on device") { return .noSpace }
        if !shown, let file = missingFile(log) { return .missingFile(file) }
        if code == 0xC000_0017 || has("out of memory", "outofmemory", "e_outofmemory") { return .memory }
        if has("failed to initialize graphics", "device_removed", "dxgi_error_device") { return .graphics }
        if !shown { return code == 0 ? .noPicture : .notStarted }
        return .crashed
    }

    /// "err:module:import_dll Library X.dll (which is needed by L"...") not found"
    private static func missingFile(_ log: String) -> String? {
        for line in log.split(whereSeparator: \.isNewline) where line.contains("import_dll") && line.contains("not found") {
            guard let end = line.range(of: " (which is needed by") else { continue }
            var file = line[..<end.lowerBound].split(separator: " ").last.map(String.init) ?? ""
            if file.hasPrefix("L\"") { file.removeFirst(2) }
            if file.hasSuffix("\"") { file.removeLast() }
            if file.lowercased().hasSuffix(".dll") { return file }
        }
        return nil
    }
}
