import Foundation
import AppKit
import Darwin
import Observation
import DoumiCore

struct ActivityItem: Identifiable, Sendable {
    let id: UUID
    let timestamp: Date
    let watcherName: String
    let ruleName: String
    let actionType: ActionType?
    let sourceURL: URL?
    let destinationURL: URL?
    let dryRun: Bool
    let succeeded: Bool
    let message: String
    let actionIcon: String
    var undone: Bool = false

    var canUndo: Bool {
        !undone && !dryRun && succeeded && (actionType == .move || actionType == .rename) && sourceURL != nil && destinationURL != nil
    }
}

@MainActor
@Observable
final class AppState {
    var config: DoumiConfig = .init()
    var isRunning = false
    var previewMode = false
    var activityLog: [ActivityItem] = []
    var configURL: URL = DoumiConfig.defaultConfigURL()
    var selectedWatcherID: UUID? = nil
    var errorMessage: String? = nil
    var validationIssues: [ValidationIssue] = []
    var launchAgentInstalled: Bool = false
    var statusToast: String? = nil

    var pendingDryRun: Bool = false
    var pendingLogLevel: LogLevel = .info
    var pendingIgnoreInProgress: Bool = true
    var pendingTrash: TrashSettings = .init()
    var pendingSettingsChanges: Bool = false

    var selectedWatcher: WatcherConfig? {
        get {
            guard let id = selectedWatcherID else { return config.watch.first }
            return config.watch.first(where: { $0.id == id }) ?? config.watch.first
        }
        set {
            selectedWatcherID = newValue?.id
        }
    }

    @ObservationIgnored private var engine: Engine?
    @ObservationIgnored private var fsWatcher: DirectoryWatcher?
    @ObservationIgnored private var trashTimer: Timer?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var userPaused: Bool = false

    init() {
        reloadConfig()
        setupLogSink()
        refreshLaunchAgentStatus()
        startWatching()
        scheduleTrashChecks()
    }

    // MARK: - Lifecycle & Watching

    func reloadConfig() {
        let previousPath = selectedWatcher?.path
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            // Fresh install / first run: leave config empty cleanly so onboarding appears.
            config = .init()
            selectedWatcherID = nil
            errorMessage = nil
            validationIssues = []
            Logger.level = config.global.logLevel
            loadPendingSettings()
            return
        }
        do {
            config = try DoumiConfig.load(from: configURL)
            errorMessage = nil
            validationIssues = config.validate()
            if let path = previousPath,
               let match = config.watch.first(where: { Self.pathsEqual($0.path, path) }) {
                selectedWatcherID = match.id
            } else {
                selectedWatcherID = config.watch.first?.id
            }
            Logger.level = config.global.logLevel
            loadPendingSettings()
        } catch {
            errorMessage = "Config error: \(error.localizedDescription)"
        }
    }

    func startWatching() {
        userPaused = false
        guard !isRunning, !config.watch.isEmpty else { return }
        let enabled = config.watch.filter(\.enabled)
        guard !enabled.isEmpty else { return }
        let eng = Engine(
            config: config,
            dryRun: previewMode || config.global.dryRun,
            onEvent: makeEventHandler()
        )
        engine = eng
        let fw = DirectoryWatcher(engine: eng, watchers: enabled)
        fsWatcher = fw
        fw.start()
        isRunning = true
    }

    func stopWatching() {
        userPaused = true
        let wasRunning = isRunning
        teardownWatcher()
        if wasRunning {
            Logger.info("Doumi stopped.")
        }
    }

    func restart() {
        teardownWatcher()
        userPaused = false
        reloadConfig()
        startWatching()
        scheduleTrashChecks()
    }

    func runNow(watcher: WatcherConfig? = nil) {
        let cfg = config
        let dry = previewMode || cfg.global.dryRun
        let watchers = watcher.map { [$0] } ?? cfg.watch.filter(\.enabled)
        guard !watchers.isEmpty else {
            showToast("No enabled folders to run")
            return
        }
        let handler = makeEventHandler()
        Task.detached(priority: .utility) {
            let eng = Engine(config: cfg, dryRun: dry, onEvent: handler)
            for w in watchers {
                eng.scanDirectory(watcher: w)
            }
        }
        if let w = watcher {
            let label = w.name ?? (w.path as NSString).lastPathComponent
            showToast(dry ? "Previewing \(label)…" : "Running rules for \(label)…")
        } else {
            let count = watchers.count
            showToast(dry
                ? "Previewing \(count) folder\(count == 1 ? "" : "s")…"
                : "Running rules on \(count) folder\(count == 1 ? "" : "s")…")
        }
    }

    func togglePreviewMode() {
        previewMode.toggle()
        syncWatcherIfActive()
        Logger.info(previewMode ? "Preview mode ON — rules will not execute" : "Preview mode OFF — rules active")
        showToast(previewMode ? "Preview Mode ON (dry run)" : "Preview Mode OFF")
    }

    func openConfigInEditor() {
        let url = configURL
        if !FileManager.default.fileExists(atPath: url.path) {
            if config.watch.isEmpty {
                createDefaultConfig()
            } else {
                try? saveConfig()
            }
        }
        NSWorkspace.shared.open(url)
    }

    func revealInFinder(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            let parent = url.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: parent.path) {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: parent.path)
            } else {
                showToast("Item no longer exists at \(url.lastPathComponent)")
            }
        }
    }

    func undoActivity(_ item: ActivityItem) {
        guard item.canUndo,
              let dest = item.destinationURL,
              let src = item.sourceURL else { return }
        do {
            try Engine.undoMove(from: dest, to: src)
            if let idx = activityLog.firstIndex(where: { $0.id == item.id }) {
                activityLog[idx].undone = true
            }
            showToast("Restored \(src.lastPathComponent)")
        } catch {
            errorMessage = "Could not undo: \(error.localizedDescription)"
            showToast("Undo failed: \(error.localizedDescription)")
        }
    }

    func clearActivity() {
        activityLog.removeAll()
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toastTask?.cancel()
        statusToast = message
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            if self?.statusToast == message {
                self?.statusToast = nil
            }
        }
    }

    // MARK: - Config Persistence

    func saveConfig() throws {
        let yaml = try config.toYAML()
        let dir = configURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try yaml.write(to: configURL, atomically: true, encoding: .utf8)
    }

    private func persistConfigAndSync(toast: String? = nil) {
        do {
            try saveConfig()
            errorMessage = nil
        } catch {
            errorMessage = "Could not save config: \(error.localizedDescription)"
        }
        validationIssues = config.validate()
        syncWatcherIfActive()
        if let toast {
            showToast(toast)
        }
    }

    private func teardownWatcher() {
        fsWatcher?.stop()
        fsWatcher = nil
        engine = nil
        isRunning = false
    }

    private func syncWatcherIfActive() {
        guard !userPaused else { return }
        teardownWatcher()
        startWatching()
    }

    // MARK: - Folder CRUD

    func promptAddFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder for Doumi to watch"
        panel.prompt = "Add Folder"
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in
                self?.addFolder(url: url)
            }
        }
    }

    func addFolder(url: URL) {
        let tilde = Self.abbreviateWithTilde(url.path)
        if let existing = config.watch.first(where: { Self.pathsEqual($0.path, tilde) }) {
            selectedWatcherID = existing.id
            showToast("Already watching \(existing.name ?? existing.path)")
            return
        }
        var watcher = WatcherConfig(path: tilde)
        watcher.name = url.lastPathComponent
        watcher.recursive = false
        watcher.enabled = true
        watcher.rules = []
        config.watch.append(watcher)
        selectedWatcherID = watcher.id
        persistConfigAndSync(toast: "Added \(watcher.name ?? watcher.path)")
    }

    func removeFolder(_ watcherID: UUID) {
        guard let idx = config.watch.firstIndex(where: { $0.id == watcherID }) else { return }
        let removedName = config.watch[idx].name ?? (config.watch[idx].path as NSString).lastPathComponent
        config.watch.remove(at: idx)
        if selectedWatcherID == watcherID {
            selectedWatcherID = config.watch.first?.id
        }
        persistConfigAndSync(toast: "Removed \(removedName)")
    }

    func toggleFolderEnabled(_ watcherID: UUID) {
        guard let idx = config.watch.firstIndex(where: { $0.id == watcherID }) else { return }
        config.watch[idx].enabled.toggle()
        let isEnabled = config.watch[idx].enabled
        let name = config.watch[idx].name ?? (config.watch[idx].path as NSString).lastPathComponent
        persistConfigAndSync(toast: isEnabled ? "Enabled \(name)" : "Paused \(name)")
    }

    func toggleFolderRecursive(_ watcherID: UUID) {
        guard let idx = config.watch.firstIndex(where: { $0.id == watcherID }) else { return }
        config.watch[idx].recursive.toggle()
        let rec = config.watch[idx].recursive
        let name = config.watch[idx].name ?? (config.watch[idx].path as NSString).lastPathComponent
        persistConfigAndSync(toast: rec ? "\(name): watching subfolders" : "\(name): top-level only")
    }

    // MARK: - Rule CRUD

    func addRule(_ rule: RuleConfig, toFolderPath folderPath: String) {
        let normalized = Self.abbreviateWithTilde(folderPath)
        if let wi = config.watch.firstIndex(where: { Self.pathsEqual($0.path, normalized) }) {
            config.watch[wi].rules.append(rule)
            selectedWatcherID = config.watch[wi].id
        } else {
            var watcher = WatcherConfig(path: normalized)
            let expanded = (normalized as NSString).expandingTildeInPath
            watcher.name = URL(filePath: expanded).lastPathComponent
            watcher.rules = [rule]
            config.watch.append(watcher)
            selectedWatcherID = watcher.id
        }
        persistConfigAndSync(toast: "Added rule \"\(rule.name ?? "Untitled")\"")
    }

    func updateRule(_ rule: RuleConfig, inWatcher watcherID: UUID) {
        guard let wi = config.watch.firstIndex(where: { $0.id == watcherID }),
              let ri = config.watch[wi].rules.firstIndex(where: { $0.id == rule.id }) else { return }
        config.watch[wi].rules[ri] = rule
        persistConfigAndSync(toast: "Updated rule \"\(rule.name ?? "Untitled")\"")
    }

    func deleteRule(_ ruleID: UUID, inWatcher watcherID: UUID) {
        guard let wi = config.watch.firstIndex(where: { $0.id == watcherID }),
              let ri = config.watch[wi].rules.firstIndex(where: { $0.id == ruleID }) else { return }
        let name = config.watch[wi].rules[ri].name ?? "Untitled"
        config.watch[wi].rules.remove(at: ri)
        persistConfigAndSync(toast: "Deleted rule \"\(name)\"")
    }

    func duplicateRule(_ ruleID: UUID, inWatcher watcherID: UUID) {
        guard let wi = config.watch.firstIndex(where: { $0.id == watcherID }),
              let ri = config.watch[wi].rules.firstIndex(where: { $0.id == ruleID }) else { return }
        var copy = config.watch[wi].rules[ri]
        copy.id = UUID()
        let baseName = copy.name ?? "Untitled"
        copy.name = "\(baseName) Copy"
        config.watch[wi].rules.insert(copy, at: ri + 1)
        persistConfigAndSync(toast: "Duplicated \"\(baseName)\"")
    }

    func moveRule(_ ruleID: UUID, inWatcher watcherID: UUID, direction: Int) {
        guard direction != 0,
              let wi = config.watch.firstIndex(where: { $0.id == watcherID }),
              let ri = config.watch[wi].rules.firstIndex(where: { $0.id == ruleID }) else { return }
        let target = ri + direction
        guard target >= 0, target < config.watch[wi].rules.count else { return }
        config.watch[wi].rules.swapAt(ri, target)
        persistConfigAndSync()
    }

    func toggleRule(_ ruleID: UUID, inWatcher watcherID: UUID) {
        guard let wi = config.watch.firstIndex(where: { $0.id == watcherID }),
              let ri = config.watch[wi].rules.firstIndex(where: { $0.id == ruleID }) else { return }
        config.watch[wi].rules[ri].enabled.toggle()
        persistConfigAndSync()
    }

    // MARK: - Presets & Packs

    func installPreset(_ preset: RulePreset, toFolderPath folderPath: String? = nil) {
        let added = PresetLibrary.applyPreset(preset, to: &config, folderPath: folderPath)
        if selectedWatcherID == nil {
            selectedWatcherID = config.watch.first?.id
        }
        if added {
            persistConfigAndSync(toast: "Installed \"\(preset.name)\"")
        } else {
            showToast("\"\(preset.name)\" is already installed")
        }
    }

    func installPack(_ pack: PresetPack) {
        let addedCount = PresetLibrary.applyPack(pack, to: &config)
        if selectedWatcherID == nil {
            selectedWatcherID = config.watch.first?.id
        }
        if addedCount > 0 {
            persistConfigAndSync(toast: "Installed \(pack.name) (\(addedCount) rule\(addedCount == 1 ? "" : "s"))")
        } else {
            showToast("\(pack.name) is already installed")
        }
    }

    func applyStarterPack() {
        if config.watch.isEmpty {
            config = PresetLibrary.starterConfig()
            selectedWatcherID = config.watch.first?.id
            let totalRules = config.watch.reduce(0) { $0 + $1.rules.count }
            persistConfigAndSync(toast: "Clean Mac Essentials enabled (\(totalRules) rules)")
        } else if let essentials = PresetLibrary.pack(id: "essentials") ?? PresetLibrary.allPacks.first {
            installPack(essentials)
        }
    }

    // MARK: - Pending Settings

    func loadPendingSettings() {
        pendingDryRun = config.global.dryRun
        pendingLogLevel = config.global.logLevel
        pendingIgnoreInProgress = config.global.ignoreInProgress
        pendingTrash = config.global.trash
        pendingSettingsChanges = false
    }

    func applyPendingSettings() {
        config.global.dryRun = pendingDryRun
        config.global.logLevel = pendingLogLevel
        config.global.ignoreInProgress = pendingIgnoreInProgress
        config.global.trash = pendingTrash
        pendingSettingsChanges = false
        Logger.level = config.global.logLevel
        persistConfigAndSync(toast: "Settings saved")
        scheduleTrashChecks()
    }

    func discardPendingSettings() {
        loadPendingSettings()
    }

    // MARK: - Trash Management

    private func scheduleTrashChecks() {
        trashTimer?.invalidate()
        trashTimer = nil
        guard config.global.trash.scheduledDeletion || config.global.trash.sizeBasedDeletion else { return }
        checkAndCleanTrash()
        trashTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkAndCleanTrash()
            }
        }
    }

    func checkAndCleanTrash() {
        let settings = config.global.trash
        guard settings.scheduledDeletion || settings.sizeBasedDeletion else { return }
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        Task.detached(priority: .background) {
            AppState.cleanTrash(trashURL: trashURL, settings: settings)
        }
    }

    nonisolated private static func cleanTrash(trashURL: URL, settings: TrashSettings) {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: trashURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]
        ) else { return }

        var itemInfo: [(url: URL, date: Date, size: Int64)] = []
        for item in items {
            let vals = try? item.resourceValues(forKeys: [.contentModificationDateKey])
            let date = vals?.contentModificationDate ?? Date()
            let size = AppState.itemSize(at: item)
            itemInfo.append((item, date, size))
        }

        if settings.scheduledDeletion {
            let cutoff = Date().addingTimeInterval(-Double(settings.deleteAfterDays) * 86_400)
            for info in itemInfo where info.date < cutoff {
                try? FileManager.default.removeItem(at: info.url)
                Logger.info("Trash: deleted \(info.url.lastPathComponent) (older than \(settings.deleteAfterDays) days)")
            }
            itemInfo = itemInfo.filter { $0.date >= cutoff }
        }

        if settings.sizeBasedDeletion {
            let maxBytes = Int64(settings.maxSizeMB) * 1_024 * 1_024
            var totalSize = itemInfo.reduce(Int64(0)) { $0 + $1.size }
            if totalSize > maxBytes {
                let sorted = itemInfo.sorted { $0.date < $1.date }
                for info in sorted {
                    if totalSize <= maxBytes { break }
                    try? FileManager.default.removeItem(at: info.url)
                    totalSize -= info.size
                    Logger.info("Trash: deleted \(info.url.lastPathComponent) (size limit \(settings.maxSizeMB) MB)")
                }
            }
        }
    }

    nonisolated private static func itemSize(at url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey],
            options: .skipsHiddenFiles
        ) else {
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    // MARK: - LaunchAgent Management

    private var launchAgentPlistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.doumi.app.plist")
    }

    func refreshLaunchAgentStatus() {
        launchAgentInstalled = FileManager.default.fileExists(atPath: launchAgentPlistURL.path)
    }

    func installLaunchAgent() {
        let appBundleExe = "/Applications/Doumi.app/Contents/MacOS/Doumi"
        let exe: String
        if FileManager.default.isExecutableFile(atPath: appBundleExe) {
            exe = appBundleExe
        } else {
            exe = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]
        }

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let escapedExe = Self.xmlEscape(exe)
        let escapedHome = Self.xmlEscape(home)
        let plist = """
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.doumi.app</string>
    <key>ProgramArguments</key>
    <array>
        <string>\(escapedExe)</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>\(escapedHome)/Library/Logs/doumi-app.log</string>
    <key>StandardErrorPath</key>
    <string>\(escapedHome)/Library/Logs/doumi-app.error.log</string>
</dict>
</plist>
"""

        let plistURL = launchAgentPlistURL
        let dirURL = plistURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            try plist.write(to: plistURL, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = "Could not write LaunchAgent: \(error.localizedDescription)"
            refreshLaunchAgentStatus()
            return
        }

        let domain = "gui/\(getuid())"
        let path = plistURL.path
        // Clean out any prior registration before bootstrapping.
        Self.runLaunchctl(["bootout", domain, path])
        let bootstrapStatus = Self.runLaunchctl(["bootstrap", domain, path])
        if bootstrapStatus != 0 {
            Self.runLaunchctl(["load", "-w", path])
        }

        refreshLaunchAgentStatus()
        showToast(launchAgentInstalled ? "Auto-start at login enabled" : "Could not install LaunchAgent")
    }

    func uninstallLaunchAgent() {
        let plistURL = launchAgentPlistURL
        let path = plistURL.path
        let domain = "gui/\(getuid())"
        let bootoutStatus = Self.runLaunchctl(["bootout", domain, path])
        if bootoutStatus != 0 {
            Self.runLaunchctl(["unload", path])
        }
        try? FileManager.default.removeItem(at: plistURL)
        refreshLaunchAgentStatus()
        showToast(!launchAgentInstalled ? "Auto-start at login removed" : "Could not remove LaunchAgent")
    }

    @discardableResult
    private static func runLaunchctl(_ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(filePath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus
        } catch {
            return -1
        }
    }

    // MARK: - Default Config Creation

    private func createDefaultConfig() {
        let dir = configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let exampleURL = Bundle.main.url(forResource: "config.example", withExtension: "yaml")
        if let src = exampleURL {
            try? FileManager.default.copyItem(at: src, to: configURL)
        } else {
            let stub = """
# Doumi Configuration
# See https://github.com/xirtus/doumi for documentation

global:
  dry_run: false
  log_level: info
  ignore_in_progress: true

watch: []
"""
            try? stub.write(to: configURL, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Engine Events & Log Sink

    private func makeEventHandler() -> @Sendable (ExecutionEvent) -> Void {
        { [weak self] event in
            Task { @MainActor [weak self] in
                self?.recordExecutionEvent(event)
            }
        }
    }

    private func recordExecutionEvent(_ event: ExecutionEvent) {
        let icon = event.succeeded ? Self.icon(for: event.actionType) : "exclamationmark.triangle.fill"
        let item = ActivityItem(
            id: event.id,
            timestamp: event.timestamp,
            watcherName: event.watcherName,
            ruleName: event.ruleName,
            actionType: event.actionType,
            sourceURL: event.sourceURL,
            destinationURL: event.destinationURL,
            dryRun: event.dryRun,
            succeeded: event.succeeded,
            message: event.message,
            actionIcon: icon
        )
        appendActivity(item)
    }

    private func appendActivity(_ item: ActivityItem) {
        activityLog.insert(item, at: 0)
        if activityLog.count > 500 {
            activityLog = Array(activityLog.prefix(500))
        }
    }

    private func setupLogSink() {
        Logger.level = config.global.logLevel
        Logger.sink = { [weak self] line in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let parsed = Self.parseLogLine(line)

                // Deduplicate: Engine already emits structured ExecutionEvents for rule matches and action lines.
                if parsed.message.hasPrefix("  ✓ rule '") || parsed.message.hasPrefix("    ") {
                    return
                }
                if parsed.tag == "DEBUG" {
                    return
                }

                let isError = parsed.tag == "ERROR"
                let isWarn = parsed.tag == "WARN"
                let icon: String
                if isError {
                    icon = "exclamationmark.triangle.fill"
                } else if isWarn {
                    icon = "exclamationmark.circle.fill"
                } else if parsed.message.lowercased().hasPrefix("undo") {
                    icon = "arrow.uturn.backward.circle.fill"
                } else if parsed.message.lowercased().hasPrefix("trash") {
                    icon = "trash.fill"
                } else {
                    icon = "info.circle.fill"
                }

                let item = ActivityItem(
                    id: UUID(),
                    timestamp: Date(),
                    watcherName: "Doumi",
                    ruleName: "",
                    actionType: nil,
                    sourceURL: nil,
                    destinationURL: nil,
                    dryRun: self.previewMode,
                    succeeded: !isError,
                    message: parsed.message,
                    actionIcon: icon
                )
                self.appendActivity(item)
            }
        }
    }

    // MARK: - Helpers

    private static func parseLogLine(_ line: String) -> (tag: String, message: String) {
        if let match = line.firstMatch(of: /^\[\d{2}:\d{2}:\d{2}\] (DEBUG|WARN |ERROR|     ) (.*)$/) {
            let tag = String(match.output.1).trimmingCharacters(in: .whitespaces)
            let msg = String(match.output.2)
            return (tag, msg)
        }
        return ("", line)
    }

    private static func icon(for actionType: ActionType) -> String {
        switch actionType {
        case .move:             return "arrow.right.circle.fill"
        case .fileCopy:         return "doc.on.doc.fill"
        case .rename:           return "pencil.circle.fill"
        case .trash:            return "trash.fill"
        case .delete:           return "xmark.bin.fill"
        case .run:              return "terminal.fill"
        case .notify:           return "bell.fill"
        case .log:              return "text.alignleft"
        case .openWith:         return "arrow.up.forward.app.fill"
        case .addTags:          return "tag.fill"
        case .removeTags:       return "tag.slash.fill"
        case .setColorLabel:    return "paintpalette.fill"
        case .addComment:       return "text.bubble.fill"
        case .toggleExtension:  return "doc.badge.ellipsis"
        case .toggleLock:       return "lock.fill"
        case .makeAlias:        return "link.circle.fill"
        case .showInFinder:     return "magnifyingglass.circle.fill"
        case .archive:          return "archivebox.fill"
        case .unarchive:        return "archivebox"
        case .importMusic:      return "music.note"
        case .importPhotos:     return "photo.fill"
        case .importTV:         return "tv.fill"
        case .runJavaScript:    return "curlybraces"
        case .runAutomator:     return "gearshape.2.fill"
        case .continueMatching: return "arrow.down.circle"
        }
    }

    private static func abbreviateWithTilde(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home {
            return "~"
        }
        if path.hasPrefix(home + "/") {
            return "~" + String(path.dropFirst(home.count))
        }
        return path
    }

    private static func pathsEqual(_ a: String, _ b: String) -> Bool {
        let expA = URL(filePath: (a as NSString).expandingTildeInPath).standardizedFileURL.path
        let expB = URL(filePath: (b as NSString).expandingTildeInPath).standardizedFileURL.path
        return expA == expB
    }

    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
