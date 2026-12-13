import Foundation
import ArgumentParser
import DoumiCore

struct Doumi: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "doumi",
        abstract: "File automation daemon for macOS — open source Hazel alternative",
        version: "0.3.0",
        subcommands: [Watch.self, Run.self, Add.self, Test.self, Validate.self, Presets.self, Init.self, Install.self, Uninstall.self],
        defaultSubcommand: Watch.self
    )
}

struct SharedOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: "Config file path") var config: String?
    @Flag(name: .shortAndLong, help: "Show what would happen without doing it") var dryRun: Bool = false
    @Flag(name: .shortAndLong, help: "Verbose output") var verbose: Bool = false

    func resolvedConfigURL() -> URL {
        config.map { URL(filePath: ($0 as NSString).expandingTildeInPath) } ?? DoumiConfig.defaultConfigURL()
    }
    func loadConfig() throws -> DoumiConfig {
        let url = resolvedConfigURL()
        guard FileManager.default.fileExists(atPath: url.path) else { throw DoumiError.configNotFound(url) }
        return try DoumiConfig.load(from: url)
    }
    func applyLogging(cfg: DoumiConfig) { Logger.level = verbose ? .debug : cfg.global.logLevel }
}

// MARK: - watch & run

struct Watch: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Watch directories and apply rules in the foreground")
    @OptionGroup var opts: SharedOptions
    func run() throws {
        let cfg = try opts.loadConfig(); opts.applyLogging(cfg: cfg)
        let enabled = cfg.watch.filter(\.enabled)
        guard !enabled.isEmpty else { print("No enabled watchers in config."); return }
        let watcher = DirectoryWatcher(engine: Engine(config: cfg, dryRun: opts.dryRun || cfg.global.dryRun), watchers: enabled)
        let src = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        src.setEventHandler { print("\nDoumi stopped."); watcher.stop(); Doumi.exit(withError: nil) }
        signal(SIGINT, SIG_IGN); src.resume(); watcher.startBlocking()
    }
}

struct Run: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Apply rules to existing files in watched directories (one-shot)")
    @OptionGroup var opts: SharedOptions
    @Argument(help: "Specific path to process (defaults to all watched paths)") var path: String?
    func run() throws {
        let cfg = try opts.loadConfig(); opts.applyLogging(cfg: cfg)
        let engine = Engine(config: cfg, dryRun: opts.dryRun || cfg.global.dryRun)
        for w in cfg.watch where w.enabled {
            let root = (w.path as NSString).expandingTildeInPath
            if let t = path.map({ ($0 as NSString).expandingTildeInPath }), !t.hasPrefix(root) && root != t { continue }
            Logger.info("Scanning '\(w.name ?? w.path)'…"); engine.scanDirectory(watcher: w)
        }
        Logger.info("Done.")
    }
}

// MARK: - add & test (v2.0)

struct Add: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Add a rule using plain English")
    @OptionGroup var opts: SharedOptions
    @Option(name: .shortAndLong, help: "Watched folder path (defaults to ~/Downloads)") var folder: String = "~/Downloads"
    @Argument(help: "Natural-language rule description") var description: String

    func run() throws {
        guard let parsed = QuickRuleParser.parse(description, defaultFolder: folder) else {
            throw ValidationError("Could not parse rule. Try e.g.: \"move pdfs containing invoice to ~/Documents/Receipts/{year}/ tag Finance\"")
        }
        let url = opts.resolvedConfigURL()
        var cfg = FileManager.default.fileExists(atPath: url.path) ? try DoumiConfig.load(from: url) : DoumiConfig()
        let norm: (String) -> String = { URL(filePath: ($0 as NSString).expandingTildeInPath).standardizedFileURL.path }
        let targetNorm = norm(parsed.suggestedFolderPath)
        let idx = cfg.watch.firstIndex { norm($0.path) == targetNorm } ?? {
            var w = WatcherConfig(path: parsed.suggestedFolderPath)
            w.name = URL(filePath: (parsed.suggestedFolderPath as NSString).expandingTildeInPath).lastPathComponent
            cfg.watch.append(w); return cfg.watch.count - 1
        }()
        cfg.watch[idx].rules.append(parsed.rule)
        if opts.dryRun { print("[dry-run] Would add rule:\n  \(parsed.summary)\n\n\(try cfg.toYAML())"); return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try cfg.toYAML().write(to: url, atomically: true, encoding: .utf8)
        print("✓ Added rule: \(parsed.summary)\n  Saved to:   \(url.path)")
    }
}

struct Test: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Test which rule would match a file without modifying it")
    @OptionGroup var opts: SharedOptions
    @Argument(help: "Path to the file to test") var file: String

    func run() throws {
        let cfg = try opts.loadConfig()
        let fileURL = URL(filePath: (file as NSString).expandingTildeInPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: fileURL.path) else { throw ValidationError("File does not exist: \(fileURL.path)") }
        guard let preview = Engine(config: cfg, dryRun: true).previewFileAcrossWatchers(url: fileURL) else {
            print("✗ No matching rule for \(fileURL.lastPathComponent)"); return
        }
        print("✓ Match: \(preview.ruleName)\n  Watcher: \(preview.watcherName) (\(preview.watcherPath))")
        preview.actionSummaries.forEach { print("  Action:  \($0)") }
        if let dest = preview.predictedDestination { print("  Result:  \(dest.path)") }
    }
}

// MARK: - validate, presets & init

struct Validate: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Validate config syntax, regexes, sizes, durations, and actions")
    @OptionGroup var opts: SharedOptions
    func run() throws {
        let url = opts.resolvedConfigURL(), cfg = try opts.loadConfig(), issues = cfg.validate()
        let errors = issues.filter { $0.severity == .error }, warnings = issues.filter { $0.severity == .warning }
        print("Config: \(url.path)\n  \(cfg.watch.count) watcher(s)")
        for w in cfg.watch {
            print("  • \(w.name ?? w.path) (\(w.path)) [\(w.enabled ? "enabled" : "disabled")] — \(w.rules.count) rule(s)")
            for r in w.rules {
                print("    - \(r.name ?? "<unnamed>")\(r.enabled ? "" : " [disabled]"): \(r.conditions.count) condition(s), \(r.actions.count) action(s)")
            }
        }
        if !errors.isEmpty { print("\nErrors (\(errors.count)):"); errors.forEach { print("  ✗ [error] \($0.context): \($0.message)") } }
        if !warnings.isEmpty { print("\nWarnings (\(warnings.count)):"); warnings.forEach { print("  ⚠ [warning] \($0.context): \($0.message)") } }
        if !errors.isEmpty { print("\n✗ Validation failed with \(errors.count) error(s) and \(warnings.count) warning(s)."); throw ExitCode.failure }
        print(warnings.isEmpty ? "\n✓ Config OK — 0 errors, 0 warnings." : "\n✓ Config valid with \(warnings.count) warning(s).")
    }
}

struct Presets: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Browse curated preset packs and individual rule presets")
    @Flag(name: .shortAndLong, help: "List all individual rule presets grouped by category") var all: Bool = false
    func run() throws {
        if all {
            print("Doumi Rule Presets (\(PresetLibrary.allPresets.count) total)\n")
            for cat in PresetCategory.allCases {
                let items = PresetLibrary.presets(in: cat); guard !items.isEmpty else { continue }
                print("── \(cat.rawValue) (\(items.count))")
                items.forEach { print("  • \($0.id) — \($0.name)\n      \($0.suggestedPath) → \($0.destinationPreview)\n      \($0.description)") }
                print("")
            }
            return
        }
        print("Doumi Preset Packs (\(PresetLibrary.allPacks.count) curated workflows)\n")
        for pack in PresetLibrary.allPacks {
            print("  \(pack.id) — \(pack.name)\(pack.recommended ? " [Recommended]" : "") (\(pack.presets.count) rules)\n    \(pack.tagline)\n    Folder tree:")
            pack.folderTreePreview.forEach { print("      \($0)") }; print("")
        }
        print("Quick start:\n  doumi init\n  doumi init --pack essentials --pack developer\n  doumi presets --all")
    }
}

struct Init: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "init", abstract: "Generate a starter config.yaml from one or more preset packs")
    @Option(name: .shortAndLong, help: "Config file path") var config: String?
    @Option(name: .shortAndLong, help: "Preset pack ID to install (repeatable; defaults to 'essentials')") var pack: [String] = []
    @Flag(name: .shortAndLong, help: "Overwrite an existing config file") var force: Bool = false
    @Flag(name: .shortAndLong, help: "Print generated YAML without writing to disk") var dryRun: Bool = false
    func run() throws {
        let targetURL = config.map { URL(filePath: ($0 as NSString).expandingTildeInPath) } ?? DoumiConfig.defaultConfigURL()
        let available = PresetLibrary.allPacks.map(\.id).joined(separator: ", ")
        var selected: [PresetPack] = []
        for id in (pack.isEmpty ? ["essentials"] : pack.map { $0.lowercased() }) {
            guard let found = PresetLibrary.pack(id: id) else { throw ValidationError("Unknown preset pack '\(id)'. Available packs: \(available)") }
            if !selected.contains(where: { $0.id == found.id }) { selected.append(found) }
        }
        if !dryRun && !force && FileManager.default.fileExists(atPath: targetURL.path) {
            throw ValidationError("Config already exists at \(targetURL.path). Pass --force to overwrite.")
        }
        var cfg = DoumiConfig()
        let added = selected.reduce(0) { $0 + PresetLibrary.applyPack($1, to: &cfg) }
        let yaml = try cfg.toYAML()
        if dryRun { print(yaml); return }
        try FileManager.default.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try yaml.write(to: targetURL, atomically: true, encoding: .utf8)
        print("✓ Created config: \(targetURL.path)")
        print("  Packs:    \(selected.map { "\($0.name) (\($0.id))" }.joined(separator: ", "))")
        print("  Watchers: \(cfg.watch.count) | Rules: \(added)\n\nNext steps:\n  doumi validate\n  doumi run --dry-run\n  doumi watch")
    }
}

// MARK: - install / uninstall LaunchAgent

struct Install: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Install LaunchAgent to start Doumi automatically at login")
    @OptionGroup var opts: SharedOptions
    func run() throws {
        let exe = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let logs = "\(home)/Library/Logs", agents = "\(home)/Library/LaunchAgents", plistPath = "\(agents)/com.doumi.daemon.plist"
        let plist = """
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>Label</key><string>com.doumi.daemon</string>
    <key>ProgramArguments</key><array><string>\(exe)</string><string>--config</string><string>\(opts.resolvedConfigURL().path)</string><string>watch</string></array>
    <key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
    <key>StandardOutPath</key><string>\(logs)/doumi.log</string>
    <key>StandardErrorPath</key><string>\(logs)/doumi.error.log</string>
</dict></plist>
"""
        try FileManager.default.createDirectory(atPath: agents, withIntermediateDirectories: true)
        try plist.write(toFile: plistPath, atomically: true, encoding: .utf8)
        let p = Process(); p.executableURL = URL(filePath: "/bin/launchctl"); p.arguments = ["load", plistPath]
        try p.run(); p.waitUntilExit()
        print("✓ Installed LaunchAgent: \(plistPath)\n  Logs: \(logs)/doumi.log")
    }
}

struct Uninstall: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Remove the Doumi LaunchAgent")
    func run() throws {
        let plistPath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/LaunchAgents/com.doumi.daemon.plist"
        let p = Process(); p.executableURL = URL(filePath: "/bin/launchctl"); p.arguments = ["unload", plistPath]
        try? p.run(); p.waitUntilExit()
        if FileManager.default.fileExists(atPath: plistPath) {
            try FileManager.default.removeItem(atPath: plistPath); print("✓ Removed LaunchAgent.")
        } else { print("LaunchAgent not installed.") }
    }
}
