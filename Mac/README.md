<div align="center">

<p>
  <img src="../docs/assets/hero-menubar.jpg" width="100%" alt="Doumi 2.0 running silently in the macOS menu bar with zero Dock icon" />
</p>

# Doumi — 도우미 for macOS

### Zero-dock macOS menu bar file automation. Plain YAML rules. Natural-language quick rules. 6 one-click Preset Packs.

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B%20Universal-147EFB?style=for-the-badge&logo=apple&logoColor=white)](#install--run)
[![Swift 6](https://img.shields.io/badge/Swift-6%20Native-F05138?style=for-the-badge&logo=swift&logoColor=white)](#install--run)
[![GPLv3](https://img.shields.io/badge/License-GPLv3%20Free%20Forever-FFB000?style=for-the-badge)](LICENSE)
[![Release v0.3.0](https://img.shields.io/badge/Release-v0.3.0-6E56CF?style=for-the-badge&logo=github&logoColor=white)](https://github.com/xirtus/Doumi/releases/latest)

**A fast, calm, open-source alternative to Hazel — built natively in Swift 6 for macOS 14+.**

[Install & Run](#install--run) · [What's New in v0.3](#whats-new-in-v03) · [Preset Packs](#6-preset-packs-39-native-rules) · [CLI Reference](#cli-commands) · [2.0 Vision](../docs/DOUMI_2.0_VISION.md)

</div>

---

Doumi lives quietly in your top-right macOS menu bar (`LSUIElement` — **zero Dock icon**, **zero `⌘+Tab` clutter**). Your automation rules live in plain YAML (`~/.config/doumi/config.yaml`) that you can edit in the **Doumi Studio**, compose in plain English, version-control with Git, or share with anyone.

---

## See How Doumi Organizes Your Mac

<p align="center">
  <img src="../docs/assets/file-tree-flow.jpg" width="100%" alt="Messy Desktop and Downloads routed through Doumi into clean color-coded macOS folders" />
</p>

---

## What's New in v0.3

<p align="center">
  <img src="../docs/assets/v2-studio-concept.jpg" width="100%" alt="Doumi 2.0 Studio with Natural-Language Quick Rule bar and Preset Packs" />
</p>

- **🧭 Zero-Dock Menu Bar App (`LSUIElement`)** — Starts silently in the top-right menu bar. Open the Studio window on demand (`⌘,`); closing it (`⌘W`) returns cleanly to zero-window menu-bar mode.
- **✨ Natural-Language Quick Rules (`doumi add`)** — Write rules in plain English right in the Studio Quick Rule bar or terminal:
  ```bash
  doumi add "move pdfs containing invoice to Documents/Finance/{year}/ tag Finance"
  ```
- **🧪 Drop Zone Rule Tester (`doumi test`)** — Drag any file into the Studio Drop Zone (or run `doumi test <file>`) to see exactly which rule matches, why each condition passed or failed, and the exact resolved destination path before touching disk.
- **😴 Smart Snooze (`15m` / `1h` / `Until Tomorrow`)** — Need to drop temporary files on your Desktop during a screen-share or deep work session? Snooze watching for 15 minutes, 1 hour, or until tomorrow morning with automatic resume.
- **♻️ Config Hot-Reload** — Edit `~/.config/doumi/config.yaml` in VS Code, Neovim, or via Git pull and Doumi automatically reloads your watchers and rules in real time.
- **📦 6 One-Click Preset Packs (39 Native Rules)** — Curated, shallow macOS folder workflows with live folder-tree previews and automatic rule-priority ordering.
- **📑 Native `PDFKit` PDF Content Scanning** — Extract and match text inside PDFs (tax forms, invoices, receipts, contracts) natively using Apple's `PDFKit` — zero external tools required.
- **🏷️ Native Finder Tags, Color Labels & Metadata** — Native `NSURLTagNamesKey`, `NSURLLabelNumberKey`, Spotlight comments, Finder aliases, and reveal-in-Finder — zero Homebrew `tag` dependency.
- **↩️ 1-Click Undo & Batch Undo** — Undo any single move/rename right from the menu bar popover, or revert an entire batch run from the Activity log in one click.
- **🛡️ In-Progress Download Protection** — Automatically skips `.download`, `.crdownload`, `.part`, `.opdownload`, `.filepart`, `.tmp`, and Office lock files (`~$*`) until downloads finish cleanly.

---

## Hazel vs Doumi

| Capability | Hazel | Doumi |
|---|---|---|
| **Price & License** | $42 proprietary | **Free & open source (GNU GPL v3)** |
| **Menu Bar Experience** | Helper + Settings window | **Zero-dock `LSUIElement` menu bar + on-demand Studio** |
| **Rule Format** | Closed proprietary store | **Plain YAML (`~/.config/doumi/config.yaml`) + Hot-Reload** |
| **Natural-Language Rules** | ✗ | **✓ Studio Quick Rule bar + `doumi add "..."`** |
| **Drop Zone Rule Tester** | Preview pane | **✓ Drag-and-drop Studio Drop Zone + `doumi test <file>`** |
| **Starter Presets** | Manual setup | **✓ 6 Preset Packs (39 native rules) + `doumi init`** |
| **1-Click & Batch Undo** | ✗ | **✓ Menu bar 1-click Undo + Activity Batch Undo** |
| **Smart Snooze** | Manual pause | **✓ `15m` / `1h` / `Until Tomorrow` auto-resume** |
| **Version Control** | ✗ | **✓ `git add ~/.config/doumi/config.yaml`** |
| **Native macOS Actions** | ✓ | **✓ Native tags, color labels, Spotlight comments, aliases, `PDFKit` scan** |
| **In-Progress Guard** | ✓ | **✓ Built-in `ignore_in_progress: true`** |
| **Headless CLI & Daemon** | ✗ | **✓ Full `doumi` CLI + LaunchAgent (`doumi install`)** |

---

## 6 Preset Packs (39 Native Rules)

All presets follow a clean, predictable, shallow macOS directory layout that works smoothly in both Finder and Terminal:

| Pack ID | Pack Name | What It Automates | Key Destinations |
|---|---|---|---|
| `essentials` | **Clean Mac Essentials** *(Recommended)* | Zero-clutter Desktop screenshots & recordings, Downloads sorting by type, 14-day stale installer auto-trash | `~/Pictures/Screenshots/{year}/`, `~/Documents/Sorted/{year}/{month}/`, `~/Downloads/Installers/`, `~/Downloads/Archives/` |
| `finance` | **Finance & Paperless Office** | Native `PDFKit` scan for 1040/1099/W-2 tax forms, invoices/receipts, legal contracts, resumes, spreadsheets & mail attachments | `~/Documents/Finance/Taxes/{year}/`, `~/Documents/Finance/Receipts/{year}/`, `~/Documents/Legal/{year}/`, `~/Documents/Data/{year}/` |
| `developer` | **Developer Workspace** | Routes `github.com` downloads via Spotlight WhereFroms, organizes snippets, patches, crash logs, VM images, keys & flags dirty git repos | `~/Developer/Downloads/`, `~/Developer/Snippets/`, `~/Developer/Patches/`, `~/Developer/Logs/{year}-{month}/`, `~/Documents/Security/Keys/` |
| `creator` | **Creator & Media Studio** | Consolidates screenshots & screen recordings, sorts camera RAW files, Figma/Sketch/PSD/AI assets, fonts, 3D/CAD models & high-res stock | `~/Pictures/RAW/{year}/{month}/`, `~/Movies/Screen-Recordings/`, `~/Documents/Design/Assets/`, `~/Documents/Design/Fonts/`, `~/Documents/3D-Models/` |
| `hygiene` | **Zero-Clutter Hygiene** | Sweeps Desktop clutter after 3 days, auto-trashes 14-day installers, clears 0-byte files & empty folders, date-stamps generic names, alerts > 2 GB | `~/Documents/Inbox/From-Desktop/{year}-{month}/`, Trash (recoverable) |
| `work` | **Work & Collaboration Hub** | Routes Slack/Discord/Teams downloads, webmail attachments, Notion/Figma/Linear/GDocs exports, slide decks & spreadsheets | `~/Documents/Work/Chat-Files/{year}-{month}/`, `~/Documents/Work/Exports/{year}-{month}/`, `~/Documents/Presentations/{year}/` |

---

## Install & Run

### 1. Download Universal `.dmg` (Recommended)

Download `Doumi-0.3.0.dmg` from **[GitHub Releases](https://github.com/xirtus/Doumi/releases/latest)**, open it, and drag `Doumi.app` into `/Applications`.

### 2. One-Command Build & Run from Source

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/xirtus/Doumi.git
cd Doumi/Mac

# Builds native release Doumi.app (arm64 or x86_64) and launches it in the menu bar
./run.sh
```

Doumi immediately appears in the top-right menu bar with **no Dock icon**. Pass `./run.sh --no-build` to relaunch without rebuilding.

### 3. Install to `/Applications` + `doumi` CLI

```bash
./install.sh
```

Stops any running instance, installs `Doumi.app` into `/Applications/`, and symlinks the bundled CLI (`Contents/MacOS/doumi-cli`) to `/usr/local/bin/doumi` (or `~/.local/bin/doumi` if `/usr/local/bin` isn't writable).

### 4. Universal Release Build & DMG

```bash
./build-app.sh --universal   # Builds arm64 + x86_64 universal bundle + ad-hoc signs it
./make-dmg.sh                # Packages Doumi-0.3.0.dmg
```

### 5. Homebrew Cask

```bash
brew tap xirtus/doumi
brew install --cask doumi
```

---

## Quick Start

### Option A: Menu Bar & Doumi Studio

1. Launch `Doumi.app` — click the Doumi icon in your top-right menu bar.
2. Open **Doumi Studio** (`Open Doumi…` or `⌘,`).
3. Click **Install Pack** on **Clean Mac Essentials** (or type a plain-English rule in the **Quick Rule** bar).
4. Toggle **Preview Mode** in the menu bar to watch dry-run matches safely, then flip it off to let Doumi organize automatically.

### Option B: CLI Workflow

```bash
# 1. Browse built-in preset packs (or --all for all 39 individual presets)
doumi presets
doumi presets --all

# 2. Initialize ~/.config/doumi/config.yaml from one or more packs
doumi init
doumi init --pack essentials --pack finance --pack developer --force

# 3. Create a rule in natural language
doumi add "move pdfs containing invoice to Documents/Finance/{year}/ tag Finance"

# 4. Test any file against your rules without touching disk
doumi test ~/Downloads/Invoice_2026.pdf

# 5. Validate config syntax, regexes, sizes, durations & actions
doumi validate

# 6. Preview everything that would move
doumi run --dry-run

# 7. Apply once, watch live, or install LaunchAgent for login auto-start
doumi run
doumi watch
doumi install
```

---

## CLI Commands

```text
doumi init           Create ~/.config/doumi/config.yaml from one or more preset packs
doumi presets        List the 6 curated preset packs (pass --all for all 39 rules)
doumi add "<text>"   Create a rule from a plain-English Quick Rule expression
doumi test <file>    Test a file against your rules and preview exact match & destination
doumi watch          Watch directories and apply rules in the foreground (Ctrl+C to stop)
doumi run            One-shot: apply rules to existing files
doumi run --dry-run  Preview matching rules without making any changes
doumi validate       Check config file for syntax, regex, size, duration, and schema errors
doumi install        Install LaunchAgent to auto-start at login
doumi uninstall      Remove LaunchAgent
doumi --help         Show all commands and flags
doumi --version      Show version
```

---

## Config Format

See [examples/config.yaml](examples/config.yaml) for a complete, ready-to-use macOS file-tree starter config. Editing `~/.config/doumi/config.yaml` in any external editor triggers **automatic hot-reload** in the running menu bar app.

```yaml
global:
  dry_run: false
  log_level: info           # debug | info | warn | error
  ignore_in_progress: true  # skip .download, .crdownload, .part, .tmp partial downloads

watch:
  - name: Desktop Zero-Clutter
    path: ~/Desktop
    recursive: false        # set true to watch subdirectories too
    rules:

      - name: Sort Screenshots
        match: all          # all | any | none (default: all)
        stop: true          # stop evaluating later rules after match (default: true)
        conditions:
          - type: name
            starts_with: "Screenshot"
          - type: extension
            one_of: [png, jpg, jpeg, heic]
        actions:
          - type: add_tags
            message: "Screenshot"
          - type: move
            to: ~/Pictures/Screenshots/{year}-{month}/
            on_conflict: rename
```

---

## Condition Types

### `name` / `full_name` — match filename
```yaml
- type: name
  glob: "Screenshot*"       # shell glob (* and ?)
  not_glob: "._*"           # must NOT match this glob
  regex: "(?i)(invoice|receipt)"
  is: "untitled.txt"        # exact match
  contains: "invoice"
  starts_with: "2026"
  ends_with: "_final"
```

### `extension` — match file extension
```yaml
- type: extension
  is: pdf
  one_of: [jpg, jpeg, png, gif, webp, heic]
  not: tmp
  not_one_of: [dmg, pkg]
```

### `contents` — native text & `PDFKit` PDF content scanning
Reads plain text files and **natively extracts text from PDF documents** via Apple's `PDFKit` (no external tools required):
```yaml
- type: contents
  contains: "Form 1099"
  regex: "Invoice\\s+#\\d+"
  is_blank: false
```

### `size` — file size
```yaml
- type: size
  gt: 100mb     # greater than
  lt: 2gb       # less than
  gte: 1kb      # greater than or equal
  lte: 500mb    # less than or equal
# units: b kb mb gb tb
```

### `age` — file age
```yaml
- type: age
  older_than: 14d    # older than 14 days
  newer_than: 5s     # newer than 5 seconds
  basis: modified    # modified (default) | created | added | last_opened
# units: s m h d w mo y
```

### `kind` — file type
```yaml
- type: kind
  is: file           # file | directory | symlink | alias | package | screenshot | image | pdf | ...
```

### `tags` — macOS Finder tags
```yaml
- type: tags
  one_of: [Finance, Important]
```

### `source_url` — download origin (macOS WhereFroms)
```yaml
- type: source_url
  contains: "github.com"
```

### `script` — arbitrary shell condition
```yaml
- type: script
  run: "exiftool -q -q \"$DOUMI_FILE\" 2>/dev/null"
# Matches if command exits 0. Env vars: DOUMI_FILE, DOUMI_NAME, DOUMI_EXT
```

Additional conditions supported by the engine: `color_label`, `comment`, `locked`, `subfolder_depth`, `sub_item_count`, `current_time`, `any_file`, `passes_applescript`, `passes_javascript`.

---

## Action Types

### `move` / `copy`
```yaml
- type: move
  to: ~/Documents/Sorted/{year}/{month}/
  create_dirs: true           # create destination dirs (default: true)
  on_conflict: rename         # rename | skip | overwrite | error (default: rename)
```

### `rename`
```yaml
- type: rename
  to: "{date}_{name}.{ext}"
```

### `add_tags` / `remove_tags` — native macOS Finder tags (no external CLI needed)
```yaml
- type: add_tags
  message: "Finance, Tax"     # comma-separated tag names

- type: remove_tags
  message: "Inbox"
```

### `set_color_label` — native Finder color label
```yaml
- type: set_color_label
  message: "Blue"             # None, Gray, Green, Purple, Blue, Yellow, Red, Orange
```

### `add_comment` — native Spotlight Finder comment
```yaml
- type: add_comment
  message: "Filed automatically by Doumi from {domain}"
```

### `make_alias` — native Finder alias
```yaml
- type: make_alias
  to: ~/Desktop/
```

### `show_in_finder` — reveal file in Finder
```yaml
- type: show_in_finder
```

### `trash` / `delete`
```yaml
- type: trash    # moves to macOS Trash (recoverable)
- type: delete   # permanent delete
```

### `archive` / `unarchive`
```yaml
- type: archive
  to: ~/Downloads/Archives/
- type: unarchive
  to: ~/Downloads/Unpacked/
```

### `notify` — macOS notification
```yaml
- type: notify
  title: "Doumi"
  message: "Moved {filename} → {parent}"
```

### `run` — shell command
```yaml
- type: run
  command: "echo \"Processed $DOUMI_FILE\" >> ~/doumi.log"
# Template variables and env vars (DOUMI_FILE, DOUMI_NAME, DOUMI_EXT) are available
```

### `open` / `log`
```yaml
- type: open
  with: "Preview"             # optional app name; omit for default app

- type: log
  message: "Processed: {filename}"
```

Additional native actions: `toggle_extension`, `toggle_lock`, `import_music`, `import_photos`, `import_tv`, `run_javascript`, `run_automator`, `continue_matching`.

---

## Template Variables

Available in `to:`, `message:`, `title:`, and `command:`:

| Variable | Example / Description |
|---|---|
| `{filename}` | Full filename with extension (`Report.PDF`) |
| `{name}` / `{stem}` | Filename without extension (`Report`) |
| `{ext}` | Extension without leading dot (`PDF`) |
| `{ext_lower}` / `{ext_upper}` | Lowercase (`pdf`) or uppercase (`PDF`) extension |
| `{year}` | 4-digit year from modification date (`2026`) |
| `{month}` | 2-digit month (`04`) |
| `{month_name}` | Full English month name (`April`) |
| `{month_short}` | 3-letter month abbreviation (`Apr`) |
| `{quarter}` | Calendar quarter (`Q1`–`Q4`) |
| `{day}` | 2-digit day (`15`) |
| `{hour}` / `{minute}` | 2-digit time components |
| `{date}` | `YYYY-MM-DD` |
| `{time}` | `HH-MM-SS` |
| `{created_year}` / `{created_month}` / `{created_day}` / `{created_date}` | File creation date components |
| `{size}` | File size in bytes |
| `{kind}` | Smart file category (`Images`, `Videos`, `Audio`, `Documents`, `Spreadsheets`, `Presentations`, `Archives`, `Installers`, `Code`, `Design`, `Fonts`, `Ebooks`, `Other`) |
| `{parent}` | Parent folder name |
| `{domain}` | Download source domain from macOS Spotlight `WhereFroms` metadata (e.g., `github.com`) |

---

## Repository & License

Source: [https://github.com/xirtus/Doumi](https://github.com/xirtus/Doumi)

Licensed under **GNU GPL v3.0** — see [LICENSE](LICENSE).
