import SwiftUI

struct SettingsView: View {
    @ObservedObject var settingsStore: SettingsStore
    @ObservedObject var permissionCoordinator: PermissionCoordinator

    @State private var pinnedIDsText = ""

    var body: some View {
        Form {
            Section("Menu Bar") {
                LabeledContent("Accessibility Permission") {
                    Text(permissionCoordinator.isAccessibilityTrusted ? "Granted" : "Not Granted")
                }
                if !permissionCoordinator.isAccessibilityTrusted {
                    Button("Request Permission") {
                        permissionCoordinator.requestAccessibilityIfNeeded()
                    }
                }
                HStack {
                    Text("Safety Margin")
                    Slider(value: $settingsStore.safetyMargin, in: 0...48, step: 1)
                    Text("\(Int(settingsStore.safetyMargin))")
                        .frame(width: 34)
                }
                HStack {
                    Text("Left Reserved Width")
                    Slider(value: $settingsStore.leftMenuReservedWidth, in: 220...760, step: 10)
                    Text("\(Int(settingsStore.leftMenuReservedWidth))")
                        .frame(width: 48)
                }
                TextField("Pinned Item IDs (comma separated)", text: $pinnedIDsText)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: pinnedIDsText) { value in
                        let values = value
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        settingsStore.pinnedItemIDs = Set(values)
                    }
            }

            Section("Network Speed") {
                Picker("Display Unit", selection: $settingsStore.speedUnit) {
                    ForEach(SpeedUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                HStack {
                    Text("Refresh Interval")
                    Slider(value: $settingsStore.speedRefreshInterval, in: 0.5...2.0, step: 0.5)
                    Text(String(format: "%.1fs", settingsStore.speedRefreshInterval))
                        .frame(width: 52)
                }
            }

            Section("App") {
                Toggle("Launch at Login", isOn: $settingsStore.isLaunchAtLoginEnabled)
            }
        }
        .padding(14)
        .frame(width: 520)
        .onAppear {
            pinnedIDsText = settingsStore.pinnedItemIDs.sorted().joined(separator: ",")
        }
    }
}
