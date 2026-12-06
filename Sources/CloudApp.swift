import SwiftUI

@main
struct CloudApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                switch app.phase {
                case .launching:
                    LaunchView()
                case .login:
                    LoginView()
                case .ready:
                    RootView()
                        .overlay {
                            if app.isLocked {
                                LockView()
                            }
                        }
                }
            }
            .environmentObject(app)
            .preferredColorScheme(.dark)
            .task {
                if app.phase == .launching {
                    await app.start()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background, .inactive:
                    app.lockIfNeeded()
                    if phase == .background {
                        PhotoSync.shared.beginBackgroundSync()
                    }
                case .active:
                    if app.isLocked {
                        Task { await app.unlock() }
                    }
                    UploadCenter.shared.resume()
                    Task {
                        await InboxImporter.shared.importPending()
                        await PhotoSync.shared.syncNow()
                    }
                default:
                    break
                }
            }
        }
    }
}

struct LaunchView: View {
    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            Image("LaunchLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 120)
                .opacity(0.9)
        }
    }
}

struct LockView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack {
            C.bar.ignoresSafeArea()
            VStack(spacing: 22) {
                Image("LaunchLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96)
                Text("Облако заблокировано")
                    .font(F.body(17, .semibold))
                    .foregroundStyle(C.tx)
                Button {
                    Task { await app.unlock() }
                } label: {
                    HStack(spacing: 10) {
                        Icon("ic_lock", size: 22, color: C.bar)
                        Text("Разблокировать")
                            .font(F.body(16, .semibold))
                    }
                    .foregroundStyle(C.bar)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 13)
                    .background(C.acc)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .task {
            await app.unlock()
        }
    }
}
