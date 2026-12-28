import Foundation

/// The languages of the app. It speaks that of the iPhone until the player chooses one on the page of the phone.
enum Language: String, CaseIterable {
    case russian = "ru", english = "en"

    private static let setting = "language"

    /// Everything is written in it from now on.
    static var now = UserDefaults.standard.string(forKey: setting).flatMap(Language.init) ?? of(Locale.preferredLanguages)

    static func choose(_ language: Language) {
        now = language
        UserDefaults.standard.set(language.rawValue, forKey: setting)
    }

    /// Russian where it is commonly understood, English for the rest of the world.
    static func of(_ preferred: [String]) -> Language {
        let first = preferred.first?.prefix { $0.isLetter }.lowercased() ?? ""
        return ["ru", "be", "kk", "ky", "tg", "uz"].contains(first) ? .russian : .english
    }

    /// Each one calls itself by its own name, so that it is found from any other.
    var name: String { self == .russian ? "Русский" : "English" }
    /// How Russian letters sound, for the search among English names.
    static let latin: [Character: String] = Dictionary(uniqueKeysWithValues: zip(
        "абвгдеёжзийклмнопрстуфхцчшщъыьэюя",
        ["a", "b", "v", "g", "d", "e", "e", "zh", "z", "i", "i", "k", "l", "m", "n", "o", "p", "r", "s", "t", "u", "f", "h", "c", "ch", "sh", "sch", "", "y", "", "e", "yu", "ya"]
    ))

    var locale: Locale { Locale(identifier: self == .russian ? "ru_RU" : "en_US") }
}

/// A text in the language of the app. Both stand side by side, so that neither is forgotten when the other one changes.
func tr(_ russian: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    Language.now == .russian ? russian() : english()
}
