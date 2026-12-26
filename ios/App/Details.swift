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
                        if issues.isEmpty { Text("Это проверка по файлам. Точно станет ясно только после запуска.").font(.text) }
                        ForEach(issues, id: \.self) { Text("• " + $0.text).font(.text) }
                    }
                    PhotosPicker("Выбрать превью", selection: $picture, matching: .images).buttonStyle(Pill(filled: false)).padding(.top, 6)
                    Button("Настроить кнопки") { model.practice(game) }.buttonStyle(Pill(filled: false))
                    Button("Удалить игру") { removing = true }.buttonStyle(Pill(filled: false))
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 24)
            }
            VStack(spacing: 0) {
                programRow
                Fact("Движок", game.report.engine?.title ?? "Не определено")
                Fact("Разрядность", bits)
                Fact("Графика", game.report.graphicsApi?.title ?? "Станет известна при запуске", last: true)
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
        .confirmationDialog("Удалить «\(game.title)»?", isPresented: $removing, titleVisibility: .visible) {
            Button("Удалить с iPhone", role: .destructive) { model.remove(game) }
        } message: {
            Text("Удалятся все файлы игры. Сохранения, которые лежат в её папке, тоже пропадут.")
        }
    }

    /// A folder may hold several programs, and the game is not always the likeliest one.
    @ViewBuilder private var programRow: some View {
        let name = String(game.exe.split(separator: "/").last ?? "")
        if programs.count > 1 {
            Menu {
                ForEach(programs, id: \.self) { exe in Button(exe.lastPathComponent) { model.setProgram(exe, of: game) } }
            } label: { Fact("Файл запуска", name + "  ▾") }
        } else {
            Fact("Файл запуска", name)
        }
    }

    private var bits: String {
        switch game.report.architecture {
        case .x64: return "64 бита"
        case .x86: return "32 бита"
        case .arm64: return "ARM64"
        case .unknown: return "Не определено"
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
