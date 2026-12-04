import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

extension Notification.Name {
    static let cloudFilesChanged = Notification.Name("cloudFilesChanged")
}

enum Tab: Hashable {
    case gallery, albums, files, docs
}

struct MenuSpec: Identifiable {
    let id = UUID()
    var items: [MenuSheet.Item]
}

/// Действия, которые экраны просят у корневого вида.
struct RootActions {
    var menu: (MenuSpec) -> Void
    var addMenu: (Int) -> Void
    var uploadPhotos: (Int) -> Void
    var uploadFiles: (Int) -> Void
    var newFolder: (Int) -> Void
    var profile: () -> Void
    var refresh: () -> Void
    var goTab: (Tab) -> Void
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel

    @State private var tab: Tab = .gallery
    @State private var hideTabs = false
    @State private var menu: MenuSpec?
    @State private var showProfile = false
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var uploadParent = 0
    @State private var currentFolder = 0
    @State private var showNewFolder = false
    @State private var newFolderName = ""

    private var actions: RootActions {
        RootActions(
            menu: { menu = $0 },
            addMenu: { parent in
                uploadParent = parent
                menu = MenuSpec(items: [
                    .init(icon: "ic_folderplus", title: "Создать папку") { showNewFolder = true },
                    .init(icon: "ic_gallery", title: "Загрузить фото и видео") { showPhotos = true },
                    .init(icon: "ic_docs", title: "Загрузить файлы") { showFiles = true },
                ])
            },
            uploadPhotos: { parent in uploadParent = parent; showPhotos = true },
            uploadFiles: { parent in uploadParent = parent; showFiles = true },
            newFolder: { parent in uploadParent = parent; showNewFolder = true },
            profile: { showProfile = true },
            refresh: { NotificationCenter.default.post(name: .cloudFilesChanged, object: nil) },
            goTab: { tab = $0 }
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            C.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                content
                if !hideTabs {
                    TabBar(tab: $tab, onPlus: { actions.addMenu(tab == .files ? currentFolder : 0) })
                }
            }

            if let menu {
                MenuSheet(items: menu.items) { self.menu = nil }
            }

            if showProfile {
                ProfileView(onClose: { showProfile = false }, actions: actions)
            }

            if let toast = app.toast {
                VStack {
                    Spacer()
                    ToastView(text: toast, progress: app.toastProgress)
                        .padding(.bottom, hideTabs ? 16 : 76)
                }
                .allowsHitTesting(false)
            }
        }
        .photosPicker(
            isPresented: $showPhotos,
            selection: $photoItems,
            matching: .any(of: [.images, .videos])
        )
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            let parent = uploadParent
            let picked = items
            photoItems = []
            Task { await uploadPicked(picked, parent: parent) }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else {
                if case .failure(let error) = result { app.report(error) }
                return
            }
            let parent = uploadParent
            Task { await uploadURLs(urls, parent: parent) }
        }
        .alert("Новая папка", isPresented: $showNewFolder) {
            TextField("Название", text: $newFolderName)
            Button("Создать") {
                let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                newFolderName = ""
                guard !name.isEmpty else { return }
                let parent = uploadParent
                Task {
                    do {
                        try await app.api.mkdir(parentId: parent, name: name)
                        app.showToast("Папка создана")
                        NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) { newFolderName = "" }
        } message: {
            Text("Введите название папки")
        }
        .onChange(of: tab) { _, _ in hideTabs = false }
        .onReceive(NotificationCenter.default.publisher(for: .uploadProgress)) { note in
            guard let name = note.userInfo?["name"] as? String,
                  let progress = note.userInfo?["progress"] as? Double else { return }
            app.showToast("Загружаю \(name)", progress: progress)
        }
        .onReceive(NotificationCenter.default.publisher(for: .uploadFinished)) { note in
            let name = note.userInfo?["name"] as? String ?? ""
            if let error = note.userInfo?["error"] as? String {
                app.showToast("\(name): \(error)")
            } else {
                app.showToast("Загружено: \(name)")
            }
            guard UploadCenter.shared.pending == 0 else { return }
            Task { await app.refreshQuota() }
            NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
        }
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .gallery:
            GalleryView(kind: nil, title: "Галерея", onBack: nil, actions: actions)
        case .albums:
            AlbumsView(hideTabs: $hideTabs, actions: actions, onOpenDocs: { tab = .docs })
        case .files:
            FilesView(hideTabs: $hideTabs, actions: actions, currentFolder: $currentFolder)
        case .docs:
            DocsView(hideTabs: $hideTabs, actions: actions)
        }
    }

    // MARK: - Загрузка

    private func uploadPicked(_ items: [PhotosPickerItem], parent: Int) async {
        for item in items {
            do {
                guard let media = try await item.loadTransferable(type: PickedMedia.self) else { continue }
                await uploadOne(media.url, parent: parent)
            } catch {
                app.report(error)
            }
        }
        await app.refreshQuota()
        NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
    }

    private func uploadURLs(_ urls: [URL], parent: Int) async {
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: url, to: tmp)
                await uploadOne(tmp, parent: parent)
                try? FileManager.default.removeItem(at: tmp)
            } catch {
                app.report(error)
            }
        }
        await app.refreshQuota()
        NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
    }

    private func uploadOne(_ url: URL, parent: Int) async {
        do {
            try await UploadCenter.shared.enqueue(fileURL: url, name: url.lastPathComponent, parentId: parent)
            app.showToast("В очереди: \(url.lastPathComponent)")
        } catch {
            app.report(error)
        }
    }
}

/// Передача выбранного фото/видео во временный файл.
struct PickedMedia: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .image) { media in
            SentTransferredFile(media.url)
        } importing: { received in
            try copy(received.file)
        }
        FileRepresentation(contentType: .movie) { media in
            SentTransferredFile(media.url)
        } importing: { received in
            try copy(received.file)
        }
    }

    private static func copy(_ source: URL) throws -> PickedMedia {
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "-" + source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: dst)
        return PickedMedia(url: dst)
    }
}

struct TabBar: View {
    @Binding var tab: Tab
    var onPlus: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            item(.gallery, "ic_gallery", "Галерея")
            item(.albums, "ic_albums", "Альбомы")
            Button(action: onPlus) {
                ZStack {
                    Circle().fill(C.acc)
                    Icon("ic_plus", size: 28, color: .white)
                }
                .frame(width: 60, height: 60)
                .shadow(color: Color(hex: 0x1A7BFF).opacity(0.35), radius: 9, y: 4)
            }
            .buttonStyle(.plain)
            .frame(width: 64)
            .offset(y: -14)
            item(.files, "ic_files", "Файлы")
            item(.docs, "ic_docs", "Документы")
        }
        .padding(.top, 6)
        .frame(height: Size.tabBar, alignment: .top)
        .background(C.bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(C.tabLine).frame(height: 1)
        }
    }

    private func item(_ value: Tab, _ icon: String, _ title: String) -> some View {
        Button {
            tab = value
        } label: {
            VStack(spacing: 3) {
                Icon(icon, size: 24, color: tab == value ? C.acc : C.tabText)
                Text(title)
                    .font(F.body(11))
                    .foregroundStyle(tab == value ? C.acc : C.tabText)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
