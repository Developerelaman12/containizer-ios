import SwiftUI

/// The library: free games from the internet, with search and genres.
struct ShopScreen: View {
    private struct Site: Identifiable {
        let id: URL
    }

    let model: AppModel
    @State private var site: Site?
    @FocusState private var writing: Bool
    @Environment(\.night) private var night

    private var shop: Shop { model.shop }

    var body: some View {
        @Bindable var shop = shop
        let found = shop.found, asks = shop.section == .adult && !shop.adults
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    TextField("", text: $shop.words, prompt: Text(tr("Найти игру", "Find a game")).foregroundStyle(Line().opacity(0.6)))
                        .font(.text).focused($writing).submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .padding(.horizontal, 18).frame(maxWidth: 340, minHeight: 44)
                        .overlay(Capsule.round.strokeBorder(.line, lineWidth: 2))
                    Spacer(minLength: 0)
                    Button("itch.io") { open(itch) }.buttonStyle(Chip())
                    Button("Game Jolt") { open(gameJolt) }.buttonStyle(Chip())
                }
                DownloadBar(downloads: model.downloads)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Catalogue.Section.list, id: \.self) { section in
                            Button(section.name) { shop.section = section }.buttonStyle(Chip(chosen: section == shop.section))
                                .accessibilityAddTraits(section == shop.section ? .isSelected : [])
                        }
                    }
                }
                if asks {
                    adults
                } else if shop.catalogue == nil {
                    if shop.failed {
                        note(tr("Список игр не загрузился. Проверьте интернет.", "The list of games did not load. Check the internet.")) {
                            Button(tr("Ещё раз", "Try again")) { Task { await shop.open() } }.buttonStyle(Pill())
                        }
                    } else {
                        ProgressView().tint(night ? Color.white : .ink).frame(maxWidth: .infinity, minHeight: 120)
                    }
                } else if found.isEmpty {
                    note(tr("Здесь такой игры нет. Поищите на сайтах: игра оттуда тоже встанет на полку.", "There is no such game here. Look on the sites: a game from there goes to the shelf too.")) {
                        Button(tr("Искать на itch.io", "Search itch.io")) { open(itch) }.buttonStyle(Pill())
                        Button(tr("Искать на Game Jolt", "Search Game Jolt")) { open(gameJolt) }.buttonStyle(Pill(filled: false))
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14, alignment: .top)], alignment: .leading, spacing: 16) {
                        ForEach(found) { game in Card(game: game) { open(game.page) } }
                    }
                    if shop.section == .adult {
                        Button(tr("Спрятать игры 18+", "Hide the 18+ games")) { (shop.adults, shop.section) = (false, .all) }.buttonStyle(Pill(filled: false))
                    }
                }
            }
            .padding(.top, 12).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .foregroundStyle(.line)
        .fullScreenCover(item: $site) { ShopSite(model: model, address: $0.id) }
        .task { await shop.open() }
        .onDisappear(perform: ShopPictures.forget)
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

private struct Card: View {
    let game: ShopGame
    let action: () -> Void
    @State private var picture: UIImage?

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Color.brand.overlay {
                    if let picture {
                        Image(uiImage: picture).resizable().scaledToFill()
                    } else {
                        Text(game.title.prefix(1).uppercased()).font(.face(.display, 44)).foregroundStyle(Color.ink)
                    }
                }
                .aspectRatio(315 / 250, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .topLeading) {
                    if game.checked == true {
                        Text(tr("Проверено", "Tried")).font(.face(.bold, 12)).foregroundStyle(Color.ink)
                            .padding(.horizontal, 9).padding(.vertical, 4).background(Color.brand, in: Capsule.round).padding(7)
                    }
                }
                Text(game.title).font(.face(.semibold, 14)).lineLimit(2).multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(game.title)
        .task { if let address = game.picture { picture = await ShopPictures.at(address) } }
    }
}

/// What is on its way from the internet.
private struct DownloadBar: View {
    let downloads: Downloads
    @Environment(\.night) private var night

    var body: some View {
        if let coming = downloads.coming {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Скачивается: \(coming.name)", "Downloading: \(coming.name)") + (coming.percent.map { "  \($0) %" } ?? "")).font(.strong).lineLimit(1)
                    if let percent = coming.percent { ProgressView(value: Double(percent), total: 100).tint(night ? Color.white : .ink) }
                    Text(tr("Можно выключить экран или поиграть. Не смахивайте приложение из списка открытых.", "You may turn the screen off or play. Do not swipe the app away.")).font(.face(.regular, 13))
                }
                Button(tr("Отменить", "Cancel"), action: downloads.stop).buttonStyle(Chip())
            }
        } else if let broken = downloads.broken {
            HStack(spacing: 12) {
                Text(tr("Скачивание прервалось: \(broken.name)", "The download broke off: \(broken.name)")).font(.strong).lineLimit(2)
                Spacer(minLength: 0)
                Button(tr("Продолжить", "Continue"), action: downloads.goOn).buttonStyle(Chip(chosen: true))
                Button(tr("Убрать", "Remove"), action: downloads.forget).buttonStyle(Chip())
            }
        }
    }
}
