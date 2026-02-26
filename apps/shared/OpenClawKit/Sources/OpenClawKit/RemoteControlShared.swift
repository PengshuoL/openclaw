import Foundation

public enum OpenClawRemoteGatewayState: String, Codable, Sendable {
    case connected
    case connecting
    case error
    case offline
}

public struct OpenClawRemoteStatusSnapshot: Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let updatedAtMs: Int
    public let gatewayState: OpenClawRemoteGatewayState
    public let gatewayServerName: String?
    public let gatewayRemoteAddress: String?
    public let pairingPaused: Bool
    public let talkEnabled: Bool
    public let voiceWakeEnabled: Bool
    public let canConnect: Bool
    public let canDisconnect: Bool
    public let lastError: String?

    public init(
        schemaVersion: Int = 1,
        updatedAtMs: Int,
        gatewayState: OpenClawRemoteGatewayState,
        gatewayServerName: String?,
        gatewayRemoteAddress: String?,
        pairingPaused: Bool,
        talkEnabled: Bool,
        voiceWakeEnabled: Bool,
        canConnect: Bool,
        canDisconnect: Bool,
        lastError: String?)
    {
        self.schemaVersion = schemaVersion
        self.updatedAtMs = updatedAtMs
        self.gatewayState = gatewayState
        self.gatewayServerName = gatewayServerName
        self.gatewayRemoteAddress = gatewayRemoteAddress
        self.pairingPaused = pairingPaused
        self.talkEnabled = talkEnabled
        self.voiceWakeEnabled = voiceWakeEnabled
        self.canConnect = canConnect
        self.canDisconnect = canDisconnect
        self.lastError = lastError
    }

    public static func gatewayState(
        gatewayServerName: String?,
        gatewayStatusText: String
    ) -> OpenClawRemoteGatewayState {
        if gatewayServerName != nil {
            return .connected
        }

        let text = gatewayStatusText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.contains("connecting") || text.contains("reconnecting") {
            return .connecting
        }
        if text.contains("error") || text.contains("failed") {
            return .error
        }
        return .offline
    }
}

public enum OpenClawRemoteWidgetActionType: String, Codable, Sendable {
    case connect
    case disconnect
    case openChat
}

public struct OpenClawRemoteWidgetActionEnvelope: Codable, Sendable, Equatable {
    public let requestID: String
    public let action: OpenClawRemoteWidgetActionType
    public let createdAtMs: Int

    public init(
        requestID: String = UUID().uuidString,
        action: OpenClawRemoteWidgetActionType,
        createdAtMs: Int)
    {
        self.requestID = requestID
        self.action = action
        self.createdAtMs = createdAtMs
    }
}

public enum OpenClawRemoteSharedStore {
    public static let appGroupIdentifier = "group.ai.openclaw.shared"
    public static let snapshotFilename = "remote_status_snapshot_v1.json"
    public static let widgetActionFilename = "widget_action_v1.json"

    private static func appGroupContainerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: self.appGroupIdentifier)
    }

    public static func snapshotURL() -> URL? {
        self.appGroupContainerURL()?.appendingPathComponent(self.snapshotFilename)
    }

    public static func widgetActionURL() -> URL? {
        self.appGroupContainerURL()?.appendingPathComponent(self.widgetActionFilename)
    }

    @discardableResult
    public static func writeSnapshot(_ snapshot: OpenClawRemoteStatusSnapshot) -> Bool {
        guard let url = self.snapshotURL() else { return false }
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        do {
            try data.write(to: url, options: [.atomic])
            return true
        } catch {
            return false
        }
    }

    public static func readSnapshot() -> OpenClawRemoteStatusSnapshot? {
        guard let url = self.snapshotURL() else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(OpenClawRemoteStatusSnapshot.self, from: data)
    }

    @discardableResult
    public static func enqueueWidgetAction(
        _ action: OpenClawRemoteWidgetActionType,
        nowMs: Int = Int(Date().timeIntervalSince1970 * 1000)
    ) -> OpenClawRemoteWidgetActionEnvelope?
    {
        guard let url = self.widgetActionURL() else { return nil }
        let envelope = OpenClawRemoteWidgetActionEnvelope(
            action: action,
            createdAtMs: nowMs)
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        do {
            try data.write(to: url, options: [.atomic])
            return envelope
        } catch {
            return nil
        }
    }

    public static func readWidgetAction() -> OpenClawRemoteWidgetActionEnvelope? {
        guard let url = self.widgetActionURL() else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(OpenClawRemoteWidgetActionEnvelope.self, from: data)
    }

    @discardableResult
    public static func consumeWidgetAction() -> OpenClawRemoteWidgetActionEnvelope? {
        guard let url = self.widgetActionURL() else { return nil }
        guard let action = self.readWidgetAction() else { return nil }
        _ = try? FileManager.default.removeItem(at: url)
        return action
    }
}
