import Foundation

func monitorTests() {
    test("the screen of Windows has the description that a real one has") {
        let edid = Monitor.edid
        equal(edid.count, 128)
        equal(edid.reduce(0, &+), 0)
        // So Unreal Engine reads the size.
        equal(Int(edid[58] >> 4) << 8 | Int(edid[56]), LaunchPlan.screen.width)
        equal(Int(edid[61] >> 4) << 8 | Int(edid[59]), LaunchPlan.screen.height)
        // Checked with edid-decode.
        equal(edid.map { String(format: "%02x", $0) }.joined(), "00ffffffffffff000e9a01000000000001240103801009780aee91a3544c99260f505400000001010101010101010101010101010101011d007251d01e206e28"
            + "5500a05a0000001e000000fc00436f6e7461696e697a65720a20000000fd001e781e8c0f000a2020202020200000001000000000000000000000000000000011")
    }
    test("the description goes to the screen and nowhere else, once") {
        let screen = #"[System\\ControlSet001\\Enum\\DISPLAY\\Default_Monitor\\0000&0000\\Device Parameters] 1777283326"# + "\n#time=1dcd62b0a66295e\n"
        let other = "[Software\\\\A] 1\n\"BAD_EDID\"=hex:\n\n", after = "\n[Software\\\\B] 1\n\"BAD_EDID\"=hex:\n"
        let before = other + screen + "\"BAD_EDID\"=hex:\n" + after
        let fresh = Monitor.describe(in: Data(before.utf8)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        equal(fresh.hasPrefix(other + screen + "\"EDID\"=hex:00,ff,ff"), true)
        equal(fresh.hasSuffix(",11\n" + after), true)
        equal(Monitor.describe(in: Data(fresh.utf8)), nil)
        equal(Monitor.describe(in: Data((screen + after).utf8)), nil)
        equal(Monitor.describe(in: Data((other + after).utf8)), nil)
        equal(Monitor.describe(in: Data()), nil)
    }
}
