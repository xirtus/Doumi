# Doumi 도우미 (v0.2.0)

Open-source, **menu-bar-only** file automation app & CLI daemon for macOS 14+ — a fast, free alternative to Hazel.

Doumi lives quietly in your macOS menu bar (`LSUIElement` — **zero Dock icon**, **zero Cmd+Tab clutter**). Rules live in plain YAML files you can edit in the visual rule editor or any text editor, version-control with git, or share with anyone.

## Why Doumi?

| | Hazel | Doumi |
|---|---|---|
| Price | $42 | Free & open source (GPL v3) |
| Presence | Background helper + System Settings | Lightweight menu-bar app (zero Dock icon) + CLI |
| Rule format | Proprietary GUI | Plain YAML (`~/.config/doumi/config.yaml`) |
| Starter setups | Manual | One-click Preset Packs & `doumi init` |
| Version control | ✗ | ✓ (`git add config.yaml`) |
| Dry-run preview | Limited | ✓ `doumi run --dry-run` |
| Native macOS actions | ✓ | ✓ Native tags, color labels, aliases, Finder reveal, PDF scanning |
| In-progress protection | ✓ | ✓ `ignore_in_progress: true` skips partial downloads |
| Shell & scripting | Limited | Full shell, AppleScript, JXA, Automator |
| Headless / CLI | ✗ | ✓ Full `doumi` CLI + LaunchAgent |

## Install & Run

### 1. One-command build & run (fastest for local use)

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/xirtus/doumi.git
cd doumi/Mac

# Builds native release Doumi.app (arm64 or x86_64) and launches it in the menu bar
./run.sh
```

Doumi immediately appears in the top-right menu bar with **no Dock icon**. Pass `./run.sh --no-build` to relaunch without rebuilding.

### 2. Install to `/Applications` + `doumi` CLI

```bash
./install.sh
```

This stops any running instance, installs `Doumi.app` into `/Applications/`, and symlinks the bundled CLI (`Contents/MacOS/doumi-cli`) to `/usr/local/bin/doumi` (or `~/.local/bin/doumi` if `/usr/local/bin` isn't writable).

### 3. Universal release build & DMG

```bash
./build-app.sh --universal   # Builds arm64 + x86_64 universal bundle + ad-hoc signs it
./make-dmg.sh                # Packages Doumi-0.2.0.dmg
```

### 4. Homebrew Cask

```bash
brew tap xirtus/doumi
brew install --cask doumi
```

## Quick Start

### Option A: One-Click Preset Packs (Menu Bar App)

Launch `Doumi.app` and click the Doumi icon in your menu bar to open **Preset Packs** — apply curated rule packs (Desktop Zero-Clutter, Smart Downloads Triage, Finance & Receipts, Developer Workspace, and more) in a single click.

### Option B: CLI Setup

```bash
# 1. List available built-in presets
doumi presets

# 2. Initialize ~/.config/doumi/config.yaml from a preset (or starter config)
doumi init

# 3. Validate syntax
doumi validate

# 4. Preview what would move without touching any files
doumi run --dry-run

# 5. Apply once or watch continuously
doumi run
doumi watch

# 6. Auto-start daemon at login
doumi install
```

## CLI Commands

```text
doumi init           Create ~/.config/doumi/config.yaml (optionally from a preset pack)
doumi presets        List built-in rule preset packs
doumi watch          Watch directories and apply rules in the foreground (Ctrl+C to stop)
doumi run            One-shot: apply rules to existing files
doumi run --dry-run  Preview matching rules without making any changes
doumi validate       Check config file for syntax and schema errors
doumi install        Install LaunchAgent to auto-start at login
doumi uninstall      Remove LaunchAgent
doumi --help         Show all commands and flags
doumi --version      Show version
```

## Config Format

See [examples/config.yaml](examples/config.yaml) for a complete, ready-to-use macOS file-tree starter config.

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

### `contents` — native text & PDF content scanning
Reads plain text files and **natively extracts text from PDF documents** (via macOS PDFKit — no external tools required):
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
  basis: modified    # modified (default) | created
# units: s m h d w mo y
```

### `kind` — file type
```yaml
- type: kind
  is: file           # file | directory | symlink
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

Additional native actions: `add_comment`, `toggle_extension`, `toggle_lock`, `import_music`, `import_photos`, `import_tv`, `run_javascript`, `run_automator`, `continue_matching`.

## Template Variables

Available in `to:`, `message:`, `title:`, and `command:`:

| Variable | Example / Description |
|---|---|
| `{filename}` | Full filename with extension (`report.pdf`) |
| `{name}` / `{stem}` | Filename without extension (`report`) |
| `{ext}` | Extension without leading dot (`pdf`) |
| `{year}` | 4-digit year from modification date (`2026`) |
| `{month}` | 2-digit month (`04`) |
| `{month_name}` | Full month name (`April`) |
| `{quarter}` | Calendar quarter (`Q1`–`Q4`) |
| `{day}` | 2-digit day (`15`) |
| `{hour}` / `{minute}` | 2-digit time components |
| `{date}` | `YYYY-MM-DD` |
| `{time}` | `HH-MM-SS` |
| `{created_year}` etc. | Creation date (`{created_year}`, `{created_month}`, `{created_day}`, `{created_date}`) |
| `{size}` | File size in bytes |
| `{kind}` | File kind (`file`, `directory`, `symlink`) |
| `{parent}` | Parent folder name |
| `{domain}` | Download source domain (from macOS WhereFroms metadata, e.g. `github.com`) |

## Repository & License

Source: [https://github.com/xirtus/doumi](https://github.com/xirtus/doumi)

Licensed under **GNU GPL v3.0**.
