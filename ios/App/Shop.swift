import ImageIO
import Observation
import UIKit

/// The library: free games of itch.io and a few of Game Jolt. Only their list is kept here, see Catalogue.
@MainActor @Observable
final class Shop {
    private(set) var catalogue: Catalogue?
    /// There is no list, not even an old one.
    private(set) var failed = false
    /// The player has said that they are 18.
    var adults = UserDefaults.standard.bool(forKey: "adults") { didSet { UserDefaults.standard.set(adults, forKey: "adults") } }
    var section = Catalogue.Section.all
    var words = ""
    /// The game whose page is open.
    var chosen: ShopGame?
    @ObservationIgnored private var asked = Date.distantPast

    private static let address: URL = {
        #if !ENGINE
        // The walk through the screens has a list of its own.
        if let own = ProcessInfo.processInfo.environment["SHOP"].flatMap(URL.init) { return own }
        #endif
        return URL(string: "https://raw.githubusercontent.com/Developerelaman12/containizer-ios/catalogue/catalogue.json")!
    }()

    private var file: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("catalogue.json") }

    var found: [ShopGame] { section == .adult && !adults ? [] : catalogue?.find(words, in: section) ?? [] }

    /// Nothing is chosen yet.
    var isFront: Bool { section == .all && words.allSatisfy(\.isWhitespace) }

    /// A game is about to start and needs all the memory. The list lies in a file and comes back from there.
    func rest() {
        catalogue = nil
        ShopPictures.forget()
    }

    /// Shows the old list at once and asks for the new one, which comes once a day.
    func open() async {
        let file = file
        if catalogue == nil { catalogue = await Task.detached { try? Catalogue(Data(contentsOf: file)) }.value }
        guard Date().timeIntervalSince(asked) > 6 * 3600 else { return }
        failed = false
        do {
            let request = URLRequest(url: Self.address, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 30)
            let (data, answer) = try await URLSession.shared.data(for: request)
            guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            catalogue = try await Task.detached {
                let new = try Catalogue(data)
                try? data.write(to: file, options: .atomic)
                return new
            }.value
            asked = Date()
        } catch {
            failed = catalogue == nil && !Task.isCancelled
        }
    }
}

/// Small pictures of the library. They leave the memory before a game needs it.
enum ShopPictures {
    private static let known: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 300
        // Those over the whole screen take several megabytes each.
        cache.totalCostLimit = 100_000_000
        return cache
    }()

    private static let session: URLSession = {
        let setting = URLSessionConfiguration.default
        setting.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 150_000_000, directory: nil)
        setting.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: setting)
    }()

    /// `side` is the longer one, in points of the picture.
    static func at(_ address: URL, side: Int = 480) async -> UIImage? {
        let name = address.appending(queryItems: [URLQueryItem(name: "side", value: "\(side)")]) as NSURL
        if let picture = known.object(forKey: name) { return picture }
        var request = URLRequest(url: address)
        // Some covers are films of several megabytes. Their beginning is enough for the first picture.
        if address.pathExtension.lowercased() == "gif" { request.setValue("bytes=0-399999", forHTTPHeaderField: "Range") }
        guard let (data, _) = try? await session.data(for: request) else { return nil }
        let picture = await Task.detached { () -> UIImage? in
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side]
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return UIImage(cgImage: image)
        }.value
        if let picture { known.setObject(picture, forKey: name, cost: (picture.cgImage?.bytesPerRow ?? 0) * (picture.cgImage?.height ?? 0)) }
        return picture
    }

    static func forget() { known.removeAllObjects() }
}
