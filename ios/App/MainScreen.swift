import SwiftUI
import UniformTypeIdentifiers

/// Everything outside a game: the shelf, the page of a game and the page of the phone.
struct MainScreen: View {
    @Bindable var model: AppModel
    @State private var choosing = false

    var body: some View {
        let game = model.game
        ZStack {
            (model.screen == .phone ? Color.black : game?.paint.field ?? .brand)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.3), value: game?.id)
            if model.screen == .games { backdrop(game) }
            VStack(spacing: 0) {
                TopBar(model: model, onAdd: { choosing = true })
                content(game).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12).padding(.vertical, 12)
            .ignoresSafeArea(edges: .bottom)
            if let game = model.accident {
                FailureView(failure: .closedBySystem, details: "", retry: { model.play(game) }, close: model.forgetAccident)
            }
        }
        .overlay(alignment: .bottom) { toast }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { model.add(folder) }
        }
    }

    @ViewBuilder private func content(_ game: Game?) -> some View {
        if model.screen == .phone {
            PhoneScreen(model: model)
        } else if model.loading {
            EmptyView()
        } else if model.adding {
            Busy()
        } else if let game {
            if model.screen == .details { Details(model: model, game: game).id(game.id) } else { Shelf(model: model, game: game) }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Игр пока нет").font(.title)
                Text("Выберите папку с Windows-игрой. Приложение само найдёт нужный файл и проверит, что может помешать запуску. Если игра в архиве, сначала коснитесь его в «Файлах»: он распакуется.").font(.text)
                Button("Добавить игру") { choosing = true }.buttonStyle(Pill())
            }
            .foregroundStyle(Color.ink).containerRelativeFrame(.horizontal) { width, _ in width * 0.5 }
        }
    }

    @ViewBuilder private func backdrop(_ game: Game?) -> some View {
        if let game {
            Backdrop(game: game, art: model.art, version: model.previews).id(game.id).transition(.opacity)
        } else {
            Mark(color: .ink).frame(width: 340, height: 270).padding(.trailing, 60)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        }
    }

    @ViewBuilder private var toast: some View {
        if let message = model.message {
            Text(message).font(.strong).foregroundStyle(.white)
                .padding(.horizontal, 22).padding(.vertical, 14)
                .background(Color.ink, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25)))
                .padding(16)
                .onTapGesture { model.message = nil }
                .task(id: message) {
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { model.message = nil }
                }
        }
    }
}

private struct TopBar: View {
    let model: AppModel
    let onAdd: () -> Void

    var body: some View {
        let dark = model.screen == .phone
        HStack(spacing: 0) {
            Mark(color: dark ? .brand : .ink).frame(width: 44, height: 34).padding(.trailing, 12)
            tab("Игры", selected: !dark) { model.screen = .games }
            tab("Добавить", selected: false, action: onAdd).disabled(model.adding || model.loading)
            tab("Телефон", selected: dark) { model.screen = .phone }
            Spacer()
            Clock()
        }
        .foregroundStyle(dark ? Color.white : Color.ink)
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        let dark = model.screen == .phone
        return Button(action: action) {
            Text(title).font(.strong)
                .foregroundStyle(selected ? (dark ? Color.ink : .white) : (dark ? .white : Color.ink))
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(selected ? (dark ? Color.white : .ink) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Time and battery: the system bar that shows them is hidden.
private struct Clock: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened) + battery).font(.strong).monospacedDigit()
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

    var body: some View {
        let field = game.paint.field
        GeometryReader { geometry in
            Group {
                if let preview = pictures?.preview {
                    Image(uiImage: preview).resizable().scaledToFill()
                        .frame(width: geometry.size.width * 0.72, height: geometry.size.height).clipped()
                        // The color of the game covers the places where text is.
                        .overlay(LinearGradient(stops: [.init(color: field, location: 0), .init(color: field.opacity(0), location: 0.35)], startPoint: .leading, endPoint: .trailing))
                        .overlay(LinearGradient(stops: [.init(color: field, location: 0), .init(color: field.opacity(0), location: 0.3)], startPoint: .top, endPoint: .bottom))
                } else if let icon = pictures?.icon {
                    Image(uiImage: icon).resizable().interpolation(.high).scaledToFill()
                        .frame(width: 200, height: 200).clipShape(RoundedRectangle(cornerRadius: 36))
                        .padding(.trailing, 72).padding(.top, 56)
                } else if pictures != nil {
                    Text(game.letter).font(.face(.display, 260)).foregroundStyle(Color.ink)
                        .padding(.trailing, 72).padding(.top, 40).accessibilityHidden(true)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .trailing)
        }
        .ignoresSafeArea()
        .task(id: version) { pictures = Pictures(preview: await art.preview(game), icon: await art.icon(game)) }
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
                            Cover(game: item, art: model.art, selected: item.id == game.id) {
                                if item.id == game.id { model.screen = .details } else { withAnimation(.snappy) { model.select(item) } }
                            }
                        }
                    }
                }
                .frame(height: 124)
                .onChange(of: game.id) { withAnimation { scroll.scrollTo(game.id) } }
            }
            .padding(.top, 8)
            VStack(alignment: .leading, spacing: 4) {
                Text(game.title).font(.title).lineLimit(2).minimumScaleFactor(0.6)
                if let phone = model.phone { Text(verdict(forecast(game.report, on: phone))).font(.strong) }
                HStack(spacing: 12) {
                    Button("Играть") { model.play(game) }.buttonStyle(Pill())
                    Button("Об игре") { model.screen = .details }.buttonStyle(Pill(filled: false))
                }
                .padding(.top, 8)
            }
            .foregroundStyle(Color.ink)
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in width * 0.58 }
            .frame(maxHeight: .infinity)
        }
    }
}

private struct Cover: View {
    let game: Game
    let art: Art
    let selected: Bool
    let action: () -> Void
    @State private var icon: UIImage?
    @State private var looked = false

    var body: some View {
        let size: CGFloat = selected ? 120 : 86
        let shape = RoundedRectangle(cornerRadius: 20)
        Button(action: action) {
            ZStack {
                game.paint.pale
                if let icon {
                    Image(uiImage: icon).resizable().interpolation(.high).scaledToFill()
                } else if looked {
                    Text(game.letter).font(.face(.display, selected ? 56 : 40)).foregroundStyle(Color.ink)
                }
            }
            .frame(width: size, height: size).clipShape(shape)
            .overlay(shape.strokeBorder(selected ? Color.ink : .clear, lineWidth: 4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(game.title).accessibilityAddTraits(selected ? .isSelected : [])
        .task(id: game.exe) {
            icon = await art.icon(game)
            looked = true
        }
    }
}

private struct Busy: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Копирую игру…").font(.title)
            Text("Большая игра копируется несколько минут. Не закрывайте приложение.").font(.text)
            ProgressView().progressViewStyle(.linear).tint(.ink).frame(width: 340)
        }
        .foregroundStyle(Color.ink)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
