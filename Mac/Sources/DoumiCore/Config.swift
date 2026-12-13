public import Foundation
internal import Yams

// MARK: - Top-level Config

public struct DoumiConfig: Codable, Sendable {
    public var global: GlobalConfig = .init()
    public var watch: [WatcherConfig] = []
    public init() {}
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        global = try c.decodeIfPresent(GlobalConfig.self, forKey: .global) ?? .init()
        watch  = try c.decodeIfPresent([WatcherConfig].self, forKey: .watch) ?? []
    }
}

public struct TrashSettings: Codable, Equatable, Sendable {
    public var scheduledDeletion: Bool = false
    public var deleteAfterDays: Int = 30
    public var sizeBasedDeletion: Bool = false
    public var maxSizeMB: Int = 5000
    public init() {}
    enum CodingKeys: String, CodingKey {
        case scheduledDeletion = "scheduled_deletion", deleteAfterDays = "delete_after_days"
        case sizeBasedDeletion = "size_based_deletion", maxSizeMB = "max_size_mb"
    }
}

public struct GlobalConfig: Codable, Sendable {
    public var dryRun: Bool = false
    public var logLevel: LogLevel = .info
    public var trash: TrashSettings = .init()
    public var ignoreInProgress: Bool = true
    public init() {}
    enum CodingKeys: String, CodingKey {
        case dryRun = "dry_run", logLevel = "log_level", trash, ignoreInProgress = "ignore_in_progress"
    }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dryRun           = try c.decodeIfPresent(Bool.self, forKey: .dryRun) ?? false
        logLevel         = try c.decodeIfPresent(LogLevel.self, forKey: .logLevel) ?? .info
        trash            = try c.decodeIfPresent(TrashSettings.self, forKey: .trash) ?? .init()
        ignoreInProgress = try c.decodeIfPresent(Bool.self, forKey: .ignoreInProgress) ?? true
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(dryRun, forKey: .dryRun); try c.encode(logLevel, forKey: .logLevel)
        try c.encode(ignoreInProgress, forKey: .ignoreInProgress)
        if trash != TrashSettings() { try c.encode(trash, forKey: .trash) }
    }
}

public enum LogLevel: String, Codable, CaseIterable, Comparable, Sendable {
    case debug, info, warn, error
    private var rank: Int { switch self { case .debug: 0; case .info: 1; case .warn: 2; case .error: 3 } }
    public static func < (l: Self, r: Self) -> Bool { l.rank < r.rank }
}

public struct WatcherConfig: Codable, Identifiable, Sendable {
    public var id: UUID = UUID()
    public var name: String?
    public var path: String
    public var recursive: Bool = false
    public var enabled: Bool = true
    public var rules: [RuleConfig] = []
    public init(path: String) { self.path = path }
    enum CodingKeys: String, CodingKey { case name, path, recursive, enabled, rules }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name      = try c.decodeIfPresent(String.self, forKey: .name)
        path      = try c.decode(String.self, forKey: .path)
        recursive = try c.decodeIfPresent(Bool.self, forKey: .recursive) ?? false
        enabled   = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        rules     = try c.decodeIfPresent([RuleConfig].self, forKey: .rules) ?? []
    }
}

public struct RuleConfig: Codable, Identifiable, Sendable {
    public var id: UUID = UUID()
    public var name: String?
    public var match: MatchMode = .all
    public var conditions: [Condition] = []
    public var actions: [Action] = []
    public var enabled: Bool = true
    public var stop: Bool = true
    public init() {}
    enum CodingKeys: String, CodingKey { case name, match, conditions, actions, enabled, stop }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name       = try c.decodeIfPresent(String.self, forKey: .name)
        match      = try c.decodeIfPresent(MatchMode.self, forKey: .match) ?? .all
        conditions = try c.decodeIfPresent([Condition].self, forKey: .conditions) ?? []
        actions    = try c.decodeIfPresent([Action].self, forKey: .actions) ?? []
        enabled    = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        stop       = try c.decodeIfPresent(Bool.self, forKey: .stop) ?? true
    }
}

public enum MatchMode: String, Codable, Sendable { case all, any, none }

// MARK: - Conditions & Actions

public struct Condition: Codable, Sendable {
    public let type: ConditionType
    public var glob: String?; public var regex: String?; public var equals: String?
    public var contains: String?; public var startsWith: String?; public var endsWith: String?
    public var notGlob: String?; public var oneOf: [String]?; public var not: String?
    public var notOneOf: [String]?; public var gt: String?; public var lt: String?
    public var gte: String?; public var lte: String?; public var olderThan: String?
    public var newerThan: String?; public var inTheNext: String?; public var notInTheNext: String?
    public var basis: AgeBasis?; public var run: String?
    public var beforeDate: String?; public var afterDate: String?
    public var atTime: String?; public var beforeTime: String?; public var afterTime: String?
    public var isBlank: Bool?; public var didChange: Bool?
    public var depth: Int?; public var fileCount: Int?; public var colorLabelValue: Int?; public var locked: Bool?
    public init(type: ConditionType) { self.type = type }
    enum CodingKeys: String, CodingKey {
        case type, glob, regex, contains, run, not, depth, locked, gt, lt, gte, lte, basis
        case equals = "is", startsWith = "starts_with", endsWith = "ends_with"
        case notGlob = "not_glob", oneOf = "one_of", notOneOf = "not_one_of"
        case olderThan = "older_than", newerThan = "newer_than"
        case inTheNext = "in_the_next", notInTheNext = "not_in_the_next"
        case beforeDate = "before_date", afterDate = "after_date"
        case atTime = "at_time", beforeTime = "before_time", afterTime = "after_time"
        case isBlank = "is_blank", didChange = "did_change"
        case fileCount = "file_count", colorLabelValue = "color_label_value"
    }
}

public enum ConditionType: String, Codable, Sendable {
    case name, size, age, kind, script, tags, comment, locked, contents
    case ext = "extension", fullName = "full_name", colorLabel = "color_label"
    case sourceURL = "source_url", subfolderDepth = "subfolder_depth", subItemCount = "sub_item_count"
    case anyFile = "any_file", currentTime = "current_time"
    case passesAppleScript = "passes_applescript", passesJavaScript = "passes_javascript"
}

public enum AgeBasis: String, Codable, CaseIterable, Sendable {
    case modified, created, added, lastOpened = "last_opened"
}

public struct Action: Codable, Sendable {
    public let type: ActionType
    public var to: String?; public var createDirs: Bool?; public var onConflict: ConflictStrategy?
    public var command: String?; public var message: String?; public var title: String?
    public var with: String?; public var tags: [String]?; public var colorLabel: Int?
    public init(type: ActionType) { self.type = type }
    enum CodingKeys: String, CodingKey {
        case type, to, message, title, with, command, tags
        case createDirs = "create_dirs", onConflict = "on_conflict", colorLabel = "color_label"
    }
}

public enum ActionType: String, Codable, Sendable {
    case move, rename, trash, delete, run, notify, log, archive, unarchive
    case fileCopy = "copy", openWith = "open"
    case addTags = "add_tags", removeTags = "remove_tags", setColorLabel = "set_color_label"
    case addComment = "add_comment", toggleExtension = "toggle_extension", toggleLock = "toggle_lock"
    case makeAlias = "make_alias", showInFinder = "show_in_finder"
    case importMusic = "import_music", importPhotos = "import_photos", importTV = "import_tv"
    case runJavaScript = "run_javascript", runAutomator = "run_automator", continueMatching = "continue_matching"
}

public enum ConflictStrategy: String, Codable, Sendable { case rename, skip, overwrite, error }

// MARK: - Validation & Execution Events

public struct ValidationIssue: Sendable, Identifiable {
    public enum Severity: String, Sendable { case warning, error }
    public let id: UUID; public let severity: Severity; public let message: String; public let context: String
    public init(id: UUID = UUID(), severity: Severity, message: String, context: String) {
        self.id = id; self.severity = severity; self.message = message; self.context = context
    }
}

public struct ExecutionEvent: Identifiable, Sendable {
    public let id: UUID; public let timestamp: Date; public let watcherName: String; public let ruleName: String
    public let actionType: ActionType; public let sourceURL: URL; public let destinationURL: URL?
    public let dryRun: Bool; public let succeeded: Bool; public let message: String
    public init(
        id: UUID = UUID(), timestamp: Date = Date(), watcherName: String, ruleName: String,
        actionType: ActionType, sourceURL: URL, destinationURL: URL? = nil,
        dryRun: Bool, succeeded: Bool, message: String
    ) {
        self.id = id; self.timestamp = timestamp; self.watcherName = watcherName; self.ruleName = ruleName
        self.actionType = actionType; self.sourceURL = sourceURL; self.destinationURL = destinationURL
        self.dryRun = dryRun; self.succeeded = succeeded; self.message = message
    }
    public var canUndo: Bool {
        !dryRun && succeeded && (actionType == .move || actionType == .rename) && destinationURL != nil
    }
}

// MARK: - Validation, Loading & Errors

extension DoumiConfig {
    public func validate() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []; var seen: Set<String> = []; let fm = FileManager.default
        func add(_ sev: ValidationIssue.Severity, _ msg: String, _ ctx: String) {
            issues.append(ValidationIssue(severity: sev, message: msg, context: ctx))
        }
        for w in watch {
            let wLabel = w.name ?? w.path
            let expanded = (w.path as NSString).expandingTildeInPath
            if !fm.fileExists(atPath: expanded) { add(.warning, "Watched path does not exist: \(w.path)", wLabel) }
            if !seen.insert(URL(filePath: expanded).standardizedFileURL.path).inserted {
                add(.warning, "Duplicate watched path: \(w.path)", wLabel)
            }
            for rule in w.rules {
                let rCtx = "\(wLabel) › \(rule.name ?? "<unnamed>")"
                if rule.actions.isEmpty { add(.warning, "Rule has no actions", rCtx) }
                for c in rule.conditions {
                    if let p = c.regex {
                        do { _ = try Regex(p) }
                        catch { add(.error, "Invalid regex pattern '\(p)': \(error.localizedDescription)", rCtx) }
                    }
                    if c.type == .size {
                        for (k, v) in [("gt", c.gt), ("lt", c.lt), ("gte", c.gte), ("lte", c.lte)] where v != nil {
                            if let s = v, parseBytes(s) == nil { add(.error, "Invalid size string '\(s)' in '\(k)'", rCtx) }
                        }
                    }
                    for (k, v) in [("older_than", c.olderThan), ("newer_than", c.newerThan),
                                   ("in_the_next", c.inTheNext), ("not_in_the_next", c.notInTheNext)] where v != nil {
                        if let s = v, parseDurationSeconds(s) == nil { add(.error, "Invalid duration string '\(s)' in '\(k)'", rCtx) }
                    }
                }
                for a in rule.actions where a.type == .move || a.type == .fileCopy || a.type == .rename {
                    if (a.to?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty {
                        add(.error, "Action '\(a.type.rawValue)' is missing required 'to' destination", rCtx)
                    }
                }
            }
        }
        return issues
    }

    public static func load(from url: URL) throws -> DoumiConfig {
        try YAMLDecoder().decode(DoumiConfig.self, from: String(contentsOf: url, encoding: .utf8))
    }
    public func toYAML() throws -> String { try YAMLEncoder().encode(self) }
    public static func defaultConfigURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/doumi/config.yaml")
    }
}

public enum DoumiError: LocalizedError, Sendable {
    case destinationExists(URL), tooManyConflicts(URL), configNotFound(URL)
    public var errorDescription: String? {
        switch self {
        case .destinationExists(let u): "Destination exists: \(u.path)"
        case .tooManyConflicts(let u):  "Too many conflicts: \(u.path)"
        case .configNotFound(let u):    "Config not found: \(u.path)"
        }
    }
}
