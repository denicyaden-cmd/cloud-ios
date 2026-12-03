import SwiftUI

struct TrashView: View {
    let onClose: () -> Void

    @EnvironmentObject private var app: AppModel
    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var selected: FileItem?
    @State private var confirmEmpty = false
    @State private var confirmDestroy: FileItem?

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Корзина") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    if items.isEmpty {
                        Color.clear.frame(width: 34, height: 34)
                    } else {
                        PillButton("Очистить") { confirmEmpty = true }
                    }
                }

                if loading && items.isEmpty {
                    Spacer()
                    ProgressView().tint(C.acc)
                    Spacer()
                } else if items.isEmpty {
                    Spacer()
                    Text("Корзина пуста")
                        .font(F.body(16))
                        .foregroundStyle(C.tx2)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                Button {
                                    selected = item
                                } label: {
                                    FileRow(item: item, showInfo: false)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 20)
                    }
                }
            }

            if let item = selected {
                MenuSheet(items: [
                    MenuSheet.Item(icon: "ic_back", title: "Восстановить") {
                        restore(item)
                    },
                    MenuSheet.Item(icon: "ic_trash", title: "Удалить навсегда", danger: true) {
                        selected = nil
                        confirmDestroy = item
                    },
                ]) {
                    selected = nil
                }
            }
        }
        .task { await load() }
        .alert("Очистить корзину?", isPresented: $confirmEmpty) {
            Button("Очистить", role: .destructive) { emptyTrash() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Файлы будут удалены без возможности восстановления.")
        }
        .alert("Удалить навсегда?", isPresented: Binding(
            get: { confirmDestroy != nil },
            set: { if !$0 { confirmDestroy = nil } }
        )) {
            Button("Удалить", role: .destructive) {
                guard let item = confirmDestroy else { return }
                confirmDestroy = nil
                Task {
                    do {
                        try await app.api.destroy(ids: [item.id])
                        app.showToast("Удалено навсегда")
                        await load()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) { confirmDestroy = nil }
        }
    }

    private func restore(_ item: FileItem) {
        Task {
            do {
                try await app.api.restore(ids: [item.id])
                app.showToast("Восстановлено")
                await load()
            } catch { app.report(error) }
        }
    }

    private func emptyTrash() {
        Task {
            do {
                try await app.api.trashEmpty()
                app.showToast("Корзина очищена")
                await load()
            } catch { app.report(error) }
        }
    }

    private func load() async {
        loading = true
        do {
            items = try await app.api.trash().items
        } catch { app.report(error) }
        loading = false
    }
}
