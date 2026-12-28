import Foundation

func catalogueTests() {
    func game(_ title: String, _ genres: String..., checked: Bool? = nil, adult: Bool? = nil) -> ShopGame {
        ShopGame(title: title, page: URL(string: "https://example.itch.io/" + String(title.filter(\.isASCII).filter(\.isLetter)))!, genres: genres, checked: checked, adult: adult)
    }
    let catalogue = Catalogue([
        game("MiSide", "horror", checked: true), game("Baldi's Basics Classic", "horror", "other"), game("Pokémon-like: Déjà vu", "rpg"),
        game("ULTRAKILL Prelude", "shooter", "action"), game("Старый маяк", "adventure"), game("Night Office", "visual-novel", adult: true),
    ])
    func titles(_ words: String, _ section: Catalogue.Section = .all) -> [String] { catalogue.find(words, in: section).map(\.title) }

    test("the library is searched by any part of a title, in Russian letters too") {
        equal(titles(""), ["MiSide", "Baldi's Basics Classic", "Pokémon-like: Déjà vu", "ULTRAKILL Prelude", "Старый маяк"])
        equal(titles("  mis"), ["MiSide"])
        equal(titles("классик балдис"), [])
        equal(titles("балди"), ["Baldi's Basics Classic"])
        equal(titles("classic BALDIS"), ["Baldi's Basics Classic"])
        equal(titles("pokemon deja"), ["Pokémon-like: Déjà vu"])
        equal(titles("ультракилл"), ["ULTRAKILL Prelude"])
        equal(titles("маяк"), ["Старый маяк"])
        equal(titles("- !"), titles(""))
        equal(titles("zelda"), [])
    }
    test("a genre and the tried games are sections of the library") {
        equal(titles("", .genre(.horror)), ["MiSide", "Baldi's Basics Classic"])
        equal(titles("basics", .genre(.horror)), ["Baldi's Basics Classic"])
        equal(titles("", .checked), ["MiSide"])
        equal(titles("", .genre(.cards)), [])
        equal(Catalogue.Section.list.count, Genre.allCases.count + 3)
        equal(Catalogue.Section.list.map(\.name).filter(\.isEmpty), [])
    }
    test("games for adults are nowhere but in their own section") {
        equal(titles("", .adult), ["Night Office"])
        for section in Catalogue.Section.list where section != .adult { check(!titles("", section).contains("Night Office"), "\(section)") }
        equal(titles("night"), [])
    }
    test("the first page has every game once and none for adults") {
        func game(_ name: String, _ genres: [String], checked: Bool? = nil, adult: Bool? = nil) -> ShopGame {
            ShopGame(title: name, page: URL(string: "https://a.itch.io/\(name)")!, picture: URL(string: "https://a.itch.io/\(name).png"), genres: genres, checked: checked, adult: adult)
        }
        let many = (0..<20).map { game("h\($0)", ["puzzle", "horror"]) }
        let list = Catalogue([game("tried", ["horror"], checked: true), game("grown", ["horror"], adult: true)] + many + [game("none", [])])
        equal(list.shelves.map(\.id), [.checked, .genre(.horror), .genre(.puzzle)])
        equal(list.shelves.map(\.games.count), [1, 14, 6])
        let shown = list.shelves.flatMap(\.games).map(\.title)
        equal(shown.count, Set(shown).count)
        check(!shown.contains("grown"), "a game for adults is on a shelf")
        equal(Catalogue([]).shelves, [])
        // The day changes at midnight of the player.
        let bishkek = TimeZone(secondsFromGMT: 6 * 3600)!, noon = Date(timeIntervalSince1970: 1_798_437_600)
        let days = (0..<22).map { list.gameOfTheDay(noon.addingTimeInterval(Double($0) * 86400), in: bishkek)?.title }
        equal(Set(days).count, 22)
        check(!days.contains("grown"), "a game for adults is the game of the day")
        equal(list.gameOfTheDay(noon.addingTimeInterval(3600), in: bishkek), list.gameOfTheDay(noon, in: bishkek))
        equal(Catalogue([]).gameOfTheDay(), nil)
    }
    test("a list from the internet is read, and a bad entry harms nobody") {
        let file = """
        {"made":"2026-12-28","later":1,"games":[
          {"title":"MiSide","page":"https://aihasto.itch.io/miside","picture":"https://img.itch.zone/a/315x250%23c/b%2F.jpg","genres":["horror","new-one"],"checked":true},
          {"title":"No page","genres":[]},
          {"title":"Plain","page":"https://a.itch.io/b","genres":[],"adult":true},
          {"title":"Plain again","page":"https://a.itch.io/b","genres":[]}
        ]}
        """
        let read = try Catalogue(Data(file.utf8))
        equal(read.games.map(\.title), ["MiSide", "Plain"])
        equal(read.games[0].picture?.absoluteString, "https://img.itch.zone/a/315x250%23c/b%2F.jpg")
        equal([read.games[0].checked, read.games[1].checked, read.games[1].adult], [true, nil, true])
        check((try? Catalogue(Data("<html>".utf8))) == nil, "a page is no list")
    }
    test("a file for another system or of another kind is not taken") {
        func offers(_ names: String...) -> [Offer] { names.map(Offer.init) }
        equal(offers("MiSide.zip", "game-windows-x86_64.zip", "Game_Win64.ZIP", "macaroni.zip", "Win-Mac-Linux.zip"), Array(repeating: .archive, count: 5))
        equal(offers("game-mac.zip", "Game_OSX.zip", "game-linux-x86_64.zip", "game.apk", "Game.dmg", "game_linux.tar.gz"), Array(repeating: .otherSystem, count: 6))
        equal(offers("game.rar", "Game.7z", "game.windows.tar.gz"), Array(repeating: .otherArchive, count: 3))
        equal(offers("setup.exe", "game.msi"), [.program, .program])
        equal(offers("readme.pdf", "game", ""), [.unknown, .unknown, .unknown])
        equal(Offer(name: "a.zip").trouble, nil)
        check(offers("a.rar", "a.exe", "a.apk", "a").allSatisfy { $0.trouble != nil }, "silent")
    }
}
