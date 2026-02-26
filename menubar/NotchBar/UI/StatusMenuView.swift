import SwiftUI

struct StatusMenuView: View {
    let speedText: String
    let averageText: String
    let stateText: String
    let lastErrorText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(speedText)
                .font(.headline)
            Text("10s Avg: \(averageText)")
                .foregroundStyle(.secondary)
            Text("State: \(stateText)")
                .foregroundStyle(.secondary)
            if let lastErrorText, !lastErrorText.isEmpty {
                Text(lastErrorText)
                    .foregroundStyle(.red)
                    .font(.caption)
            }
        }
        .padding(12)
    }
}
