import SwiftUI

/// Дубликаты: файлы с одинаковым размером и расширением (library kind=dups).
struct DuplicatesView: View {
    let onClose: () -> Void
    let actions: RootActions

    @EnvironmentObject private var app: AppModel
    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var preview: PreviewTarget?
    @State private var selection: Set<Int> = []
    @State private var selecting = false
    @State private var confirmDelete = false

    private var groups: [(size: Int, items: [FileItem])] {
        var out: [(Int, [FileItem])] = []
        for item in items {
            if out.last?.0 == item.size {
                out[out.count - 1].1.append(item)
            } else {
                out.append((item.size, [item]))
            }
        }
        return out
    }

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: selecting ? "Выбрано: \(selection.count)" : "Дубликаты") {
                    if selecting {
                        PillButton("Отмена") { selecting = false; selection = [] }
                    } else {
                        PillButton(icon: "ic_back", square: true, action: onClose)
                    }
                } right: {
                    if selecting {
                        PillButton("Все") { selection = Set(items.map(\.id)) }
                    } else if !items.isEmpty {
                        PillButton("Выбрать") { selecting = true }
                    } else {
                        Color.clear.frame(width: 34, height: 34)
                    }
                }

                if loading && items.isEmpty {
                    Spacer()
                    ProgressView().tint(C.acc)
                    Spacer()
                } else if items.isEmpty {
                    Spacer()
                    Text("Дубликатов нет.")
                        .font(F.body(16))
                        .foregroundStyle(C.tx2)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                                Text("\(Format.bytes(group.size)) · \(group.items.count)")
                                    .font(F.body(13, .medium))
                                    .foregroundStyle(C.tx2)
                                    .padding(.horizontal, 18)
                                    .padding(.top, 14)
                                    .padding(.bottom, 4)
                                ForEach(group.items) { item in
                                    Button {
                                        if selecting {
                                            if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
                                        } else {
                                            let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
                                            preview = PreviewTarget(items: items, index: index)
                                        }
                                    } label: {
                                        HStack(spacing: 0) {
                                            FileRow(item: item, showInfo: false)
                                            if selecting {
                                                Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                                    .font(.system(size: 22))
                                                    .foregroundStyle(selection.contains(item.id) ? C.acc : C.tx2)
                                                    .padding(.trailing, 16)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.bottom, 24)
                    }
                    .refreshable { await load() }
                }

                if selecting {
                    BottomActionBar(actions: [
                        .init(icon: "ic_trash", danger: true, enabled: !selection.isEmpty) { confirmDelete = true },
                    ])
                }
            }
        }
        .task { await load() }
        .fullScreenCover(item: $preview) { target in
            PreviewView(items: target.items, index: target.index, actions: actions) {
                preview = nil
            }
        }
        .alert("Удалить выбранное?", isPresented: $confirmDelete) {
            Button("В корзину", role: .destructive) { deleteSelected() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Файлы переместятся в корзину.")
        }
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
            items = try await app.api.duplicates().items
        } catch { app.report(error) }
        loading = false
    }
}
