import Foundation
import LocalAuthentication

/// Face ID / Touch ID через LocalAuthentication.
enum Biometrics {
    static var available: Bool {
        let ctx = LAContext()
        var error: NSError?
        return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    static func authenticate(reason: String = "Вход в облако") async -> Bool {
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Ввести пароль"
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return false }
        do {
            return try await ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
        } catch {
            return false
        }
    }
}
