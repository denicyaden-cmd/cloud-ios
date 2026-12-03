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

    var isImage: Bool { kind == "img" }
    var isVideo: Bool { kind == "vid" }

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
