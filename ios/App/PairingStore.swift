import Security
import SwiftUI
import UniformTypeIdentifiers

/// A place in the Keychain that only this app on this iPhone can read.
struct Safe {
    let name: String
    private var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: name, kSecAttrAccount: "this iPhone"] }

    func read() -> Data? {
        var found: CFTypeRef?
        let request = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        return SecItemCopyMatching(request as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    func keep(_ data: Data) -> Bool {
        clear()
        let item = query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func clear() { SecItemDelete(query as CFDictionary) }
}

/// Keeps the key of `PairingKey`.
enum PairingStore {
    private static let safe = Safe(name: "pairing")

    static var hasKey: Bool { read() != nil }
    static func read() -> Data? { safe.read() }
    /// False if this is not a key or it could not be kept.
    static func keep(_ data: Data) -> Bool { PairingKey.isValid(data) && safe.keep(data) }

    /// A computer leaves the key in Documents, where other apps could read it. It moves to the Keychain.
    static func takeIn(from documents: URL) {
        for file in PairingKey.places(in: documents) {
            guard let data = try? Data(contentsOf: file), keep(data) else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }
}

extension View {
    /// Asks for the file with the key; tells whether it was good.
    func keyImporter(isPresented: Binding<Bool>, done: @escaping (Bool) -> Void) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.propertyList, .data]) { result in
            guard case .success(let file) = result else { return }
            let opened = file.startAccessingSecurityScopedResource()
            defer { if opened { file.stopAccessingSecurityScopedResource() } }
            done((try? Data(contentsOf: file)).map(PairingStore.keep) ?? false)
        }
    }
}
