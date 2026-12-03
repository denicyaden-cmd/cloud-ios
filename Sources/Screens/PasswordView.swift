import SwiftUI

/// Смена пароля (password_change). После успеха остальные сеансы завершаются сервером.
struct PasswordView: View {
    let onClose: () -> Void
    @EnvironmentObject private var app: AppModel

    @State private var old = ""
    @State private var new = ""
    @State private var confirm = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBar(title: "Сменить пароль") {
                    PillButton(icon: "ic_back", square: true, action: onClose)
                } right: {
                    Color.clear.frame(width: 34, height: 34)
                }

                ScrollView {
                    VStack(spacing: 12) {
                        field("Текущий пароль", text: $old)
                        field("Новый пароль", text: $new)
                        field("Повторите новый", text: $confirm)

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
                                Text(busy ? "Меняю…" : "Сменить пароль")
                                    .font(F.body(17, .semibold))
                            }
                            .foregroundStyle(C.bar)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(C.acc)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .disabled(busy || old.isEmpty || new.isEmpty || confirm.isEmpty)
                        .opacity(busy || old.isEmpty || new.isEmpty || confirm.isEmpty ? 0.5 : 1)
                        .padding(.top, 8)

                        Text("После смены пароля на других устройствах потребуется войти заново.")
                            .font(F.body(12))
                            .foregroundStyle(C.tx2)
                            .multilineTextAlignment(.center)
                            .padding(.top, 10)
                    }
                    .padding(16)
                }
            }
        }
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        SecureField("", text: text, prompt: Text(placeholder).foregroundColor(C.tx2))
            .font(F.body(16))
            .foregroundStyle(C.tx)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(C.card)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func save() {
        error = nil
        guard new == confirm else {
            error = "Новые пароли не совпадают"
            return
        }
        guard new.count >= 6 else {
            error = "Новый пароль слишком короткий"
            return
        }
        busy = true
        Task {
            do {
                try await app.api.passwordChange(old: old, new: new)
                app.showToast("Пароль изменён")
                onClose()
            } catch let err {
                error = err.localizedDescription
            }
            busy = false
        }
    }
}
