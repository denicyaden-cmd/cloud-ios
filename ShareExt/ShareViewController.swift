import UIKit
import UniformTypeIdentifiers

/// Share Extension: принимает файл/фото/видео из «Поделиться» и кладёт его
/// в общий контейнер App Group. Загрузку выполняет основное приложение.
final class ShareViewController: UIViewController {
    private let spinner = UIActivityIndicatorView(style: .large)
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        spinner.color = .white
        spinner.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Добавляю в облако…"
        label.textColor = .white
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        view.addSubview(label)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -12),
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 14),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        spinner.startAnimating()
        Task { await saveAttachments() }
    }

    private func saveAttachments() async {
        guard let inbox = AppGroup.inboxURL else {
            finish(success: false)
            return
        }
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var saved: [InboxEntry] = []
        for item in items {
            for provider in item.attachments ?? [] {
                if let entry = await load(provider, into: inbox) {
                    saved.append(entry)
                }
            }
        }
        if !saved.isEmpty {
            appendManifest(saved, inbox: inbox)
        }
        finish(success: !saved.isEmpty)
    }

    private func load(_ provider: NSItemProvider, into inbox: URL) async -> InboxEntry? {
        let types = [
            UTType.item.identifier,
            UTType.fileURL.identifier,
            UTType.image.identifier,
            UTType.movie.identifier,
        ]
        for type in types where provider.hasItemConformingToTypeIdentifier(type) {
            if let entry = await load(provider, type: type, into: inbox) {
                return entry
            }
        }
        return nil
    }

    private func load(_ provider: NSItemProvider, type: String, into inbox: URL) async -> InboxEntry? {
        await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                guard let url, error == nil else {
                    continuation.resume(returning: nil)
                    return
                }
                let rawName = url.lastPathComponent
                let name = rawName.isEmpty ? UUID().uuidString : rawName
                let destination = inbox.appendingPathComponent(UUID().uuidString + "-" + name)
                do {
                    try FileManager.default.copyItem(at: url, to: destination)
                    continuation.resume(returning: InboxEntry(
                        file: destination.lastPathComponent,
                        name: name,
                        added: Date().timeIntervalSince1970
                    ))
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func appendManifest(_ entries: [InboxEntry], inbox: URL) {
        let url = inbox.appendingPathComponent("manifest.json")
        var all: [InboxEntry] = []
        if let data = try? Data(contentsOf: url),
           let existing = try? JSONDecoder().decode([InboxEntry].self, from: data) {
            all = existing
        }
        all.append(contentsOf: entries)
        if let data = try? JSONEncoder().encode(all) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func finish(success: Bool) {
        DispatchQueue.main.async {
            self.spinner.stopAnimating()
            self.label.text = success ? "Добавлено в облако" : "Не удалось добавить"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self.extensionContext?.completeRequest(returningItems: nil)
            }
        }
    }
}
