import Foundation

func messagesTests() {
    test("leaving a game is not a failure") {
        equal(Failure.of(code: 0, log: "", shown: true), nil)
        equal(Failure.of(code: 1, log: "err: something small", shown: true), nil)
        equal(Failure.of(code: nil, log: "", shown: true), nil)
    }
    test("a crash in the middle of a game is noticed") {
        equal(Failure.of(code: 0xC000_0005, log: "", shown: true), .crashed)
        equal(Failure.of(code: 5, log: "wine: Unhandled page fault on read access", shown: true), .crashed)
        equal(Failure.of(code: 0xC000_0017, log: "", shown: true), .memory)
        equal(Failure.of(code: 3, log: "wine: Unhandled exception\nDXGI_ERROR_DEVICE_REMOVED", shown: true), .graphics)
    }
    test("a missing library is named") {
        let end = " (which is needed by L\"C:\\\\Games\\\\a.exe\") not found\n0024:err:module:loader_init Importing dlls failed"
        equal(Failure.of(code: 53, log: "0024:err:module:import_dll Library MSVCP140.dll" + end, shown: false), .missingFile("MSVCP140.dll"))
        equal(Failure.of(code: 53, log: "0024:err:module:import_dll Library L\"a b.dll\"" + end, shown: false), .missingFile("b.dll"))
    }
    test("a game without a picture has not started") {
        equal(Failure.of(code: 0, log: "", shown: false), .noPicture)
        equal(Failure.of(code: 1, log: "", shown: false), .notStarted)
        equal(Failure.of(code: 1, log: "write: No space left on device", shown: false), .noSpace)
    }
    test("a note is told once") {
        let note = RunningNote.keep(Places(documents: folder("d"), support: folder("s")))
        equal(note.take(), nil)
        note.write(RunningNote(folder: "a", shown: true, away: false))
        equal(note.take()?.shown, true)
        equal(note.take(), nil)
    }
    test("a game starts by itself only soon after it was asked for") {
        let now = Date()
        check(NextStart(folder: "a", asked: now.addingTimeInterval(-60)).isFresh(now), "old after a minute")
        check(!NextStart(folder: "a", asked: now.addingTimeInterval(-6000)).isFresh(now), "fresh after an hour")
        check(!NextStart(folder: "a", asked: now.addingTimeInterval(60)).isFresh(now), "asked in the future")
    }
    test("only a whole key is taken") {
        func key(_ secret: Int) -> Data {
            let plist: [String: Any] = ["public_key": Data(count: 32), "private_key": Data(count: secret), "identifier": "x"]
            return try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        }
        check(PairingKey.isValid(key(32)), "a good key is refused")
        check(!PairingKey.isValid(key(31)), "a short key is taken")
        check(!PairingKey.isValid(Data("hello".utf8)), "text is taken")
    }

    test("a way back to the iPhone is told from none") {
        check(Loopback.works("127.0.0.1"), "a door of the same computer is not found")
        // Nobody has this address, see RFC 5737.
        let started = Date()
        check(!Loopback.works("192.0.2.1", within: 0.2), "a way that leads nowhere is taken")
        check(Date().timeIntervalSince(started) < 1, "it takes too long")
        check(!Loopback.works("nonsense"), "nonsense is taken")
    }
    test("the VPN is set up once") {
        check(ClashMi.next(installed: false, worked: true) == .download, "it is switched on though it is not there")
        check(ClashMi.next(installed: true, worked: false) == .settings, "it is switched on without settings")
        check(ClashMi.next(installed: true, worked: true) == .on, "it is set up again")
        let link = URLComponents(url: ClashMi.settings, resolvingAgainstBaseURL: false)
        let file = link?.queryItems?.first { $0.name == "url" }?.value ?? ""
        check(file.hasSuffix("/ios/Config/clash-mi.yaml"), "\(file) is not the file of the settings")
        let settings = try String(contentsOfFile: "Config/clash-mi.yaml", encoding: .utf8)
        check(settings.contains("- \(Loopback.address)\n"), "the settings are for another address")
    }

    test("troubles of the start are explained") {
        func says(_ error: String, _ word: String, line: Int = #line) {
            check(StartTrouble.advice(error).contains(word), "\(error) gives \(StartTrouble.advice(error))", line: line)
        }
        // A key that was refused also breaks the connection, and an unprepared iPhone also times out.
        says("RemotePairing: Connection reset by peer (os error 54)", "ключ")
        says("Pair verify failed", "ключ")
        says("failed to install DDI cryptex: timed out", "Wi-Fi")
        says("Failed to download Developer Disk Image: Вероятно, соединение с интернетом прервано.", "Wi-Fi")
        says("Failed while adding a packet: SYN timed out", "VPN")
        says("The Developer Disk Image is not mounted: timed out", "Wi-Fi")
        says("Madeira's JIT helper is missing from this installation.", "заново")
        says("StikDebug did not attach to Madeira within 90 seconds.", "VPN")
        says("Connection refused (os error 61)", "VPN")
        says("an address that was hidden", "ещё раз")
    }

    test("the app speaks the language of the phone") {
        equal(Language.of(["ru-KG", "en-US"]), .russian)
        equal(Language.of(["ky"]), .russian)
        equal(Language.of(["en-GB"]), .english)
        equal(Language.of(["de_DE", "ru"]), .english)
        equal(Language.of([]), .english)
    }
    test("no Russian is left in English") {
        Language.now = .english
        defer { Language.now = .russian }
        let failures: [Failure] = [.filesGone, .missingFile("a.dll"), .noSpace, .memory, .graphics, .noPicture, .notStarted, .crashed, .closedBySystem]
        let troubles: [AppleTrouble] = [.other, .stopped, .noAnswer, .refused(1), .refused(-20101), .refused(-20209), .otherAppleId, .signInAgain, .installAgain, .badKey]
        let starts = ["pair verify", "cryptex", "helper is missing", "timed out", ""]
        var texts = Issue.allCases.map(\.text) + failures.flatMap { [$0.title, $0.advice] } + [Failure.cured] + troubles.map(\.advice)
        texts += starts.map(StartTrouble.advice) + [true, false].map(PairingKey.advice) + [verdict([]), verdict([.starter]), verdict([.antiCheat])]
        for section in Keys.sections { texts += [section.title] + section.codes.map(Keys.name) }
        for text in texts { check(!text.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) }, "\(text) is Russian") }
    }

    let phone = Phone(chip: "A15", system: "26.7", version: 26, ramGb: 6, addressesGb: 63, strongGraphics: true)
    let game = GameReport(architecture: .x64, engine: nil, graphicsApi: .d3d11, findings: [])
    test("a suitable game and phone have no issues") {
        equal(forecast(game, on: phone), [])
        equal(verdict([]), "Препятствий не найдено")
    }
    test("obstacles come before doubts") {
        var hard = game
        hard.graphicsApi = .d3d12
        hard.findings = [.graphicsMod, .antiCheat]
        equal(forecast(hard, on: phone), [.antiCheat, .directX12, .graphicsMod])
        equal(verdict([.antiCheat, .directX12]), "Скорее всего, не запустится")
        equal(verdict([.directX12]), "Возможны проблемы")
        equal(verdict([.archive, .lowMemory]), "Это архив, а не игра")
    }
    test("a weak phone is reported") {
        let weak = Phone(chip: "A12", system: "18.0", version: 18, ramGb: 4, addressesGb: 17, strongGraphics: false)
        equal(forecast(game, on: weak), [.oldSystem, .fewAddresses, .lowMemory, .weakGraphics])
    }
}
