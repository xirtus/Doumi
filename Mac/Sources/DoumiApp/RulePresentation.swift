import Foundation
import SwiftUI
import DoumiCore

enum RulePresentation {
    static func shortPath(_ p: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return p == home ? "~" : p.hasPrefix(home + "/") ? "~" + p.dropFirst(home.count) : p
    }
    static func leafPath(_ p: String) -> String {
        let s = shortPath(p); return s.split(separator: "/").last.map(String.init) ?? s
    }
    static func relativeTime(_ date: Date) -> String {
        let s = max(0, Int(Date().timeIntervalSince(date)))
        if s < 10 { return "now" }; if s < 60 { return "\(s)s" }
        let m = s / 60; if m < 60 { return "\(m)m" }
        let h = m / 60; return h < 24 ? "\(h)h" : "\(h / 24)d"
    }
    static func accentColor(for name: String) -> Color {
        switch name.lowercased() {
        case "indigo": .indigo; case "blue": .blue; case "green": .green; case "mint": .mint
        case "teal": .teal; case "cyan": .cyan; case "purple": .purple; case "pink": .pink
        case "orange": .orange; case "red": .red; case "yellow": .yellow; case "gray", "grey": .gray; default: .indigo
        }
    }
    static func categoryColor(_ c: PresetCategory) -> Color {
        switch c {
        case .essentials: .indigo; case .finance: .green; case .media: .purple
        case .developer: .orange; case .work: .blue; case .cleanup: .red; case .renaming: .teal
        }
    }
    static func categoryIcon(_ c: PresetCategory) -> String {
        switch c {
        case .essentials: "sparkles"; case .finance: "banknote.fill"; case .media: "photo.stack.fill"
        case .developer: "chevron.left.forwardslash.chevron.right"; case .work: "briefcase.fill"
        case .cleanup: "trash.fill"; case .renaming: "pencil.and.outline"
        }
    }
    static func conditionIcon(_ t: ConditionType) -> String {
        switch t {
        case .name, .fullName: "textformat.characters"; case .ext: "doc.badge.ellipsis"
        case .size: "scalemass"; case .age, .currentTime: "clock"; case .kind: "folder"
        case .script, .passesAppleScript, .passesJavaScript: "terminal"; case .tags: "tag"
        case .colorLabel: "paintpalette"; case .comment: "text.bubble"; case .locked: "lock"
        case .contents: "doc.text.magnifyingglass"; case .sourceURL: "link"
        case .subfolderDepth: "arrow.down.right"; case .subItemCount: "number.square"; case .anyFile: "asterisk"
        }
    }
    static func conditionSummary(_ c: Condition) -> String {
        switch c.type {
        case .name, .fullName:
            let l = c.type == .fullName ? "full name" : "name"
            if let g = c.glob { return "\(l) matches \"\(g)\"" }; if let g = c.notGlob { return "\(l) ≠ \"\(g)\"" }
            if let r = c.regex { return "\(l) ~ /\(r)/" }; if let e = c.equals { return "\(l) is \"\(e)\"" }
            if let n = c.not { return "\(l) ≠ \"\(n)\"" }; if let s = c.startsWith { return "\(l) starts with \"\(s)\"" }
            if let s = c.endsWith { return "\(l) ends with \"\(s)\"" }; if let s = c.contains { return "\(l) contains \"\(s)\"" }
            if let a = c.oneOf { return "\(l) in [\(a.joined(separator: ", "))]" }
            if let a = c.notOneOf { return "\(l) not in [\(a.joined(separator: ", "))]" }
            if let b = c.isBlank { return b ? "\(l) is blank" : "\(l) is not blank" }
            return "\(l) condition"
        case .ext:
            if let e = c.equals { return "ext is .\(e)" }; if let a = c.oneOf { return "ext in [\(a.joined(separator: ", "))]" }
            if let n = c.not { return "ext ≠ .\(n)" }; if let a = c.notOneOf { return "ext not in [\(a.joined(separator: ", "))]" }
            return "extension condition"
        case .size:
            let p = [c.gt.map { "> \($0)" }, c.lt.map { "< \($0)" }, c.gte.map { "≥ \($0)" }, c.lte.map { "≤ \($0)" }].compactMap { $0 }
            return p.isEmpty ? "size condition" : "size " + p.joined(separator: " & ")
        case .age:
            let b = switch c.basis ?? .modified {
            case .modified: "modified"; case .created: "created"; case .added: "added"; case .lastOpened: "last opened"
            }
            let p = [c.olderThan.map { "older than \($0)" }, c.newerThan.map { "within \($0)" },
                     c.beforeDate.map { "before \($0)" }, c.afterDate.map { "after \($0)" },
                     c.inTheNext.map { "in next \($0)" }, c.notInTheNext.map { "not in next \($0)" }].compactMap { $0 }
            return p.isEmpty ? "\(b) date" : "\(b): " + p.joined(separator: ", ")
        case .kind:
            return c.not.map { "is not a \($0)" } ?? c.equals.map { "is a \($0)" }
                ?? c.oneOf.map { "kind in [\($0.joined(separator: ", "))]" } ?? "kind condition"
        case .script, .passesAppleScript, .passesJavaScript: return "script: \(c.run ?? "")"
        case .tags:
            return c.oneOf.map { "tags: \($0.joined(separator: ", "))" } ?? c.equals.map { "tag: \($0)" }
                ?? c.not.map { "not tag: \($0)" } ?? "tags condition"
        case .colorLabel:
            let neg = c.not != nil && c.not?.lowercased() != "false"
            return "color label \(neg ? "≠" : "is") \(colorLabelName(c.colorLabelValue))"
        case .comment:
            return c.contains.map { "comment contains \"\($0)\"" } ?? (c.isBlank == true ? "comment is blank" : "comment condition")
        case .locked: return c.locked == true ? "is locked" : "is not locked"
        case .contents:
            return c.contains.map { "contents contain \"\($0)\"" } ?? c.regex.map { "contents ~ /\($0)/" } ?? "contents condition"
        case .sourceURL:
            return c.contains.map { "from \"\($0)\"" } ?? c.startsWith.map { "source starts with \"\($0)\"" }
                ?? c.regex.map { "source ~ /\($0)/" } ?? (c.isBlank == true ? "no source URL" : "source URL condition")
        case .subfolderDepth: return numSummary("depth", exact: c.depth, c: c)
        case .subItemCount: return numSummary("items", exact: c.fileCount, c: c)
        case .anyFile: return "any file"
        case .currentTime:
            return c.atTime.map { "time is \($0)" } ?? c.beforeTime.map { "time before \($0)" }
                ?? c.afterTime.map { "time after \($0)" } ?? "time condition"
        }
    }
    static func actionIcon(_ t: ActionType) -> String {
        switch t {
        case .move: "arrow.right.circle.fill"; case .fileCopy: "doc.on.doc.fill"
        case .rename: "pencil.circle.fill"; case .trash: "trash.fill"; case .delete: "xmark.bin.fill"
        case .run: "terminal.fill"; case .runJavaScript: "curlybraces"; case .runAutomator: "gearshape.2.fill"
        case .notify: "bell.fill"; case .log: "text.alignleft"; case .openWith: "arrow.up.forward.app.fill"
        case .addTags: "tag.fill"; case .removeTags: "tag.slash.fill"; case .setColorLabel: "paintpalette.fill"
        case .addComment: "text.bubble.fill"; case .toggleExtension: "doc.badge.ellipsis"; case .toggleLock: "lock.fill"
        case .makeAlias: "link.circle.fill"; case .showInFinder: "magnifyingglass.circle.fill"
        case .archive: "archivebox.fill"; case .unarchive: "archivebox"; case .importMusic: "music.note"
        case .importPhotos: "photo.fill"; case .importTV: "tv.fill"; case .continueMatching: "arrow.down.circle"
        }
    }
    static func actionColor(_ t: ActionType) -> Color {
        switch t {
        case .move, .rename: .blue; case .fileCopy, .makeAlias: .teal; case .trash, .delete: .red
        case .run, .runJavaScript, .runAutomator: .orange; case .notify: .purple; case .log: .gray
        case .openWith, .showInFinder: .green; case .importMusic, .importPhotos, .importTV: .pink
        case .continueMatching: .cyan
        case .addTags, .removeTags, .setColorLabel, .addComment, .toggleExtension, .toggleLock, .archive, .unarchive: .indigo
        }
    }
    static func actionLabel(_ a: Action) -> String {
        switch a.type {
        case .move: a.to.map(leafPath) ?? "Move"; case .fileCopy: a.to.map(leafPath) ?? "Copy"
        case .rename: a.to ?? "Rename"; case .trash: "Trash"; case .delete: "Delete"
        case .run: "Script"; case .runJavaScript: "JavaScript"; case .runAutomator: "Automator"
        case .notify: "Notify"; case .log: "Log"; case .openWith: a.with ?? "Open"
        case .addTags: a.tags.map { "Tag: \($0.joined(separator: ", "))" } ?? "Add Tags"
        case .removeTags: "Remove Tags"; case .setColorLabel: "Label: \(colorLabelName(a.colorLabel))"
        case .addComment: "Comment"; case .toggleExtension: "Ext Toggle"; case .toggleLock: "Lock Toggle"
        case .makeAlias: a.to.map { "Alias → \(leafPath($0))" } ?? "Alias"; case .showInFinder: "Show in Finder"
        case .archive: "Archive"; case .unarchive: "Unarchive"; case .importMusic: "→ Music"
        case .importPhotos: "→ Photos"; case .importTV: "→ TV"; case .continueMatching: "Continue"
        }
    }
    static func actionSummary(_ a: Action) -> String {
        switch a.type {
        case .move: "Move → \(a.to.map(shortPath) ?? "(no destination)")"
        case .fileCopy: "Copy → \(a.to.map(shortPath) ?? "(no destination)")"
        case .rename: "Rename → \"\(a.to ?? "(no template)")\""; case .trash: "Move to Trash"
        case .delete: "Delete permanently"; case .run: "Run: \(a.command ?? "")"
        case .runJavaScript: "Run JavaScript"; case .runAutomator: "Run Automator: \(a.command ?? "")"
        case .notify: "Notify: \"\(a.message ?? "")\""; case .log: "Log: \(a.message ?? "file path")"
        case .openWith: a.with.map { "Open with \($0)" } ?? "Open with default app"
        case .addTags: "Add tags: \(a.tags?.joined(separator: ", ") ?? a.message ?? "")"
        case .removeTags: "Remove tags: \(a.tags?.joined(separator: ", ") ?? a.message ?? "")"
        case .setColorLabel: "Set color label → \(colorLabelName(a.colorLabel))"
        case .addComment: "Add comment: \"\(a.message ?? "")\""
        case .toggleExtension: "Toggle extension visibility"; case .toggleLock: "Toggle lock"
        case .makeAlias: "Make alias → \(a.to.map(shortPath) ?? "same folder")"
        case .showInFinder: "Show in Finder"; case .archive: a.to.map { "Archive → \(shortPath($0))" } ?? "Archive to zip"
        case .unarchive: a.to.map { "Unarchive → \(shortPath($0))" } ?? "Unarchive"
        case .importMusic: "Import into Music"; case .importPhotos: "Import into Photos"
        case .importTV: "Import into TV"; case .continueMatching: "Continue matching rules"
        }
    }
    private static func colorLabelName(_ i: Int?) -> String {
        switch i { case 1: "Gray"; case 2: "Green"; case 3: "Purple"; case 4: "Blue"; case 5: "Yellow"; case 6: "Red"; case 7: "Orange"; default: "None" }
    }
    private static func numSummary(_ l: String, exact: Int?, c: Condition) -> String {
        exact.map { "\(l) = \($0)" } ?? c.gt.map { "\(l) > \($0)" } ?? c.lt.map { "\(l) < \($0)" }
            ?? c.gte.map { "\(l) ≥ \($0)" } ?? c.lte.map { "\(l) ≤ \($0)" } ?? "\(l) condition"
    }
}
