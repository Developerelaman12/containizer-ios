import SwiftUI

/// Sends a report, see `CrashReport`. Only when the player has pressed the button.
enum ReportSender {
    /// The number of the report, or nil if it did not arrive.
    static func send(game: String, failure: Failure, details: String, lastTime: Bool) async -> Int? {
        fflush(stderr)
        let file = URL.documentsDirectory.appendingPathComponent(lastTime ? "madeira-log.prev.txt" : "madeira-log.txt")
        let phone = await Phone.read()
        let log = await Task.detached { end(of: file) }.value
        let reason = "\(failure) \(details.prefix { !$0.isNewline })"
        var request = URLRequest(url: CrashReport.address, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = CrashReport.body(app: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", device: model(),
                                    system: phone.system, game: game, reason: reason, language: Language.now == .russian ? "ru" : "en", log: log)
        guard let (answer, reply) = try? await URLSession.shared.upload(for: request, from: body), (reply as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return CrashReport.number(in: answer)
    }

    /// A log can be very long: only its end is read.
    nonisolated private static func end(of file: URL) -> Data {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return Data() }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > UInt64(CrashReport.mostLog) ? size - UInt64(CrashReport.mostLog) : 0)
        return CrashReport.end(of: (try? handle.readToEnd()) ?? Data())
    }

    /// "iPhone14,2"
    private static func model() -> String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}

/// The button under a failure, and what has become of the report.
struct ReportButton: View {
    let send: () async -> Int?
    private enum Stage: Equatable { case ready, going, arrived(Int), lost }
    @State private var stage = Stage.ready

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch stage {
            case .ready, .lost:
                if stage == .lost { Text(tr("Отчёт не дошёл. Проверьте интернет и попробуйте ещё раз.", "The report did not arrive. Check the internet and try again.")).font(.face(.semibold, 13)) }
                Button(tr("Отправить отчёт разработчикам", "Send a report to the makers")) {
                    stage = .going
                    Task { stage = await send().map(Stage.arrived) ?? .lost }
                }
                .buttonStyle(Chip())
                Text(CrashReport.note).font(.face(.regular, 12)).opacity(0.6)
            case .going: Text(tr("Отправляю отчёт…", "Sending the report…")).font(.face(.semibold, 13)).opacity(0.8)
            case .arrived(let number): Text(tr("Спасибо! Отчёт № \(number) получен. Он поможет починить игру.", "Thank you! Report No. \(number) has arrived. It will help to repair the game.")).font(.face(.semibold, 13))
            }
        }
        .padding(.top, 4)
    }
}
