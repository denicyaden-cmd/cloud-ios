import SwiftUI

/// Устройства (сессии): список входов, завершение остальных (profile_get / sessions_revoke_others).
struct SessionsView: View {
    let onClose: () -> Void
    @EnvironmentObject private var app: AppModel

    @State private var sessions: [SessionInfo] = []
    @State private var loading = false
    @State private var confirmRevokeOthers = false

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Устройства") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    if sessions.count > 1 {
                        PillButton("Выйти везде") { confirmRevokeOthers = true }
                    } else {
                        Color.clear.frame(width: 34, height: 34)
                    }
                }

                if loading && sessions.isEmpty {
                    Spacer()
                    ProgressView().tint(C.acc)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(sessions) { session in
                                sessionRow(session)
                            }
                        }
                        .padding(.bottom, 24)
                    }
                    .refreshable { await load() }
                }
            }
        }
        .task { await load() }
        .alert("Завершить остальные сеансы?", isPresented: $confirmRevokeOthers) {
            Button("Завершить", role: .destructive) { revokeOthers() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("На других устройствах потребуется войти заново.")
        }
    }

    private func sessionRow(_ session: SessionInfo) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(C.card)
                Icon(session.current == true ? "ic_shield" : "ic_dev", size: 24, color: session.current == true ? C.acc : C.info)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(deviceName(session.ua))
                        .font(F.body(16))
                        .foregroundStyle(C.tx)
                    if session.current == true {
                        Text("это устройство")
                            .font(F.body(11, .medium))
                            .foregroundStyle(C.bar)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(C.acc)
                            .clipShape(Capsule())
                    }
                }
                Text("\(session.ip ?? "—") · \(Format.dateTimeText(session.lastSeen))")
                    .font(F.body(12))
                    .foregroundStyle(C.tx2)
                    .lineLimit(1)
            }

            Spacer()

            if session.current != true {
                Button {
                    revoke(session)
                } label: {
                    Text("Выйти")
                        .font(F.body(13, .medium))
                        .foregroundStyle(C.red)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(C.card)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) {
            Rectangle().fill(C.rowLine).frame(height: 1).padding(.leading, 74)
        }
    }

    private func deviceName(_ ua: String?) -> String {
        guard let ua, !ua.isEmpty else { return "Неизвестное устройство" }
        if ua.contains("iPhone") { return "iPhone" }
        if ua.contains("iPad") { return "iPad" }
        if ua.contains("Macintosh") { return "Mac" }
        if ua.contains("Android") { return "Android" }
        if ua.contains("Windows") { return "Windows" }
        if ua.contains("Linux") { return "Linux" }
        return "Устройство"
    }

    private func revoke(_ session: SessionInfo) {
        Task {
            do {
                try await app.api.sessionRevoke(id: session.id)
                app.showToast("Сеанс завершён")
                await load()
            } catch { app.report(error) }
        }
    }

    private func revokeOthers() {
        Task {
            do {
                let result = try await app.api.sessionsRevokeOthers()
                app.showToast("Завершено сеансов: \(result.revoked ?? 0)")
                await load()
            } catch { app.report(error) }
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            sessions = try await app.api.profileGet().sessions
        } catch { app.report(error) }
        loading = false
    }
}
