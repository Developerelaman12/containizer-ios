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
                Text("Добавить игру").font(.title)
                HStack(alignment: .top, spacing: 24) {
                    way("Архив ZIP", "Так игры скачиваются с сайтов. Распаковывать не нужно.") {
                        Button("Выбрать архив") { choose(.zip) }.buttonStyle(Pill())
                    }
                    way("Папка", "Если игра уже распакована.") {
                        Button("Выбрать папку") { choose(.folder) }.buttonStyle(Pill(filled: false))
                    }
                    way("Ещё нет игры?", "На itch.io много бесплатных. Скачивайте версию для Windows.") {
                        Link("Открыть itch.io", destination: URL(string: "https://itch.io/games/free/platform-windows")!).buttonStyle(Pill(filled: false))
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
    let cancel: () -> Void
    @Environment(\.night) private var night

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch adding {
            case .folder:
                Text("Копирую игру…").font(.title)
                note
                ProgressView().progressViewStyle(.linear)
            case .archive(let percent):
                Text("Распаковываю игру…").font(.title)
                note
                ProgressView(value: Double(percent), total: 100)
                Button("Отменить", action: cancel).buttonStyle(Pill(filled: false)).padding(.top, 4)
            }
        }
        .frame(width: 420, alignment: .leading)
        .tint(night ? Color.white : .ink).foregroundStyle(.line)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var note: some View { Text("С большой игрой это несколько минут. Не закрывайте приложение.").font(.text) }
}
