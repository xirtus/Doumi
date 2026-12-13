internal import Foundation

public struct ParsedQuickRule: Sendable {
    public let rule: RuleConfig
    public let suggestedFolderPath: String
    public let summary: String
    public init(rule: RuleConfig, suggestedFolderPath: String, summary: String) {
        self.rule = rule; self.suggestedFolderPath = suggestedFolderPath; self.summary = summary
    }
}

public enum QuickRuleParser {
    private static let homeDirs: Set<String> = ["documents", "pictures", "movies", "music", "desktop", "downloads", "developer"]
    private static let kindNouns: [String: (String, String)] = [
        "image": ("image", "Images"), "images": ("image", "Images"), "photo": ("image", "Photos"), "photos": ("image", "Photos"),
        "picture": ("image", "Pictures"), "pictures": ("image", "Pictures"), "screenshot": ("screenshot", "Screenshots"),
        "screenshots": ("screenshot", "Screenshots"), "video": ("video", "Videos"), "videos": ("video", "Videos"),
        "movie": ("video", "Movies"), "movies": ("video", "Movies"), "audio": ("audio", "Audio"), "music": ("audio", "Music"),
        "archive": ("archive", "Archives"), "archives": ("archive", "Archives"), "installer": ("installer", "Installers"),
        "installers": ("installer", "Installers"), "doc": ("document", "Documents"), "docs": ("document", "Documents"),
        "document": ("document", "Documents"), "documents": ("document", "Documents"), "code": ("code", "Code"),
        "file": ("file", "Files"), "files": ("file", "Files"), "folder": ("directory", "Folders"),
        "folders": ("directory", "Folders"), "directory": ("directory", "Folders"), "directories": ("directory", "Folders"),
    ]
    private static let extNouns: [String: ([String], String)] = [
        "pdf": (["pdf"], "PDFs"), "pdfs": (["pdf"], "PDFs"), "dmg": (["dmg"], "DMGs"), "dmgs": (["dmg"], "DMGs"),
        "zip": (["zip"], "ZIPs"), "zips": (["zip"], "ZIPs"),
        "spreadsheet": (["xls", "xlsx", "csv", "tsv", "numbers", "ods"], "Spreadsheets"),
        "spreadsheets": (["xls", "xlsx", "csv", "tsv", "numbers", "ods"], "Spreadsheets"),
    ]

    /// Parses plain-English rules like "move pdfs containing invoice to ~/Documents/Finance/Receipts/{year}/ tag Finance".
    public static func parse(_ input: String, defaultFolder: String = "~/Downloads") -> ParsedQuickRule? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard parts.count == 2 else { return nil }
        let verb = parts[0].lowercased()
        guard ["move", "copy", "trash", "delete", "rename", "archive", "tag"].contains(verb) else { return nil }
        var rest = String(parts[1]).trimmingCharacters(in: .whitespaces)

        var folder = defaultFolder, dest: String?, tags: [String] = [], conditions: [Condition] = [], clauses: [String] = []

        // Tags & destination
        let tagPat = #"(?i)(?:\s+and)?\s+tag(?:ged)?\s+(?:with\s+|as\s+)?(.+?)(?=\s+(?:to|in|from|older|newer|larger|smaller|over|under|containing|starting|ending|named)\b|$)"#
        if let m = extract(tagPat, from: &rest) { tags += splitTags(m[1]) }
        if verb == "tag", tags.isEmpty, let m = extract(#"(?i)\s+(?:as|with)\s+(.+)$"#, from: &rest) { tags += splitTags(m[1]) }
        if let m = extract(#"(?i)\s+to\s+("([^"]+)"|'([^']+)'|(\S+))"#, from: &rest) {
            let raw = [m[2], m[3], m[4]].first { !$0.isEmpty } ?? ""
            dest = verb == "rename" ? raw : normalizePath(raw)
        }

        // Name predicates (containing, starting with, ending with, named)
        let val = #"(?:"([^"]+)"|'([^']+)'|(\S+))"#
        for (kw, label, setter) in [
            ("containing", "containing", { (c: inout Condition, v: String) in c.contains = v }),
            ("starting\\s+with", "starting with", { (c: inout Condition, v: String) in c.startsWith = v }),
            ("ending\\s+with", "ending with", { (c: inout Condition, v: String) in c.endsWith = v }),
            ("named", "named", { (c: inout Condition, v: String) in if v.contains("*") || v.contains("?") { c.glob = v } else { c.equals = v } }),
        ] {
            if let m = extract("(?i)\\b\(kw)\\s+\(val)", from: &rest) {
                let v = [m[1], m[2], m[3]].first { !$0.isEmpty } ?? ""
                var c = Condition(type: .name); setter(&c, v); conditions.append(c); clauses.append("\(label) '\(v)'")
            }
        }

        // Folder override, source domain, age, and size
        if let m = extract(#"(?i)\bin\s+((?:~|\/|\./|\b(?:desktop|downloads|documents|pictures|movies|music|developer)\b)\S*)"#, from: &rest) {
            folder = normalizePath(m[1])
        }
        if let m = extract(#"(?i)\bfrom\s+([A-Za-z0-9.-]+\.[A-Za-z]{2,}\S*)"#, from: &rest) {
            var c = Condition(type: .sourceURL); c.contains = m[1]; conditions.append(c); clauses.append("from \(m[1])")
        }
        let agePat = #"(?i)\b(older|newer)\s+than\s+(\d+(?:\.\d+)?)\s*(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h|days?|d|weeks?|wks?|w|months?|mos?|mo|years?|yrs?|y)\b"#
        while let m = extract(agePat, from: &rest) {
            let dur = "\(m[2])\(shortUnit(m[3]))"; var c = Condition(type: .age)
            if m[1].lowercased() == "older" { c.olderThan = dur; clauses.append("older than \(dur)") }
            else { c.newerThan = dur; clauses.append("newer than \(dur)") }
            conditions.append(c)
        }
        let szUnit = #"(\d+(?:\.\d+)?)\s*(tb|gb|mb|kb|b|t|g|m|k)\b"#
        if let m = extract("(?i)(?:\\b(?:larger|bigger)\\s+than|\\bover|>)\\s*\(szUnit)", from: &rest) {
            var c = Condition(type: .size); c.gt = "\(m[1])\(m[2].lowercased())"; conditions.append(c); clauses.append("> \(c.gt!)")
        }
        if let m = extract("(?i)(?:\\bsmaller\\s+than|\\bunder|<)\\s*\(szUnit)", from: &rest) {
            var c = Condition(type: .size); c.lt = "\(m[1])\(m[2].lowercased())"; conditions.append(c); clauses.append("< \(c.lt!)")
        }

        let subjectLabel = parseSubject(rest, into: &conditions)
        var actions: [Action] = []
        switch verb {
        case "move", "copy", "rename":
            guard let dest else { return nil }
            var a = Action(type: verb == "move" ? .move : (verb == "copy" ? .fileCopy : .rename))
            a.to = dest; a.onConflict = .rename; if verb != "rename" { a.createDirs = true }; actions.append(a)
        case "trash":   actions.append(Action(type: .trash))
        case "delete":  actions.append(Action(type: .delete))
        case "archive": var a = Action(type: .archive); a.to = dest; a.createDirs = true; actions.append(a)
        default: break
        }
        if !tags.isEmpty { var a = Action(type: .addTags); a.tags = tags; actions.append(a) }
        guard !actions.isEmpty, !conditions.isEmpty else { return nil }

        let ruleName = "\(verb.capitalized) \(subjectLabel)" + (clauses.isEmpty ? "" : " " + clauses.joined(separator: ", "))
        var rule = RuleConfig(); rule.name = ruleName; rule.conditions = conditions; rule.actions = actions
        var summary = "In \(folder): \(ruleName)"
        if let dest { summary += " → \(dest)" }
        if !tags.isEmpty { summary += " [tag: \(tags.joined(separator: ", "))]" }
        return ParsedQuickRule(rule: rule, suggestedFolderPath: folder, summary: summary)
    }

    private static func parseSubject(_ raw: String, into conditions: inout [Condition]) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return "Items" }
        if let (k, lbl) = kindNouns[lower] { var c = Condition(type: .kind); c.equals = k; conditions.insert(c, at: 0); return lbl }
        if let (exts, lbl) = extNouns[lower] {
            var c = Condition(type: .ext); if exts.count == 1 { c.equals = exts[0] } else { c.oneOf = exts }
            conditions.insert(c, at: 0); return lbl
        }
        let exts = lower.split { $0 == "," || $0 == " " || $0 == "/" }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty && $0 != "and" && $0 != "or" && $0.allSatisfy { $0.isLetter || $0.isNumber } }
        guard !exts.isEmpty else { return raw }
        var c = Condition(type: .ext); if exts.count == 1 { c.equals = exts[0] } else { c.oneOf = exts }
        conditions.insert(c, at: 0)
        return exts.map { ".\($0)" }.joined(separator: "/")
    }

    private static func normalizePath(_ raw: String) -> String {
        guard !raw.hasPrefix("~"), !raw.hasPrefix("/"), !raw.hasPrefix(".") else { return raw }
        return homeDirs.contains(raw.split(separator: "/", maxSplits: 1).first?.lowercased() ?? "") ? "~/\(raw)" : raw
    }

    private static func splitTags(_ raw: String) -> [String] {
        raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func shortUnit(_ u: String) -> String {
        switch u.lowercased() {
        case "s", "sec", "second", "seconds": "s"; case "m", "min", "minute", "minutes": "m"
        case "h", "hr", "hour", "hours": "h"; case "d", "day", "days": "d"
        case "w", "wk", "week", "weeks": "w"; case "mo", "mos", "month", "months": "mo"; default: "y"
        }
    }

    private static func extract(_ pattern: String, from text: inout String) -> [String]? {
        guard let rx = try? NSRegularExpression(pattern: pattern),
              let m = rx.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        let ns = text as NSString
        let groups = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        if let r = Range(m.range, in: text) { text.removeSubrange(r) }
        return groups
    }
}
