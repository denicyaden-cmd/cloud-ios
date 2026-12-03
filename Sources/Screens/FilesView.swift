import SwiftUI

struct FolderRef: Identifiable, Equatable {
    let id: Int
    let name: String
}

struct FilesView: View {
    @Binding var hideTabs: Bool
    let actions: RootActions
    @Binding var currentFolder: Int

    @EnvironmentObject private var app: AppModel

    @State private var stack: [FolderRef] = []
    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var preview: PreviewTarget?
    @State private var properties: FileItem?
    @State private var renameItem: FileItem?
    @State private var renameText = ""
    @State private var deleteItem: FileItem?
    @AppStorage("cloud.sort") private var sort = "name"
    @AppStorage("cloud.dir") private var dir = "asc"

    private var folderId: Int { stack.last?.id ?? 0 }
    private var folderName: String { stack.last?.name ?? "Файлы" }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: folderName) {
                if stack.isEmpty {
                    AvatarButton(user: app.user) { actions.profile() }
                } else {
                    PillButton(icon: "ic_back", square: true) { goBack() }
                }
            } right: {
                HStack(spacing: 8) {
                    if !stack.isEmpty {
                        PillButton(icon: "ic_plus", square: true) { actions.addMenu(folderId) }
                    }
                    PillButton(icon: "ic_filter", square: true) { sortMenu() }
                }
            }

            if loading && items.isEmpty {
                Spacer()
                ProgressView().tint(C.acc)
                Spacer()
            } else if items.isEmpty {
                Spacer()
                Text("Здесь пока пусто")
                    .font(F.body(16))
                    .foregroundStyle(C.tx2)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            Button {
                                open(item)
                            } label: {
                                FileRow(item: item) {
                                    properties = item
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .refreshable { await load() }
            }
        }
        .background(C.bg)
        .task { await load() }
        .onChange(of: stack.count) { _, _ in
            currentFolder = folderId
            hideTabs = !stack.isEmpty
        }
        .onAppear {
            currentFolder = folderId
            hideTabs = !stack.isEmpty
        }
        .onReceive(NotificationCenter.default.publisher(for: .cloudFilesChanged)) { _ in
            Task { await load() }
        }
        .fullScreenCover(item: $preview) { target in
            PreviewView(items: target.items, index: target.index, actions: actions) {
                preview = nil
            }
        }
        .fullScreenCover(item: $properties) { item in
            PropertiesView(item: item, actions: actions, onClose: { properties = nil }) {
                Task { await load() }
            }
        }
        .alert("Переименовать", isPresented: Binding(
            get: { renameItem != nil },
            set: { if !$0 { renameItem = nil } }
        )) {
            TextField("Новое имя", text: $renameText)
            Button("Сохранить") {
                guard let item = renameItem else { return }
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                renameItem = nil
                guard !name.isEmpty, name != item.name else { return }
                Task {
                    do {
                        try await app.api.rename(id: item.id, name: name)
                        app.showToast("Переименовано")
                        await load()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) { renameItem = nil }
        }
        .alert("Удалить?", isPresented: Binding(
            get: { deleteItem != nil },
            set: { if !$0 { deleteItem = nil } }
        )) {
            Button("Удалить", role: .destructive) {
                guard let item = deleteItem else { return }
                deleteItem = nil
                Task {
                    do {
                        try await app.api.delete(ids: [item.id])
                        app.showToast("Удалено")
                        await load()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) { deleteItem = nil }
        } message: {
            Text("Файл переместится в корзину.")
        }
    }

    private func open(_ item: FileItem) {
        if item.isDir {
            stack.append(FolderRef(id: item.id, name: item.name))
            items = []
            Task { await load() }
        } else {
            let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
            preview = PreviewTarget(items: items, index: index)
        }
    }

    private func goBack() {
        guard !stack.isEmpty else { return }
        stack.removeLast()
        items = []
        Task { await load() }
    }

    private func sortMenu() {
        let options: [(String, String, String)] = [
            ("name", "asc", "По имени (А → Я)"),
            ("name", "desc", "По имени (Я → А)"),
            ("date", "desc", "Сначала новые"),
            ("date", "asc", "Сначала старые"),
            ("size", "desc", "Сначала большие"),
            ("size", "asc", "Сначала маленькие"),
        ]
        actions.menu(MenuSpec(items: options.map { value, direction, title in
            MenuSheet.Item(icon: sort == value && dir == direction ? "ic_chevr" : "ic_filter", title: title) {
                sort = value
                dir = direction
                Task { await load() }
            }
        }))
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            let response = try await app.api.list(folderId: folderId, sort: sort, dir: dir)
            items = response.items
            if let last = stack.last, last.name != response.breadcrumbs.last?.name, let crumb = response.breadcrumbs.last {
                stack[stack.count - 1] = FolderRef(id: crumb.id, name: crumb.name)
            }
        } catch {
            app.report(error)
        }
        loading = false
    }
}
