import XCTest

/// Runs the check of the garbage collector with fewer and with all of the repairs. Started by windows.sh.
final class Program: Walk {
    private static let three = "MADEIRA_SUSPEND_LOCK_SAFE MADEIRA_CTX_REFRESH_64 MADEIRA_GETCTX_X18"

    @MainActor func test1None() throws { try run("Stop none", without: "MADEIRA_REAL_SUSPEND " + Self.three) }
    @MainActor func test2Old() throws { try run("Stop old", without: Self.three) }
    @MainActor func test3Fresh() throws { try run("Stop fresh", without: "MADEIRA_SUSPEND_LOCK_SAFE") }
    @MainActor func test4All() throws { try run("Stop all", without: "") }

    @MainActor
    private func run(_ name: String, without names: String) throws {
        try open(arguments: ["-AppleLanguages", "(ru)"], environment: ["TRIAL_UNSET": names])
        try tap(name)
        try tap("Играть")
        let games = try XCTUnwrap(ProcessInfo.processInfo.environment["GAMES"])
        let answer = URL(fileURLWithPath: games).appendingPathComponent(name).appendingPathComponent("stopcheck.txt")
        // The first start also makes the folder of Windows.
        let end = Date() + 240
        while Date() < end {
            sleep(3)
            if let text = try? String(contentsOf: answer, encoding: .utf8), text.contains("deep stack") { break }
        }
        try picture(name)
        XCTAssert(FileManager.default.fileExists(atPath: answer.path), "no answer from \(name)")
    }
}
