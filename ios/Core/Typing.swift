import Foundation

/// One letter of a text, the way a keyboard types it.
struct Stroke: Equatable {
    /// Its number in Unicode.
    let letter: UInt32
    /// The key that types it on an American keyboard, because some games look only at keys. 0 if there is no such key.
    let key: Int
    let shift: Bool

    static func typing(_ text: String) -> [Stroke] {
        text.unicodeScalars.filter { $0 != "\r" }.map { letter in
            let value = Int(letter.value)
            switch letter {
            case "\n": return Stroke(letter: 0x0D, key: 0x0D, shift: false)
            case " ", "0"..."9": return Stroke(letter: letter.value, key: value, shift: false)
            case "a"..."z": return Stroke(letter: letter.value, key: value - 32, shift: false)
            case "A"..."Z": return Stroke(letter: letter.value, key: value, shift: true)
            default:
                let place = signs[letter]
                return Stroke(letter: letter.value, key: place?.key ?? 0, shift: place?.shift ?? false)
            }
        }
    }

    private static let signs: [Unicode.Scalar: (key: Int, shift: Bool)] = {
        let keys = [0xBD, 0xBB, 0xDB, 0xDD, 0xDC, 0xBA, 0xDE, 0xBC, 0xBE, 0xBF, 0xC0]
        var signs: [Unicode.Scalar: (key: Int, shift: Bool)] = [:]
        for (sign, key) in zip("-=[]\\;',./`".unicodeScalars, keys) { signs[sign] = (key, false) }
        for (sign, key) in zip("_+{}|:\"<>?~".unicodeScalars, keys) { signs[sign] = (key, true) }
        for (sign, key) in zip(")!@#$%^&*(".unicodeScalars, 0x30...0x39) { signs[sign] = (key, true) }
        return signs
    }()
}
