<div align="center">

<p>
  <img src="docs/assets/hero-menubar.jpg" width="100%" alt="Doumi 2.0 running silently in the macOS menu bar with zero Dock icon, live activity feed, 1-click Undo, and Preview Mode" />
</p>

# Doumi 도우미

### Zero-dock macOS menu bar & cross-platform file automation. Plain YAML rules. One-click Preset Packs. 100% open source.

[![macOS](https://img.shields.io/badge/macOS-Swift%206%20Universal-147EFB?style=for-the-badge&logo=apple&logoColor=white)](#macos)
[![Linux](https://img.shields.io/badge/Linux-Rust%20AppImage-2EA44F?style=for-the-badge&logo=linux&logoColor=white)](#linux)
[![Windows](https://img.shields.io/badge/Windows-Rust%20MSVC-0078D6?style=for-the-badge&logo=windows&logoColor=white)](#windows)
[![BSD](https://img.shields.io/badge/BSD-Rust%20Port-AB2B28?style=for-the-badge&logo=freebsd&logoColor=white)](#freebsd)
[![GPLv3 Free Forever](https://img.shields.io/badge/GPLv3-Free%20Forever-FFB000?style=for-the-badge)](Mac/LICENSE)
[![Latest Release](https://img.shields.io/badge/Release-v0.3.0-6E56CF?style=for-the-badge&logo=github&logoColor=white)](https://github.com/xirtus/Doumi/releases/latest)

**Rules you can read. Automation you can trust. A cleaner home folder without a closed, proprietary rules box.**

[macOS Quick Install](#macos) · [macOS Docs](Mac/README.md) · [Doumi 2.0 Vision](docs/DOUMI_2.0_VISION.md) · [Linux / BSD / Windows](#linux)

</div>

---

**Doumi** watches your folders and automatically files, renames, tags, archives, or runs scripts on incoming files — a fast, modern, open-source alternative to Hazel.

- **macOS (`Mac/`):** Native **Swift 6** zero-dock menu bar app (`LSUIElement`) + full `doumi` CLI, native Finder tags & labels, `PDFKit` content scanning, natural-language quick rules, and 6 one-click Preset Packs.
- **Linux, FreeBSD & Windows:** Native **Rust** real-time daemon (`inotify` / `kqueue` / `ReadDirectoryChangesW`), cron scheduler, GTK4 GUI, and CLI.

---

## See How Doumi Organizes Your Mac

<p align="center">
  <img src="docs/assets/file-tree-flow.jpg" width="100%" alt="Messy Desktop and Downloads automatically routed through Doumi into clean color-coded macOS folders" />
</p>

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🧭 Zero Dock Icon</h3>
      Lives silently in your top-right menu bar (<code>LSUIElement</code>) with zero Dock or <code>⌘+Tab</code> clutter — opens the Settings & Rules Studio only when you want it.
    </td>
    <td width="50%" valign="top">
      <h3>✨ Natural-Language Quick Rules</h3>
      Skip clicking through nested dropdowns. Type plain English like <code>"move pdfs containing invoice to Documents/Finance/{year}/ tag Finance"</code> in the Studio or CLI.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>📦 6 One-Click Preset Packs (39 Native Rules)</h3>
      Install curated, shallow macOS folder workflows in one click: <strong>Clean Mac Essentials</strong>, <strong>Finance &amp; Paperless</strong>, <strong>Developer</strong>, <strong>Creator &amp; Media</strong>, <strong>Zero-Clutter Hygiene</strong>, and <strong>Work Hub</strong>.
    </td>
    <td width="50%" valign="top">
      <h3>🧪 Drop Zone Rule Tester &amp; 1-Click Undo</h3>
      Drag any file onto the tester to preview its exact rule match and destination before anything moves — and undo any single move or entire batch in one click.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🍎 Native macOS Engine</h3>
      Zero third-party dependencies: native Finder tags, color labels, Spotlight comments, <code>PDFKit</code> PDF text scanning, in-progress download protection, live config hot-reload, and Smart Snooze (<code>15m</code> / <code>1h</code> / <code>Until Tomorrow</code>).
    </td>
    <td width="50%" valign="top">
      <h3>📄 Plain YAML &amp; Headless CLI</h3>
      Every rule lives in human-readable <code>~/.config/doumi/config.yaml</code>. Version-control with Git, edit in Neovim or VS Code with instant hot-reload, or automate via <code>doumi</code> CLI + LaunchAgent.
    </td>
  </tr>
</table>

---

## Doumi Studio (v0.3.0)

<p align="center">
  <img src="docs/assets/v2-studio-concept.jpg" width="100%" alt="Doumi 2.0 Studio featuring the Natural-Language Quick Rule bar and Preset Pack cards with folder-tree previews" />
</p>

Open the **Doumi Studio** anytime from the menu bar to type a natural-language Quick Rule, install a Preset Pack with live folder-tree previews, test files in the Drop Zone, or inspect and undo recent activity. Close the window (`⌘W`) and Doumi stays quietly watching in the top-right menu bar.

> Explore the full design philosophy and visual architecture in [docs/DOUMI_2.0_VISION.md](docs/DOUMI_2.0_VISION.md) and the complete macOS guide in [Mac/README.md](Mac/README.md).

---

<a id="macos"></a>

## 🍎 macOS Quick Install (v0.3.0)

### Option 1: Download Universal `.dmg` (Apple Silicon + Intel)

Grab `Doumi-0.3.0.dmg` from **[GitHub Releases](https://github.com/xirtus/Doumi/releases/latest)**, open it, and drag **Doumi.app** to `/Applications`.

### Option 2: One-Command Build & Run from Source

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/xirtus/Doumi.git
cd Doumi/Mac

# Build native release Doumi.app and launch directly into the menu bar
./run.sh

# Or install Doumi.app into /Applications and link the `doumi` CLI
./install.sh
```

### Fast CLI Workflow (`doumi`)

```bash
# Browse the 6 Preset Packs (39 native rules)
doumi presets

# Initialize ~/.config/doumi/config.yaml with Clean Mac Essentials
doumi init

# Add a rule in plain English
doumi add "move pdfs containing invoice to Documents/Finance/{year}/ tag Finance"

# Test what rule would match any file without moving it
doumi test ~/Downloads/Invoice_2026.pdf

# Preview all pending actions, then run or watch continuously
doumi run --dry-run
doumi watch
```

See **[Mac/README.md](Mac/README.md)** for full macOS documentation, Hazel vs Doumi comparison, condition/action reference, template variables, and LaunchAgent setup.

---

<a id="linux"></a>

## Linux, FreeBSD & Windows Installation

The cross-platform Rust engine powers Linux, FreeBSD, NetBSD, OpenBSD, DragonFly BSD, and Windows with real-time watching (`inotify` / `kqueue` / `ReadDirectoryChangesW`), cron scheduling, GTK4 GUI, and CLI.

### 🐧 Debian / Ubuntu / Mint / Pop!_OS

```bash
# 1. Add the Doumi repository (one-time)
curl -fsSL https://xirtus.github.io/doumi/debian/gpg.key | \
  sudo gpg --dearmor -o /usr/share/keyrings/doumi-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/doumi-archive-keyring.gpg] \
  https://xirtus.github.io/doumi/debian stable main" | \
  sudo tee /etc/apt/sources.list.d/doumi.list

# 2. Install
sudo apt update
sudo apt install doumi
```

Once the repo is added, **future updates arrive with your normal system updates.**

#### Alternative: grab the `.deb` directly from GitHub Releases

```bash
curl -LO https://github.com/xirtus/Doumi/releases/latest/download/doumi_amd64.deb
sudo apt install ./doumi_amd64.deb
```

### 🎩 Arch Linux / Manjaro / EndeavourOS

```bash
# From the AUR (recommended)
yay -S doumi
# or
paru -S doumi
```

Or add the custom repo for direct `pacman -S doumi`:

```bash
curl -fsSL https://xirtus.github.io/doumi/arch/gpg.key | sudo pacman-key --add -
sudo pacman-key --lsign-key doumi@example.com
echo -e "\n[doumi]\nServer = https://xirtus.github.io/doumi/arch/\n" | sudo tee -a /etc/pacman.conf
sudo pacman -Syu doumi
```

### 🐳 Build from source (Rust)

```bash
git clone https://github.com/xirtus/Doumi.git
cd Doumi
cargo build --release
./target/release/doumi --help
```

**Build deps:** `cargo rustc gtk4 libadwaita`

<a id="freebsd"></a>

### 😈 FreeBSD

#### From ports (recommended)

```bash
cd /usr/ports/sysutils/doumi
make install clean
```

Or use `pkg` once the package is available:

```bash
pkg install doumi
```

#### Quick install script

```bash
git clone https://github.com/xirtus/Doumi.git
cd Doumi
./install-bsd.sh
```

#### rc.d service

```bash
# Start the daemon
service doumid start

# Auto-start on boot
sysrc doumid_enable=YES

# Optional: run in dry-run mode
sysrc doumid_dry_run=YES
```

<a id="windows"></a>

### 🪟 Windows

**Pre-built:** Download `doumi-windows-v*.zip` from
**[GitHub Releases](https://github.com/xirtus/Doumi/releases/latest)**,
extract, and run `install.ps1`.

**From source:**

```powershell
git clone https://github.com/xirtus/Doumi.git
cd Doumi\Windows
.\build.ps1
.\install.ps1
```

**Requires:** Rust with MSVC toolchain. See [Windows/README.md](Windows/README.md)
for detailed instructions, service setup, and GUI notes.

### 😈 NetBSD / OpenBSD / DragonFly BSD

Build from source with `cargo build --release`. See `packaging/freebsd/`
for service script templates and adapt to your system's init system.
The `install-bsd.sh` script provides a guided setup.

---

## Publishing your own repo (maintainers)

If you forked Doumi, here's how to publish your own packages and releases:

### 1. Push to GitHub and enable Pages

Create a repo named `doumi` on GitHub, push this code to `main`, then:

> **Settings → Pages → Source:** `GitHub Actions` *(or `Deploy from a branch → gh-pages → / (root)`)*

### 2. (Optional) Sign packages with GPG

```bash
./packaging/setup-repo.sh
```

This generates a GPG key and prints the secrets to paste into:
**Settings → Secrets and variables → Actions → New repository secret**

- `APT_GPG_PRIVATE_KEY` — for automatic `Release` signing
- `APT_GPG_PUBLIC_KEY` — for the `gpg.key` that users download

*If you skip this step, the apt repo works unsigned (users just get a warning).*

### 3. Cut a release

```bash
git tag v0.3.0
git push --tags
```

The `release.yml` workflow builds the `.deb` and Arch package, publishes them to
**GitHub Releases**, and deploys apt + Arch repositories to **GitHub Pages**.

### 4. Submit to AUR (optional)

Copy `packaging/arch/PKGBUILD` and `packaging/arch/doumi.install` to a new AUR
submission. Once accepted, `yay -S doumi` will work for all Arch users.

---

## Quick start (Linux / BSD / Windows)

```bash
# Fire up the background daemon
doumi daemon start

# Create your first rule — sort Downloads by file kind
doumi rules add "Sort Downloads" -f ~/Downloads

# Edit it
doumi rules edit <rule-id>

# Or use the visual editor
doumi gui

# Everything that happens is logged
doumi logs

# Auto-start daemon on login
systemctl --user enable --now doumi

# On BSD:
service doumid start
```

---

## How rules work

A rule says: **if** a file matching certain conditions appears in a folder,
**then** perform actions on it.

```text
Rule: "Archive old PDFs"

  Watch:    ~/Downloads
  Trigger:  file added · every Sunday at 3am

  IF  (all of)
      ├─ File extension  is  pdf
      ├─ Date added      is older than  4 weeks
      └─ Size            is greater than  1 MB

  THEN
      ├─ Move to  ~/Archive/PDF/{year}/{month}
      └─ Notify   "Archived {name}"
```

- On **macOS**, rules live in plain YAML at `~/.config/doumi/config.yaml` with live hot-reload and a visual Studio editor.
- On **Linux / BSD / Windows**, rule files live as plain JSON in `~/.config/doumi/rules/`, with a Hazel-like GTK4 visual editor so you never need to touch JSON.

### Available conditions

| Category | Conditions |
|---|---|
| **Name** | `is`, `contains`, `starts_with`, `ends_with`, `matches` (regex) |
| **Extension** | `is_one_of`, `is_not_one_of` |
| **Date** | `added`, `created`, `modified` — `is_before`, `is_after`, `is_in_the_last` |
| **Size** | `greater_than`, `less_than` |
| **Kind** | `is_one_of` (`document`, `image`, `video`, `audio`, `archive`, `code`) |
| **Group** | `all`, `any`, `none` — nest conditions arbitrarily |

*(macOS adds native `contents` with `PDFKit`, `tags`, `color_label`, `comment`, `source_url`, `locked`, `subfolder_depth`, `sub_item_count`, `current_time`, `script`, AppleScript, and JXA — see [Mac/README.md](Mac/README.md).)*

### Available actions

| Action | Description |
|---|---|
| **move** | Move file to a destination with template variables |
| **copy** | Copy file to a destination |
| **rename** | Rename using template patterns |
| **trash** | Send file to trash |
| **delete** | Permanently delete |
| **notify** | Send desktop notification |
| **run** | Execute a shell command |
| **archive** | Compress into `.zip` / `.tar.gz` / `.tar.bz2` |
| **set_xattr** | Set extended file attributes |
| **tag** | Add a virtual tag (or native Finder tag on macOS) |

**Template variables:** `{name}` `{ext}` `{kind}` `{year}` `{month}` `{day}` `{date}` `{uuid}` `{basename}` `{size}` *(plus `{month_name}`, `{month_short}`, `{quarter}`, `{domain}`, `{parent}`, `{created_*}` on macOS)*

---

## Architecture

```text
┌─────────────┐     IPC (Unix socket)      ┌──────────────┐
│  doumi CLI  │◄──────────────────────────►│   doumid     │
│  ─────────  │   status, reload, logs,    │   ────────   │
│  rules add  │   preview, run             │   inotify /  │
│  rules list │                            │   kqueue     │
│  daemon *   │                            │   cron       │
│  logs       │                            │   engine     │
│  config     │                            │   sqlite db  │
└──────┬──────┘                                   │
       │ launches                                 │
       ▼                                          ▼
┌──────────────┐                         ┌────────────────┐
│  doumi-gui   │                         │  ~/.config/    │
│  ─────────   │                         │    doumi/      │
│  GTK4 +      │                         │    ├─ rules/   │
│  libadwaita  │                         │    ├─ db.sqlite│
│  rule editor │                         │    └─ config   │
└──────────────┘                         └────────────────┘
```

- **doumi** — CLI; talks to daemon over Unix socket (Linux/BSD) or local TCP (Windows), edits rule files
- **doumid** — background daemon; watches files (`inotify` on Linux, `kqueue` on BSD, `ReadDirectoryChangesW` on Windows), evaluates rules, executes actions
- **doumi-gui** — GTK4 visual rule editor
- **doumi-core** — shared Rust library: rule engine, conditions, actions, config loading
- **Mac/** — native Swift 6 menu-bar app (`DoumiApp`), core engine (`DoumiCore`), and CLI (`doumi`) using FSEvents, `PDFKit`, and native macOS metadata APIs

---

## Safety

Doumi refuses to touch:

- System directories (`/bin`, `/boot`, `/dev`, `/etc`, `/lib*`, `/proc`, `/run`,
  `/sbin`, `/sys`, `/tmp`, `/usr`, `/var`)
- Project roots (directories containing `.git`, `Cargo.toml`, `package.json`,
  `Makefile`, `CMakeLists.txt`, `pom.xml`, `setup.py`)
- Files with multiple hardlinks
- Symlinks pointing outside the watched folder
- Hidden files / dot-prefixed entries (configurable)
- Partial/in-progress browser downloads (`.download`, `.crdownload`, `.part`, `.tmp`) on macOS

Use `--dry-run` (or **Preview Mode** in the macOS menu bar) to preview without touching files.

---

## Configuration (Linux / BSD / Windows)

`~/.config/doumi/config.json`:

```json
{
  "ipc_socket": "~/.local/share/doumi/doumi.sock",
  "rules_dir": "~/.config/doumi/rules",
  "db_path": "~/.local/share/doumi/events.db",
  "safety": {
    "protect_home_dir": true,
    "protect_system_dirs": true,
    "protect_project_roots": true,
    "protect_multiple_hardlinks": true,
    "protect_symlinks_external": true,
    "protect_hidden_files": true
  }
}
```

*(On macOS, configuration lives in `~/.config/doumi/config.yaml` — see [Mac/examples/config.yaml](Mac/examples/config.yaml).)*

---

## Contributing

```bash
# Rust workspace (Linux / BSD / Windows)
cargo test
cargo fmt -- --check
cargo clippy -- -D warnings

# Swift 6 package (macOS)
cd Mac && swift test
```

Issues and PRs welcome.

---

## License

- **macOS (`Mac/`):** GNU GPL v3.0 — see [Mac/LICENSE](Mac/LICENSE).
- **Linux / BSD / Windows (Rust workspace):** MIT — see [LICENSE](LICENSE).
