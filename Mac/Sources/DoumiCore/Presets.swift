internal import Foundation

// MARK: - Preset Models

public enum PresetCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    public var id: String { rawValue }
    case essentials = "Essentials", finance = "Documents & Finance", media = "Media & Creative"
    case developer = "Developer", work = "Work & Web", cleanup = "Downloads & Cleanup", renaming = "Smart Renaming"
}

public struct RulePreset: Identifiable, Sendable {
    public let id: String; public let category: PresetCategory; public let name: String; public let description: String
    public let suggestedPath: String; public let destinationPreview: String; public let rule: RuleConfig; public let priority: Int
    public init(id: String, category: PresetCategory, name: String, description: String,
                suggestedPath: String, destinationPreview: String, rule: RuleConfig, priority: Int = 50) {
        self.id = id; self.category = category; self.name = name; self.description = description
        self.suggestedPath = suggestedPath; self.destinationPreview = destinationPreview
        self.rule = rule; self.priority = priority
    }
}

public struct PresetPack: Identifiable, Sendable {
    public let id: String; public let name: String; public let tagline: String; public let description: String
    public let icon: String; public let accentColorName: String; public let recommended: Bool
    public let folderTreePreview: [String]; public let presetIDs: [String]
    public var presets: [RulePreset] { presetIDs.compactMap { PresetLibrary.preset(id: $0) } }
    public init(id: String, name: String, tagline: String, description: String, icon: String,
                accentColorName: String, recommended: Bool = false, folderTreePreview: [String], presetIDs: [String]) {
        self.id = id; self.name = name; self.tagline = tagline; self.description = description; self.icon = icon
        self.accentColorName = accentColorName; self.recommended = recommended
        self.folderTreePreview = folderTreePreview; self.presetIDs = presetIDs
    }
}

// MARK: - Internal Fluent Rule DSL

private extension Condition {
    static func ext(_ values: String...) -> Condition {
        var c = Condition(type: .ext); if values.count == 1 { c.equals = values[0] } else { c.oneOf = values }; return c
    }
    static func extNot(_ v: String) -> Condition { var c = Condition(type: .ext); c.not = v; return c }
    static func kind(_ v: String) -> Condition { var c = Condition(type: .kind); c.equals = v; return c }
    static func name(startsWith: String? = nil, regex: String? = nil, notGlob: String? = nil) -> Condition {
        var c = Condition(type: .name); c.startsWith = startsWith; c.regex = regex; c.notGlob = notGlob; return c
    }
    static func contents(regex: String) -> Condition { var c = Condition(type: .contents); c.regex = regex; return c }
    static func sourceURL(contains: String? = nil, regex: String? = nil, isBlank: Bool? = nil) -> Condition {
        var c = Condition(type: .sourceURL); c.contains = contains; c.regex = regex; c.isBlank = isBlank; return c
    }
    static func size(gt: String? = nil, lte: String? = nil) -> Condition { var c = Condition(type: .size); c.gt = gt; c.lte = lte; return c }
    static func age(olderThan: String, basis: AgeBasis? = nil) -> Condition { var c = Condition(type: .age); c.olderThan = olderThan; c.basis = basis; return c }
    static func subItemCount(_ n: Int) -> Condition { var c = Condition(type: .subItemCount); c.fileCount = n; return c }
    static func script(_ cmd: String) -> Condition { var c = Condition(type: .script); c.run = cmd; return c }
}

private extension Action {
    static func move(_ to: String, onConflict: ConflictStrategy = .rename) -> Action {
        var a = Action(type: .move); a.to = to; a.createDirs = true; a.onConflict = onConflict; return a
    }
    static func rename(_ to: String, onConflict: ConflictStrategy = .rename) -> Action {
        var a = Action(type: .rename); a.to = to; a.onConflict = onConflict; return a
    }
    static func tag(_ tags: String...) -> Action { var a = Action(type: .addTags); a.tags = tags; return a }
    static var trash: Action { Action(type: .trash) }
    static func notify(_ title: String, _ message: String) -> Action { var a = Action(type: .notify); a.title = title; a.message = message; return a }
    static func log(_ message: String) -> Action { var a = Action(type: .log); a.message = message; return a }
}

private func rule(_ name: String, match: MatchMode = .all, stop: Bool = true, when: [Condition], then: [Action]) -> RuleConfig {
    var r = RuleConfig(); r.name = name; r.match = match; r.conditions = when; r.actions = then; r.stop = stop; return r
}

private func p(
    _ id: String, _ cat: PresetCategory, _ name: String, _ desc: String,
    from path: String = "~/Downloads", preview: String? = nil, priority: Int = 50,
    stop: Bool = true, when: [Condition], then: [Action]
) -> RulePreset {
    let resolvedPreview = preview ?? then.first(where: { $0.to != nil })?.to ?? ""
    return RulePreset(id: id, category: cat, name: name, description: desc, suggestedPath: path,
                      destinationPreview: resolvedPreview, rule: rule(name, stop: stop, when: when, then: then), priority: priority)
}

// MARK: - Preset Library

public enum PresetLibrary {
    public static let allPresets: [RulePreset] = [
        // ── Essentials (8) ──
        p("desktop-screenshots", .essentials, "Desktop Screenshots",
          "Move macOS screenshots off the Desktop into monthly folders under Pictures.", from: "~/Desktop", priority: 20,
          when: [.kind("screenshot"), .ext("png", "jpg", "jpeg", "heic")], then: [.move("~/Pictures/Screenshots/{year}/{year}-{month}/")]),
        p("desktop-recordings", .essentials, "Desktop Screen Recordings",
          "Move QuickTime and macOS screen recordings from Desktop into Movies.", from: "~/Desktop", priority: 20,
          when: [.name(startsWith: "Screen Recording"), .ext("mov", "mp4")], then: [.move("~/Movies/Screen-Recordings/{year}/{year}-{month}/")]),
        p("downloads-installers", .essentials, "Installers & Disk Images",
          "Group DMG, PKG, MPKG, and ISO installers into ~/Downloads/Installers.",
          when: [.ext("dmg", "pkg", "mpkg", "iso")], then: [.move("~/Downloads/Installers/")]),
        p("downloads-archives", .essentials, "Compressed Archives",
          "Sort ZIP, TAR, GZ, 7Z, RAR, and ZST archives into monthly archive folders.",
          when: [.ext("zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst")], then: [.move("~/Downloads/Archives/{year}-{month}/")]),
        p("downloads-documents", .essentials, "Documents & PDFs",
          "File downloaded PDFs, Word, Pages, RTF, Markdown, and text documents by date.", priority: 55,
          when: [.ext("pdf", "doc", "docx", "pages", "rtf", "odt", "txt", "md")], then: [.move("~/Documents/Sorted/{year}/{month}/")]),
        p("downloads-images", .essentials, "Photos & Images",
          "Move downloaded photos and web images into Pictures organized by year and month.", priority: 55,
          when: [.ext("jpg", "jpeg", "png", "heic", "webp", "gif", "avif", "tiff")], then: [.move("~/Pictures/Downloads/{year}/{month}/")]),
        p("downloads-videos", .essentials, "Videos & Clips",
          "Move downloaded video clips into ~/Movies/Downloads organized by year.", priority: 55,
          when: [.ext("mp4", "mov", "mkv", "webm", "avi", "m4v")], then: [.move("~/Movies/Downloads/{year}/")]),
        p("downloads-audio", .essentials, "Audio & Music",
          "Move MP3, WAV, FLAC, M4A, AAC, OGG, and AIFF audio files to Music.", priority: 55,
          when: [.ext("mp3", "wav", "flac", "m4a", "aac", "ogg", "aiff")], then: [.move("~/Music/Downloads/")]),

        // ── Documents & Finance (7) ──
        p("finance-receipts", .finance, "Invoices & Receipts",
          "Detect invoices, receipts, payments, and statements by filename and tag Finance.", priority: 22,
          when: [.name(regex: "(?i)(invoice|receipt|payment|statement|billing)"), .kind("file")],
          then: [.move("~/Documents/Finance/Receipts/{year}/"), .tag("Finance")]),
        p("finance-tax-forms", .finance, "Tax Forms (PDF Text Scan)",
          "Scan PDF text natively for 1040, 1099, and W-2 forms and file under Taxes.", priority: 20,
          when: [.ext("pdf"), .contents(regex: "(?i)(form\\s+1040|1099-(misc|nec|int|div)|w-2|wage and tax)")],
          then: [.move("~/Documents/Finance/Taxes/{year}/"), .tag("Taxes")]),
        p("legal-contracts", .finance, "Contracts, NDAs & Agreements",
          "File contracts, NDAs, leases, deeds, and policies into Legal and tag them.", priority: 23,
          when: [.ext("pdf", "docx", "doc"), .name(regex: "(?i)(contract|agreement|nda|lease|deed|policy)")],
          then: [.move("~/Documents/Legal/{year}/"), .tag("Legal")]),
        p("career-docs", .finance, "Resumes, CVs & Offer Letters",
          "Route resumes, CVs, cover letters, and offer letters into ~/Documents/Career.", priority: 24,
          when: [.ext("pdf", "docx", "pages"), .name(regex: "(?i)(resume|cv|curriculum|cover[-_ ]?letter|offer[-_ ]?letter)")],
          then: [.move("~/Documents/Career/"), .tag("Career")]),
        p("ebooks-papers", .finance, "Ebooks & Reading Library",
          "Move EPUB, MOBI, AZW3, DJVU, CBZ, and CBR books into your reading library.", priority: 35,
          when: [.ext("epub", "mobi", "azw3", "djvu", "cbz", "cbr")], then: [.move("~/Documents/Library/Books/")]),
        p("spreadsheets-data", .finance, "Spreadsheets & Datasets",
          "Organize CSV, TSV, Excel, Numbers, Parquet, and SQLite files into Data folders.", priority: 35,
          when: [.ext("csv", "tsv", "xlsx", "xls", "numbers", "parquet", "sqlite", "db")], then: [.move("~/Documents/Data/{year}/")]),
        p("presentations", .finance, "Slide Decks & Presentations",
          "Move PowerPoint, Keynote, and OpenDocument slide decks into Presentations.", priority: 35,
          when: [.ext("pptx", "ppt", "key", "odp")], then: [.move("~/Documents/Presentations/{year}/")]),

        // ── Media & Creative (6) ──
        p("camera-raw", .media, "Camera RAW Photos",
          "Sort DSLR and mirrorless RAW captures (CR2/CR3/NEF/ARW/DNG/RAF) by date.", priority: 35,
          when: [.ext("raw", "cr2", "cr3", "nef", "arw", "dng", "orf", "raf", "rw2")], then: [.move("~/Pictures/RAW/{year}/{month}/")]),
        p("design-assets", .media, "Design & Vector Assets",
          "Collect Figma, Sketch, Photoshop, Illustrator, Affinity, and SVG design files.", priority: 35,
          when: [.ext("fig", "sketch", "psd", "psb", "ai", "eps", "svg", "xd", "afdesign", "afphoto")], then: [.move("~/Documents/Design/Assets/")]),
        p("fonts-organizer", .media, "Font Files",
          "Gather TTF, OTF, WOFF, and WOFF2 typefaces into ~/Documents/Design/Fonts.", priority: 35,
          when: [.ext("ttf", "otf", "woff", "woff2")], then: [.move("~/Documents/Design/Fonts/")]),
        p("3d-cad-models", .media, "3D Print & CAD Models",
          "File STL, OBJ, FBX, Blender, glTF, STEP, and 3MF meshes into 3D-Models.", priority: 35,
          when: [.ext("stl", "obj", "fbx", "blend", "gltf", "glb", "step", "stp", "3mf")], then: [.move("~/Documents/3D-Models/")]),
        p("downloads-screenshots", .media, "Downloads Screenshots",
          "Catch screenshots saved to ~/Downloads and consolidate them in Pictures.", priority: 20,
          when: [.kind("screenshot")], then: [.move("~/Pictures/Screenshots/{year}/{year}-{month}/")]),
        p("high-res-photos", .media, "High-Resolution Stock Photos",
          "Separate large high-res photos (> 4 MB) into Stock-Photos and tag High-Res.", priority: 29,
          when: [.ext("jpg", "jpeg", "png", "heic"), .size(gt: "4mb")], then: [.move("~/Pictures/Stock-Photos/{year}/"), .tag("High-Res")]),

        // ── Developer (7) ──
        p("github-downloads", .developer, "GitHub Downloads",
          "Detect files downloaded from github.com via Spotlight metadata and tag GitHub.", priority: 25,
          when: [.sourceURL(contains: "github.com")], then: [.move("~/Developer/Downloads/"), .tag("GitHub")]),
        p("code-snippets", .developer, "Stray Code & Config Scripts",
          "Move downloaded source code, shell scripts, JSON, YAML, and TOML files to Snippets.", priority: 38,
          when: [.ext("swift", "py", "rs", "ts", "js", "go", "sh", "sql", "json", "yaml", "yml", "toml")], then: [.move("~/Developer/Snippets/")]),
        p("patches-diffs", .developer, "Patch & Diff Files",
          "Collect .patch and .diff files into ~/Developer/Patches.", priority: 35,
          when: [.ext("patch", "diff")], then: [.move("~/Developer/Patches/")]),
        p("crash-logs", .developer, "Logs & Crash Reports",
          "File .log, .crash, .ips, and .stacktrace diagnostics into monthly log folders.", priority: 35,
          when: [.ext("log", "crash", "ips", "stacktrace")], then: [.move("~/Developer/Logs/{year}-{month}/")]),
        p("certs-keys", .developer, "Certificates & Provisioning",
          "Move PEM, CRT, P12, public keys, and provisioning profiles to Security/Keys.", priority: 35,
          when: [.ext("pem", "crt", "cer", "p12", "pub", "mobileprovision")], then: [.move("~/Documents/Security/Keys/"), .tag("Security")]),
        p("vm-disk-images", .developer, "VM & OS Disk Images",
          "Move virtual machine images (OVA, OVF, VMDK, QCOW2, IMG) to ~/Developer/Images.", priority: 35,
          when: [.ext("ova", "ovf", "vmdk", "qcow2", "img")], then: [.move("~/Developer/Images/")]),
        p("git-dirty-repos", .developer, "Tag Dirty Git Repositories",
          "Apply a native 'Dirty' Finder tag to ~/Developer repos with uncommitted changes.", from: "~/Developer", preview: "Finder Tag: Dirty",
          when: [.kind("directory"), .script("test -d \"$DOUMI_FILE/.git\" && [ -n \"$(git -C \"$DOUMI_FILE\" status --porcelain 2>/dev/null)\" ]")],
          then: [.tag("Dirty")]),

        // ── Work & Web (4) ──
        p("chat-downloads", .work, "Slack / Discord / Teams Downloads",
          "Route files downloaded from team chat apps into Work/Chat-Files and tag Work.", priority: 26,
          when: [.sourceURL(regex: "(?i)(slack|discord|teams\\.microsoft)")], then: [.move("~/Documents/Work/Chat-Files/{year}-{month}/"), .tag("Work")]),
        p("mail-attachments", .work, "Webmail Downloads",
          "Route attachments saved from Gmail, Outlook, iCloud Mail, and Fastmail to Inbox.", priority: 27,
          when: [.sourceURL(regex: "(?i)(mail\\.google|outlook|mail\\.icloud|fastmail)")], then: [.move("~/Documents/Inbox/Mail-Attachments/{year}/")]),
        p("workspace-exports", .work, "Notion / Figma / Linear / Google Exports",
          "Organize exports downloaded from Notion, Figma, Linear, Google Docs, and Drive.", priority: 28,
          when: [.sourceURL(regex: "(?i)(notion|figma|linear|docs\\.google|drive\\.google)")], then: [.move("~/Documents/Work/Exports/{year}-{month}/")]),
        p("sort-by-source-domain", .work, "Organize Web Downloads by Site",
          "Sort any remaining web download into a folder named after its source domain.", priority: 70,
          when: [.kind("file"), .sourceURL(isBlank: false)], then: [.move("~/Downloads/By-Site/{domain}/")]),

        // ── Downloads & Cleanup (5) ──
        p("trash-stale-installers", .cleanup, "Trash Stale Installers (14d)",
          "Move installers in ~/Downloads/Installers older than 14 days to Trash and notify.", from: "~/Downloads/Installers", preview: "Trash (after 14 days)",
          when: [.ext("dmg", "pkg", "mpkg", "iso"), .age(olderThan: "14d", basis: .added)],
          then: [.trash, .notify("Doumi Cleanup", "Trashed stale installer: {filename}")]),
        p("desktop-auto-sweep", .cleanup, "Desktop 3-Day Auto-Sweep",
          "Sweep stray Desktop files older than 3 days into ~/Documents/Inbox/From-Desktop.", from: "~/Desktop", priority: 85,
          when: [.kind("file"), .age(olderThan: "3d")], then: [.move("~/Documents/Inbox/From-Desktop/{year}-{month}/")]),
        p("trash-zero-byte", .cleanup, "Trash Empty 0-Byte Files",
          "Clean up abandoned 0-byte files in ~/Downloads older than 1 day.", preview: "Trash (0-byte files > 1d)", priority: 15,
          when: [.kind("file"), .size(lte: "0b"), .age(olderThan: "1d")], then: [.trash]),
        p("remove-empty-folders", .cleanup, "Remove Empty Subfolders",
          "Move empty subfolders in ~/Downloads older than 1 day to Trash.", preview: "Trash (empty folders > 1d)", priority: 15,
          when: [.kind("directory"), .subItemCount(0), .age(olderThan: "1d")], then: [.trash]),
        p("alert-large-downloads", .cleanup, "Alert on Large Downloads (> 2 GB)",
          "Send a macOS notification and log entry for downloads over 2 GB without stopping sorting.", preview: "Notify + Log (continues matching)", priority: 10, stop: false,
          when: [.kind("file"), .size(gt: "2gb")],
          then: [.notify("Large Download", "{filename} is larger than 2 GB"), .log("Large download detected: {filename} ({size} bytes)")]),

        // ── Smart Renaming (2) ──
        p("datestamp-generic", .renaming, "Date-Stamp Generic Filenames",
          "Prefix Untitled, document(), download, and image() files with YYYY-MM-DD before sorting.", priority: 12, stop: false,
          when: [.kind("file"), .name(regex: "(?i)^(untitled|document\\s*\\(|download|image\\s*\\()"), .extNot("")],
          then: [.rename("{date}_{name}.{ext}")]),
        p("clean-screenshot-names", .renaming, "ISO Date-Stamp Screenshots",
          "Rename Desktop screenshots to clean ISO timestamps before moving them.", from: "~/Desktop", priority: 12, stop: false,
          when: [.kind("screenshot"), .name(notGlob: "screenshot-????-??-??_??-??.*"), .extNot("")],
          then: [.rename("screenshot-{created_date}_{hour}-{minute}.{ext}")]),
    ]

    public static let allPacks: [PresetPack] = [
        PresetPack(id: "essentials", name: "Clean Mac Essentials",
            tagline: "Zero-clutter Desktop & Downloads with a shallow, predictable macOS folder tree.",
            description: "Keeps your Desktop clear of screenshots and screen recordings while sorting Downloads by file type into Pictures, Movies, Music, Documents, Installers, and Archives — plus automatic 14-day stale installer cleanup.",
            icon: "sparkles", accentColorName: "indigo", recommended: true,
            folderTreePreview: ["~/Pictures/Screenshots/{year}/{year}-{month}/", "~/Pictures/Downloads/{year}/{month}/",
                "~/Movies/Screen-Recordings/{year}/{year}-{month}/", "~/Movies/Downloads/{year}/", "~/Music/Downloads/",
                "~/Documents/Sorted/{year}/{month}/", "~/Downloads/Installers/  (auto-trash after 14d)", "~/Downloads/Archives/{year}-{month}/"],
            presetIDs: ["desktop-screenshots", "desktop-recordings", "downloads-installers", "downloads-archives",
                        "downloads-documents", "downloads-images", "downloads-videos", "downloads-audio", "trash-stale-installers"]),
        PresetPack(id: "finance", name: "Finance & Paperless Office",
            tagline: "Auto-file tax forms, receipts, contracts, career docs & spreadsheets with Finder tags.",
            description: "Uses native PDF text extraction to identify 1040/1099/W-2 tax forms, routes invoices, legal contracts, resumes, and spreadsheets into clean yearly folders, and applies native macOS Finder tags.",
            icon: "doc.text.fill", accentColorName: "green",
            folderTreePreview: ["~/Documents/Finance/Taxes/{year}/     [Taxes]", "~/Documents/Finance/Receipts/{year}/  [Finance]",
                "~/Documents/Legal/{year}/             [Legal]", "~/Documents/Career/                   [Career]",
                "~/Documents/Data/{year}/", "~/Documents/Inbox/Mail-Attachments/{year}/"],
            presetIDs: ["finance-tax-forms", "finance-receipts", "legal-contracts", "career-docs", "spreadsheets-data", "mail-attachments"]),
        PresetPack(id: "developer", name: "Developer Workspace",
            tagline: "Route GitHub downloads, code, patches, crash logs, keys & flag dirty git repos.",
            description: "Built for engineers: routes github.com downloads using Spotlight origin URLs, organizes scripts, diffs, crash logs, certificates, and VM disk images, and tags dirty repositories in ~/Developer.",
            icon: "chevron.left.forwardslash.chevron.right", accentColorName: "orange",
            folderTreePreview: ["~/Developer/Downloads/           [GitHub]", "~/Developer/Snippets/", "~/Developer/Patches/",
                "~/Developer/Logs/{year}-{month}/", "~/Developer/Images/", "~/Documents/Security/Keys/       [Security]",
                "~/Developer/*                    [Dirty tag on uncommitted repos]"],
            presetIDs: ["github-downloads", "code-snippets", "patches-diffs", "crash-logs", "certs-keys", "vm-disk-images", "git-dirty-repos"]),
        PresetPack(id: "creator", name: "Creator & Media Studio",
            tagline: "Organize screenshots, recordings, RAW photos, design assets, fonts & 3D models.",
            description: "Keeps creative assets organized by format and date: consolidates Desktop and Downloads screenshots, sorts RAW camera files, Figma/Photoshop/Illustrator projects, fonts, 3D models, and high-res stock photos.",
            icon: "photo.stack.fill", accentColorName: "purple",
            folderTreePreview: ["~/Pictures/Screenshots/{year}/{year}-{month}/", "~/Pictures/RAW/{year}/{month}/",
                "~/Pictures/Stock-Photos/{year}/  [High-Res]", "~/Movies/Screen-Recordings/{year}/{year}-{month}/",
                "~/Documents/Design/Assets/", "~/Documents/Design/Fonts/", "~/Documents/3D-Models/"],
            presetIDs: ["desktop-screenshots", "downloads-screenshots", "desktop-recordings", "camera-raw",
                        "design-assets", "fonts-organizer", "3d-cad-models", "high-res-photos"]),
        PresetPack(id: "hygiene", name: "Zero-Clutter Hygiene",
            tagline: "Auto-sweep old Desktop items, trash stale installers & empty clutter, alert on huge files.",
            description: "Maintains a spotless Mac automatically: sweeps stray Desktop files after 3 days, trashes stale installers after 14 days, removes 0-byte files and empty folders, date-stamps generic downloads, and alerts on 2 GB+ files.",
            icon: "wand.and.stars", accentColorName: "red",
            folderTreePreview: ["~/Documents/Inbox/From-Desktop/{year}-{month}/  (Desktop files > 3d)",
                "~/Downloads/Installers/  → Trash after 14d",
                "~/Downloads/             → Trash 0-byte files & empty folders (> 1d)",
                "~/Downloads/             → Date-stamp generic names + alert > 2 GB"],
            presetIDs: ["alert-large-downloads", "datestamp-generic", "trash-zero-byte", "remove-empty-folders",
                        "trash-stale-installers", "desktop-auto-sweep"]),
        PresetPack(id: "work", name: "Work & Collaboration Hub",
            tagline: "Route Slack, Discord, Teams, webmail, Notion, Figma & Linear downloads automatically.",
            description: "Uses macOS download source URL metadata to file team chat downloads, webmail attachments, and Notion/Figma/Linear/Google workspace exports alongside slide decks and spreadsheets.",
            icon: "briefcase.fill", accentColorName: "blue",
            folderTreePreview: ["~/Documents/Work/Chat-Files/{year}-{month}/  [Work]", "~/Documents/Work/Exports/{year}-{month}/",
                "~/Documents/Inbox/Mail-Attachments/{year}/", "~/Documents/Presentations/{year}/", "~/Documents/Data/{year}/"],
            presetIDs: ["chat-downloads", "mail-attachments", "workspace-exports", "presentations", "spreadsheets-data"]),
    ]

    private static let presetsByID = Dictionary(uniqueKeysWithValues: allPresets.map { ($0.id, $0) })
    private static let packsByID = Dictionary(uniqueKeysWithValues: allPacks.map { ($0.id, $0) })
    private static let priorityByName = Dictionary(uniqueKeysWithValues: allPresets.map { (($0.rule.name ?? $0.name).lowercased(), $0.priority) })

    public static func preset(id: String) -> RulePreset? { presetsByID[id] }
    public static func pack(id: String) -> PresetPack? { packsByID[id] }
    public static func presets(in category: PresetCategory) -> [RulePreset] { allPresets.filter { $0.category == category } }

    @discardableResult
    public static func applyPreset(_ preset: RulePreset, to config: inout DoumiConfig, folderPath: String? = nil) -> Bool {
        let targetPath = folderPath ?? preset.suggestedPath
        let normalized = normalizePath(targetPath), ruleName = preset.rule.name ?? preset.name
        let idx = config.watch.firstIndex { normalizePath($0.path) == normalized } ?? {
            var w = WatcherConfig(path: targetPath); w.name = defaultWatcherName(for: targetPath)
            config.watch.append(w); return config.watch.count - 1
        }()
        if config.watch[idx].rules.contains(where: { $0.name?.caseInsensitiveCompare(ruleName) == .orderedSame }) { return false }
        var fresh = preset.rule; fresh.id = UUID(); fresh.name = ruleName
        let insertAt = config.watch[idx].rules.firstIndex {
            (priorityByName[$0.name?.lowercased() ?? ""] ?? 50) > preset.priority
        } ?? config.watch[idx].rules.count
        config.watch[idx].rules.insert(fresh, at: insertAt)
        return true
    }

    @discardableResult
    public static func applyPack(_ pack: PresetPack, to config: inout DoumiConfig) -> Int {
        pack.presets.reduce(0) { $0 + (applyPreset($1, to: &config) ? 1 : 0) }
    }

    public static func isPresetInstalled(_ preset: RulePreset, in config: DoumiConfig) -> Bool {
        let ruleName = preset.rule.name ?? preset.name
        return config.watch.contains { $0.rules.contains { $0.name?.caseInsensitiveCompare(ruleName) == .orderedSame } }
    }

    public static func isPackInstalled(_ pack: PresetPack, in config: DoumiConfig) -> Bool {
        !pack.presets.isEmpty && pack.presets.allSatisfy { isPresetInstalled($0, in: config) }
    }

    public static func starterConfig() -> DoumiConfig {
        var cfg = DoumiConfig()
        if let essentials = pack(id: "essentials") { applyPack(essentials, to: &cfg) }
        return cfg
    }

    private static func normalizePath(_ path: String) -> String {
        URL(filePath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
    }

    private static func defaultWatcherName(for path: String) -> String {
        let trimmed = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
        if trimmed == "~/Downloads/Installers" { return "Downloads Installers" }
        let last = URL(filePath: (trimmed as NSString).expandingTildeInPath).lastPathComponent
        return last.isEmpty ? trimmed : last
    }
}
