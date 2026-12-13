import Foundation
import ArgumentParser
import DoumiCore

// MARK: - Root command

struct Doumi: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "doumi",
        abstract: "File automation daemon for macOS — open source Hazel alternative",
        version: "0.2.0",
        subcommands: [
            Watch.self,
            Run.self,
            Validate.self,
            Presets.self,
            Init.self,
            Install.self,
            Uninstall.self,
        ],
        defaultSubcommand: Watch.self
    )
}

// MARK: - Shared options

struct SharedOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: "Config file path")
    var config: String?

    @Flag(name: .shortAndLong, help: "Show what would happen without doing it")
    var dryRun: Bool = false

    @Flag(name: .shortAndLong, help: "Verbose output")
    var verbose: Bool = false

    func resolvedConfigURL() -> URL {
        if let c = config {
            return URL(filePath: (c as NSString).expandingTildeInPath)
        }
        return DoumiConfig.defaultConfigURL()
    }

    func loadConfig() throws -> DoumiConfig {
        let url = resolvedConfigURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DoumiError.configNotFound(url)
        }
        return try DoumiConfig.load(from: url)
    }

    func applyLogging(cfg: DoumiConfig) {
        Logger.level = verbose ? .debug : cfg.global.logLevel
    }
}

// MARK: - watch

struct Watch: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Watch directories and apply rules in the foreground"
    )

    @OptionGroup var opts: SharedOptions

    func run() throws {
        let cfg = try opts.loadConfig()
        opts.applyLogging(cfg: cfg)

        let engine = Engine(config: cfg, dryRun: opts.dryRun || cfg.global.dryRun)
        let enabled = cfg.watch.filter { $0.enabled }
        guard !enabled.isEmpty else {
            print("No enabled watchers in config.")
            return
        }

        let watcher = DirectoryWatcher(engine: engine, watchers: enabled)

        // Handle Ctrl+C gracefully
        let src = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        src.setEventHandler {
            print("\nDoumi stopped.")
            watcher.stop()
            Doumi.exit(withError: nil)
        }
        signal(SIGINT, SIG_IGN)
        src.resume()

        watcher.startBlocking()  // sets up streams then calls dispatchMain()
    }
}

// MARK: - run (one-shot scan)

struct Run: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Apply rules to existing files in watched directories (one-shot)"
    )

    @OptionGroup var opts: SharedOptions

    @Argument(help: "Specific path to process (defaults to all watched paths)")
    var path: String?

    func run() throws {
        let cfg = try opts.loadConfig()
        opts.applyLogging(cfg: cfg)

        let engine = Engine(config: cfg, dryRun: opts.dryRun || cfg.global.dryRun)

        for watcher in cfg.watch where watcher.enabled {
            let rootExpanded = (watcher.path as NSString).expandingTildeInPath

            if let target = path {
                let targetExpanded = (target as NSString).expandingTildeInPath
                guard targetExpanded.hasPrefix(rootExpanded) || rootExpanded == targetExpanded else {
                    continue
                }
            }

            let displayName = watcher.name ?? watcher.path
            Logger.info("Scanning '\(displayName)'…")
            engine.scanDirectory(watcher: watcher)
        }

        Logger.info("Done.")
    }
}

// MARK: - validate

struct Validate: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Validate config syntax, regexes, sizes, durations, and actions"
    )

    @OptionGroup var opts: SharedOptions

    func run() throws {
        let url = opts.resolvedConfigURL()
        let cfg = try opts.loadConfig()
        let issues = cfg.validate()

        let errors = issues.filter { $0.severity == .error }
        let warnings = issues.filter { $0.severity == .warning }

        print("Config: \(url.path)")
        print("  \(cfg.watch.count) watcher(s)")
        for w in cfg.watch {
            let name = w.name ?? w.path
            let status = w.enabled ? "enabled" : "disabled"
            print("  • \(name) (\(w.path)) [\(status)] — \(w.rules.count) rule(s)")
            for r in w.rules {
                let rname = r.name ?? "<unnamed>"
                let rs = r.enabled ? "" : " [disabled]"
                print("    - \(rname)\(rs): \(r.conditions.count) condition(s), \(r.actions.count) action(s)")
            }
        }

        if !errors.isEmpty {
            print("\nErrors (\(errors.count)):")
            for issue in errors {
                print("  ✗ [error] \(issue.context): \(issue.message)")
            }
        }

        if !warnings.isEmpty {
            print("\nWarnings (\(warnings.count)):")
            for issue in warnings {
                print("  ⚠ [warning] \(issue.context): \(issue.message)")
            }
        }

        if !errors.isEmpty {
            print("\n✗ Validation failed with \(errors.count) error(s) and \(warnings.count) warning(s).")
            throw ExitCode.failure
        } else if !warnings.isEmpty {
            print("\n✓ Config valid with \(warnings.count) warning(s).")
        } else {
            print("\n✓ Config OK — 0 errors, 0 warnings.")
        }
    }
}

// MARK: - presets

struct Presets: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Browse curated preset packs and individual rule presets"
    )

    @Flag(name: .shortAndLong, help: "List all individual rule presets grouped by category")
    var all: Bool = false

    func run() throws {
        if all {
            print("Doumi Rule Presets (\(PresetLibrary.allPresets.count) total)\n")
            for category in PresetCategory.allCases {
                let items = PresetLibrary.presets(in: category)
                guard !items.isEmpty else { continue }
                print("── \(category.rawValue) (\(items.count))")
                for preset in items {
                    print("  • \(preset.id) — \(preset.name)")
                    print("      \(preset.suggestedPath) → \(preset.destinationPreview)")
                    print("      \(preset.description)")
                }
                print("")
            }
            return
        }

        print("Doumi Preset Packs (\(PresetLibrary.allPacks.count) curated workflows)\n")
        for pack in PresetLibrary.allPacks {
            let badge = pack.recommended ? " [Recommended]" : ""
            print("  \(pack.id) — \(pack.name)\(badge) (\(pack.presets.count) rules)")
            print("    \(pack.tagline)")
            print("    Folder tree:")
            for line in pack.folderTreePreview {
                print("      \(line)")
            }
            print("")
        }
        print("Quick start:")
        print("  doumi init                          # initialize with 'essentials'")
        print("  doumi init --pack essentials --pack developer")
        print("  doumi presets --all                 # list all \(PresetLibrary.allPresets.count) individual presets")
    }
}

// MARK: - init

struct Init: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "init",
        abstract: "Generate a starter config.yaml from one or more preset packs"
    )

    @Option(name: .shortAndLong, help: "Config file path (defaults to ~/.config/doumi/config.yaml)")
    var config: String?

    @Option(
        name: .shortAndLong,
        help: "Preset pack ID to install (repeatable; defaults to 'essentials')"
    )
    var pack: [String] = []

    @Flag(name: .shortAndLong, help: "Overwrite an existing config file")
    var force: Bool = false

    @Flag(name: .shortAndLong, help: "Print generated YAML without writing to disk")
    var dryRun: Bool = false

    func run() throws {
        let targetURL: URL = {
            if let c = config {
                return URL(filePath: (c as NSString).expandingTildeInPath)
            }
            return DoumiConfig.defaultConfigURL()
        }()

        let requestedIDs = pack.isEmpty ? ["essentials"] : pack.map { $0.lowercased() }
        let availableIDs = PresetLibrary.allPacks.map(\.id).joined(separator: ", ")

        var selectedPacks: [PresetPack] = []
        for id in requestedIDs {
            guard let found = PresetLibrary.pack(id: id) else {
                throw ValidationError("Unknown preset pack '\(id)'. Available packs: \(availableIDs)")
            }
            if !selectedPacks.contains(where: { $0.id == found.id }) {
                selectedPacks.append(found)
            }
        }

        if !dryRun && !force && FileManager.default.fileExists(atPath: targetURL.path) {
            throw ValidationError("Config already exists at \(targetURL.path). Pass --force to overwrite.")
        }

        var cfg = DoumiConfig()
        var totalRulesAdded = 0
        for p in selectedPacks {
            totalRulesAdded += PresetLibrary.applyPack(p, to: &cfg)
        }

        let yaml = try cfg.toYAML()
        if dryRun {
            print(yaml)
            return
        }

        let parentDir = targetURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        try yaml.write(to: targetURL, atomically: true, encoding: .utf8)

        let packNames = selectedPacks.map { "\($0.name) (\($0.id))" }.joined(separator: ", ")
        print("✓ Created config: \(targetURL.path)")
        print("  Packs:    \(packNames)")
        print("  Watchers: \(cfg.watch.count) | Rules: \(totalRulesAdded)")

        print("\nFolder tree:")
        var seenLines: Set<String> = []
        for p in selectedPacks {
            for line in p.folderTreePreview where seenLines.insert(line).inserted {
                print("  • \(line)")
            }
        }

        print("\nNext steps:")
        print("  doumi validate                      # inspect & verify your rules")
        print("  doumi run --dry-run                 # preview what would move")
        print("  doumi watch                         # start watching in foreground")
    }
}

// MARK: - install / uninstall LaunchAgent

struct Install: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Install LaunchAgent to start Doumi automatically at login"
    )

    @OptionGroup var opts: SharedOptions

    func run() throws {
        let exePath = Bundle.main.executablePath
            ?? ProcessInfo.processInfo.arguments[0]
        let configPath = opts.resolvedConfigURL().path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let logsDir = "\(home)/Library/Logs"
        let agentsDir = "\(home)/Library/LaunchAgents"

        let plist = """
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.doumi.daemon</string>
    <key>ProgramArguments</key>
    <array>
        <string>\(exePath)</string>
        <string>--config</string>
        <string>\(configPath)</string>
        <string>watch</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>\(logsDir)/doumi.log</string>
    <key>StandardErrorPath</key>
    <string>\(logsDir)/doumi.error.log</string>
</dict>
</plist>
"""
        try FileManager.default.createDirectory(atPath: agentsDir, withIntermediateDirectories: true)
        let plistPath = "\(agentsDir)/com.doumi.daemon.plist"
        try plist.write(toFile: plistPath, atomically: true, encoding: .utf8)

        let p = Process()
        p.executableURL = URL(filePath: "/bin/launchctl")
        p.arguments = ["load", plistPath]
        try p.run(); p.waitUntilExit()

        print("✓ Installed LaunchAgent: \(plistPath)")
        print("  Doumi will start automatically at login.")
        print("  Logs: \(logsDir)/doumi.log")
    }
}

struct Uninstall: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Remove the Doumi LaunchAgent"
    )

    func run() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let plistPath = "\(home)/Library/LaunchAgents/com.doumi.daemon.plist"

        let p = Process()
        p.executableURL = URL(filePath: "/bin/launchctl")
        p.arguments = ["unload", plistPath]
        try? p.run(); p.waitUntilExit()

        if FileManager.default.fileExists(atPath: plistPath) {
            try FileManager.default.removeItem(atPath: plistPath)
            print("✓ Removed LaunchAgent.")
        } else {
            print("LaunchAgent not installed.")
        }
    }
}
