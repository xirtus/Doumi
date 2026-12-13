import SwiftUI
import Foundation
import DoumiCore

struct SettingsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Form { configFileSection; daemonSection; trashSection; launchAgentSection; aboutSection }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .onAppear { state.loadPendingSettings(); state.refreshLaunchAgentStatus() }
            .toolbar {
                if state.pendingSettingsChanges {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("Revert") { state.discardPendingSettings() }.buttonStyle(.bordered)
                        Button("Apply") { state.applyPendingSettings() }.buttonStyle(.borderedProminent)
                    }
                }
            }
    }

    private var configFileSection: some View {
        Section("Config File") {
            LabeledContent("Location") {
                HStack(spacing: 6) {
                    Text(RulePresentation.shortPath(state.configURL.path))
                        .font(.caption).foregroundStyle(.secondary).monospaced().lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Edit") { state.openConfigInEditor() }.buttonStyle(.bordered)
                    Button("Reload") { state.restart() }.buttonStyle(.bordered)
                }
            }
            LabeledContent("Hot-Reload") {
                HStack(spacing: 6) {
                    Circle().fill(state.configHotReloadActive ? Color.green : Color.secondary.opacity(0.4)).frame(width: 8, height: 8)
                    Text(state.configHotReloadActive ? "Config Hot-Reload: Active" : "Config Hot-Reload: Inactive")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let err = state.errorMessage { Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.caption) }
            if !state.validationIssues.isEmpty {
                let errs = state.validationIssues.filter { $0.severity == .error }.count
                let warns = state.validationIssues.filter { $0.severity == .warning }.count
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("Validation").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        if errs > 0 { badge("\(errs) error\(errs == 1 ? "" : "s")", "xmark.octagon.fill", .red) }
                        if warns > 0 { badge("\(warns) warning\(warns == 1 ? "" : "s")", "exclamationmark.triangle.fill", .orange) }
                    }
                    ForEach(state.validationIssues) { issue in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: issue.severity == .error ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.caption).foregroundStyle(issue.severity == .error ? .red : .orange).padding(.top, 1)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(issue.context).font(.caption.weight(.medium))
                                Text(issue.message).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.padding(.vertical, 2)
            } else if state.errorMessage == nil && !state.config.watch.isEmpty {
                Label("Configuration valid", systemImage: "checkmark.seal.fill").font(.caption).foregroundStyle(.green)
            }
        }
    }

    private var daemonSection: some View {
        Section("Daemon") {
            LabeledContent("Status") {
                HStack(spacing: 6) {
                    Circle().fill(state.isSnoozed ? .orange : state.previewMode && state.isRunning ? .indigo : state.isRunning ? .green : .gray).frame(width: 8, height: 8)
                    Text(state.isSnoozed ? "Snoozed (\(state.snoozeRemainingLabel ?? "soon"))"
                         : state.isRunning ? "Watching \(state.config.watch.filter(\.enabled).count) folder(s)" : "Stopped").foregroundStyle(.secondary)
                    Spacer()
                    Button(state.isRunning ? "Stop" : "Start") { if state.isRunning { state.stopWatching() } else { state.restart() } }.buttonStyle(.bordered)
                }
            }
            LabeledContent("Menu Bar Mode") { Label("Runs silently in the top-right menu bar with no Dock icon", systemImage: "menubar.rectangle").font(.caption).foregroundStyle(.secondary) }
            LabeledContent("Log Level") {
                Picker("", selection: pending(\.pendingLogLevel)) { ForEach(LogLevel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }.frame(width: 120)
            }
            LabeledContent("Dry Run") { Toggle("", isOn: pending(\.pendingDryRun)).help("Preview mode — log actions without touching files") }
            VStack(alignment: .leading, spacing: 2) {
                LabeledContent("Ignore in-progress downloads") { Toggle("", isOn: pending(\.pendingIgnoreInProgress)) }
                Text("Skips .crdownload, .download, .part, .tmp, and Office temp files").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var trashSection: some View {
        Section {
            LabeledContent("Scheduled Deletion") { Toggle("", isOn: pending(\.pendingTrash.scheduledDeletion)) }
            if state.pendingTrash.scheduledDeletion {
                LabeledContent("Delete After") {
                    HStack(spacing: 8) {
                        Stepper("", value: pending(\.pendingTrash.deleteAfterDays), in: 1...365).labelsHidden()
                        Text("\(state.pendingTrash.deleteAfterDays) day\(state.pendingTrash.deleteAfterDays == 1 ? "" : "s")").frame(width: 60, alignment: .leading).foregroundStyle(.secondary)
                    }
                }
            }
            LabeledContent("Size-Based Deletion") { Toggle("", isOn: pending(\.pendingTrash.sizeBasedDeletion)) }
            if state.pendingTrash.sizeBasedDeletion {
                LabeledContent("Max Trash Size") {
                    HStack(spacing: 8) {
                        Stepper("", value: pending(\.pendingTrash.maxSizeMB), in: 100...102400, step: 100).labelsHidden()
                        Text(state.pendingTrash.maxSizeMB >= 1024 ? String(format: "%.1f GB", Double(state.pendingTrash.maxSizeMB) / 1024) : "\(state.pendingTrash.maxSizeMB) MB")
                            .frame(width: 70, alignment: .leading).foregroundStyle(.secondary)
                    }
                }
            }
            if state.pendingTrash.scheduledDeletion || state.pendingTrash.sizeBasedDeletion {
                Button("Check Trash Now") { state.applyPendingSettings(); state.checkAndCleanTrash() }.buttonStyle(.bordered)
            }
        } header: { Label("Trash Management", systemImage: "trash") } footer: {
            Text("Doumi checks the Trash hourly while running. Items are permanently deleted.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var launchAgentSection: some View {
        Section("LaunchAgent") {
            LabeledContent("Auto-start at login") {
                HStack(spacing: 8) {
                    Circle().fill(state.launchAgentInstalled ? Color.green : Color.secondary.opacity(0.4)).frame(width: 8, height: 8)
                    Text(state.launchAgentInstalled ? "Installed" : "Not installed").foregroundStyle(.secondary); Spacer()
                    if state.launchAgentInstalled { Button("Remove") { state.uninstallLaunchAgent() }.buttonStyle(.bordered).foregroundStyle(.red) }
                    else { Button("Install") { state.installLaunchAgent() }.buttonStyle(.borderedProminent) }
                }
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: "0.3.0")
            LabeledContent("License", value: "GPL 3.0")
            LabeledContent("Source") { Link("github.com/xirtus/doumi", destination: URL(string: "https://github.com/xirtus/doumi")!) }
        }
    }

    private func pending<T>(_ kp: ReferenceWritableKeyPath<AppState, T>) -> Binding<T> {
        Binding(get: { state[keyPath: kp] }, set: { state[keyPath: kp] = $0; state.pendingSettingsChanges = true })
    }
    private func badge(_ text: String, _ icon: String, _ color: Color) -> some View {
        Label(text, systemImage: icon).font(.caption2.weight(.medium)).foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(color.opacity(0.12)))
    }
}
