public import Foundation
internal import Darwin
internal import PDFKit

public struct RuleMatchPreview: Identifiable, Sendable {
    public let id: UUID; public let watcherName: String; public let watcherPath: String
    public let ruleName: String; public let sourceURL: URL
    public let actionSummaries: [String]; public let predictedDestination: URL?

    public init(id: UUID = UUID(), watcherName: String, watcherPath: String, ruleName: String,
                sourceURL: URL, actionSummaries: [String], predictedDestination: URL? = nil) {
        self.id = id; self.watcherName = watcherName; self.watcherPath = watcherPath
        self.ruleName = ruleName; self.sourceURL = sourceURL
        self.actionSummaries = actionSummaries; self.predictedDestination = predictedDestination
    }
}

public final class Engine: Sendable {
    public let config: DoumiConfig; public let dryRun: Bool; public let onEvent: (@Sendable (ExecutionEvent) -> Void)?
    private let queue = DispatchQueue(label: "com.doumi.engine", qos: .utility)
    public static let inProgressExtensions: Set<String> = ["crdownload", "download", "part", "opdownload", "filepart", "partial", "tmp", "temp", "aria2"]
    public init(config: DoumiConfig, dryRun: Bool, onEvent: (@Sendable (ExecutionEvent) -> Void)? = nil) {
        self.config = config; self.dryRun = dryRun; self.onEvent = onEvent
    }

    public func shouldIgnoreFile(_ url: URL) -> Bool {
        guard config.global.ignoreInProgress else { return false }
        let name = url.lastPathComponent
        return Self.inProgressExtensions.contains(url.pathExtension.lowercased())
            || name.hasPrefix("~$") || name.hasPrefix("._")
            || name == ".localized" || name.hasPrefix(".com.apple.timemachine")
    }

    public func handle(url: URL, watcher: WatcherConfig) {
        queue.async {
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            guard !self.shouldIgnoreFile(url) else { Logger.debug("Ignored: \(url.lastPathComponent)"); return }
            _ = self.processFile(url: url, watcher: watcher)
        }
    }

    public func scanDirectory(watcher: WatcherConfig) {
        let fm = FileManager.default, root = (watcher.path as NSString).expandingTildeInPath
        guard fm.fileExists(atPath: root) else { Logger.warn("Path does not exist: \(root)"); return }
        let opts: FileManager.DirectoryEnumerationOptions = watcher.recursive ? [] : [.skipsSubdirectoryDescendants]
        guard let it = fm.enumerator(at: URL(filePath: root), includingPropertiesForKeys: nil, options: opts) else { return }
        for case let fileURL as URL in it where !shouldIgnoreFile(fileURL) { _ = processFile(url: fileURL, watcher: watcher) }
    }

    @discardableResult public func runSingleFile(url: URL, watcher: WatcherConfig) -> Bool {
        FileManager.default.fileExists(atPath: url.path) && !shouldIgnoreFile(url) && processFile(url: url, watcher: watcher)
    }

    public func previewFile(url: URL, watcher: WatcherConfig) -> RuleMatchPreview? {
        guard FileManager.default.fileExists(atPath: url.path), !shouldIgnoreFile(url) else { return nil }
        for rule in watcher.rules where rule.enabled && matchesRule(url: url, rule: rule, watcher: watcher) {
            var cur = url, predicted: URL?, summaries: [String] = []
            for action in rule.actions {
                let (summary, dest) = summarizeAction(url: cur, action: action, ctx: TemplateContext(url: cur))
                summaries.append(summary)
                if let dest { predicted = dest; if action.type == .move || action.type == .rename { cur = dest } }
            }
            return RuleMatchPreview(watcherName: watcher.name ?? watcher.path, watcherPath: watcher.path,
                                    ruleName: rule.name ?? "<unnamed>", sourceURL: url,
                                    actionSummaries: summaries, predictedDestination: predicted)
        }
        return nil
    }

    public func previewFileAcrossWatchers(url: URL) -> RuleMatchPreview? {
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        var direct: [WatcherConfig] = [], fallback: [WatcherConfig] = []
        for w in config.watch where w.enabled {
            let root = URL(filePath: (w.path as NSString).expandingTildeInPath).resolvingSymlinksInPath().standardizedFileURL.path
            if parent == root || (w.recursive && parent.hasPrefix(root == "/" ? "/" : root + "/")) { direct.append(w) }
            else { fallback.append(w) }
        }
        for w in direct + fallback { if let m = previewFile(url: url, watcher: w) { return m } }
        return nil
    }

    public static func undoMove(from destination: URL, to original: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: destination.path) else { throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: destination.path]) }
        if fm.fileExists(atPath: original.path) && !isSameFileResource(destination, original) { throw DoumiError.destinationExists(original) }
        try fm.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: destination, to: original)
        Logger.info("Undo move: \(destination.lastPathComponent) → \(original.path)")
    }

    // MARK: - Rule Matching

    @discardableResult
    private func processFile(url: URL, watcher: WatcherConfig) -> Bool {
        var cur = url, matched = false
        for rule in watcher.rules where rule.enabled {
            guard FileManager.default.fileExists(atPath: cur.path) else { break }
            guard matchesRule(url: cur, rule: rule, watcher: watcher) else { continue }
            matched = true
            Logger.info("  ✓ rule '\(rule.name ?? "<unnamed>")': \(cur.lastPathComponent)")
            if let next = executeActions(url: cur, rule: rule, watcher: watcher) { cur = next }
            if rule.stop && !rule.actions.contains(where: { $0.type == .continueMatching }) { break }
        }
        return matched
    }

    private func matchesRule(url: URL, rule: RuleConfig, watcher: WatcherConfig) -> Bool {
        if rule.conditions.isEmpty { return true }
        switch rule.match {
        case .all:  return rule.conditions.allSatisfy { checkCondition(url: url, c: $0, watcher: watcher) }
        case .any:  return rule.conditions.contains   { checkCondition(url: url, c: $0, watcher: watcher) }
        case .none: return !rule.conditions.contains  { checkCondition(url: url, c: $0, watcher: watcher) }
        }
    }

    private func checkCondition(url: URL, c: Condition, watcher: WatcherConfig) -> Bool {
        switch c.type {
        case .name, .fullName:   return matchesString(url.lastPathComponent, against: c)
        case .ext:               return matchesString(url.pathExtension, against: c)
        case .comment:           return matchesString(finderComment(forFile: url.path).trimmingCharacters(in: .whitespacesAndNewlines), against: c)
        case .size:              return checkSize(url: url, c: c)
        case .age:               return checkAge(url: url, c: c)
        case .kind:              return checkKind(url: url, c: c)
        case .tags:              return checkTags(url: url, c: c)
        case .colorLabel:        return checkColorLabel(url: url, c: c)
        case .locked:            return c.locked.map { ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.immutable] as? Bool) == $0 } ?? true
        case .contents:          return checkContents(url: url, c: c)
        case .sourceURL:         return checkSourceURL(url: url, c: c)
        case .subfolderDepth:    return checkDepth(url: url, c: c, watcher: watcher)
        case .subItemCount:
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return false }
            return matchesInt((try? FileManager.default.contentsOfDirectory(atPath: url.path))?.count ?? 0, exact: c.fileCount, against: c)
        case .currentTime:
            let now = Date()
            if let t = c.atTime, !matchesTimeOfDay(now, t, .equals) { return false }
            if let t = c.beforeTime, !matchesTimeOfDay(now, t, .before) { return false }
            if let t = c.afterTime, !matchesTimeOfDay(now, t, .after) { return false }
            return c.inTheNext.flatMap(parseDurationSeconds).map { $0 > 0 } ?? true
        case .anyFile:           return true
        case .script:            return c.run.map { runProcess("/bin/sh", args: ["-c", $0], env: scriptEnv(url)).status == 0 } ?? false
        case .passesAppleScript: return c.run.map { runAppleScript($0, env: scriptEnv(url)).status == 0 } ?? false
        case .passesJavaScript:  return c.run.map { runJXA($0, env: scriptEnv(url)).status == 0 } ?? false
        }
    }

    private func matchesString(_ value: String, against c: Condition) -> Bool {
        if c.isBlank == true { return value.isEmpty }
        if c.isBlank == false && value.isEmpty { return false }
        let lower = value.lowercased()
        if let p = c.glob,       !globMatch(pattern: p, name: value) { return false }
        if let p = c.notGlob,     globMatch(pattern: p, name: value) { return false }
        if let r = c.regex,      !regexMatch(r, in: value)           { return false }
        if let e = c.equals,      lower != e.lowercased()            { return false }
        if let n = c.not,         lower == n.lowercased()            { return false }
        if let s = c.contains,   !value.localizedCaseInsensitiveContains(s) { return false }
        if let p = c.startsWith, !lower.hasPrefix(p.lowercased())    { return false }
        if let s = c.endsWith,   !lower.hasSuffix(s.lowercased())    { return false }
        if let l = c.oneOf,      !l.contains(where: { $0.lowercased() == lower }) { return false }
        if let l = c.notOneOf,    l.contains(where: { $0.lowercased() == lower }) { return false }
        return true
    }

    private func matchesInt(_ value: Int, exact: Int?, against c: Condition) -> Bool {
        if let e = exact, value != e { return false }
        if let s = c.equals, let n = Int(s), value != n { return false }
        if let s = c.gt,  let n = Int(s), value <= n { return false }
        if let s = c.lt,  let n = Int(s), value >= n { return false }
        if let s = c.gte, let n = Int(s), value <  n { return false }
        if let s = c.lte, let n = Int(s), value >  n { return false }
        return true
    }

    private func checkSize(url: URL, c: Condition) -> Bool {
        guard let sz = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64 else { return false }
        if let b = c.gt.flatMap(parseBytes),  sz <= b { return false }
        if let b = c.lt.flatMap(parseBytes),  sz >= b { return false }
        if let b = c.gte.flatMap(parseBytes), sz <  b { return false }
        if let b = c.lte.flatMap(parseBytes), sz >  b { return false }
        return true
    }

    private func checkAge(url: URL, c: Condition) -> Bool {
        let date: Date? = switch c.basis ?? .modified {
        case .modified:   try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        case .created:    try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
        case .added:      { let v = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey]); return v?.addedToDirectoryDate ?? v?.creationDate }()
        case .lastOpened: try? url.resourceValues(forKeys: [.contentAccessDateKey]).contentAccessDate
        }
        guard let date else { return c.isBlank == true }
        if c.isBlank == true { return false }
        let age = Date().timeIntervalSince(date)
        if let n = c.olderThan.flatMap(parseDurationSeconds),    age < n { return false }
        if let n = c.newerThan.flatMap(parseDurationSeconds),    age > n { return false }
        if let n = c.inTheNext.flatMap(parseDurationSeconds),    age > -n { return false }
        if let n = c.notInTheNext.flatMap(parseDurationSeconds), age < 0 && age >= -n { return false }
        if let d = c.beforeDate.flatMap(parseISODate), date >= d { return false }
        if let d = c.afterDate.flatMap(parseISODate),  date <= d { return false }
        if let t = c.atTime,     !matchesTimeOfDay(date, t, .equals) { return false }
        if let t = c.beforeTime, !matchesTimeOfDay(date, t, .before) { return false }
        if let t = c.afterTime,  !matchesTimeOfDay(date, t, .after)  { return false }
        return true
    }

    private enum TimeMode { case equals, before, after }
    private func matchesTimeOfDay(_ date: Date, _ str: String, _ mode: TimeMode) -> Bool {
        let p = str.split(separator: ":").compactMap { Int($0) }; guard p.count >= 2 else { return false }
        let cal = Calendar.current, cur = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date), tgt = p[0] * 60 + p[1]
        return switch mode { case .equals: abs(cur - tgt) <= 1; case .before: cur < tgt; case .after: cur > tgt }
    }

    private func parseISODate(_ s: String) -> Date? {
        let p = s.trimmingCharacters(in: .whitespaces).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let comps = DateComponents(year: p[0], month: p[1], day: p[2])
        return comps.isValidDate(in: cal) ? cal.date(from: comps) : nil
    }

    private func checkColorLabel(url: URL, c: Condition) -> Bool {
        let idx = (try? url.resourceValues(forKeys: [.labelNumberKey]).labelNumber) ?? 0
        if c.isBlank == true { return idx == 0 }
        if c.isBlank == false && idx == 0 { return false }
        if let t = c.colorLabelValue { return (c.not.map { $0.lowercased() != "false" } ?? false) ? (idx != t) : (idx == t) }
        if let n = c.not.flatMap(Int.init) { return idx != n }
        if let e = c.equals.flatMap(Int.init) { return idx == e }
        return true
    }

    private func checkContents(url: URL, c: Condition) -> Bool {
        let text: String
        if url.pathExtension.lowercased() == "pdf" {
            guard let extracted = PDFDocument(url: url)?.string else { return c.isBlank == true }
            text = extracted
        } else {
            guard let sz = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? UInt64,
                  sz <= 2_097_152, let loaded = try? String(contentsOf: url, encoding: .utf8) else { return false }
            text = loaded
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isBlank == true { return trimmed.isEmpty }
        if c.isBlank == false && trimmed.isEmpty { return false }
        var sub = c; sub.isBlank = nil
        return matchesString(text, against: sub)
    }

    private func checkSourceURL(url: URL, c: Condition) -> Bool {
        let sources = sourceURLs(forFile: url.path)
        if c.isBlank == true { return sources.isEmpty }
        if c.isBlank == false && sources.isEmpty { return false }
        if let s = c.contains, !sources.joined(separator: " ").localizedCaseInsensitiveContains(s) { return false }
        if let p = c.notGlob, sources.contains(where: { globMatch(pattern: p, name: $0) }) { return false }
        var sub = c; sub.isBlank = nil; sub.contains = nil; sub.notGlob = nil
        let needsItem = sub.glob != nil || sub.regex != nil || sub.startsWith != nil || sub.endsWith != nil
            || sub.equals != nil || sub.not != nil || sub.oneOf != nil || sub.notOneOf != nil
        return !needsItem || sources.contains { matchesString($0, against: sub) }
    }

    private func checkDepth(url: URL, c: Condition, watcher: WatcherConfig) -> Bool {
        let base = URL(filePath: (watcher.path as NSString).expandingTildeInPath).resolvingSymlinksInPath().standardizedFileURL.path
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        let path = parent == "/" ? "/\(url.lastPathComponent)" : "\(parent)/\(url.lastPathComponent)"
        let rel: Substring
        if path == base { rel = "" } else if base == "/" { rel = path.dropFirst(1) }
        else if path.hasPrefix(base + "/") { rel = path.dropFirst(base.count + 1) } else { return false }
        return matchesInt(rel.split(separator: "/").count, exact: c.depth, against: c)
    }

    private func checkKind(url: URL, c: Condition) -> Bool {
        if let k = c.equals, !matchesKind(url, kind: k) { return false }
        if let k = c.not,     matchesKind(url, kind: k) { return false }
        if let l = c.oneOf, !l.isEmpty, !l.contains(where: { matchesKind(url, kind: $0) }) { return false }
        if let l = c.notOneOf, l.contains(where: { matchesKind(url, kind: $0) }) { return false }
        return true
    }

    private func matchesKind(_ url: URL, kind: String) -> Bool {
        guard let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isAliasFileKey, .isPackageKey]) else { return false }
        let isDir = v.isDirectory == true, isSym = v.isSymbolicLink == true, isPkg = v.isPackage == true
        let ext = url.pathExtension.lowercased(), cat = TemplateContext.fileKindCategory(forExtension: ext)
        return switch kind.lowercased() {
        case "file": !isDir && !isSym
        case "directory", "folder": isDir
        case "symlink", "link": isSym
        case "alias": isSym || v.isAliasFile == true
        case "package", "app": isPkg
        case "image": !isDir && (cat == "Images" || ext == "svg")
        case "video": !isDir && cat == "Videos"
        case "audio": !isDir && cat == "Audio"
        case "document": !isDir && (cat == "Documents" || cat == "Spreadsheets" || cat == "Presentations")
        case "archive": !isDir && cat == "Archives"
        case "pdf": !isDir && ext == "pdf"
        case "code": !isDir && cat == "Code"
        case "installer": (ext == "app" && isPkg) || (!isDir && cat == "Installers")
        case "screenshot":
            !isDir && (isScreenCapture(forFile: url.path) || url.lastPathComponent.lowercased().hasPrefix("screenshot") || url.lastPathComponent.lowercased().hasPrefix("screen shot"))
        default: false
        }
    }

    private func checkTags(url: URL, c: Condition) -> Bool {
        var fresh = url; fresh.removeAllCachedResourceValues()
        let tags = (try? fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        if c.isBlank == true { return tags.isEmpty }
        if c.isBlank == false && tags.isEmpty { return false }
        let has: (String) -> Bool = { t in tags.contains { $0.caseInsensitiveCompare(t) == .orderedSame } }
        if let req = c.oneOf, !req.isEmpty, !req.contains(where: has) { return false }
        if let bad = c.notOneOf, !bad.isEmpty, bad.contains(where: has) { return false }
        if let eq = c.equals, !has(eq) { return false }
        if let neq = c.not, has(neq) { return false }
        return true
    }

    private func scriptEnv(_ url: URL) -> [String: String] {
        ProcessInfo.processInfo.environment.merging([
            "DOUMI_FILE": url.path, "DOUMI_NAME": url.deletingPathExtension().lastPathComponent, "DOUMI_EXT": url.pathExtension,
        ]) { $1 }
    }

    // MARK: - Actions

    private struct ActionOutcome {
        let nextURL: URL?; let destinationURL: URL?; let message: String
        init(next: URL? = nil, dest: URL? = nil, _ msg: String) { nextURL = next; destinationURL = dest; message = msg }
    }

    @discardableResult
    private func executeActions(url: URL, rule: RuleConfig, watcher: WatcherConfig) -> URL? {
        var cur = url, ctx = TemplateContext(url: cur)
        let wName = watcher.name ?? watcher.path, rName = rule.name ?? "<unnamed>"
        for action in rule.actions {
            do {
                let out = try executeAction(url: cur, action: action, ctx: ctx)
                onEvent?(ExecutionEvent(watcherName: wName, ruleName: rName, actionType: action.type, sourceURL: cur,
                                        destinationURL: out.destinationURL, dryRun: dryRun, succeeded: true, message: out.message))
                if let next = out.nextURL { cur = next; ctx = TemplateContext(url: cur) }
            } catch {
                Logger.error("    error in '\(rName)': \(error.localizedDescription)")
                onEvent?(ExecutionEvent(watcherName: wName, ruleName: rName, actionType: action.type, sourceURL: cur,
                                        destinationURL: nil, dryRun: dryRun, succeeded: false, message: error.localizedDescription))
                break
            }
        }
        return cur
    }

    private func resolveDestURL(from tpl: String, url: URL, ctx: TemplateContext) -> URL {
        var dest = URL(filePath: expandPath(tpl, context: ctx))
        if tpl.hasSuffix("/") || (try? dest.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            dest = dest.appendingPathComponent(url.lastPathComponent)
        }
        return dest
    }

    private enum TransferOp { case move, copy, rename }
    private func transferFile(url: URL, action: Action, ctx: TemplateContext, op: TransferOp) throws -> ActionOutcome {
        guard let tpl = action.to else { return ActionOutcome("Missing destination") }
        let dest = op == .rename
            ? url.deletingLastPathComponent().appendingPathComponent(expandTemplate(tpl, context: ctx))
            : resolveDestURL(from: tpl, url: url, ctx: ctx)
        if op != .copy && Self.isSamePath(url, dest) {
            Logger.debug("    skip (same path): \(url.lastPathComponent)"); return ActionOutcome("Skipped (same path)")
        }
        let strategy = action.onConflict ?? .rename
        guard let d = try resolveConflict(source: url, at: dest, strategy: strategy) else {
            Logger.info("    skip (exists): \(dest.lastPathComponent)"); return ActionOutcome("Skipped (exists): \(dest.lastPathComponent)")
        }
        let label = op == .rename ? d.lastPathComponent : d.path
        let (logV, dryV, pastV) = op == .copy ? ("COPY", "Copy", "Copied") : (op == .rename ? ("RENAME", "Rename", "Renamed") : ("MOVE", "Move", "Moved"))
        if dryRun { Logger.info("    [dry-run] \(logV) → \(label)"); return ActionOutcome(dest: d, "[dry-run] \(dryV) → \(label)") }
        let fm = FileManager.default
        if op != .rename && (action.createDirs ?? true) { try fm.createDirectory(at: d.deletingLastPathComponent(), withIntermediateDirectories: true) }
        if strategy == .overwrite && fm.fileExists(atPath: d.path) && !Self.isSameFileResource(url, d) { try fm.removeItem(at: d) }
        Logger.info("    \(logV) → \(label)")
        if op == .copy { try fm.copyItem(at: url, to: d) } else { try fm.moveItem(at: url, to: d) }
        return ActionOutcome(next: op == .copy ? nil : d, dest: d, "\(pastV) → \(label)")
    }

    private func mutateTags(url: URL, action: Action, ctx: TemplateContext, adding: Bool) throws -> ActionOutcome {
        let raw = action.tags ?? (action.message?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? [])
        let targets = raw.map { expandTemplate($0, context: ctx).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !targets.isEmpty else { return ActionOutcome("No tags specified") }
        let joined = targets.joined(separator: ", "), logV = adding ? "ADD TAGS" : "REMOVE TAGS"
        if dryRun { Logger.info("    [dry-run] \(logV): \(joined)"); return ActionOutcome("[dry-run] \(adding ? "Add" : "Remove") tags: \(joined)") }
        var fresh = url; fresh.removeAllCachedResourceValues()
        var tags = (try? fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        if adding { for t in targets where !tags.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) { tags.append(t) } }
        else { tags.removeAll { e in targets.contains { $0.caseInsensitiveCompare(e) == .orderedSame } } }
        try (fresh as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
        Logger.info("    \(logV): \(joined)")
        return ActionOutcome("\(adding ? "Added" : "Removed") tags: \(joined)")
    }

    private func executeAction(url: URL, action: Action, ctx: TemplateContext) throws -> ActionOutcome {
        let fm = FileManager.default
        func dry(_ log: String, _ msg: String, dest: URL? = nil) -> ActionOutcome {
            Logger.info("    [dry-run] \(log)"); return ActionOutcome(dest: dest, "[dry-run] \(msg)")
        }
        switch action.type {
        case .move:       return try transferFile(url: url, action: action, ctx: ctx, op: .move)
        case .fileCopy:   return try transferFile(url: url, action: action, ctx: ctx, op: .copy)
        case .rename:     return try transferFile(url: url, action: action, ctx: ctx, op: .rename)
        case .addTags:    return try mutateTags(url: url, action: action, ctx: ctx, adding: true)
        case .removeTags: return try mutateTags(url: url, action: action, ctx: ctx, adding: false)
        case .trash:
            if dryRun { return dry("TRASH", "Trash \(url.lastPathComponent)") }
            Logger.info("    TRASH"); var res: NSURL?; try fm.trashItem(at: url, resultingItemURL: &res)
            return ActionOutcome(dest: res as URL?, "Trashed \(url.lastPathComponent)")
        case .delete:
            if dryRun { return dry("DELETE", "Delete \(url.lastPathComponent)") }
            Logger.info("    DELETE"); try fm.removeItem(at: url); return ActionOutcome("Deleted \(url.lastPathComponent)")
        case .run:
            guard let cmd = action.command.map({ expandTemplate($0, context: ctx) }) else { return ActionOutcome("Missing command") }
            if dryRun { return dry("RUN: \(cmd)", "Run: \(cmd)") }
            Logger.info("    RUN: \(cmd)")
            let status = runProcess("/bin/sh", args: ["-c", cmd], env: scriptEnv(url)).status
            if status != 0 { Logger.warn("    command exited \(status)") }
            return ActionOutcome("Ran command (exit \(status))")
        case .notify:
            guard let msg = action.message.map({ expandTemplate($0, context: ctx) }) else { return ActionOutcome("Missing notification message") }
            let ttl = action.title.map { expandTemplate($0, context: ctx) } ?? "Doumi"
            if dryRun { return dry("NOTIFY: \(ttl) – \(msg)", "Notify: \(ttl) – \(msg)") }
            runAppleScript("display notification \"\(msg.replacingOccurrences(of: "\"", with: "\\\""))\" with title \"\(ttl.replacingOccurrences(of: "\"", with: "\\\""))\"")
            return ActionOutcome("Notified: \(ttl) – \(msg)")
        case .log:
            let msg = action.message.map { expandTemplate($0, context: ctx) } ?? "Processed: \(url.path)"
            Logger.info("    LOG: \(msg)"); return ActionOutcome(msg)
        case .openWith:
            if dryRun { return dry("OPEN", "Open \(url.lastPathComponent)") }
            runProcess("/usr/bin/open", args: action.with.map { ["-a", $0, url.path] } ?? [url.path])
            return ActionOutcome("Opened \(url.lastPathComponent)")
        case .setColorLabel:
            let idx = action.colorLabel ?? action.message.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
            if dryRun { return dry("SET COLOR LABEL: \(idx)", "Set color label \(idx)") }
            try (url as NSURL).setResourceValue(NSNumber(value: idx), forKey: .labelNumberKey)
            Logger.info("    SET COLOR LABEL: \(idx)"); return ActionOutcome("Set color label \(idx)")
        case .addComment:
            guard let c = action.message.map({ expandTemplate($0, context: ctx) }) else { return ActionOutcome("Missing comment") }
            if dryRun { return dry("ADD COMMENT: \(c)", "Add comment: \(c)") }
            try setFinderComment(c, forFile: url.path); return ActionOutcome("Set comment: \(c)")
        case .toggleExtension, .toggleLock:
            let isLock = action.type == .toggleLock
            if dryRun { return dry("TOGGLE \(isLock ? "LOCK" : "EXTENSION")", "Toggle \(isLock ? "lock" : "extension")") }
            let key: FileAttributeKey = isLock ? .immutable : .extensionHidden
            let next = !((try? fm.attributesOfItem(atPath: url.path))?[key] as? Bool ?? false)
            try fm.setAttributes([key: next], ofItemAtPath: url.path)
            return ActionOutcome(isLock ? (next ? "Locked file" : "Unlocked file") : (next ? "Hid extension" : "Showed extension"))
        case .makeAlias:
            let dest = action.to.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : resolveDestURL(from: $0, url: url, ctx: ctx) }
                ?? url.deletingLastPathComponent().appendingPathComponent(ctx.ext.isEmpty ? "\(ctx.stem) alias" : "\(ctx.stem) alias.\(ctx.ext)")
            let strat = action.onConflict ?? .rename
            guard let d = try resolveConflict(source: url, at: dest, strategy: strat) else { return ActionOutcome("Skipped alias (exists): \(dest.lastPathComponent)") }
            if dryRun { return dry("MAKE ALIAS → \(d.path)", "Make alias → \(d.path)", dest: d) }
            if action.createDirs ?? true { try fm.createDirectory(at: d.deletingLastPathComponent(), withIntermediateDirectories: true) }
            if strat == .overwrite && fm.fileExists(atPath: d.path) { try fm.removeItem(at: d) }
            try fm.createSymbolicLink(at: d, withDestinationURL: url)
            return ActionOutcome(dest: d, "Created alias → \(d.path)")
        case .showInFinder:
            if dryRun { return dry("SHOW IN FINDER", "Show in Finder: \(url.lastPathComponent)") }
            runProcess("/usr/bin/open", args: ["-R", url.path]); return ActionOutcome("Revealed in Finder: \(url.lastPathComponent)")
        case .archive, .unarchive:
            let isArch = action.type == .archive
            let baseDir = action.to.map { expandPath($0, context: ctx) } ?? url.deletingLastPathComponent().path
            let dest = isArch ? URL(filePath: baseDir).appendingPathComponent("\(ctx.stem).zip") : URL(filePath: baseDir)
            if dryRun { return dry("\(isArch ? "ARCHIVE" : "UNARCHIVE") → \(dest.path)", "\(isArch ? "Archive" : "Unarchive") → \(dest.path)", dest: dest) }
            if action.createDirs ?? true { try fm.createDirectory(at: isArch ? dest.deletingLastPathComponent() : dest, withIntermediateDirectories: true) }
            runProcess("/usr/bin/ditto", args: isArch ? ["-c", "-k", "--keepParent", url.path, dest.path] : ["-x", "-k", url.path, dest.path])
            return ActionOutcome(dest: dest, "\(isArch ? "Archived" : "Unarchived") → \(dest.path)")
        case .importMusic, .importPhotos, .importTV:
            let app = action.type == .importMusic ? "Music" : (action.type == .importPhotos ? "Photos" : "TV")
            if dryRun { return dry("IMPORT \(app.uppercased())", "Import into \(app)") }
            runAppleScript(action.type == .importPhotos ? "tell app \"Photos\" to import {POSIX file \"\(url.path)\"}" : "tell app \"\(app)\" to add POSIX file \"\(url.path)\"")
            return ActionOutcome("Imported into \(app)")
        case .runJavaScript:
            guard let js = action.command.map({ expandTemplate($0, context: ctx) }) else { return ActionOutcome("Missing JavaScript") }
            return dryRun ? dry("RUN JS", "Run JavaScript") : ActionOutcome("Ran JavaScript (exit \(runJXA(js, env: scriptEnv(url)).status))")
        case .runAutomator:
            guard let wf = action.command else { return ActionOutcome("Missing Automator workflow") }
            return dryRun ? dry("RUN AUTOMATOR: \(wf)", "Run Automator: \(wf)") : ActionOutcome("Ran Automator (exit \(runProcess("/usr/bin/automator", args: ["-i", url.path, wf]).status))")
        case .continueMatching: return ActionOutcome("Continue matching rules")
        }
    }

    private func summarizeAction(url: URL, action: Action, ctx: TemplateContext) -> (String, URL?) {
        switch action.type {
        case .move, .fileCopy:
            let v = action.type == .move ? "Move" : "Copy"
            guard let tpl = action.to else { return ("\(v) (no destination)", nil) }
            let d = resolveDestURL(from: tpl, url: url, ctx: ctx); return ("\(v) → \(d.path)", d)
        case .rename:
            guard let tpl = action.to else { return ("Rename (no template)", nil) }
            let d = url.deletingLastPathComponent().appendingPathComponent(expandTemplate(tpl, context: ctx)); return ("Rename → \(d.lastPathComponent)", d)
        case .trash: return ("Move to Trash", nil)
        case .delete: return ("Delete permanently", nil)
        case .addTags, .removeTags:
            let t = (action.tags ?? []).map { expandTemplate($0, context: ctx) }.joined(separator: ", ")
            return ("\(action.type == .addTags ? "Add" : "Remove") tags: \(t)", nil)
        case .archive, .unarchive:
            let base = URL(filePath: action.to.map { expandPath($0, context: ctx) } ?? url.deletingLastPathComponent().path)
            let d = action.type == .archive ? base.appendingPathComponent("\(ctx.stem).zip") : base
            return ("\(action.type == .archive ? "Archive" : "Unarchive") → \(d.path)", d)
        case .notify: return ("Notify: \(action.title ?? "Doumi") – \(action.message.map { expandTemplate($0, context: ctx) } ?? "")", nil)
        case .log: return ("Log: \(action.message.map { expandTemplate($0, context: ctx) } ?? url.lastPathComponent)", nil)
        default: return (action.type.rawValue.replacingOccurrences(of: "_", with: " ").capitalized, nil)
        }
    }

    private func resolveConflict(source: URL, at dest: URL, strategy: ConflictStrategy) throws -> URL? {
        guard FileManager.default.fileExists(atPath: dest.path) else { return dest }
        if Self.isSameFileResource(source, dest) && source.lastPathComponent != dest.lastPathComponent { return dest }
        switch strategy {
        case .overwrite: return dest; case .skip: return nil; case .error: throw DoumiError.destinationExists(dest)
        case .rename:
            let stem = dest.deletingPathExtension().lastPathComponent, ext = dest.pathExtension, dir = dest.deletingLastPathComponent()
            for i in 1...9_999 {
                let c = dir.appendingPathComponent(ext.isEmpty ? "\(stem)_\(i)" : "\(stem)_\(i).\(ext)")
                if !FileManager.default.fileExists(atPath: c.path) { return c }
            }
            throw DoumiError.tooManyConflicts(dest)
        }
    }

    private static func isSamePath(_ a: URL, _ b: URL) -> Bool {
        a.standardizedFileURL == b.standardizedFileURL ||
        (a.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL ==
         b.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL && a.lastPathComponent == b.lastPathComponent)
    }

    private static func isSameFileResource(_ a: URL, _ b: URL) -> Bool {
        guard let idA = try? a.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier,
              let idB = try? b.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier else { return false }
        return idA.isEqual(idB)
    }
}

// MARK: - Parsers, Process, Glob/Regex & Extended Attributes

private func parseScaled(_ raw: String, units: [String: Double]) -> Double? {
    let s = raw.trimmingCharacters(in: .whitespaces).lowercased(); guard !s.isEmpty else { return nil }
    guard let i = s.firstIndex(where: \.isLetter) else { guard let n = Double(s), n >= 0, n.isFinite else { return nil }; return n }
    guard let n = Double(s[..<i].trimmingCharacters(in: .whitespaces)), n >= 0, n.isFinite,
          let mul = units[String(s[i...]).trimmingCharacters(in: .whitespaces)] else { return nil }
    let res = n * mul; return res.isFinite ? res : nil
}

public func parseBytes(_ s: String) -> UInt64? {
    let u: [String: Double] = ["": 1, "b": 1, "k": 1_024, "kb": 1_024, "m": 1_048_576, "mb": 1_048_576,
                               "g": 1_073_741_824, "gb": 1_073_741_824, "t": 1_099_511_627_776, "tb": 1_099_511_627_776]
    return parseScaled(s, units: u).flatMap { $0 <= Double(UInt64.max) ? UInt64($0) : nil }
}
public func parseDurationSeconds(_ s: String) -> Double? {
    parseScaled(s, units: ["s": 1, "sec": 1, "second": 1, "seconds": 1, "m": 60, "min": 60, "minute": 60, "minutes": 60,
        "h": 3_600, "hr": 3_600, "hour": 3_600, "hours": 3_600, "d": 86_400, "day": 86_400, "days": 86_400,
        "w": 604_800, "wk": 604_800, "week": 604_800, "weeks": 604_800, "mo": 2_592_000, "month": 2_592_000, "months": 2_592_000,
        "y": 31_536_000, "yr": 31_536_000, "year": 31_536_000, "years": 31_536_000])
}
@discardableResult func runProcess(_ path: String, args: [String], env: [String: String]? = nil, captureOutput: Bool = false) -> (status: Int32, output: String) {
    let p = Process(); p.executableURL = URL(filePath: path); p.arguments = args; if let env { p.environment = env }
    let pipe = captureOutput ? Pipe() : nil; p.standardOutput = pipe ?? FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "") }
    let output = pipe.map { String(data: $0.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "" } ?? ""
    p.waitUntilExit(); return (p.terminationStatus, output)
}
@discardableResult func runAppleScript(_ s: String, env: [String: String]? = nil, captureOutput: Bool = false) -> (status: Int32, output: String) {
    runProcess("/usr/bin/osascript", args: ["-e", s], env: env, captureOutput: captureOutput)
}
@discardableResult func runJXA(_ s: String, env: [String: String]? = nil, captureOutput: Bool = false) -> (status: Int32, output: String) {
    runProcess("/usr/bin/osascript", args: ["-l", "JavaScript", "-e", s], env: env, captureOutput: captureOutput)
}
func globMatch(pattern: String, name: String) -> Bool { name.withCString { n in pattern.withCString { p in fnmatch(p, n, FNM_CASEFOLD) == 0 } } }
func regexMatch(_ pattern: String, in text: String) -> Bool { (try? Regex(pattern)).map { text.contains($0) } ?? false }
func readExtendedAttribute(_ attr: String, forFile path: String) -> Data? {
    let sz = path.withCString { pp in attr.withCString { ap in getxattr(pp, ap, nil, 0, 0, 0) } }; guard sz > 0 else { return nil }
    var buf = [UInt8](repeating: 0, count: sz)
    let n = buf.withUnsafeMutableBytes { raw in raw.baseAddress.map { b in path.withCString { pp in attr.withCString { ap in getxattr(pp, ap, b, sz, 0, 0) } } } ?? -1 }
    return n > 0 ? Data(buf.prefix(n)) : nil
}
private func readPlistXattr(_ attr: String, forFile path: String) -> Any? {
    readExtendedAttribute(attr, forFile: path).flatMap { try? PropertyListSerialization.propertyList(from: $0, options: [], format: nil) }
}
func sourceURLs(forFile path: String) -> [String] { (readPlistXattr("com.apple.metadata:kMDItemWhereFroms", forFile: path) as? [String]) ?? [] }
func finderComment(forFile path: String) -> String {
    (readPlistXattr("com.apple.metadata:kMDItemFinderComment", forFile: path) as? String)
        ?? readExtendedAttribute("com.apple.metadata:kMDItemFinderComment", forFile: path).flatMap { String(data: $0, encoding: .utf8) } ?? ""
}
func setFinderComment(_ comment: String, forFile path: String) throws {
    let data = try PropertyListSerialization.data(fromPropertyList: comment, format: .binary, options: 0)
    let rc = data.withUnsafeBytes { raw in path.withCString { pp in "com.apple.metadata:kMDItemFinderComment".withCString { ap in setxattr(pp, ap, raw.baseAddress, data.count, 0, 0) } } }
    if rc != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}
func isScreenCapture(forFile path: String) -> Bool {
    let p = readPlistXattr("com.apple.metadata:kMDItemIsScreenCapture", forFile: path)
    return (p as? Bool) ?? (p as? NSNumber)?.boolValue ?? false
}
