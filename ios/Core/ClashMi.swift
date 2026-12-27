import Foundation

/// A free app that hands back what the iPhone sends to itself. Its settings and its switch can be reached by links.
enum ClashMi {
    static let shop = URL(string: "https://apps.apple.com/app/id6744321968")!
    static let any = URL(string: "clashmi://")!
    static let on = URL(string: "clashmi://connect")!
    /// The player only has to confirm it there.
    static let settings: URL = {
        var link = URLComponents(string: "clashmi://install-config")!
        link.queryItems = [
            URLQueryItem(name: "name", value: "Containizer"),
            URLQueryItem(name: "url", value: "https://raw.githubusercontent.com/Developerelaman12/containizer-ios/main/ios/Config/clash-mi.yaml"),
        ]
        return link.url!
    }()

    enum Step { case download, settings, on }

    /// `worked`: a VPN has done it on this iPhone before.
    static func next(installed: Bool, worked: Bool) -> Step { !installed ? .download : worked ? .on : .settings }
}
