import Foundation

func crashReportTests() {
    test("a report holds what the server asks for and only the end of a long log") {
        let log = Data((String(repeating: "a long line of the log\n", count: 100) + "the last line\n").utf8)
        equal(String(decoding: CrashReport.end(of: log, most: 30), as: UTF8.self), "the last line\n")
        equal(CrashReport.end(of: log, most: 1_000_000), log)
        equal(CrashReport.end(of: Data("no end of line".utf8), most: 5), Data("f line".utf8.suffix(5)))
        let body = CrashReport.body(app: "0.10", device: "iPhone14,2", system: "27.3.1", game: "Игра \"А\"", reason: "memory", language: "ru", log: Data([0x6F, 0x6B, 0xFF, 0x0A]))
        let fields = (try JSONSerialization.jsonObject(with: body)) as? [String: String] ?? [:]
        equal(fields["platform"], "ios")
        equal(fields["game"], "Игра \"А\"")
        equal(fields["device"], "iPhone14,2")
        // Bytes that are no text do not stop a report.
        equal(fields["log"], "ok\u{FFFD}\n")
        equal(Set(fields.keys), ["platform", "app", "device", "system", "game", "reason", "language", "log"])
        equal(CrashReport.number(in: Data("{\"number\": 12}".utf8)), 12)
        equal(CrashReport.number(in: Data("too many".utf8)), nil)
    }
}
