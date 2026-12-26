import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Pictures of games: icons come from the games themselves, previews are chosen by the player.
struct Art {
    private static let maxSide = 1920
    let places: Places

    /// The game's own icon, or nil if it has none.
    func icon(_ game: Game) async -> UIImage? {
        let file = places.file(of: game)
        return await Task.detached { (try? PeFile.icon(file)).flatMap { UIImage(data: $0) } }.value
    }

    func preview(_ game: Game) async -> UIImage? {
        let file = file(game)
        return await Task.detached { UIImage(contentsOfFile: file.path) }.value
    }

    /// Keeps a smaller copy, so the preview stays when the original picture is deleted.
    func setPreview(_ data: Data, _ game: Game) async throws {
        let file = file(game)
        try await Task.detached {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: Self.maxSide,
            ]
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let jpeg = UIImage(cgImage: picture).jpegData(compressionQuality: 0.9)
            else { throw CocoaError(.fileReadCorruptFile) }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try jpeg.write(to: file, options: .atomic)
        }.value
    }

    func remove(_ game: Game) { try? FileManager.default.removeItem(at: file(game)) }

    private func file(_ game: Game) -> URL { places.support.appendingPathComponent("previews/\(String(game.mark, radix: 16)).jpg") }
}
