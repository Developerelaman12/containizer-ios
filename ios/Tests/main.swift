import Foundation

// A small set of checks that needs no Xcode: see run.sh.
// They name Russian texts, whatever the computer speaks.
Language.now = .russian
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    if !ok { failures += 1; print("FAILED line \(line): \(what())") }
}
func equal<T: Equatable>(_ a: T, _ b: T, line: Int = #line) { check(a == b, "\(a) is not \(b)", line: line) }
func test(_ name: String, _ body: () throws -> Void) {
    let before = failures
    do { try body() } catch { failures += 1; print("FAILED \(name): \(error)") }
    print(failures == before ? "ok   \(name)" : "BAD  \(name)")
}

let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("containizer-tests-\(getpid())", isDirectory: true)
try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)

func folder(_ name: String) -> URL {
    let url = temporary.appendingPathComponent(name, isDirectory: true)
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@discardableResult
func put(_ data: Data = Data(), _ path: String, in folder: URL) -> URL {
    let url = folder.appendingPathComponent(path)
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! data.write(to: url)
    return url
}

careTests()
fullnessTests()
catalogueTests()
shopPageTests()
controlsTests()
crashReportTests()
gamesTests()
messagesTests()
monitorTests()
nightTests()
permissionTests()
serverRepairsTests()
unrealTests()
zipTests()
if CommandLine.arguments.count > 1 {
    // Real games, if there are any at hand.
    for path in CommandLine.arguments.dropFirst() {
        var folder = URL(fileURLWithPath: path, isDirectory: true)
        if path.hasSuffix(".zip") {
            let places = Places(documents: temporary.appendingPathComponent("Unpacked"), support: temporary)
            let zip = try Zip(URL(fileURLWithPath: path)), start = Date()
            folder = places.games.appendingPathComponent(try Library.add(zip, name: folder.deletingPathExtension().lastPathComponent, places).folder, isDirectory: true)
            print("\(zip.size >> 20) MB unpacked in \(Int(Date().timeIntervalSince(start))) seconds")
        }
        let game = try Library.describe(folder)
        print("\(path): \(game.map { "\($0.title) | \($0.exe) | \($0.report)" } ?? "no game")")
        if let game {
            let exe = folder.deletingLastPathComponent().appendingPathComponent(game.exe)
            print("  icon: \(try PeFile.icon(exe)?.count ?? 0) bytes; settings: \(LaunchPlan(game).settings)")
        }
    }
}
try? FileManager.default.removeItem(at: temporary)
print(failures == 0 ? "All checks passed" : "\(failures) checks failed")
exit(failures == 0 ? 0 : 1)
