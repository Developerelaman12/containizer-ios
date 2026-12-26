import Foundation

/// Asks Apple for a new permission and hands it over to the iPhone, see phone-key/src/apple.rs and install.rs.
@MainActor
final class PhoneSigner: Signer {
    let permissions: [Data]

    init() {
        let helpers = Bundle.main.builtInPlugInsURL.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        var known: Set<String> = []
        permissions = ([Bundle.main.bundleURL] + helpers).compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("embedded.mobileprovision")),
                  let app = Permission(data)?.app, known.insert(app).inserted else { return nil }
            return data
        }
    }

    func signIn(_ appleId: String, _ password: String, team: String, ask: @escaping @MainActor (AppleQuestion) async -> AppleAnswer) async throws -> Data {
        try await Self.call("sign in", ask) { context, done, failed in
            apple_sign_in(appleId, password, team, context, { question, answer, size, context in
                let reply = Call.of(context).wait(for: Data(String(cString: question).utf8))
                guard reply.count < size else { return }
                for (place, byte) in reply.enumerated() { answer[place] = CChar(bitPattern: byte) }
                answer[reply.count] = 0
            }, done, failed)
        }
    }

    func renew(_ permission: Data, with account: Data) async throws -> Data {
        try await Self.call("new permission") { context, done, failed in
            account.withUnsafeBytes { account in
                permission.withUnsafeBytes { old in
                    apple_new_profile(
                        account.bindMemory(to: UInt8.self).baseAddress!, account.count, old.bindMemory(to: UInt8.self).baseAddress!, old.count,
                        "Containizer", context, done, failed)
                }
            }
        }
    }

    func install(_ permission: Data) async throws {
        guard let key = PairingStore.read() else { throw AppleTrouble.badKey }
        let port = await RemotePairingPort.resolve()
        _ = try await Self.call("permission for the iPhone") { context, done, failed in
            key.withUnsafeBytes { key in
                permission.withUnsafeBytes { new in
                    phone_install_profile(
                        key.bindMemory(to: UInt8.self).baseAddress!, key.count, LoopbackProbe.address, port,
                        new.bindMemory(to: UInt8.self).baseAddress!, new.count, context, done, failed)
                }
            }
        }
    }

    // MARK: The library

    /// One call. Everything in it happens on one thread.
    private final class Call: @unchecked Sendable {
        var result: Result<Data, AppleTrouble> = .failure(.other)
        let name: String
        private let ask: (@MainActor (AppleQuestion) async -> AppleAnswer)?

        init(_ name: String, _ ask: (@MainActor (AppleQuestion) async -> AppleAnswer)?) { (self.name, self.ask) = (name, ask) }

        static func of(_ context: UnsafeMutableRawPointer?) -> Call { Unmanaged.fromOpaque(context!).takeUnretainedValue() }

        /// The thread stands still until the player has answered.
        func wait(for question: Data) -> Data {
            guard let ask, let question = try? JSONDecoder().decode(AppleQuestion.self, from: question) else { return Data("{}".utf8) }
            let ready = DispatchSemaphore(value: 0)
            nonisolated(unsafe) var answer = AppleAnswer()
            Task { @MainActor in
                answer = await ask(question)
                ready.signal()
            }
            ready.wait()
            return (try? JSONEncoder().encode(answer)) ?? Data("{}".utf8)
        }
    }

    nonisolated private static func call(
        _ name: String, _ ask: (@MainActor (AppleQuestion) async -> AppleAnswer)? = nil,
        _ work: @escaping @Sendable (UnsafeMutableRawPointer, @escaping PhoneDone, @escaping PhoneFailed) -> Void
    ) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                let call = Call(name, ask)
                work(Unmanaged.passUnretained(call).toOpaque(), { bytes, length, context in
                    Call.of(context).result = .success(Data(bytes: bytes, count: length))
                }, { trouble, code, words, context in
                    let call = Call.of(context)
                    call.result = .failure(AppleTrouble(Int(trouble), code: Int(code)))
                    LogStore.shared.log("\(call.name): trouble \(trouble), code \(code): \(String(cString: words))", level: .error)
                })
                if case .success = call.result { LogStore.shared.log("\(name): done", level: .success) }
                continuation.resume(with: call.result)
            }
            // The usual one is small for the arithmetic of the sign-in.
            thread.stackSize = 4 << 20
            thread.start()
        }
    }
}
