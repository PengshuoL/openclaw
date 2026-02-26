import AppIntents
import OpenClawKit
import SwiftUI
import WidgetKit

private enum OpenClawWidgetKind {
    static let remoteControl = "OpenClawRemoteControlWidget"
}

struct OpenClawRemoteWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: OpenClawRemoteStatusSnapshot
}

struct OpenClawRemoteWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> OpenClawRemoteWidgetEntry {
        OpenClawRemoteWidgetEntry(date: Date(), snapshot: self.placeholderSnapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (OpenClawRemoteWidgetEntry) -> Void) {
        let snapshot = OpenClawRemoteSharedStore.readSnapshot() ?? self.placeholderSnapshot
        completion(OpenClawRemoteWidgetEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OpenClawRemoteWidgetEntry>) -> Void) {
        let snapshot = OpenClawRemoteSharedStore.readSnapshot() ?? self.placeholderSnapshot
        let entry = OpenClawRemoteWidgetEntry(date: Date(), snapshot: snapshot)
        let nextUpdate = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private var placeholderSnapshot: OpenClawRemoteStatusSnapshot {
        OpenClawRemoteStatusSnapshot(
            updatedAtMs: Int(Date().timeIntervalSince1970 * 1000),
            gatewayState: .offline,
            gatewayServerName: nil,
            gatewayRemoteAddress: nil,
            pairingPaused: false,
            talkEnabled: false,
            voiceWakeEnabled: false,
            canConnect: true,
            canDisconnect: false,
            lastError: nil)
    }
}

struct OpenClawRemoteControlWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: OpenClawWidgetKind.remoteControl,
            provider: OpenClawRemoteWidgetProvider())
        { entry in
            OpenClawRemoteWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("OpenClaw Remote")
        .description("查看网关状态，并执行连接、断开与快速聊天。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct OpenClawRemoteWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OpenClawRemoteWidgetEntry

    var body: some View {
        switch self.family {
        case .systemSmall:
            self.smallView
        case .systemMedium:
            self.mediumView
        case .accessoryRectangular:
            self.accessoryView
        default:
            self.smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            self.statusHeader
            self.capabilityRow
            Spacer()
            HStack(spacing: 8) {
                self.connectToggleButton
                Button(intent: OpenChatIntent()) {
                    Label("Chat", systemImage: "text.bubble")
                        .font(.caption2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                self.statusHeader
                self.capabilityRow
                if let address = self.entry.snapshot.gatewayRemoteAddress, !address.isEmpty {
                    Text(address)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if self.entry.snapshot.pairingPaused {
                    Text("Pairing pending (/pair approve)")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
                if let lastError = self.entry.snapshot.lastError, !lastError.isEmpty {
                    Text(lastError)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }
            Spacer()
            VStack(spacing: 8) {
                self.connectToggleButton
                Button(intent: OpenChatIntent()) {
                    Label("Open Chat", systemImage: "text.bubble.fill")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var accessoryView: some View {
        VStack(alignment: .leading, spacing: 4) {
            self.statusHeader
            self.capabilityRow
            HStack(spacing: 6) {
                self.connectToggleButton
                Button(intent: OpenChatIntent()) {
                    Image(systemName: "text.bubble")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var statusHeader: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(self.stateColor)
                .frame(width: 8, height: 8)
            Text(self.statusTitle)
                .font(.caption.weight(.semibold))
        }
    }

    private var capabilityRow: some View {
        HStack(spacing: 8) {
            Label(
                self.entry.snapshot.talkEnabled ? "Talk On" : "Talk Off",
                systemImage: self.entry.snapshot.talkEnabled ? "waveform.circle.fill" : "waveform.circle")
            .foregroundStyle(self.entry.snapshot.talkEnabled ? .primary : .secondary)
            Label(
                self.entry.snapshot.voiceWakeEnabled ? "Wake On" : "Wake Off",
                systemImage: self.entry.snapshot.voiceWakeEnabled ? "mic.fill" : "mic.slash")
            .foregroundStyle(self.entry.snapshot.voiceWakeEnabled ? .primary : .secondary)
        }
        .font(.caption2)
        .lineLimit(1)
    }

    private var connectToggleButton: some View {
        Group {
            if self.entry.snapshot.gatewayState == .connected {
                Button(intent: DisconnectActionIntent()) {
                    Label("Disconnect", systemImage: "bolt.slash")
                }
            } else {
                Button(intent: ConnectActionIntent()) {
                    Label("Connect", systemImage: "bolt.fill")
                }
            }
        }
        .buttonStyle(.bordered)
        .disabled(!self.entry.snapshot.canConnect && self.entry.snapshot.gatewayState != .connected)
    }

    private var statusTitle: String {
        switch self.entry.snapshot.gatewayState {
        case .connected:
            return "Connected"
        case .connecting:
            return "Connecting"
        case .error:
            return "Error"
        case .offline:
            return "Offline"
        }
    }

    private var stateColor: Color {
        switch self.entry.snapshot.gatewayState {
        case .connected:
            return .green
        case .connecting:
            return .yellow
        case .error:
            return .red
        case .offline:
            return .gray
        }
    }
}

struct ConnectActionIntent: AppIntent {
    static let title: LocalizedStringResource = "Connect Gateway"
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        _ = OpenClawRemoteSharedStore.enqueueWidgetAction(.connect)
        return .result()
    }
}

struct DisconnectActionIntent: AppIntent {
    static let title: LocalizedStringResource = "Disconnect Gateway"
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        _ = OpenClawRemoteSharedStore.enqueueWidgetAction(.disconnect)
        return .result()
    }
}

struct OpenChatIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Chat"
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        _ = OpenClawRemoteSharedStore.enqueueWidgetAction(.openChat)
        return .result()
    }
}

@main
struct OpenClawWidgetBundle: WidgetBundle {
    var body: some Widget {
        OpenClawRemoteControlWidget()
    }
}
