import Foundation

struct FileItem: Codable, Identifiable, Hashable {
    var id: Int
    var parentId: Int?
    var name: String
    var isDir: Bool
    var size: Int
    var sizeH: String?
    var mime: String?
    var ext: String?
    var kind: String
    var kindLabel: String?
    var createdAt: String?
    var modifiedAt: String?
    var dateH: String?
    var thumb: String?
    var download: String?
    var shared: Bool?
    var dir: String?
    var match: String?
    var snippet: String?
    var shareUrl: String?
    var shareHomeUrl: String?
    var expiresAt: String?
    var hasPw: Int?
    var downloads: Int?
    var path: String?
    var sharedWithMe: Bool?
    var canWrite: Bool?
    var owner: String?
    var ownerName: String?
    var rootId: Int?

    var isImage: Bool { kind == "img" }
    var isVideo: Bool { kind == "vid" }
    var readOnlyShared: Bool { sharedWithMe == true && canWrite != true }

    static func == (lhs: FileItem, rhs: FileItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct Breadcrumb: Codable, Hashable {
    var id: Int
    var name: String
}

struct ListResponse: Codable {
    var folderId: Int
    var items: [FileItem]
    var breadcrumbs: [Breadcrumb]
    var quota: Int
    var used: Int
    var free: Int
    var unlimited: Bool
    var sort: String
    var dir: String
    var access: AccessInfo?
}

/// Права на текущую папку: своя или открытая другим пользователем.
struct AccessInfo: Codable, Hashable {
    var shared: Bool?
    var canWrite: Bool?
    var owner: String?
    var ownerName: String?
    var rootId: Int?
    var rootName: String?

    var isShared: Bool { shared == true }
    var writable: Bool { canWrite == true }
}

/// Пользователь облака (для выдачи доступа).
struct UserLite: Codable, Identifiable, Hashable {
    var id: Int
    var username: String
    var name: String
}

struct UsersListResponse: Codable { var users: [UserLite] }

/// Выданный доступ к файлу/папке.
struct Grant: Codable, Identifiable, Hashable {
    var userId: Int
    var username: String
    var name: String
    var canWrite: Bool
    var createdAt: String?
    var id: Int { userId }
}

struct GrantsResponse: Codable { var grants: [Grant] }

struct SharedInResponse: Codable {
    var items: [FileItem]
    var count: Int?
}

struct LibraryResponse: Codable {
    var kind: String
    var items: [FileItem]
    var count: Int
    var hasMore: Bool
    var offset: Int
}

struct CountsResponse: Codable {
    var counts: [String: Int]
    var covers: [String: String]
    var quota: Int?
    var used: Int?
    var free: Int?
    var unlimited: Bool?
}

struct SearchResponse: Codable {
    var q: String
    var items: [FileItem]
    var count: Int
}

struct QuotaResponse: Codable {
    var quota: Int
    var used: Int
    var free: Int
    var unlimited: Bool
}

struct PreviewResponse: Codable {
    var file: FileItem
}

struct UploadResponse: Codable {
    var saved: [FileItem]?
    var errors: [String]?
    var count: Int?
    var failed: Int?

    init(saved: [FileItem]? = nil, errors: [String]? = nil, count: Int? = nil, failed: Int? = nil) {
        self.saved = saved
        self.errors = errors
        self.count = count
        self.failed = failed
    }
}

struct ChunkAck: Codable {
    var done: Bool?
    var next: Int?
}

struct TrashResponse: Codable {
    var items: [FileItem]
    var count: Int
}

struct DocType: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var icon: String?
    var count: Int?
    var covers: [String]?
}

struct DocTypesResponse: Codable {
    var enabled: Bool?
    var gate: Bool?
    var locked: Bool?
    var types: [DocType]?
    var progress: ProgressInfo?
}

struct ProgressInfo: Codable {
    var state: String?
    var counts: ProgressCounts?
}

struct ProgressCounts: Codable {
    var total: Int?
    var done: Int?
    var pending: Int?
}

struct DocListResponse: Codable {
    var name: String
    var items: [FileItem]
}

struct EmptyResponse: Codable {}

// MARK: - Профиль, устройства, ссылки, документы, админ

struct StorageRow: Codable, Identifiable, Hashable {
    var key: String
    var label: String
    var count: Int
    var bytes: Int
    var sizeH: String?
    var id: String { key }
}

struct SessionInfo: Codable, Identifiable, Hashable {
    var id: String
    var ip: String?
    var ua: String?
    var created: String?
    var lastSeen: String?
    var current: Bool?
}

struct ProfileUser: Codable, Hashable {
    var username: String
    var displayName: String?
    var email: String?
    var role: String?
    var createdAt: String?
    var lastLoginAt: String?
    var lastIp: String?
}

struct ProfileResponse: Codable {
    var user: ProfileUser
    var storage: [StorageRow]
    var files: Int
    var folders: Int
    var trashH: String?
    var sessions: [SessionInfo]
    var quota: Int
    var used: Int
    var free: Int
    var unlimited: Bool
}

struct ShareInfo: Codable, Hashable {
    var token: String?
    var url: String?
    var homeUrl: String?
    var downloads: Int?
    var expiresAt: String?
    var password: Bool?
}

struct ShareGetResponse: Codable { var share: ShareInfo? }
struct ShareSetResponse: Codable { var share: ShareInfo? }
struct SharesResponse: Codable { var items: [FileItem] }

struct DocsStateResponse: Codable {
    var enabled: Bool?
    var personal: Bool?
    var gate: Bool?
    var locked: Bool?
    var state: String?
    var counts: ProgressCounts?
    var byStatus: [String: Int]?
    var etaMin: Int?
    var updated: String?
    var paused: Bool?
    var admin: Bool?
    var types: [DocType]?
    var schedule: String?
    var night: String?
}

struct DirSizesResponse: Codable { var sizes: [String: Int] }

struct AdminStats: Codable {
    var users: Int
    var usersActive: Int
    var usersAdmin: Int
    var files: Int
    var folders: Int
    var trash: Int
    var totalBytes: Int
    var diskTotal: Int
    var diskFree: Int
    var ufdDir: String?
}

struct AdminUser: Codable, Identifiable, Hashable {
    var id: Int
    var username: String
    var role: String?
    var quotaBytes: Int?
    var quotaGb: Double?
    var unlimited: Bool?
    var usedBytes: Int?
    var usedH: String?
    var usedPct: Double?
    var email: String?
    var displayName: String?
    var isActive: Bool?
    var createdAt: String?
    var lastLoginAt: String?
    var lastIp: String?
}

struct AdminUsersResponse: Codable {
    var users: [AdminUser]
    var count: Int
    var totalQuota: Int
    var totalUsed: Int
    var meId: Int
}

struct RevokeResponse: Codable { var revoked: Int? }
