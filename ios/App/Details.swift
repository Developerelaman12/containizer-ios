import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The page of one game.
struct Details: View {
    let model: AppModel
    let game: Game
    @State private var picture: PhotosPickerItem?
    @State private var programs: [URL] = []
    @State private var removing = false
    @Environment(\.night) private var night

    var body: some View {
        let issues = model.phone.map { forecast(game.report, on: $0) }
        HStack(alignment: .top, spacing: 28) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(game.title).font(.title).lineLimit(2).minimumScaleFactor(0.6)
                    if let issues {
                        Text(verdict(issues)).font(.heading)
                        if issues.isEmpty { Text(tr("Это проверка по файлам. Точно станет ясно только после запуска.", "This is only a check of the files. You will know for sure once the game has started.")).font(.text) }
                        ForEach(issues, id: \.self) { Text("• " + $0.text).font(.text) }
                    }
                    PhotosPicker(tr("Выбрать превью", "Choose a picture"), selection: $picture, matching: .images).buttonStyle(Pill(filled: false)).padding(.top, 6)
                    Button(tr("Настроить кнопки", "Edit buttons")) { model.practice(game) }.buttonStyle(Pill(filled: false))
                    Button(tr("Удалить игру", "Delete the game")) { removing = true }.buttonStyle(Pill(filled: false))
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 24)
            }
            VStack(spacing: 0) {
                programRow
                Fact(tr("Движок", "Engine"), game.report.engine?.title ?? tr("Не определено", "Unknown"))
                Fact(tr("Разрядность", "Architecture"), bits)
                Fact(tr("Графика", "Graphics"), game.report.graphicsApi?.title ?? tr("Станет известна при запуске", "Known after the start"), last: true)
            }
            .padding(.horizontal, 22).padding(.vertical, 8)
            .background(night ? Color.white.opacity(0.12) : .white, in: RoundedRectangle(cornerRadius: 24))
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.line).padding(.top, 12)
        .task(id: game.exe) { programs = await model.programs(of: game) }
        .onChange(of: picture) {
            guard let picture else { return }
            Task { await model.setPreview(try? await picture.loadTransferable(type: Data.self), of: game) }
        }
        .confirmationDialog(tr("Удалить «\(game.title)»?", "Delete “\(game.title)”?"), isPresented: $removing, titleVisibility: .visible) {
            Button(tr("Удалить с iPhone", "Delete from the iPhone"), role: .destructive) { model.remove(game) }
        } message: {
            Text(tr("Удалятся все файлы игры. Сохранения, которые лежат в её папке, тоже пропадут.", "All files of the game are deleted. Saves inside its folder are lost too."))
        }
    }

    /// A folder may hold several programs, and the game is not always the likeliest one.
    @ViewBuilder private var programRow: some View {
        let name = String(game.exe.split(separator: "/").last ?? "")
        if programs.count > 1 {
            Menu {
                ForEach(programs, id: \.self) { exe in Button(exe.lastPathComponent) { model.setProgram(exe, of: game) } }
            } label: { Fact(tr("Файл запуска", "Program"), name + "  ▾") }
        } else {
            Fact(tr("Файл запуска", "Program"), name)
        }
    }

    private var bits: String {
        switch game.report.architecture {
        case .x64: return tr("64 бита", "64-bit")
        case .x86: return tr("32 бита", "32-bit")
        case .arm64: return "ARM64"
        case .unknown: return tr("Не определено", "Unknown")
        }
    }
}

/// A name and its value.
struct Fact: View {
    let name, value: String
    let last: Bool

    init(_ name: String, _ value: String, last: Bool = false) { (self.name, self.value, self.last) = (name, value, last) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Text(name).font(.text)
                Spacer(minLength: 0)
                Text(value).font(.strong).multilineTextAlignment(.trailing).lineLimit(2)
            }
            .padding(.vertical, 11)
            if !last { Rectangle().frame(height: 1).opacity(0.3) }
        }
        .contentShape(Rectangle())
    }
}
