import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DoumiCore

// MARK: - Condition & Action Enums (22 Condition Fields, 29 Action Types)

enum ConditionField: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case name = "Name", fullName = "Full Name", ext = "Extension"
    case dateAdded = "Date Added", dateCreated = "Date Created", dateModified = "Date Last Modified", dateLastOpened = "Date Last Opened", currentTime = "Current Time"
    case kind = "Kind", tags = "Tags", colorLabel = "Color Label", comment = "Comment", size = "Size", locked = "Locked", contents = "Contents", sourceURL = "Source URL / Address"
    case subfolderDepth = "Subfolder Depth", subItemCount = "Sub-item Count", anyFile = "Any File"
    case passesAppleScript = "Passes AppleScript", passesJavaScript = "Passes JavaScript", shellScript = "Passes shell script"
}

enum NameOp: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case contains = "contains", doesNotContain = "does not contain", startsWith = "starts with", endsWith = "ends with"
    case is_ = "is", isNot = "is not", matchesGlob = "matches", doesNotMatch = "does not match", matchesRegex = "matches regex"
    case isAmong = "is among", isNotAmong = "is not among", isBlank = "is blank", isNotBlank = "is not blank"
}

enum DateOp: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case isInTheLast = "is in the last", isNotInTheLast = "is not in the last", isInTheNext = "is in the next", isNotInTheNext = "is not in the next"
    case isOlderThan = "is older than", isNewerThan = "is newer than", isBefore = "is before", isAfter = "is after"
    case occursAt = "occurs at", occursBefore = "occurs before", occursAfter = "occurs after", didChange = "did change", didNotChange = "did not change", isBlank = "is blank", isNotBlank = "is not blank"
    var usesRelativeTime: Bool { [.isInTheLast, .isNotInTheLast, .isInTheNext, .isNotInTheNext, .isOlderThan, .isNewerThan].contains(self) }
    var usesAbsoluteDate: Bool { self == .isBefore || self == .isAfter }
    var usesTimeOfDay: Bool { self == .occursAt || self == .occursBefore || self == .occursAfter }
}

enum DateUnit: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case minutes = "Minutes", hours = "Hours", days = "Days", weeks = "Weeks", months = "Months", years = "Years"
    var suffix: String { switch self { case .minutes: "m"; case .hours: "h"; case .days: "d"; case .weeks: "w"; case .months: "mo"; case .years: "y" } }
    static func parse(_ raw: String) -> (Int, DateUnit) {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), d = t.prefix(while: \.isNumber), n = Int(d) ?? 7
        return switch String(t.dropFirst(d.count)) { case "m", "min", "mins", "minute", "minutes": (n, .minutes); case "h", "hr", "hrs", "hour", "hours": (n, .hours); case "w", "wk", "wks", "week", "weeks": (n, .weeks); case "mo", "mon", "month", "months": (n, .months); case "y", "yr", "yrs", "year", "years": (n, .years); default: (n, .days) }
    }
}

enum SizeCmp: String, CaseIterable, Identifiable { var id: String { rawValue }; case greaterThan = "is greater than", lessThan = "is less than", atLeast = "is at least", atMost = "is at most", exactly = "is exactly" }

enum SizeUnit: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case bytes = "bytes", kb = "KB", mb = "MB", gb = "GB"
    var yamlSuffix: String { self == .bytes ? "b" : rawValue }
    static func parse(_ raw: String) -> (Int, SizeUnit) {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), d = t.prefix(while: \.isNumber), n = Int(d) ?? 1
        return switch String(t.dropFirst(d.count)).trimmingCharacters(in: .whitespaces) { case "b", "byte", "bytes": (n, .bytes); case "k", "kb", "kib": (n, .kb); case "g", "gb", "gib": (n, .gb); default: (n, .mb) }
    }
}

enum ExtOp: String, CaseIterable, Identifiable { var id: String { rawValue }; case is_ = "is", isNot = "is not", isOneOf = "is one of", isNotOneOf = "is not one of" }
enum NumericOp: String, CaseIterable, Identifiable { var id: String { rawValue }; case equals = "is", greaterThan = "is greater than", lessThan = "is less than", atLeast = "is at least", atMost = "is at most" }

enum KindOpt: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case file, folder, alias, package, image, video, audio, document, archive, pdf, screenshot
    var label: String { self == .package ? "Package / App" : (self == .pdf ? "PDF" : rawValue.capitalized) }
    static func from(_ raw: String) -> KindOpt {
        switch raw.lowercased() { case "directory", "folder": .folder; case "app", "package": .package; case "symlink", "link", "alias": .alias; default: KindOpt(rawValue: raw.lowercased()) ?? .file }
    }
}

enum ActionDraftType: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case move = "Move", copy = "Copy", rename = "Rename", sortIntoSubfolder = "Sort into subfolder"
    case trash = "Move to Trash", delete = "Delete", archive = "Archive (zip)", unarchive = "Unarchive", makeAlias = "Make alias"
    case addTags = "Add tags", removeTags = "Remove tags", setColorLabel = "Set color label", addComment = "Add comment", toggleExtension = "Toggle extension", toggleLock = "Toggle lock"
    case openWith = "Open", showInFinder = "Show in Finder", importMusic = "Import into Music", importPhotos = "Import into Photos", importTV = "Import into TV"
    case notify = "Display notification", log = "Log"
    case runShellScript = "Run shell script", runAppleScript = "Run AppleScript", runJavaScript = "Run JavaScript", runAutomator = "Run Automator workflow", runShortcut = "Run Shortcut"
    case continueMatching = "Continue matching rules", ignore = "Ignore"
}

enum ColorLabel: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case none = "None", gray = "Gray", green = "Green", purple = "Purple", blue = "Blue", yellow = "Yellow", red = "Red", orange = "Orange"
    var labelColor: Color { switch self { case .none: Color(nsColor: .controlBackgroundColor); case .gray: .gray; case .green: .green; case .purple: .purple; case .blue: .blue; case .yellow: .yellow; case .red: .red; case .orange: .orange } }
    var finderIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    static func from(index: Int) -> ColorLabel { allCases.first { $0.finderIndex == index } ?? .none }
}

enum SortMode: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case yearMonth = "Year / Month", yearQuarter = "Year / Quarter", year = "Year", ext = "Extension", kind = "Kind", custom = "Custom pattern"
    func pattern(base: String) -> String {
        let b = base.isEmpty ? "~" : base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return switch self { case .yearMonth: "\(b)/{year}/{month}/"; case .yearQuarter: "\(b)/{year}/{quarter}/"; case .year: "\(b)/{year}/"; case .ext: "\(b)/{ext}/"; case .kind: "\(b)/{kind}/"; case .custom: "\(b)/" }
    }
}

private func nonEmpty(_ s: String) -> String? { s.isEmpty ? nil : s }
private func splitTrimmed(_ s: String, by sep: Character) -> [String]? { let p = s.split(separator: sep).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }; return p.isEmpty ? nil : p }
private func parseDate(_ s: String, _ fmt: String) -> Date? { let df = DateFormatter(); df.dateFormat = fmt; return df.date(from: s) }
private func formatDate(_ d: Date, _ fmt: String) -> String { let df = DateFormatter(); df.dateFormat = fmt; return df.string(from: d) }

// MARK: - Lossless Condition & Action Drafts

struct ConditionDraft: Identifiable {
    var id = UUID(); var field: ConditionField = .name
    var nameOp: NameOp = .contains; var nameValue = ""; var nameListValue = ""
    var extOp: ExtOp = .is_; var extValue = ""
    var dateOp: DateOp = .isInTheLast; var dateValue = 7; var dateUnit: DateUnit = .days
    var absoluteDate = Date(); var timeOfDay = Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? Date()
    var sizeCmp: SizeCmp = .greaterThan; var sizeValue = 1; var sizeUnit: SizeUnit = .mb
    var kindIsNot = false; var kindValue: KindOpt = .file
    var lockedValue = true; var condColorLabel: ColorLabel = .none; var colorIsNot = false
    var numericOp: NumericOp = .greaterThan; var numericValue = 0; var scriptValue = ""

    static func from(_ c: Condition) -> ConditionDraft {
        var d = ConditionDraft()
        switch c.type {
        case .name, .fullName, .comment, .contents, .sourceURL:
            d.field = switch c.type { case .fullName: .fullName; case .comment: .comment; case .contents: .contents; case .sourceURL: .sourceURL; default: .name }
            populateText(from: c, into: &d)
        case .ext:
            d.field = .ext
            if let e = c.equals { d.extOp = .is_; d.extValue = e } else if let n = c.not { d.extOp = .isNot; d.extValue = n }
            else if let l = c.oneOf { d.extOp = .isOneOf; d.extValue = l.joined(separator: ", ") } else if let l = c.notOneOf { d.extOp = .isNotOneOf; d.extValue = l.joined(separator: ", ") }
        case .age, .currentTime:
            if c.type == .currentTime { d.field = .currentTime }
            else { d.field = switch c.basis ?? .modified { case .added: .dateAdded; case .created: .dateCreated; case .lastOpened: .dateLastOpened; case .modified: .dateModified } }
            if let s = c.olderThan { d.dateOp = .isOlderThan; (d.dateValue, d.dateUnit) = DateUnit.parse(s) }
            else if let s = c.newerThan { d.dateOp = .isInTheLast; (d.dateValue, d.dateUnit) = DateUnit.parse(s) }
            else if let s = c.inTheNext { d.dateOp = .isInTheNext; (d.dateValue, d.dateUnit) = DateUnit.parse(s) }
            else if let s = c.notInTheNext { d.dateOp = .isNotInTheNext; (d.dateValue, d.dateUnit) = DateUnit.parse(s) }
            else if let iso = c.beforeDate { d.dateOp = .isBefore; d.absoluteDate = parseDate(iso, "yyyy-MM-dd") ?? Date() }
            else if let iso = c.afterDate { d.dateOp = .isAfter; d.absoluteDate = parseDate(iso, "yyyy-MM-dd") ?? Date() }
            else if let t = c.atTime { d.dateOp = .occursAt; d.timeOfDay = parseDate(t, "HH:mm") ?? d.timeOfDay }
            else if let t = c.beforeTime { d.dateOp = .occursBefore; d.timeOfDay = parseDate(t, "HH:mm") ?? d.timeOfDay }
            else if let t = c.afterTime { d.dateOp = .occursAfter; d.timeOfDay = parseDate(t, "HH:mm") ?? d.timeOfDay }
            else if let ch = c.didChange { d.dateOp = ch ? .didChange : .didNotChange } else if let bl = c.isBlank { d.dateOp = bl ? .isBlank : .isNotBlank }
        case .size:
            d.field = .size
            if let gte = c.gte, let lte = c.lte, gte == lte { d.sizeCmp = .exactly; (d.sizeValue, d.sizeUnit) = SizeUnit.parse(gte) }
            else if let s = c.gt { d.sizeCmp = .greaterThan; (d.sizeValue, d.sizeUnit) = SizeUnit.parse(s) }
            else if let s = c.lt { d.sizeCmp = .lessThan; (d.sizeValue, d.sizeUnit) = SizeUnit.parse(s) }
            else if let s = c.gte { d.sizeCmp = .atLeast; (d.sizeValue, d.sizeUnit) = SizeUnit.parse(s) }
            else if let s = c.lte { d.sizeCmp = .atMost; (d.sizeValue, d.sizeUnit) = SizeUnit.parse(s) }
        case .kind: d.field = .kind; if let n = c.not { d.kindIsNot = true; d.kindValue = KindOpt.from(n) } else if let e = c.equals { d.kindValue = KindOpt.from(e) }
        case .tags: d.field = .tags; d.nameValue = c.oneOf?.joined(separator: ", ") ?? c.equals ?? ""
        case .colorLabel:
            d.field = .colorLabel; d.condColorLabel = ColorLabel.from(index: c.colorLabelValue ?? c.equals.flatMap(Int.init) ?? c.not.flatMap(Int.init) ?? 0)
            d.colorIsNot = (c.not != nil && c.not?.lowercased() != "false")
        case .locked: d.field = .locked; d.lockedValue = c.locked ?? true
        case .subfolderDepth: d.field = .subfolderDepth; populateNum(from: c, direct: c.depth, into: &d)
        case .subItemCount: d.field = .subItemCount; populateNum(from: c, direct: c.fileCount, into: &d)
        case .anyFile: d.field = .anyFile
        case .passesAppleScript: d.field = .passesAppleScript; d.scriptValue = c.run ?? ""
        case .passesJavaScript: d.field = .passesJavaScript; d.scriptValue = c.run ?? ""
        case .script: d.field = .shellScript; d.scriptValue = c.run ?? ""
        }
        return d
    }

    private static func populateText(from c: Condition, into d: inout ConditionDraft) {
        if let bl = c.isBlank { d.nameOp = bl ? .isBlank : .isNotBlank }
        else if let l = c.oneOf { d.nameOp = .isAmong; d.nameListValue = l.joined(separator: "\n") }
        else if let l = c.notOneOf { d.nameOp = .isNotAmong; d.nameListValue = l.joined(separator: "\n") }
        else if let r = c.regex { d.nameOp = .matchesRegex; d.nameValue = r } else if let g = c.glob { d.nameOp = .matchesGlob; d.nameValue = g }
        else if let ng = c.notGlob {
            if ng.hasPrefix("*") && ng.hasSuffix("*") && ng.count >= 2 { d.nameOp = .doesNotContain; d.nameValue = String(ng.dropFirst().dropLast()) } else { d.nameOp = .doesNotMatch; d.nameValue = ng }
        }
        else if let n = c.not { d.nameOp = .isNot; d.nameValue = n } else if let e = c.equals { d.nameOp = .is_; d.nameValue = e }
        else if let s = c.startsWith { d.nameOp = .startsWith; d.nameValue = s } else if let s = c.endsWith { d.nameOp = .endsWith; d.nameValue = s }
        else if let s = c.contains { d.nameOp = .contains; d.nameValue = s }
    }

    private static func populateNum(from c: Condition, direct: Int?, into d: inout ConditionDraft) {
        if let v = direct ?? c.equals.flatMap(Int.init) { d.numericOp = .equals; d.numericValue = v }
        else if let v = c.gt.flatMap(Int.init) { d.numericOp = .greaterThan; d.numericValue = v } else if let v = c.lt.flatMap(Int.init) { d.numericOp = .lessThan; d.numericValue = v }
        else if let v = c.gte.flatMap(Int.init) { d.numericOp = .atLeast; d.numericValue = v } else if let v = c.lte.flatMap(Int.init) { d.numericOp = .atMost; d.numericValue = v }
    }

    func toCondition() -> Condition? {
        switch field {
        case .name, .fullName, .comment, .contents, .sourceURL:
            let t: ConditionType = switch field { case .fullName: .fullName; case .comment: .comment; case .contents: .contents; case .sourceURL: .sourceURL; default: .name }
            var c = Condition(type: t)
            switch nameOp {
            case .contains: c.contains = nonEmpty(nameValue); case .doesNotContain: c.notGlob = nonEmpty(nameValue).map { "*\($0)*" }
            case .startsWith: c.startsWith = nonEmpty(nameValue); case .endsWith: c.endsWith = nonEmpty(nameValue); case .is_: c.equals = nonEmpty(nameValue)
            case .isNot: if t == .sourceURL { c.notGlob = nonEmpty(nameValue) } else { c.not = nonEmpty(nameValue) }
            case .matchesGlob: c.glob = nonEmpty(nameValue); case .doesNotMatch: c.notGlob = nonEmpty(nameValue); case .matchesRegex: c.regex = nonEmpty(nameValue)
            case .isAmong: c.oneOf = splitTrimmed(nameListValue, by: "\n"); case .isNotAmong: c.notOneOf = splitTrimmed(nameListValue, by: "\n")
            case .isBlank: c.isBlank = true; case .isNotBlank: c.isBlank = false
            }
            return c
        case .ext:
            var c = Condition(type: .ext); let parts = splitTrimmed(extValue, by: ",")
            switch extOp { case .is_: c.equals = parts?.first; case .isNot: c.not = parts?.first; case .isOneOf: c.oneOf = parts; case .isNotOneOf: c.notOneOf = parts }
            return c
        case .dateAdded, .dateCreated, .dateModified, .dateLastOpened, .currentTime:
            var c = Condition(type: field == .currentTime ? .currentTime : .age)
            switch field { case .dateAdded: c.basis = .added; case .dateCreated: c.basis = .created; case .dateModified: c.basis = .modified; case .dateLastOpened: c.basis = .lastOpened; default: break }
            let val = "\(dateValue)\(dateUnit.suffix)"
            switch dateOp {
            case .isInTheLast, .isNewerThan: c.newerThan = val; case .isNotInTheLast, .isOlderThan: c.olderThan = val
            case .isInTheNext: c.inTheNext = val; case .isNotInTheNext: c.notInTheNext = val
            case .isBefore: c.beforeDate = formatDate(absoluteDate, "yyyy-MM-dd"); case .isAfter: c.afterDate = formatDate(absoluteDate, "yyyy-MM-dd")
            case .occursAt: c.atTime = formatDate(timeOfDay, "HH:mm"); case .occursBefore: c.beforeTime = formatDate(timeOfDay, "HH:mm"); case .occursAfter: c.afterTime = formatDate(timeOfDay, "HH:mm")
            case .didChange: c.didChange = true; case .didNotChange: c.didChange = false; case .isBlank: c.isBlank = true; case .isNotBlank: c.isBlank = false
            }
            return c
        case .size:
            var c = Condition(type: .size); let v = "\(sizeValue)\(sizeUnit.yamlSuffix)"
            switch sizeCmp { case .greaterThan: c.gt = v; case .lessThan: c.lt = v; case .atLeast: c.gte = v; case .atMost: c.lte = v; case .exactly: c.gte = v; c.lte = v }
            return c
        case .kind: var c = Condition(type: .kind); if kindIsNot { c.not = kindValue.rawValue } else { c.equals = kindValue.rawValue }; return c
        case .tags: var c = Condition(type: .tags); c.oneOf = splitTrimmed(nameValue, by: ","); return c
        case .colorLabel: var c = Condition(type: .colorLabel); c.colorLabelValue = condColorLabel.finderIndex; c.not = colorIsNot ? "true" : nil; return c
        case .locked: var c = Condition(type: .locked); c.locked = lockedValue; return c
        case .subfolderDepth, .subItemCount:
            let isDepth = field == .subfolderDepth; var c = Condition(type: isDepth ? .subfolderDepth : .subItemCount); let v = String(numericValue)
            switch numericOp { case .equals: if isDepth { c.depth = numericValue } else { c.fileCount = numericValue }; case .greaterThan: c.gt = v; case .lessThan: c.lt = v; case .atLeast: c.gte = v; case .atMost: c.lte = v }
            return c
        case .anyFile: return Condition(type: .anyFile)
        case .passesAppleScript, .passesJavaScript, .shellScript:
            var c = Condition(type: field == .passesAppleScript ? .passesAppleScript : (field == .passesJavaScript ? .passesJavaScript : .script)); c.run = nonEmpty(scriptValue); return c
        }
    }
}

struct ActionDraft: Identifiable {
    var id = UUID(); var type: ActionDraftType = .move
    var destination = ""; var onConflict: ConflictStrategy = .rename; var createDirs = true
    var renameTo = "{name}.{ext}"; var sortBase = ""; var sortMode: SortMode = .yearMonth; var sortCustomPattern = "{year}/{month}"
    var command = ""; var notifTitle = "Doumi"; var notifMessage = "Processed {name}"
    var openWithApp = ""; var aliasDestination = ""; var tagsValue = ""
    var colorLabel: ColorLabel = .none; var logMessage = "{filename}"; var shortcutName = ""; var commentText = ""

    static func from(_ a: Action) -> ActionDraft {
        var d = ActionDraft(); let tags = (a.tags?.isEmpty == false ? a.tags?.joined(separator: ", ") : nil) ?? a.message ?? ""
        switch a.type {
        case .move: d.type = .move; d.destination = a.to ?? ""; d.onConflict = a.onConflict ?? .rename; d.createDirs = a.createDirs ?? true
        case .fileCopy: d.type = .copy; d.destination = a.to ?? ""; d.onConflict = a.onConflict ?? .rename; d.createDirs = a.createDirs ?? true
        case .rename: d.type = .rename; d.renameTo = a.to ?? "{name}.{ext}"
        case .trash: d.type = .trash; case .delete: d.type = .delete
        case .archive: d.type = .archive; d.destination = a.to ?? ""; case .unarchive: d.type = .unarchive; d.destination = a.to ?? ""
        case .makeAlias: d.type = .makeAlias; d.aliasDestination = a.to ?? ""
        case .addTags: d.type = .addTags; d.tagsValue = tags; case .removeTags: d.type = .removeTags; d.tagsValue = tags
        case .setColorLabel: d.type = .setColorLabel; d.colorLabel = ColorLabel.from(index: a.colorLabel ?? a.message.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0)
        case .addComment: d.type = .addComment; d.commentText = a.message ?? ""; case .toggleExtension: d.type = .toggleExtension; case .toggleLock: d.type = .toggleLock
        case .openWith: d.type = .openWith; d.openWithApp = a.with ?? ""; case .showInFinder: d.type = .showInFinder
        case .importMusic: d.type = .importMusic; case .importPhotos: d.type = .importPhotos; case .importTV: d.type = .importTV
        case .notify: d.type = .notify; d.notifTitle = a.title ?? "Doumi"; d.notifMessage = a.message ?? ""
        case .log: d.type = .log; d.logMessage = a.message ?? "{filename}"
        case .run: d.type = .runShellScript; d.command = a.command ?? ""; case .runJavaScript: d.type = .runJavaScript; d.command = a.command ?? ""
        case .runAutomator: d.type = .runAutomator; d.command = a.command ?? ""; case .continueMatching: d.type = .continueMatching
        }
        return d
    }

    func toAction() -> Action? {
        switch type {
        case .move, .copy: var a = Action(type: type == .move ? .move : .fileCopy); a.to = nonEmpty(destination); a.onConflict = onConflict; a.createDirs = createDirs; return a
        case .rename: var a = Action(type: .rename); a.to = nonEmpty(renameTo); return a
        case .sortIntoSubfolder:
            var a = Action(type: .move); let b = sortBase.isEmpty ? "~" : sortBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            a.to = sortMode == .custom ? "\(b)/\(sortCustomPattern.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/" : sortMode.pattern(base: sortBase)
            a.createDirs = true; a.onConflict = onConflict; return a
        case .trash: return Action(type: .trash); case .delete: return Action(type: .delete)
        case .archive: var a = Action(type: .archive); a.to = nonEmpty(destination); return a; case .unarchive: var a = Action(type: .unarchive); a.to = nonEmpty(destination); return a
        case .makeAlias: var a = Action(type: .makeAlias); a.to = nonEmpty(aliasDestination.trimmingCharacters(in: .whitespacesAndNewlines)); a.createDirs = true; return a
        case .addTags: var a = Action(type: .addTags); a.tags = splitTrimmed(tagsValue, by: ","); return a; case .removeTags: var a = Action(type: .removeTags); a.tags = splitTrimmed(tagsValue, by: ","); return a
        case .setColorLabel: var a = Action(type: .setColorLabel); a.colorLabel = colorLabel.finderIndex; return a; case .addComment: var a = Action(type: .addComment); a.message = nonEmpty(commentText); return a
        case .toggleExtension: return Action(type: .toggleExtension); case .toggleLock: return Action(type: .toggleLock)
        case .openWith: var a = Action(type: .openWith); a.with = nonEmpty(openWithApp); return a; case .showInFinder: return Action(type: .showInFinder)
        case .importMusic: return Action(type: .importMusic); case .importPhotos: return Action(type: .importPhotos); case .importTV: return Action(type: .importTV)
        case .notify: var a = Action(type: .notify); a.title = nonEmpty(notifTitle); a.message = nonEmpty(notifMessage); return a
        case .log: var a = Action(type: .log); a.message = nonEmpty(logMessage); return a
        case .runShellScript: var a = Action(type: .run); a.command = nonEmpty(command); return a
        case .runAppleScript: var a = Action(type: .run); a.command = "osascript -e '\(command.replacingOccurrences(of: "'", with: "'\\''"))'"; return a
        case .runJavaScript: var a = Action(type: .runJavaScript); a.command = nonEmpty(command); return a; case .runAutomator: var a = Action(type: .runAutomator); a.command = nonEmpty(command); return a
        case .runShortcut: var a = Action(type: .run); a.command = shortcutName.isEmpty ? nil : "shortcuts run \"\(shortcutName)\" --input-path \"$DOUMI_FILE\""; return a
        case .continueMatching: return Action(type: .continueMatching); case .ignore: return nil
        }
    }
}

// MARK: - Rule Editor View

struct RuleEditorView: View {
    @Environment(AppState.self) private var state; @Environment(\.dismiss) private var dismiss
    let initialFolderPath: String?; let editingRule: RuleConfig?; let onSave: (String, RuleConfig) -> Void
    @State private var folderPath: String; @State private var ruleName: String; @State private var matchMode: MatchMode
    @State private var conditions: [ConditionDraft]; @State private var actions: [ActionDraft]; @State private var stopAfterMatch: Bool

    private var isEditing: Bool { editingRule != nil }
    private var suggestedFolders: [(String, String)] {
        [("Desktop", "~/Desktop"), ("Downloads", "~/Downloads"), ("Documents", "~/Documents"), ("Pictures", "~/Pictures"), ("Music", "~/Music"), ("Movies", "~/Movies"), ("Applications", "/Applications"), ("Home", "~")]
            .filter { FileManager.default.fileExists(atPath: ($0.1 as NSString).expandingTildeInPath) }
    }
    private static func initialDrafts(for r: RuleConfig?) -> ([ConditionDraft], [ActionDraft]) {
        let cs = r?.conditions.map(ConditionDraft.from) ?? [], acts = r?.actions.map(ActionDraft.from) ?? []
        return (cs.isEmpty ? [ConditionDraft()] : cs, acts.isEmpty ? [ActionDraft()] : acts)
    }

    init(initialFolderPath: String? = nil, editingRule: RuleConfig? = nil, onSave: @escaping (String, RuleConfig) -> Void) {
        self.initialFolderPath = initialFolderPath; self.editingRule = editingRule; self.onSave = onSave
        let (cs, acts) = Self.initialDrafts(for: editingRule)
        _folderPath = State(initialValue: initialFolderPath ?? ""); _ruleName = State(initialValue: editingRule?.name ?? "")
        _matchMode = State(initialValue: editingRule?.match ?? .all); _stopAfterMatch = State(initialValue: editingRule?.stop ?? true)
        _conditions = State(initialValue: cs); _actions = State(initialValue: acts)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(isEditing ? "Edit Rule" : "New Rule", systemImage: isEditing ? "slider.horizontal.3" : "plus.square.on.square").font(.headline); Spacer()
                    if isEditing { Text(RulePresentation.shortPath(folderPath)).font(.caption.monospaced()).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.vertical, 3).background(.quinary, in: Capsule()) }
                }
                if !isEditing {
                    HStack(spacing: 10) {
                        Text("In Folder:").font(.system(size: 13, weight: .medium)).frame(width: 82, alignment: .trailing)
                        Picker("", selection: $folderPath) {
                            if !state.config.watch.isEmpty { Section("Watched Folders") { ForEach(state.config.watch) { Text(RulePresentation.shortPath($0.path)).tag($0.path) } } }
                            Section("Common Folders") { ForEach(suggestedFolders, id: \.1) { Text($0.0).tag($0.1) } }
                            if !folderPath.isEmpty && !state.config.watch.contains(where: { $0.path == folderPath }) && !suggestedFolders.contains(where: { $0.1 == folderPath }) {
                                Section("Selected") { Text(RulePresentation.shortPath(folderPath)).tag(folderPath) }
                            }
                        }.frame(width: 220).fixedSize()
                        folderBrowseButton($folderPath, appendSlash: false, label: "Browse…"); Spacer()
                    }
                }
                HStack(spacing: 10) {
                    Text("Rule Name:").font(.system(size: 13, weight: .medium)).frame(width: 82, alignment: .trailing)
                    TextField("e.g. Archive Old Downloads", text: $ruleName).textFieldStyle(.roundedBorder)
                }
            }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 5) {
                            Text("If").font(.system(size: 13))
                            Picker("", selection: $matchMode) { Text("all").tag(MatchMode.all); Text("any").tag(MatchMode.any); Text("none").tag(MatchMode.none) }.frame(width: 72).fixedSize()
                            Text("of the following conditions are met:").font(.system(size: 13)); Spacer()
                        }
                        ForEach($conditions) { $c in ConditionRow(draft: $c) { conditions.removeAll { $0.id == c.id }; if conditions.isEmpty { conditions.append(ConditionDraft()) } } }
                        Button { withAnimation(.easeInOut(duration: 0.15)) { conditions.append(ConditionDraft()) } } label: { Label("Add Condition", systemImage: "plus.circle").font(.system(size: 12, weight: .medium)) }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Do the following to the matched file or folder:").font(.system(size: 13))
                        ForEach($actions) { $a in ActionRow(draft: $a) { actions.removeAll { $0.id == a.id }; if actions.isEmpty { actions.append(ActionDraft()) } } }
                        Button { withAnimation(.easeInOut(duration: 0.15)) { actions.append(ActionDraft()) } } label: { Label("Add Action", systemImage: "plus.circle").font(.system(size: 12, weight: .medium)) }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
                        Toggle("Stop processing other rules after this rule matches", isOn: $stopAfterMatch).toggleStyle(.checkbox).font(.caption).padding(.top, 2)
                    }
                }.padding(20)
            }
            Divider()
            HStack {
                Button("Revert") { revert() }.buttonStyle(.bordered); Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isEditing ? "Save Changes" : "Save Rule") { save() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(folderPath.isEmpty)
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(minWidth: 740, idealWidth: 800, minHeight: 540, idealHeight: 650)
        .onAppear { if folderPath.isEmpty { folderPath = initialFolderPath ?? state.config.watch.first?.path ?? suggestedFolders.first?.1 ?? "" } }
    }

    private func revert() {
        let (cs, acts) = Self.initialDrafts(for: editingRule)
        ruleName = editingRule?.name ?? ""; matchMode = editingRule?.match ?? .all; stopAfterMatch = editingRule?.stop ?? true; conditions = cs; actions = acts
    }

    private func save() {
        var rule = RuleConfig()
        if let existing = editingRule { rule.id = existing.id; rule.enabled = existing.enabled }
        rule.name = nonEmpty(ruleName.trimmingCharacters(in: .whitespacesAndNewlines)); rule.match = matchMode
        rule.stop = actions.contains { $0.type == .continueMatching } ? false : stopAfterMatch
        rule.conditions = conditions.compactMap { $0.toCondition() }; rule.actions = actions.compactMap { $0.toAction() }
        onSave(folderPath, rule); dismiss()
    }
}

// MARK: - Shared Editor Helpers

@MainActor private func cardRow<Content: View>(onRemove: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
    HStack(alignment: .top, spacing: 6) {
        content().frame(maxWidth: .infinity, alignment: .leading)
        Button(action: onRemove) { Image(systemName: "minus.circle.fill").font(.system(size: 16)).foregroundStyle(.red.opacity(0.75)) }.buttonStyle(.plain).padding(.top, 3)
    }
    .padding(10).background(Color(nsColor: .controlBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5))
}
@MainActor private func labeledField<Content: View>(_ label: String, width: CGFloat? = nil, @ViewBuilder content: () -> Content) -> some View {
    HStack(spacing: 6) { Text(label).font(width != nil ? .caption : .system(size: 13)).foregroundStyle(.secondary).frame(width: width, alignment: .trailing); content() }
}
@MainActor private func folderBrowseButton(_ binding: Binding<String>, appendSlash: Bool = true, label: String? = nil) -> some View {
    Button {
        let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true; p.prompt = "Select"
        if p.runModal() == .OK, let u = p.url { let s = RulePresentation.shortPath(u.path); binding.wrappedValue = appendSlash && !s.hasSuffix("/") ? s + "/" : s }
    } label: { if let label { Text(label) } else { Image(systemName: "folder.badge.plus") } }.buttonStyle(.bordered).controlSize(label == nil ? .small : .regular)
}
@MainActor private func colorDotPicker(selection: Binding<ColorLabel>) -> some View {
    HStack(spacing: 6) {
        HStack(spacing: 5) {
            ForEach(ColorLabel.allCases) { lbl in
                Button { selection.wrappedValue = lbl } label: {
                    Circle().fill(lbl.labelColor).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(selection.wrappedValue == lbl ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selection.wrappedValue == lbl ? 2 : 0.5))
                }.buttonStyle(.plain).help(lbl.rawValue)
            }
        }
        Text(selection.wrappedValue.rawValue).font(.caption).foregroundStyle(.secondary)
    }
}
@MainActor private func scriptEditor(text: Binding<String>, hint: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        TextEditor(text: text).font(.system(size: 12, design: .monospaced)).frame(height: 56)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5))
        editorHint(hint)
    }
}
@MainActor private func numberWithStepper(value: Binding<Int>, range: ClosedRange<Int>, width: CGFloat = 56) -> some View {
    HStack(spacing: 4) { TextField("", value: value, format: .number).textFieldStyle(.roundedBorder).frame(width: width); Stepper("", value: value, in: range).labelsHidden() }
}
@MainActor private func enumPicker<T: CaseIterable & Identifiable & Hashable & RawRepresentable>(_ sel: Binding<T>, width: CGFloat) -> some View where T.AllCases: RandomAccessCollection, T.RawValue == String {
    Picker("", selection: sel) { ForEach(T.allCases) { Text($0.rawValue).tag($0) } }.frame(width: width).fixedSize()
}
@MainActor private func editorHint(_ text: String) -> some View { Text(text).font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary).lineLimit(2) }
@MainActor private func infoText(_ text: String, color: Color = .secondary) -> some View { Text(text).font(.caption).foregroundStyle(color) }

// MARK: - Condition & Action Rows

private struct ConditionRow: View {
    @Binding var draft: ConditionDraft; let onRemove: () -> Void
    private static let groups: [(String, [ConditionField])] = [
        ("Name", [.name, .fullName, .ext]), ("Date", [.dateAdded, .dateCreated, .dateModified, .dateLastOpened, .currentTime]),
        ("File", [.kind, .size, .locked, .contents]), ("Metadata", [.tags, .colorLabel, .comment, .sourceURL]),
        ("Structure", [.subfolderDepth, .subItemCount, .anyFile]), ("Script", [.passesAppleScript, .passesJavaScript, .shellScript]),
    ]
    private static let textOps: [NameOp] = [.contains, .doesNotContain, .startsWith, .endsWith, .is_, .isNot, .matchesRegex]

    var body: some View {
        cardRow(onRemove: onRemove) {
            HStack(alignment: .top, spacing: 8) {
                Picker("", selection: $draft.field) { ForEach(Self.groups, id: \.0) { t, fs in Section(t) { ForEach(fs) { Text($0.rawValue).tag($0) } } } }
                    .frame(width: 175).fixedSize().onChange(of: draft.field) { _, _ in
                        draft.nameValue = ""; draft.extValue = ""; draft.scriptValue = ""; draft.nameListValue = ""; draft.dateValue = 7; draft.sizeValue = 1; draft.numericValue = 0
                    }
                operatorAndValue
            }
        }
    }

    @ViewBuilder private var operatorAndValue: some View {
        switch draft.field {
        case .name, .fullName:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    enumPicker($draft.nameOp, width: 160)
                    if ![.isBlank, .isNotBlank, .isAmong, .isNotAmong].contains(draft.nameOp) { TextField("value", text: $draft.nameValue).textFieldStyle(.roundedBorder) }
                }
                if draft.nameOp == .isAmong || draft.nameOp == .isNotAmong { scriptEditor(text: $draft.nameListValue, hint: "One value per line") }
            }
        case .ext:
            HStack(spacing: 6) {
                enumPicker($draft.extOp, width: 125)
                TextField(draft.extOp == .isOneOf || draft.extOp == .isNotOneOf ? "pdf, doc, txt" : "pdf", text: $draft.extValue).textFieldStyle(.roundedBorder)
            }
        case .dateAdded, .dateCreated, .dateModified, .dateLastOpened, .currentTime:
            HStack(spacing: 6) {
                enumPicker($draft.dateOp, width: 175)
                if draft.dateOp.usesRelativeTime { numberWithStepper(value: $draft.dateValue, range: 1...9999, width: 48); enumPicker($draft.dateUnit, width: 90) }
                if draft.dateOp.usesAbsoluteDate { DatePicker("", selection: $draft.absoluteDate, displayedComponents: .date).labelsHidden() }
                if draft.dateOp.usesTimeOfDay { DatePicker("", selection: $draft.timeOfDay, displayedComponents: .hourAndMinute).labelsHidden() }
            }
        case .size:
            HStack(spacing: 6) { enumPicker($draft.sizeCmp, width: 140); numberWithStepper(value: $draft.sizeValue, range: 0...999_999, width: 60); enumPicker($draft.sizeUnit, width: 72) }
        case .kind:
            HStack(spacing: 6) {
                Picker("", selection: $draft.kindIsNot) { Text("is").tag(false); Text("is not").tag(true) }.frame(width: 78).fixedSize()
                Picker("", selection: $draft.kindValue) { ForEach(KindOpt.allCases) { Text($0.label).tag($0) } }.frame(width: 130).fixedSize()
            }
        case .locked: labeledField("is") { Picker("", selection: $draft.lockedValue) { Text("locked").tag(true); Text("not locked").tag(false) }.frame(width: 110).fixedSize() }
        case .tags: labeledField("includes any of") { TextField("work, important", text: $draft.nameValue).textFieldStyle(.roundedBorder) }
        case .colorLabel:
            HStack(spacing: 8) { Picker("", selection: $draft.colorIsNot) { Text("is").tag(false); Text("is not").tag(true) }.frame(width: 78).fixedSize(); colorDotPicker(selection: $draft.condColorLabel) }
        case .comment, .contents, .sourceURL:
            HStack(spacing: 6) {
                Picker("", selection: $draft.nameOp) {
                    ForEach(Self.textOps) { Text($0.rawValue).tag($0) }; Divider(); Text("is blank").tag(NameOp.isBlank); Text("is not blank").tag(NameOp.isNotBlank)
                }.frame(width: 160).fixedSize()
                if draft.nameOp != .isBlank && draft.nameOp != .isNotBlank { TextField("value", text: $draft.nameValue).textFieldStyle(.roundedBorder) }
            }
        case .subfolderDepth, .subItemCount:
            HStack(spacing: 6) { enumPicker($draft.numericOp, width: 140); numberWithStepper(value: $draft.numericValue, range: 0...9999, width: 60) }
        case .anyFile: infoText("Matches any file or folder")
        case .passesAppleScript, .passesJavaScript, .shellScript:
            let lbl = draft.field == .passesAppleScript ? "AppleScript" : (draft.field == .passesJavaScript ? "JavaScript (JXA)" : "Shell script")
            scriptEditor(text: $draft.scriptValue, hint: "\(lbl) — exit 0 = condition met  •  $DOUMI_FILE, $DOUMI_NAME, $DOUMI_EXT")
        }
    }
}

private struct ActionRow: View {
    @Binding var draft: ActionDraft; let onRemove: () -> Void
    private static let varsHint = "{filename} {name} {ext} {year} {month} {month_name} {quarter} {day} {date} {domain} {kind} {parent}"
    private static let groups: [(String, [ActionDraftType])] = [
        ("File", [.move, .copy, .rename, .sortIntoSubfolder, .trash, .delete, .archive, .unarchive, .makeAlias]),
        ("Metadata", [.addTags, .removeTags, .setColorLabel, .addComment, .toggleExtension, .toggleLock]),
        ("Open / Reveal", [.openWith, .showInFinder]), ("Import", [.importMusic, .importPhotos, .importTV]),
        ("Notify / Log", [.notify, .log]), ("Scripts", [.runShellScript, .runAppleScript, .runJavaScript, .runAutomator, .runShortcut]), ("Flow", [.continueMatching, .ignore]),
    ]

    var body: some View {
        cardRow(onRemove: onRemove) {
            HStack(alignment: .top, spacing: 8) {
                Picker("", selection: $draft.type) { ForEach(Self.groups, id: \.0) { t, ts in Section(t) { ForEach(ts) { Text($0.rawValue).tag($0) } } } }.frame(width: 195).fixedSize()
                actionParams.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private var actionParams: some View {
        switch draft.type {
        case .move, .copy:
            VStack(alignment: .leading, spacing: 6) {
                labeledField("to:") { TextField("~/Documents/Archive/{year}/{quarter}/", text: $draft.destination).textFieldStyle(.roundedBorder); folderBrowseButton($draft.destination) }
                HStack(spacing: 10) { conflictPicker; Toggle("Create folders", isOn: $draft.createDirs).toggleStyle(.checkbox).font(.caption) }
                editorHint(Self.varsHint)
            }
        case .rename: VStack(alignment: .leading, spacing: 4) { labeledField("to:") { TextField("{date}-{name}.{ext}", text: $draft.renameTo).textFieldStyle(.roundedBorder) }; editorHint(Self.varsHint) }
        case .sortIntoSubfolder:
            VStack(alignment: .leading, spacing: 6) {
                labeledField("Base:") { TextField("~/Documents/", text: $draft.sortBase).textFieldStyle(.roundedBorder); folderBrowseButton($draft.sortBase) }
                HStack(spacing: 8) {
                    Text("Organize by:").font(.caption).foregroundStyle(.secondary); enumPicker($draft.sortMode, width: 145)
                    if draft.sortMode == .custom { TextField("{year}/{quarter}/{domain}", text: $draft.sortCustomPattern).textFieldStyle(.roundedBorder).frame(width: 165) }
                    else { Text(draft.sortMode.pattern(base: "")).font(.caption.monospaced()).foregroundStyle(.tertiary) }
                }
                conflictPicker; editorHint(Self.varsHint)
            }
        case .trash: infoText("Moves the item safely to the macOS Trash"); case .delete: infoText("File will be permanently deleted — cannot be undone", color: .red.opacity(0.8))
        case .archive, .unarchive:
            VStack(alignment: .leading, spacing: 5) {
                labeledField(draft.type == .archive ? "In:" : "Into:") {
                    TextField(draft.type == .archive ? "Same folder as file" : "Same folder as archive", text: $draft.destination).textFieldStyle(.roundedBorder); folderBrowseButton($draft.destination)
                }
                if draft.type == .archive { editorHint("Creates {name}.zip  •  Uses ditto --keepParent") }
            }
        case .makeAlias: labeledField("In:") { TextField("~/Desktop/", text: $draft.aliasDestination).textFieldStyle(.roundedBorder); folderBrowseButton($draft.aliasDestination) }
        case .addTags, .removeTags:
            VStack(alignment: .leading, spacing: 4) {
                labeledField("Tags:") { TextField("Finance, {year}, Important", text: $draft.tagsValue).textFieldStyle(.roundedBorder) }
                editorHint("Native Finder tags — supports template variables like {year}, {quarter}, {domain}")
            }
        case .setColorLabel: labeledField("Label:") { colorDotPicker(selection: $draft.colorLabel) }
        case .addComment: labeledField("Comment:") { TextField("Set Spotlight comment", text: $draft.commentText).textFieldStyle(.roundedBorder) }
        case .toggleExtension: infoText("Toggles the \"Hide Extension\" flag in Finder"); case .toggleLock: infoText("Toggles the file's locked (immutable) flag")
        case .openWith: labeledField("App:") { TextField("Leave blank for default app", text: $draft.openWithApp).textFieldStyle(.roundedBorder) }
        case .showInFinder: infoText("Reveals the file in a Finder window")
        case .importMusic, .importPhotos, .importTV: infoText("Imports the file into \(draft.type == .importMusic ? "Music" : (draft.type == .importPhotos ? "Photos" : "TV")) via AppleScript")
        case .notify:
            VStack(alignment: .leading, spacing: 6) {
                labeledField("Title:", width: 52) { TextField("Doumi", text: $draft.notifTitle).textFieldStyle(.roundedBorder) }
                labeledField("Message:", width: 52) { TextField("Processed {filename}", text: $draft.notifMessage).textFieldStyle(.roundedBorder) }
                editorHint(Self.varsHint)
            }
        case .log: VStack(alignment: .leading, spacing: 4) { labeledField("Message:") { TextField("{filename}", text: $draft.logMessage).textFieldStyle(.roundedBorder) }; editorHint(Self.varsHint) }
        case .runShellScript, .runAppleScript, .runJavaScript:
            let lang = draft.type == .runAppleScript ? "AppleScript" : (draft.type == .runJavaScript ? "JavaScript (JXA)" : "Shell")
            scriptEditor(text: $draft.command, hint: "\(lang)  •  $DOUMI_FILE  $DOUMI_NAME  $DOUMI_EXT")
        case .runAutomator:
            VStack(alignment: .leading, spacing: 4) {
                labeledField("Workflow:") {
                    TextField("/path/to/workflow.workflow", text: $draft.command).textFieldStyle(.roundedBorder)
                    Button {
                        let p = NSOpenPanel(); if let t = UTType(filenameExtension: "workflow") { p.allowedContentTypes = [t] }
                        p.prompt = "Select"; if p.runModal() == .OK, let u = p.url { draft.command = u.path }
                    } label: { Image(systemName: "folder") }.buttonStyle(.bordered).controlSize(.small)
                }
                editorHint("automator -i \"$DOUMI_FILE\" workflow.workflow")
            }
        case .runShortcut: labeledField("Shortcut:") { TextField("My Shortcut", text: $draft.shortcutName).textFieldStyle(.roundedBorder) }
        case .continueMatching: infoText("Rule processing continues to the next rule (overrides \"stop after match\")")
        case .ignore: infoText("File is acknowledged with no action taken. Stops further rules if \"stop after match\" is on.")
        }
    }

    private var conflictPicker: some View {
        labeledField("If exists:") {
            Picker("", selection: $draft.onConflict) { Text("Rename automatically").tag(ConflictStrategy.rename); Text("Skip file").tag(ConflictStrategy.skip); Text("Overwrite").tag(ConflictStrategy.overwrite) }.frame(width: 172).fixedSize()
        }
    }
}
