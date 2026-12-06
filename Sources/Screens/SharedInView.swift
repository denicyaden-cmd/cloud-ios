import SwiftUI

/// «Доступные мне»: файлы и папки, которые открыли другие пользователи облака.
struct SharedInView: View {
    let onClose: () -> Void
    let actions: RootActions

    @EnvironmentObject private var app: AppModel
    @State private var items: [FileItem] = []
    @State private var stack: [FolderRef] = []
    @State private var access: AccessInfo?
    @State private var loading = false
    @State private var preview: PreviewTarget?
    @State private var properties: FileItem?

    private var title: String { stack.last?.name ?? "Доступные мне" }
    private var folderId: Int { stack.last?.id ?? 0 }
    private var readOnly: Bool { access?.isShared == true && access?.writable != true }

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: title) {
                    PillButton(icon: "ic_back", square: true) { back() }
                } right: {
                    if readOnly {
                        Text("только чтение")
                            .font(F.body(12))
                            .foregroundStyle(C.tx2)
                    } else {
                        Color.clear.frame(width: 34, height: 34)
                    }
                }

                if loading && items.isEmpty {
                    Spacer(); ProgressView().tint(C.acc); Spacer()
                } else if items.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        Icon("ic_users", size: 46, color: C.tx2.opacity(0.7))
                        Text(stack.isEmpty ? "Пока никто не открывал вам доступ" : "Здесь пока пусто")
                            .font(F.body(16))
                            .foregroundStyle(C.tx2)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 30)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                Button { tap(item) } label: {
                                    VStack(alignment: .leading, spacing: 0) {
                                        FileRow(item: item, showInfo: !stack.isEmpty) {
                                            openProperties(item)
                                        }
                                        if stack.isEmpty, let owner = item.ownerName ?? item.owner {
                                            Text("от \(owner) · \(item.canWrite == true ? "запись" : "только чтение")")
                                                .font(F.body(12))
                                                .foregroundStyle(C.tx2)
                                                .padding(.leading, 58)
                                                .padding(.bottom, 8)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 24)
                    }
                    .refreshable { await load() }
                }
            }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .cloudFilesChanged)) { _ in
            Task { await load() }
        }
        .fullScreenCover(item: $preview) { target in
            PreviewView(items: target.items, index: target.index, actions: actions) { preview = nil }
        }
        .fullScreenCover(item: $properties) { item in
            PropertiesView(item: item, actions: actions, onClose: { properties = nil }) {
                Task { await load() }
            }
        }
    }

    private func back() {
        if stack.isEmpty {
            onClose()
        } else {
            stack.removeLast()
            items = []
            Task { await load() }
        }
    }

    private func tap(_ item: FileItem) {
        if item.isDir {
            stack.append(FolderRef(id: item.id, name: item.name))
            items = []
            Task { await load() }
        } else {
            let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
            preview = PreviewTarget(items: items, index: index)
        }
    }

    private func openProperties(_ item: FileItem) {
        var copy = item
        if access?.isShared == true {
            copy.sharedWithMe = true
            copy.canWrite = access?.canWrite
            copy.ownerName = copy.ownerName ?? access?.ownerName
            copy.owner = copy.owner ?? access?.owner
        }
        properties = copy
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            if stack.isEmpty {
                items = try await app.api.sharedIn().items
                access = nil
            } else {
                let response = try await app.api.list(folderId: folderId)
                items = response.items
                access = response.access
            }
        } catch {
            app.report(error)
        }
        loading = false
    }
}
