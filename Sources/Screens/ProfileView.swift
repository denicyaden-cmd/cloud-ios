import SwiftUI

struct ProfileView: View {
    let onClose: () -> Void
    let actions: RootActions

    @EnvironmentObject private var app: AppModel
    @State private var profile: ProfileResponse?
    @State private var quota: QuotaResponse?
    @State private var showTrash = false
    @State private var showSettings = false
    @State private var showFavorites = false
    @State private var showShares = false
    @State private var showSharedIn = false
    @State private var showDups = false
    @State private var showSessions = false
    @State private var showEdit = false
    @State private var showPassword = false
    @State private var showAdmin = false

    private var used: Int { profile?.used ?? quota?.used ?? app.quota?.used ?? 0 }
    private var total: Int { profile?.quota ?? quota?.quota ?? app.quota?.quota ?? 0 }
    private var unlimited: Bool { profile?.unlimited ?? quota?.unlimited ?? app.quota?.unlimited ?? false }

    var body: some View {
        OverlaySheet(full: true, onClose: onClose) {
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Button(action: onClose) {
                            Icon("ic_close", size: 18, color: C.tx)
                                .frame(width: 34, height: 34)
                                .background(C.card)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 2)

                    profileHeader
                    quotaCard
                    if let profile, !profile.storage.isEmpty {
                        storageCard(profile.storage)
                    }

                    SectionTitle(text: "Мои файлы", small: true)
                    MenuRow(icon: "ic_link", title: "Избранное", subtitle: "Файлы с сердцем") { showFavorites = true }
                    MenuRow(icon: "ic_users", title: "Доступные мне", subtitle: "Открыто другими пользователями") { showSharedIn = true }
                    MenuRow(icon: "ic_link", title: "Публичные ссылки", subtitle: "Доступ по ссылке") { showShares = true }
                    MenuRow(icon: "ic_copy", title: "Дубликаты", subtitle: "Одинаковые файлы") { showDups = true }
                    MenuRow(icon: "ic_trash", title: "Корзина") { showTrash = true }

                    SectionTitle(text: "Аккаунт", small: true)
                    MenuRow(icon: "ic_user", title: "Профиль", subtitle: profile?.user.email) { showEdit = true }
                    MenuRow(icon: "ic_lock", title: "Сменить пароль") { showPassword = true }
                    MenuRow(icon: "ic_dev", title: "Устройства", subtitle: sessionSubtitle) { showSessions = true }
                    if app.user?.isAdmin == true {
                        MenuRow(icon: "ic_users", title: "Админ", subtitle: "Пользователи и диск") { showAdmin = true }
                    }

                    SectionTitle(text: "Приложение", small: true)
                    MenuRow(icon: "ic_gear", title: "Настройки") { showSettings = true }

                    Button {
                        Task {
                            await app.logout()
                            onClose()
                        }
                    } label: {
                        Text("Выйти")
                            .font(F.body(17))
                            .foregroundStyle(C.tx)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(C.card2)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 20)

                    Text("© ChDV")
                        .font(F.body(11))
                        .foregroundStyle(C.tx2.opacity(0.6))
                        .padding(.vertical, 18)
                }
            }
            .padding(.bottom, 20)
        }
        .task { await load() }
        .overlay {
            if showTrash { TrashView(onClose: { showTrash = false }) }
        }
        .overlay {
            if showSettings { SettingsView(onClose: { showSettings = false }) }
        }
        .overlay {
            if showFavorites { FavoritesView(onClose: { showFavorites = false }, actions: actions) }
        }
        .overlay {
            if showShares { SharesView(onClose: { showShares = false }, actions: actions) }
        }
        .overlay {
            if showSharedIn { SharedInView(onClose: { showSharedIn = false }, actions: actions) }
        }
        .overlay {
            if showDups { DuplicatesView(onClose: { showDups = false }, actions: actions) }
        }
        .overlay {
            if showSessions { SessionsView(onClose: { showSessions = false }) }
        }
        .overlay {
            if showEdit { ProfileEditView(onClose: { showEdit = false }) }
        }
        .overlay {
            if showPassword { PasswordView(onClose: { showPassword = false }) }
        }
        .overlay {
            if showAdmin { AdminView(onClose: { showAdmin = false }) }
        }
    }

    private var sessionSubtitle: String? {
        guard let sessions = profile?.sessions else { return nil }
        return sessions.count > 1 ? "Сеансов: \(sessions.count)" : nil
    }

    private var profileHeader: some View {
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x3B82F6), Color(hex: 0x8B5CF6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(app.user?.initials ?? "?")
                    .font(F.body(28, .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(C.acc, lineWidth: 3))
            .padding(.bottom, 12)

            Text(app.user?.displayName ?? "Облако")
                .font(F.body(23, .semibold))
                .foregroundStyle(C.tx)

            Text(app.user?.email?.isEmpty == false ? app.user!.email! : (app.user?.username ?? ""))
                .font(F.body(15))
                .foregroundStyle(C.tx2)
                .padding(.top, 6)
        }
        .padding(.top, 6)
        .padding(.horizontal, 16)
    }

    private var quotaCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Занято \(Format.bytesComma(used)) из \(Format.bytesComma(total))")
                .font(F.body(16, .semibold))
                .foregroundStyle(C.tx)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0x284F82))
                    Capsule()
                        .fill(C.acc)
                        .frame(width: total > 0 ? max(0, min(1, Double(used) / Double(total))) * geo.size.width : 0)
                }
            }
            .frame(height: 10)
            .padding(.top, 16)
            .padding(.bottom, 12)

            HStack(spacing: 8) {
                Circle().fill(C.acc).frame(width: 12, height: 12)
                Text(unlimited ? "Все диски · без лимита" : "Мои файлы \(Format.bytesComma(used))")
                    .font(F.body(14))
                    .foregroundStyle(Color(hex: 0xC5CED9))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private func storageCard(_ rows: [StorageRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows.filter { $0.count > 0 }) { row in
                HStack(spacing: 10) {
                    Text(row.label)
                        .font(F.body(15))
                        .foregroundStyle(C.tx)
                    Spacer()
                    Text("\(row.count)")
                        .font(F.mono(12))
                        .foregroundStyle(C.tx2)
                    Text(row.sizeH ?? Format.bytes(row.bytes))
                        .font(F.body(13, .medium))
                        .foregroundStyle(C.tx2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(C.rowLine).frame(height: 1)
                }
            }
        }
        .background(C.card.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private func load() async {
        quota = try? await app.api.quota()
        app.quota = quota
        profile = try? await app.api.profileGet()
    }
}

struct SettingsView: View {
    let onClose: () -> Void
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var photoSync = PhotoSync.shared
    @State private var uploadPending = 0

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Настройки") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    Color.clear.frame(width: 34, height: 34)
                }

                ScrollView {
                    VStack(spacing: 0) {
                        SectionTitle(text: "Безопасность", small: true)
                        Toggle(isOn: Binding(
                            get: { app.faceIDEnabled },
                            set: { app.setFaceID($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Вход по Face ID")
                                    .font(F.body(16))
                                    .foregroundStyle(C.tx)
                                Text("Запрашивать Face ID при запуске приложения")
                                    .font(F.body(12))
                                    .foregroundStyle(C.tx2)
                            }
                        }
                        .tint(C.acc)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(C.card2).frame(height: 1)
                        }

                        SectionTitle(text: "Автозагрузка", small: true)
                        Toggle(isOn: Binding(
                            get: { photoSync.enabled },
                            set: { on in
                                photoSync.enabled = on
                                if on { Task { await photoSync.syncNow() } }
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Синхронизация галереи")
                                    .font(F.body(16))
                                    .foregroundStyle(C.tx)
                                Text("Новые фото и видео уходят в облако")
                                    .font(F.body(12))
                                    .foregroundStyle(C.tx2)
                            }
                        }
                        .tint(C.acc)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(C.card2).frame(height: 1)
                        }

                        Toggle(isOn: Binding(
                            get: { photoSync.wifiOnly },
                            set: { photoSync.wifiOnly = $0 }
                        )) {
                            Text("Загружать только по Wi-Fi")
                                .font(F.body(16))
                                .foregroundStyle(C.tx)
                        }
                        .tint(C.acc)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(C.card2).frame(height: 1)
                        }

                        MenuRow(icon: "ic_cloud", title: "Состояние", subtitle: photoSync.status, trailing: nil) {}
                        MenuRow(icon: "ic_down", title: "В очереди", trailing: "\(uploadPending)") {}

                        Button {
                            Task { await photoSync.syncNow() }
                        } label: {
                            Text("Синхронизировать сейчас")
                                .font(F.body(16, .semibold))
                                .foregroundStyle(C.bar)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(C.acc)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)

                        SectionTitle(text: "Приложение", small: true)
                        MenuRow(icon: "ic_cloud", title: "Сервер", trailing: "cloud.cherfam.ru") {}
                        MenuRow(icon: "ic_dev", title: "Версия", trailing: appVersion) {}

                        Text("ChDV · личное облако · © ChDV")
                            .font(F.body(12))
                            .foregroundStyle(C.tx2.opacity(0.7))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 24)
                    }
                    .padding(.bottom, 30)
                }
            }
        }
        .onAppear { uploadPending = UploadCenter.shared.pending }
        .onReceive(NotificationCenter.default.publisher(for: .uploadQueueChanged)) { _ in
            uploadPending = UploadCenter.shared.pending
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.1"
        let build = info?["CFBundleVersion"] as? String ?? "2"
        return "\(version) (\(build))"
    }
}
