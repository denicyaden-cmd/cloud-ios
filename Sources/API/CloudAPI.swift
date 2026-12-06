import Foundation
import UniformTypeIdentifiers

enum APIError: LocalizedError {
    case unauthorized
    case http(Int)
    case server(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Нужен вход в облако"
        case .http(let code): return "Сервер ответил HTTP \(code)"
        case .server(let message): return message
        case .badResponse: return "Сервер ответил не так"
        }
    }
}

/// Клиент JSON API облака (/core/api.php) + вход через /core/login.php.
final class CloudAPI {
    static let base = URL(string: "https://cloud.cherfam.ru")!

    private let session: URLSession
    private let decoder: JSONDecoder
    private(set) var csrf: String = ""

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = HTTPCookieStorage.shared
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 3600
        session = URLSession(configuration: cfg)
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        decoder = d
    }

    // MARK: - Адреса

    func url(path: String, size: Int? = nil) -> URL? {
        guard var comp = URLComponents(url: CloudAPI.base.appendingPathComponent(path), resolvingAgainstBaseURL: false) else { return nil }
        if let size {
            var items = comp.queryItems ?? []
            items.append(URLQueryItem(name: "size", value: "\(size)"))
            comp.queryItems = items
        }
        return comp.url
    }

    func downloadURL(id: Int, inline: Bool = false) -> URL? {
        var comp = URLComponents(url: CloudAPI.base.appendingPathComponent("/core/download.php"), resolvingAgainstBaseURL: false)
        var items = [URLQueryItem(name: "id", value: "\(id)")]
        if inline { items.append(URLQueryItem(name: "inline", value: "1")) }
        comp?.queryItems = items
        return comp?.url
    }

    func cookieHeader(for url: URL) -> String {
        HTTPCookieStorage.shared.cookies(for: url)?
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: "; ") ?? ""
    }

    // MARK: - Сессия

    func quota() async throws -> QuotaResponse {
        try await get("quota")
    }

    func isLoggedIn() async -> Bool {
        (try? await quota()) != nil
    }

    /// Токен CSRF и данные пользователя со страницы /m/.
    @discardableResult
    func refreshSessionInfo() async throws -> CloudUser? {
        let (data, response) = try await session.data(from: CloudAPI.base.appendingPathComponent("/m/"))
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 { throw APIError.http(http.statusCode) }
        guard let html = String(data: data, encoding: .utf8) else { throw APIError.badResponse }
        if let start = html.range(of: "csrf: \"") {
            let rest = html[start.upperBound...]
            if let end = rest.firstIndex(of: "\"") { csrf = String(rest[..<end]) }
        }
        guard !csrf.isEmpty else { throw APIError.unauthorized }
        Keychain.set(csrf, account: "csrf")

        guard let userStart = html.range(of: "user: ") else { return nil }
        let rest = html[userStart.upperBound...]
        guard let lineEnd = rest.firstIndex(of: "\n") else { return nil }
        var json = String(rest[..<lineEnd]).trimmingCharacters(in: .whitespaces)
        if json.hasSuffix(",") { json.removeLast() }
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(CloudUser.self, from: data)
    }

    /// Вход по логину/паролю. Возвращает пользователя.
    func login(login name: String, password: String) async throws -> CloudUser? {
        let loginURL = CloudAPI.base.appendingPathComponent("/core/login.php")
        let (data, response) = try await session.data(from: loginURL)
        let finalURL = (response.url?.absoluteString ?? "")
        // Из домашней сети облако пускает без пароля и сразу редиректит.
        if !finalURL.contains("login.php") {
            return try await refreshSessionInfo()
        }
        guard let html = String(data: data, encoding: .utf8), let token = Self.hiddenCSRF(html) else {
            throw APIError.badResponse
        }

        var req = URLRequest(url: loginURL)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Self.formBody([
            ("login", name), ("password", password), ("_csrf", token), ("next", "/m/"),
        ])
        let (body, resp) = try await session.data(for: req)
        let page = String(data: body, encoding: .utf8) ?? ""
        if (resp.url?.absoluteString ?? "").contains("login.php") || page.contains("name=\"password\"") {
            throw APIError.server(Self.loginError(page) ?? "Неверный логин или пароль")
        }
        return try await refreshSessionInfo()
    }

    func logout() async {
        var req = URLRequest(url: CloudAPI.base.appendingPathComponent("/core/logout.php"))
        req.httpMethod = "GET"
        _ = try? await session.data(for: req)
        if let cookies = HTTPCookieStorage.shared.cookies {
            for c in cookies where c.domain.contains("cherfam.ru") {
                HTTPCookieStorage.shared.deleteCookie(c)
            }
        }
        csrf = ""
        Keychain.delete("csrf")
    }

    // MARK: - GET/POST

    func get<T: Decodable>(_ action: String, _ params: [String: String] = [:]) async throws -> T {
        var comp = URLComponents(url: CloudAPI.base.appendingPathComponent("/core/api.php"), resolvingAgainstBaseURL: false)
        var items = [URLQueryItem(name: "action", value: action)]
        for (k, v) in params { items.append(URLQueryItem(name: k, value: v)) }
        comp?.queryItems = items
        guard let url = comp?.url else { throw APIError.badResponse }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: req)
        return try Self.decode(data: data, response: response, decoder: decoder)
    }

    func post<T: Decodable>(_ action: String, _ params: [String: String] = [:], ids: [Int]? = nil) async throws -> T {
        var fields: [(String, String)] = [("action", action), ("_csrf", csrf)]
        for (k, v) in params { fields.append((k, v)) }
        if let ids { for id in ids { fields.append(("ids[]", "\(id)")) } }
        var req = URLRequest(url: CloudAPI.base.appendingPathComponent("/core/api.php"))
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = Self.formBody(fields)
        let (data, response) = try await session.data(for: req)
        return try Self.decode(data: data, response: response, decoder: decoder)
    }

    // MARK: - Файлы и папки

    func list(folderId: Int, sort: String = "name", dir: String = "asc") async throws -> ListResponse {
        try await get("list", ["folder_id": "\(folderId)", "sort": sort, "dir": dir])
    }

    func library(kind: String, offset: Int = 0, limit: Int = 1500) async throws -> LibraryResponse {
        try await get("library", ["kind": kind, "offset": "\(offset)", "limit": "\(limit)"])
    }

    func libraryCounts() async throws -> CountsResponse {
        try await get("library_counts")
    }

    func favorites() async throws -> LibraryResponse {
        struct FavResponse: Codable { var items: [FileItem] }
        let r: FavResponse = try await get("favorites")
        return LibraryResponse(kind: "fav", items: r.items, count: r.items.count, hasMore: false, offset: 0)
    }

    func search(_ q: String, mode: String = "all", limit: Int = 200) async throws -> SearchResponse {
        try await get("search", ["q": q, "mode": mode, "limit": "\(limit)"])
    }

    func preview(id: Int) async throws -> FileItem {
        let r: PreviewResponse = try await get("preview", ["id": "\(id)"])
        return r.file
    }

    @discardableResult
    func mkdir(parentId: Int, name: String) async throws -> EmptyResponse {
        try await post("mkdir", ["parent_id": "\(parentId)", "name": name])
    }

    @discardableResult
    func rename(id: Int, name: String) async throws -> EmptyResponse {
        try await post("rename", ["id": "\(id)", "name": name])
    }

    @discardableResult
    func delete(ids: [Int]) async throws -> EmptyResponse {
        try await post("delete", [:], ids: ids)
    }

    @discardableResult
    func move(ids: [Int], targetId: Int) async throws -> EmptyResponse {
        try await post("move", ["target_id": "\(targetId)"], ids: ids)
    }

    @discardableResult
    func copy(ids: [Int], targetId: Int) async throws -> EmptyResponse {
        try await post("copy", ["target_id": "\(targetId)"], ids: ids)
    }

    @discardableResult
    func favSet(ids: [Int], on: Bool) async throws -> EmptyResponse {
        try await post("fav_set", ["on": on ? "1" : "0"], ids: ids)
    }

    func trash() async throws -> TrashResponse {
        try await get("trash")
    }

    @discardableResult
    func restore(ids: [Int]) async throws -> EmptyResponse {
        try await post("restore", [:], ids: ids)
    }

    @discardableResult
    func destroy(ids: [Int]) async throws -> EmptyResponse {
        try await post("destroy", [:], ids: ids)
    }

    @discardableResult
    func trashEmpty() async throws -> EmptyResponse {
        try await post("trash_empty")
    }

    func docTypes() async throws -> DocTypesResponse {
        try await get("doc_types")
    }

    func docList(type: String) async throws -> DocListResponse {
        try await get("doc_list", ["type": type])
    }

    @discardableResult
    func docsUnlock(password: String) async throws -> EmptyResponse {
        try await post("docs_unlock", ["password": password])
    }

    // MARK: - Профиль и безопасность

    func profileGet() async throws -> ProfileResponse { try await get("profile_get") }

    @discardableResult
    func profileSave(displayName: String, email: String) async throws -> EmptyResponse {
        try await post("profile_save", ["display_name": displayName, "email": email])
    }

    @discardableResult
    func passwordChange(old: String, new: String) async throws -> EmptyResponse {
        try await post("password_change", ["old_password": old, "new_password": new])
    }

    @discardableResult
    func sessionRevoke(id: String) async throws -> EmptyResponse {
        try await post("session_revoke", ["id": id])
    }

    func sessionsRevokeOthers() async throws -> RevokeResponse {
        try await post("sessions_revoke_others")
    }

    // MARK: - Публичные ссылки

    func shares() async throws -> SharesResponse { try await get("shares") }

    // MARK: - Общий доступ между пользователями

    func sharedIn() async throws -> SharedInResponse { try await get("shared_in") }

    func usersList() async throws -> UsersListResponse { try await get("users_list") }

    func shareUsers(id: Int) async throws -> GrantsResponse {
        try await get("share_users", ["id": "\(id)"])
    }

    @discardableResult
    func shareUserSet(id: Int, userId: Int, on: Bool, canWrite: Bool) async throws -> EmptyResponse {
        try await post("share_user_set", [
            "id": "\(id)",
            "user_id": "\(userId)",
            "on": on ? "1" : "0",
            "can_write": canWrite ? "1" : "0",
        ])
    }

    func shareGet(id: Int) async throws -> ShareGetResponse {
        try await get("share_get", ["id": "\(id)"])
    }

    func shareSet(id: Int, on: Bool, days: Int = 0, password: String = "") async throws -> ShareSetResponse {
        try await post("share_set", [
            "id": "\(id)",
            "on": on ? "1" : "0",
            "days": "\(days)",
            "password": password,
        ])
    }

    // MARK: - Служебное

    func dirSizes(folderId: Int) async throws -> DirSizesResponse {
        try await get("dir_sizes", ["folder_id": "\(folderId)"])
    }

    func duplicates() async throws -> LibraryResponse { try await library(kind: "dups") }

    func docsState() async throws -> DocsStateResponse { try await get("docs_state") }

    @discardableResult
    func docsCtl(_ cmd: String) async throws -> EmptyResponse {
        try await post("docs_ctl", ["cmd": cmd])
    }

    @discardableResult
    func docSetType(ids: [Int], type: String) async throws -> EmptyResponse {
        try await post("doc_set_type", ["type": type], ids: ids)
    }

    // MARK: - Админ

    func adminStats() async throws -> AdminStats { try await get("admin_stats") }

    func adminUsers() async throws -> AdminUsersResponse { try await get("admin_users") }

    // MARK: - Загрузка

    func upload(fileURL: URL, name: String, parentId: Int, progress: @escaping (Double) -> Void) async throws -> UploadResponse {
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        let mime = Self.mimeType(for: name)

        if size <= 4 * 1024 * 1024 {
            let data = try Data(contentsOf: fileURL)
            progress(0.05)
            let result: UploadResponse = try await multipart(
                action: "upload",
                fields: [("parent_id", "\(parentId)")],
                fileField: "files[]",
                filename: name,
                mime: mime,
                data: data
            )
            progress(1)
            return result
        }

        let chunkSize = 4 * 1024 * 1024
        let total = max(1, (size + chunkSize - 1) / chunkSize)
        let uploadId = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var saved: UploadResponse?
        for index in 0..<total {
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            let fields = [
                ("upload_id", uploadId),
                ("index", "\(index)"),
                ("total", "\(total)"),
                ("name", name),
                ("size", "\(size)"),
                ("parent_id", "\(parentId)"),
            ]
            if index + 1 < total {
                let _: ChunkAck = try await multipart(
                    action: "upload_chunk",
                    fields: fields,
                    fileField: "chunk",
                    filename: "blob",
                    mime: "application/octet-stream",
                    data: chunk
                )
            } else {
                saved = try await multipart(
                    action: "upload_chunk",
                    fields: fields,
                    fileField: "chunk",
                    filename: "blob",
                    mime: "application/octet-stream",
                    data: chunk
                )
            }
            progress(Double(index + 1) / Double(total))
        }
        return saved ?? UploadResponse()
    }

    private func multipart<T: Decodable>(
        action: String,
        fields: [(String, String)],
        fileField: String,
        filename: String,
        mime: String,
        data: Data
    ) async throws -> T {
        let boundary = "----CloudBoundary" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        var allFields = [("action", action), ("_csrf", csrf)]
        allFields.append(contentsOf: fields)
        for (k, v) in allFields {
            add("--\(boundary)\r\n")
            add("Content-Disposition: form-data; name=\"\(k)\"\r\n\r\n")
            add("\(v)\r\n")
        }
        add("--\(boundary)\r\n")
        add("Content-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(filename.replacingOccurrences(of: "\"", with: ""))\"\r\n")
        add("Content-Type: \(mime)\r\n\r\n")
        body.append(data)
        add("\r\n--\(boundary)--\r\n")

        var req = URLRequest(url: CloudAPI.base.appendingPathComponent("/core/api.php"))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = body
        let (respData, response) = try await session.data(for: req)
        return try Self.decode(data: respData, response: response, decoder: decoder)
    }

    // MARK: - Скачивание

    func download(id: Int, name: String) async throws -> URL {
        guard let url = downloadURL(id: id) else { throw APIError.badResponse }
        let (tmp, response) = try await session.download(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw APIError.http(http.statusCode) }
        if let mime = response.mimeType, mime.contains("text/html") { throw APIError.unauthorized }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = name.isEmpty ? "file-\(id)" : name
        let dst = dir.appendingPathComponent(safe)
        try? FileManager.default.removeItem(at: dst)
        try FileManager.default.moveItem(at: tmp, to: dst)
        return dst
    }

    // MARK: - Утилиты

    private static func decode<T: Decodable>(data: Data, response: URLResponse, decoder: JSONDecoder) throws -> T {
        if let http = response as? HTTPURLResponse, http.statusCode == 401 || http.statusCode == 403 {
            throw APIError.unauthorized
        }
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw APIError.http(http.statusCode)
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ok = object["ok"] as? Bool, ok == false {
            throw APIError.server(object["error"] as? String ?? "Ошибка облака")
        }
        guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
            throw APIError.unauthorized
        }
        return try decoder.decode(T.self, from: data)
    }

    private static func formBody(_ fields: [(String, String)]) -> Data {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let body = fields.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
        return Data(body.utf8)
    }

    private static func hiddenCSRF(_ html: String) -> String? {
        guard let range = html.range(of: "name=\"_csrf\" value=\"") else { return nil }
        let rest = html[range.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }

    private static func loginError(_ html: String) -> String? {
        for marker in ["class=\"err\"", "class=\"error\""] {
            guard let range = html.range(of: marker) else { continue }
            let rest = html[range.upperBound...]
            guard let gt = rest.firstIndex(of: ">") else { continue }
            let after = rest[rest.index(after: gt)...]
            guard let close = after.firstIndex(of: "<") else { continue }
            let text = after[..<close].trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        return nil
    }

    static func mimeType(for name: String) -> String {
        let ext = (name as NSString).pathExtension
        if let type = UTType(filenameExtension: ext), let mime = type.preferredMIMEType { return mime }
        return "application/octet-stream"
    }
}
