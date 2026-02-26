import OpenClawKit
import Foundation
import Testing
@testable import OpenClaw

@Suite struct RemoteControlTests {
    @Test func remoteStatusSnapshotRoundTrip() throws {
        let snapshot = OpenClawRemoteStatusSnapshot(
            updatedAtMs: 1_762_039_000_000,
            gatewayState: .connecting,
            gatewayServerName: "OpenClaw Gateway",
            gatewayRemoteAddress: "100.95.12.1:443",
            pairingPaused: false,
            talkEnabled: true,
            voiceWakeEnabled: false,
            canConnect: false,
            canDisconnect: true,
            lastError: nil)

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(OpenClawRemoteStatusSnapshot.self, from: data)
        #expect(decoded == snapshot)
    }

    @Test func gatewayStatusMappingCoversCoreStates() {
        #expect(
            OpenClawRemoteStatusSnapshot.gatewayState(
                gatewayServerName: "gw",
                gatewayStatusText: "Offline") == .connected)
        #expect(
            OpenClawRemoteStatusSnapshot.gatewayState(
                gatewayServerName: nil,
                gatewayStatusText: "Connecting…") == .connecting)
        #expect(
            OpenClawRemoteStatusSnapshot.gatewayState(
                gatewayServerName: nil,
                gatewayStatusText: "Gateway error: timed out") == .error)
        #expect(
            OpenClawRemoteStatusSnapshot.gatewayState(
                gatewayServerName: nil,
                gatewayStatusText: "Offline") == .offline)
    }

    @Test func widgetActionBridgeIsIdempotentPerRequestID() {
        let suiteName = "ai.openclaw.tests.widget.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        #expect(WidgetActionBridge.markHandledIfNeeded("req-1", defaults: defaults))
        #expect(!WidgetActionBridge.markHandledIfNeeded("req-1", defaults: defaults))
        #expect(WidgetActionBridge.markHandledIfNeeded("req-2", defaults: defaults))
    }

    @Test func gatewayProtocolCompatibilityReportsMismatch() {
        #expect(GatewayProtocolCompatibility.compatibilityError(serverProtocol: 3, expectedProtocol: 3) == nil)
        let err = GatewayProtocolCompatibility.compatibilityError(serverProtocol: 2, expectedProtocol: 3)
        #expect(err != nil)
        #expect(err?.localizedDescription.contains("protocol mismatch") == true)
    }
}
