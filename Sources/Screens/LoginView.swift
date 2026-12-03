import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var app: AppModel

    @State private var login = ""
    @State private var password = ""
    @State private var remember = true
    @State private var biometricBusy = false
    @FocusState private var focus: Field?

    private enum Field { case login, password }

    private var storedCredentials: Keychain.Credentials? { Keychain.credentials }

    var body: some View {
        ZStack {
            background
            ScrollView {
                VStack {
                    card
                        .frame(maxWidth: 400)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 24)
                }
                .frame(maxWidth: .infinity, minHeight: 700)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var background: some View {
        ZStack {
            C.loginBg
            RadialGradient(colors: [Color(hex: 0x0C2A46), .clear],
                           center: UnitPoint(x: 0.15, y: 0), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Color(hex: 0x0C2A46), .clear],
                           center: UnitPoint(x: 0.95, y: 1), startRadius: 0, endRadius: 480)
        }
        .ignoresSafeArea()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("LogoCloud")
                .resizable()
                .scaledToFit()
                .frame(height: 34)
                .padding(.bottom, 18)

            Text("Войдите в свой аккаунт")
                .font(F.body(13.5))
                .foregroundStyle(C.loginTx2)
                .padding(.bottom, 22)

            if let error = app.loginError, !error.isEmpty {
                Text(error)
                    .font(F.body(13))
                    .foregroundStyle(Color(hex: 0xF85149))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF85149).opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: 0xF85149).opacity(0.35), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .padding(.bottom, 16)
            }

            field("Логин") {
                TextField("", text: $login)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .login)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
            }

            field("Пароль") {
                SecureField("", text: $password)
                    .textContentType(.password)
                    .focused($focus, equals: .password)
                    .submitLabel(.go)
                    .onSubmit { submit() }
            }
            .padding(.bottom, 2)

            Toggle(isOn: $remember) {
                Text("Запомнить меня")
                    .font(F.body(13))
                    .foregroundStyle(C.loginTx2)
            }
            .tint(C.loginAcc)
            .padding(.bottom, 16)

            Button(action: submit) {
                HStack(spacing: 8) {
                    if app.busy {
                        ProgressView().tint(Color(hex: 0x0A1E3C))
                    }
                    Text(app.busy ? "Вхожу…" : "Войти")
                        .font(F.body(15, .medium))
                }
                .foregroundStyle(Color(hex: 0x0A1E3C))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(C.loginAcc)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .disabled(app.busy)

            if storedCredentials != nil, Biometrics.available {
                Button {
                    quickLogin()
                } label: {
                    HStack(spacing: 8) {
                        Icon("ic_lock", size: 20, color: C.loginAcc)
                        Text("Войти с Face ID")
                            .font(F.body(15, .medium))
                            .foregroundStyle(C.loginAcc)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(C.loginAcc.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(biometricBusy)
                .padding(.top, 10)
            }

            Text("Забыли пароль? Обратитесь к администратору облака.")
                .font(F.body(12))
                .foregroundStyle(Color(hex: 0x6B7482))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 18)

            Rectangle()
                .fill(C.loginLine)
                .frame(height: 1)
                .padding(.top, 22)
                .padding(.bottom, 16)

            Text("ChDV · личное облако · © ChDV")
                .font(F.body(12))
                .foregroundStyle(Color(hex: 0x6B7482))
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 32)
        .background(C.loginPanel)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(C.loginLine, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.55), radius: 32, y: 12)
        .onAppear {
            if let creds = Keychain.credentials {
                login = creds.login
            }
            focus = login.isEmpty ? .login : .password
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(F.body(12.5, .medium))
                .foregroundStyle(C.loginTx2)
            content()
                .font(F.body(15))
                .foregroundStyle(C.tx)
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .background(Color(hex: 0x0D1F38))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(C.loginLine, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .padding(.bottom, 14)
    }

    private func submit() {
        let name = login.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else {
            app.loginError = "Введите логин и пароль"
            return
        }
        focus = nil
        Task {
            await app.login(login: name, password: password, remember: remember)
        }
    }

    private func quickLogin() {
        guard let creds = Keychain.credentials else { return }
        biometricBusy = true
        Task {
            if await Biometrics.authenticate() {
                await app.login(login: creds.login, password: creds.password, remember: true)
            }
            biometricBusy = false
        }
    }
}
