import SwiftUI
import WebKit

/// A page of itch.io or Game Jolt inside the app. The player presses "Download" there, and the app takes the archive.
struct ShopSite: View {
    let model: AppModel
    let address: URL
    @Environment(\.dismiss) private var dismiss
    @State private var browser = Browser()

    /// The player may have gone to another game from here, and then only its file says what it is.
    private func parcel(_ name: String) -> Parcel {
        guard let game = model.shop.chosen, let now = browser.view.url, now.host() == game.page.host(), now.path().hasPrefix(game.page.path()) else { return Parcel(name: name) }
        return Parcel(name: name, title: game.title, picture: game.picture, page: game.page)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button(tr("Закрыть", "Close")) { dismiss() }.buttonStyle(Chip(chosen: true, tint: .white))
                if browser.canGoBack { Button(tr("Назад", "Back")) { browser.view.goBack() }.buttonStyle(Chip(tint: .white)) }
                Text(browser.trouble ?? tr("Скачайте ZIP для Windows, и игра сама встанет на полку", "Download the ZIP for Windows, and the game goes to the shelf by itself"))
                    .font(.strong).lineLimit(2).minimumScaleFactor(0.7)
                    .foregroundStyle(browser.trouble == nil ? Color.white : Color.brand)
                Spacer(minLength: 0)
                if browser.isLoading { ProgressView().tint(.white) }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            Page(view: browser.view).ignoresSafeArea(edges: .bottom)
        }
        .foregroundStyle(.white).background(Color.ink.ignoresSafeArea())
        .task {
            browser.take = { request, name, size in
                if let trouble = model.download(request, parcel(name), size: size) { return trouble }
                model.message = tr("Скачивание началось. Игра сама встанет на полку", "The download has started. The game goes to the shelf by itself")
                dismiss()
                return nil
            }
            browser.view.load(URLRequest(url: address))
        }
    }

    private struct Page: UIViewRepresentable {
        let view: WKWebView
        func makeUIView(context: Context) -> WKWebView { view }
        func updateUIView(_ view: WKWebView, context: Context) {}
    }
}

@MainActor @Observable
private final class Browser: NSObject, WKNavigationDelegate, WKUIDelegate {
    let view = WKWebView()
    private(set) var canGoBack = false
    private(set) var isLoading = false
    /// Why the last file was not taken.
    private(set) var trouble: String?
    /// Told about an archive. Says why it cannot be taken.
    @ObservationIgnored var take: (URLRequest, String, Int64) -> String? = { _, _, _ in nil }
    @ObservationIgnored private var watches: [NSKeyValueObservation] = []

    override init() {
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        watches = [
            view.observe(\.canGoBack) { [weak self] view, _ in MainActor.assumeIsolated { self?.canGoBack = view.canGoBack } },
            view.observe(\.isLoading) { [weak self] view, _ in MainActor.assumeIsolated { self?.isLoading = view.isLoading } },
        ]
    }

    /// Links to other apps lead nowhere.
    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        ["http", "https", "about", "blob", "data"].contains(action.request.url?.scheme?.lowercased() ?? "") ? .allow : .cancel
    }

    func webView(_ view: WKWebView, decidePolicyFor answer: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let file = answer.response
        let isAttached = (file as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        guard isAttached || !answer.canShowMIMEType, let address = file.url else { return .allow }
        let name = file.suggestedFilename ?? address.lastPathComponent
        if let trouble = Offer(name: name).trouble {
            self.trouble = trouble
        } else {
            trouble = take(await request(for: address), name, file.expectedContentLength)
        }
        return .cancel
    }

    /// iOS will ask for the file in place of the page, so it must look the same to the site.
    private func request(for address: URL) async -> URLRequest {
        var request = URLRequest(url: address)
        if let name = try? await view.evaluateJavaScript("navigator.userAgent") as? String { request.setValue(name, forHTTPHeaderField: "User-Agent") }
        let host = address.host()?.lowercased() ?? ""
        // The player's sign-in is only for the site itself, not for where it keeps its files.
        if ["itch.io", "gamejolt.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies().filter { cookie in
                let domain = cookie.domain.lowercased().drop { $0 == "." }
                return (host == domain || host.hasSuffix("." + domain)) && address.path().hasPrefix(cookie.path)
            }
            for (field, value) in HTTPCookie.requestHeaderFields(with: cookies) { request.setValue(value, forHTTPHeaderField: field) }
        }
        return request
    }

    /// A new window opens in place of the old one.
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        view.load(action.request)
        return nil
    }
}
