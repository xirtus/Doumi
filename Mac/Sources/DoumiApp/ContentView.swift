import Foundation
import SwiftUI
import AppKit
import DoumiCore

struct ContentView: View {
    @Environment(AppState.self) private var state
    @State private var selection: SidebarItem? = nil
    @State private var ruleSearch = ""
    @State private var pendingSelection: SidebarItem? = nil
    @State private var showUnsavedSettingsAlert = false
    @State private var showRuleEditor = false

    enum SidebarItem: Hashable {
        case watcher(UUID)
        case presets
        case activity
        case settings
    }

    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(
            get: { selection },
            set: { newValue in
                if selection == .settings && state.pendingSettingsChanges && newValue != .settings {
                    pendingSelection = newValue
                    showUnsavedSettingsAlert = true
                } else {
                    selection = newValue
                    if case .watcher(let id) = newValue {
                        state.selectedWatcherID = id
                    }
                }
            }
        )
    }

    private var isViewingWatcher: Bool {
        if case .watcher = selection { return true }
        return false
    }

    private var activeWatcher: WatcherConfig? {
        if case .watcher(let id) = selection {
            return state.config.watch.first(where: { $0.id == id })
        }
        return state.selectedWatcher ?? state.config.watch.first
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: sidebarSelection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            detailView
                .overlay(alignment: .bottom) {
                    if let toast = state.statusToast {
                        toastBanner(toast)
                            .padding(.bottom, 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.statusToast)
        }
        .frame(minWidth: 840, minHeight: 560)
        .onAppear {
            syncInitialSelection()
        }
        .onChange(of: state.selectedWatcherID) { _, newID in
            guard let newID else {
                if case .watcher = selection {
                    selection = state.config.watch.first.map { .watcher($0.id) }
                }
                return
            }
            // Keep sidebar highlight synced when watching folders change (add/remove/starter pack)
            if selection == nil || isViewingWatcher {
                selection = .watcher(newID)
            }
        }
        .onChange(of: state.config.watch.map(\.id)) { _, ids in
            if case .watcher(let currentID) = selection, !ids.contains(currentID) {
                if let fallback = state.selectedWatcherID, ids.contains(fallback) {
                    selection = .watcher(fallback)
                } else if let first = ids.first {
                    selection = .watcher(first)
                    state.selectedWatcherID = first
                } else {
                    selection = nil
                    state.selectedWatcherID = nil
                }
            } else if selection == nil, let first = state.selectedWatcherID ?? ids.first {
                selection = .watcher(first)
                state.selectedWatcherID = first
            }
        }
        .sheet(isPresented: $showRuleEditor) {
            RuleEditorView(initialFolderPath: activeWatcher?.path) { folderPath, rule in
                state.addRule(rule, toFolderPath: folderPath)
            }
            .environment(state)
        }
        .alert("Unsaved Settings", isPresented: $showUnsavedSettingsAlert) {
            Button("Save & Continue") {
                state.applyPendingSettings()
                selection = pendingSelection
                if case .watcher(let id) = pendingSelection {
                    state.selectedWatcherID = id
                }
                pendingSelection = nil
            }
            Button("Discard & Continue", role: .destructive) {
                state.discardPendingSettings()
                selection = pendingSelection
                if case .watcher(let id) = pendingSelection {
                    state.selectedWatcherID = id
                }
                pendingSelection = nil
            }
            Button("Stay", role: .cancel) {
                pendingSelection = nil
            }
        } message: {
            Text("You have unsaved changes to settings.")
        }
        .toolbar {
            ToolbarItem(id: "add-folder", placement: .navigation) {
                Button {
                    state.promptAddFolder()
                } label: {
                    Label("Add Folder", systemImage: "plus.rectangle.on.folder")
                }
                .help("Add a new folder to watch")
            }

            ToolbarItem(id: "new-rule", placement: .navigation) {
                Button {
                    showRuleEditor = true
                } label: {
                    Label("New Rule", systemImage: "plus.square.on.square")
                }
                .help("Create a new rule")
            }

            ToolbarItem(id: "run-now", placement: .primaryAction) {
                Menu {
                    Button("Run on Current Folder") {
                        state.runNow(watcher: activeWatcher)
                    }
                    .disabled(activeWatcher == nil)
                    Button("Run on All Folders") {
                        state.runNow()
                    }
                    .disabled(state.config.watch.isEmpty)
                } label: {
                    Label("Run", systemImage: "play.fill")
                }
                .menuIndicator(.visible)
                .help("Apply rules to existing files right now")
            }

            ToolbarItem(id: "pause", placement: .primaryAction) {
                Button {
                    if state.isRunning { state.stopWatching() } else { state.restart() }
                } label: {
                    Label(
                        state.isRunning ? "Pause Watching" : "Resume Watching",
                        systemImage: state.isRunning ? "pause.fill" : "play.fill"
                    )
                }
                .foregroundStyle(state.isRunning ? .orange : .green)
                .symbolEffect(.pulse, isActive: state.isRunning)
                .help(state.isRunning ? "Pause all rule watching" : "Resume watching")
            }

            ToolbarItem(id: "preview", placement: .primaryAction) {
                Toggle(isOn: Binding(
                    get: { state.previewMode },
                    set: { _ in state.togglePreviewMode() }
                )) {
                    Label("Preview Mode", systemImage: state.previewMode ? "eye.fill" : "eye")
                }
                .toggleStyle(.button)
                .tint(.indigo)
                .help(state.previewMode
                    ? "Preview mode ON — rules show what they'd do without moving files"
                    : "Preview mode OFF — rules execute normally")
            }

            ToolbarItem(id: "search", placement: .automatic) {
                if isViewingWatcher {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        TextField("Search rules", text: $ruleSearch)
                            .textFieldStyle(.plain)
                            .frame(width: 155)
                        if !ruleSearch.isEmpty {
                            Button {
                                ruleSearch = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.tertiary)
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.quinary)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }

            ToolbarItem(id: "edit-config", placement: .automatic) {
                Button { state.openConfigInEditor() } label: {
                    Label("Edit Config", systemImage: "doc.plaintext")
                }
                .help("Open config.yaml in default editor")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if state.previewMode {
                previewBanner
            }
        }
    }

    private func syncInitialSelection() {
        if selection == nil {
            if let id = state.selectedWatcherID ?? state.config.watch.first?.id {
                selection = .watcher(id)
                state.selectedWatcherID = id
            }
        }
    }

    // MARK: - Preview mode banner

    private var previewBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.fill")
                .foregroundStyle(.white)
            Text("Preview Mode — rules log what they'd do without modifying files")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.white)
            Spacer()
            Button("Turn Off") { state.togglePreviewMode() }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.white.opacity(0.18))
                .clipShape(Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.indigo.gradient)
    }

    // MARK: - Status toast banner

    private func toastBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 13))
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 4)
        .allowsHitTesting(false)
    }

    // MARK: - Detail view routing

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .watcher(let id):
            if let watcher = state.config.watch.first(where: { $0.id == id }) {
                WatcherDetailView(watcher: watcher, ruleSearch: ruleSearch)
            } else if let first = state.config.watch.first {
                WatcherDetailView(watcher: first, ruleSearch: ruleSearch)
            } else {
                EmptyStateView(onBrowsePresets: { selection = .presets })
            }
        case nil:
            if let watcher = state.selectedWatcher ?? state.config.watch.first {
                WatcherDetailView(watcher: watcher, ruleSearch: ruleSearch)
            } else {
                EmptyStateView(onBrowsePresets: { selection = .presets })
            }
        case .presets:
            RuleTemplatesView()
        case .activity:
            ActivityView()
        case .settings:
            SettingsView()
        }
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @Environment(AppState.self) private var state
    @Binding var selection: ContentView.SidebarItem?

    var body: some View {
        List(selection: $selection) {
            statusChip

            Section("Folders") {
                if state.config.watch.isEmpty {
                    Text("No folders yet")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.vertical, 4)
                } else {
                    ForEach(state.config.watch) { watcher in
                        WatcherRow(watcher: watcher)
                            .tag(ContentView.SidebarItem.watcher(watcher.id))
                            .contextMenu {
                                folderContextMenu(for: watcher)
                            }
                    }
                }
            }

            Section("Studio") {
                Label("Preset Packs", systemImage: "sparkles.rectangle.stack")
                    .tag(ContentView.SidebarItem.presets)

                HStack {
                    Label("Activity", systemImage: "list.bullet.rectangle.portrait")
                    Spacer()
                    if !state.activityLog.isEmpty {
                        Text("\(state.activityLog.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.quinary, in: Capsule())
                    }
                }
                .tag(ContentView.SidebarItem.activity)

                HStack {
                    Label("Settings", systemImage: "gearshape")
                    Spacer()
                    if !state.validationIssues.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
                .tag(ContentView.SidebarItem.settings)
            }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder
    private func folderContextMenu(for watcher: WatcherConfig) -> some View {
        Button {
            state.runNow(watcher: watcher)
        } label: {
            Label("Run Rules Now", systemImage: "play.fill")
        }

        Button {
            state.toggleFolderEnabled(watcher.id)
        } label: {
            Label(
                watcher.enabled ? "Pause Folder" : "Resume Folder",
                systemImage: watcher.enabled ? "pause.circle" : "play.circle"
            )
        }

        Button {
            state.toggleFolderRecursive(watcher.id)
        } label: {
            Label(
                watcher.recursive ? "Disable Recursive" : "Enable Recursive",
                systemImage: "arrow.triangle.branch"
            )
        }

        Button {
            let expanded = (watcher.path as NSString).expandingTildeInPath
            state.revealInFinder(URL(filePath: expanded))
        } label: {
            Label("Reveal in Finder", systemImage: "folder")
        }

        Divider()

        Button(role: .destructive) {
            state.removeFolder(watcher.id)
        } label: {
            Label("Remove Folder", systemImage: "trash")
        }
    }

    private var statusChip: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(0.2))
                    .frame(width: 16, height: 16)
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
            }
            Text(state.previewMode ? "Preview" : state.isRunning ? "Watching" : "Paused")
                .font(.caption)
                .foregroundStyle(statusColor)
                .fontWeight(state.previewMode ? .semibold : .medium)
            Spacer()
            if state.previewMode {
                Image(systemName: "eye.fill")
                    .font(.caption2)
                    .foregroundStyle(.indigo)
            }
        }
        .padding(.vertical, 3)
    }

    private var statusColor: Color {
        if state.previewMode { return .indigo }
        return state.isRunning ? .green : .secondary
    }
}

struct WatcherRow: View {
    let watcher: WatcherConfig

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: watcher.enabled ? "folder.fill" : "folder")
                    .foregroundStyle(watcher.enabled ? .blue : .secondary)
                    .imageScale(.medium)
                if watcher.recursive {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(2)
                        .background(Color.blue.opacity(watcher.enabled ? 0.9 : 0.4), in: Circle())
                        .offset(x: 4, y: 3)
                }
            }
            .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(watcher.name ?? shortPath(watcher.path))
                        .font(.body)
                        .lineLimit(1)
                        .foregroundStyle(watcher.enabled ? .primary : .secondary)
                    if !watcher.enabled {
                        Text("Paused")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(.quinary, in: Capsule())
                    }
                }
                Text("\(watcher.rules.filter(\.enabled).count)/\(watcher.rules.count) active  ·  \(shortPath(watcher.path))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .opacity(watcher.enabled ? 1 : 0.72)
    }

    private func shortPath(_ p: String) -> String {
        p.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    }
}

// MARK: - Quick Start Empty State

struct EmptyStateView: View {
    @Environment(AppState.self) private var state
    var onBrowsePresets: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.indigo.opacity(0.18), .blue.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 92, height: 92)
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.indigo.gradient)
            }

            VStack(spacing: 8) {
                Text("Keep Your Mac Effortlessly Tidy")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Start in one click with curated rules for Downloads, Desktop, and Screenshots — or add your own custom folder.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            HStack(spacing: 10) {
                quickFeaturePill("Screenshots", icon: "camera.viewfinder", color: .purple)
                quickFeaturePill("Installers", icon: "shippingbox", color: .orange)
                quickFeaturePill("Receipts & PDFs", icon: "doc.text", color: .green)
                quickFeaturePill("Auto-Cleanup", icon: "sparkles", color: .blue)
            }

            VStack(spacing: 12) {
                Button {
                    state.applyStarterPack()
                } label: {
                    Label("Apply Clean Mac Essentials Pack", systemImage: "wand.and.stars")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .controlSize(.large)

                HStack(spacing: 10) {
                    Button {
                        onBrowsePresets()
                    } label: {
                        Label("Browse Preset Packs", systemImage: "sparkles.rectangle.stack")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)

                    Button {
                        state.promptAddFolder()
                    } label: {
                        Label("Add Custom Folder", systemImage: "plus.rectangle.on.folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private func quickFeaturePill(_ title: String, icon: String, color: Color) -> some View {
        Label(title, systemImage: icon)
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.1), in: Capsule())
    }
}
