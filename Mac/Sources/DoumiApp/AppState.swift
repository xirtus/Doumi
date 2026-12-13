import Foundation
import AppKit
import Darwin
import Observation
import DoumiCore

struct ActivityItem: Identifiable, Sendable {
    let id: UUID; let timestamp: Date; let watcherName: String; let ruleName: String
    let actionType: ActionType?; let sourceURL: URL?; let destinationURL: URL?
    let dryRun: Bool; let succeeded: Bool; let message: String; let actionIcon: String
    var undone: Bool = false
    var canUndo: Bool { !undone && !dryRun && succeeded && (actionType == .move || actionType == .rename) && sourceURL != nil && destinationURL != nil }
}

@MainActor
@Observable
final class AppState {
    var config: DoumiConfig = .init()
    var isRunning = false; var previewMode = false; var launchAgentInstalled = false
    var activityLog: [ActivityItem] = []; var validationIssues: [ValidationIssue] = []
    var configURL: URL = DoumiConfig.defaultConfigURL()
    var selectedWatcherID: UUID? = nil; var errorMessage: String? = nil; var statusToast: String? = nil
    var pendingDryRun = false; var pendingLogLevel: LogLevel = .info; var pendingIgnoreInProgress = true
    var pendingTrash: TrashSettings = .init(); var pendingSettingsChanges = false
    var snoozeUntil: Date? = nil; var lastDropPreviews: [RuleMatchPreview] = []; var configHotReloadActive = false

    var isSnoozed: Bool { snoozeUntil.map { $0 > Date() } ?? false }
    var snoozeRemainingLabel: String? {
        guard let u = snoozeUntil, u.timeIntervalSinceNow > 0 else { return nil }
        let mins = (Int(u.timeIntervalSinceNow) + 59) / 60
        if mins < 60 { return "\(mins)m" }
        return mins % 60 == 0 ? "\(mins / 60)h" : "\(mins / 60)h \(mins % 60)m"
    }
    var todayOrganizedCount: Int {
        let cal = Calendar.current
        return activityLog.filter { $0.actionType != nil && $0.succeeded && !$0.dryRun && !$0.undone && cal.isDateInToday($0.timestamp) }.count
    }
    var canUndoLastBatch: Bool { activityLog.contains(where: \.canUndo) }
    var selectedWatcher: WatcherConfig? {
        get { selectedWatcherID.flatMap { id in config.watch.first { $0.id == id } } ?? config.watch.first }
        set { selectedWatcherID = newValue?.id }
    }

    @ObservationIgnored private var engine: Engine?; @ObservationIgnored private var fsWatcher: DirectoryWatcher?
    @ObservationIgnored private var trashTask: Task<Void, Never>?; @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var snoozeTask: Task<Void, Never>?; @ObservationIgnored private var hotReloadTask: Task<Void, Never>?
    @ObservationIgnored private var configSource: (any DispatchSourceFileSystemObject)?
    @ObservationIgnored private var lastSelfWrite: Date = .distantPast; @ObservationIgnored private var lastConfigMod: Date?
    @ObservationIgnored private var userPaused = false

    init() { reloadConfig(); setupLogSink(); refreshLaunchAgentStatus(); startWatching(); scheduleTrashChecks(); startConfigHotReload() }

    // MARK: - Lifecycle, Snooze & Config Hot-Reload

    func reloadConfig() {
        let prevPath = selectedWatcher?.path; lastConfigMod = Self.fileModDate(configURL)
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            config = .init(); selectedWatcherID = nil; errorMessage = nil; validationIssues = []
            Logger.level = config.global.logLevel; loadPendingSettings(); return
        }
        do {
            config = try DoumiConfig.load(from: configURL); errorMessage = nil; validationIssues = config.validate()
            selectedWatcherID = prevPath.flatMap { p in config.watch.first { Self.pathsEqual($0.path, p) }?.id } ?? config.watch.first?.id
            Logger.level = config.global.logLevel; loadPendingSettings()
        } catch { errorMessage = "Config error: \(error.localizedDescription)" }
    }
    func startWatching() {
        clearSnooze(); userPaused = false; let enabled = config.watch.filter(\.enabled); guard !isRunning, !enabled.isEmpty else { return }
        let eng = Engine(config: config, dryRun: previewMode || config.global.dryRun, onEvent: makeEventHandler())
        engine = eng; let fw = DirectoryWatcher(engine: eng, watchers: enabled); fsWatcher = fw; fw.start(); isRunning = true
    }
    func stopWatching() { clearSnooze(); userPaused = true; let was = isRunning; teardownWatcher(); if was { Logger.info("Doumi stopped.") } }
    func restart() { clearSnooze(); teardownWatcher(); userPaused = false; reloadConfig(); startWatching(); scheduleTrashChecks() }
    func snooze(minutes: Int) { let m = max(1, minutes); scheduleSnooze(until: Date().addingTimeInterval(TimeInterval(m * 60)), toast: "Snoozed for \(m == 60 ? "1 hour" : "\(m)m")") }
    func snoozeUntilTomorrow() {
        let cal = Calendar.current; let next = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86_400)
        scheduleSnooze(until: cal.date(bySettingHour: 9, minute: 0, second: 0, of: next) ?? next, toast: "Snoozed until tomorrow 9:00 AM")
    }
    func cancelSnooze() { clearSnooze(); startWatching(); showToast("Snooze cancelled — watching resumed") }
    private func clearSnooze() { snoozeTask?.cancel(); snoozeTask = nil; snoozeUntil = nil }
    private func scheduleSnooze(until date: Date, toast: String) {
        snoozeTask?.cancel(); teardownWatcher(); userPaused = true; snoozeUntil = date
        let delay = max(1, date.timeIntervalSinceNow)
        snoozeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay)); guard !Task.isCancelled, let self else { return }
            self.snoozeUntil = nil; self.snoozeTask = nil; self.startWatching(); self.showToast("Snooze ended — watching resumed")
        }
        showToast(toast)
    }
    private func startConfigHotReload() {
        configSource?.cancel(); configSource = nil; configHotReloadActive = false
        let dir = configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fd = open(dir.path, O_EVTONLY); guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .extend, .attrib], queue: .global(qos: .utility))
        src.setEventHandler { [weak self] in Task { @MainActor [weak self] in self?.handleConfigDirChange() } }
        src.setCancelHandler { close(fd) }; src.resume(); configSource = src; configHotReloadActive = true
    }
    private func handleConfigDirChange() {
        guard Date().timeIntervalSince(lastSelfWrite) >= 1.2 else { return }
        let mod = Self.fileModDate(configURL); guard mod != nil, mod != lastConfigMod else { return }
        hotReloadTask?.cancel()
        hotReloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, Date().timeIntervalSince(self.lastSelfWrite) >= 1.2 else { return }
            self.reloadConfig(); if !self.isSnoozed { self.syncWatcherIfActive() }; self.scheduleTrashChecks()
            self.showToast(self.errorMessage == nil ? "Config hot-reloaded" : "Config reload error")
        }
    }

    // MARK: - Execution, Drop Zone & Undo

    func runNow(watcher: WatcherConfig? = nil) {
        let cfg = config, dry = previewMode || cfg.global.dryRun, list = watcher.map { [$0] } ?? cfg.watch.filter(\.enabled)
        guard !list.isEmpty else { showToast("No enabled folders to run"); return }
        let handler = makeEventHandler()
        Task.detached(priority: .utility) { let eng = Engine(config: cfg, dryRun: dry, onEvent: handler); for w in list { eng.scanDirectory(watcher: w) } }
        let lbl = watcher.map { $0.name ?? RulePresentation.leafPath($0.path) } ?? "\(list.count) folder\(list.count == 1 ? "" : "s")"
        showToast(dry ? "Previewing \(lbl)…" : "Running rules on \(lbl)…")
    }
    func togglePreviewMode() {
        previewMode.toggle(); syncWatcherIfActive()
        Logger.info(previewMode ? "Preview mode ON — rules will not execute" : "Preview mode OFF — rules active")
        showToast(previewMode ? "Preview Mode ON (dry run)" : "Preview Mode OFF")
    }
    func testDroppedFiles(_ urls: [URL]) {
        let files = urls.filter { FileManager.default.fileExists(atPath: $0.path) }; guard !files.isEmpty else { return }
        let eng = Engine(config: config, dryRun: true)
        lastDropPreviews = files.compactMap { eng.previewFileAcrossWatchers(url: $0) }
        showToast(lastDropPreviews.isEmpty ? "No matching rules for \(files.count) file\(files.count == 1 ? "" : "s")" : "Matched \(lastDropPreviews.count) of \(files.count) file\(files.count == 1 ? "" : "s")")
    }
    func organizeDroppedFiles(_ urls: [URL]) {
        let files = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        clearDropPreviews(); guard !files.isEmpty else { return }
        let cfg = config, dry = previewMode || cfg.global.dryRun, handler = makeEventHandler()
        Task.detached(priority: .utility) {
            let previewEng = Engine(config: cfg, dryRun: true), runEng = Engine(config: cfg, dryRun: dry, onEvent: handler)
            var count = 0
            for url in files {
                guard let m = previewEng.previewFileAcrossWatchers(url: url),
                      let w = cfg.watch.first(where: { $0.enabled && $0.path == m.watcherPath }) else { continue }
                if runEng.runSingleFile(url: url, watcher: w) { count += 1 }
            }
            let total = count
            await MainActor.run { [weak self] in self?.showToast(total == 0 ? "No matching rules for dropped files" : "\(dry ? "Previewed" : "Organized") \(total) file\(total == 1 ? "" : "s")") }
        }
    }
    func clearDropPreviews() { lastDropPreviews.removeAll() }
    func undoActivity(_ item: ActivityItem) {
        guard item.canUndo, let dest = item.destinationURL, let src = item.sourceURL else { return }
        do {
            try Engine.undoMove(from: dest, to: src)
            if let i = activityLog.firstIndex(where: { $0.id == item.id }) { activityLog[i].undone = true }
            showToast("Restored \(src.lastPathComponent)")
        } catch { errorMessage = "Could not undo: \(error.localizedDescription)"; showToast("Undo failed: \(error.localizedDescription)") }
    }
    func undoLastBatch() {
        guard let start = activityLog.firstIndex(where: \.canUndo) else { return }
        let anchor = activityLog[start].timestamp; var n = 0
        for i in start..<activityLog.count {
            let item = activityLog[i]; if anchor.timeIntervalSince(item.timestamp) > 10 { break }
            guard item.canUndo, let dest = item.destinationURL, let src = item.sourceURL else { continue }
            if (try? Engine.undoMove(from: dest, to: src)) != nil { activityLog[i].undone = true; n += 1 }
        }
        showToast(n > 0 ? "Undid \(n) file\(n == 1 ? "" : "s")" : "Could not undo batch")
    }
    func clearActivity() { activityLog.removeAll() }
    func openConfigInEditor() {
        if !FileManager.default.fileExists(atPath: configURL.path) { if config.watch.isEmpty { createDefaultConfig() } else { try? saveConfig() } }
        NSWorkspace.shared.open(configURL)
    }
    func revealInFinder(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        else if FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
        } else { showToast("Item no longer exists: \(url.lastPathComponent)") }
    }
    func showToast(_ message: String) {
        toastTask?.cancel(); statusToast = message
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, self?.statusToast == message else { return }; self?.statusToast = nil
        }
    }

    // MARK: - Persistence, Folders, Rules & Presets

    func saveConfig() throws {
        let yaml = try config.toYAML()
        try FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        lastSelfWrite = Date(); try yaml.write(to: configURL, atomically: true, encoding: .utf8); lastConfigMod = Self.fileModDate(configURL)
    }
    private func persistConfigAndSync(toast: String? = nil) {
        do { try saveConfig(); errorMessage = nil } catch { errorMessage = "Could not save config: \(error.localizedDescription)" }
        validationIssues = config.validate(); syncWatcherIfActive(); if let toast { showToast(toast) }
    }
    private func teardownWatcher() { fsWatcher?.stop(); fsWatcher = nil; engine = nil; isRunning = false }
    private func syncWatcherIfActive() { guard !userPaused, !isSnoozed else { return }; teardownWatcher(); startWatching() }

    func promptAddFolder() {
        let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true
        p.message = "Choose a folder for Doumi to watch"; p.prompt = "Add Folder"
        p.begin { [weak self] r in guard r == .OK, let u = p.url else { return }; Task { @MainActor [weak self] in self?.addFolder(url: u) } }
    }
    func addFolder(url: URL) {
        let tilde = RulePresentation.shortPath(url.path)
        if let ex = config.watch.first(where: { Self.pathsEqual($0.path, tilde) }) { selectedWatcherID = ex.id; showToast("Already watching \(ex.name ?? ex.path)"); return }
        var w = WatcherConfig(path: tilde); w.name = url.lastPathComponent
        config.watch.append(w); selectedWatcherID = w.id; persistConfigAndSync(toast: "Added \(w.name ?? w.path)")
    }
    func removeFolder(_ id: UUID) {
        guard let i = config.watch.firstIndex(where: { $0.id == id }) else { return }
        let name = config.watch.remove(at: i).name ?? ""; if selectedWatcherID == id { selectedWatcherID = config.watch.first?.id }
        persistConfigAndSync(toast: "Removed \(name.isEmpty ? "folder" : name)")
    }
    func toggleFolderEnabled(_ id: UUID) {
        guard let i = config.watch.firstIndex(where: { $0.id == id }) else { return }
        config.watch[i].enabled.toggle(); let name = config.watch[i].name ?? RulePresentation.leafPath(config.watch[i].path)
        persistConfigAndSync(toast: config.watch[i].enabled ? "Enabled \(name)" : "Paused \(name)")
    }
    func toggleFolderRecursive(_ id: UUID) {
        guard let i = config.watch.firstIndex(where: { $0.id == id }) else { return }
        config.watch[i].recursive.toggle(); let name = config.watch[i].name ?? RulePresentation.leafPath(config.watch[i].path)
        persistConfigAndSync(toast: config.watch[i].recursive ? "\(name): watching subfolders" : "\(name): top-level only")
    }
    func addRule(_ rule: RuleConfig, toFolderPath folderPath: String) {
        let norm = RulePresentation.shortPath(folderPath)
        if let wi = config.watch.firstIndex(where: { Self.pathsEqual($0.path, norm) }) {
            config.watch[wi].rules.append(rule); selectedWatcherID = config.watch[wi].id
        } else {
            var w = WatcherConfig(path: norm); w.name = URL(filePath: (norm as NSString).expandingTildeInPath).lastPathComponent
            w.rules = [rule]; config.watch.append(w); selectedWatcherID = w.id
        }
        persistConfigAndSync(toast: "Added rule \"\(rule.name ?? "Untitled")\"")
    }
    @discardableResult
    func addQuickRule(_ input: String, defaultFolder: String? = nil) -> Bool {
        guard let parsed = QuickRuleParser.parse(input, defaultFolder: defaultFolder ?? selectedWatcher?.path ?? "~/Downloads") else {
            showToast("Couldn't parse rule — e.g. move pdfs to ~/Documents/"); return false
        }
        addRule(parsed.rule, toFolderPath: parsed.suggestedFolderPath); showToast(parsed.summary); return true
    }
    private func mutateRule(_ rid: UUID, inWatcher wid: UUID, _ body: (inout [RuleConfig], Int) -> String?) {
        guard let wi = config.watch.firstIndex(where: { $0.id == wid }),
              let ri = config.watch[wi].rules.firstIndex(where: { $0.id == rid }) else { return }
        persistConfigAndSync(toast: body(&config.watch[wi].rules, ri))
    }
    func updateRule(_ rule: RuleConfig, inWatcher wid: UUID) { mutateRule(rule.id, inWatcher: wid) { $0[$1] = rule; return "Updated rule \"\(rule.name ?? "Untitled")\"" } }
    func deleteRule(_ rid: UUID, inWatcher wid: UUID) { mutateRule(rid, inWatcher: wid) { "Deleted rule \"\($0.remove(at: $1).name ?? "Untitled")\"" } }
    func duplicateRule(_ rid: UUID, inWatcher wid: UUID) {
        mutateRule(rid, inWatcher: wid) { rules, i in
            var copy = rules[i]; copy.id = UUID(); let base = copy.name ?? "Untitled"; copy.name = "\(base) Copy"
            rules.insert(copy, at: i + 1); return "Duplicated \"\(base)\""
        }
    }
    func moveRule(_ rid: UUID, inWatcher wid: UUID, direction: Int) {
        guard direction != 0 else { return }
        mutateRule(rid, inWatcher: wid) { r, i in let t = i + direction; if r.indices.contains(t) { r.swapAt(i, t) }; return nil }
    }
    func toggleRule(_ rid: UUID, inWatcher wid: UUID) { mutateRule(rid, inWatcher: wid) { $0[$1].enabled.toggle(); return nil } }
    func installPreset(_ preset: RulePreset, toFolderPath folderPath: String? = nil) {
        let added = PresetLibrary.applyPreset(preset, to: &config, folderPath: folderPath)
        if selectedWatcherID == nil { selectedWatcherID = config.watch.first?.id }
        if added { persistConfigAndSync(toast: "Installed \"\(preset.name)\"") } else { showToast("\"\(preset.name)\" is already installed") }
    }
    func installPack(_ pack: PresetPack) {
        let n = PresetLibrary.applyPack(pack, to: &config)
        if selectedWatcherID == nil { selectedWatcherID = config.watch.first?.id }
        if n > 0 { persistConfigAndSync(toast: "Installed \(pack.name) (\(n) rule\(n == 1 ? "" : "s"))") } else { showToast("\(pack.name) is already installed") }
    }
    func applyStarterPack() {
        if config.watch.isEmpty {
            config = PresetLibrary.starterConfig(); selectedWatcherID = config.watch.first?.id
            persistConfigAndSync(toast: "Clean Mac Essentials enabled (\(config.watch.reduce(0) { $0 + $1.rules.count }) rules)")
        } else if let pack = PresetLibrary.pack(id: "essentials") ?? PresetLibrary.allPacks.first { installPack(pack) }
    }

    // MARK: - Settings, Trash & LaunchAgent

    func loadPendingSettings() {
        pendingDryRun = config.global.dryRun; pendingLogLevel = config.global.logLevel
        pendingIgnoreInProgress = config.global.ignoreInProgress; pendingTrash = config.global.trash; pendingSettingsChanges = false
    }
    func applyPendingSettings() {
        config.global.dryRun = pendingDryRun; config.global.logLevel = pendingLogLevel
        config.global.ignoreInProgress = pendingIgnoreInProgress; config.global.trash = pendingTrash
        pendingSettingsChanges = false; Logger.level = config.global.logLevel; persistConfigAndSync(toast: "Settings saved"); scheduleTrashChecks()
    }
    func discardPendingSettings() { loadPendingSettings() }
    private func scheduleTrashChecks() {
        trashTask?.cancel(); trashTask = nil
        guard config.global.trash.scheduledDeletion || config.global.trash.sizeBasedDeletion else { return }
        trashTask = Task { @MainActor [weak self] in
            while !Task.isCancelled, let self { self.checkAndCleanTrash(); try? await Task.sleep(for: .seconds(3600)) }
        }
    }
    func checkAndCleanTrash() {
        let s = config.global.trash; guard s.scheduledDeletion || s.sizeBasedDeletion else { return }
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        Task.detached(priority: .background) { AppState.cleanTrash(trashURL: url, settings: s) }
    }
    nonisolated private static func cleanTrash(trashURL: URL, settings: TrashSettings) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return }
        var info = items.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date(), itemSize(at: $0)) }
        if settings.scheduledDeletion {
            let cutoff = Date().addingTimeInterval(-Double(settings.deleteAfterDays) * 86_400)
            for (u, d, _) in info where d < cutoff { try? fm.removeItem(at: u); Logger.info("Trash: deleted \(u.lastPathComponent)") }
            info.removeAll { $0.1 < cutoff }
        }
        if settings.sizeBasedDeletion {
            let maxB = Int64(settings.maxSizeMB) * 1_048_576; var total = info.reduce(Int64(0)) { $0 + $1.2 }
            for (u, _, sz) in info.sorted(by: { $0.1 < $1.1 }) where total > maxB { try? fm.removeItem(at: u); total -= sz; Logger.info("Trash: deleted \(u.lastPathComponent)") }
        }
    }
    nonisolated private static func itemSize(at url: URL) -> Int64 {
        guard let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: .skipsHiddenFiles) else {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        var t: Int64 = 0; for case let f as URL in en { t += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }; return t
    }
    private var launchAgentURL: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.doumi.app.plist") }
    func refreshLaunchAgentStatus() { launchAgentInstalled = FileManager.default.fileExists(atPath: launchAgentURL.path) }
    func installLaunchAgent() {
        let appExe = "/Applications/Doumi.app/Contents/MacOS/Doumi"
        let exe = Self.xmlEscape(FileManager.default.isExecutableFile(atPath: appExe) ? appExe : (Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]))
        let home = Self.xmlEscape(FileManager.default.homeDirectoryForCurrentUser.path)
        let plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\"><dict><key>Label</key><string>com.doumi.app</string><key>ProgramArguments</key><array><string>\(exe)</string></array><key>RunAtLoad</key><true/><key>StandardOutPath</key><string>\(home)/Library/Logs/doumi-app.log</string><key>StandardErrorPath</key><string>\(home)/Library/Logs/doumi-app.error.log</string></dict></plist>\n"
        do {
            try FileManager.default.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try plist.write(to: launchAgentURL, atomically: true, encoding: .utf8)
        } catch { errorMessage = "Could not write LaunchAgent: \(error.localizedDescription)"; refreshLaunchAgentStatus(); return }
        let d = "gui/\(getuid())", p = launchAgentURL.path; Self.runLaunchctl(["bootout", d, p])
        if Self.runLaunchctl(["bootstrap", d, p]) != 0 { Self.runLaunchctl(["load", "-w", p]) }
        refreshLaunchAgentStatus(); showToast(launchAgentInstalled ? "Auto-start at login enabled" : "Could not install LaunchAgent")
    }
    func uninstallLaunchAgent() {
        let d = "gui/\(getuid())", p = launchAgentURL.path
        if Self.runLaunchctl(["bootout", d, p]) != 0 { Self.runLaunchctl(["unload", p]) }
        try? FileManager.default.removeItem(at: launchAgentURL); refreshLaunchAgentStatus()
        showToast(!launchAgentInstalled ? "Auto-start at login removed" : "Could not remove LaunchAgent")
    }
    @discardableResult private static func runLaunchctl(_ args: [String]) -> Int32 {
        let p = Process(); p.executableURL = URL(filePath: "/bin/launchctl"); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus } catch { return -1 }
    }
    private func createDefaultConfig() {
        try? FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        lastSelfWrite = Date()
        if let src = Bundle.main.url(forResource: "config.example", withExtension: "yaml") { try? FileManager.default.copyItem(at: src, to: configURL) }
        else { try? "global:\n  dry_run: false\n  log_level: info\n  ignore_in_progress: true\n\nwatch: []\n".write(to: configURL, atomically: true, encoding: .utf8) }
        lastConfigMod = Self.fileModDate(configURL)
    }

    // MARK: - Events, Log Sink & Utilities

    private func makeEventHandler() -> @Sendable (ExecutionEvent) -> Void {
        { [weak self] ev in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let icon = ev.succeeded ? RulePresentation.actionIcon(ev.actionType) : "exclamationmark.triangle.fill"
                self.appendActivity(ActivityItem(id: ev.id, timestamp: ev.timestamp, watcherName: ev.watcherName, ruleName: ev.ruleName,
                    actionType: ev.actionType, sourceURL: ev.sourceURL, destinationURL: ev.destinationURL, dryRun: ev.dryRun,
                    succeeded: ev.succeeded, message: ev.message, actionIcon: icon))
            }
        }
    }
    private func appendActivity(_ item: ActivityItem) {
        activityLog.insert(item, at: 0); if activityLog.count > 500 { activityLog = Array(activityLog.prefix(500)) }
    }
    private func setupLogSink() {
        Logger.level = config.global.logLevel
        Logger.sink = { [weak self] line in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let (tag, msg) = Self.parseLogLine(line)
                guard !msg.hasPrefix("  ✓ rule '"), !msg.hasPrefix("    "), tag != "DEBUG" else { return }
                let icon = tag == "ERROR" ? "exclamationmark.triangle.fill" : tag == "WARN" ? "exclamationmark.circle.fill"
                    : msg.lowercased().hasPrefix("undo") ? "arrow.uturn.backward.circle.fill"
                    : msg.lowercased().hasPrefix("trash") ? "trash.fill" : "info.circle.fill"
                self.appendActivity(ActivityItem(id: UUID(), timestamp: Date(), watcherName: "Doumi", ruleName: "", actionType: nil,
                    sourceURL: nil, destinationURL: nil, dryRun: self.previewMode, succeeded: tag != "ERROR", message: msg, actionIcon: icon))
            }
        }
    }
    private static func parseLogLine(_ line: String) -> (String, String) {
        guard let m = line.firstMatch(of: /^\[\d{2}:\d{2}:\d{2}\] (DEBUG|WARN |ERROR|     ) (.*)$/) else { return ("", line) }
        return (String(m.output.1).trimmingCharacters(in: .whitespaces), String(m.output.2))
    }
    private static func fileModDate(_ url: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date }
    private static func pathsEqual(_ a: String, _ b: String) -> Bool {
        URL(filePath: (a as NSString).expandingTildeInPath).standardizedFileURL.path == URL(filePath: (b as NSString).expandingTildeInPath).standardizedFileURL.path
    }
    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&apos;")
    }
}
