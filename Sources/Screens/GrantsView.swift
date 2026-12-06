import SwiftUI

/// Управление доступом к своему файлу/папке: кому открыть, разрешить ли запись.
struct GrantsView: View {
    let item: FileItem
    let onClose: () -> Void

    @EnvironmentObject private var app: AppModel
    @State private var users: [UserLite] = []
    @State private var grants: [Int: Grant] = [:]
    @State private var loading = false
    @State private var busy = false

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Доступ") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    Color.clear.frame(width: 34, height: 34)
                }

                if loading && users.isEmpty {
                    Spacer(); ProgressView().tint(C.acc); Spacer()
                } else if users.isEmpty {
                    Spacer()
                    Text("Других пользователей нет")
                        .font(F.body(16))
                        .foregroundStyle(C.tx2)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("«\(item.name)»\(item.isDir ? " и всё внутри" : "")")
                                .font(F.body(13))
                                .foregroundStyle(C.tx2)
                                .padding(.horizontal, 18)
                                .padding(.top, 14)
                                .padding(.bottom, 6)

                            ForEach(users) { user in
                                VStack(spacing: 0) {
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(user.name)
                                                .font(F.body(16))
                                                .foregroundStyle(C.tx)
                                            Text("@\(user.username)")
                                                .font(F.body(12))
                                                .foregroundStyle(C.tx2)
                                        }
                                        Spacer()
                                        Toggle("", isOn: accessBinding(user))
                                            .labelsHidden()
                                            .tint(C.acc)
                                            .disabled(busy)
                                    }
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 10)

                                    if grants[user.id] != nil {
                                        HStack(spacing: 12) {
                                            Text("Разрешить запись")
                                                .font(F.body(14))
                                                .foregroundStyle(C.tx2)
                                            Spacer()
                                            Toggle("", isOn: writeBinding(user))
                                                .labelsHidden()
                                                .tint(C.acc)
                                                .disabled(busy)
                                        }
                                        .padding(.leading, 30)
                                        .padding(.trailing, 18)
                                        .padding(.bottom, 10)
                                    }
                                }
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(C.rowLine).frame(height: 1)
                                }
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .task { await load() }
    }

    private func accessBinding(_ user: UserLite) -> Binding<Bool> {
        Binding(
            get: { grants[user.id] != nil },
            set: { on in setGrant(user, on: on, canWrite: on ? (grants[user.id]?.canWrite ?? false) : false) }
        )
    }

    private func writeBinding(_ user: UserLite) -> Binding<Bool> {
        Binding(
            get: { grants[user.id]?.canWrite ?? false },
            set: { canWrite in setGrant(user, on: true, canWrite: canWrite) }
        )
    }

    private func setGrant(_ user: UserLite, on: Bool, canWrite: Bool) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                try await app.api.shareUserSet(id: item.id, userId: user.id, on: on, canWrite: canWrite)
                if on {
                    grants[user.id] = Grant(userId: user.id, username: user.username, name: user.name, canWrite: canWrite, createdAt: nil)
                } else {
                    grants[user.id] = nil
                }
            } catch {
                app.report(error)
                await load()
            }
            busy = false
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        do {
            users = try await app.api.usersList().users
            let list = try await app.api.shareUsers(id: item.id).grants
            var map: [Int: Grant] = [:]
            for grant in list { map[grant.userId] = grant }
            grants = map
        } catch {
            app.report(error)
        }
        loading = false
    }
}
