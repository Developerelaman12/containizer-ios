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
    case notAProgram, unsupportedGame, missingFile, antiCheat, oldSystem
    case fewAddresses, lowMemory, weakGraphics, directX12, graphicsMod, starter

    /// Certainly will not start, unlike the rest that only may cause trouble.
    var stops: Bool { [.notAProgram, .unsupportedGame, .missingFile, .antiCheat, .oldSystem].contains(self) }

    var text: String {
        switch self {
        case .notAProgram: return "Выбранный файл не является программой"
        case .unsupportedGame: return "Игра собрана для процессоров, которые мы не поддерживаем"
        case .missingFile: return "Не хватает файлов игры: копия неполная"
        case .antiCheat: return "В игре есть античит, он обычно не работает вне Windows"
        case .oldSystem: return "Нужна iOS 26 или новее"
        case .fewAddresses: return "iOS дала приложению мало места для больших игр. Обычно помогает установить его заново через iloader"
        case .lowMemory: return "Мало оперативной памяти: игра может закрываться"
        case .weakGraphics: return "Видеокарта старая: тяжёлые игры будут медленными"
        case .directX12: return "Игра использует DirectX 12, он ещё не проверен"
        case .graphicsMod: return "Рядом с игрой лежит изменённый графический файл, возможно, мод"
        case .starter: return "Этот файл только запускает другую программу"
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
    if issues.isEmpty { return "Препятствий не найдено" }
    return issues.contains(where: \.stops) ? "Скорее всего, не запустится" : "Возможны проблемы"
}
