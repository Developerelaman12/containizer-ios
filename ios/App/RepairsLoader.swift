import Foundation

/// Asks our server for `ServerRepairs`. It is a file for everybody: nothing about the player or their games is sent.
@MainActor
final class RepairsLoader {
    private var asked = Date.distantPast
    private let session: URLSession = {
        let setting = URLSessionConfiguration.ephemeral
        setting.timeoutIntervalForRequest = 15
        setting.timeoutIntervalForResource = 30
        return URLSession(configuration: setting)
    }()

    /// Not more often than every ten minutes. Without the internet the old ones stay.
    func look(_ places: Places) async {
        guard Date().timeIntervalSince(asked) > 600 else { return }
        asked = Date()
        guard let (data, answer) = try? await session.data(from: ServerRepairs.address), (answer as? HTTPURLResponse)?.statusCode == 200 else {
            asked = .distantPast
            return
        }
        ServerRepairs.keep(data, places)
    }
}
