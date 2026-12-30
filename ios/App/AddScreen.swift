import SwiftUI
import UniformTypeIdentifiers

/// Where a new game comes from. Nothing here needs a computer.
struct AddScreen: View {
    let model: AppModel
    @State private var choosing = false
    @State private var type = UTType.zip

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text(tr("Добавить игру", "Add a game")).font(.title)
                HStack(alignment: .top, spacing: 24) {
                    way(tr("Архив ZIP", "ZIP archive"), tr("Так игры скачиваются с сайтов. Распаковывать не нужно.", "This is how websites give out games. No need to unpack it.")) {
                        Button(tr("Выбрать архив", "Choose archive")) { choose(.zip) }.buttonStyle(Pill())
                    }
                    way(tr("Папка", "Folder"), tr("Если игра уже распакована.", "If the game is already unpacked.")) {
                        Button(tr("Выбрать папку", "Choose folder")) { choose(.folder) }.buttonStyle(Pill(filled: false))
                    }
                    way(tr("Ещё нет игры?", "No game yet?"), tr("В библиотеке тысячи бесплатных, с поиском и жанрами.", "The library has thousands of free ones, with search and genres.")) {
                        Button(tr("Открыть библиотеку", "Open the library")) { model.screen = .shop }.buttonStyle(Pill(filled: false))
                    }
                }
            }
            .padding(.top, 14).padding(.bottom, 24)
        }
        .foregroundStyle(.line)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [type]) { result in
            if case .success(let source) = result { model.add(source) }
        }
    }

    private func choose(_ type: UTType) {
        self.type = type
        choosing = true
    }

    private func way(_ title: String, _ text: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.heading)
            // As tall as the longest one, so that the buttons are in one row.
            Text(text).font(.text).frame(minHeight: 62, alignment: .top)
            action()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A game is on its way to the shelf.
struct Busy: View {
    let adding: AppModel.Adding
    /// Known if it comes from the library.
    let parcel: Parcel?
    let cancel: () -> Void
    @Environment(\.night) private var night

    var body: some View {
        HStack(spacing: 40) {
            texts
            if let parcel, parcel.title != nil, case .archive(let percent) = adding {
                ParcelCover(parcel: parcel).overlay(Ring(share: Double(percent) / 100)).frame(width: 230).frame(maxWidth: .infinity)
            } else {
                Vivo(.download, size: 200).frame(maxWidth: .infinity)
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch adding {
            case .folder:
                Text(tr("Копирую игру…", "Copying the game…")).font(.title)
                note
                ProgressView().progressViewStyle(.linear)
            case .archive(let percent):
                Text(tr("Распаковываю игру…", "Unpacking the game…")).font(.title)
                note
                ProgressView(value: Double(percent), total: 100)
                Button(tr("Отменить", "Cancel"), action: cancel).buttonStyle(Pill(filled: false)).padding(.top, 4)
            }
        }
        .frame(width: 420, alignment: .leading)
        .tint(night ? Color.white : .ink).foregroundStyle(.line)
    }

    private var note: some View { Text(tr("С большой игрой это несколько минут. Не закрывайте приложение.", "A large game takes a few minutes. Do not close the app.")).font(.text) }
}
