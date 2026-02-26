import AppKit
import ApplicationServices

enum EventInjectorError: LocalizedError {
    case accessibilityDenied
    case invalidSource
    case missingDestination
    case eventCreationFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityDenied:
            "Accessibility permission is required for menu bar item movement."
        case .invalidSource:
            "Unable to create event source."
        case .missingDestination:
            "Unable to resolve destination for movement."
        case .eventCreationFailed:
            "Unable to create synthetic drag event."
        }
    }
}

final class EventInjector: MenuBarItemMoving {
    typealias DestinationResolver = (MoveDestination, MenuBarItemSnapshot) -> CGPoint?

    private let destinationResolver: DestinationResolver

    init(destinationResolver: @escaping DestinationResolver) {
        self.destinationResolver = destinationResolver
    }

    func move(_ item: MenuBarItemSnapshot, to destination: MoveDestination) async throws {
        guard AXIsProcessTrusted() else {
            throw EventInjectorError.accessibilityDenied
        }
        guard let targetPoint = destinationResolver(destination, item) else {
            throw EventInjectorError.missingDestination
        }

        let startPoint = CGPoint(x: item.frame.midX, y: item.frame.midY)
        try await drag(from: startPoint, to: targetPoint)
    }

    private func drag(from sourcePoint: CGPoint, to targetPoint: CGPoint) async throws {
        guard let eventSource = CGEventSource(stateID: .hidSystemState) else {
            throw EventInjectorError.invalidSource
        }

        try postEvent(type: .leftMouseDown, from: sourcePoint, source: eventSource)
        let steps = 8
        for step in 1...steps {
            let progress = CGFloat(step) / CGFloat(steps)
            let x = sourcePoint.x + (targetPoint.x - sourcePoint.x) * progress
            let y = sourcePoint.y + (targetPoint.y - sourcePoint.y) * progress
            try postEvent(type: .leftMouseDragged, from: CGPoint(x: x, y: y), source: eventSource)
            try await Task.sleep(for: .milliseconds(8))
        }
        try postEvent(type: .leftMouseUp, from: targetPoint, source: eventSource)
    }

    private func postEvent(type: CGEventType, from point: CGPoint, source: CGEventSource) throws {
        guard let event = CGEvent(
            mouseEventSource: source,
            mouseType: type,
            mouseCursorPosition: point,
            mouseButton: .left
        ) else {
            throw EventInjectorError.eventCreationFailed
        }
        event.post(tap: .cghidEventTap)
    }
}
