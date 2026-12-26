import Foundation

/// The part of the app that allows translated code talks to iOS itself and explains its troubles in English.
/// This says what the player can do about them.
enum StartTrouble {
    static func advice(_ error: String) -> String {
        let words = " " + error.lowercased() + " "
        func has(_ signs: String...) -> Bool { signs.contains { words.contains($0) } }
        if has("connection reset", "connectionreset", "refused connection", "pairverify", "pair verify", "pairing rejected", "failed to read pairing file") {
            return "iPhone не принял ключ. Сделайте новый на компьютере и добавьте его в разделе «Телефон»."
        }
        if has("developer disk image", " ddi ", "cryptex", "mounter", "mounted", "debugserver", "debug proxy") {
            return "iPhone не готов к запуску игр. Включите Wi-Fi и попробуйте снова: приложение подготовит его само. Без Wi-Fi это один раз делает компьютер."
        }
        if has("helper is missing", "could not be found", "did not start", "extension api") {
            return "В приложении не хватает части, которая разрешает запуск. Установите Containizer заново и не убирайте при установке расширения."
        }
        if has("connection refused", "timed out", "timedout", "unreachable", "no route", "early eof", "did not attach") {
            return "iPhone не ответил. Проверьте, что VPN включён, а мобильный интернет выключен, и попробуйте ещё раз."
        }
        return "iOS не разрешила запуск. Попробуйте ещё раз, а если не поможет, перезагрузите iPhone."
    }
}
