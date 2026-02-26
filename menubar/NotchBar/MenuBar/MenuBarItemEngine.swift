import AppKit
import CoreGraphics

struct MenuBarItemSnapshot: Identifiable, Hashable {
    let id: String
    let ownerPID: pid_t
    let frame: CGRect
    let isMovable: Bool
    var isPinned: Bool

    let windowID: CGWindowID
    let ownerName: String
    let windowName: String
    let layer: Int
}

@MainActor
protocol MenuBarItemDiscovering {
    func snapshot(on screen: NSScreen) -> [MenuBarItemSnapshot]
}

protocol MenuBarItemMoving {
    func move(_ item: MenuBarItemSnapshot, to destination: MoveDestination) async throws
}

enum MoveDestination: Sendable {
    case leftOfControl
    case rightOfControl
    case restoreOriginal
}

struct OverflowContext {
    let screenFrame: CGRect
    let leftReservedWidth: CGFloat
    let safetyMargin: CGFloat
    let safeAreaLeftInset: CGFloat
}

enum MenuBarLayoutPlanner {
    static func overflowCutoffX(_ context: OverflowContext) -> CGFloat {
        let fallbackCutoff = context.screenFrame.minX + context.leftReservedWidth + context.safetyMargin
        let safeCutoff = context.screenFrame.minX + context.safeAreaLeftInset + context.safetyMargin
        return max(fallbackCutoff, safeCutoff)
    }

    static func hiddenCandidates(
        from snapshots: [MenuBarItemSnapshot],
        cutoffX: CGFloat,
        currentPID: pid_t
    ) -> [MenuBarItemSnapshot] {
        snapshots
            .filter { snapshot in
                snapshot.frame.minX < cutoffX &&
                    snapshot.isMovable &&
                    !snapshot.isPinned &&
                    snapshot.ownerPID != currentPID
            }
            .sorted { $0.frame.minX < $1.frame.minX }
    }

    static func restorationOrder(
        from hiddenItems: [MenuBarItemSnapshot],
        originalOrderIndex: [String: Int]
    ) -> [MenuBarItemSnapshot] {
        hiddenItems.sorted { lhs, rhs in
            let left = originalOrderIndex[lhs.id] ?? Int.max
            let right = originalOrderIndex[rhs.id] ?? Int.max
            return left < right
        }
    }
}

@MainActor
final class MenuBarItemEngine: MenuBarItemDiscovering {
    private let settingsStore: SettingsStore
    private let menuBandHeight: CGFloat = 42

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
    }

    func snapshot(on screen: NSScreen) -> [MenuBarItemSnapshot] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard
            let rawWindowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else {
            return []
        }

        let menuBandMinY = screen.frame.maxY - menuBandHeight
        let currentPID = pid_t(ProcessInfo.processInfo.processIdentifier)

        var snapshots = [MenuBarItemSnapshot]()
        for window in rawWindowList {
            guard let windowIDValue = window[kCGWindowNumber as String] as? UInt32 else {
                continue
            }
            guard let pidValue = window[kCGWindowOwnerPID as String] as? Int else {
                continue
            }
            guard let boundsDict = window[kCGWindowBounds as String] as? [String: Any] else {
                continue
            }

            var frame = CGRect.zero
            guard CGRectMakeWithDictionaryRepresentation(boundsDict as CFDictionary, &frame) else {
                continue
            }

            if frame.maxY < menuBandMinY {
                continue
            }
            if frame.width < 6 || frame.height > 48 {
                continue
            }
            if !screen.frame.intersects(frame) {
                continue
            }

            let ownerName = (window[kCGWindowOwnerName as String] as? String) ?? "Unknown"
            let windowName = (window[kCGWindowName as String] as? String) ?? ""
            let layer = (window[kCGWindowLayer as String] as? Int) ?? 0
            let ownerPID = pid_t(pidValue)
            let windowID = CGWindowID(windowIDValue)
            let id = "\(ownerPID)-\(windowID)"

            let isCritical = isSystemCritical(ownerName: ownerName, windowName: windowName)
            let isMovable = ownerPID != currentPID && !isCritical
            let isPinned = settingsStore.pinnedItemIDs.contains(id)

            snapshots.append(
                MenuBarItemSnapshot(
                    id: id,
                    ownerPID: ownerPID,
                    frame: frame,
                    isMovable: isMovable,
                    isPinned: isPinned,
                    windowID: windowID,
                    ownerName: ownerName,
                    windowName: windowName,
                    layer: layer
                )
            )
        }

        return snapshots.sorted { $0.frame.minX < $1.frame.minX }
    }

    func hiddenCandidates(from snapshots: [MenuBarItemSnapshot], on screen: NSScreen) -> [MenuBarItemSnapshot] {
        let context = OverflowContext(
            screenFrame: screen.frame,
            leftReservedWidth: settingsStore.leftMenuReservedWidth,
            safetyMargin: settingsStore.safetyMargin,
            safeAreaLeftInset: screen.safeAreaInsets.left
        )
        let cutoffX = MenuBarLayoutPlanner.overflowCutoffX(context)
        let currentPID = pid_t(ProcessInfo.processInfo.processIdentifier)
        return MenuBarLayoutPlanner.hiddenCandidates(from: snapshots, cutoffX: cutoffX, currentPID: currentPID)
    }

    func hiddenCandidates(on screen: NSScreen) -> [MenuBarItemSnapshot] {
        hiddenCandidates(from: snapshot(on: screen), on: screen)
    }

    private func isSystemCritical(ownerName: String, windowName: String) -> Bool {
        if ownerName == "Window Server" {
            return true
        }
        let joined = "\(ownerName) \(windowName)".lowercased()
        let criticalTokens = [
            "control center",
            "notification center",
            "siri",
            "spotlight",
        ]
        return criticalTokens.contains { joined.contains($0) }
    }
}
