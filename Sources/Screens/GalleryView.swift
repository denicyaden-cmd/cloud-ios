import SwiftUI

struct PreviewTarget: Identifiable {
    let id = UUID()
    let items: [FileItem]
    let index: Int
}

enum TransferMode {
    case move, copy
}

struct GalleryView: View {
    let kind: String?
    let title: String
    let onBack: (() -> Void)?
    let actions: RootActions

    @EnvironmentObject private var app: AppModel

    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var hasMore = false
    @State private var selecting = false
    @State private var selection: Set<Int> = []
    @State private var filter: String?
    @State private var preview: PreviewTarget?
    @State private var transfer: TransferMode?
    @State private var confirmDelete = false

    private var effectiveKind: String {
        kind ?? filter ?? "media"
    }

    private var groups: [(label: String, items: [FileItem])] {
        var out: [(String, [FileItem])] = []
        for item in items {
            let label = Format.dayLabel(item.modifiedAt ?? item.createdAt)
            if out.last?.0 != label {
                out.append((label, []))
            }
            out[out.count - 1].1.append(item)
        }
        return out
    }

    private var storyDays: [(label: String, items: [FileItem])] {
        Array(groups.filter { group in group.items.contains { $0.isImage } }.prefix(3))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            content
            if selecting {
                BottomActionBar(actions: [
                    .init(icon: "ic_move", enabled: !selection.isEmpty) { transfer = .move },
                    .init(icon: "ic_copy", enabled: !selection.isEmpty) { transfer = .copy },
                    .init(icon: "ic_trash", danger: true, enabled: !selection.isEmpty) { confirmDelete = true },
                ])
            }
        }
        .background(C.bg)
        .task { await load(reset: true) }
        .onReceive(NotificationCenter.default.publisher(for: .cloudFilesChanged)) { _ in
            Task { await load(reset: true) }
        }
        .fullScreenCover(item: $preview) { target in
            PreviewView(items: target.items, index: target.index, actions: actions) {
                preview = nil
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
                                await load(reset: true)
                            } catch { app.report(error) }
                        }
                    }
                )
            }
        }
        .alert("Удалить выбранное?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) { deleteSelected() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Файлы переместятся в корзину.")
        }
    }

    private var topBar: some View {
        TopBar(title: selecting ? (selection.isEmpty ? "Выберите файлы" : "Выбрано: \(selection.count)") : title) {
            if selecting {
                PillButton("Отмена") {
                    selecting = false
                    selection = []
                }
            } else if let onBack {
                PillButton(icon: "ic_back", square: true, action: onBack)
            } else {
                AvatarButton(user: app.user) { actions.profile() }
            }
        } right: {
            if selecting {
                PillButton("Все") {
                    selection = Set(items.map(\.id))
                }
            } else {
                HStack(spacing: 8) {
                    PillButton("Выбрать") { selecting = true }
                    if onBack == nil {
                        PillButton(icon: "ic_filter", square: true) { filterMenu() }
                    }
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if loading && items.isEmpty {
            Spacer()
            ProgressView().tint(C.acc)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if onBack == nil && !selecting && !storyDays.isEmpty {
                        Text("Истории")
                            .font(F.head(21))
                            .foregroundStyle(C.tx)
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 12)
                        stories
                    }
                    if items.isEmpty {
                        Text("Фото и видео пока нет.\nНажмите «+», чтобы загрузить.")
                            .font(F.body(16))
                            .foregroundStyle(C.tx2)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 60)
                    }
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                        Text(group.label)
                            .font(F.head(19))
                            .foregroundStyle(C.tx)
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                            .padding(.bottom, 8)
                        grid(group.items)
                    }
                    if hasMore {
                        ProgressView()
                            .tint(C.acc)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .onAppear { loadMore() }
                    }
                }
                .padding(.bottom, 24)
            }
            .refreshable { await load(reset: true) }
        }
    }

    private var stories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(storyDays.enumerated()), id: \.offset) { _, day in
                    if let first = day.items.first(where: { $0.isImage }) {
                        Button {
                            open(first)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                RemoteImage(path: first.thumb ?? "/core/thumb.php?id=\(first.id)", size: 400)
                                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                                Text(day.label)
                                    .font(F.body(15, .bold))
                                    .foregroundStyle(.white)
                                    .padding(.leading, 10)
                                    .padding(.bottom, 9)
                                    .shadow(color: C.bar, radius: 3, y: 1)
                            }
                            .frame(width: 116, height: 148)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: 0xA5E86F), lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
        }
    }

    private func grid(_ items: [FileItem]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 5), spacing: 1) {
            ForEach(items) { item in
                cell(item)
            }
        }
    }

    private func cell(_ item: FileItem) -> some View {
        Button {
            if selecting {
                if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
            } else {
                open(item)
            }
        } label: {
            ZStack {
                if let thumb = item.thumb {
                    RemoteImage(path: thumb, size: 200)
                } else {
                    C.card
                    Icon(KindColor.icon(item.kind), size: 26, color: KindColor.color(item.kind))
                }
                if item.isVideo {
                    VStack {
                        Spacer()
                        HStack {
                            ZStack {
                                Circle().fill(.black.opacity(0.45))
                                Icon("ic_play", size: 12, color: .white)
                                    .offset(x: 1)
                            }
                            .frame(width: 22, height: 22)
                            Spacer()
                        }
                    }
                    .padding(5)
                }
                if selecting {
                    VStack {
                        HStack {
                            Spacer()
                            ZStack {
                                Circle()
                                    .fill(selection.contains(item.id) ? C.acc : .black.opacity(0.25))
                                Circle()
                                    .stroke(.white, lineWidth: 2)
                            }
                            .frame(width: 22, height: 22)
                        }
                        Spacer()
                    }
                    .padding(5)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipped()
            .opacity(selecting && selection.contains(item.id) ? 0.7 : 1)
        }
        .buttonStyle(.plain)
        .onAppear {
            if item.id == items.last?.id { loadMore() }
        }
    }

    private func open(_ item: FileItem) {
        let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
        preview = PreviewTarget(items: items, index: index)
    }

    private func filterMenu() {
        let options: [(String, String?)] = [("Все", nil), ("Фото", "img"), ("Видео", "vid")]
        actions.menu(MenuSpec(items: options.map { title, value in
            MenuSheet.Item(icon: filter == value ? "ic_chevr" : "ic_filter", title: title) {
                filter = value
                Task { await load(reset: true) }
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
                await load(reset: true)
            } catch { app.report(error) }
        }
    }

    private func load(reset: Bool) async {
        guard !loading else { return }
        loading = true
        do {
            let response = try await app.api.library(kind: effectiveKind, offset: reset ? 0 : items.count, limit: 1500)
            if reset { items = response.items } else { items.append(contentsOf: response.items) }
            hasMore = response.hasMore
        } catch {
            app.report(error)
        }
        loading = false
    }

    private func loadMore() {
        guard hasMore, !loading else { return }
        Task { await load(reset: false) }
    }
}
