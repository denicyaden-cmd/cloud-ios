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
    @State private var selecting = false
    @State private var selection: Set<Int> = []
    @State private var transfer: TransferMode?
    @State private var confirmDeleteMany = false
    @State private var dirSizes: [Int: Int] = [:]
    @AppStorage("cloud.sort") private var sort = "name"
    @AppStorage("cloud.dir") private var dir = "asc"

    private var folderId: Int { stack.last?.id ?? 0 }
    private var folderName: String { stack.last?.name ?? "Файлы" }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: selecting ? (selection.isEmpty ? "Выберите файлы" : "Выбрано: \(selection.count)") : folderName) {
                if selecting {
                    PillButton("Отмена") { selecting = false; selection = [] }
                } else if stack.isEmpty {
                    AvatarButton(user: app.user) { actions.profile() }
                } else {
                    PillButton(icon: "ic_back", square: true) { goBack() }
                }
            } right: {
                if selecting {
                    PillButton("Все") { selection = Set(items.map(\.id)) }
                } else {
                    HStack(spacing: 8) {
                        if !stack.isEmpty {
                            PillButton(icon: "ic_plus", square: true) { actions.addMenu(folderId) }
                        }
                        PillButton("Выбрать") { selecting = true }
                        PillButton(icon: "ic_filter", square: true) { sortMenu() }
                    }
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
                                tap(item)
                            } label: {
                                HStack(spacing: 0) {
                                    FileRow(
                                        item: item,
                                        showInfo: !selecting,
                                        selected: selecting && selection.contains(item.id),
                                        sizeText: item.isDir ? dirSizes[item.id].map { Format.bytes($0) } : nil
                                    ) {
                                        properties = item
                                    }
                                    if selecting {
                                        Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 22))
                                            .foregroundStyle(selection.contains(item.id) ? C.acc : C.tx2)
                                            .padding(.trailing, 14)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .refreshable { await load() }
            }

            if selecting {
                BottomActionBar(actions: [
                    .init(icon: "ic_move", enabled: !selection.isEmpty) { transfer = .move },
                    .init(icon: "ic_copy", enabled: !selection.isEmpty) { transfer = .copy },
                    .init(icon: "ic_trash", danger: true, enabled: !selection.isEmpty) { confirmDeleteMany = true },
                ])
            }
        }
        .background(C.bg)
        .task { await load() }
        .onChange(of: stack.count) { _, _ in
            currentFolder = folderId
            hideTabs = !stack.isEmpty || selecting
        }
        .onChange(of: selecting) { _, value in hideTabs = !stack.isEmpty || value }
        .onAppear {
            currentFolder = folderId
            hideTabs = !stack.isEmpty || selecting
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
        .overlay {
            if let transfer {
                FolderPicker(
                    title: transfer == .move ? "Переместить в…" : "Копировать в…",
                    okTitle: transfer == .move ? "Переместить сюда" : "Копировать сюда",
                    exclude: selection,
                    onClose: { self.transfer = nil },
                    onPick: { target in
                        let mode = transfer
                        self.transfer = nil
                        let ids = Array(selection)
                        Task {
                            do {
                                if mode == .move {
                                    try await app.api.move(ids: ids, targetId: target)
                                } else {
                                    try await app.api.copy(ids: ids, targetId: target)
                                }
                                app.showToast(mode == .move ? "Перемещено" : "Скопировано")
                                selecting = false
                                selection = []
                                await load()
                            } catch { app.report(error) }
                        }
                    }
                )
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
        .alert("Удалить выбранное?", isPresented: $confirmDeleteMany) {
            Button("В корзину", role: .destructive) { deleteSelected() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Файлы переместятся в корзину.")
        }
    }

    private func tap(_ item: FileItem) {
        if selecting {
            if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
        } else {
            open(item)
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

    private func deleteSelected() {
        let ids = Array(selection)
        Task {
            do {
                try await app.api.delete(ids: ids)
                app.showToast("Удалено: \(ids.count)")
                selecting = false
                selection = []
                await load()
            } catch { app.report(error) }
        }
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
            if let sizes = try? await app.api.dirSizes(folderId: folderId) {
                var parsed: [Int: Int] = [:]
                for (key, value) in sizes.sizes {
                    if let id = Int(key) { parsed[id] = value }
                }
                dirSizes = parsed
            }
        } catch {
            app.report(error)
        }
        loading = false
    }
}
