import AVFoundation
import dnssd
import UIKit
import UserNotifications

/// Makes the key without a computer. The iPhone looks for computers in its network, and the app says that it is one.
/// The player confirms this in the settings, with the code that the app shows. See phone-key/src/lib.rs.
@MainActor
final class PhoneKeyMaker {
    /// iOS 27 is the first one that can ask for a pair by itself.
    static var isPossible: Bool { ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)) }
    /// The app must not stay awake forever if the player has forgotten about it.
    private static let patience = Duration.seconds(600)

    private let tell: (KeyStep) -> Void
    private var key: OpaquePointer?
    private var sign: DNSServiceRef?
    private let breath = Breath()
    private var over = false

    init(_ tell: @escaping (KeyStep) -> Void) { self.tell = tell }

    func start() {
        guard let key = phone_key_open("Containizer") else { return end(.failed(tr("iPhone не дал начать. Попробуйте ещё раз", "The iPhone did not let it begin. Try again"))) }
        self.key = key
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        breath.start()
        tell(.waiting)
        let me = Unmanaged.passRetained(self).toOpaque()
        nonisolated(unsafe) let shared = key, context = me
        Thread.detachNewThread {
            let result = phone_key_wait(shared, context, { digits, context in
                let code = String(cString: digits)
                PhoneKeyMaker.hop(context) { $0.show(code) }
            }, { bytes, length, context in
                let key = Data(bytes: bytes, count: length)
                PhoneKeyMaker.hop(context) { $0.keep(key) }
            }, { why, context in
                // Nothing secret is in this text.
                let why = String(cString: why)
                PhoneKeyMaker.hop(context) { $0.refuse(why) }
            })
            PhoneKeyMaker.hop(context) {
                LogStore.shared.log("key on the iPhone: \(result == 0 ? "made" : result == 1 ? "not made" : "stopped")")
                $0.close()
                Unmanaged<PhoneKeyMaker>.fromOpaque(context).release()
            }
        }
        announce(key)
        Task {
            try? await Task.sleep(for: Self.patience)
            end(.failed(tr("Время вышло. Попробуйте ещё раз", "Time is up. Try again")))
        }
    }

    /// The player does not want it any more.
    func stop() {
        over = true
        if let key { phone_key_stop(key) }
    }

    nonisolated private static func hop(_ context: UnsafeMutableRawPointer?, _ work: @escaping @MainActor (PhoneKeyMaker) -> Void) {
        nonisolated(unsafe) let context = context!
        DispatchQueue.main.async {
            MainActor.assumeIsolated { work(Unmanaged<PhoneKeyMaker>.fromOpaque(context).takeUnretainedValue()) }
        }
    }

    // MARK: What happens

    private func show(_ code: String) {
        guard !over else { return }
        tell(.code(code))
        notify(tr("Код для Containizer: \(code)", "Code for Containizer: \(code)"), tr("Введите его в настройках", "Enter it in Settings"))
    }

    private func keep(_ data: Data) {
        guard !over else { return }
        guard PairingStore.keep(data) else { return end(.failed(tr("iPhone не дал сохранить ключ. Попробуйте ещё раз", "The iPhone did not let the key be saved. Try again"))) }
        notify(tr("Ключ готов", "The key is ready"), tr("Вернитесь в Containizer", "Go back to Containizer"))
        end(.made)
    }

    private func refuse(_ why: String) {
        LogStore.shared.log("no pair with the iPhone: \(why)", level: .error)
        end(.failed(tr("Не получилось. Проверьте код и попробуйте ещё раз", "That did not work. Check the code and try again")))
    }

    private func end(_ step: KeyStep) {
        guard !over else { return }
        stop()
        tell(step)
    }

    private func close() {
        if let sign { DNSServiceRefDeallocate(sign) }
        sign = nil
        breath.stop()
        if let key { phone_key_close(key) }
        key = nil
    }

    private func notify(_ title: String, _ text: String) {
        guard UIApplication.shared.applicationState != .active else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        content.sound = .default
        // The next one takes its place.
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "key", content: content, trigger: nil))
    }

    // MARK: The sign in the network

    private func announce(_ key: OpaquePointer) {
        var length: UInt16 = 0
        let record = phone_key_record(key, &length)
        let error = DNSServiceRegister(
            &sign, 0, 0, phone_key_service(key), "_remotepairing-pairable-host._tcp", nil, nil, phone_key_port(key).bigEndian, length, record,
            { _, _, error, _, _, _, context in
                nonisolated(unsafe) let context = context!
                // It is called on the main thread, and only while the sign is there.
                MainActor.assumeIsolated {
                    if error != 0 { Unmanaged<PhoneKeyMaker>.fromOpaque(context).takeUnretainedValue().unheard(error) }
                }
            }, Unmanaged.passUnretained(self).toOpaque())
        guard error == 0, let sign else { return unheard(error) }
        DNSServiceSetDispatchQueue(sign, .main)
    }

    private func unheard(_ error: DNSServiceErrorType) {
        LogStore.shared.log("the iPhone cannot see the app: \(error)", level: .error)
        end(.failed(
            error == DNSServiceErrorType(kDNSServiceErr_PolicyDenied)
                ? tr("Разрешите доступ к локальной сети: «Настройки» → «Приложения» → Containizer", "Allow access to the local network: Settings → Apps → Containizer") : tr("Проверьте, включён ли Wi-Fi, и попробуйте ещё раз", "Check that Wi-Fi is on and try again")))
    }
}

/// iOS stops an app soon after the player leaves it, but not while it plays something. So it plays silence.
@MainActor
private final class Breath {
    private var player: AVAudioPlayer?

    func start() {
        let session = AVAudioSession.sharedInstance()
        // The music of another app goes on.
        try? session.setCategory(.playback, options: .mixWithOthers)
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: Self.silence)
        player?.numberOfLoops = -1
        player?.play()
    }

    func stop() {
        player?.stop()
        player = nil
        // The sounds of the app itself respect the silent mode.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    /// One second of a WAV file: 8000 samples of 16 bits.
    private static let silence: Data = {
        func number(_ value: UInt32, _ size: Int) -> Data { Data((0..<size).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }) }
        let format = number(16, 4) + number(1, 2) + number(1, 2) + number(8000, 4) + number(16000, 4) + number(2, 2) + number(16, 2)
        return Data("RIFF".utf8) + number(16036, 4) + Data("WAVEfmt ".utf8) + format + Data("data".utf8) + number(16000, 4) + Data(count: 16000)
    }()
}
