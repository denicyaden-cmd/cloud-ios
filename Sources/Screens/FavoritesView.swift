import SwiftUI

/// Избранное: список файлов, отмеченных сердцем (API favorites / fav_set).
struct FavoritesView: View {
    let onClose: () -> Void
    let actions: RootActions

    @EnvironmentObject private var app: AppModel
    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var preview: PreviewTarget?

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Избранное") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    Color.clear.frame(width: 34, height: 34)
                }

                if loading && items.isEmpty {
                    Spacer()
                    ProgressView().tint(C.acc)
                    Spacer()
                } else if items.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "heart")
                            .font(.system(size: 46))
                            .foregroundStyle(C.tx2.opacity(0.7))
                        Text("Пока ничего нет.\nОтмечайте файлы сердцем в свойствах.")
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
                                HStack(spacing: 0) {
                                    Button { open(item) } label: {
                                        FileRow(item: item, showInfo: false)
                                    }
                                    .buttonStyle(.plain)

                                    Button { unfav(item) } label: {
                                        Image(systemName: "heart.fill")
                                            .font(.system(size: 19))
                                            .foregroundStyle(C.red)
                                            .frame(width: 46, height: 46)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.bottom, 20)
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
            PreviewView(items: target.items, index: target.index, actions: actions) {
                preview = nil
            }
        }
    }

    private func open(_ item: FileItem) {
        let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
        preview = PreviewTarget(items: items, index: index)
    }

    private func unfav(_ item: FileItem) {
        Task {
            do {
                try await app.api.favSet(ids: [item.id], on: false)
                items.removeAll { $0.id == item.id }
                app.showToast("Убрано из избранного")
            } catch { app.report(error) }
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            items = try await app.api.favorites().items
        } catch { app.report(error) }
        loading = false
    }
}
