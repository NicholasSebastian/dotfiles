<div align="center">

# 🏠 dotfiles

**My PikaOS + Hyprland + Noctalia desktop, managed with [chezmoi](https://www.chezmoi.io/), plus a modular post-install setup script.**

![PikaOS](https://img.shields.io/badge/PikaOS-Hyprland-1793d1?style=flat-square)
![Noctalia](https://img.shields.io/badge/shell-Noctalia-a6e3a1?style=flat-square)
![chezmoi](https://img.shields.io/badge/managed%20with-chezmoi-4b8bbe?style=flat-square)
![Bash](https://img.shields.io/badge/setup-bash-4eaa25?style=flat-square&logo=gnubash&logoColor=white)

</div>

> [!NOTE]
> These are my personal dotfiles, built for **my own machines and my own taste**. You're
> free to use, fork, or borrow anything from here, but nothing is guaranteed to work outside
> my setup. Read before you run.

> [!IMPORTANT]
> **About the setup script:** `setup/` is vibe coded, written with AI coding agents. It is
> _not_ a one-shot dump, though: it has been built up incrementally, painstakingly
> reviewed and maintained over many iterations, and mixed with plenty of manual touch-ups.

## Contents

- [What's inside](#whats-inside)
- [Quick start (fresh install)](#quick-start-fresh-install)
- [Dotfiles only](#dotfiles-only)
- [The setup script](#the-setup-script)
- [Modules](#modules)
- [Configuration](#configuration)
- [Per-machine templates](#per-machine-templates)
- [Theming](#theming)
- [Repository layout](#repository-layout)
- [Hermes Agent](#hermes-agent)
- [Roadmap](#roadmap)

## What's inside

| Area       | What                                                                                                                        |
| ---------- | --------------------------------------------------------------------------------------------------------------------------- |
| Desktop    | [Hyprland](https://hyprland.org/) (Lua config) with the [Noctalia](https://docs.noctalia.dev/) shell, bar, dock and greeter |
| Terminal   | Ghostty, tmux, zsh / bash, Starship                                                                                         |
| Editors    | Neovim, Zed                                                                                                                 |
| CLI tools  | bat, btop, yazi, fastfetch                                                                                                  |
| Apps       | Zathura, Vesktop, Spicetify (Spotify)                                                                                       |
| Theming    | GTK 3/4, Qt6 (qt6ct), all coloured from Noctalia's palette                                                                  |
| AI agents  | Claude Code and Oh My Pi settings, shared agent skills in `~/.agents/skills`                                                |
| Wallpapers | `~/wallpapers` (Noctalia's wallpaper folder)                                                                                |
| Setup      | `setup/`: modular post-install script for PikaOS                                                                            |

## Quick start (fresh install)

Target: a fresh **PikaOS (Hyprland edition)** install.

```bash
# 1. Update the system first
pikman upgrade

# 2. Clone straight into chezmoi's source directory
git clone https://github.com/NicholasSebastian/dotfiles.git ~/.local/share/chezmoi

# 3. Run the setup script as your normal user (not root; it uses sudo where needed)
bash ~/.local/share/chezmoi/setup/executable_setup.sh
```

A checklist opens, one page per category (System, Development, AI, Apps, ...), with the
default items ticked; a review page at the end shows what will run. The `dotfiles` module installs chezmoi
and applies this repo. Files it would overwrite are backed up first as
`FILE.setup-bak.<timestamp>`. A summary at the end lists anything that still needs a reboot
or a manual step.

> [!TIP]
> Try `--dry-run` first: it shows what would happen with no sudo, no network and no changes.

## Dotfiles only

Don't want the setup script? Use chezmoi on its own:

```bash
chezmoi init --apply NicholasSebastian/dotfiles
```

Day to day:

```bash
chezmoi edit ~/.config/hypr/keybinds.lua   # edit the source copy
chezmoi diff                               # preview changes
chezmoi apply                              # write them to $HOME
chezmoi update                             # pull + apply
```

## The setup script

Once the dotfiles are applied, the script also lives at `~/setup/setup.sh`.

```text
setup.sh [options] [module|module.item...]

  (no options)      tick what to install on a few checklist pages (defaults pre-ticked;
                    Tab ticks, Enter next page, Ctrl-B back, Esc quits)
  --all             every module with its on and off items ('alt' items only when named)
  --only a,b        only these, plus what they need: a module name runs its on/off items,
                    module.item (e.g. ai.claude) one item
  --skip a,b        leave these out (module or module.item); items that need them are left out too
  --yes, -y         no menu: run the 'on' items (or the --only/--all ones)
  --force           don't ask before risky modules
  --dry-run         show what would happen; no sudo, no network, no changes
  --list            list modules, their items (on/off/alt) and what each needs
  -h, --help        help
```

Examples:

```bash
./setup.sh --list                       # every module and item
./setup.sh --only dev,ai                # these modules' on/off items (plus what they need)
./setup.sh --only ai.claude,apps.spotify   # single items
./setup.sh --only ai.open_webui         # an 'alt' item, pulls in dev.docker and ai.ollama
./setup.sh noctalia_greeter             # bare names work like --only
./setup.sh -y --skip games,dev.idea     # defaults, no menu, without games or IntelliJ
```

- Each module offers **items**: one per app or tool, with tightly coupled things kept together
  (`ai.claude` is Claude Code + Claude Desktop). Items are `on` (ticked by default), `off`
  (unticked; run by `--all` or a bare module name) or `alt` (alternatives; only when ticked or
  named). Unticking an item never uninstalls anything.
- Modules are idempotent: re-running one is the usual way to update or finish it.
- Risky modules (⚠️ below) ask for confirmation unless `--force` is given. `cleanup` always asks.
- Logs go to `~/.local/state/setup/`.

## Modules

Each module is a file in `setup/modules/NN-<id>.sh`; its items are declared in `MODULE_ITEMS`
at the top (`./setup.sh --list` shows them all). ✅ = the module has items ticked by default.

| Module                | Default | Description                                                                                                                                                                                                                                               |
| --------------------- | :-----: | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `base`                |   ✅    | Core packages, Flatpak + Flathub, archive formats, firmware updates, rclone                                                                                                                                                                               |
| `clock` ⚠️            |         | Hardware clock in local time (dual-boot with Windows)                                                                                                                                                                                                     |
| `snapshots`           |   ✅    | Timeshift snapshots + ufw firewall                                                                                                                                                                                                                        |
| `secure_boot` ⚠️      |         | Sign kernel + rEFInd with your own keys (sbctl), per the PikaOS wiki                                                                                                                                                                                      |
| `runtimes`            |   ✅    | C/C++, mise (Node, Go, Bun, Python, uv), Java (Temurin), Rust, .NET                                                                                                                                                                                       |
| `shell`               |   ✅    | zsh + plugins, Starship, modern CLI tools, fastfetch, lazygit, lazydocker                                                                                                                                                                                 |
| `hyprland`            |   ✅    | What Otter/PikaOS don't ship: image viewer, audio mixer, media keys, clipboard CLI                                                                                                                                                                        |
| `noctalia` ⚠️         |   ✅    | Switch the desktop shell to Noctalia + GTK/Qt theming                                                                                                                                                                                                     |
| `noctalia_greeter` ⚠️ |   ✅    | Noctalia Greeter (greetd) login screen, synced to Noctalia's look                                                                                                                                                                                         |
| `laptop`              |         | ASUS ROG tools (asusctl, ROG Control Center, supergfxctl), OpenLogi                                                                                                                                                                                       |
| `fonts`               |   ✅    | JetBrains Mono + Iosevka Nerd Fonts, Noto, emoji, CJK, Microsoft core fonts                                                                                                                                                                               |
| `input_method`        |         | Fcitx5 for typing Chinese/Japanese                                                                                                                                                                                                                        |
| `dev`                 |   ✅    | Docker, GitHub CLI, Bruno, Beekeeper, pnpm + Oxc, Zed, Neovim, JetBrains IDEs, etc.                                                                                                                                                                       |
| `ai`                  |   ✅    | Claude Code (CLI + Desktop), Oh My Pi, Herdr (TUI + Desktop), graphify, Hermes Agent (Docker sandbox, profiles, Mnemosyne), Ollama (+ optional Open WebUI), ComfyUI (CLI + Desktop), Upscayl; optional Codex (CLI + ChatGPT app), Antigravity (app + CLI) |
| `apps`                |   ✅    | Brave + Chrome, Bitwarden, Obsidian, LocalSend, Discord, Telegram, Spotify, Affinity, etc.                                                                                                                                                                |
| `photogimp`           |   ✅    | PhotoGIMP patch for GIMP (open and close GIMP once first)                                                                                                                                                                                                 |
| `games`               |   ✅    | Minecraft (official, CurseForge, Modrinth) + emulators                                                                                                                                                                                                    |
| `gamedev`             |   ✅    | Godot (C#/.NET), Blender, Tiled, Audacity, Aseprite (built from source)                                                                                                                                                                                   |
| `kvm` ⚠️              |   ✅    | KVM/QEMU + libvirt + virt-manager, UEFI + TPM for Windows 11, virtio drivers                                                                                                                                                                              |
| `looking_glass`       |         | Build the Looking Glass client (needs a second GPU + passthrough)                                                                                                                                                                                         |
| `dotfiles`            |   ✅    | Apply these dotfiles with chezmoi, then hook Noctalia's colours into apps                                                                                                                                                                                 |
| `personal`            |         | My taste: default apps, zsh as login shell, git and keyring settings, reminders                                                                                                                                                                           |
| `drives` ⚠️           |   ✅    | Choose drives to mount at boot (`/etc/fstab`, `/mnt/<label>`)                                                                                                                                                                                             |
| `plymouth`            |         | Boot splash: adi1090x "splash" Plymouth theme                                                                                                                                                                                                             |
| `refind` ⚠️           |         | rEFInd boot menu: config, kernel options and rEFInd-lite theme                                                                                                                                                                                            |
| `cleanup` ⚠️          |   ✅    | Offer to remove duplicates: Otter leftovers, extra file managers, Chromium, GNOME leftovers                                                                                                                                                               |

## Configuration

Defaults live in [`setup/config.sh`](setup/config.sh). Any of them can be overridden for a
single run from the environment:

```bash
AI_DIR=/data/AI ./setup.sh --only ai.comfyui
```

What used to be toggles here are now items: `ai.open_webui`, `personal.login_shell`
(zsh as login shell) and `personal.greeting` (fastfetch when a terminal opens).

| Variable        |        Default         | Meaning                                       |
| --------------- | :--------------------: | --------------------------------------------- |
| `JAVA_VERSION`  |          `27`          | Temurin major version (falls back to OpenJDK) |
| `DOTFILES_REPO` |       this repo        | Repo `dotfiles` clones on a new machine       |
| `AI_DIR`        |         `~/AI`         | ComfyUI workspace                             |
| `APPS_DIR`      |    `~/Applications`    | AppImages                                     |
| `SRC_DIR`       |        `~/src`         | Source builds (Aseprite)                      |
| `VM_DIR`        |        `~/VMs`         | virtio driver ISO                             |
| `LOG_DIR`       | `~/.local/state/setup` | Run logs                                      |

## Per-machine templates

Monitor layout, Noctalia bar and dock differ per machine. chezmoi picks the file named after
the machine's hostname and falls back to `default`:

```text
.chezmoitemplates/
├── hypr-monitors/   default.lua   nicholas-pc.lua
├── noctalia-bar/    default.toml  nicholas-pc.toml
└── noctalia-dock/   default.toml  nicholas-pc.toml
```

New machine: copy `default.*` to `<hostname>.*` in each folder and adjust it.

## Theming

Colours come from Noctalia's palette (generated from the wallpaper). Noctalia renders theme
files for Ghostty, tmux, Neovim, Zed, bat, btop, yazi, Zathura, GTK, Qt, Vesktop, Spicetify,
fastfetch, Claude Code and Oh My Pi on every palette change. Those generated files are listed
in [`.chezmoiignore`](.chezmoiignore) so chezmoi never fights over them. The `dotfiles`
module also selects the Noctalia theme in apps that need a setting for it.

## Repository layout

```text
.
├── dot_config/          → ~/.config (hypr, noctalia, ghostty, nvim, zed, tmux, …)
├── dot_zshrc, dot_bashrc
├── dot_claude/          → ~/.claude (Claude Code settings)
├── dot_omp/             → ~/.omp (Oh My Pi config)
├── dot_agents/skills/   → ~/.agents/skills (agent skills)
├── wallpapers/          → ~/wallpapers
├── .chezmoitemplates/   per-machine templates
└── setup/
    ├── executable_setup.sh   entry point
    ├── config.sh             settings
    ├── lib/                  shared helpers (packages, GitHub releases, env)
    ├── modules/              one file per module
    └── files/                assets (Plymouth theme, rEFInd theme, greeter)
```

## Hermes Agent

The `ai` module sets up [Hermes Agent](https://hermes-agent.nousresearch.com/). `~/.hermes` isn't managed by chezmoi:

- **Sandbox:** the terminal runs in Docker and starts in the sandbox's own home, `/root`. Of your files it
  sees `~/hermes-workspace`, mounted at the same path it has on the host (e.g. `/home/<you>/hermes-workspace`),
  so the file paths the agent reports there open on your machine; each `SOUL.md` tells it to save files there.
  Hermes adds its own read-only skill and cache mounts from `~/.hermes` at `/root/.hermes`. The default
  profile's sandbox also mounts all of `~/.hermes` read-write at its host path, so the agent can edit its own
  configuration. Hermes' read-only mounts only cover `/root/.hermes`, so through this path skills, caches
  and the rest are writable too. That includes `.env`, `auth.json` and every profile's files, and a changed
  `terminal.docker_volumes` or `terminal.backend` takes effect on the next sandbox start, so for the
  default profile the sandbox is not a security boundary. The named profiles don't get this mount.
  `config.yaml` and the profiles live only in `~/.hermes`.
- **Vault:** `~/hermes-workspace/vault` is an Obsidian vault and its own git repo; chezmoi doesn't manage it.
  The agent sees `read-only/` read-only and `private/` as an empty folder (an empty
  `~/.local/share/hermes/vault-private-mask` is mounted over it). Its `.git` stays visible to the agent, so
  anything committed under `private/` can be read from git history.
- **Profiles:** `bot-boss`, `researcher` and `librarian`, defined by their `config.yaml` and `SOUL.md` in
  `~/.hermes/profiles/`. Only `librarian` writes to the wiki, using the llm-wiki skill.
- **Models:** main models are Anthropic (default, `bot-boss` and `librarian`: `claude-sonnet-5-5`;
  `researcher`: `claude-haiku-5-5`). Auxiliary tasks (compression, titles, skill search, MCP, kanban triage,
  profile descriptions) use the local Ollama model `qwen3.5:4b-64k`; approvals and the skill curator use
  `claude-haiku-5-5`.
- **Memory:** built-in memory with small limits. `bot-boss` also uses
  [Mnemosyne](https://github.com/mnemosyne-oss/mnemosyne), installed with pipx.

Manual steps after a fresh install:

1. Log out and back in (or reboot) so the `docker` group applies. Setup pulls the sandbox image
   `nousresearch/hermes-sandbox:desktop`; if that failed, run `docker pull` for it before the first chat.
2. Log in to providers: `hermes setup` (or `hermes auth add <provider>`) for the default profile, then
   `hermes -p <profile> auth add <provider>` for each profile. Profiles never read `~/.hermes/.env`;
   each has its own.
3. Fill in the keys in `~/.hermes/.env` and `~/.hermes/profiles/<profile>/.env` by hand. They aren't
   managed, so never commit them: `ANTHROPIC_API_KEY` or `ANTHROPIC_TOKEN`,
   `HERMES_CUSTOM_API_GROQ_COM_API_KEY`. Set `OBSIDIAN_VAULT_PATH` and `WIKI_PATH` (`~/hermes-workspace/vault`,
   which the sandbox mounts at the same path) in each `config.yaml`'s `terminal.docker_env`.
4. Telegram (optional): `hermes gateway setup`, or put `TELEGRAM_BOT_TOKEN` and `TELEGRAM_ALLOWED_USERS`
   (your numeric user ID) in `~/.hermes/.env`. Then run `hermes gateway restart`.
5. Open `~/hermes-workspace/vault` as a vault in Obsidian.
6. After changing `docker_volumes`, `docker_env` or `docker_run_as_host_user`,
   delete the sandbox so it's recreated:
   `docker ps -aq --filter label=hermes-agent=1 | xargs -r docker rm -f`, then `hermes gateway restart`.

## Roadmap

- [ ] Add `dot_agents/agents`, then symlink `dot_claude/agents` to it.
- [ ] Define agents for `dot_omp/agent/agents` (written slightly differently from Claude's).
