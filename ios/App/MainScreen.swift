import SwiftUI

/// Everything outside a game: the shelf, the page of a game, the page of the phone and the place where games are added.
struct MainScreen: View {
    let model: AppModel

    var body: some View {
        let game = model.game, phone = model.screen == .phone, shop = model.screen == .shop
        ZStack {
            if model.session?.phase == .playing {
                // A game needs all the memory there is.
                Color.black.ignoresSafeArea()
            } else if model.night {
                Sky(color: phone || shop ? .brand : game?.paint.field ?? .brand, still: model.session != nil).transition(.opacity)
            } else if phone {
                Color.black.ignoresSafeArea().transition(.opacity)
            } else {
                Haze().transition(.opacity)
            }
            if model.screen == .games { backdrop(game) }
            VStack(spacing: 0) {
                TopBar(model: model)
                content(game).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12).padding(.vertical, 12)
            .ignoresSafeArea(edges: .bottom)
            if let chosen = model.shop.chosen, model.session == nil {
                GamePage(model: model, game: chosen).id(chosen.id)
                    // Without a way out of its own: at the end only the cover is left of it, and that is on the shelf already.
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)), removal: model.landed ? .identity : .opacity))
            }
            if let game = model.accident {
                FailureView(failure: .closedBySystem, isCured: model.isCured, details: "",
                            report: { await ReportSender.send(game: game.title, failure: .closedBySystem, details: "", lastTime: true) }, retry: { model.play(game) }, close: model.forgetAccident)
            } else if let step = model.lesson, !model.loading, model.session == nil, model.shop.chosen == nil {
                Lessons(model: model, step: step).transition(.opacity)
            }
        }
        .environment(\.night, model.night)
        .animation(.easeInOut(duration: 2), value: model.night)
        .overlay(alignment: .bottom) { toast }
    }

    @ViewBuilder private func content(_ game: Game?) -> some View {
        if model.screen == .phone {
            PhoneScreen(model: model)
        } else if model.loading {
            EmptyView()
        } else if let adding = model.adding {
            Busy(adding: adding, parcel: model.unpacking, cancel: model.stopAdding)
        } else if model.screen == .add {
            AddScreen(model: model)
        } else if model.screen == .shop {
            ShopScreen(model: model)
        } else if let game {
            if model.screen == .details { Details(model: model, game: game).id(game.id) } else { Shelf(model: model, game: game) }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Игр пока нет", "No games yet")).font(.title)
                Text(tr("Выберите архив или папку с Windows-игрой. Приложение само найдёт нужный файл и проверит, что может помешать запуску.", "Choose an archive or a folder with a Windows game. The app finds the right file by itself and checks what may keep the game from starting.")).font(.text)
                HStack(spacing: 12) {
                    Button(tr("Найти игру", "Find a game")) { model.screen = .shop }.buttonStyle(Pill())
                    Button(tr("Добавить свою", "Add my own")) { model.screen = .add }.buttonStyle(Pill(filled: false))
                }
            }
            .foregroundStyle(.line).containerRelativeFrame(.horizontal) { width, _ in width * 0.5 }
        }
    }

    @ViewBuilder private func backdrop(_ game: Game?) -> some View {
        if let game {
            Backdrop(game: game, art: model.art, version: model.previews).id(game.id).transition(.opacity)
        } else {
            Vivo(.hello, size: 250).padding(.trailing, 70)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        }
    }

    @ViewBuilder private var toast: some View {
        if let message = model.message {
            Text(message).font(.strong).foregroundStyle(.white)
                .padding(.horizontal, 22).padding(.vertical, 14)
                .background(Color.ink, in: Capsule.round)
                .overlay(Capsule.round.strokeBorder(Color.white.opacity(0.25)))
                .padding(16)
                .onTapGesture {
                    if message == model.renewal.warning { model.screen = .phone }
                    model.message = nil
                }
                .task(id: message) {
                    // This one waits for a touch: tomorrow it would be too late.
                    guard message != model.renewal.warning else { return }
                    try? await Task.sleep(for: .seconds(Double(ProcessInfo.processInfo.environment["MESSAGE"] ?? "") ?? 5))
                    if !Task.isCancelled { model.message = nil }
                }
        }
    }
}

private struct TopBar: View {
    let model: AppModel

    private var phone: Bool { model.screen == .phone }
    private var dark: Bool { phone || model.night }

    var body: some View {
        HStack(spacing: 0) {
            Mark(color: dark ? .brand : .ink).frame(width: 44, height: 34).padding(.trailing, 12)
            tab(tr("Игры", "Games"), .games, selected: model.screen == .games || model.screen == .details) { model.screen = .games }
            tab(tr("Библиотека", "Library"), .shop, selected: model.screen == .shop) { model.screen = .shop }.disabled(model.loading)
            tab(tr("Добавить", "Add"), .add, selected: model.screen == .add) { model.screen = .add }.disabled(model.loading)
            tab(tr("Телефон", "Phone"), .phone, selected: phone) { model.screen = .phone }
            Spacer(minLength: 8)
            if let coming = model.downloads.coming, model.screen != .shop {
                Button { model.screen = .shop } label: {
                    Label(coming.percent.map { "\($0) %" } ?? "…", systemImage: "arrow.down").font(.strong).monospacedDigit()
                        // Only the light behind them moves: numbers that fade into each other cannot be read.
                        .transaction { $0.animation = nil }
                        .padding(.horizontal, 14).frame(height: 34)
                        .background(alignment: .leading) {
                            GeometryReader { place in (dark ? Color.brand.opacity(0.45) : Color.leaf).frame(width: place.size.width * (coming.share ?? 0)) }
                        }
                        .background((dark ? Color.white : Color.ink).opacity(0.14)).clipShape(Capsule.round)
                        .animation(.easeOut(duration: 1), value: coming.share)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.trailing, 14)
            }
            Clock()
        }
        .foregroundStyle(dark ? Color.white : Color.ink)
    }

    private func tab(_ title: String, _ screen: AppModel.Screen, selected: Bool, action: @escaping () -> Void) -> some View {
        // Vivo is speaking about this one.
        let shown = model.lesson.map { Lessons.all.indices.contains($0) && Lessons.all[$0].tab == screen } ?? false
        return tabButton(title, selected: selected, shown: shown, action: action)
    }

    private func tabButton(_ title: String, selected: Bool, shown: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.strong)
                .foregroundStyle(selected ? (dark ? Color.ink : .white) : (dark ? .white : Color.ink))
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(selected ? (dark ? Color.white : .ink) : .clear, in: Capsule.round)
                .overlay(Capsule.round.strokeBorder(Color.leaf, lineWidth: 3).padding(-4).opacity(shown ? 1 : 0))
                .contentShape(Capsule.round)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Time and battery: the system bar that shows them is hidden.
private struct Clock: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened) + battery).font(.strong)
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
    }

    private var battery: String {
        let level = UIDevice.current.batteryLevel
        return level < 0 ? "" : "   \(Int((level * 100).rounded()))%"
    }
}

/// Behind the games: the chosen preview, or else the game's icon, or else its first letter.
private struct Backdrop: View {
    private struct Pictures { let preview, icon: UIImage? }

    let game: Game
    let art: Art
    let version: Int
    @State private var pictures: Pictures?
    @State private var near = false
    @Environment(\.night) private var night

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let preview = pictures?.preview {
                    Image(uiImage: preview).resizable().scaledToFill()
                        .frame(width: geometry.size.width * 0.72, height: geometry.size.height).clipped()
                        // Only the background is left where text is.
                        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35)], startPoint: .leading, endPoint: .trailing) }
                        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)], startPoint: .top, endPoint: .bottom) }
                } else if let icon = pictures?.icon {
                    Image(uiImage: icon).resizable().interpolation(.high).scaledToFill()
                        .frame(width: 200, height: 200).clipShape(RoundedRectangle(cornerRadius: 36))
                        .padding(.trailing, 72).padding(.top, 56)
                } else if pictures != nil {
                    Text(game.letter).font(.face(.display, 260)).foregroundStyle(night ? game.paint.field : .ink)
                        .padding(.trailing, 72).padding(.top, 40).accessibilityHidden(true)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .trailing)
            .scaleEffect(near || pictures?.preview != nil ? 1 : 0.8, anchor: .trailing)
            .opacity(near ? 1 : 0)
        }
        .ignoresSafeArea()
        .task(id: version) {
            pictures = Pictures(preview: await art.preview(game), icon: await art.icon(game))
            withAnimation(.spring(duration: 0.6, bounce: 0.2)) { near = true }
        }
    }
}

private struct Shelf: View {
    let model: AppModel
    let game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .bottom, spacing: 12) {
                        ForEach(model.games) { item in
                            Cover(game: item, art: model.art, selected: item.id == game.id, move: { model.cover = $0 }) {
                                if item.id == game.id { model.screen = .details } else { withAnimation(Cover.growing) { model.choose(item) } }
                            }
                        }
                    }
                }
                .frame(height: 124)
                .onChange(of: game.id) { withAnimation(Cover.growing) { scroll.scrollTo(game.id) } }
            }
            .padding(.top, 8)
            VStack(alignment: .leading, spacing: 4) {
                Text(game.title).font(.title).lineLimit(2).minimumScaleFactor(0.6)
                if let phone = model.phone { Text(verdict(forecast(game.report, on: phone))).font(.strong) }
                HStack(spacing: 12) {
                    Button(tr("Играть", "Play")) { model.play(game) }.buttonStyle(Pill())
                    Button(tr("Об игре", "About")) { model.screen = .details }.buttonStyle(Pill(filled: false))
                }
                .padding(.top, 8)
            }
            .foregroundStyle(.line)
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in width * 0.58 }
            .frame(maxHeight: .infinity)
        }
    }
}

/// A game on the shelf. The chosen one grows.
private struct Cover: View {
    static let growing = Animation.spring(duration: 0.55, bounce: 0.25)
    private static let large: CGFloat = 120, small: CGFloat = 86

    let game: Game
    let art: Art
    let selected: Bool
    /// Told where the chosen cover is.
    let move: (CGRect) -> Void
    let action: () -> Void
    @Environment(\.night) private var night

    var body: some View {
        let size = selected ? Self.large : Self.small
        Button(action: action) {
            // Always the same picture, only smaller or larger: so it grows evenly.
            Tile(game: game, art: art, size: Self.large)
                .overlay(Tile.shape(Self.large).strokeBorder(night ? Color.white : Color.deep, lineWidth: 4).opacity(selected ? 1 : 0))
                .scaleEffect(size / Self.large, anchor: .bottomLeading)
                .frame(width: size, height: size, alignment: .bottomLeading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(game.title).accessibilityAddTraits(selected ? .isSelected : [])
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if selected { move($0) } }
    }
}

/// The icon of a game, or else its first letter.
struct Tile: View {
    let game: Game
    let art: Art
    let size: CGFloat
    @State private var icon: UIImage?
    @State private var looked = false

    static func shape(_ size: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: size / 5) }

    var body: some View {
        ZStack {
            game.paint.pale
            if let icon = icon ?? art.knownIcon(game) {
                Image(uiImage: icon).resizable().interpolation(.high).scaledToFill()
            } else if looked {
                Text(game.letter).font(.face(.display, size * 0.46)).foregroundStyle(Color.ink)
            }
        }
        .frame(width: size, height: size).clipShape(Self.shape(size))
        .task(id: game.exe) {
            icon = await art.icon(game)
            looked = true
        }
    }
}
