import Foundation

/// A free game that lies on the internet. The app knows only its page: the file comes from there, from its author.
struct ShopGame: Codable, Equatable, Identifiable {
    var title: String
    var page: URL
    var picture: URL?
    /// Names of `Genre`. New ones may come before the app knows them.
    var genres: [String] = []
    /// It ran on an iPhone.
    var checked: Bool?
    var adult: Bool?

    var id: URL { page }
}

/// The names are those of itch.io, see Catalogue/make.py.
enum Genre: String, CaseIterable {
    case horror, action, adventure, novel = "visual-novel", shooter, platformer, survival, simulation, rpg, puzzle, racing, strategy, fighting, sports, rhythm,
         cards = "card-game"

    var name: String {
        switch self {
        case .horror: return tr("Хорроры", "Horror")
        case .action: return tr("Экшен", "Action")
        case .adventure: return tr("Приключения", "Adventure")
        case .novel: return tr("Новеллы", "Visual novels")
        case .shooter: return tr("Шутеры", "Shooters")
        case .platformer: return tr("Платформеры", "Platformers")
        case .survival: return tr("Выживание", "Survival")
        case .simulation: return tr("Симуляторы", "Simulation")
        case .rpg: return tr("Ролевые", "Role-playing")
        case .puzzle: return tr("Головоломки", "Puzzles")
        case .racing: return tr("Гонки", "Racing")
        case .strategy: return tr("Стратегии", "Strategy")
        case .fighting: return tr("Файтинги", "Fighting")
        case .sports: return tr("Спорт", "Sports")
        case .rhythm: return tr("Музыкальные", "Rhythm")
        case .cards: return tr("Карточные", "Card games")
        }
    }
}

/// All games of the library, the best ones first. A program collects them once a day, see Catalogue/make.py.
struct Catalogue {
    enum Section: Hashable {
        case all, checked, genre(Genre), adult

        static let list = [all, checked] + Genre.allCases.map(genre) + [adult]

        var name: String {
            switch self {
            case .all: return tr("Все", "All")
            case .checked: return tr("Проверено у нас", "Tried by us")
            case .genre(let genre): return genre.name
            case .adult: return "18+"
            }
        }
    }

    /// The beginning of one section, for the first page.
    struct Shelf: Equatable, Identifiable {
        let id: Section
        var games: [ShopGame]
    }

    let games: [ShopGame]
    let shelves: [Shelf]
    /// The titles as `find` compares them.
    private let titles: [String]

    /// Every page comes once: the screen loses cards that look the same to it.
    init(_ games: [ShopGame]) {
        var known = Set<URL>()
        let games = games.filter { known.insert($0.page).inserted }
        self.games = games
        titles = games.map { Self.plain($0.title) }
        shelves = Self.shelves(games)
    }

    /// Every game stands on one shelf only: many have three genres and would be everywhere.
    private static func shelves(_ games: [ShopGame], room: Int = 14) -> [Shelf] {
        var shelves: [Section: [ShopGame]] = [:]
        for game in games where game.adult != true {
            let places = game.checked == true ? [Section.checked] : Genre.allCases.filter { game.genres.contains($0.rawValue) }.map(Section.genre)
            if let place = places.first(where: { shelves[$0, default: []].count < room }) { shelves[place, default: []].append(game) }
        }
        return Section.list.compactMap { section in shelves[section].map { Shelf(id: section, games: $0) } }
    }

    /// One of the best games, another one every day.
    func gameOfTheDay(_ day: Date = Date(), in zone: TimeZone = .current) -> ShopGame? {
        let best = games.filter { $0.adult != true && $0.picture != nil }.prefix(60)
        guard !best.isEmpty else { return nil }
        let days = Int((day.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: day))) / 86400)
        return best[days % best.count]
    }

    /// A game that cannot be read does not take the others with it.
    init(_ file: Data) throws {
        struct Entry: Decodable {
            let game: ShopGame?
            init(from decoder: Decoder) { game = try? ShopGame(from: decoder) }
        }
        struct List: Decodable { let games: [Entry] }
        self.init(try JSONDecoder().decode(List.self, from: file).games.compactMap(\.game))
    }

    /// Games for adults are only in their own section, so nobody meets them by chance.
    func find(_ words: String, in section: Section) -> [ShopGame] {
        let words = words.split(whereSeparator: \.isWhitespace).map { Self.plain(String($0)) }.filter { !$0.isEmpty }
        return zip(games, titles).filter { game, title in
            guard (game.adult == true) == (section == .adult) else { return false }
            switch section {
            case .all, .adult: break
            case .checked: if game.checked != true { return false }
            case .genre(let genre): if !game.genres.contains(genre.rawValue) { return false }
            }
            return words.allSatisfy(title.contains)
        }.map(\.0)
    }

    /// Small letters without signs. Russian ones become Latin, so that "балди" finds "Baldi's Basics".
    private static func plain(_ text: String) -> String {
        text.lowercased().folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .map { Language.latin[$0] ?? ($0.isLetter || $0.isNumber ? String($0) : "") }.joined()
    }
}

/// What a page gives when the player presses "Download", as far as the name of the file tells.
enum Offer: Equatable {
    case archive, otherSystem, otherArchive, program, unknown

    init(name: String) {
        let name = name.lowercased(), ending = name.split(separator: ".").last.map(String.init) ?? ""
        let words = Set(name.split { !$0.isLetter }.map(String.init))
        let isWindows = !words.isDisjoint(with: ["win", "windows", "pc"])
        let isOther = !words.isDisjoint(with: ["mac", "macos", "osx", "linux", "android"])
        switch ending {
        case "zip": self = isOther && !isWindows ? .otherSystem : .archive
        case "apk", "dmg", "pkg", "deb", "appimage", "ipa": self = .otherSystem
        case "rar", "7z", "gz", "bz2", "xz", "tar": self = isOther && !isWindows ? .otherSystem : .otherArchive
        case "exe", "msi": self = .program
        default: self = .unknown
        }
    }

    /// The first bytes of a file say what it is, whatever its author has called it.
    init(name: String, start: Data) {
        let byName = Offer(name: name)
        if start.starts(with: [0x50, 0x4B]) {
            self = [.otherArchive, .unknown].contains(byName) ? .archive : byName
        } else if start.starts(with: Array("Rar!".utf8)) || start.starts(with: [0x37, 0x7A, 0xBC, 0xAF]) || start.starts(with: [0x1F, 0x8B]) {
            self = byName == .otherSystem ? byName : .otherArchive
        } else if start.starts(with: Array("MZ".utf8)) {
            self = .program
        } else {
            self = byName == .archive ? .unknown : byName
        }
    }

    /// Why the app does not take it. Nil if it does.
    var trouble: String? {
        switch self {
        case .archive: return nil
        case .otherSystem: return tr("Это версия не для Windows. Выберите на странице файл для Windows", "This one is not for Windows. Choose the file for Windows on the page")
        case .otherArchive: return tr("Приложение открывает только ZIP, а это другой архив. Поищите на странице ZIP или другую игру", "The app opens only ZIP, and this is another archive. Look for a ZIP on the page or for another game")
        case .program: return tr("Здесь программа без архива, а приложение берёт игры только в ZIP. Поищите на странице ZIP или другую игру", "This is a program without an archive, and the app takes games only as ZIP. Look for a ZIP on the page or for another game")
        case .unknown: return tr("Это не архив с игрой. Нужен ZIP для Windows", "This is not an archive with a game. A ZIP for Windows is needed")
        }
    }
}
