import Observation
import SwiftUI
import UserNotifications

/// Gets a new permission of Apple and gives it to the iPhone.
@MainActor
protocol Signer {
    /// What lies inside the app. There is a second one if the helper of the engine was signed apart from the app.
    var permissions: [Data] { get }
    /// Gives what to keep instead of the password. `team` is the one that has signed the app.
    func signIn(_ appleId: String, _ password: String, team: String, ask: @escaping @MainActor (AppleQuestion) async -> AppleAnswer) async throws -> Data
    /// Needs the internet, but not the VPN.
    func renew(_ permission: Data, with account: Data) async throws -> Data
    /// Needs the VPN, but not the internet.
    func install(_ permission: Data) async throws
}

/// Keeps the app from running out. When there are only a few days left it asks Apple for a new permission, and gives it to
/// the iPhone as soon as the iPhone can reach itself. Without Wi-Fi these are different moments: a new permission waits then
/// for the next game.
@MainActor @Observable
final class Renewal {
    private(set) var note: RenewalNote?
    private(set) var appleId: String?
    /// Apple is being asked.
    private(set) var asking = false
    /// The iPhone is getting it.
    private(set) var handing = false
    private(set) var trouble: AppleTrouble?
    /// The new permission is here, but the iPhone does not have it yet.
    private(set) var waits = false
    /// A game is on the screen. The way to the iPhone belongs to it then.
    @ObservationIgnored var hold = false
    /// One failure is enough: every game would have to wait for the next one.
    @ObservationIgnored private var unwanted = false

    let signer: any Signer
    private let engine: any Engine
    private let safe = Safe(name: "apple id")
    private let notes: Note<RenewalNote>
    private let waiting: Note<[Data]>
    private let own: Permission?

    init(signer: any Signer, engine: any Engine, places: Places) {
        (self.signer, self.engine) = (signer, engine)
        notes = RenewalNote.keep(places)
        waiting = Note(file: places.support.appendingPathComponent("new-permission.json"))
        own = signer.permissions.first.flatMap(Permission.init).flatMap { $0.isShort ? $0 : nil }
        guard let own else { return }
        let ends = signer.permissions.compactMap { Permission($0)?.ends }.min() ?? own.ends
        note = notes.read().flatMap { $0.of == own.id ? $0 : nil } ?? RenewalNote(of: own.id, until: ends)
        // What was for another installation is not needed.
        if let until = Self.end(waiting.read()), until > note?.until ?? ends { waits = true } else { waiting.clear() }
        takeIn(from: SignIn.left(in: places), team: own.team)
        appleId = safe.read().flatMap(SignIn.init)?.apple_id
    }

    /// The installer has signed in a moment ago, so the player need not do it again.
    private func takeIn(from file: URL, team: String) {
        guard let left = try? Data(contentsOf: file) else { return }
        if let new = SignIn(left), new.isBetter(than: safe.read().flatMap(SignIn.init), team: team) { _ = safe.keep(left) }
        try? FileManager.default.removeItem(at: file)
    }

    /// The app is on the screen.
    func look() async {
        guard !hold, let note, appleId != nil else { return }
        // Not on the first day, when the player has had enough questions. iOS asks only once.
        if note.isTime(Date()) { allowReminders() }
        if waits || note.isTime(Date()) && trouble != .signInAgain { await renew() }
        remind()
    }

    func renew() async {
        guard !asking, !handing, let note, let account = safe.read() else { return }
        trouble = nil
        // Yesterday's one would lose a day.
        if !waits || (waiting.read()?.first.flatMap(Permission.init)?.made ?? .distantPast).timeIntervalSinceNow < -86_400 {
            asking = true
            do {
                var new: [Data] = []
                for permission in signer.permissions { new.append(try await signer.renew(permission, with: account)) }
                waiting.write(new)
                waits = true
            } catch {
                trouble = error as? AppleTrouble ?? .other
                self.note?.tried = Date()
                keep(self.note ?? note)
            }
            asking = false
        }
        if waits, !hold, await engine.connection() == .ready, !hold { await handOver() }
    }

    /// Only when the iPhone can reach itself. A game waits for it, because the engine needs the same way.
    func handOver() async {
        while handing { try? await Task.sleep(for: .milliseconds(100)) }
        guard waits, !unwanted, let new = waiting.read(), let own, let until = Self.end(new) else { return }
        handing = true
        do {
            for permission in new { try await signer.install(permission) }
            waiting.clear()
            waits = false
            trouble = nil
            keep(RenewalNote(of: own.id, until: until))
            remind()
        } catch {
            unwanted = true
            // It stays and gets another chance when the app is opened the next time.
            if error as? AppleTrouble != .noAnswer { trouble = error as? AppleTrouble ?? .other }
        }
        handing = false
    }

    /// The player presses the button themselves.
    func renewNow() {
        unwanted = false
        Task { await renew() }
    }

    func signedIn(_ account: Data) {
        guard safe.keep(account) else { return trouble = .other }
        appleId = SignIn(account)?.apple_id
        allowReminders()
        // At once: so the player sees that it works.
        renewNow()
    }

    func signOut() {
        safe.clear()
        waiting.clear()
        (appleId, waits, trouble) = (nil, false, nil)
    }

    var team: String { own?.team ?? "" }

    /// Said once when the app opens, if it is about to run out.
    var warning: String? {
        guard let days = note?.days(Date()), days < 2 else { return nil }
        let when = days == 0 ? tr("меньше чем через сутки", "in less than a day") : tr("завтра", "tomorrow")
        return tr("Containizer перестанет открываться \(when). Продлите его: «Телефон»", "Containizer stops opening \(when). Renew it under “Phone”")
    }

    private func keep(_ new: RenewalNote) {
        note = new
        notes.write(new)
    }

    private func remind() {
        let center = UNUserNotificationCenter.current()
        guard let day = note?.reminder(Date()) else { return center.removePendingNotificationRequests(withIdentifiers: ["renewal"]) }
        let content = UNMutableNotificationContent()
        content.title = tr("Containizer пора продлить", "Time to renew Containizer")
        content.body = tr("Откройте его с включённым VPN. Иначе завтра он перестанет открываться.", "Open it with the VPN on. Otherwise it stops opening tomorrow.")
        content.sound = .default
        // The next one takes its place.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: day.timeIntervalSinceNow, repeats: false)
        center.add(UNNotificationRequest(identifier: "renewal", content: content, trigger: trigger))
    }

    private static func end(_ permissions: [Data]?) -> Date? { permissions?.compactMap { Permission($0)?.ends }.min() }

    private func allowReminders() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
}
