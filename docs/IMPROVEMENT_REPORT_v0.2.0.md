# Doumi for macOS — Engineering Audit & World-Class Overhaul Report

> [!IMPORTANT]
> **Goal:** Transform [xirtus/doumi](https://github.com/xirtus/doumi) (`Mac/`) into a **world-class, rock-solid, zero-dock-icon macOS menu-bar file organizer** rivaling Hazel — with bug-free real-time watching, native macOS metadata actions (zero external dependencies), one-click logical file-tree preset packs, undoable file operations, and effortless build/run packaging.

---

## 1. Critical Bugs & UX Flaws Found in the Current Codebase

### A. Dock Icon & Window Lifecycle (Violates Menu-Bar-Only Experience)
| Issue | Location | Impact |
|---|---|---|
| Missing `LSUIElement` | [build-app.sh](file:///Users/xmacbookm5/Projects/doumi/Mac/build-app.sh#L51-L75) | App appears in the macOS Dock and `⌘+Tab` switcher instead of living cleanly in the top-right menu bar. |
| Main window auto-opens at launch | [DoumiApp.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiApp/DoumiApp.swift#L10-L15) | `WindowGroup("Doumi")` is declared as the first scene, forcing a full desktop window open on every launch. |
| **"Open Doumi" button is broken after closing window** | [MenuBarContent.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiApp/MenuBarContent.swift#L59-L61) | Calls only `NSApp.activate(ignoringOtherApps: true)` without `openWindow(...)`. Once closed, the window cannot be reopened without restarting the app. |
| Every sidebar folder highlights simultaneously | [ContentView.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiApp/ContentView.swift#L217-L223) | Every `WatcherRow` uses the same `.tag(SidebarItem.watchers)` instead of a per-watcher ID. |

### B. Core Engine & File Watcher Bugs (High Severity)
| Bug | Location | Root Cause & Fix |
|---|---|---|
| **Non-recursive watchers still fire recursively (Infinite Loop Risk!)** | [Watcher.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Watcher.swift#L121-L137) | macOS FSEvents is inherently recursive, and `handleEvent` never checks `watcher.recursive`. Moving `~/Downloads/app.dmg` → `~/Downloads/Installers/app.dmg` re-triggers the watcher infinitely (`app_1.dmg`, `app_1_1.dmg`…). **Fix:** Filter events to immediate children when `recursive == false`. |
| **Self-move infinite loop** | [Engine.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Engine.swift#L315-L329) | Moving a file onto its own path triggers conflict renaming (`file_1`, `file_1_1`). **Fix:** Skip cleanly when standardized source == destination. |
| **In-progress downloads moved mid-write** | [Watcher.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Watcher.swift#L90-L104) | No guard against `.crdownload`, `.download`, `.part`, `.opdownload`, `.filepart`, `.tmp`, or Office lock files `~$*`. **Fix:** Built-in in-progress ignore filter. |
| **Directories ignored by real-time FSEvents** | [Watcher.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Watcher.swift#L130-L134) | `guard isFile && ...` drops all directory events, breaking `kind: directory` rules in watch mode. **Fix:** Accept directory events (excluding the watched root itself). |
| **`on_conflict: overwrite` crashes** | [Engine.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Engine.swift#L322-L328) | `resolveConflict` returns existing destination URL without removing it, causing `FileManager.moveItem` / `copyItem` to throw `NSFileWriteFileExistsError`. **Fix:** Replace/remove destination atomically when overwriting. |
| **Subprocess pipe deadlock** | [Engine.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Engine.swift#L535-L547) | `p.waitUntilExit()` runs *before* reading `outPipe` and assigns an unread `Pipe()` to `standardError`, deadlocking on >64 KB output. **Fix:** Use `FileHandle.nullDevice` for discarded stderr and drain stdout before `waitUntilExit()`. |
| **Broken third-party `tag` CLI dependency** | [Engine.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Engine.swift#L400), [RuleEditorView.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiApp/RuleEditorView.swift#L502) | Shells out to Homebrew `tag` CLI (missing on 99% of Macs), silently failing. **Fix:** Native Swift `NSURLTagNamesKey` / `NSURLLabelNumberKey` resource value APIs. |
| **Broken/incomplete conditions** | [Engine.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Engine.swift#L88-L298) | `checkTags` uses `allSatisfy` for `one_of`; `checkKind` lacks `not` and `"alias"`/`"package"`; `checkAge` ignores `Date Added` / `Date Last Opened`; `checkContents` can OOM on giant binaries and cannot read PDFs; `checkDepth` looks up wrong watcher. **Fix:** Native `PDFKit` + 2 MB text cap, full `AgeBasis`, `kind` negation & smart kinds, native `xattr`/resource metadata. |
| **Memory leak in `DirectoryWatcher.lastSeen`** | [Watcher.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiCore/Watcher.swift#L48) | Unbounded dictionary grows forever across app uptime. **Fix:** Periodic stale-entry pruning. |
| **YAML corruption on Add Folder** | [AppState.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiApp/AppState.swift#L189-L212) | Appends raw YAML text to end of file instead of serializing `DoumiConfig`. **Fix:** Mutate model + `saveConfig()`. |
| **Broken CLI symlink in `install.sh`** | [install.sh](file:///Users/xmacbookm5/Projects/doumi/Mac/install.sh#L15-L16) | Symlinks `Contents/MacOS/doumi` when `build-app.sh` actually writes `Contents/MacOS/doumi-cli`. **Fix:** Align symlink target + ad-hoc codesign + fast native build mode. |
| **Missing Rule/Folder CRUD** | [WatcherDetailView.swift](file:///Users/xmacbookm5/Projects/doumi/Mac/Sources/DoumiApp/WatcherDetailView.swift#L256-L260) | Users cannot edit, duplicate, reorder, or delete rules (Delete opens TextEdit!), nor toggle/remove folders in the UI. |

---

## 2. World-Class Architecture & UX Upgrades

```mermaid
flowchart LR
    MB["Top-Right Menu Bar Icon (LSUIElement, Zero Dock Icon)"] --> POP["Minimal Hazel-Style Popover"]
    POP -->|"Quick Controls"| W["Pause/Resume · Preview Mode · Run Now"]
    POP -->|"Live Feed"| ACT["Recent Actions + 1-Click Undo & Reveal"]
    POP -->|"Manage Rules (⌘,)"| WIN["Single-Instance Settings & Rules Window"]
    WIN -->|"Close (⌘W / Red X)"| MB
    WIN --> PACKS["Preset Packs & File-Tree Studio"]
    WIN --> EDITOR["Full Visual Rule Editor (Create & Edit)"]
    PACKS --> CORE["DoumiCore Engine (Native macOS APIs + PDFKit + FSEvents)"]
    EDITOR --> CORE
```

### A. Slick Minimal Menu-Bar-Only Experience
1. **`LSUIElement = true` + `.accessory` Activation Policy**: Never appears in Dock or `⌘+Tab` — ever.
2. **Primary `MenuBarExtra` + On-Demand `Window("Doumi", id: "main")`**: Starts silently in the top-right menu bar. Clicking **Open Doumi…** opens/focuses the single settings & rules window; closing it drops right back to zero-window menu-bar mode without quitting.
3. **High-Utility Popover**: Live status dot, folder quick-toggles & one-click Run, last 5 structured activity entries with hover **Reveal in Finder** and **Undo Move**, Preview Mode pill, and instant starter-pack onboarding when unconfigured.

### B. Canonical Logical macOS File-Tree & One-Click Preset Packs
All presets follow a clean, predictable, shallow macOS file hierarchy that works effortlessly in both Finder and Terminal:

```text
~/
├── Desktop/                     (kept spotless — screenshots & stale files swept out)
├── Downloads/
│   ├── Installers/              (.dmg, .pkg, .iso → auto-trashed after 14 days)
│   └── Archives/{year}-{month}/ (.zip, .tar.gz, .7z, .rar)
├── Documents/
│   ├── Inbox/
│   │   ├── From-Desktop/{year}-{month}/
│   │   └── Mail-Attachments/{year}/
│   ├── Finance/
│   │   ├── Receipts/{year}/     (invoices, receipts, statements · tagged Finance)
│   │   └── Taxes/{year}/        (native PDF scan: W-2, 1099, 1040 · tagged Taxes)
│   ├── Legal/{year}/            (contracts, NDAs, agreements · tagged Legal)
│   ├── Career/                  (resumes, CVs, cover letters)
│   ├── Sorted/{year}/{month}/   (general PDFs, Word, Pages, Slides)
│   ├── Data/{year}/             (CSV, Excel, Parquet, SQLite)
│   ├── Library/Books/           (EPUB, MOBI, AZW3, papers)
│   ├── Design/
│   │   ├── Assets/              (.fig, .sketch, .psd, .ai, .svg)
│   │   └── Fonts/               (.ttf, .otf, .woff2)
│   ├── 3D-Models/               (.stl, .obj, .blend, .3mf, .step)
│   ├── Security/Keys/           (.pem, .crt, .p12, .pub)
│   └── Work/
│       ├── Chat-Files/{year}-{month}/   (Slack / Discord / Teams downloads)
│       ├── Exports/{year}-{month}/      (Notion / Figma / Linear / GDocs exports)
│       └── Code-Screenshots/
├── Pictures/
│   ├── Screenshots/{year}/{year}-{month}/
│   ├── Downloads/{year}/{month}/
│   ├── RAW/{year}/{month}/
│   ├── iPhone-Photos/{year}/{month}/
│   └── Stock-Photos/
├── Movies/
│   ├── Screen-Recordings/{year}/{year}-{month}/
│   └── Downloads/{year}/
├── Music/
│   └── Downloads/
└── Developer/
    ├── Downloads/               (GitHub downloads · tagged GitHub)
    ├── Snippets/                (stray code & config files)
    ├── Patches/                 (.patch, .diff)
    ├── Logs/{year}-{month}/     (.log, .crash, .ips)
    └── Images/                  (.ova, .vmdk, .qcow2)
```

**6 One-Click Curated Preset Packs (30+ individual presets):**
1. **Clean Mac Essentials** *(Recommended Starter)* — Instant Desktop + Downloads auto-organization.
2. **Finance & Paperless Office** — Receipts, native PDF tax forms, contracts, career docs, mail attachments.
3. **Developer & Engineer Workspace** — GitHub downloads, patches, logs/crashes, code snippets, Git repo tagging, certificates/keys.
4. **Creator & Media Studio** — Screenshots, screen recordings, RAW camera photos, design/vector assets, fonts, 3D models, stock photos.
5. **Zero-Clutter Hygiene** — Stale Desktop sweep, 14-day installer auto-trash, zero-byte cleanup, empty folder removal, generic filename date-stamping, large file alerts.
6. **Work & Collaboration Hub** — Slack/Discord/Teams routing, webmail attachments, Notion/Figma/Docs exports, presentations.

### C. Rich Template Variables & Full Undo Support
- New template tokens: `{month_name}`, `{month_short}`, `{quarter}`, `{ext_lower}`, `{ext_upper}`, `{parent}`, `{domain}`, `{kind}`.
- Structured `ExecutionEvent` stream from `Engine` enabling **1-Click Undo** for moves/renames and **Reveal in Finder** right from the Menu Bar popover and Activity view.

---

## 3. Parallel Multi-Agent Execution Plan

1. **Core Engine Architect** → Hardens `DoumiCore` (`Config.swift`, `Template.swift`, `Engine.swift`, `Watcher.swift`) + adds `DoumiCoreTests` target in `Package.swift`.
2. **Packaging & Build Architect** → Adds `LSUIElement`, fixes `install.sh` CLI symlink, adds fast native build + ad-hoc signing + `./run.sh` launcher, updates docs/examples.
3. **Presets & CLI Architect** → Creates `DoumiCore/Presets.swift` (6 Preset Packs + 30+ logical rules + folder-tree previews) and upgrades `doumi` CLI (`init`, `presets`, enhanced `validate`).
4. **Menu Bar & Lifecycle Architect** → Implements true zero-dock-icon `DoumiApp`, slick `MenuBarContent`, undo-capable `AppState`, and reactive `SettingsView`.
5. **Rules, Presets & Activity Studio Architect** → Fixes sidebar selection, adds full Rule Edit/Duplicate/Reorder/Delete CRUD, builds Preset Packs & File-Tree UI, and upgrades Activity view with Reveal & Undo.
6. **Verification & Tests** → Runs `swift test`, builds `Doumi.app`, validates `Info.plist` (`LSUIElement`), and verifies end-to-end rules against real temporary files.
