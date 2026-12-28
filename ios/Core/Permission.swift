import Foundation

/// Apple allows an app to open only until a certain day. With a free Apple ID that is a week, then it needs a new permission.
/// The first one lies inside the app, later ones only in the iPhone itself.
struct Permission: Equatable {
    let id: String
    let made, ends: Date
    /// Who has signed the app.
    let team: String
    /// The name of the app at Apple.
    let app: String

    /// It is a list inside a signed envelope.
    init?(_ envelope: Data) {
        guard let start = envelope.range(of: Data("<?xml".utf8)),
              let end = envelope.range(of: Data("</plist>".utf8), in: start.lowerBound..<envelope.endIndex),
              let list = try? PropertyListSerialization.propertyList(from: envelope[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
              let id = list["UUID"] as? String, let made = list["CreationDate"] as? Date, let ends = list["ExpirationDate"] as? Date,
              let rights = list["Entitlements"] as? [String: Any], let name = rights["application-identifier"] as? String,
              let dot = name.firstIndex(of: ".")
        else { return nil }
        (self.id, self.made, self.ends) = (id, made, ends)
        (team, app) = (String(name[..<dot]), String(name[name.index(after: dot)...]))
    }

    /// Of a free Apple ID. Paid ones last a year.
    var isShort: Bool { ends.timeIntervalSince(made) < 8 * 86_400 }
}

/// What stays after signing in with the Apple ID: a pass, not the password. Made by phone-key/src/apple.rs, or left here by the
/// installer (Installer/containizer.py), which has just asked the player.
struct SignIn: Decodable {
    struct Pass: Decodable { let expiry: UInt64 }
    let apple_id, team: String
    let token: Pass

    init?(_ data: Data) {
        guard let read = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = read
    }

    static func left(in places: Places) -> URL { places.support.appendingPathComponent("apple-account.json") }

    /// Another Apple ID than the one that has signed the app could not renew it.
    func isBetter(than old: SignIn?, team: String) -> Bool {
        guard self.team == team else { return false }
        guard let old, old.team == team else { return true }
        return token.expiry > old.token.expiry
    }
}

/// What the app remembers about its permission.
struct RenewalNote: Codable, Equatable {
    /// The permission inside the app. After a new installation it is another one, and nothing of this counts any more.
    let of: String
    var until: Date
    /// When Apple was asked in vain.
    var tried: Date?

    static func keep(_ places: Places) -> Note<RenewalNote> { Note(file: places.support.appendingPathComponent("permission.json")) }

    /// Early enough for a player who does not open the app every day.
    func isTime(_ now: Date) -> Bool {
        guard until.timeIntervalSince(now) < 5 * 86_400 else { return false }
        // The clock of the phone may have been wrong at that time.
        return tried.map { abs(now.timeIntervalSince($0)) > 6 * 3600 } ?? true
    }

    /// Full days until the app does not open any more. Nil if it should not open already: somebody else has renewed it.
    func days(_ now: Date) -> Int? { until > now ? Int(until.timeIntervalSince(now) / 86_400) : nil }

    /// When to remind the player, who may have forgotten the app.
    func reminder(_ now: Date) -> Date? {
        let day = until.addingTimeInterval(-86_400)
        return day > now ? day : nil
    }
}

/// Apple wants a code before it lets somebody in. The names are those of phone-key/src/apple.rs.
struct AppleQuestion: Codable, Equatable {
    enum Way: String, Codable {
        /// It is on the screens of the player's devices.
        case device
        /// It was sent to a number.
        case sms
        /// Neither has worked.
        case choose
    }

    struct Number: Codable, Equatable {
        let id: Int
        let text: String
    }

    let way: Way
    let numbers: [Number]
    /// Why Apple did not take the last code.
    let wrong: String?
}

/// Empty if the player has given up.
struct AppleAnswer: Codable, Equatable {
    var code: String?
    /// To which number a new code must go.
    var sms: Int?
    var devices: Bool?
}

/// Why there is no new permission. The numbers are those of PhoneKey.h.
enum AppleTrouble: Error, Equatable {
    case other, stopped, noAnswer, refused(Int), otherAppleId, signInAgain, installAgain, badKey

    init(_ number: Int, code: Int) {
        let known: [AppleTrouble] = [.other, .stopped, .noAnswer, .refused(code), .otherAppleId, .signInAgain, .installAgain, .badKey]
        self = known.indices.contains(number - 1) ? known[number - 1] : .other
    }

    var advice: String {
        switch self {
        case .stopped: return ""
        case .noAnswer: return tr("Apple не отвечает. Проверьте интернет и попробуйте ещё раз.", "Apple does not answer. Check the internet and try again.")
        case .refused(-20101), .refused(-20970), .refused(-22406): return tr("Неверный Apple ID или пароль.", "Wrong Apple ID or password.")
        case .refused(-20209): return tr("Apple заблокировала этот Apple ID. Разблокируйте его на сайте iforgot.apple.com.", "Apple has locked this Apple ID. Unlock it at iforgot.apple.com.")
        case .refused(let code): return tr("Apple отказала, код \(code). Попробуйте позже.", "Apple refused, code \(code). Try later.")
        case .otherAppleId: return tr("Программу ставили с другим Apple ID. Войдите в тот, с которым её устанавливали.", "The app was installed with another Apple ID. Sign in with that one.")
        case .signInAgain: return tr("Apple просит войти ещё раз.", "Apple asks you to sign in again.")
        case .installAgain: return tr("Эту копию продлить нельзя. Установите Containizer ещё раз поверх неё, игры останутся.", "This copy cannot be renewed. Install Containizer again over it, your games stay.")
        case .badKey: return tr("iPhone больше не принимает ключ для запуска. Сделайте новый.", "The iPhone no longer accepts the key for starting games. Make a new one.")
        case .other: return tr("Не получилось. Попробуйте ещё раз.", "That did not work. Try again.")
        }
    }
}
