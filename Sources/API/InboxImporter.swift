import Foundation

/// Забирает файлы, которыми поделились через Share Extension, и ставит их в очередь загрузки.
/// Сама расширение ничего не грузит: кладёт файл в общий контейнер и манифест, а приложение
/// при запуске/возврате в foreground/фоновой задаче переносит их в UploadCenter.
@MainActor
final class InboxImporter {
    static let shared = InboxImporter()

    private var running = false

    func importPending() async {
        guard !running else { return }
        guard let inbox = AppGroup.inboxURL else { return }
        let fm = FileManager.default
        let manifestURL = inbox.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let entries = try? JSONDecoder().decode([InboxEntry].self, from: data),
              !entries.isEmpty else { return }

        running = true
        defer { running = false }

        var remaining: [InboxEntry] = []
        for entry in entries {
            let src = inbox.appendingPathComponent(entry.file)
            guard fm.fileExists(atPath: src.path) else { continue }
            do {
                try await UploadCenter.shared.enqueue(fileURL: src, name: entry.name, parentId: 0)
            } catch {
                remaining.append(entry)
            }
        }

        if remaining.isEmpty {
            try? fm.removeItem(at: manifestURL)
        } else if let out = try? JSONEncoder().encode(remaining) {
            try? out.write(to: manifestURL, options: .atomic)
        }
        UploadCenter.shared.resume()
    }
}
