import Foundation
import UIKit

extension Notification.Name {
    static let uploadProgress = Notification.Name("uploadProgress")
    static let uploadFinished = Notification.Name("uploadFinished")
    static let uploadQueueChanged = Notification.Name("uploadQueueChanged")
}

struct UploadJob: Codable, Identifiable {
    var id: String
    var name: String
    var parentId: Int
    var size: Int
    var uploadId: String
    var index: Int
    var total: Int
    var assetId: String?
    var file: String
    var boundary: String
    var retries: Int
}

/// Фоновые загрузки в облако: URLSession background + очередь на диске.
/// Переживает сворачивание приложения и перезапуск системой.
final class UploadCenter: NSObject {
    static let shared = UploadCenter()

    static let chunkSize = 4 * 1024 * 1024
    private let sessionIdentifier = "ru.cherfam.cloud.uploads"

    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.background(withIdentifier: sessionIdentifier)
        cfg.sessionSendsLaunchEvents = true
        cfg.isDiscretionary = false
        cfg.waitsForConnectivity = true
        cfg.httpMaximumConnectionsPerHost = 1
        cfg.httpCookieStorage = .shared
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        cfg.timeoutIntervalForRequest = 120
        cfg.timeoutIntervalForResource = 3600
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    private let dir: URL
    private let ioQueue = DispatchQueue(label: "ru.cherfam.cloud.upload-io", qos: .utility)
    private var jobs: [UploadJob] = []
    private var running: String?
    private var responses: [Int: Data] = [:]
    private var backgroundCompletion: (() -> Void)?
    private var lastProgressAt = Date.distantPast
    private var lastProgressValue: Double = -1

    var pending: Int { jobs.count }
    var isRunning: Bool { running != nil }

    private override init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        dir = base.appendingPathComponent("UploadQueue", isDirectory: true)
        super.init()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        load()
        cleanupBodies()
    }

    // MARK: - Публичное

    func attachBackground(completion: @escaping () -> Void) {
        backgroundCompletion = completion
        _ = session
        load()
        process()
    }

    func resume() {
        load()
        process()
    }

    func enqueue(fileURL: URL, name: String, parentId: Int, assetId: String? = nil) async throws {
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        let id = UUID().uuidString
        let safeName = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        let stored = dir.appendingPathComponent(id + "-" + safeName)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ioQueue.async {
                do {
                    try FileManager.default.moveItem(at: fileURL, to: stored)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        let total = max(1, (size + UploadCenter.chunkSize - 1) / UploadCenter.chunkSize)
        let job = UploadJob(
            id: id,
            name: name,
            parentId: parentId,
            size: size,
            uploadId: id.replacingOccurrences(of: "-", with: "").lowercased(),
            index: 0,
            total: total,
            assetId: assetId,
            file: stored.lastPathComponent,
            boundary: "----CloudBG" + id.replacingOccurrences(of: "-", with: ""),
            retries: 0
        )
        await MainActor.run {
            jobs.append(job)
            save()
            notifyQueue()
            process()
        }
    }

    func clearAll() {
        for job in jobs {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(job.file))
        }
        jobs = []
        running = nil
        save()
        cleanupBodies()
        notifyQueue()
    }

    // MARK: - Очередь

    private func process() {
        guard running == nil, let job = jobs.first else { return }
        guard let csrf = Keychain.get("csrf"), !csrf.isEmpty else {
            notifyFinished(name: job.name, error: "Нужен вход в облако")
            return
        }
        running = job.id
        lastProgressValue = -1
        lastProgressAt = .distantPast
        ioQueue.async { [weak self] in
            guard let self else { return }
            let bodyURL = self.buildBody(job, csrf: csrf)
            DispatchQueue.main.async {
                guard self.running == job.id else { return }
                guard let bodyURL else {
                    self.running = nil
                    self.notifyFinished(name: job.name, error: "Не удалось собрать запрос")
                    self.process()
                    return
                }
                var request = URLRequest(url: CloudAPI.base.appendingPathComponent("/core/api.php"))
                request.httpMethod = "POST"
                request.setValue("multipart/form-data; boundary=\(job.boundary)", forHTTPHeaderField: "Content-Type")
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                request.allowsCellularAccess = !UserDefaults.standard.bool(forKey: "gallerySync.wifiOnly")

                let task = self.session.uploadTask(with: request, fromFile: bodyURL)
                task.taskDescription = job.id
                task.resume()
            }
        }
    }

    private func buildBody(_ job: UploadJob, csrf: String) -> URL? {
        let fileURL = dir.appendingPathComponent(job.file)
        let boundary = job.boundary
        var body = Data()
        func add(_ text: String) { body.append(Data(text.utf8)) }

        var fields: [(String, String)] = [("_csrf", csrf)]
        let fileField: String
        let filename: String
        let mime: String
        var chunkData = Data()

        if job.total == 1 {
            fields.append(("action", "upload"))
            fields.append(("parent_id", "\(job.parentId)"))
            fileField = "files[]"
            filename = job.name
            mime = CloudAPI.mimeType(for: job.name)
            chunkData = (try? Data(contentsOf: fileURL)) ?? Data()
        } else {
            guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
            defer { try? handle.close() }
            try? handle.seek(toOffset: UInt64(job.index * UploadCenter.chunkSize))
            chunkData = (try? handle.read(upToCount: UploadCenter.chunkSize)) ?? Data()
            fields.append(("action", "upload_chunk"))
            fields.append(("upload_id", job.uploadId))
            fields.append(("index", "\(job.index)"))
            fields.append(("total", "\(job.total)"))
            fields.append(("name", job.name))
            fields.append(("size", "\(job.size)"))
            fields.append(("parent_id", "\(job.parentId)"))
            fileField = "chunk"
            filename = "blob"
            mime = "application/octet-stream"
        }

        for (key, value) in fields {
            add("--\(boundary)\r\n")
            add("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n")
            add("\(value)\r\n")
        }
        add("--\(boundary)\r\n")
        add("Content-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(filename.replacingOccurrences(of: "\"", with: ""))\"\r\n")
        add("Content-Type: \(mime)\r\n\r\n")
        body.append(chunkData)
        add("\r\n--\(boundary)--\r\n")

        let bodyURL = dir.appendingPathComponent("body-\(job.id).bin")
        do {
            try body.write(to: bodyURL, options: .atomic)
            return bodyURL
        } catch {
            return nil
        }
    }

    private func complete(taskId: String?, data: Data?, error: Error?) {
        guard let id = taskId, let index = jobs.firstIndex(where: { $0.id == id }) else {
            running = nil
            process()
            return
        }
        running = nil
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("body-\(id).bin"))

        if let error {
            retryOrFail(index: index, message: error.localizedDescription)
            return
        }
        guard let data,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            retryOrFail(index: index, message: "Сервер ответил не так")
            return
        }
        if let ok = object["ok"] as? Bool, ok == false {
            retryOrFail(index: index, message: object["error"] as? String ?? "Ошибка загрузки")
            return
        }
        if let httpError = object["code"] as? Int, httpError != 0, object["ok"] == nil {
            retryOrFail(index: index, message: "Код \(httpError)")
            return
        }

        let job = jobs[index]
        if job.index + 1 < job.total {
            jobs[index].index += 1
            jobs[index].retries = 0
            save()
            process()
        } else {
            finish(index: index)
        }
    }

    private func finish(index: Int) {
        let job = jobs[index]
        jobs.remove(at: index)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(job.file))
        save()
        notifyQueue()
        if let assetId = job.assetId {
            Task { @MainActor in PhotoSync.shared.markDone(assetId) }
        }
        notifyFinished(name: job.name, error: nil)
        process()
    }

    private func retryOrFail(index: Int, message: String) {
        jobs[index].retries += 1
        let job = jobs[index]
        if job.retries >= 3 {
            jobs.remove(at: index)
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(job.file))
            save()
            notifyQueue()
            if let assetId = job.assetId {
                Task { @MainActor in PhotoSync.shared.markFailed(assetId) }
            }
            notifyFinished(name: job.name, error: message)
            process()
        } else {
            save()
            let delay = min(300.0, 8.0 * pow(2.0, Double(max(0, job.retries - 1))))
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.process()
            }
        }
    }

    // MARK: - Хранение

    private func load() {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("jobs.json")),
              let saved = try? JSONDecoder().decode([UploadJob].self, from: data) else {
            if jobs.isEmpty { jobs = [] }
            return
        }
        jobs = saved.filter { FileManager.default.fileExists(atPath: dir.appendingPathComponent($0.file).path) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(jobs) {
            try? data.write(to: dir.appendingPathComponent("jobs.json"), options: .atomic)
        }
    }

    private func cleanupBodies() {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("body-") {
            try? FileManager.default.removeItem(at: file)
        }
    }

    // MARK: - Уведомления

    private func notifyQueue() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .uploadQueueChanged, object: nil)
        }
    }

    private func notifyFinished(name: String, error: String?) {
        DispatchQueue.main.async {
            var info: [String: Any] = ["name": name]
            if let error { info["error"] = error }
            NotificationCenter.default.post(name: .uploadFinished, object: nil, userInfo: info)
        }
    }
}

// MARK: - URLSessionDelegate

extension UploadCenter: URLSessionDataDelegate {
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        responses[dataTask.taskIdentifier, default: Data()].append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let data = responses.removeValue(forKey: task.taskIdentifier)
        let taskId = task.taskDescription
        DispatchQueue.main.async { [weak self] in
            self?.complete(taskId: taskId, data: data, error: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        let taskId = task.taskDescription
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let id = taskId,
                  let job = self.jobs.first(where: { $0.id == id }) else { return }
            let fraction = totalBytesExpectedToSend > 0 ? Double(totalBytesSent) / Double(totalBytesExpectedToSend) : 0
            let overall = (Double(job.index) + fraction) / Double(max(1, job.total))
            let now = Date()
            guard overall - self.lastProgressValue >= 0.01 || now.timeIntervalSince(self.lastProgressAt) >= 0.4 else { return }
            self.lastProgressValue = overall
            self.lastProgressAt = now
            NotificationCenter.default.post(
                name: .uploadProgress,
                object: nil,
                userInfo: ["name": job.name, "progress": overall]
            )
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in
            self?.backgroundCompletion?()
            self?.backgroundCompletion = nil
        }
    }
}
