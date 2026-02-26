import Foundation
import Observation
import OpenClawKit
import SwiftUI
import WidgetKit

@MainActor
final class RemoteStatusStore {
    private let appModel: NodeAppModel
    private let gatewayController: GatewayConnectionController
    private let defaults: UserDefaults
    private var observing = false

    init(
        appModel: NodeAppModel,
        gatewayController: GatewayConnectionController,
        defaults: UserDefaults = .standard)
    {
        self.appModel = appModel
        self.gatewayController = gatewayController
        self.defaults = defaults
    }

    func start() {
        guard !self.observing else { return }
        self.observing = true
        self.publishSnapshot(reason: "startup")
        self.observeChanges()
    }

    func handleScenePhase(_ phase: ScenePhase) {
        if phase == .active {
            Task { await self.consumePendingWidgetActionIfNeeded() }
        }
        self.publishSnapshot(reason: "scene_\(String(describing: phase))")
    }

    func publishSnapshot(reason: String) {
        _ = reason
        let snapshot = self.buildSnapshot()
        _ = OpenClawRemoteSharedStore.writeSnapshot(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func handleRemoteAction(_ action: RemoteControlAction) async {
        switch action {
        case .chat:
            self.appModel.requestOpenChat()
        case .disconnect:
            self.appModel.disconnectGateway()
        case .connect:
            if self.appModel.gatewayServerName == nil {
                await self.gatewayController.connectLastKnown()
                if self.appModel.gatewayServerName == nil,
                   let firstGateway = self.gatewayController.gateways.first
                {
                    let err = await self.gatewayController.connectWithDiagnostics(firstGateway)
                    if let err, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.appModel.gatewayStatusText = err
                    }
                }
            }
        }
        self.publishSnapshot(reason: "remote_action_\(action.rawValue)")
    }

    func consumePendingWidgetActionIfNeeded() async {
        guard let action = WidgetActionBridge.consumeNextUnseen(defaults: self.defaults) else { return }
        let ageMs = Int(Date().timeIntervalSince1970 * 1000) - action.createdAtMs
        if ageMs > 180_000 {
            self.publishSnapshot(reason: "widget_action_stale")
            return
        }

        switch action.action {
        case .openChat:
            self.appModel.requestOpenChat()
        case .disconnect:
            if self.appModel.gatewayServerName != nil || self.appModel.activeGatewayConnectConfig != nil {
                self.appModel.disconnectGateway()
            }
        case .connect:
            if self.appModel.gatewayServerName == nil {
                await self.gatewayController.connectLastKnown()
                if self.appModel.gatewayServerName == nil,
                   let firstGateway = self.gatewayController.gateways.first
                {
                    let err = await self.gatewayController.connectWithDiagnostics(firstGateway)
                    if let err, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.appModel.gatewayStatusText = err
                    }
                }
            }
        }
        self.publishSnapshot(reason: "widget_action_\(action.action.rawValue)")
    }

    private func observeChanges() {
        withObservationTracking {
            _ = self.appModel.gatewayStatusText
            _ = self.appModel.gatewayServerName
            _ = self.appModel.gatewayRemoteAddress
            _ = self.appModel.gatewayPairingPaused
            _ = self.appModel.activeGatewayConnectConfig
            _ = self.appModel.talkMode.isEnabled
            _ = self.appModel.voiceWake.statusText
            _ = self.gatewayController.gateways
            _ = self.gatewayController.discoveryStatusText
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.publishSnapshot(reason: "state_changed")
                self.observeChanges()
            }
        }
    }

    private func buildSnapshot() -> OpenClawRemoteStatusSnapshot {
        let statusText = self.appModel.gatewayStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
        let state = OpenClawRemoteStatusSnapshot.gatewayState(
            gatewayServerName: self.appModel.gatewayServerName,
            gatewayStatusText: statusText)
        let connected = state == .connected
        let hasManualGateway = self.defaults.bool(forKey: "gateway.manual.enabled")
            && !(self.defaults.string(forKey: "gateway.manual.host") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
        let hasSavedGateway = GatewaySettingsStore.loadLastGatewayConnection() != nil
        let hasDiscoveredGateway = !self.gatewayController.gateways.isEmpty
        let canConnect = !connected && (hasManualGateway || hasSavedGateway || hasDiscoveredGateway)
        let canDisconnect = connected || self.appModel.activeGatewayConnectConfig != nil
        let voiceWakeEnabled = self.defaults.bool(forKey: VoiceWakePreferences.enabledKey)
        let lastError: String? = {
            if self.appModel.gatewayPairingPaused {
                return "Pairing required. Run /pair approve in Telegram."
            }
            if state == .error {
                return statusText.isEmpty ? "Gateway error." : statusText
            }
            return nil
        }()

        return OpenClawRemoteStatusSnapshot(
            updatedAtMs: Int(Date().timeIntervalSince1970 * 1000),
            gatewayState: state,
            gatewayServerName: self.appModel.gatewayServerName,
            gatewayRemoteAddress: self.appModel.gatewayRemoteAddress,
            pairingPaused: self.appModel.gatewayPairingPaused,
            talkEnabled: self.appModel.talkMode.isEnabled,
            voiceWakeEnabled: voiceWakeEnabled,
            canConnect: canConnect,
            canDisconnect: canDisconnect,
            lastError: lastError)
    }
}
