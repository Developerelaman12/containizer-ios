import Foundation
import Observation

/// Brings an archive with a game from the internet. iOS itself does the work, so it goes on while the screen is dark, while
/// something is played and after the app is closed.
@MainActor @Observable
final class Downloads: NSObject {
    struct Coming: Equatable {
        let parcel: Parcel
        var done: Int64 = 0
        /// Nil as long as nobody knows how large the archive is.
        var all: Int64?
        /// Bytes in a second, and how many seconds are left.
        var speed: Double?
        var left: Int?

        var share: Double? { all.map { min(Double(done) / Double(max($0, 1)), 1) } }
        var percent: Int? { share.map { Int($0 * 100) } }

        var rest: String? { left.map { tr("ещё \(Amount.seconds($0))", "\(Amount.seconds($0)) left") } }

        /// "48 of 140 MB · 1.2 MB/s · 2 min left".
        var numbers: String? {
            guard let all, done > 0 else { return nil }
            var parts = [tr("\(Amount.bytes(done)) из \(Amount.bytes(all))", "\(Amount.bytes(done)) of \(Amount.bytes(all))")]
            if let speed { parts.append(speed < 1000 ? tr("жду сеть", "waiting for the network") : Amount.bytes(Int64(speed)) + tr("/с", "/s")) }
            if let rest { parts.append(rest) }
            return parts.joined(separator: "  ·  ")
        }
    }

    private(set) var coming: Coming?
    /// It broke off. What has come is not lost.
    private(set) var broken: Coming?
    /// Told that an archive is here.
    @ObservationIgnored var arrived: () -> Void = {}
    /// Told that the address of this one has grown old: it is good for a minute only.
    @ObservationIgnored var expired: (Parcel) -> Void = { _ in }
    /// Told why there will be none.
    @ObservationIgnored var refused: (String) -> Void = { _ in }

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var session: URLSession!
    @ObservationIgnored private var task: URLSessionDownloadTask?
    @ObservationIgnored private var pace = Pace()
    @ObservationIgnored private var looked = Date.distantPast
    /// How often a new address was asked for in place of the player.
    @ObservationIgnored private var repeats = 0
    private var rest: Note<Rest> { Note(file: folder.appendingPathComponent("rest.json")) }

    /// What iOS needs to go on.
    private struct Rest: Codable {
        let parcel: Parcel
        let done: Int64
        let all: Int64?
        let data: Data
    }

    init(_ places: Places) {
        folder = places.support.appendingPathComponent("downloads", isDirectory: true)
        super.init()
        let setting = URLSessionConfiguration.background(withIdentifier: "app.containizer.downloads")
        // Now, and not when iOS thinks fit. The app takes the archive when the player opens it.
        setting.isDiscretionary = false
        setting.sessionSendsLaunchEvents = false
        setting.httpShouldSetCookies = false
        session = URLSession(configuration: setting, delegate: self, delegateQueue: .main)
        broken = rest.read().map { Coming(parcel: $0.parcel, done: $0.done, all: $0.all) }
        session.getTasksWithCompletionHandler { _, _, tasks in
            // One that went on without the app.
            Task { @MainActor in if self.task == nil, let task = tasks.first(where: { $0.state == .running }) { self.watch(task) } }
        }
    }

    /// Archives that are here and wait for their place on the shelf.
    var ready: URL? {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.first { $0.pathExtension.lowercased() == "zip" }
    }

    /// What is known about such an archive.
    func parcel(of archive: URL) -> Parcel? { note(archive).read() }

    func clear(_ archive: URL) {
        try? FileManager.default.removeItem(at: archive)
        note(archive).clear()
    }

    private func note(_ archive: URL) -> Note<Parcel> { Note(file: archive.appendingPathExtension("json")) }

    func start(_ request: URLRequest, _ parcel: Parcel, size: Int64) {
        guard coming == nil else { return }
        if broken?.parcel != parcel { repeats = 0 }
        forget()
        let task = session.downloadTask(with: request)
        task.taskDescription = Self.words(parcel)
        watch(task)
        if size > 0 { coming?.all = size }
        task.resume()
    }

    func goOn() {
        guard coming == nil, let rest = rest.read() else { return forget() }
        let task = session.downloadTask(withResumeData: rest.data)
        task.taskDescription = Self.words(rest.parcel)
        watch(task)
        coming?.done = rest.done
        coming?.all = rest.all
        task.resume()
    }

    func stop() {
        let task = task
        (self.task, coming) = (nil, nil)
        task?.cancel()
    }

    func forget() {
        broken = nil
        rest.clear()
    }

    private func watch(_ task: URLSessionDownloadTask) {
        self.task = task
        broken = nil
        pace = Pace()
        coming = Coming(parcel: Self.parcel(task))
        look(task)
    }

    /// iOS keeps only a text with a download, also while the app is closed.
    private static func words(_ parcel: Parcel) -> String? { (try? JSONEncoder().encode(parcel)).map { String(decoding: $0, as: UTF8.self) } }

    private static func parcel(_ task: URLSessionTask) -> Parcel {
        let words = task.taskDescription ?? ""
        // Older versions of the app have written the name alone.
        return (try? JSONDecoder().decode(Parcel.self, from: Data(words.utf8))) ?? Parcel(name: words.isEmpty ? "game.zip" : words)
    }

    private func look(_ task: URLSessionDownloadTask) {
        let all = task.countOfBytesExpectedToReceive
        // The screen need not be drawn again for every piece.
        guard task == self.task, all > 0, Date().timeIntervalSince(looked) > 0.5, var new = coming else { return }
        looked = Date()
        pace.add(task.countOfBytesReceived, at: ProcessInfo.processInfo.systemUptime)
        (new.done, new.all, new.speed, new.left) = (task.countOfBytesReceived, all, pace.speed, pace.left(of: all))
        coming = new
    }
}

// All of these come on the main thread, see `init`.
extension Downloads: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData new: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        MainActor.assumeIsolated { look(downloadTask) }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo place: URL) {
        MainActor.assumeIsolated {
            // The site may send a page with an excuse. That is dealt with when the task is over.
            guard Self.isGood(downloadTask) else { return }
            // iOS deletes the file right after this.
            let files = FileManager.default, parcel = Self.parcel(downloadTask)
            let target = folder.appendingPathComponent(URL(fileURLWithPath: parcel.name).lastPathComponent)
            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try? files.removeItem(at: target)
                try files.moveItem(at: place, to: target)
                note(target).write(parcel)
            } catch {
                refused(tr("Не удалось сохранить архив: \(error.localizedDescription)", "Could not save the archive: \(error.localizedDescription)"))
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        MainActor.assumeIsolated {
            guard let error else {
                let last = task == self.task ? coming : nil
                if task == self.task { (self.task, coming) = (nil, nil) }
                if Self.isGood(task) {
                    arrived()
                } else if let last, last.done > 0, last.parcel.file != nil, repeats < 3 {
                    // It broke off, and iOS went on too late for its address.
                    repeats += 1
                    broken = last
                    expired(last.parcel)
                } else {
                    refused(tr("Сайт не отдал файл. Откройте страницу игры и нажмите «Скачать» ещё раз", "The site did not give the file. Open the page of the game and press Download again"))
                }
                return
            }
            // The player has stopped it.
            let isMine = task == self.task
            guard isMine || self.task == nil && (error as NSError).userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] != nil else { return }
            let last = isMine ? coming ?? Coming(parcel: Self.parcel(task)) : Coming(parcel: Self.parcel(task))
            (self.task, coming) = (nil, nil)
            if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                rest.write(Rest(parcel: last.parcel, done: last.done, all: last.all, data: data))
                broken = last
            } else {
                refused(tr("Скачивание прервалось: \(error.localizedDescription)", "The download broke off: \(error.localizedDescription)"))
            }
        }
    }

    private static func isGood(_ task: URLSessionTask) -> Bool { (task.response as? HTTPURLResponse).map { 200..<300 ~= $0.statusCode } ?? true }
}
