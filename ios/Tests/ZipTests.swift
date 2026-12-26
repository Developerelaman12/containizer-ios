import Foundation

func zipTests() {
    let dir = folder("archives")
    func unpacked(_ data: Data, _ name: String = "a") throws -> URL {
        let target = dir.appendingPathComponent("out " + name, isDirectory: true)
        try? FileManager.default.removeItem(at: target)
        try Zip(put(data, name + ".zip", in: dir)).unpack(to: target)
        return target
    }
    func trouble(_ data: Data) -> Zip.Trouble? {
        do { _ = try unpacked(data, "bad") } catch { return error as? Zip.Trouble }
        return nil
    }
    func text(_ folder: URL, _ path: String) -> String? { try? String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8) }

    /// Larger than one piece of reading and of writing.
    let level = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* $0 >> 7) })
    let story = Data(String(repeating: "Mita ", count: 700_000).utf8)

    test("files come out of an archive as they were") {
        var zip = ZipBuilder()
        zip.add("Game/")
        zip.add("Game/empty.txt")
        zip.add("Game/data/level.bin", level)
        zip.add("Game/data/packed.bin", level, packed: true)
        zip.add("Game/data/story.txt", story, packed: true)
        for data in [zip.done(), zip.done(comment: "PK\u{5}\u{6}, thank you"), zip.done(big: true)] {
            let out = try unpacked(data)
            equal(try Data(contentsOf: out.appendingPathComponent("Game/data/level.bin")), level)
            equal(try Data(contentsOf: out.appendingPathComponent("Game/data/packed.bin")), level)
            equal(try Data(contentsOf: out.appendingPathComponent("Game/data/story.txt")), story)
            equal(text(out, "Game/empty.txt"), "")
        }
        var steps: [Int] = []
        let whole = try Zip(put(zip.done(), "steps.zip", in: dir))
        try whole.unpack(to: dir.appendingPathComponent("steps")) { steps.append($0) }
        equal(steps, steps.sorted())
        equal(steps.last, whole.size)
        equal(whole.size, level.count * 2 + story.count)
    }
    test("sizes above 4 GB and a program before the archive are understood") {
        var zip = ZipBuilder(before: Data("MZ a program that unpacks".utf8))
        zip.add(Data("a.txt".utf8), Data("hello".utf8), big: true)
        equal(text(try unpacked(zip.done()), "a.txt"), "hello")
        var plain = ZipBuilder()
        plain.add("a.txt", Data("hello".utf8))
        equal(text(try unpacked(Data("in front".utf8) + plain.done()), "a.txt"), "hello")
    }
    test("nothing gets out of the folder") {
        var zip = ZipBuilder()
        for name in ["../out.txt", "a/../../out.txt", "a\\..\\..\\out.txt", "/", "__MACOSX/x", "."] { zip.add(name, Data("bad".utf8)) }
        zip.add(Data("link".utf8), Data("/etc/passwd".utf8), mode: 0xa1ff)
        zip.add("/root.txt", Data("1".utf8))
        zip.add("one\\two.txt", Data("2".utf8))
        zip.add("./three.txt", Data("3".utf8))
        let out = try unpacked(zip.done())
        equal(contents(of: out).map(\.lastPathComponent), ["one", "root.txt", "three.txt"])
        equal(text(out, "one/two.txt"), "2")
        equal(contents(of: dir).filter { $0.lastPathComponent == "out.txt" }, [])
    }
    test("a bad archive is refused") {
        var zip = ZipBuilder()
        zip.add("a.bin", level, packed: true)
        zip.add("b.txt", Data("hello".utf8))
        let good = zip.done()
        equal(trouble(good), nil)
        // A download that was not finished.
        equal(trouble(good.prefix(good.count / 2)), .broken)
        equal(trouble(good.dropFirst(100)), .broken)
        equal(trouble(Data()), .broken)
        equal(trouble(Data("hello".utf8)), .broken)
        var changed = good
        changed[1000] ^= 1
        equal(trouble(changed), .broken)
        // Says that it is small, but is not.
        var bomb = ZipBuilder()
        bomb.add(Data("a.txt".utf8), story, packed: true, size: 10)
        equal(trouble(bomb.done()), .broken)
        var closed = ZipBuilder()
        closed.add(Data("a.txt".utf8), Data("secret".utf8), flags: 1)
        equal(trouble(closed.done()), .password)
        var strange = ZipBuilder()
        strange.add("ok.txt")
        strange.add(Data("a.txt".utf8), Data("?".utf8), method: 9)
        equal(trouble(strange.done()), .unknownPacking)
        check(!FileManager.default.fileExists(atPath: dir.path + "/out bad/ok.txt"), "began with an archive that cannot be unpacked whole")
    }
    test("a damaged archive never stops the app") {
        var zip = ZipBuilder()
        zip.add("folder/")
        zip.add("folder/a.txt", Data("hello hello hello".utf8), packed: true)
        zip.add(Data("folder/b.txt".utf8), Data("hello".utf8), big: true)
        var random = SystemRandomNumberGenerator()
        for good in [zip.done(), zip.done(big: true)] {
            for _ in 0..<1500 {
                var bad = good
                for _ in 0..<4 { bad[Int.random(in: 0..<bad.count, using: &random)] = UInt8.random(in: 0...255, using: &random) }
                _ = try? unpacked(bad, "random")
            }
        }
    }
    test("names from old programs are readable") {
        /// Code page 866.
        func dos(_ text: String) -> Data {
            Data(text.unicodeScalars.map { letter in
                switch letter.value {
                case 0x410...0x43f: return UInt8(letter.value - 0x410 + 0x80)
                case 0x440...0x44f: return UInt8(letter.value - 0x440 + 0xe0)
                default: return UInt8(letter.value)
                }
            })
        }
        func read(_ names: Data...) -> [String] { names.map(OldNames(names).read) }
        equal(read(dos("Игра/Привет, мир.exe"), dos("Игра/РЕСУРСЫ/a.dat")), ["Игра/Привет, мир.exe", "Игра/РЕСУРСЫ/a.dat"])
        let japanese = ["ゲーム/データ.dat", "ゲーム/音楽/村.ogg", "Game.exe"].map { $0.data(using: .shiftJIS)! }
        equal(read(japanese[0], japanese[1], japanese[2]), ["ゲーム/データ.dat", "ゲーム/音楽/村.ogg", "Game.exe"])
        equal(read(Data("Игра.exe".utf8), Data("a".utf8)), ["Игра.exe", "a"])
        var zip = ZipBuilder()
        zip.add(dos("Игра/старт.txt"), Data("1".utf8))
        let name = Data("имена.txt".utf8)
        zip.add(Data("?????.txt".utf8), Data("2".utf8), extra: numbers((0x7075, 2), (5 + name.count, 2), (1, 1), (0, 4)) + name)
        let out = try unpacked(zip.done())
        equal(text(out, "Игра/старт.txt"), "1")
        equal(text(out, "имена.txt"), "2")
    }

    let places = Places(documents: folder("Zip Documents"), support: temporary.appendingPathComponent("Zip Support", isDirectory: true))
    func add(_ name: String, _ fill: (inout ZipBuilder) -> Void) throws -> Game {
        var zip = ZipBuilder()
        fill(&zip)
        return try Library.add(Zip(put(zip.done(), "game.zip", in: dir)), name: name, places)
    }
    test("an archive becomes a game") {
        equal(try add("lamp-win") { $0.add("lamp.exe", program(), packed: true) }.exe, "lamp-win/lamp.exe")
        // One more folder around it all.
        equal(try add("lamp_1.0") { $0.add("My Lamp/bin/lamp.exe", program()); $0.add("My Lamp/readme.txt") }.exe, "My Lamp/bin/lamp.exe")
        equal(try add("lamp (1)") { $0.add("Windows/lamp.exe", program()); $0.add("Windows/data.pak") }.exe, "lamp (1)/lamp.exe")
        equal(try add("lamp") { $0.add("My Lamp/Build/lamp.exe", program()) }.folder, "My Lamp 2")
        equal(Library.refresh([], places).count, 4)
    }
    test("an archive without a game leaves nothing behind") {
        let before = contents(of: places.games).count
        do {
            _ = try add("photos") { $0.add("1.jpg"); $0.add("setup.exe", program()) }
            check(false, "photos are taken for a game")
        } catch Library.AddError.noGame {}
        equal(contents(of: places.games).count, before)
        equal(contents(of: places.support).filter { $0.lastPathComponent == "adding" }, [])
    }
}
