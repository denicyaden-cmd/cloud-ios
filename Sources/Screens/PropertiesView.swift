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
                    }
                    .background(Color(hex: 0x0E233E))
                    .overlay(alignment: .top) { Rectangle().fill(C.card2).frame(height: 1) }
                    .overlay(alignment: .bottom) { Rectangle().fill(C.card2).frame(height: 1) }
                    .padding(.bottom, 34)
                }
            }

            BottomActionBar(actions: [
                .init(icon: "ic_move") { transfer = .move },
                .init(icon: "ic_copy") { transfer = .copy },
                .init(icon: "ic_pencil") {
                    renameText = item.name
                    showRename = true
                },
                .init(icon: "ic_trash", danger: true) { confirmDelete = true },
            ])
        }
        .background(C.bg)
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
}
