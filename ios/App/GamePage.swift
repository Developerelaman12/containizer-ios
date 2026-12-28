import SwiftUI

/// The page of a game of the library: what it is, how it looks and one button that brings it to the shelf.
struct GamePage: View {
    private struct Site: Identifiable { let id: URL }

    private enum Stage: Equatable {
        case reading, closed, ready, asking, coming, broken, landed
        /// How much is unpacked, in percent.
        case unpacking(Int)
    }

    let model: AppModel
    let game: ShopGame
    @State private var visit: ShopVisit
    @State private var page: ShopPage?
    @State private var isClosed = false
    /// The player prefers another one of its files.
    @State private var chosen: ShopPage.File?
    @State private var cover: UIImage?
    @State private var scene: UIImage?
    @State private var isLong = false
    @State private var shown: ShopPage.Picture?
    @State private var site: Site?
    /// The end: the cover jumps for joy and goes to its place on the shelf.
    @State private var isHappy = false
    @State private var isFlying = false
    @State private var place = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var calm

    init(model: AppModel, game: ShopGame) {
        (self.model, self.game) = (model, game)
        _visit = State(initialValue: ShopVisit(game.page))
    }

    private var stage: Stage {
        if model.landed { return .landed }
        if model.unpacking?.page == game.page, case .archive(let percent) = model.adding { return .unpacking(percent) }
        if model.downloads.coming?.parcel.page == game.page { return .coming }
        if model.asking?.page == game.page { return .asking }
        if model.downloads.broken?.parcel.page == game.page { return .broken }
        return page != nil ? .ready : isClosed ? .closed : .reading
    }

    private var file: ShopPage.File? { page?.isPaid == true ? nil : chosen ?? page?.fitting.first }

    var body: some View {
        GeometryReader { screen in
            ZStack(alignment: .topLeading) {
                backdrop.opacity(isFlying ? 0 : 1)
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .center, spacing: 32) {
                            head.opacity(isFlying ? 0 : 1)
                            tank(on: screen)
                        }
                        .frame(minHeight: max(screen.size.height - 40, 0), alignment: .center)
                        Group {
                            pictures
                            words
                            foot
                        }
                        .opacity(isFlying ? 0 : 1)
                    }
                    .padding(.horizontal, 12).padding(.bottom, 28)
                }
                .scrollClipDisabled()
                if stage != .landed {
                    Button(tr("Назад в библиотеку", "Back to the library"), systemImage: "chevron.left") {
                        withAnimation(.easeOut(duration: 0.25)) { model.shop.chosen = nil }
                    }
                    .buttonStyle(Round()).padding(12)
                }
            }
        }
        .foregroundStyle(.white).environment(\.night, true)
        .sensoryFeedback(.impact(weight: .medium), trigger: stage == .coming) { _, new in new }
        .sensoryFeedback(.success, trigger: model.landed) { _, new in new }
        .fullScreenCover(item: $site) { ShopSite(model: model, address: $0.id) }
        .fullScreenCover(item: $shown) { Gallery(pictures: page?.pictures ?? [], first: $0) }
        .task { if let address = game.picture { cover = await ShopPictures.at(address) } }
        .task { await look() }
        .task(id: model.landed) { if model.landed { await finish() } }
    }

    private func look() async {
        isClosed = false
        do {
            let page = try await visit.look()
            withAnimation(.easeOut(duration: 0.3)) { self.page = page }
            if let first = page.pictures.first, let picture = await ShopPictures.at(first.whole, side: 1600) {
                withAnimation(.easeInOut(duration: 0.8)) { scene = picture }
            }
        } catch {
            if !Task.isCancelled { isClosed = true }
        }
    }

    private func finish() async {
        withAnimation(.spring(duration: 0.5, bounce: 0.55)) { isHappy = true }
        try? await Task.sleep(for: .seconds(1.1))
        withAnimation(.easeInOut(duration: 0.6)) { isFlying = true }
        try? await Task.sleep(for: .seconds(0.6))
        model.settle()
    }

    // MARK: Parts

    private var backdrop: some View {
        Color(rgb: 0x0B0722)
            .overlay {
                if let scene {
                    Image(uiImage: scene).resizable().scaledToFill().transition(.opacity)
                } else if let cover {
                    Image(uiImage: cover).resizable().scaledToFill().blur(radius: 40, opaque: true).transition(.opacity)
                }
            }
            .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.88), location: 0.1), .init(color: .black.opacity(0.62), location: 0.55), .init(color: .black.opacity(0.35), location: 1)], startPoint: .leading, endPoint: .trailing))
            .overlay(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.7)], startPoint: .center, endPoint: .bottom))
            .clipped().ignoresSafeArea().accessibilityHidden(true)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(game.title).font(.face(.display, 30)).lineLimit(3).minimumScaleFactor(0.55).multilineTextAlignment(.leading)
            Text(facts).font(.strong).opacity(0.85).lineLimit(2)
            action.frame(maxWidth: 380, minHeight: 104, alignment: .topLeading).padding(.top, 6)
        }
        .padding(.top, 44).frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.3), value: stage)
    }

    private var facts: String {
        let genres = game.genres.compactMap { Genre(rawValue: $0)?.name }.prefix(2)
        let rating = page?.rating.map { "★ " + String(format: "%.1f", $0).replacingOccurrences(of: ".", with: tr(",", ".")) }
        return ([page?.author, rating].compactMap { $0 } + genres + (game.checked == true ? [tr("Проверено на iPhone", "Tried on an iPhone")] : [])).joined(separator: "  ·  ")
    }

    @ViewBuilder private var action: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch stage {
            case .reading, .asking:
                ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 50).background(Color.white.opacity(0.16), in: Capsule.round)
                    .accessibilityLabel(tr("Подождите", "Wait"))
            case .closed:
                Button(tr("Ещё раз", "Try again")) { Task { await look() } }.buttonStyle(Wide())
                note(tr("Страница игры не открылась. Проверьте интернет.", "The page of the game did not open. Check the internet."))
            case .ready:
                ready
            case .coming:
                if let coming = model.downloads.coming {
                    HStack(spacing: 10) {
                        Bar(share: coming.share, text: coming.percent.map { "\($0) %" } ?? tr("Начинаю…", "Starting…"))
                        Button(tr("Отменить", "Cancel"), systemImage: "xmark", action: model.downloads.stop).buttonStyle(Round(size: 50, back: .white.opacity(0.16)))
                    }
                    note(coming.numbers.map { $0 + "\n" } ?? "", tr("Можно выключить экран или поиграть. Не смахивайте приложение.", "You may turn the screen off or play. Do not swipe the app away."))
                }
            case .broken:
                HStack(spacing: 10) {
                    Button(tr("Продолжить", "Continue"), action: model.goOn).buttonStyle(Wide())
                    Button(tr("Убрать", "Remove"), action: model.downloads.forget).buttonStyle(Chip())
                }
                note(tr("Скачивание прервалось.", "The download broke off."))
            case .unpacking(let percent):
                Bar(share: Double(percent) / 100, text: tr("Распаковываю: \(percent) %", "Unpacking: \(percent) %"), tint: .white)
                note(tr("Осталось чуть-чуть. Не закрывайте приложение.", "Almost there. Do not close the app."))
            case .landed:
                Bar(share: 1, text: tr("Готово", "Done"))
            }
        }
    }

    @ViewBuilder private var ready: some View {
        if let page, let file {
            Button { model.bring(Parcel(game, file), visit) } label: {
                Label(tr("Скачать", "Download") + (file.size.map { "  ·  " + Amount.bytes($0) } ?? ""), systemImage: "arrow.down")
            }
            .buttonStyle(Wide()).accessibilityLabel(tr("Скачать", "Download"))
            if page.fitting.count > 1 {
                Menu {
                    ForEach(page.fitting) { other in
                        Button(other.name + (other.size.map { ", " + Amount.bytes($0) } ?? "")) { chosen = other }
                    }
                } label: {
                    Text(tr("Версия: ", "Version: ") + file.name + "  ▾").font(.face(.semibold, 14)).lineLimit(1).truncationMode(.middle).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else if let page {
            Button(tr("Скачать у автора", "Get it from the author")) { site = Site(id: game.page) }.buttonStyle(Wide())
            note(page.isPaid ? tr("Автор теперь продаёт эту игру.", "The author sells this game now.")
                : page.files.isEmpty ? tr("Откроется страница автора. Нажмите там Download, и игра сама встанет на полку.", "The page of the author opens. Press Download there, and the game goes to the shelf by itself.")
                : tr("Автор выложил игру не в ZIP, а приложение открывает только ZIP.", "The author gives the game in another form than ZIP, and the app opens only ZIP."))
        }
    }

    private func note(_ texts: String...) -> some View {
        Text(texts.joined()).font(.face(.regular, 14)).monospacedDigit().opacity(0.85).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The cover

    private var level: Double? {
        switch stage {
        case .coming: return model.downloads.coming?.share ?? 0
        case .asking: return 0
        case .broken: return model.downloads.broken?.share ?? 0
        default: return nil
        }
    }

    private func tank(on screen: GeometryProxy) -> some View {
        var way = CGSize.zero, scale: CGFloat = isHappy ? 1.05 : 1, light = 1.0
        if isFlying && calm {
            light = 0
        } else if isFlying {
            // Where the first game stands on the shelf.
            way = CGSize(width: screen.safeAreaInsets.leading + 72 - place.midX, height: screen.safeAreaInsets.top + 128 - place.midY)
            scale = 120 / max(place.height, 1)
            light = 0.2
        }
        return filling
            .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
            .frame(width: 290)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !isFlying { place = $0 } }
            .scaleEffect(scale).offset(way).opacity(light)
    }

    private var filling: some View {
        Tank(level: level, corner: 18, sky: stage == .coming ? 80 : nil) { ShopCover(game: game, picture: cover, corner: 18) }
            .overlay { if case .unpacking(let percent) = stage { Ring(share: Double(percent) / 100, corner: 18).transition(.opacity) } }
            .overlay { if isHappy { check.transition(.scale.combined(with: .opacity)) } }
    }

    private var check: some View {
        Image(systemName: "checkmark").font(.system(size: 34, weight: .heavy)).foregroundStyle(Color.ink)
            .frame(width: 76, height: 76).background(Color.brand, in: Capsule.round).shadow(color: .brand.opacity(0.7), radius: 18)
    }

    // MARK: Below

    @ViewBuilder private var pictures: some View {
        if let pictures = page?.pictures, !pictures.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(pictures) { picture in
                        Button { shown = picture } label: { Shot(address: picture.small, side: 800).frame(height: 168).clipShape(RoundedRectangle(cornerRadius: 14)) }
                            .buttonStyle(.plain).accessibilityLabel(tr("Кадр из игры", "A picture of the game"))
                    }
                }
            }
            .scrollClipDisabled().frame(height: 168)
        }
    }

    @ViewBuilder private var words: some View {
        if let text = page?.text, !text.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Об игре", "About")).font(.heading)
                Text(text.prefix(60).joined(separator: "\n")).font(.text).lineSpacing(4).lineLimit(isLong ? nil : 5).opacity(0.9)
                    .frame(maxWidth: 640, alignment: .leading)
                if text.count > 5 || text.joined().count > 400 {
                    Button(isLong ? tr("Свернуть", "Less") : tr("Читать дальше", "Read on")) { withAnimation { isLong.toggle() } }.buttonStyle(Chip())
                }
            }
        }
    }

    /// Where the game comes from. Small, but always there: it is the author's work.
    private var foot: some View {
        HStack(spacing: 18) {
            Text(page?.author.map { tr("Игру бесплатно раздаёт её автор, \($0).", "The game is given away by its author, \($0).") } ?? tr("Игру бесплатно раздаёт её автор.", "The game is given away by its author.")).lineLimit(1)
            Button(tr("Страница автора", "The author's page")) { site = Site(id: game.page) }.buttonStyle(.plain).underline()
        }
        .font(.face(.regular, 12)).opacity(0.5).padding(.top, 8)
    }
}

extension Parcel {
    init(_ game: ShopGame, _ file: ShopPage.File) {
        // A name for the disk.
        let name = game.title.map { "/:\\".contains($0) ? "-" : String($0) }.joined()
        self.init(name: name + ".zip", title: game.title, picture: game.picture, page: game.page, file: file)
    }
}

/// The main button of the page. As large as the bar that takes its place.
struct Wide: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.heading).lineLimit(1).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 50).background(Color.brand, in: Capsule.round).contentShape(Capsule.round)
            .scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A round button with a sign only. Its name is for those who listen.
private struct Round: ButtonStyle {
    var size: CGFloat = 44
    var back = Color.black.opacity(0.45)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(back, in: Capsule.round).contentShape(Capsule.round)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct Shot: View {
    let address: URL
    let side: Int
    @State private var picture: UIImage?

    var body: some View {
        ZStack {
            if let picture {
                Image(uiImage: picture).resizable().scaledToFit().transition(.opacity)
            } else {
                Color.white.opacity(0.08).aspectRatio(16 / 9, contentMode: .fit)
            }
        }
        .animation(.easeOut(duration: 0.3), value: picture == nil)
        .task { picture = await ShopPictures.at(address, side: side) }
    }
}

/// The pictures of a game over the whole screen.
private struct Gallery: View {
    let pictures: [ShopPage.Picture]
    let first: ShopPage.Picture
    @State private var now: URL?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView(selection: $now) {
            ForEach(pictures) { picture in
                Shot(address: picture.whole, side: 1800).frame(maxWidth: .infinity, maxHeight: .infinity).tag(Optional(picture.id))
            }
        }
        .tabViewStyle(.page).ignoresSafeArea().background(Color.black.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            Button(tr("Закрыть", "Close"), systemImage: "xmark") { dismiss() }.buttonStyle(Round()).padding(12)
        }
        .onAppear { now = first.id }
    }
}
