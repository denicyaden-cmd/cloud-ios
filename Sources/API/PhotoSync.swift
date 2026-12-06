import Foundation
import Photos
import UIKit
import UniformTypeIdentifiers
import BackgroundTasks

/// Синхронизация галереи: новые фото и видео из «Фото» уходят в облако через UploadCenter.
/// Работает пакетами с бюджетом времени, чтобы не упереться в лимит фоновой задачи iOS.
@MainActor
final class PhotoSync: ObservableObject {
    static let shared = PhotoSync()

    static let taskIdentifier = "ru.cherfam.cloud.sync"

    /// Сколько времени отводим на один проход (iOS обычно даёт ~30 с).
    private let timeBudget: TimeInterval = 22
    /// Сколько файлов максимум ставим в очередь за один проход.
    private let batchLimit = 60

    @Published private(set) var status = "Выключено"
    @Published private(set) var lastSync: Date?
    @Published private(set) var queued = 0

    private var syncing = false
    private var syncCancelled = false
    private var bgTask: Task<Void, Never>?

    private let defaults = UserDefaults.standard
    private let doneKey = "gallerySync.done"
    private let pendingKey = "gallerySync.pending"
    private let lastKey = "gallerySync.last"
    private let cursorKey = "gallerySync.cursor"

    var enabled: Bool {
        get { defaults.bool(forKey: "gallerySync.enabled") }
        set { defaults.set(newValue, forKey: "gallerySync.enabled"); refreshStatus() }
    }

    var wifiOnly: Bool {
        get { defaults.object(forKey: "gallerySync.wifiOnly") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "gallerySync.wifiOnly") }
    }

    /// Идентификаторы уже загруженных — упорядоченный список, режем самые старые.
    private var doneIds: [String] {
        get { defaults.stringArray(forKey: doneKey) ?? [] }
        set { defaults.set(Array(newValue.suffix(8000)), forKey: doneKey) }
    }

    private var pendingIds: [String] {
        get { defaults.stringArray(forKey: pendingKey) ?? [] }
        set { defaults.set(Array(newValue.suffix(2000)), forKey: pendingKey) }
    }

    private var cursor: Date? {
        get { defaults.object(forKey: cursorKey) as? Date }
        set { if let newValue { defaults.set(newValue, forKey: cursorKey) } else { defaults.removeObject(forKey: cursorKey) } }
    }

    private init() {
        lastSync = defaults.object(forKey: lastKey) as? Date
        refreshStatus()
    }

    // MARK: - Синхронизация

    func syncNow() async {
        guard !syncing else { return }
        syncing = true
        syncCancelled = false
        defer { syncing = false }
        guard enabled else {
            status = "Выключено"
            return
        }
        guard let authorized = await authorize() else {
            status = "Нет доступа к Фото"
            return
        }
        guard authorized else {
            status = "Разрешите доступ к Фото в настройках"
            return
        }

        let deadline = Date().addingTimeInterval(timeBudget)
        var added = 0
        var scanned = 0

        while !syncCancelled && !Task.isCancelled && Date() < deadline && scanned < batchLimit {
            let exclude = Set(doneIds + pendingIds)
            let limit = min(12, batchLimit - scanned)
            let assets = fetchNewAssets(limit: limit, excluding: exclude)
            if assets.isEmpty { break }

            status = "Готовлю \(assets.count) файлов…"
            for asset in assets {
                if syncCancelled || Task.isCancelled || Date() >= deadline { break }
                scanned += 1
                await Task.yield()
                guard let exported = await export(asset) else { continue }
                do {
                    try await UploadCenter.shared.enqueue(
                        fileURL: exported.url,
                        name: exported.name,
                        parentId: 0,
                        assetId: asset.localIdentifier
                    )
                    var set = pendingIds
                    if !set.contains(asset.localIdentifier) { set.append(asset.localIdentifier) }
                    pendingIds = set
                    added += 1
                } catch {
                    // не смогли поставить в очередь — попробуем в следующий раз
                }
                try? FileManager.default.removeItem(at: exported.url)
            }

            if let newest = assets.compactMap({ $0.creationDate }).max() {
                cursor = newest
                defaults.set(newest, forKey: lastKey)
                lastSync = newest
            }
            if assets.count < limit { break }
        }

        UploadCenter.shared.resume()
        scheduleBackground()
        refreshStatus(extra: added)
    }

    /// Отмена текущего прохода (например, iOS сворачивает фоновую задачу).
    func cancelSync() {
        syncCancelled = true
        bgTask?.cancel()
    }

    func markDone(_ assetId: String) {
        var done = doneIds
        if !done.contains(assetId) { done.append(assetId) }
        doneIds = done
        var pending = pendingIds
        pending.removeAll { $0 == assetId }
        pendingIds = pending
        refreshStatus()
    }

    func markFailed(_ assetId: String) {
        var pending = pendingIds
        pending.removeAll { $0 == assetId }
        pendingIds = pending
        refreshStatus()
    }

    // MARK: - Фоновая задача

    func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: PhotoSync.taskIdentifier, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                let sync = PhotoSync.shared
                let completion = TaskCompletion()
                sync.scheduleBackground()
                refresh.expirationHandler = {
                    Task { @MainActor in
                        sync.cancelSync()
                        if completion.finish() { refresh.setTaskCompleted(success: false) }
                    }
                }
                let work = Task { @MainActor in
                    await InboxImporter.shared.importPending()
                    await sync.syncNow()
                    if completion.finish() { refresh.setTaskCompleted(success: true) }
                }
                sync.bgTask = work
                _ = await work.result
                sync.bgTask = nil
            }
        }
    }

    func scheduleBackground() {
        guard enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: PhotoSync.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Короткий проход при уходе в фон: iOS даёт около 30 секунд.
    func beginBackgroundSync() {
        guard enabled, !syncing else { return }
        let app = UIApplication.shared
        var taskId: UIBackgroundTaskIdentifier = .invalid
        taskId = app.beginBackgroundTask(withName: "gallery-sync") {
            Task { @MainActor in PhotoSync.shared.cancelSync() }
            if taskId != .invalid { app.endBackgroundTask(taskId); taskId = .invalid }
        }
        Task { @MainActor in
            await InboxImporter.shared.importPending()
            await syncNow()
            if taskId != .invalid { app.endBackgroundTask(taskId); taskId = .invalid }
        }
    }

    // MARK: - Доступ и выборка

    private func authorize() async -> Bool? {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch current {
        case .authorized, .limited:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                    continuation.resume(returning: status == .authorized || status == .limited)
                }
            }
        @unknown default:
            return false
        }
    }

    private func fetchNewAssets(limit: Int, excluding: Set<String>) -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var format = "mediaType == %d OR mediaType == %d"
        var args: [Any] = [PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue]
        // Не пересканируем всю библиотеку: смотрим на два дня назад от курсора,
        // чтобы подхватить снимки, у которых поправили дату.
        if let cursor {
            format = "(mediaType == %d OR mediaType == %d) AND creationDate > %@"
            args.append(cursor.addingTimeInterval(-2 * 24 * 3600) as NSDate)
        }
        options.predicate = NSPredicate(format: format, argumentArray: args)
        let result = PHAsset.fetchAssets(with: options)
        var out: [PHAsset] = []
        result.enumerateObjects { asset, _, stop in
            if out.count >= limit {
                stop.pointee = true
                return
            }
            if !excluding.contains(asset.localIdentifier) {
                out.append(asset)
            }
        }
        return out
    }

    private func export(_ asset: PHAsset) async -> (url: URL, name: String)? {
        let resources = PHAssetResource.assetResources(for: asset)
        let preferred: [PHAssetResourceType] = [.fullSizePhoto, .photo, .fullSizeVideo, .video]
        guard let resource = preferred.compactMap({ type in resources.first(where: { $0.type == type }) }).first else {
            return nil
        }
        let ext = UTType(resource.uniformTypeIdentifier)?.preferredFilenameExtension
            ?? (asset.mediaType == .video ? "mov" : "jpg")
        let original = resource.originalFilename
        let name = original.isEmpty ? "\(UUID().uuidString).\(ext)" : original
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + name)
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true

        return await withCheckedContinuation { continuation in
            PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options) { error in
                if error == nil {
                    continuation.resume(returning: (url, name))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Статус

    private func refreshStatus(extra: Int = 0) {
        queued = pendingIds.count
        if !enabled {
            status = "Выключено"
        } else if let last = lastSync {
            status = "Ждёт: \(queued) · \(Format.dateTimeText(iso(last)))"
        } else {
            status = queued > 0 ? "Ждёт: \(queued)" : "Готово к синхронизации"
        }
    }

    private func iso(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Moscow")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
}

/// Гарантирует однократное завершение фоновой задачи.
@MainActor
private final class TaskCompletion {
    private var done = false
    func finish() -> Bool {
        if done { return false }
        done = true
        return true
    }
}
