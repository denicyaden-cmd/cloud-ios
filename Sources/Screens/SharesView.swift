import SwiftUI

/// Публичные ссылки на файлы: список, копирование, отзыв (API shares / share_set).
struct SharesView: View {
    let onClose: () -> Void
    let actions: RootActions

    @EnvironmentObject private var app: AppModel
    @State private var items: [FileItem] = []
    @State private var loading = false
    @State private var selected: FileItem?
    @State private var confirmRevoke: FileItem?

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Ссылки") {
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
                        Icon("ic_link", size: 46, color: C.tx2.opacity(0.7))
                        Text("Публичных ссылок нет.\nСоздать можно в свойствах файла.")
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
                                Button { selected = item } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 14) {
                                            Icon(KindColor.icon(item.kind), size: 26, color: KindColor.color(item.kind))
                                            Text(item.name)
                                                .font(F.body(16))
                                                .foregroundStyle(C.tx)
                                                .lineLimit(1)
                                            Spacer()
                                            Icon("ic_chevr", size: 20, color: C.info)
                                        }
                                        if let url = item.shareUrl {
                                            Text(url.replacingOccurrences(of: "https://", with: ""))
                                                .font(F.mono(12))
                                                .foregroundStyle(C.acc)
                                                .lineLimit(1)
                                        }
                                        HStack(spacing: 10) {
                                            Text("Скачиваний: \(item.downloads ?? 0)")
                                            if let expires = item.expiresAt, !expires.isEmpty {
                                                Text("до \(Format.dateTimeText(expires))")
                                            }
                                            if (item.hasPw ?? 0) == 1 {
                                                Text("пароль")
                                            }
                                        }
                                        .font(F.body(12))
                                        .foregroundStyle(C.tx2)
                                    }
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(C.rowLine).frame(height: 1).padding(.leading, 58)
                                }
                            }
                        }
                        .padding(.bottom, 20)
                    }
                    .refreshable { await load() }
                }
            }

            if let item = selected {
                MenuSheet(items: [
                    MenuSheet.Item(icon: "ic_link", title: "Скопировать ссылку") {
                        if let url = item.shareUrl { UIPasteboard.general.string = url }
                        app.showToast("Ссылка скопирована")
                    },
                    MenuSheet.Item(icon: "ic_cloud", title: "Открыть в браузере") {
                        if let url = item.shareUrl.flatMap(URL.init(string:)) { UIApplication.shared.open(url) }
                    },
                    MenuSheet.Item(icon: "ic_trash", title: "Отозвать ссылку", danger: true) {
                        confirmRevoke = item
                    },
                ]) {
                    selected = nil
                }
            }
        }
        .task { await load() }
        .alert("Отозвать ссылку?", isPresented: Binding(
            get: { confirmRevoke != nil },
            set: { if !$0 { confirmRevoke = nil } }
        )) {
            Button("Отозвать", role: .destructive) { revoke() }
            Button("Отмена", role: .cancel) { confirmRevoke = nil }
        } message: {
            Text("Ссылка перестанет открываться у всех.")
        }
    }

    private func revoke() {
        guard let item = confirmRevoke else { return }
        confirmRevoke = nil
        Task {
            do {
                try await app.api.shareSet(id: item.id, on: false)
                app.showToast("Ссылка отозвана")
                await load()
            } catch { app.report(error) }
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            items = try await app.api.shares().items
        } catch { app.report(error) }
        loading = false
    }
}
