import Foundation

/// What the phone can offer to a game.
struct Phone: Equatable {
    var chip: String
    var system: String
    /// Major version of iOS.
    var version: Int
    var ramGb: Int
    /// Addresses that iOS gives to the app. With few of them large games do not fit, however much memory there is.
    var addressesGb: Int
    /// The newest instructions for games that the video chip has: Apple7 is A14.
    var strongGraphics: Bool
}

/// One reason why the game may not work.
enum Issue: CaseIterable {
    case archive, notAProgram, unsupportedGame, missingFile, antiCheat, oldSystem
    case fewAddresses, lowMemory, weakGraphics, directX12, graphicsMod, starter

    /// Certainly will not start, unlike the rest that only may cause trouble.
    var stops: Bool { [.archive, .notAProgram, .unsupportedGame, .missingFile, .antiCheat, .oldSystem].contains(self) }

    var text: String {
        switch self {
        case .archive: return tr("Игра здесь ещё запакована. Распакуйте архив целиком и добавьте папку, которая получилась", "The game is still packed here. Unpack the whole archive and add the folder that comes out")
        case .notAProgram: return tr("Выбранный файл не является программой", "The chosen file is not a program")
        case .unsupportedGame: return tr("Игра собрана для процессоров, которые мы не поддерживаем", "The game is made for processors that we do not support")
        case .missingFile: return tr("Не хватает файлов игры: копия неполная", "Files of the game are missing: the copy is incomplete")
        case .antiCheat: return tr("В игре есть античит, он обычно не работает вне Windows", "The game has an anti-cheat, which usually does not work outside Windows")
        case .oldSystem: return tr("Нужна iOS 26 или новее", "iOS 26 or later is needed")
        case .fewAddresses: return tr("iOS дала приложению мало места для больших игр. Обычно помогает установить его заново через iloader", "iOS gave the app little room for large games. Installing it again with iloader usually helps")
        case .lowMemory: return tr("Мало оперативной памяти: игра может закрываться", "Little memory: the game may close")
        case .weakGraphics: return tr("Видеокарта старая: тяжёлые игры будут медленными", "The graphics chip is old: heavy games will be slow")
        case .directX12: return tr("Игра использует DirectX 12, он ещё не проверен", "The game uses DirectX 12, which is not tested yet")
        case .graphicsMod: return tr("Рядом с игрой лежит изменённый графический файл, возможно, мод", "There is a changed graphics file next to the game, maybe a mod")
        case .starter: return tr("Этот файл только запускает другую программу", "This file only starts another program")
        }
    }
}

/// What limits this phone whatever the game is.
func issues(of phone: Phone) -> [Issue] {
    Issue.allCases.filter {
        switch $0 {
        case .oldSystem: return phone.version < 26
        case .fewAddresses: return phone.addressesGb < 32
        case .lowMemory: return phone.ramGb < 6
        case .weakGraphics: return !phone.strongGraphics
        default: return false
        }
    }
}

/// Known obstacles, the worst first. An empty list is not a promise that the game works.
func forecast(_ game: GameReport, on phone: Phone) -> [Issue] {
    let limits = issues(of: phone)
    return Issue.allCases.filter {
        switch $0 {
        case .archive: return game.archive == true
        case .notAProgram: return game.findings.contains(.notAProgram)
        case .unsupportedGame: return game.architecture == .arm64 || game.architecture == .unknown
        case .missingFile: return game.findings.contains(.missingFile)
        case .antiCheat: return game.findings.contains(.antiCheat)
        case .directX12: return game.graphicsApi == .d3d12
        case .graphicsMod: return game.findings.contains(.graphicsMod)
        case .starter: return game.findings.contains(.launcher)
        default: return limits.contains($0)
        }
    }
}

/// The forecast in two words.
func verdict(_ issues: [Issue]) -> String {
    if issues.contains(.archive) { return tr("Это архив, а не игра", "This is an archive, not a game") }
    if issues.isEmpty { return tr("Препятствий не найдено", "No obstacles found") }
    return issues.contains(where: \.stops) ? tr("Скорее всего, не запустится", "Most likely it will not start") : tr("Возможны проблемы", "There may be problems")
}
