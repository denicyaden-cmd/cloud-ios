import SwiftUI

struct ProfileView: View {
    let onClose: () -> Void
    let actions: RootActions

    @EnvironmentObject private var app: AppModel
    @State private var quota: QuotaResponse?
    @State private var showTrash = false
    @State private var showSettings = false

    private var used: Int { quota?.used ?? app.quota?.used ?? 0 }
    private var total: Int { quota?.quota ?? app.quota?.quota ?? 0 }
    private var unlimited: Bool { quota?.unlimited ?? app.quota?.unlimited ?? false }

    var body: some View {
        OverlaySheet(full: true, onClose: onClose) {
            ScrollView {
                VStack(spacing: 0) {
                    profileHeader
                    quotaCard
                    autoloadRow

                    SectionTitle(text: "Облако", small: true)
                    MenuRow(icon: "ic_trash", title: "Корзина") { showTrash = true }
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
        .task {
            quota = try? await app.api.quota()
            app.quota = quota
        }
        .overlay {
            if showTrash {
                TrashView(onClose: { showTrash = false })
            }
        }
        .overlay {
            if showSettings {
                SettingsView(onClose: { showSettings = false })
            }
        }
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
            Text("Занято \(Format.bytesComma(used)) из \(unlimited ? "∞" : Format.bytesComma(total))")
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

    private var autoloadRow: some View {
        Button {
            onClose()
            actions.goTab(.gallery)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x1E2A44))
                    Icon("ic_cloud", size: 26, color: C.acc)
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Автозагрузка в Облако")
                        .font(F.body(16))
                        .foregroundStyle(C.tx)
                    Text("Загружайте фото кнопкой «+»")
                        .font(F.body(13))
                        .foregroundStyle(C.tx2)
                }
                Spacer()
            }
            .padding(12)
            .background(C.card)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .buttonStyle(.plain)
    }
}

struct SettingsView: View {
    let onClose: () -> Void
    @EnvironmentObject private var app: AppModel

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
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
