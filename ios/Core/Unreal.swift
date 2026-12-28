import Foundation

/// How long the video chip worked, for some frames in a row. The engine writes it into its log.
struct Work: Equatable {
    /// As the player saw them pass.
    var seconds: Double
    /// Milliseconds of the video chip for one frame.
    var frame: Double

    static func read(_ log: Data) -> [Work] {
        let mark = Data("[gpu-perf] ".utf8)
        var all: [Work] = [], from = log.startIndex
        while let found = log.range(of: mark, in: from..<log.endIndex) {
            from = found.upperBound
            // ml1254 64 frames in 2889 ms (22.2 fps): GPU busy 2871 ms = 99% …
            let words = String(decoding: log[from...].prefix(120), as: UTF8.self).split(separator: " ")
            guard words.count > 11, words[2] == "frames", words[9] == "busy", let frames = Double(words[1]), frames > 0,
                  let time = Double(words[4]), let busy = Double(words[10]) else { continue }
            // Fewer than 5 frames per second is a pause or a loading, and it may last for hours.
            all.append(Work(seconds: min(time / 1000, frames / 5), frame: busy / frames))
        }
        return all
    }
}

/// An Unreal game draws its 3D world as sharp as the video chip can bear, and the engine of the game enlarges it. Letters
/// and buttons stay sharp. The app finds the right size by itself from how the last game went.
struct Sharpness: Codable, Equatable {
    /// Percent of the width and of the height of the screen.
    private(set) var percent: Int
    /// The game was too slow once. It never gets sharper then, so that it does not swing to and fro.
    private(set) var wasSlow = false
    /// What the app has written into the settings of the game. Everything else there belongs to the player.
    var written: [String: String] = [:]

    /// Until something is known about the game. `room` is nil if nothing is known about the phone either.
    init(room: Room?) { percent = room?.isSmall == true ? 65 : room?.readsPacked == true ? 100 : 80 }

    mutating func learn(_ work: [Work]) {
        // Menus and a short look tell little about a game.
        guard work.reduce(0, { $0 + $1.seconds }) >= 60 else { return }
        // A quarter of the time was harder than this. A warm phone gets slower, and that counts too.
        var left = work.reduce(0) { $0 + $1.seconds } / 4
        let frame = work.sorted { $0.frame > $1.frame }.first { left -= $0.seconds; return left <= 0 }?.frame ?? 0
        guard frame > 28 || (frame < 14 && !wasSlow) else { return }
        // The work grows with the pixels. The aim is 40 frames per second: the phone still gets warmer.
        let fitting = Double(percent) * (25 / max(frame, 1)).squareRoot()
        if frame > 28 { wasSlow = true }
        percent = min(100, max(60, Int(fitting) / 5 * 5))
    }

    static func keep(_ places: Places) -> PerGame<Sharpness> { PerGame(folder: places.support.appendingPathComponent("sharpness")) }
}

/// Unreal games look for settings in a folder of the Windows user. They are made for a computer: a game keeps hundreds of
/// megabytes ready that an iPhone does not have. There the app tells them about the phone.
enum Unreal {
    static func settings(percent: Int, room: Room?) -> [String: String] {
        var lines: [String: String] = [:]
        if percent < 100 {
            lines["r.ScreenPercentage"] = String(percent)
            // Enlarges with the help of the last frames, which looks far better. New games do it anyway.
            lines["r.TemporalAA.Upsampling"] = "1"
        }
        if room?.readsPacked != true {
            // Megabytes for pictures, and for frames that are kept in case they are needed again.
            lines["r.Streaming.PoolSize"] = room?.isSmall == true ? "400" : "600"
            lines["r.Streaming.LimitPoolSizeToVRAM"] = "1"
            lines["r.RenderTargetPoolMin"] = "200"
            // The best quality remembers the last frames twice as wide and twice as high as the screen.
            lines["r.TSR.History.ScreenPercentage"] = "100"
            // Made for screens with many more pixels.
            lines["r.Shadow.MaxResolution"] = "1024"
            lines["r.Shadow.MaxCSMResolution"] = "1024"
        }
        return lines
    }

    /// The name under which the game keeps its things: <Project>/Binaries/Win64/game.exe.
    static func project(of game: Game) -> String? {
        let parts = game.exe.split(separator: "/").map(String.init)
        guard let place = parts.lastIndex(where: { $0.lowercased() == "binaries" }), place > 0 else { return nil }
        return parts[place - 1]
    }

    /// `text` with `lines` in the part that wins over the menu of the game. `before` is what was written the last time:
    /// lines that say something else are from the player and stay.
    static func merged(_ text: String, _ lines: [String: String], before: [String: String]) -> String {
        var all = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        let clean = { (line: String) in line.trimmingCharacters(in: .whitespaces) }
        var missing = lines
        var start = all.firstIndex { clean($0).lowercased() == "[systemsettings]" }
        if let start {
            let end = all[(start + 1)...].firstIndex { clean($0).hasPrefix("[") } ?? all.endIndex
            let kept = all[(start + 1)..<end].compactMap { line -> String? in
                let pair = clean(line).split(separator: "=", maxSplits: 1).map { clean(String($0)) }
                guard pair.count == 2 else { return line }
                let name = (Array(lines.keys) + before.keys).first { $0.lowercased() == pair[0].lowercased() } ?? pair[0]
                defer { missing[name] = nil }
                guard before[name] == pair[1] else { return line }
                return lines[name].map { "\(name)=\($0)" }
            }
            all.replaceSubrange((start + 1)..<end, with: kept)
        }
        if missing.isEmpty { return all.joined(separator: "\r\n") }
        if start == nil {
            while all.last.map(clean) == "" { all.removeLast() }
            if !all.isEmpty { all.append("") }
            start = all.endIndex
            all += ["[SystemSettings]", ""]
        }
        all.insert(contentsOf: missing.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }, at: start! + 1)
        return all.joined(separator: "\r\n")
    }

    /// To be called before the game starts. The folder of Windows must be there.
    /// Gives back the files that the game is going to find. `user` is the name that Wine takes for the user of Windows.
    @discardableResult
    static func write(_ lines: [String: String], for game: Game, _ places: Places, user: String = NSUserName()) throws -> [URL] {
        guard !lines.isEmpty || Sharpness.keep(places).read(game)?.written.isEmpty == false, let project = project(of: game) else { return [] }
        let store = Sharpness.keep(places)
        // There are folders of other users too, which came with the engine. Only this one is in use.
        let home = places.windows.appendingPathComponent("drive_c/users/\(user)", isDirectory: true)
        let config = ["AppData", "Local", project, "Saved", "Config"].reduce(home, find)
        // Unreal 5 and Unreal 4. Only the game knows which one it is, until it has made one of them.
        let both = ["Windows", "WindowsNoEditor"].map { config.appendingPathComponent($0, isDirectory: true) }
        let there = both.filter { FileManager.default.fileExists(atPath: $0.path) }
        var note = store.read(game) ?? Sharpness(room: nil)
        var files: [URL] = []
        for folder in there.isEmpty ? both : there {
            var own = lines
            if choosesSharpness(in: folder) { own["r.ScreenPercentage"] = nil }
            let file = folder.appendingPathComponent("Engine.ini")
            var encoding = String.Encoding.utf8
            var old = ""
            if let data = try? Data(contentsOf: file) {
                if data.starts(with: [0xFF, 0xFE]) { encoding = .utf16 }
                // Better no help than a damaged file.
                guard let text = String(data: data, encoding: encoding) else { continue }
                old = text
            }
            let new = merged(old, own, before: note.written)
            if new != old {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                guard let data = new.data(using: encoding) else { continue }
                try data.write(to: file, options: .atomic)
            }
            // New games throw the file away when they start, unless it is protected.
            try? FileManager.default.setAttributes([.posixPermissions: lines.isEmpty ? 0o644 : 0o444], ofItemAtPath: file.path)
            files.append(file)
        }
        note.written = lines
        try store.write(note, game)
        return files
    }

    /// `text` of GameUserSettings.ini without a limit of frames below `most`. Games measure the "computer" at their
    /// first start and often choose 30 frames, though the phone can show twice as many. The menu over the game is
    /// the place to choose fewer.
    static func faster(_ text: String, most: Int = 60) -> String {
        // By hand: Swift takes the two signs of a Windows line end for one letter.
        var lines: [String.UnicodeScalarView.SubSequence] = [], rest = text.unicodeScalars[...]
        while let cut = rest.firstIndex(of: "\n") { lines.append(rest[..<cut]); rest = rest[rest.index(after: cut)...] }
        lines.append(rest)
        return lines.map { piece -> String in
            let line = String(String.UnicodeScalarView(piece))
            let end = piece.last == "\r" ? "\r" : ""
            let pair = line.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "=", maxSplits: 1)
            guard pair.count == 2, pair[0].lowercased() == "frameratelimit", let limit = Double(pair[1]), limit > 0, limit < Double(most) else { return line }
            return "\(pair[0])=\(most).000000\(end)"
        }.joined(separator: "\n")
    }

    /// To be called before the game starts. Gives back the files that were changed.
    @discardableResult
    static func raiseFrames(for game: Game, _ places: Places, user: String = NSUserName()) -> [URL] {
        guard let project = project(of: game) else { return [] }
        let home = places.windows.appendingPathComponent("drive_c/users/\(user)", isDirectory: true)
        let config = ["AppData", "Local", project, "Saved", "Config"].reduce(home, find)
        return ["Windows", "WindowsNoEditor"].compactMap { name -> URL? in
            let file = config.appendingPathComponent(name, isDirectory: true).appendingPathComponent("GameUserSettings.ini")
            guard let data = try? Data(contentsOf: file) else { return nil }
            let encoding: String.Encoding = data.starts(with: [0xFF, 0xFE]) ? .utf16 : .utf8
            guard let old = String(data: data, encoding: encoding) else { return nil }
            let new = faster(old)
            guard new != old, let out = new.data(using: encoding), (try? out.write(to: file, options: .atomic)) != nil else { return nil }
            return file
        }
    }

    /// The player has set the size of the 3D world in the menu of the game.
    private static func choosesSharpness(in folder: URL) -> Bool {
        let file = folder.appendingPathComponent("GameUserSettings.ini")
        guard let data = try? Data(contentsOf: file),
              let text = String(data: data, encoding: data.starts(with: [0xFF, 0xFE]) ? .utf16 : .utf8) else { return false }
        return text.split(whereSeparator: \.isNewline).contains { line in
            let pair = line.split(separator: "=", maxSplits: 1)
            guard pair.count == 2, pair[0].lowercased() == "sg.resolutionquality", let percent = Double(pair[1]) else { return false }
            return percent > 0 && percent < 99
        }
    }

    /// Windows does not care about large and small letters, iOS does.
    private static func find(_ folder: URL, _ name: String) -> URL {
        contents(of: folder).first { $0.lastPathComponent.lowercased() == name.lowercased() } ?? folder.appendingPathComponent(name, isDirectory: true)
    }
}
