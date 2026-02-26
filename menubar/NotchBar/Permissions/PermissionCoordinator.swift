import AppKit
import ApplicationServices
import Combine

@MainActor
final class PermissionCoordinator: ObservableObject {
    @Published private(set) var isAccessibilityTrusted = false

    private var observers = [NSObjectProtocol]()

    init() {
        refresh()
        startObservers()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refresh() {
        isAccessibilityTrusted = AXIsProcessTrusted()
    }

    func requestAccessibilityIfNeeded() {
        guard !isAccessibilityTrusted else {
            return
        }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options: CFDictionary = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refresh()
        AppLogger.permissions.info("Requested accessibility trust prompt")
    }

    private func startObservers() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(
            center.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        )
    }
}
