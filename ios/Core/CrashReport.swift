import Foundation

/// What the app sends to its makers when the player asks for it after a game has ended badly: which game, which
/// phone, and the end of the technical log. No name, no files of the game, no saves.
enum CrashReport {
    static let address = URL(string: "https://3-109-207-130.sslip.io/api/report")!
    /// The end of a log tells why; the server takes no more than 3 MB.
    static let mostLog = 1_500_000

    static var note: String {
        tr("Уйдёт название игры, модель iPhone, версия iOS и журнал запуска. Без имени, файлов игры и сохранений.",
           "It sends the name of the game, the model of the iPhone, the version of iOS and the log of the start. No name, no files of the game, no saves.")
    }

    /// The last part of a log, from the beginning of a line.
    static func end(of log: Data, most: Int = mostLog) -> Data {
        guard log.count > most else { return log }
        let cut = log.suffix(most)
        guard let line = cut.firstIndex(of: 0x0A) else { return Data(cut) }
        return Data(cut.suffix(from: cut.index(after: line)))
    }

    static func body(app: String, device: String, system: String, game: String, reason: String, language: String, log: Data) -> Data {
        let fields = ["platform": "ios", "app": app, "device": device, "system": system, "game": game, "reason": reason,
                      "language": language, "log": String(decoding: end(of: log), as: UTF8.self)]
        return (try? JSONSerialization.data(withJSONObject: fields)) ?? Data()
    }

    /// The number the server gave to the report.
    static func number(in answer: Data) -> Int? {
        ((try? JSONSerialization.jsonObject(with: answer)) as? [String: Any])?["number"] as? Int
    }
}
