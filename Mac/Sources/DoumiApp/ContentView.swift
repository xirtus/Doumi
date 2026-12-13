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

    enum SidebarItem: Hashable { case watcher(UUID), presets, activity, settings }

    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(get: { selection }, set: { next in
            if selection == .settings && state.pendingSettingsChanges && next != .settings {
                pendingSelection = next; showUnsavedSettingsAlert = true
            } else {
                selection = next; if case .watcher(let id) = next { state.selectedWatcherID = id }
            }
        })
    }

    private var isViewingWatcher: Bool { if case .watcher = selection { true } else { false } }
    private var activeWatcher: WatcherConfig? {
        if case .watcher(let id) = selection { return state.config.watch.first { $0.id == id } }
        return state.selectedWatcher ?? state.config.watch.first
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: sidebarSelection).navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            detailView.overlay(alignment: .bottom) {
                if let toast = state.statusToast {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 13))
                        Text(toast).font(.system(size: 12, weight: .medium)).lineLimit(2)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9).background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 4).allowsHitTesting(false)
                    .padding(.bottom, 16).transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }.animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.statusToast)
        }
        .frame(minWidth: 840, minHeight: 560)
        .onAppear {
            if selection == nil, let id = state.selectedWatcherID ?? state.config.watch.first?.id { selection = .watcher(id); state.selectedWatcherID = id }
        }
        .onChange(of: state.selectedWatcherID) { _, newID in
            guard let newID else { if case .watcher = selection { selection = state.config.watch.first.map { .watcher($0.id) } }; return }
            if selection == nil || isViewingWatcher { selection = .watcher(newID) }
        }
        .onChange(of: state.config.watch.map(\.id)) { _, ids in
            if case .watcher(let cur) = selection, !ids.contains(cur) {
                if let fb = state.selectedWatcherID, ids.contains(fb) { selection = .watcher(fb) }
                else if let first = ids.first { selection = .watcher(first); state.selectedWatcherID = first }
                else { selection = nil; state.selectedWatcherID = nil }
            } else if selection == nil, let first = state.selectedWatcherID ?? ids.first { selection = .watcher(first); state.selectedWatcherID = first }
        }
        .sheet(isPresented: $showRuleEditor) {
            RuleEditorView(initialFolderPath: activeWatcher?.path) { state.addRule($1, toFolderPath: $0) }.environment(state)
        }
        .alert("Unsaved Settings", isPresented: $showUnsavedSettingsAlert) {
            Button("Save & Continue") { state.applyPendingSettings(); commitPending() }
            Button("Discard & Continue", role: .destructive) { state.discardPendingSettings(); commitPending() }
            Button("Stay", role: .cancel) { pendingSelection = nil }
        } message: { Text("You have unsaved changes to settings.") }
        .toolbar { toolbarItems }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if state.isSnoozed { topBanner("Snoozed \(state.snoozeRemainingLabel ?? "") — watching resumes automatically", "moon.zzz.fill", .orange, "Resume") { state.cancelSnooze() } }
                if state.previewMode { topBanner("Preview Mode — rules log what they'd do without modifying files", "eye.fill", .indigo, "Turn Off") { state.togglePreviewMode() } }
            }
        }
    }

    private func commitPending() {
        selection = pendingSelection; if case .watcher(let id) = pendingSelection { state.selectedWatcherID = id }; pendingSelection = nil
    }

    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
        ToolbarItem(id: "add-folder", placement: .navigation) { Button { state.promptAddFolder() } label: { Label("Add Folder", systemImage: "plus.rectangle.on.folder") } }
        ToolbarItem(id: "new-rule", placement: .navigation) { Button { showRuleEditor = true } label: { Label("New Rule", systemImage: "plus.square.on.square") } }
        ToolbarItem(id: "run-now", placement: .primaryAction) {
            Menu {
                Button("Run on Current Folder") { state.runNow(watcher: activeWatcher) }.disabled(activeWatcher == nil)
                Button("Run on All Folders") { state.runNow() }.disabled(state.config.watch.isEmpty)
            } label: { Label("Run", systemImage: "play.fill") }.menuIndicator(.visible)
        }
        ToolbarItem(id: "pause", placement: .primaryAction) {
            Button {
                if state.isSnoozed { state.cancelSnooze() } else if state.isRunning { state.stopWatching() } else { state.restart() }
            } label: {
                Label(state.isSnoozed ? "Resume from Snooze" : (state.isRunning ? "Pause Watching" : "Resume Watching"), systemImage: state.isRunning ? "pause.fill" : "play.fill")
            }.foregroundStyle(state.isSnoozed || state.isRunning ? .orange : .green).symbolEffect(.pulse, isActive: state.isRunning)
        }
        ToolbarItem(id: "preview", placement: .primaryAction) {
            Toggle(isOn: Binding(get: { state.previewMode }, set: { _ in state.togglePreviewMode() })) { Label("Preview Mode", systemImage: state.previewMode ? "eye.fill" : "eye") }
                .toggleStyle(.button).tint(.indigo)
        }
        ToolbarItem(id: "search", placement: .automatic) {
            if isViewingWatcher {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                    TextField("Search rules", text: $ruleSearch).textFieldStyle(.plain).frame(width: 155)
                    if !ruleSearch.isEmpty { Button { ruleSearch = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary).font(.caption) }.buttonStyle(.plain) }
                }.padding(.horizontal, 8).padding(.vertical, 5).background(.quinary, in: RoundedRectangle(cornerRadius: 7))
            }
        }
        ToolbarItem(id: "edit-config", placement: .automatic) { Button { state.openConfigInEditor() } label: { Label("Edit Config", systemImage: "doc.plaintext") } }
    }

    private func topBanner(_ text: String, _ icon: String, _ color: Color, _ btn: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.white); Text(text).font(.caption.weight(.medium)).foregroundStyle(.white); Spacer()
            Button(btn, action: action).buttonStyle(.plain).font(.caption).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 3).background(.white.opacity(0.2), in: Capsule())
        }.padding(.horizontal, 14).padding(.vertical, 7).background(color.gradient)
    }

    @ViewBuilder private var detailView: some View {
        switch selection {
        case .watcher(let id):
            if let w = state.config.watch.first(where: { $0.id == id }) ?? state.config.watch.first { WatcherDetailView(watcher: w, ruleSearch: ruleSearch) }
            else { EmptyStateView(onBrowsePresets: { selection = .presets }) }
        case nil:
            if let w = state.selectedWatcher ?? state.config.watch.first { WatcherDetailView(watcher: w, ruleSearch: ruleSearch) }
            else { EmptyStateView(onBrowsePresets: { selection = .presets }) }
        case .presets: RuleTemplatesView()
        case .activity: ActivityView()
        case .settings: SettingsView()
        }
    }
}

struct SidebarView: View {
    @Environment(AppState.self) private var state
    @Binding var selection: ContentView.SidebarItem?

    private var statusColor: Color { state.isSnoozed ? .orange : (state.previewMode ? .indigo : (state.isRunning ? .green : .secondary)) }
    private var statusText: String {
        if state.isSnoozed { return state.snoozeRemainingLabel.map { "Snoozed (\($0))" } ?? "Snoozed" }
        return state.previewMode ? "Preview" : (state.isRunning ? "Watching" : "Paused")
    }

    var body: some View {
        List(selection: $selection) {
            HStack(spacing: 6) {
                ZStack { Circle().fill(statusColor.opacity(0.2)).frame(width: 16, height: 16); Circle().fill(statusColor).frame(width: 7, height: 7) }
                Text(statusText).font(.caption.weight(.medium)).foregroundStyle(statusColor).lineLimit(1); Spacer()
                if state.todayOrganizedCount > 0 { badge("\(state.todayOrganizedCount) today") }
            }.padding(.vertical, 3)

            Section("Folders") {
                if state.config.watch.isEmpty { Text("No folders yet").font(.caption).foregroundStyle(.tertiary).padding(.vertical, 4) }
                else {
                    ForEach(state.config.watch) { w in
                        watcherRow(w).tag(ContentView.SidebarItem.watcher(w.id)).contextMenu {
                            Button { state.runNow(watcher: w) } label: { Label("Run Rules Now", systemImage: "play.fill") }
                            Button { state.toggleFolderEnabled(w.id) } label: { Label(w.enabled ? "Pause Folder" : "Resume Folder", systemImage: w.enabled ? "pause.circle" : "play.circle") }
                            Button { state.toggleFolderRecursive(w.id) } label: { Label(w.recursive ? "Disable Recursive" : "Enable Recursive", systemImage: "arrow.triangle.branch") }
                            Button { state.revealInFinder(URL(filePath: (w.path as NSString).expandingTildeInPath)) } label: { Label("Reveal in Finder", systemImage: "folder") }
                            Divider()
                            Button(role: .destructive) { state.removeFolder(w.id) } label: { Label("Remove Folder", systemImage: "trash") }
                        }
                    }
                }
            }
            Section("Studio") {
                Label("Preset Packs", systemImage: "sparkles.rectangle.stack").tag(ContentView.SidebarItem.presets)
                HStack { Label("Activity", systemImage: "list.bullet.rectangle.portrait"); Spacer(); if !state.activityLog.isEmpty { badge("\(state.activityLog.count)") } }
                    .tag(ContentView.SidebarItem.activity)
                HStack { Label("Settings", systemImage: "gearshape"); Spacer(); if !state.validationIssues.isEmpty { Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange) } }
                    .tag(ContentView.SidebarItem.settings)
            }
        }.listStyle(.sidebar)
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.vertical, 1).background(.quinary, in: Capsule())
    }

    private func watcherRow(_ w: WatcherConfig) -> some View {
        HStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: w.enabled ? "folder.fill" : "folder").foregroundStyle(w.enabled ? .blue : .secondary)
                if w.recursive {
                    Image(systemName: "arrow.triangle.branch").font(.system(size: 7, weight: .bold)).foregroundStyle(.white)
                        .padding(2).background(Color.blue.opacity(w.enabled ? 0.9 : 0.4), in: Circle()).offset(x: 4, y: 3)
                }
            }.frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(w.name ?? RulePresentation.shortPath(w.path)).lineLimit(1).foregroundStyle(w.enabled ? .primary : .secondary)
                    if !w.enabled { Text("Paused").font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary).padding(.horizontal, 4).padding(.vertical, 1).background(.quinary, in: Capsule()) }
                }
                Text("\(w.rules.filter(\.enabled).count)/\(w.rules.count) active · \(RulePresentation.shortPath(w.path))").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }.padding(.vertical, 2).opacity(w.enabled ? 1 : 0.72)
    }
}

struct EmptyStateView: View {
    @Environment(AppState.self) private var state
    var onBrowsePresets: () -> Void = {}
    var body: some View {
        VStack(spacing: 0) {
            QuickRuleBar(defaultFolder: "~/Downloads")
            VStack(spacing: 18) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.indigo.opacity(0.18), .blue.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 84, height: 84)
                    Image(systemName: "sparkles.rectangle.stack.fill").font(.system(size: 36)).foregroundStyle(.indigo.gradient)
                }
                Text("Keep Your Mac Effortlessly Tidy").font(.title2.weight(.semibold))
                Text("Start in one click with curated rules for Downloads, Desktop, and Screenshots — or type a Quick Rule above.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                HStack(spacing: 8) {
                    ForEach([("Screenshots", "camera.viewfinder", Color.purple), ("Installers", "shippingbox", .orange),
                             ("Receipts & PDFs", "doc.text", .green), ("Auto-Cleanup", "sparkles", .blue)], id: \.0) { t, i, c in
                        Label(t, systemImage: i).font(.caption.weight(.medium)).foregroundStyle(c).padding(.horizontal, 10).padding(.vertical, 5).background(c.opacity(0.1), in: Capsule())
                    }
                }
                Button { state.applyStarterPack() } label: {
                    Label("Apply Clean Mac Essentials Pack", systemImage: "wand.and.stars").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 3)
                }.buttonStyle(.borderedProminent).tint(.indigo).controlSize(.large)
                HStack(spacing: 10) {
                    Button { onBrowsePresets() } label: { Label("Browse Preset Packs", systemImage: "sparkles.rectangle.stack") }.buttonStyle(.bordered)
                    Button { state.promptAddFolder() } label: { Label("Add Custom Folder", systemImage: "plus.rectangle.on.folder") }.buttonStyle(.bordered)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(36)
        }
    }
}
