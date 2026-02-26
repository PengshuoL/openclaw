import CoreGraphics
import XCTest
@testable import NotchBar

final class MenuBarLayoutPlannerTests: XCTestCase {
    func testOverflowCutoffUsesMaxOfFallbackAndSafeArea() {
        let context = OverflowContext(
            screenFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            leftReservedWidth: 380,
            safetyMargin: 14,
            safeAreaLeftInset: 420
        )

        let cutoff = MenuBarLayoutPlanner.overflowCutoffX(context)
        XCTAssertEqual(cutoff, 434, accuracy: 0.001)
    }

    func testHiddenCandidatesFiltersPinnedAndCurrentProcess() {
        let currentPID: pid_t = 100
        let snapshots = [
            makeSnapshot(id: "1", pid: 10, frameX: 100, isPinned: false, isMovable: true),
            makeSnapshot(id: "2", pid: 11, frameX: 120, isPinned: true, isMovable: true),
            makeSnapshot(id: "3", pid: currentPID, frameX: 110, isPinned: false, isMovable: true),
            makeSnapshot(id: "4", pid: 12, frameX: 130, isPinned: false, isMovable: false),
            makeSnapshot(id: "5", pid: 13, frameX: 700, isPinned: false, isMovable: true),
        ]

        let hidden = MenuBarLayoutPlanner.hiddenCandidates(from: snapshots, cutoffX: 300, currentPID: currentPID)
        XCTAssertEqual(hidden.map(\.id), ["1"])
    }

    func testRestorationOrderUsesOriginalIndex() {
        let hidden = [
            makeSnapshot(id: "A", pid: 1, frameX: 100, isPinned: false, isMovable: true),
            makeSnapshot(id: "B", pid: 1, frameX: 110, isPinned: false, isMovable: true),
            makeSnapshot(id: "C", pid: 1, frameX: 120, isPinned: false, isMovable: true),
        ]
        let original = ["A": 2, "B": 0, "C": 1]

        let sorted = MenuBarLayoutPlanner.restorationOrder(from: hidden, originalOrderIndex: original)
        XCTAssertEqual(sorted.map(\.id), ["B", "C", "A"])
    }

    private func makeSnapshot(
        id: String,
        pid: pid_t,
        frameX: CGFloat,
        isPinned: Bool,
        isMovable: Bool
    ) -> MenuBarItemSnapshot {
        MenuBarItemSnapshot(
            id: id,
            ownerPID: pid,
            frame: CGRect(x: frameX, y: 1080, width: 24, height: 24),
            isMovable: isMovable,
            isPinned: isPinned,
            windowID: 1,
            ownerName: "Test",
            windowName: "",
            layer: 25
        )
    }
}
