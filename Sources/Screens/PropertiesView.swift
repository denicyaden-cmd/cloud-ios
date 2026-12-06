import SwiftUI

struct PropertiesView: View {
    let actions: RootActions
    let onClose: () -> Void
    let onChanged: () -> Void

    @EnvironmentObject private var app: AppModel
    @State private var item: FileItem
    @State private var transfer: TransferMode?
    @State private var showRename = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @State private var preview: PreviewTarget?
    @State private var showMore = false
    @State private var favorite = false
    @State private var share: ShareInfo?
    @State private var shareLoaded = false
    @State private var confirmRevoke = false
    @State private var docTypes: [DocType] = []
    @State private var docTypeMenu: MenuSpec?
    @State private var downloading = false
    @State private var showGrants = false

    private var readOnly: Bool { item.readOnlyShared }

    init(item: FileItem, actions: RootActions, onClose: @escaping () -> Void, onChanged: @escaping () -> Void) {
        _item = State(initialValue: item)
        self.actions = actions
        self.onClose = onClose
        self.onChanged = onChanged
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: "Свойства") {
                PillButton(icon: "ic_back", square: true, action: onClose)
            } right: {
                Color.clear.frame(width: 34, height: 34)
            }

            ScrollView {
                VStack(spacing: 0) {
                    bigPreview
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .clipped()

                    Text(item.name)
                        .font(F.body(17, .semibold))
                        .foregroundStyle(C.tx)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 14)
                        .padding(.bottom, 16)

                    VStack(spacing: 0) {
                        if !item.isDir {
                            kvRow("Размер", Format.bytes(item.size))
                        }
                        kvRow("Изменён", Format.dateTimeText(item.modifiedAt ?? item.createdAt))
                        if item.sharedWithMe == true {
                            kvRow("Владелец", item.ownerName ?? item.owner ?? "—")
                            kvRow("Доступ", item.canWrite == true ? "запись" : "только чтение")
                        }
                        if shareLoaded {
                            kvRow("Публичная ссылка", share?.url == nil ? "нет" : "есть")
                        }
                    }
                    .background(Color(hex: 0x0E233E))
                    .overlay(alignment: .top) { Rectangle().fill(C.card2).frame(height: 1) }
                    .overlay(alignment: .bottom) { Rectangle().fill(C.card2).frame(height: 1) }
                    .padding(.bottom, 34)
                }
            }

            if readOnly {
                BottomActionBar(actions: [
                    .init(icon: "ic_copy") { transfer = .copy },
                    .init(icon: "ic_down") { download() },
                    .init(icon: "ic_more") { showMore = true },
                ])
            } else {
                BottomActionBar(actions: [
                    .init(icon: "ic_move") { transfer = .move },
                    .init(icon: "ic_copy") { transfer = .copy },
                    .init(icon: "ic_pencil") {
                        renameText = item.name
                        showRename = true
                    },
                    .init(icon: "ic_more") { showMore = true },
                    .init(icon: "ic_trash", danger: true) { confirmDelete = true },
                ])
            }
        }
        .background(C.bg)
        .task { await loadMeta() }
        .overlay {
            if showMore {
                MenuSheet(items: moreItems) { showMore = false }
            }
        }
        .overlay {
            if let docTypeMenu {
                MenuSheet(items: docTypeMenu.items) { self.docTypeMenu = nil }
            }
        }
        .overlay {
            if showGrants {
                GrantsView(item: item, onClose: { showGrants = false })
            }
        }
        .overlay {
            if let transfer {
                FolderPicker(
                    title: transfer == .move ? "Переместить в…" : "Копировать в…",
                    okTitle: transfer == .move ? "Переместить сюда" : "Копировать сюда",
                    exclude: [item.id],
                    onClose: { self.transfer = nil },
                    onPick: { target in
                        let mode = transfer
                        self.transfer = nil
                        Task {
                            do {
                                if mode == .move {
                                    try await app.api.move(ids: [item.id], targetId: target)
                                } else {
                                    try await app.api.copy(ids: [item.id], targetId: target)
                                }
                                app.showToast(mode == .move ? "Перемещено" : "Скопировано")
                                onChanged()
                                onClose()
                            } catch { app.report(error) }
                        }
                    }
                )
            }
        }
        .fullScreenCover(item: $preview) { target in
            PreviewView(items: target.items, index: target.index, actions: actions) {
                preview = nil
            }
        }
        .alert("Переименовать", isPresented: $showRename) {
            TextField("Новое имя", text: $renameText)
            Button("Сохранить") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, name != item.name else { return }
                Task {
                    do {
                        try await app.api.rename(id: item.id, name: name)
                        app.showToast("Переименовано")
                        onChanged()
                        onClose()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Удалить?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) {
                Task {
                    do {
                        try await app.api.delete(ids: [item.id])
                        app.showToast("Удалено")
                        onChanged()
                        onClose()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Файл переместится в корзину.")
        }
        .alert("Отозвать ссылку?", isPresented: $confirmRevoke) {
            Button("Отозвать", role: .destructive) { revokeShare() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Ссылка перестанет открываться у всех.")
        }
    }

    private var moreItems: [MenuSheet.Item] {
        var items: [MenuSheet.Item] = []
        items.append(.init(icon: "ic_info", title: favorite ? "Убрать из избранного" : "В избранное") {
            toggleFavorite()
        })
        if !readOnly && item.sharedWithMe != true {
            items.append(.init(icon: "ic_users", title: "Доступ пользователям…") { showGrants = true })
        }
        if !item.isDir {
            if !readOnly {
                items.append(.init(icon: "ic_link", title: share?.url == nil ? "Создать публичную ссылку" : "Скопировать ссылку") {
                    shareAction()
                })
                if share?.url != nil {
                    items.append(.init(icon: "ic_trash", title: "Отозвать ссылку", danger: true) {
                        confirmRevoke = true
                    })
                }
            }
            items.append(.init(icon: "ic_down", title: "Скачать") { download() })
        }
        if !readOnly && !docTypes.isEmpty && !item.isDir {
            items.append(.init(icon: "ic_docs", title: "Раздел документа…") { showDocTypeMenu() })
        }
        return items
    }

    @ViewBuilder private var bigPreview: some View {
        if item.isDir {
            Image("folder")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 130, height: 104)
        } else if let thumb = item.thumb {
            RemoteImage(path: thumb, size: 600)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onTapGesture {
                    preview = PreviewTarget(items: [item], index: 0)
                }
        } else {
            Icon(KindColor.icon(item.kind), size: 110, color: KindColor.color(item.kind))
        }
    }

    private func kvRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(F.body(16))
                .foregroundStyle(C.tx2)
            Spacer()
            Text(value)
                .font(F.body(16))
                .foregroundStyle(Color(hex: 0x93A7C1))
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) {
            Rectangle().fill(C.card2).frame(height: 1)
        }
    }

    private func loadMeta() async {
        if let favorites = try? await app.api.favorites().items {
            favorite = favorites.contains { $0.id == item.id }
        }
        if let state = try? await app.api.docsState(), let types = state.types {
            docTypes = types
        }
        if !readOnly, !item.isDir, let result = try? await app.api.shareGet(id: item.id) {
            share = result.share
        }
        shareLoaded = true
    }

    private func toggleFavorite() {
        let next = !favorite
        Task {
            do {
                try await app.api.favSet(ids: [item.id], on: next)
                favorite = next
                app.showToast(next ? "В избранном" : "Убрано из избранного")
            } catch { app.report(error) }
        }
    }

    private func shareAction() {
        Task {
            do {
                if let url = share?.url {
                    UIPasteboard.general.string = url
                    app.showToast("Ссылка скопирована")
                    return
                }
                let result = try await app.api.shareSet(id: item.id, on: true)
                share = result.share
                if let url = result.share?.url {
                    UIPasteboard.general.string = url
                    app.showToast("Ссылка создана и скопирована")
                }
            } catch { app.report(error) }
        }
    }

    private func revokeShare() {
        Task {
            do {
                _ = try await app.api.shareSet(id: item.id, on: false)
                share = nil
                app.showToast("Ссылка отозвана")
            } catch { app.report(error) }
        }
    }

    private func showDocTypeMenu() {
        var options: [MenuSheet.Item] = [
            .init(icon: "ic_docs", title: "Автоматически") {
                setDocType("")
            },
            .init(icon: "ic_close", title: "Это не документ", danger: true) {
                setDocType("-")
            },
        ]
        for type in docTypes {
            options.append(.init(icon: "ic_docs", title: type.name) { setDocType(type.id) })
        }
        docTypeMenu = MenuSpec(items: options)
    }

    private func setDocType(_ type: String) {
        Task {
            do {
                try await app.api.docSetType(ids: [item.id], type: type)
                app.showToast("Раздел обновлён")
            } catch { app.report(error) }
        }
    }

    private func download() {
        downloading = true
        Task {
            do {
                let url = try await app.api.download(id: item.id, name: item.name)
                UIActivityViewController.present(items: [url])
            } catch { app.report(error) }
            downloading = false
        }
    }
}

extension UIActivityViewController {
    static func present(items: [Any]) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first,
              let root = window.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        top.present(UIActivityViewController(activityItems: items, applicationActivities: nil), animated: true)
    }
}
