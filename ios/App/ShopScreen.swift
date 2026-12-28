import SwiftUI

/// The library: free games from the internet, with search and genres.
struct ShopScreen: View {
    private struct Site: Identifiable {
        let id: URL
    }

    let model: AppModel
    @State private var site: Site?
    @FocusState private var writing: Bool

    private var shop: Shop { model.shop }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                search
                DownloadBar(downloads: model.downloads)
                row {
                    HStack(spacing: 8) {
                        ForEach(Catalogue.Section.list, id: \.self) { section in
                            Button(section.name) { shop.section = section }.buttonStyle(Soft(chosen: section == shop.section))
                                .accessibilityAddTraits(section == shop.section ? .isSelected : [])
                        }
                    }
                }
                games
            }
            .padding(.top, 12).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .foregroundStyle(.white)
        .fullScreenCover(item: $site) { ShopSite(model: model, address: $0.id) }
        .task { await shop.open() }
        .onDisappear(perform: ShopPictures.forget)
    }

    private var search: some View {
        @Bindable var shop = shop
        return HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).opacity(0.6)
                TextField("", text: $shop.words, prompt: Text(tr("Найти игру", "Find a game")).foregroundStyle(Color.white.opacity(0.6)))
                    .font(.text).focused($writing).submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .frame(maxWidth: .infinity, minHeight: 44)
                if !shop.words.isEmpty {
                    Button { shop.words = "" } label: { Image(systemName: "xmark.circle.fill").opacity(0.6).frame(width: 44, height: 44) }
                        .buttonStyle(.plain).accessibilityLabel(tr("Стереть", "Clear"))
                }
            }
            .padding(.leading, 16).background(Color.white.opacity(0.13), in: Capsule.round)
            Button("itch.io") { open(itch) }.buttonStyle(Soft())
            Button("Game Jolt") { open(gameJolt) }.buttonStyle(Soft())
        }
    }

    @ViewBuilder private var games: some View {
        let found = shop.found
        if shop.section == .adult && !shop.adults {
            adults
        } else if let catalogue = shop.catalogue {
            if found.isEmpty {
                note(tr("Здесь такой игры нет. Поищите на сайтах: игра оттуда тоже встанет на полку.", "There is no such game here. Look on the sites: a game from there goes to the shelf too.")) {
                    Button(tr("Искать на itch.io", "Search itch.io")) { open(itch) }.buttonStyle(Pill())
                    Button(tr("Искать на Game Jolt", "Search Game Jolt")) { open(gameJolt) }.buttonStyle(Pill(filled: false))
                }
            } else if shop.isFront {
                front(catalogue)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14, alignment: .top)], alignment: .leading, spacing: 16) {
                    ForEach(found) { game in Card(game: game) { open(game.page) } }
                }
                if shop.section == .adult {
                    Button(tr("Спрятать игры 18+", "Hide the 18+ games")) { (shop.adults, shop.section) = (false, .all) }.buttonStyle(Pill(filled: false))
                }
            }
        } else if shop.failed {
            note(tr("Список игр не загрузился. Проверьте интернет.", "The list of games did not load. Check the internet.")) {
                Button(tr("Ещё раз", "Try again")) { Task { await shop.open() } }.buttonStyle(Pill())
            }
        } else {
            ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    /// The game of the day and the beginning of every section.
    private func front(_ catalogue: Catalogue) -> some View {
        LazyVStack(alignment: .leading, spacing: 22) {
            if let game = catalogue.gameOfTheDay() { Banner(game: game) { open(game.page) } }
            ForEach(catalogue.shelves) { shelf in
                VStack(alignment: .leading, spacing: 10) {
                    Button { shop.section = shelf.id } label: {
                        HStack(spacing: 8) {
                            Text(shelf.id.name).font(.heading)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.brand)
                        }
                        .frame(minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(tr("Все игры: \(shelf.id.name)", "All games: \(shelf.id.name)"))
                    row {
                        LazyHStack(alignment: .top, spacing: 14) {
                            ForEach(shelf.games) { game in Card(game: game) { open(game.page) }.frame(width: 168) }
                        }
                    }
                }
            }
        }
    }

    /// Goes on up to the edge of the screen.
    private func row(@ViewBuilder content: () -> some View) -> some View {
        ScrollView(.horizontal, showsIndicators: false, content: content).scrollClipDisabled()
    }

    /// Nothing of them is shown before the answer.
    private var adults: some View {
        note(tr("Здесь игры для взрослых: в них бывают откровенные сцены и жестокость. Вам есть 18 лет?", "These games are for adults: some have explicit scenes and cruelty. Are you 18 or older?")) {
            Button(tr("Да, мне есть 18", "Yes, I am 18")) { shop.adults = true }.buttonStyle(Pill())
            Button(tr("Нет", "No")) { shop.section = .all }.buttonStyle(Pill(filled: false))
        }
    }

    private func note(_ text: String, @ViewBuilder actions: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(text).font(.text).frame(maxWidth: 520, alignment: .leading)
            HStack(spacing: 12) { actions() }
        }
        .padding(.top, 6)
    }

    private func open(_ address: URL) {
        writing = false
        site = Site(id: address)
    }

    /// The sites themselves know more games than the list. What is written in the field is searched there.
    private var itch: URL { search("https://itch.io/search", or: "https://itch.io/games/free/platform-windows") }
    private var gameJolt: URL { search("https://gamejolt.com/search/games", or: "https://gamejolt.com/games") }

    private func search(_ address: String, or all: String) -> URL {
        let words = shop.words.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? URL(string: all)! : URL(string: address)!.appending(queryItems: [URLQueryItem(name: "q", value: words)])
    }
}

/// A cover, or while there is none the color of the game with its name.
private struct Cover: View {
    let game: ShopGame
    let picture: UIImage?

    var body: some View {
        // The size comes from outside. A picture alone would push its neighbours away.
        Color.clear.overlay {
            if let picture {
                Image(uiImage: picture).resizable().scaledToFill().transition(.opacity)
            } else {
                let mark = game.page.absoluteString.utf8.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1) }
                Paint.all[Int(mark % UInt64(Paint.all.count))].field
                    .overlay(LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(alignment: .bottomLeading) {
                        Text(game.title).font(.face(.display, 15)).lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading).padding(12)
                    }
            }
        }
        .animation(.easeOut(duration: 0.3), value: picture == nil)
        .aspectRatio(315 / 250, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.14)))
    }
}

private struct Card: View {
    let game: ShopGame
    let action: () -> Void
    @State private var picture: UIImage?

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Cover(game: game, picture: picture)
                    .overlay(alignment: .topLeading) {
                        if game.checked == true {
                            Label(tr("Проверено", "Tried"), systemImage: "checkmark").font(.face(.bold, 12)).foregroundStyle(Color.ink)
                                .padding(.horizontal, 9).padding(.vertical, 4).background(Color.brand, in: Capsule.round).padding(8)
                        }
                    }
                Text(game.title).font(.face(.semibold, 14)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(game.title)
        .task { if let address = game.picture { picture = await ShopPictures.at(address) } }
    }
}

/// The game of the day before its own cover, large and out of focus.
private struct Banner: View {
    let game: ShopGame
    let action: () -> Void
    @State private var picture: UIImage?

    var body: some View {
        Button(action: action) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Игра дня", "Game of the day").uppercased()).font(.face(.bold, 13)).kerning(1).foregroundStyle(Color.brand)
                    Text(game.title).font(.title).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.leading)
                    Text(game.genres.compactMap { Genre(rawValue: $0)?.name }.prefix(3).joined(separator: " · ")).font(.face(.regular, 14)).opacity(0.8).lineLimit(1)
                    Text(tr("Открыть", "Open")).font(.heading).foregroundStyle(Color.ink)
                        .padding(.horizontal, 24).frame(minHeight: 40).background(Color.white, in: Capsule.round).padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Cover(game: game, picture: picture).frame(height: 136)
            }
            .padding(16)
            .background {
                Color(rgb: 0x1A0F3C).overlay {
                    if let picture { Image(uiImage: picture).resizable().scaledToFill().blur(radius: 28, opaque: true).overlay(Color.black.opacity(0.5)) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(tr("Игра дня: \(game.title)", "Game of the day: \(game.title)"))
        .task(id: game.id) { if let address = game.picture { picture = await ShopPictures.at(address) } }
    }
}

/// Gives way a little under the finger.
private struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A pill without a line around it: there are many of them side by side.
private struct Soft: ButtonStyle {
    var chosen = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong).lineLimit(1).fixedSize()
            .foregroundStyle(chosen ? Color.ink : .white)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(chosen ? Color.brand : Color.white.opacity(0.13), in: Capsule.round)
            .contentShape(Capsule.round)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// What is on its way from the internet.
private struct DownloadBar: View {
    let downloads: Downloads

    var body: some View {
        if let coming = downloads.coming {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Скачивается: \(coming.name)", "Downloading: \(coming.name)") + (coming.percent.map { "  \($0) %" } ?? "")).font(.strong).lineLimit(1)
                    if let percent = coming.percent { ProgressView(value: Double(percent), total: 100).tint(.brand) }
                    Text(tr("Можно выключить экран или поиграть. Не смахивайте приложение из списка открытых.", "You may turn the screen off or play. Do not swipe the app away.")).font(.face(.regular, 13))
                }
                Button(tr("Отменить", "Cancel"), action: downloads.stop).buttonStyle(Soft())
            }
        } else if let broken = downloads.broken {
            HStack(spacing: 12) {
                Text(tr("Скачивание прервалось: \(broken.name)", "The download broke off: \(broken.name)")).font(.strong).lineLimit(2)
                Spacer(minLength: 0)
                Button(tr("Продолжить", "Continue"), action: downloads.goOn).buttonStyle(Soft(chosen: true))
                Button(tr("Убрать", "Remove"), action: downloads.forget).buttonStyle(Soft())
            }
        }
    }
}
