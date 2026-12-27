import Foundation

/// The screen that Windows shows to games, described as its maker would do it: every real screen carries such an EDID.
/// The engine leaves it empty. Unreal Engine 4 does not count a screen without it, and a game that takes the first of
/// no screens at all ends itself right at the start.
enum Monitor {
    /// 128 bytes: a screen of 16:9 with one mode, the size of `LaunchPlan.screen` at 60 Hz.
    static let edid: [UInt8] = {
        let (width, height) = LaunchPlan.screen
        // Dots and lines that a cable carries beside the picture, as usual for this size.
        let (wide, front, sync) = (370, 110, 40), (high, below, pulse) = (30, 5, 5)
        let clock = (width + wide) * (height + high) * 60 / 10_000
        func low(_ number: Int) -> UInt8 { UInt8(number & 255) }
        func highs(_ a: Int, _ b: Int) -> UInt8 { UInt8((a >> 8) << 4 | b >> 8) }
        func note(_ kind: UInt8, _ text: [UInt8]) -> [UInt8] { [0, 0, 0, kind, 0] + text + Array(repeating: 0x20, count: 13 - text.count) }
        var bytes: [UInt8] = [0, 255, 255, 255, 255, 255, 255, 0]
        bytes += [0x0e, 0x9a, 1, 0, 0, 0, 0, 0, 1, 36]                      // maker CTZ, model 1, made in 2026
        bytes += [1, 3, 0x80, 16, 9, 120, 0x0a]                              // EDID 1.3, digital, 16x9 cm, usual gamma
        bytes += [0xee, 0x91, 0xa3, 0x54, 0x4c, 0x99, 0x26, 0x0f, 0x50, 0x54] // the colours of sRGB
        bytes += [0, 0, 0] + Array(repeating: 1, count: 16)                  // no other modes
        bytes += [low(clock), low(clock >> 8), low(width), low(wide), highs(width, wide), low(height), low(high), highs(height, high)]
        bytes += [low(front), low(sync), UInt8(below << 4 | pulse), 0, 160, 90, 0, 0, 0, 0x1e]
        bytes += note(0xfc, Array("Containizer\n".utf8))
        bytes += note(0xfd, [30, 120, 30, 140, 15, 0, 10])
        bytes += [0, 0, 0, 0x10] + Array(repeating: 0, count: 14) + [0]     // nothing more to tell, no further parts
        return bytes + [0 &- bytes.reduce(0, &+)]
    }()

    /// Puts the description into `registry`, the file system.reg of the engine. Nil if there is nothing to do.
    static func describe(in registry: Data) -> Data? {
        let key = Data(#"[System\\ControlSet001\\Enum\\DISPLAY\\Default_Monitor\\0000&0000\\Device Parameters]"#.utf8)
        guard let start = registry.range(of: key) else { return nil }
        let end = registry.range(of: Data("\n[".utf8), in: start.upperBound..<registry.endIndex)?.lowerBound ?? registry.endIndex
        guard let empty = registry.range(of: Data("\n\"BAD_EDID\"=hex:\n".utf8), in: start.upperBound..<end) else { return nil }
        var fresh = registry
        fresh.replaceSubrange(empty, with: Data(("\n\"EDID\"=hex:" + edid.map { String(format: "%02x", $0) }.joined(separator: ",") + "\n").utf8))
        return fresh
    }
}
