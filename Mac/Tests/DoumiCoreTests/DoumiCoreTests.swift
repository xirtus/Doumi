import Foundation
import CoreGraphics
import CoreText
import Testing
@testable import DoumiCore

private func makeTempDir(_ label: String = "doumi-test") throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(label)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

/// Writes a minimal valid 1-page PDF containing the given text using CoreGraphics.
private func writeMinimalPDF(to url: URL, text: String) throws {
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    ctx.beginPDFPage(nil)
    let attrStr = CFAttributedStringCreate(nil, text as CFString, nil)!
    let line = CTLineCreateWithAttributedString(attrStr)
    ctx.textPosition = CGPoint(x: 72, y: 700)
    CTLineDraw(line, ctx)
    ctx.endPDFPage()
    ctx.closePDF()
}

@Suite("DoumiCore Engine, Presets & Templates")
struct DoumiCoreTests {

    // MARK: - Self-move & conflict resolution

    @Test("Self-move skips cleanly without creating duplicate _1 files")
    func selfMoveGuard() throws {
        let dir = try makeTempDir("self-move")
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("report.pdf")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        var rule = RuleConfig()
        rule.name = "Move to same folder"
        var cond = Condition(type: .ext); cond.equals = "pdf"
        var act = Action(type: .move); act.to = dir.path + "/"
        rule.conditions = [cond]
        rule.actions = [act]

        var watcher = WatcherConfig(path: dir.path)
        watcher.rules = [rule]
        var cfg = DoumiConfig()
        cfg.watch = [watcher]

        let engine = Engine(config: cfg, dryRun: false)
        engine.scanDirectory(watcher: watcher)

        let items = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(items == ["report.pdf"])
    }

    @Test("Overwrite conflict strategy replaces existing destination file cleanly")
    func overwriteConflict() throws {
        let srcDir = try makeTempDir("overwrite-src")
        let dstDir = try makeTempDir("overwrite-dst")
        defer {
            try? FileManager.default.removeItem(at: srcDir)
            try? FileManager.default.removeItem(at: dstDir)
        }

        let srcFile = srcDir.appendingPathComponent("notes.txt")
        let dstFile = dstDir.appendingPathComponent("notes.txt")
        try "new content".write(to: srcFile, atomically: true, encoding: .utf8)
        try "old content".write(to: dstFile, atomically: true, encoding: .utf8)

        var rule = RuleConfig()
        rule.name = "Overwrite move"
        var cond = Condition(type: .ext); cond.equals = "txt"
        var act = Action(type: .move); act.to = dstDir.path + "/"; act.onConflict = .overwrite
        rule.conditions = [cond]
        rule.actions = [act]

        var watcher = WatcherConfig(path: srcDir.path)
        watcher.rules = [rule]
        var cfg = DoumiConfig()
        cfg.watch = [watcher]

        let engine = Engine(config: cfg, dryRun: false)
        engine.scanDirectory(watcher: watcher)

        #expect(!FileManager.default.fileExists(atPath: srcFile.path))
        #expect(try String(contentsOf: dstFile, encoding: .utf8) == "new content")
    }

    @Test("Rename conflict strategy appends _1 suffix without clobbering existing")
    func renameConflict() throws {
        let srcDir = try makeTempDir("rename-src")
        let dstDir = try makeTempDir("rename-dst")
        defer {
            try? FileManager.default.removeItem(at: srcDir)
            try? FileManager.default.removeItem(at: dstDir)
        }

        try "v2".write(to: srcDir.appendingPathComponent("doc.txt"), atomically: true, encoding: .utf8)
        try "v1".write(to: dstDir.appendingPathComponent("doc.txt"), atomically: true, encoding: .utf8)

        var rule = RuleConfig()
        var cond = Condition(type: .ext); cond.equals = "txt"
        var act = Action(type: .move); act.to = dstDir.path + "/"; act.onConflict = .rename
        rule.conditions = [cond]
        rule.actions = [act]

        var watcher = WatcherConfig(path: srcDir.path)
        watcher.rules = [rule]
        var cfg = DoumiConfig()
        cfg.watch = [watcher]

        Engine(config: cfg, dryRun: false).scanDirectory(watcher: watcher)

        let orig = dstDir.appendingPathComponent("doc.txt")
        let renamed = dstDir.appendingPathComponent("doc_1.txt")
        #expect(try String(contentsOf: orig, encoding: .utf8) == "v1")
        #expect(try String(contentsOf: renamed, encoding: .utf8) == "v2")
    }

    // MARK: - In-progress download guard

    @Test("In-progress download artifacts are ignored when ignoreInProgress is enabled")
    func inProgressGuard() throws {
        let dir = try makeTempDir("in-progress")
        defer { try? FileManager.default.removeItem(at: dir) }

        let cfg = DoumiConfig()
        let engine = Engine(config: cfg, dryRun: true)

        #expect(engine.shouldIgnoreFile(dir.appendingPathComponent("movie.mp4.crdownload")))
        #expect(engine.shouldIgnoreFile(dir.appendingPathComponent("archive.zip.download")))
        #expect(engine.shouldIgnoreFile(dir.appendingPathComponent("iso.part")))
        #expect(engine.shouldIgnoreFile(dir.appendingPathComponent("~$Budget.xlsx")))
        #expect(engine.shouldIgnoreFile(dir.appendingPathComponent("._hidden")))
        #expect(engine.shouldIgnoreFile(dir.appendingPathComponent(".localized")))
        #expect(!engine.shouldIgnoreFile(dir.appendingPathComponent(".DS_Store")))
        #expect(!engine.shouldIgnoreFile(dir.appendingPathComponent("final-report.pdf")))
    }

    // MARK: - Native tags, color labels, chained actions & undo

    @Test("Chained move + native add_tags + ExecutionEvent + undoMove round-trip")
    func chainedMoveTagsAndUndo() throws {
        let srcDir = try makeTempDir("chain-src")
        let dstDir = try makeTempDir("chain-dst")
        defer {
            try? FileManager.default.removeItem(at: srcDir)
            try? FileManager.default.removeItem(at: dstDir)
        }

        let srcFile = srcDir.appendingPathComponent("invoice-2026.txt")
        try "Amount due: $100".write(to: srcFile, atomically: true, encoding: .utf8)

        var rule = RuleConfig()
        rule.name = "File Invoices"
        var cond = Condition(type: .name); cond.contains = "invoice"
        var move = Action(type: .move); move.to = dstDir.path + "/"
        var tag = Action(type: .addTags); tag.tags = ["Finance", "2026"]
        var label = Action(type: .setColorLabel); label.colorLabel = 2 // Green
        rule.conditions = [cond]
        rule.actions = [move, tag, label]

        var watcher = WatcherConfig(path: srcDir.path)
        watcher.name = "Inbox"
        watcher.rules = [rule]
        var cfg = DoumiConfig()
        cfg.watch = [watcher]

        let lock = NSLock()
        nonisolated(unsafe) var events: [ExecutionEvent] = []
        let engine = Engine(config: cfg, dryRun: false) { ev in
            lock.withLock { events.append(ev) }
        }
        engine.scanDirectory(watcher: watcher)

        let movedFile = dstDir.appendingPathComponent("invoice-2026.txt")
        #expect(!FileManager.default.fileExists(atPath: srcFile.path))
        #expect(FileManager.default.fileExists(atPath: movedFile.path))

        // Verify native Finder tags & color label landed on the MOVED file
        let vals = try movedFile.resourceValues(forKeys: [.tagNamesKey, .labelNumberKey])
        let tags = vals.tagNames ?? []
        #expect(tags.contains("Finance"))
        #expect(tags.contains("2026"))
        #expect(vals.labelNumber == 2)

        // Verify structured ExecutionEvents + canUndo
        let captured = lock.withLock { events }
        #expect(captured.count == 3)
        let moveEvent = try #require(captured.first { $0.actionType == .move })
        #expect(moveEvent.canUndo)
        #expect(moveEvent.destinationURL?.standardizedFileURL == movedFile.standardizedFileURL)

        // Verify native tags condition matches ANY tag in one_of
        var tagRule = RuleConfig()
        var tagCond = Condition(type: .tags); tagCond.oneOf = ["Unrelated", "finance"]
        var remTag = Action(type: .removeTags); remTag.tags = ["2026"]
        tagRule.conditions = [tagCond]
        tagRule.actions = [remTag]

        var dstWatcher = WatcherConfig(path: dstDir.path)
        dstWatcher.rules = [tagRule]
        var cfg2 = DoumiConfig(); cfg2.watch = [dstWatcher]
        Engine(config: cfg2, dryRun: false).scanDirectory(watcher: dstWatcher)

        var freshMoved = movedFile
        freshMoved.removeAllCachedResourceValues()
        let updatedTags = (try freshMoved.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        #expect(updatedTags.contains("Finance"))
        #expect(!updatedTags.contains("2026"))

        // Undo the move and confirm file returns to original path
        try Engine.undoMove(from: movedFile, to: srcFile)
        #expect(FileManager.default.fileExists(atPath: srcFile.path))
        #expect(!FileManager.default.fileExists(atPath: movedFile.path))
    }

    // MARK: - Native PDF content matching

    @Test("Native PDFKit contents condition matches text inside a real PDF")
    func nativePDFContentsMatch() throws {
        let srcDir = try makeTempDir("pdf-src")
        let dstDir = try makeTempDir("pdf-dst")
        defer {
            try? FileManager.default.removeItem(at: srcDir)
            try? FileManager.default.removeItem(at: dstDir)
        }

        let taxPDF = srcDir.appendingPathComponent("scan_001.pdf")
        let otherPDF = srcDir.appendingPathComponent("manual.pdf")
        try writeMinimalPDF(to: taxPDF, text: "Department of the Treasury - Form 1040 U.S. Individual Income Tax Return")
        try writeMinimalPDF(to: otherPDF, text: "Coffee Maker User Manual")

        var rule = RuleConfig()
        rule.name = "Tax Forms"
        var c1 = Condition(type: .ext); c1.equals = "pdf"
        var c2 = Condition(type: .contents); c2.regex = "(?i)form\\s+1040|1099-nec|w-2"
        var move = Action(type: .move); move.to = dstDir.path + "/"
        rule.conditions = [c1, c2]
        rule.actions = [move]

        var watcher = WatcherConfig(path: srcDir.path)
        watcher.rules = [rule]
        var cfg = DoumiConfig(); cfg.watch = [watcher]

        Engine(config: cfg, dryRun: false).scanDirectory(watcher: watcher)

        #expect(FileManager.default.fileExists(atPath: dstDir.appendingPathComponent("scan_001.pdf").path))
        #expect(FileManager.default.fileExists(atPath: otherPDF.path))
    }

    // MARK: - Kind negation & continue_matching

    @Test("Kind negation and continue_matching action work properly")
    func kindNegationAndContinueMatching() throws {
        let dir = try makeTempDir("kind-continue")
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("draft.txt")
        let sub = dir.appendingPathComponent("Subfolder")
        try "hello".write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)

        // Rule 1: kind is NOT directory -> add tag Step1 + continue_matching (even with stop=true)
        var r1 = RuleConfig()
        r1.name = "Step 1"
        r1.stop = true
        var c1 = Condition(type: .kind); c1.not = "directory"
        var a1 = Action(type: .addTags); a1.tags = ["Step1"]
        let aCont = Action(type: .continueMatching)
        r1.conditions = [c1]
        r1.actions = [a1, aCont]

        // Rule 2: runs after Rule 1 -> add tag Step2
        var r2 = RuleConfig()
        r2.name = "Step 2"
        var c2 = Condition(type: .ext); c2.equals = "txt"
        var a2 = Action(type: .addTags); a2.tags = ["Step2"]
        r2.conditions = [c2]
        r2.actions = [a2]

        var watcher = WatcherConfig(path: dir.path)
        watcher.rules = [r1, r2]
        var cfg = DoumiConfig(); cfg.watch = [watcher]

        Engine(config: cfg, dryRun: false).scanDirectory(watcher: watcher)

        let fileTags = (try file.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        let subTags = (try sub.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
        #expect(fileTags.contains("Step1"))
        #expect(fileTags.contains("Step2"))
        #expect(subTags.isEmpty)
    }

    // MARK: - Template variables

    @Test("Template expansion supports all classic and new organizing tokens")
    func templateTokens() throws {
        let dir = try makeTempDir("tpl-parent")
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("Budget.PDF")
        try "data".write(to: file, atomically: true, encoding: .utf8)

        let ctx = TemplateContext(url: file)
        let expanded = expandTemplate("{parent}/{kind}/{ext_lower}/{ext_upper}/{quarter}/{month_short}/{month_name}/{domain}/{name}", context: ctx)
        #expect(expanded.contains(dir.lastPathComponent))
        #expect(expanded.contains("/Documents/pdf/PDF/Q"))
        #expect(expanded.contains("/unknown/Budget"))
    }

    // MARK: - Presets & Validation

    @Test("All 6 preset packs and 39 presets serialize, validate cleanly, and avoid rule shadowing")
    func presetPacksValidationAndOrdering() throws {
        #expect(PresetLibrary.allPacks.count == 6)
        #expect(PresetLibrary.allPresets.count >= 35)

        var cfg = DoumiConfig()
        var totalAdded = 0
        for pack in PresetLibrary.allPacks {
            totalAdded += PresetLibrary.applyPack(pack, to: &cfg)
        }
        #expect(totalAdded > 0)

        // Idempotency: re-applying all packs should add 0 duplicate rules
        for pack in PresetLibrary.allPacks {
            #expect(PresetLibrary.isPackInstalled(pack, in: cfg))
            let addedAgain = PresetLibrary.applyPack(pack, to: &cfg)
            #expect(addedAgain == 0)
        }

        // YAML round-trip via disk
        let yaml = try cfg.toYAML()
        let tmpDir = try makeTempDir("yaml-roundtrip")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let yamlURL = tmpDir.appendingPathComponent("config.yaml")
        try yaml.write(to: yamlURL, atomically: true, encoding: .utf8)
        let decoded = try DoumiConfig.load(from: yamlURL)
        #expect(decoded.watch.count == cfg.watch.count)

        // Validation must report 0 errors across all presets
        let errors = decoded.validate().filter { $0.severity == .error }
        #expect(errors.isEmpty, "Unexpected validation errors: \(errors.map(\.message))")

        // Verify rule ordering in ~/Downloads: specific Finance rule comes BEFORE broad Documents rule
        let downloads = try #require(decoded.watch.first { $0.path == "~/Downloads" })
        let names = downloads.rules.compactMap(\.name)
        let financeIdx = try #require(names.firstIndex { $0.localizedCaseInsensitiveContains("Receipt") || $0.localizedCaseInsensitiveContains("Invoice") || $0.localizedCaseInsensitiveContains("Financial") })
        let genericDocsIdx = try #require(names.firstIndex { $0.localizedCaseInsensitiveContains("Document") && !$0.localizedCaseInsensitiveContains("Financial") })
        #expect(financeIdx < genericDocsIdx, "Specific finance rule must run before generic document catch-all")
    }

    @Test("Config validation catches bad regex and missing move destination")
    func configValidationCatchesErrors() {
        var r = RuleConfig()
        r.name = "Broken Rule"
        var c = Condition(type: .name); c.regex = "[unclosed"
        let a = Action(type: .move) // missing `to`
        r.conditions = [c]
        r.actions = [a]

        var w = WatcherConfig(path: "/nonexistent/path/for/doumi/test")
        w.rules = [r]
        var cfg = DoumiConfig()
        cfg.watch = [w]

        let issues = cfg.validate()
        let errors = issues.filter { $0.severity == .error }
        let warnings = issues.filter { $0.severity == .warning }
        #expect(errors.count >= 2)
        #expect(warnings.count >= 1)
    }

    // MARK: - v0.3.0 QuickRuleParser & Drop-Zone Rule Preview

    @Test("QuickRuleParser parses natural-language rules into valid RuleConfigs")
    func quickRuleParserSamples() throws {
        let p1 = try #require(QuickRuleParser.parse("move pdfs containing invoice to Documents/Finance/Receipts/{year}/ tag Finance"))
        #expect(p1.rule.conditions.contains { $0.type == .ext && $0.equals == "pdf" })
        #expect(p1.rule.conditions.contains { $0.type == .name && $0.contains == "invoice" })
        #expect(p1.rule.actions.contains { $0.type == .move && ($0.to?.hasPrefix("~/Documents/Finance/Receipts/") ?? false) })
        #expect(p1.rule.actions.contains { $0.type == .addTags && $0.tags == ["Finance"] })

        let p2 = try #require(QuickRuleParser.parse("trash dmgs older than 14 days"))
        #expect(p2.rule.conditions.contains { $0.type == .ext && ($0.oneOf?.contains("dmg") ?? ($0.equals == "dmg")) })
        #expect(p2.rule.conditions.contains { $0.type == .age && $0.olderThan == "14d" })
        #expect(p2.rule.actions.contains { $0.type == .trash })

        let p3 = try #require(QuickRuleParser.parse("move files from github.com to Developer/Downloads/ tag GitHub"))
        #expect(p3.rule.conditions.contains { $0.type == .sourceURL && $0.contains == "github.com" })
        #expect(p3.rule.actions.contains { $0.type == .move && ($0.to?.hasPrefix("~/Developer/Downloads") ?? false) })

        let p4 = try #require(QuickRuleParser.parse("copy images larger than 5mb to ~/Pictures/HighRes/"))
        #expect(p4.rule.conditions.contains { $0.type == .size && $0.gt == "5mb" })
        #expect(p4.rule.actions.contains { $0.type == .fileCopy })

        #expect(QuickRuleParser.parse("   ") == nil)
    }

    @Test("Engine.previewFile and runSingleFile power non-destructive Drop Zone testing")
    func dropZonePreviewAndRunSingleFile() throws {
        let srcDir = try makeTempDir("drop-src")
        let dstDir = try makeTempDir("drop-dst")
        defer {
            try? FileManager.default.removeItem(at: srcDir)
            try? FileManager.default.removeItem(at: dstDir)
        }

        let file = srcDir.appendingPathComponent("acme-invoice.pdf")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        let parsed = try #require(QuickRuleParser.parse("move pdfs containing invoice to \(dstDir.path)/"))
        var watcher = WatcherConfig(path: srcDir.path)
        watcher.name = "Drop Test"
        watcher.rules = [parsed.rule]
        var cfg = DoumiConfig(); cfg.watch = [watcher]

        let dryEngine = Engine(config: cfg, dryRun: true)
        let preview = try #require(dryEngine.previewFileAcrossWatchers(url: file))
        #expect(preview.watcherName == "Drop Test")
        #expect(preview.predictedDestination?.deletingLastPathComponent().standardizedFileURL == dstDir.standardizedFileURL)
        // Preview must NOT touch the file on disk
        #expect(FileManager.default.fileExists(atPath: file.path))

        // Running single file for real moves it
        let liveEngine = Engine(config: cfg, dryRun: false)
        let matched = liveEngine.runSingleFile(url: file, watcher: watcher)
        #expect(matched)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(FileManager.default.fileExists(atPath: dstDir.appendingPathComponent("acme-invoice.pdf").path))
    }
}
