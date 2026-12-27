import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// The screen of Windows, which the player sees as large as it fits. A game that is only a window on it is seen as large
/// as its shape allows, but not at the lowest edge, because its buttons are often there and iPhone takes the fingers there.
struct Stage: Equatable {
    let screen: CGSize
    /// Where the game draws, in pixels of Windows. Nil while that is unknown, or if a question of Windows lies over it.
    var window: CGRect?
    /// How much at the bottom belongs to iPhone, in parts of the height.
    var edge = 0.0

    var aspect: Double { screen.width / screen.height }

    /// The place of the picture, in parts of the screen.
    var picture: CGRect {
        guard let window else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let shape = window.width / window.height / aspect, room = window.size == screen ? 1 : 1 - edge
        let width = min(1, shape * room), height = width / shape
        return CGRect(x: (1 - width) / 2, y: (room - height) / 2, width: width, height: height)
    }

    /// The pixel of Windows that the player touches at this place, which is given in parts of the screen.
    func pixel(_ x: Double, _ y: Double) -> (x: Int32, y: Int32) {
        let window = window ?? CGRect(origin: .zero, size: screen), picture = picture
        let right = max(0, min((x - picture.minX) / picture.width, 1)), down = max(0, min((y - picture.minY) / picture.height, 1))
        return (Int32(window.minX + right * (window.width - 1)), Int32(window.minY + down * (window.height - 1)))
    }
}
