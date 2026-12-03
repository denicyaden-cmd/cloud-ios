import SwiftUI

struct AlbumRoute: Identifiable, Equatable {
    let id = UUID()
    let kind: String
    let title: String
}

struct AlbumsView: View {
    @Binding var hideTabs: Bool
    let actions: RootActions
    let onOpenDocs: () -> Void

    @EnvironmentObject private var app: AppModel
    @State private var counts: CountsResponse?
    @State private var album: AlbumRoute?
    @State private var loading = false

    var body: some View {
        Group {
            if let album {
                GalleryView(kind: album.kind, title: album.title, onBack: { self.album = nil }, actions: actions)
            } else {
                VStack(spacing: 0) {
                    TopBar(title: "Альбомы") {
                        AvatarButton(user: app.user) { actions.profile() }
                    } right: {
                        PillButton(icon: "ic_plus", square: true) { actions.addMenu(0) }
                    }
                    ScrollView {
                        SectionTitle(text: "Подборки")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            tile("Видео", count: counts?.counts["vid"], cover: counts?.covers["vid"], icon: "ic_k_vid") {
                                album = AlbumRoute(kind: "vid", title: "Видео")
                            }
                            tile("Фото", count: counts?.counts["img"], cover: counts?.covers["img"], icon: "ic_gallery") {
                                album = AlbumRoute(kind: "img", title: "Фото")
                            }
                            tile("Скриншоты", count: counts?.counts["shot"], cover: counts?.covers["shot"], icon: "ic_gallery") {
                                album = AlbumRoute(kind: "shot", title: "Скриншоты")
                            }
                            tile("Документы", count: counts?.counts["docs"], cover: counts?.covers["docs"], icon: "ic_docs") {
                                onOpenDocs()
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                    .refreshable { await load() }
                }
            }
        }
        .background(C.bg)
        .task { await load() }
        .onChange(of: album?.id) { _, _ in hideTabs = album != nil }
        .onAppear { hideTabs = album != nil }
        .onReceive(NotificationCenter.default.publisher(for: .cloudFilesChanged)) { _ in
            Task { await load() }
        }
    }

    private func tile(_ title: String, count: Int?, cover: String?, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                if let cover {
                    RemoteImage(path: cover, size: 400)
                } else {
                    Color(hex: 0x102746)
                    Icon(icon, size: 56, color: Color(hex: 0x284F82))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                Text(title)
                    .font(F.body(19, .semibold))
                    .foregroundStyle(.white)
                    .padding(.leading, 14)
                    .padding(.bottom, 12)
                if let count {
                    Text("\(count)")
                        .font(F.body(13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.6))
                        .clipShape(Capsule())
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        counts = try? await app.api.libraryCounts()
        loading = false
    }
}
