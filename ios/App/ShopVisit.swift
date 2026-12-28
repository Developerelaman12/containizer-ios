import Foundation

/// A game that is on its way, and where it comes from.
struct Parcel: Codable, Equatable {
    /// The name of the archive.
    var name: String
    var title: String?
    var picture: URL?
    /// Its page and its file there. With them the app finds the way again.
    var page: URL?
    var file: ShopPage.File?
}

/// One look at the page of a game, and the way from there to its file. The app goes it as the player would in a browser:
/// for one game, and only when the player asks.
@MainActor
final class ShopVisit {
    struct Found {
        let request: URLRequest
        let size: Int64
        let offer: Offer
    }

    /// The site has given something else than was expected.
    struct Closed: Error {}

    let page: URL
    private var known: ShopPage?
    private var read = Date.distantPast
    private let session: URLSession

    init(_ page: URL) {
        self.page = page
        // The site knows its visitor by a cookie. It is gone together with the visit.
        let setting = URLSessionConfiguration.ephemeral
        setting.timeoutIntervalForRequest = 30
        setting.httpAdditionalHeaders = ["User-Agent": "Containizer/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1") (iPhone)"]
        session = URLSession(configuration: setting)
    }

    deinit { session.invalidateAndCancel() }

    func look() async throws -> ShopPage {
        if let known, Date().timeIntervalSince(read) < 600 { return known }
        let new = try await text(of: page)
        (known, read) = (new, Date())
        return new
    }

    /// The address lives only for a minute, so it is asked for at the last moment.
    func find(_ file: ShopPage.File) async throws -> Found {
        var list = try await look(), source = "view_game"
        if !list.isDirect {
            let next = try await ask("download_url", list.token)
            guard next.host() == page.host() else { throw Closed() }
            (list, source) = (try await text(of: next), "game_download")
        }
        // The author may have put a new version there meanwhile.
        guard let number = (list.files.first { $0.name == file.name && $0.size == file.size } ?? list.fitting.first)?.number else { throw Closed() }
        return try await look(at: ask("file/\(number)", list.token, [URLQueryItem(name: "source", value: source)]))
    }

    private func text(of address: URL) async throws -> ShopPage {
        let (data, answer) = try await session.data(from: address)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw Closed() }
        let text = String(decoding: data, as: UTF8.self)
        return await Task.detached { ShopPage(text) }.value
    }

    /// The site answers such a question with an address.
    private func ask(_ what: String, _ token: String, _ words: [URLQueryItem] = []) async throws -> URL {
        struct Answer: Decodable { let url: URL? }
        let address = page.appending(path: what)
        // Without words there must be no question mark either.
        var request = URLRequest(url: words.isEmpty ? address : address.appending(queryItems: words))
        var form = URLComponents()
        form.queryItems = [URLQueryItem(name: "csrf_token", value: token)]
        // A plus means a space there.
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await session.data(for: request)
        guard let address = (try? JSONDecoder().decode(Answer.self, from: data))?.url else { throw Closed() }
        return address
    }

    /// Reads the first bytes: they tell whether it is an archive at all, before the player waits for hours.
    private func look(at address: URL) async throws -> Found {
        var request = URLRequest(url: address)
        request.setValue("bytes=0-7", forHTTPHeaderField: "Range")
        let (bytes, answer) = try await session.bytes(for: request)
        guard let answer = answer as? HTTPURLResponse, 200..<300 ~= answer.statusCode else { throw Closed() }
        var start = Data()
        for try await byte in bytes {
            start.append(byte)
            if start.count == 8 { break }
        }
        bytes.task.cancel()
        let all = answer.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap { Int64($0) }
        return Found(request: URLRequest(url: address), size: all ?? answer.expectedContentLength, offer: Offer(name: answer.suggestedFilename ?? "", start: start))
    }
}
