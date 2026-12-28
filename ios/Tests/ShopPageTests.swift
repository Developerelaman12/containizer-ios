import Foundation

func shopPageTests() {
    func upload(_ name: String, _ size: String, _ systems: [String], number: Int? = nil) -> String {
        let button = number.map { "<a class=\"button download_btn\" data-upload_id=\"\($0)\" href=\"javascript:void(0);\">Download</a>" } ?? ""
        let icons = systems.map { "<span class=\"icon icon-\($0)\" title=\"Download for it\" aria-hidden=\"true\"></span> " }.joined()
        return "<div class=\"upload\">\(button)<div class=\"info_column\"><div class=\"upload_name\"><strong class=\"name\" title=\"\(name)\">\(name)</strong> "
            + "<span class=\"file_size\"><span>\(size)</span></span> <span class=\"download_platforms\">\(icons)</span></div></div></div>"
    }
    func page(_ uploads: [String], price: Int = 0) -> String {
        """
        <!doctype html><html><head><title>Paper Comet by Anna &amp; Co</title><meta name="csrf_token" value="WyJh&#x3D;/+b=" /></head><body>
        <div class="columns"><div class="left_col column"><div class="formatted_description user_formatted" id="a"><h2>About</h2><p>You   fly a <em>paper</em>
        comet.</p><script>if (1 < 2) { alert("no") }</script><div class="box"><p>It&#x27;s&nbsp;short &mdash; an evening.</p></div><ul><li>One</li><li>Two &lt;3</li></ul><p><br></p></div>
        <table><tbody><tr><td>Rating</td><td><div class="aggregate_rating"><div content="4.6" class="star_value" itemprop="ratingValue"><span>Rated</span></div></div></td></tr>
        <tr><td>Author</td><td><a href="https://anna.itch.io">Anna &amp; Co</a></td></tr></tbody></table>
        <h2 id="download">Download</h2><div id="upload_list_1" class="upload_list_widget base_widget">\(uploads.joined())</div></div>
        <div class="right_col column"><div class="screenshot_list"><a href="https://img.example/1.png" target="_blank"><img src="https://img.example/s1.png" srcset="https://img.example/s1.png 1x, https://img.example/m1.png 2x"></a><a href="javascript:void(0)">x</a><a href="https://img.example/2.png"><img src="https://img.example/s2.png"></a></div></div></div>
        <a href="https://img.example/3.png">other</a>
        <script>init_ViewGame('#view_game_1', {"game":{"id":1,"actual_price":\(price),"min_price":0}});</script></body></html>
        """
    }
    func best(_ names: [(String, [String])]) -> [String] { ShopPage(page(names.map { upload($0.0, "1 MB", $0.1) })).fitting.map(\.name) }
    let all = ["windows8", "tux", "apple"]

    test("the page of a game gives its text, its pictures and its files") {
        let game = ShopPage(page([upload("comet-win.zip", "140 MB", ["windows8"], number: 77), upload("Comet &quot;Mac&quot;", "1.2 GB", ["apple"], number: 78)]))
        equal(game.author, "Anna & Co")
        equal(game.rating, 4.6)
        equal(game.token, "WyJh=/+b=")
        equal(game.text, ["About", "You fly a paper comet.", "It's short — an evening.", "• One", "• Two <3"])
        equal(game.pictures.map(\.whole.absoluteString), ["https://img.example/1.png", "https://img.example/2.png"])
        equal(game.pictures.map(\.small.absoluteString), ["https://img.example/m1.png", "https://img.example/s2.png"])
        equal(game.files, [.init(number: "77", name: "comet-win.zip", size: 140_000_000, systems: ["windows8"]), .init(number: "78", name: "Comet \"Mac\"", size: 1_200_000_000, systems: ["apple"])])
        equal(game.isDirect, true)
        equal(game.isPaid, false)
        equal(game.fitting.map(\.number), ["77"])
    }
    test("a page that shows only the names of the files asks for one step more") {
        let game = ShopPage(page([upload("comet.zip", "512 kB", ["windows8"])]))
        equal(game.isDirect, false)
        equal(game.files.first?.size, 512_000)
        equal(ShopPage(page([], price: 499)).isPaid, true)
    }
    test("anything else than a page of a game gives nothing and breaks nothing") {
        for text in ["", "<", "<div class=\"upload_list_widget\"", "<html><body>Not found</body></html>", "class=\"formatted_description user_formatted\"><p>open", "&", "&#xFFFFFFFF;", "<td>Author</td>"] {
            let game = ShopPage(text)
            equal(game.files, [])
            equal(game.pictures, [])
        }
        equal(Markup.signs("a &amp; b & c &unknown; &#1078;&#x436; &#0"), "a & b & c &unknown; жж &#0")
    }
    test("of many files the game for Windows is chosen") {
        let before = Language.now
        defer { Language.now = before }
        Language.now = .english
        equal(best([("Game-1.0-mac.zip", ["apple"]), ("Game-1.0-linux.tar.bz2", ["tux"]), ("Game-1.0-pc.zip", ["windows8", "tux"])]), ["Game-1.0-pc.zip"])
        equal(best([("Soundtrack.zip", all), ("Paper Comet", ["windows8"])]), ["Paper Comet"])
        equal(best([("Only a patch.zip", all)]), ["Only a patch.zip"])
        equal(best([("Setup.exe", ["windows8"]), ("Dynamic Drift.zip", ["windows8", "apple", "android"])]), ["Dynamic Drift.zip"])
        equal(best([("Setup.exe", ["windows8"]), ("Comet.rar", ["windows8"]), ("Comet.7z", [])]), [])
        equal(best([("Comet Windows (ARM 64-bit)", ["windows8"]), ("Comet Windows (Intel / AMD 32-bit)", ["windows8"]), ("Comet Windows (Intel / AMD 64-bit)", ["windows8"])]).first, "Comet Windows (Intel / AMD 64-bit)")
        // A number is not an ending.
        equal(best([("v1.05b (Windows)", ["windows8"]), ("Alpha 0.9.0-n", ["windows8"]), ("Comet 1.2", [])]).count, 3)
        equal(best([("Comet-3.0-pc.zip", all), ("(Russian) Comet-3.0-pc.zip", all), ("(Brazilian Port.) Comet-3.0-pc.zip", all)]).first, "Comet-3.0-pc.zip")
        Language.now = .russian
        equal(best([("Comet-3.0-pc.zip", all), ("Comet-3.0-pc (русский).zip", all), ("(Brazilian Port.) Comet-3.0-pc.zip", all)]).first, "Comet-3.0-pc (русский).zip")
        // Two that are equally good stay in the order of their author: the newest one is first.
        equal(best([("Part 2.zip", ["windows8"]), ("Part 1.zip", ["windows8"])]), ["Part 2.zip", "Part 1.zip"])
    }
    test("the first bytes of a file are believed more than its name") {
        let zip = Data([0x50, 0x4B, 3, 4])
        equal(Offer(name: "comet.zip", start: zip), .archive)
        equal(Offer(name: "Paper Comet", start: zip), .archive)
        equal(Offer(name: "comet.apk", start: zip), .otherSystem)
        equal(Offer(name: "comet.zip", start: Data("Rar!".utf8)), .otherArchive)
        equal(Offer(name: "comet", start: Data("MZ\u{1}\u{0}".utf8)), .program)
        equal(Offer(name: "comet.zip", start: Data("<!do".utf8)), .unknown)
        equal(Offer(name: "comet.zip", start: Data()), .unknown)
    }
    test("sizes, times and speeds are told in the language of the app") {
        let before = Language.now
        defer { Language.now = before }
        Language.now = .russian
        equal([Int64(900), 45_000, 1_240_000, 140_400_000, 1_260_000_000].map(Amount.bytes), ["1 КБ", "45 КБ", "1,2 МБ", "140 МБ", "1,3 ГБ"])
        equal([0, 40, 80, 100, 3700].map(Amount.seconds), ["1 с", "40 с", "1 мин", "2 мин", "1 ч 1 мин"])
        Language.now = .english
        equal(Amount.bytes(1_260_000_000), "1.3 GB")
        equal(["1,024 bytes", "5.6 MB", "many", "1 TB", ""].map(Amount.read), [1024, 5_600_000, nil, nil, nil])
        var pace = Pace()
        equal(pace.speed, nil)
        for second in 0...20 { pace.add(Int64(second) * 1_000_000, at: Double(second)) }
        equal(pace.speed, 1_000_000)
        equal(pace.left(of: 80_000_000), 60)
        // It stops, and after a while the number says so.
        for second in 21...40 { pace.add(20_000_000, at: Double(second)) }
        equal(pace.speed, 0)
        equal(pace.left(of: 80_000_000), nil)
        // Another download starts from the beginning.
        pace.add(10, at: 41)
        equal(pace.speed, nil)
    }
}
