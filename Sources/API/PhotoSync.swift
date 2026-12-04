import Foundation
import Photos
import UIKit
import UniformTypeIdentifiers
import BackgroundTasks

/// Синхронизация галереи: новые фото и видео из «Фото» уходят в облако через UploadCenter.
@MainActor
final class PhotoSync: ObservableObject {
    static let shared = PhotoSync()

    static let taskIdentifier = "ru.cherfam.cloud.sync"

    @Published private(set) var status = "Выключено"
    @Published private(set) var lastSync: Date?
    @Published private(set) var queued = 0

    private var syncing = false

    private let defaults = UserDefaults.standard
    private let doneKey = "gallerySync.done"
    private let pendingKey = "gallerySync.pending"
    private let lastKey = "gallerySync.last"

    var enabled: Bool {
        get { defaults.bool(forKey: "gallerySync.enabled") }
        set { defaults.set(newValue, forKey: "gallerySync.enabled"); refreshStatus() }
    }

    var wifiOnly: Bool {
        get { defaults.object(forKey: "gallerySync.wifiOnly") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "gallerySync.wifiOnly") }
    }

    private var doneIds: Set<String> {
        get { Set(defaults.stringArray(forKey: doneKey) ?? []) }
        set {
            let trimmed = Array(newValue.prefix(8000))
            defaults.set(trimmed, forKey: doneKey)
        }
    }

    private var pendingIds: Set<String> {
        get { Set(defaults.stringArray(forKey: pendingKey) ?? []) }
        set { defaults.set(Array(newValue.prefix(2000)), forKey: pendingKey) }
    }

    private init() {
        lastSync = defaults.object(forKey: lastKey) as? Date
        refreshStatus()
    }

    // MARK: - Синхронизация

    func syncNow() async {
        guard !syncing else { return }
        syncing = true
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

        let done = doneIds
        let pending = pendingIds
        let assets = fetchNewAssets(limit: 12, excluding: done.union(pending))
        guard !assets.isEmpty else {
            status = pending.isEmpty ? "Всё загружено" : "Ждёт: \(pending.count)"
            return
        }

        status = "Готовлю \(assets.count) файлов…"
        var added = 0
        for asset in assets {
            if Task.isCancelled { break }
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
                set.insert(asset.localIdentifier)
                pendingIds = set
                added += 1
            } catch {
                // не смогли поставить в очередь — попробуем в следующий раз
            }
            try? FileManager.default.removeItem(at: exported.url)
        }

        if let newest = assets.compactMap({ $0.creationDate }).max() {
            defaults.set(newest, forKey: lastKey)
            lastSync = newest
        }
        UploadCenter.shared.resume()
        refreshStatus(extra: added)
    }

    func markDone(_ assetId: String) {
        var done = doneIds
        done.insert(assetId)
        doneIds = done
        var pending = pendingIds
        pending.remove(assetId)
        pendingIds = pending
        refreshStatus()
    }

    func markFailed(_ assetId: String) {
        var pending = pendingIds
        pending.remove(assetId)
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
                PhotoSync.shared.scheduleBackground()
                await PhotoSync.shared.syncNow()
                refresh.setTaskCompleted(success: true)
            }
        }
    }

    func scheduleBackground() {
        guard enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: PhotoSync.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(request)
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
        options.predicate = NSPredicate(
            format: "mediaType == %d OR mediaType == %d",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaType.video.rawValue
        )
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
