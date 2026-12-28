import Foundation

/// What the page of a game on itch.io says. The app shows it in its own way and brings the file only when the player asks.
/// All games of itch.io have the same page, whatever its author has painted on it. A page that is built differently
/// gives no files here, and the player gets the site itself.
struct ShopPage: Equatable {
    struct File: Codable, Equatable, Identifiable {
        /// Its number on the site. Nil as long as the site shows only its name, see `isDirect`.
        var number: String?
        var name: String
        /// In bytes, as exactly as the site tells.
        var size: Int64?
        /// Names of itch.io: "windows8", "apple", "tux", "android". Empty if the author has not said.
        var systems: [String] = []

        var id: String { (number ?? "") + name }
    }

    struct Picture: Equatable, Identifiable {
        /// About 800 points wide.
        let small: URL
        let whole: URL

        var id: URL { whole }
    }

    var author: String?
    var rating: Double?
    /// Paragraphs.
    var text: [String] = []
    var pictures: [Picture] = []
    var files: [File] = []
    /// The site wants it back with every question.
    var token = ""
    /// The game costs money, which a list of free games does not know yet.
    var isPaid = false

    /// The files can be had at once. Otherwise the site gives another page with them first.
    var isDirect: Bool { files.contains { $0.number != nil } }

    init(_ html: String) {
        let html = Markup(html)
        token = html.tag("<meta", with: "name=\"csrf_token\"").flatMap { Markup.value("value", $0) } ?? ""
        author = html.after("<td>Author</td>", "<td>Authors</td>").map { Markup.plain($0.upTo("</td>")) }?.first
        rating = html.tag("<div", with: "itemprop=\"ratingValue\"").flatMap { Markup.value("content", $0) }.flatMap(Double.init)
        text = (html.after("class=\"formatted_description user_formatted\"").map { Markup.plain($0.skipTag().balanced("div")) } ?? [])
            // Nobody can press them here.
            .filter { !($0.hasPrefix("http") && !$0.contains(" ")) }
        if let list = html.after("class=\"screenshot_list\"") {
            pictures = list.skipTag().balanced("div").pieces("<a ").compactMap(Self.picture)
        }
        isPaid = html.after("\"actual_price\":").map { ("1"..."9").contains($0.rest.prefix(1)) } ?? false
        files = html.after("class=\"upload_list_widget").map { list in
            list.skipTag().balanced("div").pieces("<div class=\"upload\">").compactMap(Self.file)
        } ?? []
    }

    private static func picture(_ html: Markup) -> Picture? {
        func web(_ text: String?) -> URL? { text.flatMap(URL.init).flatMap { ["http", "https"].contains($0.scheme) ? $0 : nil } }
        guard let whole = web(Markup.value("href", " " + html.upTo(">").rest)) else { return nil }
        let image = html.all("<img").first
        // The last one of a set is the largest.
        let set = image.flatMap { Markup.value("srcset", $0) }?.components(separatedBy: ", ").last?.split(separator: " ").first.map(String.init)
        return Picture(small: web(set) ?? web(image.flatMap { Markup.value("src", $0) }) ?? whole, whole: whole)
    }

    private static func file(_ html: Markup) -> File? {
        guard let name = html.tag("<strong", with: "class=\"name\"").flatMap({ Markup.value("title", $0) }), !name.isEmpty else { return nil }
        let size = html.after("class=\"file_size\"").map { Markup.plain($0.skipTag().upTo("</span></span>")) }?.first
        return File(number: html.tag("<a", with: "data-upload_id").flatMap { Markup.value("data-upload_id", $0) }, name: name, size: size.flatMap(Amount.read),
                    systems: html.all("<span").compactMap { Markup.value("class", $0) }.filter { $0.hasPrefix("icon icon-") }.map { String($0.dropFirst(10)) })
    }

    /// The files that may be the game for Windows, the likeliest one first.
    var fitting: [File] {
        let marked = files.enumerated().compactMap { place, file in Self.points(file).map { (file: file, points: $0, place: place) } }
            .sorted { ($0.points, $1.place) > ($1.points, $0.place) }
        // What is hardly the game itself is offered only if there is nothing better.
        let good = marked.filter { $0.points > -5 }
        return (good.isEmpty ? Array(marked.prefix(1)) : good).map(\.file)
    }

    /// Nil if the app has no use for it.
    private static func points(_ file: File) -> Int? {
        guard file.systems.isEmpty || file.systems.contains("windows8") else { return nil }
        // Russian words are looked for in Latin letters.
        let name = file.name.lowercased().map { Language.latin[$0] ?? String($0) }.joined(), words = Set(name.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        func has(_ list: String...) -> Bool { !words.isDisjoint(with: list) }
        let offer = Offer(name: file.name)
        // Without an ending it is only a label, and what is behind it shows later.
        guard offer == .archive || offer == .unknown && !hasEnding(name) else { return nil }
        var points = offer == .archive ? 4 : 0
        // It lies somewhere else, and the site only leads there.
        if file.size == nil { points -= 8 }
        if has("win", "windows", "win64", "x64", "pc", "64bit") { points += 3 }
        // Of no use alone: music, pictures, a repair for the game, tools for its makers.
        if has("soundtrack", "ost", "music", "artbook", "wallpapers", "patch", "update", "source", "src", "server", "sdk", "mdk", "mod", "assets", "manual") { points -= 12 }
        if has("mac", "macos", "osx", "linux", "android") && !has("win", "windows", "win64", "pc") { points -= 8 }
        if has("arm", "arm64", "32", "x86", "win32", "32bit", "old", "legacy", "demo") { points -= 2 }
        let isRussian = has("russian", "rus", "ru", "russkii", "russkaya")
        if isRussian { points += Language.now == .russian ? 2 : -5 }
        if has("chinese", "español", "espanol", "spanish", "portuguese", "brazilian", "french", "german", "italian", "polish", "turkish", "japanese", "korean", "vietnamese", "indonesian") { points -= 5 }
        return points
    }

    private static func hasEnding(_ name: String) -> Bool {
        guard let dot = name.lastIndex(of: ".") else { return false }
        let ending = name[name.index(after: dot)...]
        // "Version 1.05b" and "Alpha 0.9.0-n" have none.
        return (2...8).contains(ending.count) && ending.allSatisfy { $0.isLetter || $0.isNumber } && ending.first!.isLetter
    }
}

/// A piece of a page. It is only searched, never understood as a whole: pages have mistakes that browsers forgive.
struct Markup {
    let rest: Substring

    init(_ text: String) { rest = text[...] }
    private init(_ rest: Substring) { self.rest = rest }

    /// What comes after the first of these texts.
    func after(_ texts: String...) -> Markup? {
        for text in texts { if let place = rest.range(of: text) { return Markup(rest[place.upperBound...]) } }
        return nil
    }

    func upTo(_ text: String) -> Markup { Markup(rest[..<(rest.range(of: text)?.lowerBound ?? rest.endIndex)]) }

    /// Goes on after the end of the tag it stands in.
    func skipTag() -> Markup { after(">") ?? Markup(rest[rest.endIndex...]) }

    /// Up to where the element ends that it stands in.
    func balanced(_ name: String) -> Markup {
        var depth = 1, place = rest.startIndex
        while let next = rest.range(of: "<", range: place..<rest.endIndex) {
            let tail = rest[next.upperBound...]
            if tail.hasPrefix("/" + name) {
                depth -= 1
                if depth == 0 { return Markup(rest[..<next.lowerBound]) }
            } else if tail.hasPrefix(name), let sign = tail.dropFirst(name.count).first, sign == ">" || sign.isWhitespace {
                depth += 1
            }
            place = next.upperBound
        }
        return self
    }

    func pieces(_ text: String) -> [Markup] {
        var pieces: [Markup] = [], now = after(text)
        while let piece = now {
            pieces.append(piece.upTo(text))
            now = piece.after(text)
        }
        return pieces
    }

    /// Every tag of this kind, as it is written.
    func all(_ start: String) -> [Substring] {
        var tags: [Substring] = [], place = rest.startIndex
        while let next = rest.range(of: start, range: place..<rest.endIndex) {
            let end = rest.range(of: ">", range: next.upperBound..<rest.endIndex)?.upperBound ?? rest.endIndex
            if rest[next.upperBound...].first.map({ $0.isWhitespace || $0 == ">" }) == true { tags.append(rest[next.lowerBound..<end]) }
            place = end
        }
        return tags
    }

    func tag(_ start: String, with text: String) -> Substring? { all(start).first { $0.contains(text) } }

    static func value(_ name: String, _ tag: Substring) -> String? {
        guard let start = tag.range(of: " " + name + "=\""), let end = tag.range(of: "\"", range: start.upperBound..<tag.endIndex) else { return nil }
        return signs(String(tag[start.upperBound..<end.lowerBound])).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The text of it, one entry for every paragraph.
    static func plain(_ html: Markup) -> [String] {
        var text = "", rest = html.rest
        while let open = rest.firstIndex(of: "<") {
            text += rest[..<open].map { $0.isNewline ? " " : String($0) }.joined()
            guard let close = rest[open...].firstIndex(of: ">") else { rest = rest[rest.endIndex...]; break }
            let tag = rest[rest.index(after: open)..<close].lowercased(), isEnd = tag.hasPrefix("/")
            let name = String(tag.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber })
            rest = rest[rest.index(after: close)...]
            // What stands in these is not for people, and may hold anything.
            if !isEnd && ["script", "style", "iframe"].contains(name) { rest = rest[(rest.range(of: "</" + name)?.lowerBound ?? rest.endIndex)...] }
            else if name == "li" && !isEnd { text += "\n• " }
            else if ["p", "br", "div", "ul", "ol", "li", "h1", "h2", "h3", "h4", "h5", "h6", "tr", "hr", "table", "blockquote", "figure"].contains(name) { text += "\n" }
            else if name == "td" || name == "th" { text += " " }
        }
        text += rest.map { $0.isNewline ? " " : String($0) }.joined()
        return signs(text).components(separatedBy: "\n").map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !["", "•"].contains($0) }
    }

    private static let names = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—", "hellip": "…",
                                "laquo": "«", "raquo": "»", "ldquo": "“", "rdquo": "”", "lsquo": "‘", "rsquo": "’", "bull": "•", "middot": "·", "copy": "©",
                                "trade": "™", "reg": "®", "times": "×", "eacute": "é", "egrave": "è", "agrave": "à", "aacute": "á", "iacute": "í", "oacute": "ó",
                                "uacute": "ú", "ntilde": "ñ", "ccedil": "ç", "auml": "ä", "ouml": "ö", "uuml": "ü", "szlig": "ß", "shy": "", "zwj": "", "rarr": "→"]

    /// "&amp;" and its like become signs.
    static func signs(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = "", rest = text[...]
        while let start = rest.firstIndex(of: "&") {
            out += rest[..<start]
            let tail = rest[rest.index(after: start)...]
            guard let end = tail.prefix(12).firstIndex(of: ";") else { out += "&"; rest = tail; continue }
            let name = tail[..<end]
            if name.hasPrefix("#") {
                let digits = name.dropFirst(), isHex = digits.lowercased().hasPrefix("x")
                if let code = UInt32(isHex ? digits.dropFirst() : digits, radix: isHex ? 16 : 10), let sign = Unicode.Scalar(code) { out.unicodeScalars.append(sign) }
            } else if let sign = names[String(name)] {
                out += sign
            } else {
                out += "&"; rest = tail; continue
            }
            rest = tail[tail.index(after: end)...]
        }
        return out + rest
    }
}

/// Bytes and seconds in the language of the app.
enum Amount {
    /// "1.2 GB" as the site writes it.
    static func read(_ text: String) -> Int64? {
        let parts = text.replacingOccurrences(of: ",", with: "").split(whereSeparator: \.isWhitespace)
        guard parts.count == 2, let number = Double(parts[0]), number >= 0, number < 1_000_000 else { return nil }
        switch parts[1].lowercased() {
        case "bytes", "byte", "b": return Int64(number)
        case "kb": return Int64(number * 1e3)
        case "mb": return Int64(number * 1e6)
        case "gb": return Int64(number * 1e9)
        default: return nil
        }
    }

    static func bytes(_ count: Int64) -> String {
        if count >= 1_000_000_000 { return decimal(Double(count) / 1e9) + tr(" ГБ", " GB") }
        if count >= 10_000_000 { return "\(count / 1_000_000)" + tr(" МБ", " MB") }
        if count >= 1_000_000 { return decimal(Double(count) / 1e6) + tr(" МБ", " MB") }
        return "\(max(count / 1000, 1))" + tr(" КБ", " KB")
    }

    static func seconds(_ count: Int) -> String {
        if count >= 3600 { return "\(count / 3600)" + tr(" ч ", " h ") + "\(count % 3600 / 60)" + tr(" мин", " min") }
        return count >= 60 ? "\((count + 30) / 60)" + tr(" мин", " min") : "\(max(count, 1))" + tr(" с", " s")
    }

    private static func decimal(_ number: Double) -> String {
        let text = String(format: "%.1f", number)
        return Language.now == .russian ? text.replacingOccurrences(of: ".", with: ",") : text
    }
}

/// How fast it comes, over the last seconds: a single moment says nothing on a mobile network.
struct Pace {
    private var steps: [(time: Double, bytes: Int64)] = []
    private static let window = 8.0

    mutating func add(_ bytes: Int64, at time: Double) {
        if let last = steps.last, bytes < last.bytes || time < last.time { steps = [] }
        steps.append((time, bytes))
        while steps.count > 2, steps[1].time < time - Self.window { steps.removeFirst() }
    }

    /// Bytes in a second. Nil as long as nobody can say.
    var speed: Double? {
        guard let first = steps.first, let last = steps.last, last.time - first.time >= 1 else { return nil }
        return Double(last.bytes - first.bytes) / (last.time - first.time)
    }

    func left(of all: Int64) -> Int? {
        guard let speed, speed > 500, let last = steps.last, all >= last.bytes else { return nil }
        return Int((Double(all - last.bytes) / speed).rounded(.up))
    }
}
