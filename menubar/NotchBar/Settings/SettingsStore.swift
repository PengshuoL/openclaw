import AppKit
import Combine
import ServiceManagement

enum SpeedUnit: String, CaseIterable, Identifiable {
    case bytesPerSecond
    case bitsPerSecond

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bytesPerSecond:
            "Bytes/s"
        case .bitsPerSecond:
            "Bits/s"
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    @Published var pinnedItemIDs: Set<String>
    @Published var isLaunchAtLoginEnabled: Bool
    @Published var speedRefreshInterval: TimeInterval
    @Published var speedUnit: SpeedUnit
    @Published var safetyMargin: CGFloat
    @Published var leftMenuReservedWidth: CGFloat

    private let defaults: UserDefaults
    private var cancellables = Set<AnyCancellable>()
    private var isApplyingLaunchSetting = false

    private enum Keys {
        static let pinnedItemIDs = "settings.pinnedItemIDs"
        static let isLaunchAtLoginEnabled = "settings.isLaunchAtLoginEnabled"
        static let speedRefreshInterval = "settings.speedRefreshInterval"
        static let speedUnit = "settings.speedUnit"
        static let safetyMargin = "settings.safetyMargin"
        static let leftMenuReservedWidth = "settings.leftMenuReservedWidth"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let pinnedArray = defaults.array(forKey: Keys.pinnedItemIDs) as? [String] ?? []
        let launchAtLogin = defaults.object(forKey: Keys.isLaunchAtLoginEnabled) as? Bool ?? false
        let refresh = defaults.object(forKey: Keys.speedRefreshInterval) as? Double ?? 1.0
        let speedUnit = SpeedUnit(rawValue: defaults.string(forKey: Keys.speedUnit) ?? "") ?? .bytesPerSecond
        let safetyMargin = defaults.object(forKey: Keys.safetyMargin) as? Double ?? 14
        let leftReserved = defaults.object(forKey: Keys.leftMenuReservedWidth) as? Double ?? 380

        self.pinnedItemIDs = Set(pinnedArray)
        self.isLaunchAtLoginEnabled = launchAtLogin
        self.speedRefreshInterval = max(0.5, min(2.0, refresh))
        self.speedUnit = speedUnit
        self.safetyMargin = CGFloat(safetyMargin)
        self.leftMenuReservedWidth = CGFloat(leftReserved)

        bindPersistence()
    }

    func applyLaunchAtLoginSetting() {
        guard !isApplyingLaunchSetting else {
            return
        }
        isApplyingLaunchSetting = true
        defer {
            isApplyingLaunchSetting = false
        }

        do {
            if isLaunchAtLoginEnabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            AppLogger.settings.error("Failed to update login item: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func bindPersistence() {
        $pinnedItemIDs
            .sink { [weak self] values in
                self?.defaults.set(Array(values).sorted(), forKey: Keys.pinnedItemIDs)
            }
            .store(in: &cancellables)

        $isLaunchAtLoginEnabled
            .sink { [weak self] value in
                self?.defaults.set(value, forKey: Keys.isLaunchAtLoginEnabled)
                self?.applyLaunchAtLoginSetting()
            }
            .store(in: &cancellables)

        $speedRefreshInterval
            .sink { [weak self] value in
                self?.defaults.set(value, forKey: Keys.speedRefreshInterval)
            }
            .store(in: &cancellables)

        $speedUnit
            .sink { [weak self] value in
                self?.defaults.set(value.rawValue, forKey: Keys.speedUnit)
            }
            .store(in: &cancellables)

        $safetyMargin
            .sink { [weak self] value in
                self?.defaults.set(Double(value), forKey: Keys.safetyMargin)
            }
            .store(in: &cancellables)

        $leftMenuReservedWidth
            .sink { [weak self] value in
                self?.defaults.set(Double(value), forKey: Keys.leftMenuReservedWidth)
            }
            .store(in: &cancellables)
    }
}
