import Foundation

/// The part of the app that allows translated code talks to iOS itself and explains its troubles in English.
/// This says what the player can do about them.
enum StartTrouble {
    static func advice(_ error: String) -> String {
        let words = " " + error.lowercased() + " "
        func has(_ signs: String...) -> Bool { signs.contains { words.contains($0) } }
        if has("connection reset", "connectionreset", "refused connection", "pairverify", "pair verify", "pairing rejected", "failed to read pairing file") {
            return tr("iPhone не принял ключ. Сделайте новый на компьютере и добавьте его в разделе «Телефон».", "The iPhone did not accept the key. Make a new one on a computer and add it under “Phone”.")
        }
        if has("developer disk image", " ddi ", "cryptex", "mounter", "mounted", "debugserver", "debug proxy") {
            return tr("iPhone не готов к запуску игр. Включите Wi-Fi и попробуйте снова: приложение подготовит его само. Без Wi-Fi это один раз делает компьютер.", "The iPhone is not ready to start games. Turn on Wi-Fi and try again: the app prepares it by itself. Without Wi-Fi a computer has to do it once.")
        }
        if has("helper is missing", "could not be found", "did not start", "extension api") {
            return tr("В приложении не хватает части, которая разрешает запуск. Установите Containizer заново и не убирайте при установке расширения.", "The part of the app that allows games to start is missing. Install Containizer again and do not remove its extensions while installing.")
        }
        if has("connection refused", "timed out", "timedout", "unreachable", "no route", "early eof", "did not attach") {
            return tr("iPhone не ответил. Проверьте, что VPN включён, а мобильный интернет выключен, и попробуйте ещё раз.", "The iPhone did not answer. Check that the VPN is on and mobile data is off, and try again.")
        }
        return tr("iOS не разрешила запуск. Попробуйте ещё раз, а если не поможет, перезагрузите iPhone.", "iOS did not allow the start. Try again, and if that does not help, restart the iPhone.")
    }
}
