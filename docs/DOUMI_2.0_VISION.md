# Doumi 2.0 — Vision, Concept Art & Radical Simplification

> **Core Thesis:** Great desktop automation should feel invisible when it's working and effortless when you open it. Doumi 2.0 strips away the friction of traditional rule engines—replacing opaque settings panels and 12-click condition forms with a **zero-dock menu bar presence**, **plain-English Quick Rules**, a **drag-and-drop Rule Tester**, **6 one-click Preset Packs**, and **live-reloading plain YAML**.

---

## 1. Visual Concept Art & Product Surfaces

### Surface A — The Zero-Dock Menu Bar Popover (`LSUIElement`)

<p align="center">
  <img src="assets/hero-menubar.jpg" width="100%" alt="Doumi 2.0 zero-dock macOS menu bar popover with watched folders, recent activity with 1-click Undo, and Preview Mode" />
</p>

Doumi never occupies space in your Dock or `⌘+Tab` app switcher. Everything you need day-to-day lives in a calm, single-click popover:

- **Live status header:** Active indicator, watched folder count, and active rule count.
- **Watched folder pills:** Instant glance at `Desktop`, `Downloads`, `Documents`, and any custom watchers, with one-click Run and Smart Snooze (`15m`, `1h`, `Until Tomorrow`).
- **Recent Activity + 1-Click Undo:** Every automated move or rename appears inline with an instant **Undo** button and **Reveal in Finder** action.
- **Preview Mode toggle:** Flip into global dry-run mode anytime to observe what rules would do without touching disk.
- **On-Demand Studio (`Open Doumi…`):** Opens the full Doumi 2.0 Studio only when you want to add or tune workflows; closing it (`⌘W`) drops right back to zero-window menu-bar mode.

---

### Surface B — The Canonical macOS File-Tree Flow

<p align="center">
  <img src="assets/file-tree-flow.jpg" width="100%" alt="Keynote-style diagram of messy Desktop and Downloads flowing through Doumi into clean color-coded macOS folders" />
</p>

Most file organizers dump users onto a blank screen and ask them to invent a folder hierarchy from scratch. Doumi 2.0 ships with an opinionated, shallow, human-friendly macOS file tree where every file has one obvious home:

```text
~/
├── Desktop/                     (kept spotless — screenshots & stale files swept out)
├── Downloads/
│   ├── Installers/              (.dmg, .pkg, .iso → auto-trashed after 14 days)
│   └── Archives/{year}-{month}/ (.zip, .tar.gz, .7z, .rar)
├── Documents/
│   ├── Finance/
│   │   ├── Receipts/{year}/     (invoices & receipts · Finder tag: Finance)
│   │   └── Taxes/{year}/        (native PDFKit scan: W-2, 1099, 1040 · tag: Taxes)
│   ├── Legal/{year}/            (contracts & NDAs · tag: Legal)
│   ├── Sorted/{year}/{month}/   (general PDFs, docs, slides)
│   ├── Data/{year}/             (CSV, Excel, Parquet, SQLite)
│   ├── Design/{Assets,Fonts}/   (.fig, .sketch, .psd, .ai, .ttf, .otf)
│   └── Work/{Chat-Files,Exports}/{year}-{month}/
├── Pictures/
│   ├── Screenshots/{year}/{year}-{month}/
│   ├── Downloads/{year}/{month}/
│   └── RAW/{year}/{month}/
├── Movies/
│   ├── Screen-Recordings/{year}/{year}-{month}/
│   └── Downloads/{year}/
├── Music/Downloads/
└── Developer/
    ├── Downloads/               (github.com origin via Spotlight WhereFroms · tag: GitHub)
    ├── Snippets/
    ├── Patches/
    └── Logs/{year}-{month}/
```

---

### Surface C — Doumi 2.0 Studio

<p align="center">
  <img src="assets/v2-studio-concept.jpg" width="100%" alt="Doumi 2.0 Studio window showing the Natural-Language Quick Rule bar and 2x2 Preset Pack cards with folder-tree previews" />
</p>

When you open the Studio, two workflows sit front and center:

1. **Natural-Language Quick Rule Bar** at the top of the window — type a rule in plain English and watch it compile live into structured conditions, actions, and clean YAML before saving.
2. **Curated Preset Packs** in a clean 2×2 card gallery — each card previews the exact destination folder tree and installs with one click, automatically interleaving rule priorities so specific rules (like invoices or tax forms) always run before broad catch-alls.

---

## 2. The Six Pillars of Radical Simplification

### 1. Natural-Language Quick Rules (GUI + CLI)
Traditional rule builders force 8–15 clicks to say something trivial. Doumi 2.0 introduces a deterministic, zero-cloud natural-language parser shared across the Studio Quick Rule bar and `doumi add`:

```bash
doumi add "move pdfs containing invoice to Documents/Finance/{year}/ tag Finance"
doumi add "trash dmg files older than 14 days in Downloads/Installers"
doumi add "move images from github.com to Developer/Downloads/ color Blue"
```

No API keys, no network calls, no magic black box—every sentence compiles transparently into standard YAML you can inspect and refine in the visual editor.

### 2. Drop Zone Rule Tester (GUI + CLI)
Fear of misconfigured rules is the #1 reason people hesitate to automate their folders. Doumi 2.0 makes verification instantaneous:

- **In the Studio:** Drag any real file onto the **Drop Zone** to see which watcher and rule claims it, a condition-by-condition pass/fail breakdown, and the exact expanded destination path (`~/Documents/Finance/Receipts/2026/Invoice_2026.pdf`).
- **In the Terminal:** Run `doumi test ~/Downloads/Invoice_2026.pdf` to get the same dry-run diagnostic trace in milliseconds.

### 3. Calm Menu Bar, Smart Snooze & Reversibility
Automation should never fight you while you are working:

- **Smart Snooze:** Pause watching for **15 minutes**, **1 hour**, or **Until Tomorrow** right from the menu bar; Doumi automatically resumes when the timer expires.
- **1-Click Undo & Batch Undo:** Every move/rename emits a structured undo record. Revert a single file from the popover or undo an entire batch scan from the Activity view with one click.
- **Preview Mode:** Toggle dry-run globally from the menu bar to test new packs risk-free.

### 4. Plain YAML Single Source of Truth + Config Hot-Reload
`~/.config/doumi/config.yaml` is the canonical store for both the SwiftUI app and the `doumi` CLI:

- Edit in the visual editor, add via `doumi add`, or edit in Neovim/VS Code—**Config Hot-Reload** detects file changes and updates live FSEvents watchers immediately.
- Sync or back up your Mac's automation setup with standard `git` or dotfiles repos.

### 5. 6 One-Click Preset Packs (39 Native Rules)
Instead of a blank canvas, users choose from 6 battle-tested packs:

1. **Clean Mac Essentials** *(Recommended)* — Desktop screenshots/recordings + full Downloads triage + 14-day stale installer cleanup.
2. **Finance & Paperless Office** — Native `PDFKit` tax-form detection (W-2/1099/1040), receipts, contracts, career docs, spreadsheets, mail attachments.
3. **Developer Workspace** — GitHub origin routing, code snippets, diffs/patches, crash logs, VM disk images, certificates/keys, dirty Git repo tagging.
4. **Creator & Media Studio** — Consolidated screenshots & screen recordings, camera RAW, Figma/Sketch/PSD/AI assets, fonts, 3D/CAD models, high-res stock.
5. **Zero-Clutter Hygiene** — 3-day Desktop auto-sweep, 14-day installer auto-trash, 0-byte & empty folder cleanup, generic filename date-stamping, > 2 GB file alerts.
6. **Work & Collaboration Hub** — Slack/Discord/Teams routing, webmail attachments, Notion/Figma/Linear/Google workspace exports, slide decks & spreadsheets.

### 6. Native, Zero-Dependency macOS Engine
Doumi 2.0 eliminates fragile shell workarounds in favor of direct macOS system frameworks:

- **`PDFKit`** for native in-process PDF text extraction (bounded reads so giant files never OOM).
- **`NSURLTagNamesKey` & `NSURLLabelNumberKey`** for native Finder tags and color labels (zero external `tag` CLI required).
- **Spotlight `kMDItemWhereFroms`** for source-domain routing (`{domain}`, `source_url`).
- **Depth-safe FSEvents** (strictly honoring `recursive: false` to prevent infinite move loops) + built-in **in-progress download protection** (`.download`, `.crdownload`, `.part`, `.tmp`, `~$*`).

---

## 3. Architecture Overview

```mermaid
flowchart LR
    MB["Top-Right Menu Bar (LSUIElement · Zero Dock)"] --> POP["Calm Menu Bar Popover"]
    POP -->|"Quick Controls"| CTRL["Smart Snooze · Preview Mode · Run Now"]
    POP -->|"Live Feed"| ACT["Recent Activity + 1-Click / Batch Undo"]
    POP -->|"Open Studio (⌘,)"| STUDIO["Doumi 2.0 Studio"]
    STUDIO -->|"Quick Rule Bar"| NLP["Natural-Language Rule Parser"]
    STUDIO -->|"Drag & Drop"| TEST["Drop Zone Rule Tester"]
    STUDIO -->|"1-Click Install"| PACKS["6 Preset Packs (39 Rules)"]
    CLI["doumi CLI (init · presets · add · test · watch)"] --> YAML["~/.config/doumi/config.yaml (Hot-Reload)"]
    NLP --> YAML
    PACKS --> YAML
    YAML --> CORE["DoumiCore Swift 6 Engine (FSEvents · PDFKit · Native Finder APIs)"]
    TEST --> CORE
    CORE --> ACT
```

---

## 4. Roadmap Beyond 2.0

- **Signed & Notarized Universal Releases** — Frictionless Gatekeeper install via GitHub Releases and Homebrew Cask.
- **Cross-Platform YAML Unification** — Share the exact same `config.yaml` and Preset Pack library across macOS (Swift 6) and Linux/BSD/Windows (Rust).
- **Dotfiles & iCloud Sync Helpers** — One-command rule backup and multi-Mac sync while respecting per-machine folder overrides.
- **Visual Rule Diffing** — Preview exact before/after YAML changes when updating Preset Packs or editing rules.
