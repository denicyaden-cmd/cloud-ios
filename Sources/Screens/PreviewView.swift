import SwiftUI
import AVKit

private struct ShareTarget: Identifiable {
    let id = UUID()
    let url: URL
}

private struct QuickLookTarget: Identifiable {
    let id = UUID()
    let url: URL
}

struct PreviewView: View {
    let items: [FileItem]
    let actions: RootActions
    let onClose: () -> Void

    @EnvironmentObject private var app: AppModel
    @State private var index: Int
    @State private var transfer: TransferMode?
    @State private var showRename = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @State private var shareTarget: ShareTarget?
    @State private var quickLookTarget: QuickLookTarget?
    @State private var properties: FileItem?
    @State private var downloading = false
    @State private var showMore = false

    init(items: [FileItem], index: Int, actions: RootActions, onClose: @escaping () -> Void) {
        self.items = items
        _index = State(initialValue: max(0, min(index, items.count - 1)))
        self.actions = actions
        self.onClose = onClose
    }

    private var item: FileItem? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    private var title: String {
        guard let item else { return "" }
        if item.isImage || item.isVideo {
            return Format.dayLabel(item.modifiedAt ?? item.createdAt)
        }
        return item.name
    }

    var body: some View {
        ZStack {
            Color(hex: 0x050E1C).ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                stage
                bottomBar
            }
        }
        .preferredColorScheme(.dark)
        .overlay {
            if showMore {
                MenuSheet(items: [
                    MenuSheet.Item(icon: "ic_down", title: "Скачать") {
                        if let item { download(item, share: true) }
                    },
                    MenuSheet.Item(icon: "ic_info", title: "Свойства") {
                        if let item { properties = item }
                    },
                ]) { showMore = false }
            }
        }
        .overlay {
            if let transfer, let item {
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
                                NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
                                if mode == .move { onClose() }
                            } catch { app.report(error) }
                        }
                    }
                )
            }
        }
        .sheet(item: $shareTarget) { target in
            ShareSheet(items: [target.url])
        }
        .fullScreenCover(item: $quickLookTarget) { target in
            QuickLookView(url: target.url)
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $properties) { item in
            PropertiesView(item: item, actions: actions, onClose: { properties = nil }) {
                NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
            }
        }
        .alert("Переименовать", isPresented: $showRename) {
            TextField("Новое имя", text: $renameText)
            Button("Сохранить") {
                guard let item else { return }
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, name != item.name else { return }
                Task {
                    do {
                        try await app.api.rename(id: item.id, name: name)
                        app.showToast("Переименовано")
                        NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
                        onClose()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Удалить?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) {
                guard let item else { return }
                Task {
                    do {
                        try await app.api.delete(ids: [item.id])
                        app.showToast("Удалено")
                        NotificationCenter.default.post(name: .cloudFilesChanged, object: nil)
                        onClose()
                    } catch { app.report(error) }
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Файл переместится в корзину.")
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button(action: onClose) {
                Icon("ic_close", size: 19, color: .white)
                    .frame(width: 34, height: 34)
                    .background(Color(hex: 0x464646).opacity(0.8))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Text(title)
                .font(F.body(17, .semibold))
                .foregroundStyle(C.tx)
                .lineLimit(1)
                .frame(maxWidth: .infinity)

            Button {
                if let item { properties = item }
            } label: {
                Icon("ic_info", size: 19, color: .white)
                    .frame(width: 34, height: 34)
                    .background(Color(hex: 0x464646).opacity(0.8))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var stage: some View {
        if let item {
            if item.isImage {
                imagePager
            } else if item.isVideo {
                videoStage(item)
            } else {
                genericStage(item)
            }
        } else {
            Spacer()
        }
    }

    private func inlineURL(_ id: Int) -> URL? {
        var comp = URLComponents(url: CloudAPI.base.appendingPathComponent("/core/download.php"), resolvingAgainstBaseURL: false)
        comp?.queryItems = [
            URLQueryItem(name: "id", value: "\(id)"),
            URLQueryItem(name: "inline", value: "1"),
        ]
        return comp?.url
    }

    private var imagePager: some View {
        TabView(selection: $index) {
            ForEach(Array(items.enumerated()), id: \.element.id) { offset, element in
                if let url = inlineURL(element.id) {
                    ZoomableImage(url: url)
                        .tag(offset)
                }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private func videoStage(_ item: FileItem) -> some View {
        Group {
            if let url = inlineURL(item.id) {
                CookieVideoPlayer(url: url, cookies: HTTPCookieStorage.shared.cookies(for: url) ?? [])
            }
        }
    }

    private func genericStage(_ item: FileItem) -> some View {
        VStack(spacing: 18) {
            Icon(KindColor.icon(item.kind), size: 96, color: KindColor.color(item.kind))
            Text(item.name)
                .font(F.body(20))
                .foregroundStyle(C.tx)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Text(Format.bytes(item.size))
                .font(F.body(15))
                .foregroundStyle(C.tx2)

            HStack(spacing: 12) {
                if canOpen(item) {
                    Button {
                        openQuickLook(item)
                    } label: {
                        Text("Открыть")
                            .font(F.body(19))
                            .foregroundStyle(C.bar)
                            .padding(.horizontal, 26)
                            .padding(.vertical, 14)
                            .background(C.acc)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    download(item, share: true)
                } label: {
                    HStack(spacing: 8) {
                        Icon("ic_down", size: 20, color: .white)
                        Text("Скачать")
                            .font(F.body(17))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .background(Color(hex: 0x1F4A82))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 6)

            if downloading {
                ProgressView().tint(C.acc)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var bottomBar: some View {
        HStack {
            Button { transfer = .move } label: {
                Icon("ic_move", size: 26, color: .white).frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                renameText = item?.name ?? ""
                showRename = true
            } label: {
                Icon("ic_pencil", size: 26, color: .white).frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            Spacer()
            Button { confirmDelete = true } label: {
                Icon("ic_trash", size: 26, color: .white).frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                showMore = true
            } label: {
                Icon("ic_more", size: 26, color: .white).frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    private func canOpen(_ item: FileItem) -> Bool {
        ["pdf", "txt", "doc", "xls", "ppt", "zip"].contains(item.kind)
    }

    private func openQuickLook(_ item: FileItem) {
        downloading = true
        Task {
            do {
                let url = try await app.api.download(id: item.id, name: item.name)
                quickLookTarget = QuickLookTarget(url: url)
            } catch { app.report(error) }
            downloading = false
        }
    }

    private func download(_ item: FileItem, share: Bool) {
        downloading = true
        Task {
            do {
                let url = try await app.api.download(id: item.id, name: item.name)
                if share {
                    shareTarget = ShareTarget(url: url)
                } else {
                    quickLookTarget = QuickLookTarget(url: url)
                }
            } catch { app.report(error) }
            downloading = false
        }
    }
}

struct ZoomableImage: View {
    let url: URL

    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(
                            MagnifyGesture()
                                .onChanged { value in
                                    scale = max(1, min(5, lastScale * value.magnification))
                                }
                                .onEnded { _ in
                                    lastScale = scale
                                    if scale <= 1.01 {
                                        offset = .zero
                                        lastOffset = .zero
                                    }
                                }
                        )
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    guard scale > 1.01 else { return }
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    guard scale > 1.01 else { return }
                                    lastOffset = offset
                                },
                            including: scale > 1.01 ? .all : .none
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if scale > 1.01 {
                                    scale = 1
                                    lastScale = 1
                                    offset = .zero
                                    lastOffset = .zero
                                } else {
                                    scale = 2.5
                                    lastScale = 2.5
                                }
                            }
                        }
                } else {
                    ProgressView().tint(C.acc)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .task(id: url) {
            image = await ThumbCache.shared.image(for: url)
        }
    }
}
