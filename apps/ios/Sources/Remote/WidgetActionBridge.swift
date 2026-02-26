import Foundation
import OpenClawKit

enum WidgetActionBridge {
    private static let lastHandledActionIDKey = "remote.widget.lastHandledActionID"

    static func consumeNextUnseen(defaults: UserDefaults = .standard) -> OpenClawRemoteWidgetActionEnvelope? {
        guard let action = OpenClawRemoteSharedStore.consumeWidgetAction() else { return nil }
        guard self.markHandledIfNeeded(action.requestID, defaults: defaults) else { return nil }
        return action
    }

    static func markHandledIfNeeded(_ requestID: String, defaults: UserDefaults = .standard) -> Bool {
        let normalized = requestID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return false }
        let lastHandled = defaults.string(forKey: self.lastHandledActionIDKey)
        guard lastHandled != normalized else { return false }
        defaults.set(normalized, forKey: self.lastHandledActionIDKey)
        return true
    }
}
