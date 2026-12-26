import Foundation

/// The key that lets this iPhone allow translated code to itself. It is made once, by a computer or by an iPhone with iOS 27.
/// Whoever has it can control the iPhone, so it is kept only in the Keychain and is never shown or logged.
enum PairingKey {
    static func isValid(_ data: Data) -> Bool {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let open = plist["public_key"] as? Data, let secret = plist["private_key"] as? Data, let name = plist["identifier"] as? String
        else { return false }
        return open.count == 32 && secret.count == 32 && !name.isEmpty
    }

    static func advice(phoneMakesIt: Bool) -> String {
        phoneMakesIt
            ? "iPhone сделает его сам, это нужно один раз. Компьютер не понадобится."
            : "Его один раз делает компьютер, к которому подключён iPhone. С iOS 27 компьютер не нужен: iPhone сделает ключ сам."
    }

    /// Where programs on a computer leave the key for an app.
    static func places(in documents: URL) -> [URL] {
        let names = ["pairingFile.plist", "rp_pairing_file.plist", "ALTPairingFile.mobiledevicepairing"]
        return [documents, documents.appendingPathComponent("StikJIT")].flatMap { folder in names.map(folder.appendingPathComponent) }
    }
}
