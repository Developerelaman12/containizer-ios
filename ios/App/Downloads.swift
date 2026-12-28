import Foundation
import Observation

/// Brings an archive with a game from the internet. iOS itself does the work, so it goes on while the screen is dark, while
/// something is played and after the app is closed.
@MainActor @Observable
final class Downloads: NSObject {
    struct Coming: Equatable {
        let name: String
        /// Nil as long as nobody knows how large the archive is.
        var percent: Int?
    }

    private(set) var coming: Coming?
    /// It broke off. What has come is not lost.
    private(set) var broken: Coming?
    /// Told that an archive is here.
    @ObservationIgnored var arrived: () -> Void = {}
    /// Told why there will be none.
    @ObservationIgnored var refused: (String) -> Void = { _ in }

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var session: URLSession!
    @ObservationIgnored private var task: URLSessionDownloadTask?
    private var rest: Note<Rest> { Note(file: folder.appendingPathComponent("rest.json")) }

    /// What iOS needs to go on.
    private struct Rest: Codable {
        let name: String
        let percent: Int?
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
        broken = rest.read().map { Coming(name: $0.name, percent: $0.percent) }
        session.getTasksWithCompletionHandler { _, _, tasks in
            // One that went on without the app.
            Task { @MainActor in if self.task == nil, let task = tasks.first(where: { $0.state == .running }) { self.watch(task) } }
        }
    }

    /// Archives that are here and wait for their place on the shelf.
    var ready: URL? {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.first { $0.pathExtension.lowercased() == "zip" }
    }

    func start(_ request: URLRequest, name: String) {
        guard coming == nil else { return }
        forget()
        let task = session.downloadTask(with: request)
        task.taskDescription = URL(fileURLWithPath: name).lastPathComponent
        watch(task)
        task.resume()
    }

    func goOn() {
        guard coming == nil, let rest = rest.read() else { return forget() }
        let task = session.downloadTask(withResumeData: rest.data)
        task.taskDescription = rest.name
        watch(task)
        coming?.percent = rest.percent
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
        coming = Coming(name: task.taskDescription ?? "", percent: nil)
        look(task)
    }

    private func look(_ task: URLSessionDownloadTask) {
        let all = task.countOfBytesExpectedToReceive
        guard task == self.task, all > 0 else { return }
        let percent = Int(task.countOfBytesReceived * 100 / all)
        if coming?.percent != percent { coming?.percent = percent }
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
            let files = FileManager.default, name = downloadTask.taskDescription ?? "game.zip"
            let target = folder.appendingPathComponent(name)
            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try? files.removeItem(at: target)
                try files.moveItem(at: place, to: target)
            } catch {
                refused(tr("Не удалось сохранить архив: \(error.localizedDescription)", "Could not save the archive: \(error.localizedDescription)"))
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        MainActor.assumeIsolated {
            guard let error else {
                if task == self.task { (self.task, coming) = (nil, nil) }
                if Self.isGood(task) {
                    arrived()
                } else {
                    refused(tr("Сайт не отдал файл. Откройте страницу игры и нажмите «Скачать» ещё раз", "The site did not give the file. Open the page of the game and press Download again"))
                }
                return
            }
            // The player has stopped it.
            let isMine = task == self.task
            guard isMine || self.task == nil && (error as NSError).userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] != nil else { return }
            let last = Coming(name: task.taskDescription ?? "", percent: isMine ? coming?.percent : nil)
            (self.task, coming) = (nil, nil)
            if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                rest.write(Rest(name: last.name, percent: last.percent, data: data))
                broken = last
            } else {
                refused(tr("Скачивание прервалось: \(error.localizedDescription)", "The download broke off: \(error.localizedDescription)"))
            }
        }
    }

    private static func isGood(_ task: URLSessionTask) -> Bool { (task.response as? HTTPURLResponse).map { 200..<300 ~= $0.statusCode } ?? true }
}
