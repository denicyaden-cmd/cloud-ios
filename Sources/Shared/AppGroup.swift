import Foundation

/// Общий контейнер приложения и Share Extension (App Group).
/// AltServer/AltStore переписывает имя группы под Team ID и кладёт его в Info.plist
/// (ключ ALTAppGroups), поэтому имя резолвим во время работы, а не жёстко.
enum AppGroup {
    static let baseIdentifier = "group.ru.cherfam.cloud"

    static var identifier: String {
        let info = Bundle.main.infoDictionary
        if let value = info?["ALTAppGroups"] as? String, !value.isEmpty { return value }
        if let list = info?["ALTAppGroups"] as? [String], let value = list.first, !value.isEmpty { return value }
        if let value = info?["ALTAppGroup"] as? String, !value.isEmpty { return value }
        return baseIdentifier
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// Папка входящих файлов от Share Extension.
    static var inboxURL: URL? {
        guard let container = containerURL else { return nil }
        let url = container.appendingPathComponent("UploadInbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// Запись манифеста входящих файлов.
struct InboxEntry: Codable {
    var file: String
    var name: String
    var added: Double?
}
