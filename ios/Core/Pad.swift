import Foundation

/// What a button presses: codes of Windows for keys and mouse buttons, own numbers for the rest.
enum Keys {
    static let leftButton = 0x01, rightButton = 0x02, middleButton = 0x04
    static let shift = 0x10, escape = 0x1B, space = 0x20
    static let arrowLeft = 0x25, arrowUp = 0x26, arrowRight = 0x27, arrowDown = 0x28
    static let wheelUp = 0x100, wheelDown = 0x101
    static let stickWasd = 0x110, stickArrows = 0x111
    /// A click with the left button at a place of the picture that the player has chosen.
    static let spot = 0x120

    static func isStick(_ code: Int) -> Bool { code == stickWasd || code == stickArrows }
    static func letter(_ c: Character) -> Int { Int(c.asciiValue!) }

    /// Everything that a button may press, for the list to choose from.
    static var sections: [(title: String, codes: [Int])] { [
        // Space, Enter, Tab, Shift, Ctrl, Alt, Esc, Backspace.
        (tr("Частые", "Common"), [space, 0x0D, 0x09, shift, 0x11, 0x12, escape, 0x08]),
        (tr("Мышь", "Mouse"), [leftButton, rightButton, middleButton, spot, wheelUp, wheelDown]),
        (tr("Ходьба (стик)", "Walking (stick)"), [stickWasd, stickArrows]),
        (tr("Буквы", "Letters"), Array(0x41...0x5A)),
        (tr("Цифры", "Digits"), Array(0x31...0x39) + [0x30]),
        (tr("Стрелки", "Arrows"), [arrowUp, arrowDown, arrowLeft, arrowRight]),
        ("F1–F12", Array(0x70...0x7B)),
    ] }

    /// Short enough for a button on the screen.
    static func name(_ code: Int) -> String {
        switch code {
        case leftButton: return tr("ЛКМ", "LMB")
        case rightButton: return tr("ПКМ", "RMB")
        case middleButton: return tr("СКМ", "MMB")
        case wheelUp: return tr("Колесо ↑", "Wheel ↑")
        case wheelDown: return tr("Колесо ↓", "Wheel ↓")
        case spot: return tr("В точку", "Spot")
        case stickWasd: return "WASD"
        case stickArrows: return tr("Стрелки", "Arrows")
        case space: return tr("Пробел", "Space")
        case arrowUp: return "↑"
        case arrowDown: return "↓"
        case arrowLeft: return "←"
        case arrowRight: return "→"
        case 0x08: return "Backspace"
        case 0x09: return "Tab"
        case 0x0D: return "Enter"
        case shift: return "Shift"
        case 0x11: return "Ctrl"
        case 0x12: return "Alt"
        case escape: return "Esc"
        case 0x70...0x7B: return "F\(code - 0x6F)"
        default: return String(UnicodeScalar(UInt8(code & 0xFF)))
        }
    }
}

/// What a finger on the picture does.
enum Touch: String, Codable {
    /// The pointer is under the finger: menus, visual novels, strategies.
    case pointer
    /// Dragging turns the camera, a tap clicks: games seen from the eyes or the back of a hero.
    case camera
    /// The pointer goes above the finger, and the click comes when the finger leaves: small buttons that a finger hides.
    case aim
}

/// One control on the screen. The center is counted in points from the nearest sides, so the layout also fits
/// another screen: `x` from the left side or, if negative, from the right one; `y` from the top or, if negative, from the bottom.
struct Pad: Codable, Equatable {
    var key: Int
    var x, y, radius: Double
    /// Shown only while fingers work this way; nil means always.
    var only: Touch?
    /// Where a button of `Keys.spot` clicks, 0...1 over the picture; the middle until the player has chosen.
    var spotX, spotY: Double?

    init(_ key: Int, _ x: Double, _ y: Double, _ radius: Double, _ only: Touch? = nil) {
        (self.key, self.x, self.y, self.radius, self.only) = (key, x, y, radius, only)
    }

    /// Under the thumbs of a game seen from the eyes of a hero. What menus do not need appears only while the camera turns.
    static let standard = [
        Pad(Keys.stickWasd, 92, -92, 72, .camera),
        Pad(Keys.shift, 192, -46, 26, .camera),
        Pad(Keys.leftButton, -64, -84, 40, .camera),
        Pad(Keys.letter("E"), -142, -132, 32, .camera),
        Pad(Keys.space, -152, -54, 32),
        Pad(Keys.rightButton, -60, -172, 30),
        Pad(Keys.escape, 42, 38, 22),
    ]
}

/// Layouts of controls: one for all games, and an own one for every game where the player has changed it.
struct PadStore {
    private let saved: PerGame<[Pad]>

    init(_ places: Places) { saved = PerGame(folder: places.support.appendingPathComponent("controls")) }

    /// A nil game means the common layout.
    func load(_ game: Game?) -> [Pad] { (game == nil ? nil : saved.read(game)) ?? base(game) }

    /// What `game` has until it is changed.
    func base(_ game: Game?) -> [Pad] { game == nil ? Pad.standard : saved.read(nil) ?? Pad.standard }

    /// An unchanged layout is not kept, so that it follows the common one.
    func save(_ pads: [Pad], _ game: Game?) throws {
        if pads == base(game) { saved.remove(game) } else { try saved.write(pads, game) }
    }

    func remove(_ game: Game) { saved.remove(game) }
}
