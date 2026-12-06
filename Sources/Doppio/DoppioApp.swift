import SwiftUI
import AppKit

/// Делегат жизненного цикла приложения Doppio
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = DoppioState()
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        DoppioSharedState.shared.state = state
        statusBarController = StatusBarController(state: state)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if state.isActive {
            state.deactivate(reason: .quitApp)
        }
    }
}

/// Точка входа в приложение Doppio (SwiftUI App Lifecycle + нативный NSStatusItem)
@main
struct DoppioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
