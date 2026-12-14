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

/// Точка входа в приложение Doppio (нативный AppKit-цикл + NSStatusItem)
@main
@MainActor
struct DoppioApp {
    private static let appDelegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = appDelegate
        app.run()
    }
}
