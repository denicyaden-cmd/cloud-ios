import SwiftUI

/// Имя и почта профиля (profile_get / profile_save).
struct ProfileEditView: View {
    let onClose: () -> Void
    @EnvironmentObject private var app: AppModel

    @State private var name = ""
    @State private var email = ""
    @State private var loaded = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Профиль") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    Color.clear.frame(width: 34, height: 34)
                }

                ScrollView {
                    VStack(spacing: 12) {
                        TextField("", text: $name, prompt: Text("Имя").foregroundColor(C.tx2))
                            .font(F.body(16))
                            .foregroundStyle(C.tx)
                            .textInputAutocapitalization(.words)
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(C.card)
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                        TextField("", text: $email, prompt: Text("Почта").foregroundColor(C.tx2))
                            .font(F.body(16))
                            .foregroundStyle(C.tx)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.emailAddress)
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(C.card)
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                        if let error {
                            Text(error)
                                .font(F.body(13))
                                .foregroundStyle(C.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }

                        Button {
                            save()
                        } label: {
                            HStack(spacing: 8) {
                                if busy { ProgressView().tint(C.bar) }
                                Text(busy ? "Сохраняю…" : "Сохранить")
                                    .font(F.body(17, .semibold))
                            }
                            .foregroundStyle(C.bar)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(C.acc)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .disabled(busy || !loaded)
                        .opacity(busy || !loaded ? 0.5 : 1)
                        .padding(.top, 8)

                        Text("Логин: \(app.user?.username ?? "—")")
                            .font(F.body(12))
                            .foregroundStyle(C.tx2)
                            .padding(.top, 10)
                    }
                    .padding(16)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            let profile = try await app.api.profileGet()
            name = profile.user.displayName ?? ""
            email = profile.user.email ?? ""
            loaded = true
        } catch { app.report(error) }
    }

    private func save() {
        error = nil
        busy = true
        Task {
            do {
                try await app.api.profileSave(
                    displayName: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                if var user = app.user {
                    user.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    user.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                    app.user = user
                }
                app.showToast("Профиль сохранён")
                onClose()
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
