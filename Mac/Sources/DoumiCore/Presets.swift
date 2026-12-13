internal import Foundation

// MARK: - Preset Category

public enum PresetCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    public var id: String { rawValue }
    case essentials = "Essentials"
    case finance    = "Documents & Finance"
    case media      = "Media & Creative"
    case developer  = "Developer"
    case work       = "Work & Web"
    case cleanup    = "Downloads & Cleanup"
    case renaming   = "Smart Renaming"
}

// MARK: - Rule Preset

public struct RulePreset: Identifiable, Sendable {
    public let id: String
    public let category: PresetCategory
    public let name: String
    public let description: String
    public let suggestedPath: String
    public let destinationPreview: String
    public let rule: RuleConfig
    /// Lower priority values are inserted earlier within a watcher so specific
    /// rules (renames, content/source-URL/finance rules) run before broad catch-alls.
    public let priority: Int

    public init(
        id: String,
        category: PresetCategory,
        name: String,
        description: String,
        suggestedPath: String,
        destinationPreview: String,
        rule: RuleConfig,
        priority: Int = 50
    ) {
        self.id = id
        self.category = category
        self.name = name
        self.description = description
        self.suggestedPath = suggestedPath
        self.destinationPreview = destinationPreview
        self.rule = rule
        self.priority = priority
    }
}

// MARK: - Preset Pack

public struct PresetPack: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let tagline: String
    public let description: String
    public let icon: String
    public let accentColorName: String
    public let recommended: Bool
    public let folderTreePreview: [String]
    public let presetIDs: [String]

    public var presets: [RulePreset] {
        presetIDs.compactMap { PresetLibrary.preset(id: $0) }
    }

    public init(
        id: String,
        name: String,
        tagline: String,
        description: String,
        icon: String,
        accentColorName: String,
        recommended: Bool = false,
        folderTreePreview: [String],
        presetIDs: [String]
    ) {
        self.id = id
        self.name = name
        self.tagline = tagline
        self.description = description
        self.icon = icon
        self.accentColorName = accentColorName
        self.recommended = recommended
        self.folderTreePreview = folderTreePreview
        self.presetIDs = presetIDs
    }
}

// MARK: - Internal Builder Helpers

private extension Condition {
    static func kindEquals(_ kind: String) -> Condition {
        var c = Condition(type: .kind)
        c.equals = kind
        return c
    }

    static func extEquals(_ ext: String) -> Condition {
        var c = Condition(type: .ext)
        c.equals = ext
        return c
    }

    static func extOneOf(_ exts: [String]) -> Condition {
        var c = Condition(type: .ext)
        c.oneOf = exts
        return c
    }

    static func extNot(_ ext: String) -> Condition {
        var c = Condition(type: .ext)
        c.not = ext
        return c
    }

    static func nameStartsWith(_ prefix: String) -> Condition {
        var c = Condition(type: .name)
        c.startsWith = prefix
        return c
    }

    static func nameRegex(_ pattern: String) -> Condition {
        var c = Condition(type: .name)
        c.regex = pattern
        return c
    }

    static func nameNotGlob(_ pattern: String) -> Condition {
        var c = Condition(type: .name)
        c.notGlob = pattern
        return c
    }

    static func contentsRegex(_ pattern: String) -> Condition {
        var c = Condition(type: .contents)
        c.regex = pattern
        return c
    }

    static func sourceContains(_ substring: String) -> Condition {
        var c = Condition(type: .sourceURL)
        c.contains = substring
        return c
    }

    static func sourceRegex(_ pattern: String) -> Condition {
        var c = Condition(type: .sourceURL)
        c.regex = pattern
        return c
    }

    static func sourceNotBlank() -> Condition {
        var c = Condition(type: .sourceURL)
        c.isBlank = false
        return c
    }

    static func sizeGT(_ value: String) -> Condition {
        var c = Condition(type: .size)
        c.gt = value
        return c
    }

    static func sizeLTE(_ value: String) -> Condition {
        var c = Condition(type: .size)
        c.lte = value
        return c
    }

    static func ageOlderThan(_ duration: String, basis: AgeBasis? = nil) -> Condition {
        var c = Condition(type: .age)
        c.olderThan = duration
        c.basis = basis
        return c
    }

    static func subItemCount(_ count: Int) -> Condition {
        var c = Condition(type: .subItemCount)
        c.fileCount = count
        return c
    }

    static func script(_ command: String) -> Condition {
        var c = Condition(type: .script)
        c.run = command
        return c
    }
}

private extension Action {
    static func move(to destination: String, onConflict: ConflictStrategy = .rename) -> Action {
        var a = Action(type: .move)
        a.to = destination
        a.createDirs = true
        a.onConflict = onConflict
        return a
    }

    static func rename(to template: String, onConflict: ConflictStrategy = .rename) -> Action {
        var a = Action(type: .rename)
        a.to = template
        a.onConflict = onConflict
        return a
    }

    static func addTags(_ tags: [String]) -> Action {
        var a = Action(type: .addTags)
        a.tags = tags
        return a
    }

    static func trash() -> Action {
        Action(type: .trash)
    }

    static func notify(title: String, message: String) -> Action {
        var a = Action(type: .notify)
        a.title = title
        a.message = message
        return a
    }

    static func log(_ message: String) -> Action {
        var a = Action(type: .log)
        a.message = message
        return a
    }
}

private func makeRule(
    name: String,
    match: MatchMode = .all,
    conditions: [Condition],
    actions: [Action],
    stop: Bool = true
) -> RuleConfig {
    var r = RuleConfig()
    r.name = name
    r.match = match
    r.conditions = conditions
    r.actions = actions
    r.enabled = true
    r.stop = stop
    return r
}

// MARK: - Preset Library

public enum PresetLibrary {

    // MARK: All Presets (39 logical rules across 7 categories)

    public static let allPresets: [RulePreset] = [

        // ── Essentials ───────────────────────────────────────────────────────

        RulePreset(
            id: "desktop-screenshots",
            category: .essentials,
            name: "Desktop Screenshots",
            description: "Move macOS screenshots off the Desktop into monthly folders under Pictures.",
            suggestedPath: "~/Desktop",
            destinationPreview: "~/Pictures/Screenshots/{year}/{year}-{month}/",
            rule: makeRule(
                name: "Desktop Screenshots",
                conditions: [
                    .kindEquals("screenshot"),
                    .extOneOf(["png", "jpg", "jpeg", "heic"]),
                ],
                actions: [
                    .move(to: "~/Pictures/Screenshots/{year}/{year}-{month}/"),
                ]
            ),
            priority: 20
        ),

        RulePreset(
            id: "desktop-recordings",
            category: .essentials,
            name: "Desktop Screen Recordings",
            description: "Move QuickTime and macOS screen recordings from Desktop into Movies.",
            suggestedPath: "~/Desktop",
            destinationPreview: "~/Movies/Screen-Recordings/{year}/{year}-{month}/",
            rule: makeRule(
                name: "Desktop Screen Recordings",
                conditions: [
                    .nameStartsWith("Screen Recording"),
                    .extOneOf(["mov", "mp4"]),
                ],
                actions: [
                    .move(to: "~/Movies/Screen-Recordings/{year}/{year}-{month}/"),
                ]
            ),
            priority: 20
        ),

        RulePreset(
            id: "downloads-installers",
            category: .essentials,
            name: "Installers & Disk Images",
            description: "Group DMG, PKG, MPKG, and ISO installers into ~/Downloads/Installers.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Downloads/Installers/",
            rule: makeRule(
                name: "Installers & Disk Images",
                conditions: [
                    .extOneOf(["dmg", "pkg", "mpkg", "iso"]),
                ],
                actions: [
                    .move(to: "~/Downloads/Installers/"),
                ]
            ),
            priority: 50
        ),

        RulePreset(
            id: "downloads-archives",
            category: .essentials,
            name: "Compressed Archives",
            description: "Sort ZIP, TAR, GZ, 7Z, RAR, and ZST archives into monthly archive folders.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Downloads/Archives/{year}-{month}/",
            rule: makeRule(
                name: "Compressed Archives",
                conditions: [
                    .extOneOf(["zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst"]),
                ],
                actions: [
                    .move(to: "~/Downloads/Archives/{year}-{month}/"),
                ]
            ),
            priority: 50
        ),

        RulePreset(
            id: "downloads-documents",
            category: .essentials,
            name: "Documents & PDFs",
            description: "File downloaded PDFs, Word, Pages, RTF, Markdown, and text documents by date.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Sorted/{year}/{month}/",
            rule: makeRule(
                name: "Documents & PDFs",
                conditions: [
                    .extOneOf(["pdf", "doc", "docx", "pages", "rtf", "odt", "txt", "md"]),
                ],
                actions: [
                    .move(to: "~/Documents/Sorted/{year}/{month}/"),
                ]
            ),
            priority: 55
        ),

        RulePreset(
            id: "downloads-images",
            category: .essentials,
            name: "Photos & Images",
            description: "Move downloaded photos and web images into Pictures organized by year and month.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Pictures/Downloads/{year}/{month}/",
            rule: makeRule(
                name: "Photos & Images",
                conditions: [
                    .extOneOf(["jpg", "jpeg", "png", "heic", "webp", "gif", "avif", "tiff"]),
                ],
                actions: [
                    .move(to: "~/Pictures/Downloads/{year}/{month}/"),
                ]
            ),
            priority: 55
        ),

        RulePreset(
            id: "downloads-videos",
            category: .essentials,
            name: "Videos & Clips",
            description: "Move downloaded video clips into ~/Movies/Downloads organized by year.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Movies/Downloads/{year}/",
            rule: makeRule(
                name: "Videos & Clips",
                conditions: [
                    .extOneOf(["mp4", "mov", "mkv", "webm", "avi", "m4v"]),
                ],
                actions: [
                    .move(to: "~/Movies/Downloads/{year}/"),
                ]
            ),
            priority: 55
        ),

        RulePreset(
            id: "downloads-audio",
            category: .essentials,
            name: "Audio & Music",
            description: "Move MP3, WAV, FLAC, M4A, AAC, OGG, and AIFF audio files to Music.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Music/Downloads/",
            rule: makeRule(
                name: "Audio & Music",
                conditions: [
                    .extOneOf(["mp3", "wav", "flac", "m4a", "aac", "ogg", "aiff"]),
                ],
                actions: [
                    .move(to: "~/Music/Downloads/"),
                ]
            ),
            priority: 55
        ),

        // ── Documents & Finance ──────────────────────────────────────────────

        RulePreset(
            id: "finance-receipts",
            category: .finance,
            name: "Invoices & Receipts",
            description: "Detect invoices, receipts, payments, and statements by filename and tag Finance.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Finance/Receipts/{year}/",
            rule: makeRule(
                name: "Invoices & Receipts",
                conditions: [
                    .nameRegex("(?i)(invoice|receipt|payment|statement|billing)"),
                    .kindEquals("file"),
                ],
                actions: [
                    .move(to: "~/Documents/Finance/Receipts/{year}/"),
                    .addTags(["Finance"]),
                ]
            ),
            priority: 22
        ),

        RulePreset(
            id: "finance-tax-forms",
            category: .finance,
            name: "Tax Forms (PDF Text Scan)",
            description: "Scan PDF text natively for 1040, 1099, and W-2 forms and file under Taxes.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Finance/Taxes/{year}/",
            rule: makeRule(
                name: "Tax Forms (PDF Text Scan)",
                conditions: [
                    .extEquals("pdf"),
                    .contentsRegex("(?i)(form\\s+1040|1099-(misc|nec|int|div)|w-2|wage and tax)"),
                ],
                actions: [
                    .move(to: "~/Documents/Finance/Taxes/{year}/"),
                    .addTags(["Taxes"]),
                ]
            ),
            priority: 20
        ),

        RulePreset(
            id: "legal-contracts",
            category: .finance,
            name: "Contracts, NDAs & Agreements",
            description: "File contracts, NDAs, leases, deeds, and policies into Legal and tag them.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Legal/{year}/",
            rule: makeRule(
                name: "Contracts, NDAs & Agreements",
                conditions: [
                    .extOneOf(["pdf", "docx", "doc"]),
                    .nameRegex("(?i)(contract|agreement|nda|lease|deed|policy)"),
                ],
                actions: [
                    .move(to: "~/Documents/Legal/{year}/"),
                    .addTags(["Legal"]),
                ]
            ),
            priority: 23
        ),

        RulePreset(
            id: "career-docs",
            category: .finance,
            name: "Resumes, CVs & Offer Letters",
            description: "Route resumes, CVs, cover letters, and offer letters into ~/Documents/Career.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Career/",
            rule: makeRule(
                name: "Resumes, CVs & Offer Letters",
                conditions: [
                    .extOneOf(["pdf", "docx", "pages"]),
                    .nameRegex("(?i)(resume|cv|curriculum|cover[-_ ]?letter|offer[-_ ]?letter)"),
                ],
                actions: [
                    .move(to: "~/Documents/Career/"),
                    .addTags(["Career"]),
                ]
            ),
            priority: 24
        ),

        RulePreset(
            id: "ebooks-papers",
            category: .finance,
            name: "Ebooks & Reading Library",
            description: "Move EPUB, MOBI, AZW3, DJVU, CBZ, and CBR books into your reading library.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Library/Books/",
            rule: makeRule(
                name: "Ebooks & Reading Library",
                conditions: [
                    .extOneOf(["epub", "mobi", "azw3", "djvu", "cbz", "cbr"]),
                ],
                actions: [
                    .move(to: "~/Documents/Library/Books/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "spreadsheets-data",
            category: .finance,
            name: "Spreadsheets & Datasets",
            description: "Organize CSV, TSV, Excel, Numbers, Parquet, and SQLite files into Data folders.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Data/{year}/",
            rule: makeRule(
                name: "Spreadsheets & Datasets",
                conditions: [
                    .extOneOf(["csv", "tsv", "xlsx", "xls", "numbers", "parquet", "sqlite", "db"]),
                ],
                actions: [
                    .move(to: "~/Documents/Data/{year}/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "presentations",
            category: .finance,
            name: "Slide Decks & Presentations",
            description: "Move PowerPoint, Keynote, and OpenDocument slide decks into Presentations.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Presentations/{year}/",
            rule: makeRule(
                name: "Slide Decks & Presentations",
                conditions: [
                    .extOneOf(["pptx", "ppt", "key", "odp"]),
                ],
                actions: [
                    .move(to: "~/Documents/Presentations/{year}/"),
                ]
            ),
            priority: 35
        ),

        // ── Media & Creative ─────────────────────────────────────────────────

        RulePreset(
            id: "camera-raw",
            category: .media,
            name: "Camera RAW Photos",
            description: "Sort DSLR and mirrorless RAW captures (CR2/CR3/NEF/ARW/DNG/RAF) by date.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Pictures/RAW/{year}/{month}/",
            rule: makeRule(
                name: "Camera RAW Photos",
                conditions: [
                    .extOneOf(["raw", "cr2", "cr3", "nef", "arw", "dng", "orf", "raf", "rw2"]),
                ],
                actions: [
                    .move(to: "~/Pictures/RAW/{year}/{month}/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "design-assets",
            category: .media,
            name: "Design & Vector Assets",
            description: "Collect Figma, Sketch, Photoshop, Illustrator, Affinity, and SVG design files.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Design/Assets/",
            rule: makeRule(
                name: "Design & Vector Assets",
                conditions: [
                    .extOneOf(["fig", "sketch", "psd", "psb", "ai", "eps", "svg", "xd", "afdesign", "afphoto"]),
                ],
                actions: [
                    .move(to: "~/Documents/Design/Assets/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "fonts-organizer",
            category: .media,
            name: "Font Files",
            description: "Gather TTF, OTF, WOFF, and WOFF2 typefaces into ~/Documents/Design/Fonts.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Design/Fonts/",
            rule: makeRule(
                name: "Font Files",
                conditions: [
                    .extOneOf(["ttf", "otf", "woff", "woff2"]),
                ],
                actions: [
                    .move(to: "~/Documents/Design/Fonts/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "3d-cad-models",
            category: .media,
            name: "3D Print & CAD Models",
            description: "File STL, OBJ, FBX, Blender, glTF, STEP, and 3MF meshes into 3D-Models.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/3D-Models/",
            rule: makeRule(
                name: "3D Print & CAD Models",
                conditions: [
                    .extOneOf(["stl", "obj", "fbx", "blend", "gltf", "glb", "step", "stp", "3mf"]),
                ],
                actions: [
                    .move(to: "~/Documents/3D-Models/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "downloads-screenshots",
            category: .media,
            name: "Downloads Screenshots",
            description: "Catch screenshots saved to ~/Downloads and consolidate them in Pictures.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Pictures/Screenshots/{year}/{year}-{month}/",
            rule: makeRule(
                name: "Downloads Screenshots",
                conditions: [
                    .kindEquals("screenshot"),
                ],
                actions: [
                    .move(to: "~/Pictures/Screenshots/{year}/{year}-{month}/"),
                ]
            ),
            priority: 20
        ),

        RulePreset(
            id: "high-res-photos",
            category: .media,
            name: "High-Resolution Stock Photos",
            description: "Separate large high-res photos (> 4 MB) into Stock-Photos and tag High-Res.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Pictures/Stock-Photos/{year}/",
            rule: makeRule(
                name: "High-Resolution Stock Photos",
                conditions: [
                    .extOneOf(["jpg", "jpeg", "png", "heic"]),
                    .sizeGT("4mb"),
                ],
                actions: [
                    .move(to: "~/Pictures/Stock-Photos/{year}/"),
                    .addTags(["High-Res"]),
                ]
            ),
            priority: 29
        ),

        // ── Developer ────────────────────────────────────────────────────────

        RulePreset(
            id: "github-downloads",
            category: .developer,
            name: "GitHub Downloads",
            description: "Detect files downloaded from github.com via Spotlight metadata and tag GitHub.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Developer/Downloads/",
            rule: makeRule(
                name: "GitHub Downloads",
                conditions: [
                    .sourceContains("github.com"),
                ],
                actions: [
                    .move(to: "~/Developer/Downloads/"),
                    .addTags(["GitHub"]),
                ]
            ),
            priority: 25
        ),

        RulePreset(
            id: "code-snippets",
            category: .developer,
            name: "Stray Code & Config Scripts",
            description: "Move downloaded source code, shell scripts, JSON, YAML, and TOML files to Snippets.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Developer/Snippets/",
            rule: makeRule(
                name: "Stray Code & Config Scripts",
                conditions: [
                    .extOneOf(["swift", "py", "rs", "ts", "js", "go", "sh", "sql", "json", "yaml", "yml", "toml"]),
                ],
                actions: [
                    .move(to: "~/Developer/Snippets/"),
                ]
            ),
            priority: 38
        ),

        RulePreset(
            id: "patches-diffs",
            category: .developer,
            name: "Patch & Diff Files",
            description: "Collect .patch and .diff files into ~/Developer/Patches.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Developer/Patches/",
            rule: makeRule(
                name: "Patch & Diff Files",
                conditions: [
                    .extOneOf(["patch", "diff"]),
                ],
                actions: [
                    .move(to: "~/Developer/Patches/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "crash-logs",
            category: .developer,
            name: "Logs & Crash Reports",
            description: "File .log, .crash, .ips, and .stacktrace diagnostics into monthly log folders.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Developer/Logs/{year}-{month}/",
            rule: makeRule(
                name: "Logs & Crash Reports",
                conditions: [
                    .extOneOf(["log", "crash", "ips", "stacktrace"]),
                ],
                actions: [
                    .move(to: "~/Developer/Logs/{year}-{month}/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "certs-keys",
            category: .developer,
            name: "Certificates & Provisioning",
            description: "Move PEM, CRT, P12, public keys, and provisioning profiles to Security/Keys.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Security/Keys/",
            rule: makeRule(
                name: "Certificates & Provisioning",
                conditions: [
                    .extOneOf(["pem", "crt", "cer", "p12", "pub", "mobileprovision"]),
                ],
                actions: [
                    .move(to: "~/Documents/Security/Keys/"),
                    .addTags(["Security"]),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "vm-disk-images",
            category: .developer,
            name: "VM & OS Disk Images",
            description: "Move virtual machine images (OVA, OVF, VMDK, QCOW2, IMG) to ~/Developer/Images.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Developer/Images/",
            rule: makeRule(
                name: "VM & OS Disk Images",
                conditions: [
                    .extOneOf(["ova", "ovf", "vmdk", "qcow2", "img"]),
                ],
                actions: [
                    .move(to: "~/Developer/Images/"),
                ]
            ),
            priority: 35
        ),

        RulePreset(
            id: "git-dirty-repos",
            category: .developer,
            name: "Tag Dirty Git Repositories",
            description: "Apply a native 'Dirty' Finder tag to ~/Developer repos with uncommitted changes.",
            suggestedPath: "~/Developer",
            destinationPreview: "Finder Tag: Dirty",
            rule: makeRule(
                name: "Tag Dirty Git Repositories",
                conditions: [
                    .kindEquals("directory"),
                    .script("test -d \"$DOUMI_FILE/.git\" && [ -n \"$(git -C \"$DOUMI_FILE\" status --porcelain 2>/dev/null)\" ]"),
                ],
                actions: [
                    .addTags(["Dirty"]),
                ]
            ),
            priority: 50
        ),

        // ── Work & Web ───────────────────────────────────────────────────────

        RulePreset(
            id: "chat-downloads",
            category: .work,
            name: "Slack / Discord / Teams Downloads",
            description: "Route files downloaded from team chat apps into Work/Chat-Files and tag Work.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Work/Chat-Files/{year}-{month}/",
            rule: makeRule(
                name: "Slack / Discord / Teams Downloads",
                conditions: [
                    .sourceRegex("(?i)(slack|discord|teams\\.microsoft)"),
                ],
                actions: [
                    .move(to: "~/Documents/Work/Chat-Files/{year}-{month}/"),
                    .addTags(["Work"]),
                ]
            ),
            priority: 26
        ),

        RulePreset(
            id: "mail-attachments",
            category: .work,
            name: "Webmail Downloads",
            description: "Route attachments saved from Gmail, Outlook, iCloud Mail, and Fastmail to Inbox.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Inbox/Mail-Attachments/{year}/",
            rule: makeRule(
                name: "Webmail Downloads",
                conditions: [
                    .sourceRegex("(?i)(mail\\.google|outlook|mail\\.icloud|fastmail)"),
                ],
                actions: [
                    .move(to: "~/Documents/Inbox/Mail-Attachments/{year}/"),
                ]
            ),
            priority: 27
        ),

        RulePreset(
            id: "workspace-exports",
            category: .work,
            name: "Notion / Figma / Linear / Google Exports",
            description: "Organize exports downloaded from Notion, Figma, Linear, Google Docs, and Drive.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Documents/Work/Exports/{year}-{month}/",
            rule: makeRule(
                name: "Notion / Figma / Linear / Google Exports",
                conditions: [
                    .sourceRegex("(?i)(notion|figma|linear|docs\\.google|drive\\.google)"),
                ],
                actions: [
                    .move(to: "~/Documents/Work/Exports/{year}-{month}/"),
                ]
            ),
            priority: 28
        ),

        RulePreset(
            id: "sort-by-source-domain",
            category: .work,
            name: "Organize Web Downloads by Site",
            description: "Sort any remaining web download into a folder named after its source domain.",
            suggestedPath: "~/Downloads",
            destinationPreview: "~/Downloads/By-Site/{domain}/",
            rule: makeRule(
                name: "Organize Web Downloads by Site",
                conditions: [
                    .kindEquals("file"),
                    .sourceNotBlank(),
                ],
                actions: [
                    .move(to: "~/Downloads/By-Site/{domain}/"),
                ]
            ),
            priority: 70
        ),

        // ── Downloads & Cleanup ──────────────────────────────────────────────

        RulePreset(
            id: "trash-stale-installers",
            category: .cleanup,
            name: "Trash Stale Installers (14d)",
            description: "Move installers in ~/Downloads/Installers older than 14 days to Trash and notify.",
            suggestedPath: "~/Downloads/Installers",
            destinationPreview: "Trash (after 14 days)",
            rule: makeRule(
                name: "Trash Stale Installers (14d)",
                conditions: [
                    .extOneOf(["dmg", "pkg", "mpkg", "iso"]),
                    .ageOlderThan("14d", basis: .added),
                ],
                actions: [
                    .trash(),
                    .notify(title: "Doumi Cleanup", message: "Trashed stale installer: {filename}"),
                ]
            ),
            priority: 50
        ),

        RulePreset(
            id: "desktop-auto-sweep",
            category: .cleanup,
            name: "Desktop 3-Day Auto-Sweep",
            description: "Sweep stray Desktop files older than 3 days into ~/Documents/Inbox/From-Desktop.",
            suggestedPath: "~/Desktop",
            destinationPreview: "~/Documents/Inbox/From-Desktop/{year}-{month}/",
            rule: makeRule(
                name: "Desktop 3-Day Auto-Sweep",
                conditions: [
                    .kindEquals("file"),
                    .ageOlderThan("3d"),
                ],
                actions: [
                    .move(to: "~/Documents/Inbox/From-Desktop/{year}-{month}/"),
                ]
            ),
            priority: 85
        ),

        RulePreset(
            id: "trash-zero-byte",
            category: .cleanup,
            name: "Trash Empty 0-Byte Files",
            description: "Clean up abandoned 0-byte files in ~/Downloads older than 1 day.",
            suggestedPath: "~/Downloads",
            destinationPreview: "Trash (0-byte files > 1d)",
            rule: makeRule(
                name: "Trash Empty 0-Byte Files",
                conditions: [
                    .kindEquals("file"),
                    .sizeLTE("0b"),
                    .ageOlderThan("1d"),
                ],
                actions: [
                    .trash(),
                ]
            ),
            priority: 15
        ),

        RulePreset(
            id: "remove-empty-folders",
            category: .cleanup,
            name: "Remove Empty Subfolders",
            description: "Move empty subfolders in ~/Downloads older than 1 day to Trash.",
            suggestedPath: "~/Downloads",
            destinationPreview: "Trash (empty folders > 1d)",
            rule: makeRule(
                name: "Remove Empty Subfolders",
                conditions: [
                    .kindEquals("directory"),
                    .subItemCount(0),
                    .ageOlderThan("1d"),
                ],
                actions: [
                    .trash(),
                ]
            ),
            priority: 15
        ),

        RulePreset(
            id: "alert-large-downloads",
            category: .cleanup,
            name: "Alert on Large Downloads (> 2 GB)",
            description: "Send a macOS notification and log entry for downloads over 2 GB without stopping sorting.",
            suggestedPath: "~/Downloads",
            destinationPreview: "Notify + Log (continues matching)",
            rule: makeRule(
                name: "Alert on Large Downloads (> 2 GB)",
                conditions: [
                    .kindEquals("file"),
                    .sizeGT("2gb"),
                ],
                actions: [
                    .notify(title: "Large Download", message: "{filename} is larger than 2 GB"),
                    .log("Large download detected: {filename} ({size} bytes)"),
                ],
                stop: false
            ),
            priority: 10
        ),

        // ── Smart Renaming ───────────────────────────────────────────────────

        RulePreset(
            id: "datestamp-generic",
            category: .renaming,
            name: "Date-Stamp Generic Filenames",
            description: "Prefix Untitled, document(), download, and image() files with YYYY-MM-DD before sorting.",
            suggestedPath: "~/Downloads",
            destinationPreview: "{date}_{name}.{ext}",
            rule: makeRule(
                name: "Date-Stamp Generic Filenames",
                conditions: [
                    .kindEquals("file"),
                    .nameRegex("(?i)^(untitled|document\\s*\\(|download|image\\s*\\()"),
                    .extNot(""),
                ],
                actions: [
                    .rename(to: "{date}_{name}.{ext}"),
                ],
                stop: false
            ),
            priority: 12
        ),

        RulePreset(
            id: "clean-screenshot-names",
            category: .renaming,
            name: "ISO Date-Stamp Screenshots",
            description: "Rename Desktop screenshots to clean ISO timestamps before moving them.",
            suggestedPath: "~/Desktop",
            destinationPreview: "screenshot-{created_date}_{hour}-{minute}.{ext}",
            rule: makeRule(
                name: "ISO Date-Stamp Screenshots",
                conditions: [
                    .kindEquals("screenshot"),
                    .nameNotGlob("screenshot-????-??-??_??-??.*"),
                    .extNot(""),
                ],
                actions: [
                    .rename(to: "screenshot-{created_date}_{hour}-{minute}.{ext}"),
                ],
                stop: false
            ),
            priority: 12
        ),
    ]

    // MARK: Curated Preset Packs (6 one-click workflows)

    public static let allPacks: [PresetPack] = [
        PresetPack(
            id: "essentials",
            name: "Clean Mac Essentials",
            tagline: "Zero-clutter Desktop & Downloads with a shallow, predictable macOS folder tree.",
            description: "Keeps your Desktop clear of screenshots and screen recordings while sorting Downloads by file type into Pictures, Movies, Music, Documents, Installers, and Archives — plus automatic 14-day stale installer cleanup.",
            icon: "sparkles",
            accentColorName: "indigo",
            recommended: true,
            folderTreePreview: [
                "~/Pictures/Screenshots/{year}/{year}-{month}/",
                "~/Pictures/Downloads/{year}/{month}/",
                "~/Movies/Screen-Recordings/{year}/{year}-{month}/",
                "~/Movies/Downloads/{year}/",
                "~/Music/Downloads/",
                "~/Documents/Sorted/{year}/{month}/",
                "~/Downloads/Installers/  (auto-trash after 14d)",
                "~/Downloads/Archives/{year}-{month}/",
            ],
            presetIDs: [
                "desktop-screenshots",
                "desktop-recordings",
                "downloads-installers",
                "downloads-archives",
                "downloads-documents",
                "downloads-images",
                "downloads-videos",
                "downloads-audio",
                "trash-stale-installers",
            ]
        ),

        PresetPack(
            id: "finance",
            name: "Finance & Paperless Office",
            tagline: "Auto-file tax forms, receipts, contracts, career docs & spreadsheets with Finder tags.",
            description: "Uses native PDF text extraction to identify 1040/1099/W-2 tax forms, routes invoices, legal contracts, resumes, and spreadsheets into clean yearly folders, and applies native macOS Finder tags.",
            icon: "doc.text.fill",
            accentColorName: "green",
            recommended: false,
            folderTreePreview: [
                "~/Documents/Finance/Taxes/{year}/     [Taxes]",
                "~/Documents/Finance/Receipts/{year}/  [Finance]",
                "~/Documents/Legal/{year}/             [Legal]",
                "~/Documents/Career/                   [Career]",
                "~/Documents/Data/{year}/",
                "~/Documents/Inbox/Mail-Attachments/{year}/",
            ],
            presetIDs: [
                "finance-tax-forms",
                "finance-receipts",
                "legal-contracts",
                "career-docs",
                "spreadsheets-data",
                "mail-attachments",
            ]
        ),

        PresetPack(
            id: "developer",
            name: "Developer Workspace",
            tagline: "Route GitHub downloads, code, patches, crash logs, keys & flag dirty git repos.",
            description: "Built for engineers: routes github.com downloads using Spotlight origin URLs, organizes scripts, diffs, crash logs, certificates, and VM disk images, and tags dirty repositories in ~/Developer.",
            icon: "chevron.left.forwardslash.chevron.right",
            accentColorName: "orange",
            recommended: false,
            folderTreePreview: [
                "~/Developer/Downloads/           [GitHub]",
                "~/Developer/Snippets/",
                "~/Developer/Patches/",
                "~/Developer/Logs/{year}-{month}/",
                "~/Developer/Images/",
                "~/Documents/Security/Keys/       [Security]",
                "~/Developer/*                    [Dirty tag on uncommitted repos]",
            ],
            presetIDs: [
                "github-downloads",
                "code-snippets",
                "patches-diffs",
                "crash-logs",
                "certs-keys",
                "vm-disk-images",
                "git-dirty-repos",
            ]
        ),

        PresetPack(
            id: "creator",
            name: "Creator & Media Studio",
            tagline: "Organize screenshots, recordings, RAW photos, design assets, fonts & 3D models.",
            description: "Keeps creative assets organized by format and date: consolidates Desktop and Downloads screenshots, sorts RAW camera files, Figma/Photoshop/Illustrator projects, fonts, 3D models, and high-res stock photos.",
            icon: "photo.stack.fill",
            accentColorName: "purple",
            recommended: false,
            folderTreePreview: [
                "~/Pictures/Screenshots/{year}/{year}-{month}/",
                "~/Pictures/RAW/{year}/{month}/",
                "~/Pictures/Stock-Photos/{year}/  [High-Res]",
                "~/Movies/Screen-Recordings/{year}/{year}-{month}/",
                "~/Documents/Design/Assets/",
                "~/Documents/Design/Fonts/",
                "~/Documents/3D-Models/",
            ],
            presetIDs: [
                "desktop-screenshots",
                "downloads-screenshots",
                "desktop-recordings",
                "camera-raw",
                "design-assets",
                "fonts-organizer",
                "3d-cad-models",
                "high-res-photos",
            ]
        ),

        PresetPack(
            id: "hygiene",
            name: "Zero-Clutter Hygiene",
            tagline: "Auto-sweep old Desktop items, trash stale installers & empty clutter, alert on huge files.",
            description: "Maintains a spotless Mac automatically: sweeps stray Desktop files after 3 days, trashes stale installers after 14 days, removes 0-byte files and empty folders, date-stamps generic downloads, and alerts on 2 GB+ files.",
            icon: "wand.and.stars",
            accentColorName: "red",
            recommended: false,
            folderTreePreview: [
                "~/Documents/Inbox/From-Desktop/{year}-{month}/  (Desktop files > 3d)",
                "~/Downloads/Installers/  → Trash after 14d",
                "~/Downloads/             → Trash 0-byte files & empty folders (> 1d)",
                "~/Downloads/             → Date-stamp generic names + alert > 2 GB",
            ],
            presetIDs: [
                "alert-large-downloads",
                "datestamp-generic",
                "trash-zero-byte",
                "remove-empty-folders",
                "trash-stale-installers",
                "desktop-auto-sweep",
            ]
        ),

        PresetPack(
            id: "work",
            name: "Work & Collaboration Hub",
            tagline: "Route Slack, Discord, Teams, webmail, Notion, Figma & Linear downloads automatically.",
            description: "Uses macOS download source URL metadata to file team chat downloads, webmail attachments, and Notion/Figma/Linear/Google workspace exports alongside slide decks and spreadsheets.",
            icon: "briefcase.fill",
            accentColorName: "blue",
            recommended: false,
            folderTreePreview: [
                "~/Documents/Work/Chat-Files/{year}-{month}/  [Work]",
                "~/Documents/Work/Exports/{year}-{month}/",
                "~/Documents/Inbox/Mail-Attachments/{year}/",
                "~/Documents/Presentations/{year}/",
                "~/Documents/Data/{year}/",
            ],
            presetIDs: [
                "chat-downloads",
                "mail-attachments",
                "workspace-exports",
                "presentations",
                "spreadsheets-data",
            ]
        ),
    ]

    // MARK: Lookups

    private static let presetsByID: [String: RulePreset] = Dictionary(
        uniqueKeysWithValues: allPresets.map { ($0.id, $0) }
    )

    private static let packsByID: [String: PresetPack] = Dictionary(
        uniqueKeysWithValues: allPacks.map { ($0.id, $0) }
    )

    private static let priorityByRuleName: [String: Int] = Dictionary(
        uniqueKeysWithValues: allPresets.map { (($0.rule.name ?? $0.name).lowercased(), $0.priority) }
    )

    public static func preset(id: String) -> RulePreset? {
        presetsByID[id]
    }

    public static func pack(id: String) -> PresetPack? {
        packsByID[id]
    }

    public static func presets(in category: PresetCategory) -> [RulePreset] {
        allPresets.filter { $0.category == category }
    }

    // MARK: Installation & Inspection

    @discardableResult
    public static func applyPreset(
        _ preset: RulePreset,
        to config: inout DoumiConfig,
        folderPath: String? = nil
    ) -> Bool {
        let targetPath = folderPath ?? preset.suggestedPath
        let normalizedTarget = normalizePath(targetPath)
        let ruleName = preset.rule.name ?? preset.name

        let watcherIdx: Int
        if let existing = config.watch.firstIndex(where: { normalizePath($0.path) == normalizedTarget }) {
            watcherIdx = existing
        } else {
            var watcher = WatcherConfig(path: targetPath)
            watcher.name = defaultWatcherName(for: targetPath)
            config.watch.append(watcher)
            watcherIdx = config.watch.count - 1
        }

        let alreadyExists = config.watch[watcherIdx].rules.contains { existingRule in
            guard let existingName = existingRule.name else { return false }
            return existingName.caseInsensitiveCompare(ruleName) == .orderedSame
        }
        if alreadyExists { return false }

        var freshRule = preset.rule
        freshRule.id = UUID()
        freshRule.name = ruleName

        let insertIndex = config.watch[watcherIdx].rules.firstIndex { existingRule in
            let existingPriority = priority(for: existingRule)
            return existingPriority > preset.priority
        } ?? config.watch[watcherIdx].rules.count

        config.watch[watcherIdx].rules.insert(freshRule, at: insertIndex)
        return true
    }

    @discardableResult
    public static func applyPack(_ pack: PresetPack, to config: inout DoumiConfig) -> Int {
        var added = 0
        for preset in pack.presets {
            if applyPreset(preset, to: &config) {
                added += 1
            }
        }
        return added
    }

    public static func isPresetInstalled(_ preset: RulePreset, in config: DoumiConfig) -> Bool {
        let ruleName = preset.rule.name ?? preset.name
        return config.watch.contains { watcher in
            watcher.rules.contains { rule in
                guard let existingName = rule.name else { return false }
                return existingName.caseInsensitiveCompare(ruleName) == .orderedSame
            }
        }
    }

    public static func isPackInstalled(_ pack: PresetPack, in config: DoumiConfig) -> Bool {
        let presets = pack.presets
        guard !presets.isEmpty else { return false }
        return presets.allSatisfy { isPresetInstalled($0, in: config) }
    }

    public static func starterConfig() -> DoumiConfig {
        var config = DoumiConfig()
        if let essentials = pack(id: "essentials") {
            applyPack(essentials, to: &config)
        }
        return config
    }

    // MARK: Private Helpers

    private static func normalizePath(_ path: String) -> String {
        let expanded = (path as NSString).expandingTildeInPath
        return URL(filePath: expanded).standardizedFileURL.path
    }

    private static func priority(for rule: RuleConfig) -> Int {
        guard let name = rule.name?.lowercased() else { return 50 }
        return priorityByRuleName[name] ?? 50
    }

    private static func defaultWatcherName(for path: String) -> String {
        let trimmed = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
        let last = URL(filePath: (trimmed as NSString).expandingTildeInPath).lastPathComponent
        if trimmed == "~/Downloads/Installers" {
            return "Downloads Installers"
        }
        return last.isEmpty ? trimmed : last
    }
}
