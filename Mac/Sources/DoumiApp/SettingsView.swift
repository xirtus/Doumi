import SwiftUI
import Foundation
import DoumiCore

struct SettingsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Form {
            configFileSection
            daemonSection
            trashSection
            launchAgentSection
            aboutSection
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .onAppear {
            state.loadPendingSettings()
            state.refreshLaunchAgentStatus()
        }
        .toolbar {
            if state.pendingSettingsChanges {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Revert") { state.discardPendingSettings() }
                        .buttonStyle(.bordered)
                    Button("Apply") { state.applyPendingSettings() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Sections

    private var configFileSection: some View {
        Section("Config File") {
            LabeledContent("Location") {
                HStack(spacing: 6) {
                    Text(state.configURL.path.replacingOccurrences(
                        of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospaced()
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Edit") { state.openConfigInEditor() }
                        .buttonStyle(.bordered)
                    Button("Reload") { state.restart() }
                        .buttonStyle(.bordered)
                }
            }

            if let err = state.errorMessage {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            if !state.validationIssues.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    let errorCount = state.validationIssues.filter { $0.severity == .error }.count
                    let warningCount = state.validationIssues.filter { $0.severity == .warning }.count

                    HStack(spacing: 8) {
                        Text("Validation")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if errorCount > 0 {
                            Label("\(errorCount) error\(errorCount == 1 ? "" : "s")", systemImage: "xmark.octagon.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.red.opacity(0.12)))
                        }
                        if warningCount > 0 {
                            Label("\(warningCount) warning\(warningCount == 1 ? "" : "s")", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.orange.opacity(0.14)))
                        }
                    }

                    ForEach(state.validationIssues) { issue in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: issue.severity == .error
                                  ? "xmark.circle.fill"
                                  : "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(issue.severity == .error ? .red : .orange)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(issue.context)
                                    .font(.caption.weight(.medium))
                                Text(issue.message)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            } else if state.errorMessage == nil && !state.config.watch.isEmpty {
                Label("Configuration valid", systemImage: "checkmark.seal.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }

    private var daemonSection: some View {
        Section("Daemon") {
            LabeledContent("Status") {
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.previewMode && state.isRunning
                              ? Color.indigo
                              : state.isRunning ? Color.green : Color.gray)
                        .frame(width: 8, height: 8)
                    Text(state.isRunning
                         ? "Watching \(state.config.watch.filter(\.enabled).count) folder(s)"
                         : "Stopped")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(state.isRunning ? "Stop" : "Start") {
                        if state.isRunning { state.stopWatching() } else { state.restart() }
                    }
                    .buttonStyle(.bordered)
                }
            }

            LabeledContent("Menu Bar Mode") {
                HStack(spacing: 6) {
                    Image(systemName: "menubar.rectangle")
                        .foregroundStyle(.indigo)
                    Text("Runs silently in the top-right menu bar with no Dock icon")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            LabeledContent("Log Level") {
                Picker("", selection: Binding(
                    get: { state.pendingLogLevel },
                    set: { state.pendingLogLevel = $0; state.pendingSettingsChanges = true }
                )) {
                    ForEach(LogLevel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .frame(width: 120)
            }

            LabeledContent("Dry Run") {
                Toggle("", isOn: Binding(
                    get: { state.pendingDryRun },
                    set: { state.pendingDryRun = $0; state.pendingSettingsChanges = true }
                ))
                .help("Preview mode — rules log what they'd do but don't act on files")
            }

            VStack(alignment: .leading, spacing: 3) {
                LabeledContent("Ignore in-progress downloads") {
                    Toggle("", isOn: Binding(
                        get: { state.pendingIgnoreInProgress },
                        set: { state.pendingIgnoreInProgress = $0; state.pendingSettingsChanges = true }
                    ))
                }
                Text("Skips .crdownload, .download, .part, .tmp, and Office temp files")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var trashSection: some View {
        Section {
            LabeledContent("Scheduled Deletion") {
                Toggle("", isOn: Binding(
                    get: { state.pendingTrash.scheduledDeletion },
                    set: { state.pendingTrash.scheduledDeletion = $0; state.pendingSettingsChanges = true }
                ))
                .help("Automatically delete Trash items older than the specified number of days")
            }

            if state.pendingTrash.scheduledDeletion {
                LabeledContent("Delete After") {
                    HStack(spacing: 8) {
                        Stepper(value: Binding(
                            get: { state.pendingTrash.deleteAfterDays },
                            set: { state.pendingTrash.deleteAfterDays = $0; state.pendingSettingsChanges = true }
                        ), in: 1...365, step: 1) {
                            EmptyView()
                        }
                        Text("\(state.pendingTrash.deleteAfterDays) day\(state.pendingTrash.deleteAfterDays == 1 ? "" : "s")")
                            .frame(width: 60, alignment: .leading)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            LabeledContent("Size-Based Deletion") {
                Toggle("", isOn: Binding(
                    get: { state.pendingTrash.sizeBasedDeletion },
                    set: { state.pendingTrash.sizeBasedDeletion = $0; state.pendingSettingsChanges = true }
                ))
                .help("Automatically delete oldest Trash items when total size exceeds the limit")
            }

            if state.pendingTrash.sizeBasedDeletion {
                LabeledContent("Max Trash Size") {
                    HStack(spacing: 8) {
                        Stepper(value: Binding(
                            get: { state.pendingTrash.maxSizeMB },
                            set: { state.pendingTrash.maxSizeMB = $0; state.pendingSettingsChanges = true }
                        ), in: 100...102400, step: 100) {
                            EmptyView()
                        }
                        Text(formatMB(state.pendingTrash.maxSizeMB))
                            .frame(width: 70, alignment: .leading)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if state.pendingTrash.scheduledDeletion || state.pendingTrash.sizeBasedDeletion {
                Button("Check Trash Now") {
                    state.applyPendingSettings()
                    state.checkAndCleanTrash()
                }
                .buttonStyle(.bordered)
            }
        } header: {
            Label("Trash Management", systemImage: "trash")
        } footer: {
            Text("Doumi checks the Trash hourly when the app is running. Items are deleted permanently — this cannot be undone.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var launchAgentSection: some View {
        Section("LaunchAgent") {
            LabeledContent("Auto-start at login") {
                HStack(spacing: 8) {
                    Circle()
                        .fill(state.launchAgentInstalled ? Color.green : Color.secondary.opacity(0.4))
                        .frame(width: 8, height: 8)
                    Text(state.launchAgentInstalled ? "Installed" : "Not installed")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if state.launchAgentInstalled {
                        Button("Remove") { state.uninstallLaunchAgent() }
                            .buttonStyle(.bordered)
                            .foregroundStyle(.red)
                    } else {
                        Button("Install") { state.installLaunchAgent() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: "0.2.0")
            LabeledContent("License", value: "GPL 3.0")
            LabeledContent("Source") {
                Link("github.com/xirtus/doumi",
                     destination: URL(string: "https://github.com/xirtus/doumi")!)
            }
        }
    }

    // MARK: - Helpers

    private func formatMB(_ mb: Int) -> String {
        if mb >= 1024 { return String(format: "%.1f GB", Double(mb) / 1024) }
        return "\(mb) MB"
    }
}
