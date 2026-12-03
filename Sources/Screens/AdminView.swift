import SwiftUI

/// Админ-раздел: статистика облака и список пользователей (admin_stats / admin_users).
struct AdminView: View {
    let onClose: () -> Void
    @EnvironmentObject private var app: AppModel

    @State private var stats: AdminStats?
    @State private var users: [AdminUser] = []
    @State private var loading = false

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Админ") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    Color.clear.frame(width: 34, height: 34)
                }

                if loading && stats == nil {
                    Spacer()
                    ProgressView().tint(C.acc)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            if let stats {
                                SectionTitle(text: "Облако", small: true)
                                statGrid(stats)
                                diskCard(stats)
                            }

                            SectionTitle(text: "Пользователи", small: true)
                            ForEach(users) { user in
                                userRow(user)
                            }
                        }
                        .padding(.bottom, 24)
                    }
                    .refreshable { await load() }
                }
            }
        }
        .task { await load() }
    }

    private func statGrid(_ stats: AdminStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            statTile("Файлов", "\(stats.files)")
            statTile("Папок", "\(stats.folders)")
            statTile("В корзине", "\(stats.trash)")
            statTile("Пользователей", "\(stats.usersActive) / \(stats.users)")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(F.head(24))
                .foregroundStyle(C.tx)
            Text(title)
                .font(F.body(13))
                .foregroundStyle(C.tx2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func diskCard(_ stats: AdminStats) -> some View {
        let used = max(0, stats.diskTotal - stats.diskFree)
        let ratio = stats.diskTotal > 0 ? Double(used) / Double(stats.diskTotal) : 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("Диск: \(Format.bytes(used)) из \(Format.bytes(stats.diskTotal))")
                .font(F.body(15, .medium))
                .foregroundStyle(C.tx)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0x284F82))
                    Capsule().fill(ratio > 0.9 ? C.red : C.acc)
                        .frame(width: max(0, min(1, ratio)) * geo.size.width)
                }
            }
            .frame(height: 8)
            Text("Файлы занимают \(Format.bytes(stats.totalBytes))")
                .font(F.body(12))
                .foregroundStyle(C.tx2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func userRow(_ user: AdminUser) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(C.card)
                Text(String(user.username.prefix(1)).uppercased())
                    .font(F.body(16, .bold))
                    .foregroundStyle(C.acc)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(user.displayName?.isEmpty == false ? user.displayName! : user.username)
                        .font(F.body(16))
                        .foregroundStyle(C.tx)
                        .lineLimit(1)
                    if user.role == "admin" {
                        Text("админ")
                            .font(F.body(11, .medium))
                            .foregroundStyle(C.bar)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(C.yel)
                            .clipShape(Capsule())
                    }
                }
                Text("\(user.username) · \(user.usedH ?? Format.bytes(user.usedBytes ?? 0))")
                    .font(F.body(12))
                    .foregroundStyle(C.tx2)
                    .lineLimit(1)
            }

            Spacer()

            if user.isActive == false {
                Text("выкл")
                    .font(F.body(12))
                    .foregroundStyle(C.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(C.rowLine).frame(height: 1).padding(.leading, 70)
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            stats = try await app.api.adminStats()
            users = try await app.api.adminUsers().users
        } catch { app.report(error) }
        loading = false
    }
}
