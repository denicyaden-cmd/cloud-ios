import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    enum Phase {
        case launching
        case login
        case ready
    }

    @Published var phase: Phase = .launching
    @Published var user: CloudUser?
    @Published var quota: QuotaResponse?
    @Published var isLocked = false
    @Published var faceIDEnabled = Keychain.faceIDEnabled
    @Published var toast: String?
    @Published var toastProgress: Double?
    @Published var loginError: String?
    @Published var busy = false

    let api = CloudAPI()
    private var toastTask: Task<Void, Never>?
    private var unlocking = false

    var credentials: Keychain.Credentials? { Keychain.credentials }

    // MARK: - Запуск

    func start() async {
        phase = .launching
        if await api.isLoggedIn() {
            user = try? await api.refreshSessionInfo()
            quota = try? await api.quota()
            finishLaunch()
            return
        }
        if let creds = Keychain.credentials,
           (try? await api.login(login: creds.login, password: creds.password)) != nil {
            user = try? await api.refreshSessionInfo()
            quota = try? await api.quota()
            finishLaunch()
            return
        }
        phase = .login
    }

    private func finishLaunch() {
        phase = .ready
        if Keychain.faceIDEnabled, Biometrics.available {
            isLocked = true
        }
    }

    // MARK: - Вход

    func login(login: String, password: String, remember: Bool) async {
        busy = true
        loginError = nil
        do {
            let resolved = try await api.login(login: login, password: password)
            if let resolved {
                user = resolved
            } else {
                user = try? await api.refreshSessionInfo()
            }
            quota = try? await api.quota()
            if remember {
                Keychain.credentials = .init(login: login, password: password)
                if Biometrics.available {
                    Keychain.faceIDEnabled = true
                    faceIDEnabled = true
                }
            } else {
                Keychain.credentials = nil
                Keychain.faceIDEnabled = false
                faceIDEnabled = false
            }
            phase = .ready
        } catch {
            loginError = error.localizedDescription
        }
        busy = false
    }

    func logout() async {
        await api.logout()
        Keychain.credentials = nil
        Keychain.faceIDEnabled = false
        faceIDEnabled = false
        user = nil
        quota = nil
        phase = .login
    }

    func refreshQuota() async {
        quota = try? await api.quota()
    }

    // MARK: - Face ID

    func lockIfNeeded() {
        guard phase == .ready, Keychain.faceIDEnabled, Biometrics.available else { return }
        isLocked = true
    }

    func unlock() async {
        guard !unlocking else { return }
        unlocking = true
        defer { unlocking = false }
        if await Biometrics.authenticate() {
            isLocked = false
        }
    }

    func setFaceID(_ on: Bool) {
        guard on else {
            faceIDEnabled = false
            Keychain.faceIDEnabled = false
            return
        }
        guard credentials != nil else {
            showToast("Сначала войдите с «Запомнить меня»")
            return
        }
        faceIDEnabled = true
        Keychain.faceIDEnabled = true
    }

    // MARK: - Уведомления

    func showToast(_ text: String, progress: Double? = nil) {
        toastTask?.cancel()
        toast = text
        toastProgress = progress
        guard progress == nil else { return }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.toast = nil
                self?.toastProgress = nil
            }
        }
    }

    func hideToast() {
        toastTask?.cancel()
        toast = nil
        toastProgress = nil
    }

    func report(_ error: Error) {
        showToast(error.localizedDescription)
    }
}
