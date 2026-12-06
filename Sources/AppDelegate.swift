import UIKit

/// Делегат приложения: фоновые события URLSession и регистрация фоновой синхронизации.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        PhotoSync.shared.registerBackgroundTask()
        PhotoSync.shared.scheduleBackground()
        _ = UploadCenter.shared
        UploadCenter.shared.resume()
        Task { await InboxImporter.shared.importPending() }
        return true
    }

    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        UploadCenter.shared.attachBackground(completion: completionHandler)
    }
}
