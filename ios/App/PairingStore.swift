import Security
import SwiftUI
import UniformTypeIdentifiers

/// Keeps the key of `PairingKey` where only this app on this iPhone can read it.
enum PairingStore {
    private static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "pairing", kSecAttrAccount: "this iPhone"]

    static var hasKey: Bool { read() != nil }

    static func read() -> Data? {
        var found: CFTypeRef?
        let request = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        return SecItemCopyMatching(request as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    /// False if this is not a key or it could not be kept.
    static func keep(_ data: Data) -> Bool {
        guard PairingKey.isValid(data) else { return false }
        SecItemDelete(query as CFDictionary)
        let item = query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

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
