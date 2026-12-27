import Foundation

func permissionTests() {
    let now = Date(timeIntervalSince1970: 1_800_000_000), day = 86_400.0
    func envelope(from made: Double, to ends: Double, app: String = "TEAM123456.app.containizer.TEAM123456") -> Data {
        let list: [String: Any] = [
            "UUID": "one", "CreationDate": now.addingTimeInterval(made * day), "ExpirationDate": now.addingTimeInterval(ends * day),
            "Entitlements": ["application-identifier": app, "get-task-allow": true],
        ]
        let text = try! PropertyListSerialization.data(fromPropertyList: list, format: .xml, options: 0)
        return Data([0x30, 0x82, 0x00]) + text + Data([0x00, 0xFF]) + Data("</plist>".utf8)
    }

    test("a permission is read from its envelope") {
        let permission = Permission(envelope(from: -1, to: 6))
        equal(permission?.id, "one")
        equal(permission?.team, "TEAM123456")
        equal(permission?.app, "app.containizer.TEAM123456")
        equal(permission?.ends, now.addingTimeInterval(6 * day))
        equal(permission?.isShort, true)
        equal(Permission(envelope(from: -1, to: 364))?.isShort, false)
        // A part of a larger piece does not begin at zero.
        equal(Permission((Data([1, 2, 3]) + envelope(from: -1, to: 6)).dropFirst(3))?.id, "one")
        for bad in [Data(), Data("<?xml".utf8), Data("</plist><?xml".utf8), envelope(from: 0, to: 7, app: "nothing").prefix(200)] { equal(Permission(bad), nil) }
    }
    test("the sign-in of the installer is taken if it is good for longer") {
        let file = try! Data(contentsOf: URL(fileURLWithPath: "Tests/installer/sign-in.json"))
        let new = SignIn(file)!
        equal(new.apple_id, "me@example.com")
        func old(_ expiry: String, team: String = "TEAM123456") -> SignIn? {
            SignIn(Data(#"{"apple_id": "a", "team": "\#(team)", "token": {"token": "t", "expiry": \#(expiry)}}"#.utf8))
        }
        equal(new.isBetter(than: nil, team: "TEAM123456"), true)
        equal(new.isBetter(than: old("1799999999999"), team: "TEAM123456"), true)
        equal(new.isBetter(than: old("1800000000001"), team: "TEAM123456"), false)
        // The app is signed by another Apple ID now.
        equal(new.isBetter(than: old("1800000000001", team: "OLD"), team: "TEAM123456"), true)
        equal(new.isBetter(than: nil, team: "OTHER"), false)
        equal(SignIn(Data("{}".utf8)) == nil, true)
    }
    test("Apple is asked early, but not all the time") {
        func isTime(_ left: Double, tried hours: Double? = nil) -> Bool {
            RenewalNote(of: "one", until: now.addingTimeInterval(left * day), tried: hours.map { now.addingTimeInterval($0 * 3600) }).isTime(now)
        }
        equal([6.5, 5.1].map { isTime($0) }, [false, false])
        equal([4.9, 0.1, -3].map { isTime($0) }, [true, true, true])
        equal([-1.0, -5.9, -6.1, 5, 48].map { isTime(2, tried: $0) }, [false, false, true, false, true])
    }
    test("days are counted down") {
        func note(_ left: Double) -> RenewalNote { RenewalNote(of: "one", until: now.addingTimeInterval(left * day)) }
        equal([6.9, 1.5, 0.5].map { note($0).days(now) }, [6, 1, 0])
        equal(note(-0.1).days(now), nil)
        equal(note(3).reminder(now), now.addingTimeInterval(2 * day))
        equal(note(0.9).reminder(now), nil)
    }
    test("a note can be read many times") {
        let note = RenewalNote.keep(Places(documents: folder("d"), support: folder("permission")))
        equal(note.read(), nil)
        note.write(RenewalNote(of: "one", until: now, tried: now))
        equal(note.read(), RenewalNote(of: "one", until: now, tried: now))
        equal(note.read()?.of, "one")
    }
    test("Apple's question and the answer are understood on both sides") {
        let text = #"{"way":"device","numbers":[{"id":3,"text":"+996 ••• 12"}],"wrong":null}"#
        equal(try JSONDecoder().decode(AppleQuestion.self, from: Data(text.utf8)), AppleQuestion(way: .device, numbers: [.init(id: 3, text: "+996 ••• 12")], wrong: nil))
        func json(_ answer: AppleAnswer) throws -> String { String(decoding: try JSONEncoder().encode(answer), as: UTF8.self) }
        equal(try json(AppleAnswer()), "{}")
        equal(try json(AppleAnswer(code: "123456")), #"{"code":"123456"}"#)
        equal(try json(AppleAnswer(sms: 3)), #"{"sms":3}"#)
        equal(try json(AppleAnswer(devices: true)), #"{"devices":true}"#)
    }
    test("troubles with Apple have advice") {
        equal(AppleTrouble(4, code: -20101), .refused(-20101))
        equal(AppleTrouble(8, code: 0), .badKey)
        equal([0, 9, -1].map { AppleTrouble($0, code: 0) }, [.other, .other, .other])
        // The second one is what Apple said to an invented name.
        for code in [-20101, -20970, -22406] { check(AppleTrouble.refused(code).advice.contains("пароль"), "a wrong password is not named: \(code)") }
        check(AppleTrouble.refused(-5).advice.contains("-5"), "the code is not shown")
    }
}
