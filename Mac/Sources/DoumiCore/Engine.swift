public import Foundation
internal import Darwin
internal import PDFKit

public final class Engine: Sendable {
    public let config: DoumiConfig
    public let dryRun: Bool
    public let onEvent: (@Sendable (ExecutionEvent) -> Void)?
    private let queue = DispatchQueue(label: "com.doumi.engine", qos: .utility)

    public static let inProgressExtensions: Set<String> = [
        "crdownload", "download", "part", "opdownload",
        "filepart", "partial", "tmp", "temp", "aria2",
    ]

    public init(
        config: DoumiConfig,
        dryRun: Bool,
        onEvent: (@Sendable (ExecutionEvent) -> Void)? = nil
    ) {
        self.config = config
        self.dryRun = dryRun
        self.onEvent = onEvent
    }

    public func shouldIgnoreFile(_ url: URL) -> Bool {
        guard config.global.ignoreInProgress else { return false }
        let name = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        if Self.inProgressExtensions.contains(ext) { return true }
        if name.hasPrefix("~$") { return true }
        if name.hasPrefix("._") { return true }
        if name == ".localized" { return true }
        if name.hasPrefix(".com.apple.timemachine") { return true }
        return false
    }

    public func handle(url: URL, watcher: WatcherConfig) {
        queue.async {
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            guard !self.shouldIgnoreFile(url) else {
                Logger.debug("Ignored in-progress/system file: \(url.lastPathComponent)")
                return
            }
            self.processFile(url: url, watcher: watcher)
        }
    }

    public func scanDirectory(watcher: WatcherConfig) {
        let fm = FileManager.default
        let rootPath = (watcher.path as NSString).expandingTildeInPath
        let rootURL = URL(filePath: rootPath)

        guard fm.fileExists(atPath: rootPath) else {
            Logger.warn("Path does not exist: \(rootPath)"); return
        }

        let opts: FileManager.DirectoryEnumerationOptions = watcher.recursive
            ? [] : [.skipsSubdirectoryDescendants]

        guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: nil, options: opts) else { return }
        for case let fileURL as URL in enumerator {
            guard !shouldIgnoreFile(fileURL) else { continue }
            processFile(url: fileURL, watcher: watcher)
        }
    }

    public static func undoMove(from destination: URL, to original: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: destination.path) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: destination.path])
        }
        if fm.fileExists(atPath: original.path) && !isSameFileResource(destination, original) {
            throw DoumiError.destinationExists(original)
        }
        let parentDir = original.deletingLastPathComponent()
        if !fm.fileExists(atPath: parentDir.path) {
            try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
        }
        try fm.moveItem(at: destination, to: original)
        Logger.info("Undo move: \(destination.lastPathComponent) → \(original.path)")
    }

    // MARK: - Rule matching

    private func processFile(url: URL, watcher: WatcherConfig) {
        var currentURL = url
        for rule in watcher.rules {
            guard rule.enabled else { continue }
            guard FileManager.default.fileExists(atPath: currentURL.path) else { break }
            guard matchesRule(url: currentURL, rule: rule, watcher: watcher) else { continue }

            let name = rule.name ?? "<unnamed>"
            Logger.info("  ✓ rule '\(name)': \(currentURL.lastPathComponent)")
            if let nextURL = executeActions(url: currentURL, rule: rule, watcher: watcher) {
                currentURL = nextURL
            }
            let shouldContinue = !rule.stop || rule.actions.contains { $0.type == .continueMatching }
            if !shouldContinue { break }
        }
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
        case .name:              return checkName(url: url, c: c)
        case .fullName:          return checkFullName(url: url, c: c)
        case .ext:               return checkExtension(url: url, c: c)
        case .size:              return checkSize(url: url, c: c)
        case .age:               return checkAge(url: url, c: c)
        case .kind:              return checkKind(url: url, c: c)
        case .script:            return checkScript(url: url, c: c)
        case .tags:              return checkTags(url: url, c: c)
        case .colorLabel:        return checkColorLabel(url: url, c: c)
        case .comment:           return checkComment(url: url, c: c)
        case .locked:            return checkLocked(url: url, c: c)
        case .contents:          return checkContents(url: url, c: c)
        case .sourceURL:         return checkSourceURL(url: url, c: c)
        case .subfolderDepth:    return checkDepth(url: url, c: c, watcher: watcher)
        case .subItemCount:      return checkItemCount(url: url, c: c)
        case .anyFile:           return true
        case .currentTime:       return checkCurrentTime(c: c)
        case .passesAppleScript: return checkAppleScript(url: url, c: c)
        case .passesJavaScript:  return checkJavaScript(url: url, c: c)
        }
    }

    private func checkName(url: URL, c: Condition) -> Bool {
        let name = url.lastPathComponent
        if let p = c.glob,       !globMatch(pattern: p, name: name) { return false }
        if let p = c.notGlob,     globMatch(pattern: p, name: name) { return false }
        if let r = c.regex,      !regexMatch(r, in: name)           { return false }
        if let e = c.equals,      name.lowercased() != e.lowercased()         { return false }
        if let n = c.not,         name.lowercased() == n.lowercased()         { return false }
        if let s = c.contains,   !name.localizedCaseInsensitiveContains(s)    { return false }
        if let p = c.startsWith, !name.lowercased().hasPrefix(p.lowercased()) { return false }
        if let s = c.endsWith,   !name.lowercased().hasSuffix(s.lowercased()) { return false }
        if let l = c.oneOf,      !l.map({ $0.lowercased() }).contains(name.lowercased()) { return false }
        if let l = c.notOneOf,    l.map({ $0.lowercased() }).contains(name.lowercased()) { return false }
        if c.isBlank == true  { return name.isEmpty }
        if c.isBlank == false { return !name.isEmpty }
        return true
    }

    private func checkExtension(url: URL, c: Condition) -> Bool {
        let ext = url.pathExtension.lowercased()
        if let e = c.equals,    ext != e.lowercased()                                  { return false }
        if let l = c.oneOf,    !l.map({ $0.lowercased() }).contains(ext)               { return false }
        if let e = c.not,       ext == e.lowercased()                                  { return false }
        if let l = c.notOneOf,  l.map({ $0.lowercased() }).contains(ext)               { return false }
        return true
    }

    private func checkSize(url: URL, c: Condition) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? UInt64 else { return false }
        if let s = c.gt,  let b = parseBytes(s), size <= b { return false }
        if let s = c.lt,  let b = parseBytes(s), size >= b { return false }
        if let s = c.gte, let b = parseBytes(s), size <  b { return false }
        if let s = c.lte, let b = parseBytes(s), size >  b { return false }
        return true
    }

    private func checkAge(url: URL, c: Condition) -> Bool {
        let basis = c.basis ?? .modified
        let date: Date?
        switch basis {
        case .modified:
            date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        case .created:
            date = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
        case .added:
            let vals = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey])
            date = vals?.addedToDirectoryDate ?? vals?.creationDate
        case .lastOpened:
            date = try? url.resourceValues(forKeys: [.contentAccessDateKey]).contentAccessDate
        }

        guard let date else {
            return c.isBlank == true
        }
        if c.isBlank == true { return false }

        let age = Date().timeIntervalSince(date)  // positive = past, negative = future
        if let s = c.olderThan,    let n = parseDurationSeconds(s), age < n  { return false }
        if let s = c.newerThan,    let n = parseDurationSeconds(s), age > n  { return false }
        if let s = c.inTheNext,    let n = parseDurationSeconds(s), age > -n { return false }  // must be within next n
        if let s = c.notInTheNext, let n = parseDurationSeconds(s), age < 0 && age >= -n { return false }
        if let iso = c.beforeDate, let d = parseISODate(iso), date >= d      { return false }
        if let iso = c.afterDate,  let d = parseISODate(iso), date <= d      { return false }
        if let atT = c.atTime,    !matchesTimeOfDay(date: date, timeStr: atT, mode: .equals) { return false }
        if let bT  = c.beforeTime, !matchesTimeOfDay(date: date, timeStr: bT, mode: .before) { return false }
        if let aT  = c.afterTime,  !matchesTimeOfDay(date: date, timeStr: aT, mode: .after)  { return false }
        return true
    }

    private enum TimeMode { case equals, before, after }
    private func matchesTimeOfDay(date: Date, timeStr: String, mode: TimeMode) -> Bool {
        let parts = timeStr.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return false }
        let cal = Calendar.current
        let fileH = cal.component(.hour, from: date)
        let fileM = cal.component(.minute, from: date)
        let fileTotal = fileH * 60 + fileM
        let target = parts[0] * 60 + parts[1]
        switch mode {
        case .equals: return abs(fileTotal - target) <= 1
        case .before: return fileTotal < target
        case .after:  return fileTotal > target
        }
    }

    private func parseISODate(_ s: String) -> Date? {
        let parts = s.trimmingCharacters(in: .whitespaces).split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        guard comps.isValidDate(in: cal) else { return nil }
        return cal.date(from: comps)
    }

    private func checkFullName(url: URL, c: Condition) -> Bool {
        let name = url.lastPathComponent
        if let p = c.glob,       !globMatch(pattern: p, name: name) { return false }
        if let p = c.notGlob,     globMatch(pattern: p, name: name) { return false }
        if let r = c.regex,      !regexMatch(r, in: name)           { return false }
        if let e = c.equals,      name.lowercased() != e.lowercased()         { return false }
        if let n = c.not,         name.lowercased() == n.lowercased()         { return false }
        if let s = c.contains,   !name.localizedCaseInsensitiveContains(s)    { return false }
        if let p = c.startsWith, !name.lowercased().hasPrefix(p.lowercased()) { return false }
        if let s = c.endsWith,   !name.lowercased().hasSuffix(s.lowercased()) { return false }
        if let l = c.oneOf,      !l.map({ $0.lowercased() }).contains(name.lowercased()) { return false }
        if let l = c.notOneOf,    l.map({ $0.lowercased() }).contains(name.lowercased()) { return false }
        if c.isBlank == true  { return name.isEmpty }
        if c.isBlank == false { return !name.isEmpty }
        return true
    }

    private func checkColorLabel(url: URL, c: Condition) -> Bool {
        let idx = (try? url.resourceValues(forKeys: [.labelNumberKey]).labelNumber) ?? 0
        if c.isBlank == true  { return idx == 0 }
        if c.isBlank == false && idx == 0 { return false }
        if let target = c.colorLabelValue {
            if let notVal = c.not, notVal.lowercased() != "false" {
                return idx != target
            }
            return idx == target
        }
        if let notStr = c.not, let notIdx = Int(notStr) {
            return idx != notIdx
        }
        if let eqStr = c.equals, let eqIdx = Int(eqStr) {
            return idx == eqIdx
        }
        return true
    }

    private func checkComment(url: URL, c: Condition) -> Bool {
        let comment = finderComment(forFile: url.path).trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isBlank == true  { return comment.isEmpty }
        if c.isBlank == false && comment.isEmpty { return false }
        if let p = c.glob,       !globMatch(pattern: p, name: comment) { return false }
        if let p = c.notGlob,     globMatch(pattern: p, name: comment) { return false }
        if let r = c.regex,      !regexMatch(r, in: comment)           { return false }
        if let s = c.contains,   !comment.localizedCaseInsensitiveContains(s)   { return false }
        if let s = c.equals,      comment.lowercased() != s.lowercased()        { return false }
        if let n = c.not,         comment.lowercased() == n.lowercased()        { return false }
        if let p = c.startsWith, !comment.lowercased().hasPrefix(p.lowercased()) { return false }
        if let s = c.endsWith,   !comment.lowercased().hasSuffix(s.lowercased()) { return false }
        return true
    }

    private func checkLocked(url: URL, c: Condition) -> Bool {
        guard let expected = c.locked else { return true }
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let immutable = attrs[.immutable] as? Bool else { return false }
        return immutable == expected
    }

    private func checkContents(url: URL, c: Condition) -> Bool {
        let text: String
        if url.pathExtension.lowercased() == "pdf" {
            guard let doc = PDFDocument(url: url), let extracted = doc.string else {
                return c.isBlank == true
            }
            text = extracted
        } else {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = attrs[.size] as? UInt64,
                  size <= 2_097_152 else { return false }
            guard let loaded = try? String(contentsOf: url, encoding: .utf8) else { return false }
            text = loaded
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isBlank == true  { return trimmed.isEmpty }
        if c.isBlank == false && trimmed.isEmpty { return false }
        if let s = c.contains, !text.localizedCaseInsensitiveContains(s) { return false }
        if let p = c.glob,     !globMatch(pattern: p, name: text) { return false }
        if let p = c.notGlob,   globMatch(pattern: p, name: text) { return false }
        if let r = c.regex,    !regexMatch(r, in: text) { return false }
        return true
    }

    private func checkSourceURL(url: URL, c: Condition) -> Bool {
        let sources = sourceURLs(forFile: url.path)
        if c.isBlank == true  { return sources.isEmpty }
        if c.isBlank == false && sources.isEmpty { return false }
        let joined = sources.joined(separator: " ")
        if let s = c.contains,   !joined.localizedCaseInsensitiveContains(s) { return false }
        if let p = c.glob,       !sources.contains(where: { globMatch(pattern: p, name: $0) }) { return false }
        if let p = c.notGlob,     sources.contains(where: { globMatch(pattern: p, name: $0) }) { return false }
        if let r = c.regex,      !sources.contains(where: { regexMatch(r, in: $0) }) { return false }
        if let s = c.startsWith, !sources.contains(where: { $0.lowercased().hasPrefix(s.lowercased()) }) { return false }
        if let s = c.endsWith,   !sources.contains(where: { $0.lowercased().hasSuffix(s.lowercased()) }) { return false }
        if let s = c.equals,     !sources.contains(where: { $0.caseInsensitiveCompare(s) == .orderedSame }) { return false }
        return true
    }

    private func checkDepth(url: URL, c: Condition, watcher: WatcherConfig) -> Bool {
        let basePath = URL(filePath: (watcher.path as NSString).expandingTildeInPath)
            .resolvingSymlinksInPath()
            .standardizedFileURL.path
        let parentPath = url.deletingLastPathComponent()
            .resolvingSymlinksInPath()
            .standardizedFileURL.path
        let filePath = parentPath == "/" ? "/\(url.lastPathComponent)" : "\(parentPath)/\(url.lastPathComponent)"

        let relative: Substring
        if filePath == basePath {
            relative = ""
        } else if basePath == "/" {
            relative = filePath.dropFirst(1)
        } else if filePath.hasPrefix(basePath + "/") {
            relative = filePath.dropFirst(basePath.count + 1)
        } else {
            return false
        }

        let depth = relative.split(separator: "/").count
        if let d = c.depth, depth != d { return false }
        if let s = c.equals, let n = Int(s), depth != n { return false }
        if let s = c.gt,  let n = Int(s), depth <= n { return false }
        if let s = c.lt,  let n = Int(s), depth >= n { return false }
        if let s = c.gte, let n = Int(s), depth < n  { return false }
        if let s = c.lte, let n = Int(s), depth > n  { return false }
        return true
    }

    private func checkItemCount(url: URL, c: Condition) -> Bool {
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return false }
        let count = (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.count ?? 0
        if let fc = c.fileCount, count != fc { return false }
        if let s = c.gt,  let n = Int(s), count <= n { return false }
        if let s = c.lt,  let n = Int(s), count >= n { return false }
        if let s = c.gte, let n = Int(s), count < n  { return false }
        if let s = c.lte, let n = Int(s), count > n  { return false }
        return true
    }

    private func checkCurrentTime(c: Condition) -> Bool {
        let now = Date()
        if let atT = c.atTime,    !matchesTimeOfDay(date: now, timeStr: atT, mode: .equals)  { return false }
        if let bT  = c.beforeTime, !matchesTimeOfDay(date: now, timeStr: bT, mode: .before)  { return false }
        if let aT  = c.afterTime,  !matchesTimeOfDay(date: now, timeStr: aT, mode: .after)   { return false }
        if let s = c.inTheNext, let n = parseDurationSeconds(s) {
            return n > 0
        }
        return true
    }

    private func checkAppleScript(url: URL, c: Condition) -> Bool {
        guard let script = c.run else { return false }
        let env = ProcessInfo.processInfo.environment.merging(["DOUMI_FILE": url.path]) { $1 }
        return runAppleScript(script, env: env).status == 0
    }

    private func checkJavaScript(url: URL, c: Condition) -> Bool {
        guard let script = c.run else { return false }
        let env = ProcessInfo.processInfo.environment.merging(["DOUMI_FILE": url.path]) { $1 }
        return runJXA(script, env: env).status == 0
    }

    private func checkKind(url: URL, c: Condition) -> Bool {
        if let kind = c.equals, !matchesKind(url, kind: kind) { return false }
        if let notKind = c.not,  matchesKind(url, kind: notKind) { return false }
        if let list = c.oneOf, !list.isEmpty, !list.contains(where: { matchesKind(url, kind: $0) }) { return false }
        if let list = c.notOneOf, list.contains(where: { matchesKind(url, kind: $0) }) { return false }
        return true
    }

    private func matchesKind(_ url: URL, kind: String) -> Bool {
        guard let vals = try? url.resourceValues(
            forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isAliasFileKey, .isPackageKey]
        ) else { return false }

        let isDir = vals.isDirectory == true
        let isSymlink = vals.isSymbolicLink == true
        let isAlias = vals.isAliasFile == true
        let isPackage = vals.isPackage == true
        let ext = url.pathExtension.lowercased()

        switch kind.lowercased() {
        case "file":
            return !isDir && !isSymlink
        case "directory", "folder":
            return isDir
        case "symlink", "link":
            return isSymlink
        case "alias":
            return isSymlink || isAlias
        case "package", "app":
            return isPackage
        case "image":
            return !isDir && Self.imageExtensions.contains(ext)
        case "video":
            return !isDir && Self.videoExtensions.contains(ext)
        case "audio":
            return !isDir && Self.audioExtensions.contains(ext)
        case "document":
            return !isDir && Self.documentExtensions.contains(ext)
        case "archive":
            return !isDir && Self.archiveExtensions.contains(ext)
        case "pdf":
            return !isDir && ext == "pdf"
        case "code":
            return !isDir && Self.codeExtensions.contains(ext)
        case "installer":
            return (ext == "app" && isPackage) || (!isDir && Self.installerExtensions.contains(ext))
        case "screenshot":
            if isDir { return false }
            if isScreenCapture(forFile: url.path) { return true }
            let lowerName = url.lastPathComponent.lowercased()
            return lowerName.hasPrefix("screenshot") || lowerName.hasPrefix("screen shot")
        default:
            return false
        }
    }

    private static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "tiff", "tif",
        "bmp", "svg", "raw", "cr2", "nef", "arw", "dng", "ico", "avif", "jxl",
    ]
    private static let videoExtensions: Set<String> = [
        "mp4", "mov", "mkv", "avi", "wmv", "flv", "webm", "m4v", "mpg", "mpeg", "3gp",
    ]
    private static let audioExtensions: Set<String> = [
        "mp3", "wav", "flac", "aac", "ogg", "m4a", "wma", "aiff", "aif", "opus", "alac", "mid", "midi",
    ]
    private static let documentExtensions: Set<String> = [
        "pdf", "doc", "docx", "txt", "rtf", "rtfd", "md", "markdown", "pages", "odt",
        "xls", "xlsx", "csv", "tsv", "numbers", "ods", "ppt", "pptx", "key", "odp", "tex", "org",
    ]
    private static let archiveExtensions: Set<String> = [
        "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst", "lz4", "cab",
    ]
    private static let codeExtensions: Set<String> = [
        "swift", "py", "js", "ts", "jsx", "tsx", "rs", "go", "c", "h",
        "cpp", "hpp", "cc", "m", "mm", "java", "kt", "rb", "php", "sh",
        "bash", "zsh", "fish", "html", "htm", "css", "scss", "less",
        "json", "yaml", "yml", "toml", "xml", "sql", "graphql", "proto",
        "zig", "lua", "pl", "r", "scala", "dart", "ex", "exs", "hs", "ml", "clj",
    ]
    private static let installerExtensions: Set<String> = [
        "dmg", "pkg", "mpkg", "iso", "app", "ipa", "apk", "msi", "exe", "deb", "rpm",
    ]

    private func checkScript(url: URL, c: Condition) -> Bool {
        guard let script = c.run else { return false }
        let env = ProcessInfo.processInfo.environment.merging([
            "DOUMI_FILE": url.path,
            "DOUMI_NAME": url.deletingPathExtension().lastPathComponent,
            "DOUMI_EXT":  url.pathExtension,
        ]) { $1 }
        return runProcess("/bin/sh", args: ["-c", script], env: env).status == 0
    }

    private func checkTags(url: URL, c: Condition) -> Bool {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let tags = (try? fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        if c.isBlank == true  { return tags.isEmpty }
        if c.isBlank == false && tags.isEmpty { return false }
        if let required = c.oneOf, !required.isEmpty {
            let matchesAny = required.contains { req in
                tags.contains { $0.caseInsensitiveCompare(req) == .orderedSame }
            }
            if !matchesAny { return false }
        }
        if let forbidden = c.notOneOf, !forbidden.isEmpty {
            let matchesAny = forbidden.contains { f in
                tags.contains { $0.caseInsensitiveCompare(f) == .orderedSame }
            }
            if matchesAny { return false }
        }
        if let eq = c.equals, !tags.contains(where: { $0.caseInsensitiveCompare(eq) == .orderedSame }) {
            return false
        }
        if let neq = c.not, tags.contains(where: { $0.caseInsensitiveCompare(neq) == .orderedSame }) {
            return false
        }
        return true
    }

    // MARK: - Actions

    private struct ActionOutcome {
        let nextURL: URL?
        let destinationURL: URL?
        let message: String
    }

    @discardableResult
    private func executeActions(url: URL, rule: RuleConfig, watcher: WatcherConfig) -> URL? {
        var cur = url
        var ctx = TemplateContext(url: cur)
        let watcherName = watcher.name ?? watcher.path
        let ruleName = rule.name ?? "<unnamed>"

        for action in rule.actions {
            do {
                let outcome = try executeAction(url: cur, action: action, ctx: ctx)
                onEvent?(ExecutionEvent(
                    watcherName: watcherName,
                    ruleName: ruleName,
                    actionType: action.type,
                    sourceURL: cur,
                    destinationURL: outcome.destinationURL,
                    dryRun: dryRun,
                    succeeded: true,
                    message: outcome.message
                ))
                if let next = outcome.nextURL {
                    cur = next
                    ctx = TemplateContext(url: cur)
                }
            } catch {
                Logger.error("    error in '\(ruleName)': \(error.localizedDescription)")
                onEvent?(ExecutionEvent(
                    watcherName: watcherName,
                    ruleName: ruleName,
                    actionType: action.type,
                    sourceURL: cur,
                    destinationURL: nil,
                    dryRun: dryRun,
                    succeeded: false,
                    message: error.localizedDescription
                ))
                break
            }
        }
        return cur
    }

    private func executeAction(url: URL, action: Action, ctx: TemplateContext) throws -> ActionOutcome {
        let fm = FileManager.default

        switch action.type {
        case .move:
            guard let tpl = action.to else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing destination")
            }
            var dest = URL(filePath: expandPath(tpl, context: ctx))
            let destIsDir = (try? dest.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if tpl.hasSuffix("/") || destIsDir {
                dest = dest.appendingPathComponent(url.lastPathComponent)
            }
            if Self.isSamePath(url, dest) {
                Logger.debug("    skip (same path): \(url.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Skipped (same path)")
            }
            let strategy = action.onConflict ?? .rename
            guard let d = try resolveConflict(source: url, at: dest, strategy: strategy) else {
                Logger.info("    skip (exists): \(dest.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Skipped (exists): \(dest.lastPathComponent)")
            }
            if dryRun {
                Logger.info("    [dry-run] MOVE → \(d.path)")
                return ActionOutcome(nextURL: nil, destinationURL: d, message: "[dry-run] Move → \(d.path)")
            }
            if action.createDirs ?? true {
                try fm.createDirectory(at: d.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            if strategy == .overwrite && fm.fileExists(atPath: d.path) && !Self.isSameFileResource(url, d) {
                try fm.removeItem(at: d)
            }
            Logger.info("    MOVE → \(d.path)")
            try fm.moveItem(at: url, to: d)
            return ActionOutcome(nextURL: d, destinationURL: d, message: "Moved → \(d.path)")

        case .fileCopy:
            guard let tpl = action.to else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing destination")
            }
            var dest = URL(filePath: expandPath(tpl, context: ctx))
            let destIsDir = (try? dest.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if tpl.hasSuffix("/") || destIsDir {
                dest = dest.appendingPathComponent(url.lastPathComponent)
            }
            let strategy = action.onConflict ?? .rename
            guard let d = try resolveConflict(source: url, at: dest, strategy: strategy) else {
                Logger.info("    skip (exists): \(dest.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Skipped (exists): \(dest.lastPathComponent)")
            }
            if dryRun {
                Logger.info("    [dry-run] COPY → \(d.path)")
                return ActionOutcome(nextURL: nil, destinationURL: d, message: "[dry-run] Copy → \(d.path)")
            }
            if action.createDirs ?? true {
                try fm.createDirectory(at: d.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            if strategy == .overwrite && fm.fileExists(atPath: d.path) && !Self.isSameFileResource(url, d) {
                try fm.removeItem(at: d)
            }
            Logger.info("    COPY → \(d.path)")
            try fm.copyItem(at: url, to: d)
            return ActionOutcome(nextURL: nil, destinationURL: d, message: "Copied → \(d.path)")

        case .rename:
            guard let tpl = action.to else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing target name")
            }
            let dest = url.deletingLastPathComponent().appendingPathComponent(expandTemplate(tpl, context: ctx))
            if Self.isSamePath(url, dest) {
                Logger.debug("    skip (same name): \(url.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Skipped (same name)")
            }
            let strategy = action.onConflict ?? .rename
            guard let d = try resolveConflict(source: url, at: dest, strategy: strategy) else {
                Logger.info("    skip (exists): \(dest.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Skipped (exists): \(dest.lastPathComponent)")
            }
            if dryRun {
                Logger.info("    [dry-run] RENAME → \(d.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: d, message: "[dry-run] Rename → \(d.lastPathComponent)")
            }
            if strategy == .overwrite && fm.fileExists(atPath: d.path) && !Self.isSameFileResource(url, d) {
                try fm.removeItem(at: d)
            }
            Logger.info("    RENAME → \(d.lastPathComponent)")
            try fm.moveItem(at: url, to: d)
            return ActionOutcome(nextURL: d, destinationURL: d, message: "Renamed → \(d.lastPathComponent)")

        case .trash:
            if dryRun {
                Logger.info("    [dry-run] TRASH")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Trash \(url.lastPathComponent)")
            }
            Logger.info("    TRASH")
            var resultingURL: NSURL?
            try fm.trashItem(at: url, resultingItemURL: &resultingURL)
            return ActionOutcome(nextURL: nil, destinationURL: resultingURL as URL?, message: "Trashed \(url.lastPathComponent)")

        case .delete:
            if dryRun {
                Logger.info("    [dry-run] DELETE")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Delete \(url.lastPathComponent)")
            }
            Logger.info("    DELETE")
            try fm.removeItem(at: url)
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Deleted \(url.lastPathComponent)")

        case .run:
            guard let cmd = action.command.map({ expandTemplate($0, context: ctx) }) else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing command")
            }
            if dryRun {
                Logger.info("    [dry-run] RUN: \(cmd)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Run: \(cmd)")
            }
            Logger.info("    RUN: \(cmd)")
            let env = ProcessInfo.processInfo.environment.merging([
                "DOUMI_FILE": url.path, "DOUMI_NAME": ctx.stem, "DOUMI_EXT": ctx.ext,
            ]) { $1 }
            let status = runProcess("/bin/sh", args: ["-c", cmd], env: env).status
            if status != 0 { Logger.warn("    command exited \(status)") }
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Ran command (exit \(status))")

        case .notify:
            guard let msg = action.message.map({ expandTemplate($0, context: ctx) }) else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing notification message")
            }
            let ttl = action.title.map { expandTemplate($0, context: ctx) } ?? "Doumi"
            if dryRun {
                Logger.info("    [dry-run] NOTIFY: \(ttl) – \(msg)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Notify: \(ttl) – \(msg)")
            }
            let esc = msg.replacingOccurrences(of: "\"", with: "\\\"")
            let te  = ttl.replacingOccurrences(of: "\"", with: "\\\"")
            runAppleScript("display notification \"\(esc)\" with title \"\(te)\"")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Notified: \(ttl) – \(msg)")

        case .log:
            let msg = action.message.map { expandTemplate($0, context: ctx) } ?? "Processed: \(url.path)"
            Logger.info("    LOG: \(msg)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: msg)

        case .openWith:
            if dryRun {
                Logger.info("    [dry-run] OPEN")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Open \(url.lastPathComponent)")
            }
            let args = action.with.map { ["-a", $0, url.path] } ?? [url.path]
            runProcess("/usr/bin/open", args: args)
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Opened \(url.lastPathComponent)")

        case .addTags:
            let rawTags = action.tags ?? (action.message?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? [])
            let toAdd = rawTags.map { expandTemplate($0, context: ctx).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard !toAdd.isEmpty else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "No tags specified")
            }
            let joined = toAdd.joined(separator: ", ")
            if dryRun {
                Logger.info("    [dry-run] ADD TAGS: \(joined)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Add tags: \(joined)")
            }
            var fresh = url
            fresh.removeAllCachedResourceValues()
            let existing = (try? fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
            var merged = existing
            for tag in toAdd where !merged.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                merged.append(tag)
            }
            try (fresh as NSURL).setResourceValue(merged, forKey: .tagNamesKey)
            Logger.info("    ADD TAGS: \(joined)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Added tags: \(joined)")

        case .removeTags:
            let rawTags = action.tags ?? (action.message?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? [])
            let toRemove = rawTags.map { expandTemplate($0, context: ctx).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard !toRemove.isEmpty else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "No tags specified")
            }
            let joined = toRemove.joined(separator: ", ")
            if dryRun {
                Logger.info("    [dry-run] REMOVE TAGS: \(joined)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Remove tags: \(joined)")
            }
            var fresh = url
            fresh.removeAllCachedResourceValues()
            let existing = (try? fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
            let filtered = existing.filter { tag in
                !toRemove.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
            }
            try (fresh as NSURL).setResourceValue(filtered, forKey: .tagNamesKey)
            Logger.info("    REMOVE TAGS: \(joined)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Removed tags: \(joined)")

        case .setColorLabel:
            let idx = action.colorLabel ?? action.message.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
            if dryRun {
                Logger.info("    [dry-run] SET COLOR LABEL: \(idx)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Set color label \(idx)")
            }
            try (url as NSURL).setResourceValue(NSNumber(value: idx), forKey: .labelNumberKey)
            Logger.info("    SET COLOR LABEL: \(idx)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Set color label \(idx)")

        case .addComment:
            guard let comment = action.message.map({ expandTemplate($0, context: ctx) }) else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing comment")
            }
            if dryRun {
                Logger.info("    [dry-run] ADD COMMENT: \(comment)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Add comment: \(comment)")
            }
            try setFinderComment(comment, forFile: url.path)
            Logger.info("    ADD COMMENT: \(comment)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Set comment: \(comment)")

        case .toggleExtension:
            if dryRun {
                Logger.info("    [dry-run] TOGGLE EXTENSION")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Toggle extension")
            }
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let isHidden = attrs?[.extensionHidden] as? Bool ?? false
            try fm.setAttributes([.extensionHidden: !isHidden], ofItemAtPath: url.path)
            Logger.info("    TOGGLE EXTENSION → hidden=\(!isHidden)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: !isHidden ? "Hid extension" : "Showed extension")

        case .toggleLock:
            if dryRun {
                Logger.info("    [dry-run] TOGGLE LOCK")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Toggle lock")
            }
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let isLocked = attrs?[.immutable] as? Bool ?? false
            try fm.setAttributes([.immutable: !isLocked], ofItemAtPath: url.path)
            Logger.info("    TOGGLE LOCK → locked=\(!isLocked)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: !isLocked ? "Locked file" : "Unlocked file")

        case .makeAlias:
            var dest: URL
            if let tpl = action.to, !tpl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                dest = URL(filePath: expandPath(tpl, context: ctx))
                let destIsDir = (try? dest.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                if tpl.hasSuffix("/") || destIsDir {
                    dest = dest.appendingPathComponent(url.lastPathComponent)
                }
            } else {
                let aliasName = ctx.ext.isEmpty ? "\(ctx.stem) alias" : "\(ctx.stem) alias.\(ctx.ext)"
                dest = url.deletingLastPathComponent().appendingPathComponent(aliasName)
            }
            let strategy = action.onConflict ?? .rename
            guard let d = try resolveConflict(source: url, at: dest, strategy: strategy) else {
                Logger.info("    skip (exists): \(dest.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Skipped alias (exists): \(dest.lastPathComponent)")
            }
            if dryRun {
                Logger.info("    [dry-run] MAKE ALIAS → \(d.path)")
                return ActionOutcome(nextURL: nil, destinationURL: d, message: "[dry-run] Make alias → \(d.path)")
            }
            if action.createDirs ?? true {
                try fm.createDirectory(at: d.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            if strategy == .overwrite && fm.fileExists(atPath: d.path) {
                try fm.removeItem(at: d)
            }
            try fm.createSymbolicLink(at: d, withDestinationURL: url)
            Logger.info("    MAKE ALIAS → \(d.path)")
            return ActionOutcome(nextURL: nil, destinationURL: d, message: "Created alias → \(d.path)")

        case .showInFinder:
            if dryRun {
                Logger.info("    [dry-run] SHOW IN FINDER: \(url.lastPathComponent)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Show in Finder: \(url.lastPathComponent)")
            }
            runProcess("/usr/bin/open", args: ["-R", url.path])
            Logger.info("    SHOW IN FINDER: \(url.lastPathComponent)")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Revealed in Finder: \(url.lastPathComponent)")

        case .archive:
            let destDir = action.to.map { expandPath($0, context: ctx) } ?? url.deletingLastPathComponent().path
            let zipName = "\(url.deletingPathExtension().lastPathComponent).zip"
            let zipURL = URL(filePath: destDir).appendingPathComponent(zipName)
            if dryRun {
                Logger.info("    [dry-run] ARCHIVE → \(zipURL.path)")
                return ActionOutcome(nextURL: nil, destinationURL: zipURL, message: "[dry-run] Archive → \(zipURL.path)")
            }
            if action.createDirs ?? true {
                try fm.createDirectory(at: zipURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            runProcess("/usr/bin/ditto", args: ["-c", "-k", "--keepParent", url.path, zipURL.path])
            Logger.info("    ARCHIVE → \(zipURL.path)")
            return ActionOutcome(nextURL: nil, destinationURL: zipURL, message: "Archived → \(zipURL.path)")

        case .unarchive:
            let destDir = action.to.map { expandPath($0, context: ctx) } ?? url.deletingLastPathComponent().path
            let destURL = URL(filePath: destDir)
            if dryRun {
                Logger.info("    [dry-run] UNARCHIVE → \(destURL.path)")
                return ActionOutcome(nextURL: nil, destinationURL: destURL, message: "[dry-run] Unarchive → \(destURL.path)")
            }
            if action.createDirs ?? true {
                try fm.createDirectory(at: destURL, withIntermediateDirectories: true)
            }
            runProcess("/usr/bin/ditto", args: ["-x", "-k", url.path, destURL.path])
            Logger.info("    UNARCHIVE → \(destURL.path)")
            return ActionOutcome(nextURL: nil, destinationURL: destURL, message: "Unarchived → \(destURL.path)")

        case .importMusic:
            if dryRun {
                Logger.info("    [dry-run] IMPORT MUSIC")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Import into Music")
            }
            runAppleScript("tell app \"Music\" to add POSIX file \"\(url.path)\"")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Imported into Music")

        case .importPhotos:
            if dryRun {
                Logger.info("    [dry-run] IMPORT PHOTOS")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Import into Photos")
            }
            runAppleScript("tell app \"Photos\" to import {POSIX file \"\(url.path)\"}")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Imported into Photos")

        case .importTV:
            if dryRun {
                Logger.info("    [dry-run] IMPORT TV")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Import into TV")
            }
            runAppleScript("tell app \"TV\" to add POSIX file \"\(url.path)\"")
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Imported into TV")

        case .runJavaScript:
            guard let script = action.command.map({ expandTemplate($0, context: ctx) }) else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing JavaScript")
            }
            if dryRun {
                Logger.info("    [dry-run] RUN JS")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Run JavaScript")
            }
            let env = ProcessInfo.processInfo.environment.merging(["DOUMI_FILE": url.path]) { $1 }
            let status = runJXA(script, env: env).status
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Ran JavaScript (exit \(status))")

        case .runAutomator:
            guard let wf = action.command else {
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Missing Automator workflow")
            }
            if dryRun {
                Logger.info("    [dry-run] RUN AUTOMATOR: \(wf)")
                return ActionOutcome(nextURL: nil, destinationURL: nil, message: "[dry-run] Run Automator: \(wf)")
            }
            let status = runProcess("/usr/bin/automator", args: ["-i", url.path, wf]).status
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Ran Automator (exit \(status))")

        case .continueMatching:
            return ActionOutcome(nextURL: nil, destinationURL: nil, message: "Continue matching rules")
        }
    }

    private func resolveConflict(source: URL, at dest: URL, strategy: ConflictStrategy) throws -> URL? {
        guard FileManager.default.fileExists(atPath: dest.path) else { return dest }
        // Allow case-only renames on case-insensitive filesystems (same file resource, different filename)
        if Self.isSameFileResource(source, dest) && source.lastPathComponent != dest.lastPathComponent {
            return dest
        }
        switch strategy {
        case .overwrite: return dest
        case .skip:      return nil
        case .error:     throw DoumiError.destinationExists(dest)
        case .rename:
            let stem = dest.deletingPathExtension().lastPathComponent
            let ext  = dest.pathExtension
            let dir  = dest.deletingLastPathComponent()
            for i in 1...9_999 {
                let name = ext.isEmpty ? "\(stem)_\(i)" : "\(stem)_\(i).\(ext)"
                let c = dir.appendingPathComponent(name)
                if !FileManager.default.fileExists(atPath: c.path) { return c }
            }
            throw DoumiError.tooManyConflicts(dest)
        }
    }

    private static func isSamePath(_ a: URL, _ b: URL) -> Bool {
        if a.standardizedFileURL == b.standardizedFileURL { return true }
        let parentA = a.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let parentB = b.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        return parentA == parentB && a.lastPathComponent == b.lastPathComponent
    }

    private static func isSameFileResource(_ a: URL, _ b: URL) -> Bool {
        guard let idA = try? a.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier,
              let idB = try? b.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier else {
            return false
        }
        return idA.isEqual(idB)
    }
}

// MARK: - Parsers

public func parseBytes(_ s: String) -> UInt64? {
    let s = s.trimmingCharacters(in: .whitespaces).lowercased()
    guard !s.isEmpty else { return nil }
    guard let i = s.firstIndex(where: { $0.isLetter }) else { return UInt64(s) }
    guard let n = Double(s[s.startIndex..<i].trimmingCharacters(in: .whitespaces)),
          n >= 0, n.isFinite else { return nil }
    let mul: UInt64
    switch String(s[i...]).trimmingCharacters(in: .whitespaces) {
    case "b", "":   mul = 1
    case "k", "kb": mul = 1_024
    case "m", "mb": mul = 1_048_576
    case "g", "gb": mul = 1_073_741_824
    case "t", "tb": mul = 1_099_511_627_776
    default: return nil
    }
    let scaled = n * Double(mul)
    guard scaled.isFinite && scaled <= Double(UInt64.max) else { return nil }
    return UInt64(scaled)
}

public func parseDurationSeconds(_ s: String) -> Double? {
    let s = s.trimmingCharacters(in: .whitespaces).lowercased()
    guard !s.isEmpty else { return nil }
    guard let i = s.firstIndex(where: { $0.isLetter }) else {
        guard let n = Double(s), n >= 0, n.isFinite else { return nil }
        return n
    }
    guard let n = Double(s[s.startIndex..<i].trimmingCharacters(in: .whitespaces)),
          n >= 0, n.isFinite else { return nil }
    switch String(s[i...]).trimmingCharacters(in: .whitespaces) {
    case "s", "sec", "second", "seconds": return n
    case "m", "min", "minute", "minutes": return n * 60
    case "h", "hr", "hour", "hours":      return n * 3_600
    case "d", "day", "days":              return n * 86_400
    case "w", "wk", "week", "weeks":      return n * 86_400 * 7
    case "mo", "month", "months":         return n * 86_400 * 30
    case "y", "yr", "year", "years":      return n * 86_400 * 365
    default: return nil
    }
}

// MARK: - Process / shell helpers

@discardableResult
func runProcess(
    _ executablePath: String,
    args: [String],
    env: [String: String]? = nil,
    captureOutput: Bool = false
) -> (status: Int32, output: String) {
    let p = Process()
    p.executableURL = URL(filePath: executablePath)
    p.arguments = args
    if let env { p.environment = env }
    var outPipe: Pipe?
    if captureOutput {
        let o = Pipe()
        outPipe = o
        p.standardOutput = o
        p.standardError = FileHandle.nullDevice
    } else {
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
    }
    do { try p.run() } catch { return (-1, "") }
    let output: String
    if let outPipe {
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        output = String(data: data, encoding: .utf8) ?? ""
    } else {
        output = ""
    }
    p.waitUntilExit()
    return (p.terminationStatus, output)
}

@discardableResult
func runAppleScript(_ source: String, env: [String: String]? = nil, captureOutput: Bool = false) -> (status: Int32, output: String) {
    runProcess("/usr/bin/osascript", args: ["-e", source], env: env, captureOutput: captureOutput)
}

@discardableResult
func runJXA(_ source: String, env: [String: String]? = nil, captureOutput: Bool = false) -> (status: Int32, output: String) {
    runProcess("/usr/bin/osascript", args: ["-l", "JavaScript", "-e", source], env: env, captureOutput: captureOutput)
}

// MARK: - Glob matching

/// Case-insensitive glob via `fnmatch(3)`, matching the prior `LIKE[c]` semantics.
func globMatch(pattern: String, name: String) -> Bool {
    name.withCString { nptr in
        pattern.withCString { pptr in
            fnmatch(pptr, nptr, FNM_CASEFOLD) == 0
        }
    }
}

// MARK: - Regex helper

func regexMatch(_ pattern: String, in text: String) -> Bool {
    guard let r = try? Regex(pattern) else { return false }
    return text.contains(r)
}

// MARK: - Extended attributes (Spotlight metadata via getxattr / setxattr)

func readExtendedAttribute(_ attrName: String, forFile path: String) -> Data? {
    let size: Int = path.withCString { pp in
        attrName.withCString { ap in getxattr(pp, ap, nil, 0, 0, 0) }
    }
    guard size > 0 else { return nil }
    var buffer = [UInt8](repeating: 0, count: size)
    let read: Int = buffer.withUnsafeMutableBytes { raw in
        guard let base = raw.baseAddress else { return -1 }
        return path.withCString { pp in
            attrName.withCString { ap in getxattr(pp, ap, base, size, 0, 0) }
        }
    }
    guard read > 0 else { return nil }
    return Data(buffer.prefix(read))
}

/// Reads `kMDItemWhereFroms` directly via `getxattr` and decodes the binary plist.
func sourceURLs(forFile path: String) -> [String] {
    guard let data = readExtendedAttribute("com.apple.metadata:kMDItemWhereFroms", forFile: path) else {
        return []
    }
    let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    return (plist as? [String]) ?? []
}

/// Reads `kMDItemFinderComment` directly via `getxattr` and decodes the binary plist.
func finderComment(forFile path: String) -> String {
    guard let data = readExtendedAttribute("com.apple.metadata:kMDItemFinderComment", forFile: path) else {
        return ""
    }
    if let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
       let str = plist as? String {
        return str
    }
    return String(data: data, encoding: .utf8) ?? ""
}

/// Writes `kMDItemFinderComment` as a binary plist via `setxattr`.
func setFinderComment(_ comment: String, forFile path: String) throws {
    let data = try PropertyListSerialization.data(fromPropertyList: comment, format: .binary, options: 0)
    let attrName = "com.apple.metadata:kMDItemFinderComment"
    let rc: Int32 = data.withUnsafeBytes { raw in
        path.withCString { pp in
            attrName.withCString { ap in
                setxattr(pp, ap, raw.baseAddress, data.count, 0, 0)
            }
        }
    }
    if rc != 0 {
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}

/// Reads `kMDItemIsScreenCapture` via `getxattr`.
func isScreenCapture(forFile path: String) -> Bool {
    guard let data = readExtendedAttribute("com.apple.metadata:kMDItemIsScreenCapture", forFile: path) else {
        return false
    }
    guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
        return false
    }
    if let b = plist as? Bool { return b }
    if let n = plist as? NSNumber { return n.boolValue }
    return false
}
