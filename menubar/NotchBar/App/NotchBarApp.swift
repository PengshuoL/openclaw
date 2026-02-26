import AppKit

@main
enum NotchBarAppMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = NotchBarAppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class NotchBarAppDelegate: NSObject, NSApplicationDelegate {
    private var controller: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settingsStore = SettingsStore()
        let permissionCoordinator = PermissionCoordinator()
        let networkService = NetworkSpeedService()
        controller = MenuBarController(
            settingsStore: settingsStore,
            permissionCoordinator: permissionCoordinator,
            networkService: networkService
        )
        controller?.start()
        AppLogger.app.info("NotchBar launched")
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
        AppLogger.app.info("NotchBar terminated")
    }
}
