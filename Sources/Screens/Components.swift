import SwiftUI
import QuickLook
import AVKit
import CryptoKit

extension URL {
    static func cloud(_ path: String, size: Int? = nil) -> URL? {
        guard var comp = URLComponents(url: CloudAPI.base, resolvingAgainstBaseURL: false) else { return nil }
        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        comp.path = String(parts[0])
        if parts.count > 1 {
            comp.percentEncodedQuery = String(parts[1])
        }
        if let size {
            comp.queryItems = (comp.queryItems ?? []) + [URLQueryItem(name: "size", value: "\(size)")]
        }
        return comp.url
    }
}

/// Кэш миниатюр: NSCache + диск (Caches/thumbs) + URLSession с cookie входа.
final class ThumbCache {
    static let shared = ThumbCache()
    private let cache = NSCache<NSString, UIImage>()
    private let dir: URL

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        dir = base.appendingPathComponent("thumbs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cache.countLimit = 400
    }

    private func fileKey(_ url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func image(for url: URL) async -> UIImage? {
        let key = url.absoluteString as NSString
        if let cached = cache.object(forKey: key) { return cached }

        let file = dir.appendingPathComponent(fileKey(url))
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            cache.setObject(image, forKey: key)
            return image
        }

        guard let (data, response) = try? await URLSession.shared.data(from: url) else { return nil }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { return nil }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        try? data.write(to: file, options: .atomic)
        return image
    }

    func clear() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
}

struct RemoteImage: View {
    let path: String
    var size: Int = 200
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            C.card
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            }
        }
        .clipped()
        .task(id: path) {
            guard let url = URL.cloud(path, size: size) else { return }
            image = await ThumbCache.shared.image(for: url)
        }
    }
}

/// Верхняя панель: .top из m.css.
struct TopBar<Left: View, Right: View>: View {
    let title: String
    let left: Left
    let right: Right

    init(title: String, @ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) {
        self.title = title
        self.left = left()
        self.right = right()
    }

    var body: some View {
        HStack(spacing: 8) {
            left
                .frame(minWidth: 46, alignment: .leading)
            Text(title)
                .font(F.body(17, .semibold))
                .foregroundStyle(C.tx)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            right
                .frame(minWidth: 46, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .background(C.bar.ignoresSafeArea(edges: .top))
    }
}

/// Кнопка-«таблетка» из m.css (.pill).
struct PillButton: View {
    let title: String?
    let icon: String?
    var square = false
    var action: () -> Void

    init(_ title: String? = nil, icon: String? = nil, square: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.square = square
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Icon(icon, size: 19, color: C.tx) }
                if let title { Text(title).font(F.body(14, .medium)) }
            }
            .foregroundStyle(C.tx)
            .padding(.horizontal, square ? 0 : 13)
            .frame(width: square ? 34 : nil, height: 34)
            .frame(minWidth: square ? 34 : 46)
            .background(C.card)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct AvatarButton: View {
    let user: CloudUser?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x3B82F6), Color(hex: 0x8B5CF6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(user?.initials ?? "?")
                    .font(F.body(14, .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 34, height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.acc, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }
}

struct Grabber: View {
    var body: some View {
        Icon("ic_chevd", size: 40, color: Color(hex: 0xABB9CB))
            .frame(height: 26)
    }
}

/// Нижний лист поверх контента — .sheet / .sheet.full из m.css.
struct OverlaySheet<Content: View>: View {
    let full: Bool
    let onClose: () -> Void
    let content: Content

    init(full: Bool = false, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.full = full
        self.onClose = onClose
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            if full {
                VStack(spacing: 0) {
                    Grabber()
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(C.bg)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26))
            } else {
                content
                    .background(C.card)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .padding(.horizontal, 8)
                    .padding(.bottom, 68)
            }
        }
    }
}

/// Меню (.menu из m.css).
struct MenuSheet: View {
    struct Item: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        var danger = false
        var action: () -> Void
    }

    let items: [Item]
    let onClose: () -> Void

    init(items: [Item], onClose: @escaping () -> Void) {
        self.items = items
        self.onClose = onClose
    }

    var body: some View {
        OverlaySheet(onClose: onClose) {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    Button {
                        onClose()
                        item.action()
                    } label: {
                        HStack(spacing: 16) {
                            Icon(item.icon, size: 22, color: item.danger ? C.red : Color(hex: 0xC5CED9))
                            Text(item.title)
                                .font(F.body(16))
                                .foregroundStyle(item.danger ? C.red : C.tx)
                            Spacer()
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(C.menuLine).frame(height: 1)
                    }
                }
            }
            .background(C.menu)
        }
    }
}

struct ToastView: View {
    let text: String
    let progress: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .font(F.body(14))
                .foregroundStyle(C.tx)
            if let progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(hex: 0x284F82))
                        Capsule().fill(C.acc).frame(width: max(0, min(1, progress)) * geo.size.width)
                    }
                }
                .frame(height: 4)
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(C.toast)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct QuickLookView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

/// Видео с cookie-сессией (AVPlayer не берёт cookie из HTTPCookieStorage сам).
struct CookieVideoPlayer: UIViewControllerRepresentable {
    let url: URL
    let cookies: [HTTPCookie]

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        var options: [String: Any] = [:]
        if !cookies.isEmpty {
            options["AVURLAssetHTTPCookiesKey"] = cookies
        }
        let asset = AVURLAsset(url: url, options: options)
        controller.player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        controller.player?.play()
        controller.showsPlaybackControls = true
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
}

/// Строка меню/настройки (.item из m.css).
struct MenuRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Icon(icon, size: 30, color: Color(hex: 0x9FB3CC))
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(F.body(16)).foregroundStyle(C.tx)
                    if let subtitle {
                        Text(subtitle).font(F.body(12)).foregroundStyle(C.tx2)
                    }
                }
                Spacer()
                if let trailing {
                    Text(trailing).font(F.body(14)).foregroundStyle(C.tx2)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: 0x132F53)).frame(height: 1)
        }
    }
}

/// Полоса выбора (нижняя панель .bbar).
struct BottomActionBar: View {
    struct Action: Identifiable {
        let id = UUID()
        let icon: String
        var danger = false
        var enabled = true
        var action: () -> Void
    }

    let actions: [Action]

    var body: some View {
        HStack {
            ForEach(actions) { item in
                Button(action: item.action) {
                    Icon(item.icon, size: 25, color: item.danger ? C.acc : C.acc)
                        .frame(width: 48, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(!item.enabled)
                .opacity(item.enabled ? 1 : 0.35)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(C.bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(C.tabLine).frame(height: 1) }
    }
}

/// Заголовок раздела (.sec / .sec2).
struct SectionTitle: View {
    let text: String
    var small = false

    var body: some View {
        Text(text)
            .font(small ? F.body(14) : F.head(21))
            .foregroundStyle(small ? C.tx2 : C.tx)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, small ? 20 : 18)
            .padding(.bottom, small ? 6 : 10)
    }
}
