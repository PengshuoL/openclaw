import AppKit
import Combine
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    enum State: String {
        case expanded
        case collapsed
        case recovering

        var label: String {
            switch self {
            case .expanded:
                "Expanded"
            case .collapsed:
                "Collapsed"
            case .recovering:
                "Recovering"
            }
        }
    }

    private let settingsStore: SettingsStore
    private let permissionCoordinator: PermissionCoordinator
    private let networkService: NetworkSpeedService
    private let itemEngine: MenuBarItemEngine
    private lazy var mover: MenuBarItemMoving = EventInjector { [weak self] destination, item in
        self?.resolveDestination(for: destination, item: item)
    }

    private let mainStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let controlStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let statusMenu = NSMenu()

    private var settingsWindowController: NSWindowController?
    private var cancellables = Set<AnyCancellable>()
    private var refreshTimer: Timer?

    private var state: State = .expanded
    private var hiddenItemsByID = [String: MenuBarItemSnapshot]()
    private var originalOrderIndex = [String: Int]()
    private var latestSpeedText = "↑0B/s ↓0B/s"
    private var averageSpeedText = "↑0B/s ↓0B/s"
    private var lastErrorText: String?

    init(
        settingsStore: SettingsStore,
        permissionCoordinator: PermissionCoordinator,
        networkService: NetworkSpeedService
    ) {
        self.settingsStore = settingsStore
        self.permissionCoordinator = permissionCoordinator
        self.networkService = networkService
        self.itemEngine = MenuBarItemEngine(settingsStore: settingsStore)
        super.init()
        bindState()
    }

    func start() {
        configureMainStatusItem()
        configureControlStatusItem()
        refreshMenu()
        startObservers()
        networkService.start(refreshInterval: settingsStore.speedRefreshInterval)
        AppLogger.app.info("Menu bar controller started")
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        networkService.stop()
        AppLogger.app.info("Menu bar controller stopped")
    }

    private func bindState() {
        networkService.onSample = { [weak self] sample in
            Task { @MainActor in
                self?.handleNetworkSample(sample)
            }
        }
    }

    private func startObservers() {
        settingsStore.$speedRefreshInterval
            .removeDuplicates()
            .sink { [weak self] interval in
                self?.networkService.start(refreshInterval: interval)
            }
            .store(in: &cancellables)

        settingsStore.$speedUnit
            .sink { [weak self] _ in
                guard let self else {
                    return
                }
                handleNetworkSample(networkService.latestSample)
            }
            .store(in: &cancellables)

        permissionCoordinator.$isAccessibilityTrusted
            .sink { [weak self] _ in
                self?.updateControlButton()
                self?.refreshMenu()
            }
            .store(in: &cancellables)

        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.reconcileCollapsedState()
            }
        }
    }

    private func configureMainStatusItem() {
        if let button = mainStatusItem.button {
            button.title = latestSpeedText
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        }
        mainStatusItem.menu = statusMenu
    }

    private func configureControlStatusItem() {
        if let button = controlStatusItem.button {
            button.title = "···"
            button.target = self
            button.action = #selector(toggleCollapseFromControl)
            button.sendAction(on: [.leftMouseUp])
        }
        updateControlButton()
    }

    private func updateControlButton() {
        guard let button = controlStatusItem.button else {
            return
        }
        button.title = "···"
        button.toolTip = permissionCoordinator.isAccessibilityTrusted
            ? "Toggle collapsed menu bar section"
            : "Accessibility permission required for menu bar management"
    }

    private func handleNetworkSample(_ sample: SpeedSample) {
        let rx = NetworkSpeedService.formatSpeed(sample.rxBytesPerSec, unit: settingsStore.speedUnit)
        let tx = NetworkSpeedService.formatSpeed(sample.txBytesPerSec, unit: settingsStore.speedUnit)
        latestSpeedText = "↑\(tx) ↓\(rx)"
        if let button = mainStatusItem.button {
            button.title = latestSpeedText
        }

        let average = networkService.average10SecondSample
        let avgRx = NetworkSpeedService.formatSpeed(average.rxBytesPerSec, unit: settingsStore.speedUnit)
        let avgTx = NetworkSpeedService.formatSpeed(average.txBytesPerSec, unit: settingsStore.speedUnit)
        averageSpeedText = "↑\(avgTx) ↓\(avgRx)"
        refreshMenu()
    }

    private func refreshMenu() {
        statusMenu.removeAllItems()

        let realTimeItem = NSMenuItem(title: "Realtime: \(latestSpeedText)", action: nil, keyEquivalent: "")
        let avgItem = NSMenuItem(title: "10s Average: \(averageSpeedText)", action: nil, keyEquivalent: "")
        let stateItem = NSMenuItem(title: "Menu Bar State: \(state.label)", action: nil, keyEquivalent: "")
        statusMenu.addItem(realTimeItem)
        statusMenu.addItem(avgItem)
        statusMenu.addItem(stateItem)

        if let lastErrorText {
            let errorItem = NSMenuItem(title: "Last Error: \(lastErrorText)", action: nil, keyEquivalent: "")
            errorItem.isEnabled = false
            statusMenu.addItem(errorItem)
        }

        statusMenu.addItem(.separator())

        let toggleTitle = (state == .collapsed) ? "Expand Hidden Items" : "Collapse Overflow Items"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(toggleCollapseFromMenu), keyEquivalent: "")
        toggleItem.target = self
        toggleItem.isEnabled = state != .recovering
        statusMenu.addItem(toggleItem)

        if !permissionCoordinator.isAccessibilityTrusted {
            let permissionItem = NSMenuItem(
                title: "Grant Accessibility Permission",
                action: #selector(requestPermission),
                keyEquivalent: ""
            )
            permissionItem.target = self
            statusMenu.addItem(permissionItem)
        }

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        statusMenu.addItem(settingsItem)

        statusMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit NotchBar", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        statusMenu.addItem(quitItem)
    }

    @objc
    private func toggleCollapseFromControl() {
        Task {
            await toggleCollapse()
        }
    }

    @objc
    private func toggleCollapseFromMenu() {
        Task {
            await toggleCollapse()
        }
    }

    private func toggleCollapse() async {
        if !permissionCoordinator.isAccessibilityTrusted {
            permissionCoordinator.requestAccessibilityIfNeeded()
            lastErrorText = "Accessibility permission is required."
            refreshMenu()
            return
        }

        switch state {
        case .expanded:
            await collapseOverflowItems()
        case .collapsed:
            await expandHiddenItems()
        case .recovering:
            return
        }
    }

    private func collapseOverflowItems() async {
        guard let screen = NSScreen.main else {
            return
        }

        let allItems = itemEngine.snapshot(on: screen)
        let candidates = itemEngine.hiddenCandidates(from: allItems, on: screen)
        guard !candidates.isEmpty else {
            state = .collapsed
            refreshMenu()
            return
        }

        state = .recovering
        refreshMenu()

        originalOrderIndex = Dictionary(uniqueKeysWithValues: allItems.enumerated().map { ($1.id, $0) })

        var moved = [MenuBarItemSnapshot]()
        do {
            for item in candidates {
                try await mover.move(item, to: .leftOfControl)
                moved.append(item)
            }
            hiddenItemsByID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
            state = .collapsed
            lastErrorText = nil
        } catch {
            AppLogger.menuBar.error("Collapse failed: \(error.localizedDescription, privacy: .public)")
            for item in moved.reversed() {
                try? await mover.move(item, to: .restoreOriginal)
            }
            state = .expanded
            lastErrorText = error.localizedDescription
        }
        refreshMenu()
    }

    private func expandHiddenItems() async {
        let hiddenItems = MenuBarLayoutPlanner.restorationOrder(
            from: Array(hiddenItemsByID.values),
            originalOrderIndex: originalOrderIndex
        )
        guard !hiddenItems.isEmpty else {
            state = .expanded
            refreshMenu()
            return
        }

        state = .recovering
        refreshMenu()

        var expandedItems = [MenuBarItemSnapshot]()
        do {
            for item in hiddenItems {
                try await mover.move(item, to: .rightOfControl)
                expandedItems.append(item)
            }
            hiddenItemsByID.removeAll()
            state = .expanded
            lastErrorText = nil
        } catch {
            AppLogger.menuBar.error("Expand failed: \(error.localizedDescription, privacy: .public)")
            for item in expandedItems.reversed() {
                try? await mover.move(item, to: .leftOfControl)
            }
            state = .collapsed
            lastErrorText = error.localizedDescription
        }
        refreshMenu()
    }

    private func reconcileCollapsedState() async {
        guard state == .collapsed else {
            return
        }
        guard let screen = NSScreen.main else {
            return
        }
        let allItems = itemEngine.snapshot(on: screen)
        let candidates = itemEngine.hiddenCandidates(from: allItems, on: screen)
        let newItems = candidates.filter { hiddenItemsByID[$0.id] == nil }

        for item in newItems {
            do {
                try await mover.move(item, to: .leftOfControl)
                hiddenItemsByID[item.id] = item
            } catch {
                AppLogger.menuBar.error("Failed to reconcile collapsed item \(item.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func resolveDestination(for destination: MoveDestination, item: MenuBarItemSnapshot) -> CGPoint? {
        switch destination {
        case .leftOfControl:
            guard let controlFrame = controlItemFrameOnScreen() else {
                return nil
            }
            return CGPoint(x: controlFrame.minX - 14, y: controlFrame.midY)
        case .rightOfControl:
            guard let controlFrame = controlItemFrameOnScreen() else {
                return nil
            }
            return CGPoint(x: controlFrame.maxX + 16, y: controlFrame.midY)
        case .restoreOriginal:
            return CGPoint(x: item.frame.midX, y: item.frame.midY)
        }
    }

    private func controlItemFrameOnScreen() -> CGRect? {
        guard let button = controlStatusItem.button, let window = button.window else {
            return nil
        }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(buttonRectInWindow)
    }

    @objc
    private func requestPermission() {
        permissionCoordinator.requestAccessibilityIfNeeded()
        refreshMenu()
    }

    @objc
    private func openSettings() {
        if let window = settingsWindowController?.window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let root = SettingsView(
            settingsStore: settingsStore,
            permissionCoordinator: permissionCoordinator
        )
        let hostingController = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "NotchBar Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 540, height: 360))
        window.center()

        let controller = NSWindowController(window: window)
        settingsWindowController = controller
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc
    private func quitApp() {
        NSApp.terminate(nil)
    }
}
