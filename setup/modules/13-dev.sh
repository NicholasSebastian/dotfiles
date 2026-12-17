# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=dev
MODULE_DESC="Docker, GitHub CLI, Wireshark, Bruno, Beekeeper Studio, pnpm + Oxc, Zed, Neovim (LazyVim), JetBrains IDEs"
MODULE_PAGE=Development
MODULE_ITEMS=(
  "docker|on|||Docker"
  "gh|on|||GitHub CLI"
  "delta|on|||git-delta"
  "sqlite|on|||SQLite"
  "wireshark|on|||Wireshark (capture without sudo)"
  "bruno|on|||Bruno"
  "beekeeper|on|||Beekeeper Studio"
  "postman|alt|||Postman"
  "dbeaver|alt|||DBeaver Community"
  "pnpm|on|||pnpm"
  "oxc|on|runtimes.bun||Oxc (oxlint + oxfmt)"
  "biome|alt|runtimes.bun||Biome"
  "cf|alt|dev.pnpm||Cloudflare CLI (cf)"
  "neon|alt|dev.pnpm||Neon CLI"
  "turso|alt|||Turso CLI"
  "supabase|alt|||Supabase CLI"
  "zed|on|||Zed"
  "neovim|on|||Neovim + LazyVim"
  "idea|on|||IntelliJ IDEA Ultimate"
  "idea_open|alt|||IntelliJ IDEA Open (Community)"
  "pycharm|alt|||PyCharm"
  "webstorm|alt|||WebStorm"
  "rustrover|alt|||RustRover"
  "clion|alt|||CLion"
  "rider|alt|||Rider"
  "datagrip|alt|||DataGrip"
  "android_studio|alt|||Android Studio"
  "vscodium|alt|||VSCodium"
)
}

# --- Docker ------------------------------------------------------------------

_dev_docker() {
  # docker-cli holds the 'docker' command; it's only a Recommends of docker.io
  apt_install docker.io docker-cli docker-compose docker-buildx

  # Docker bypasses ufw; published ports bind to 127.0.0.1 unless a daemon.json already exists.
  if [[ ! -e /etc/docker/daemon.json ]]; then
    printf '{ "ip": "127.0.0.1" }\n' | write_file /etc/docker/daemon.json
    if systemctl is-active -q docker.service 2>/dev/null; then
      run sudo systemctl restart docker.service   # only when the config is new
    fi
  fi
  enable_now docker.service
  add_user_to_group docker
}

# --- Tools -------------------------------------------------------------------

_dev_tools() {
  local pkgs=(
    gh=gh
    delta=git-delta
    sqlite=sqlite3
  )
  mapfile -t pkgs < <(pick_wanted "${pkgs[@]}")
  apt_install "${pkgs[@]}"

  # Wireshark, with packet capture allowed for the wireshark group (no sudo)
  if want wireshark; then
    if ! pkg_installed wireshark; then
      debconf_preseed 'wireshark-common wireshark-common/install-setuid boolean true'
      apt_install wireshark
    fi
    add_user_to_group wireshark
  fi

  local apps=(
    postman=com.getpostman.Postman
    bruno=com.usebruno.Bruno
    beekeeper=io.beekeeperstudio.Studio
    dbeaver=io.dbeaver.DBeaverCommunity
  )
  mapfile -t apps < <(pick_wanted "${apps[@]}")
  flatpak_install "${apps[@]}"

  # Optional CLIs
  if want turso; then
    if have turso; then info "turso already installed"; else install_script https://get.tur.so/install.sh bash; fi
  fi
  if want supabase; then mise_use supabase; fi
}

# --- JavaScript tooling ------------------------------------------------------

_dev_js() {
  if want pnpm; then mise_use pnpm@latest; fi

  # Global installs are for quick use; projects should still add them as dev deps (pnpm add -D).
  local globals=(
    oxc=oxlint
    oxc=oxfmt
    biome=@biomejs/biome                   # fallback if a project uses Biome
  )
  mapfile -t globals < <(pick_wanted "${globals[@]}")
  local pkg
  local -a todo=()
  for pkg in "${globals[@]}"; do
    if have "${pkg##*/}"; then info "$pkg already installed"; else todo+=("$pkg"); fi
  done
  if (( ${#todo[@]} )); then
    need bun runtimes.bun
    run bun add -g "${todo[@]}"
  fi

  if want cf; then
    if have cf; then info "cf already installed"; else run pnpm add --global cf; fi
  fi
  if want neon; then
    if have neon; then info "neon already installed"; else run pnpm add --global neon; fi
  fi
}

# --- Editors -----------------------------------------------------------------

_dev_editors() {
  # Zed (installs to ~/.local/bin)
  if want zed; then
    if have zed; then info "Zed already installed"; else install_script https://zed.dev/install.sh sh; fi
  fi

  if want neovim; then
    # Neovim + LazyVim. An existing non-LazyVim config is backed up, not deleted.
    local nvim_dir="$HOME/.config/nvim"
    apt_install neovim
    apt_or_mise "tree-sitter-cli|tree-sitter"

    if [[ -f "$nvim_dir/lazyvim.json" || -f "$nvim_dir/lua/config/lazy.lua" ]]; then
      info "LazyVim config already in $nvim_dir"
    else
      if [[ -e "$nvim_dir" ]]; then run mv "$nvim_dir" "$nvim_dir.bak.$TS"; fi
      run git clone --depth 1 https://github.com/LazyVim/starter "$nvim_dir"
      run rm -rf "$nvim_dir/.git"
    fi
  fi

  # JetBrains IDEs from Flathub; IDEA's core is free, Ultimate needs a subscription (30-day trial).
  local jetbrains=(
    idea=com.jetbrains.IntelliJ-IDEA-Ultimate    # IntelliJ IDEA (free core)
    idea_open=com.jetbrains.IntelliJ-IDEA-Community # IntelliJ IDEA Open: open-source build, no Ultimate trial
    pycharm=com.jetbrains.PyCharm-Professional   # PyCharm (free core; Community edition is EOL)
    webstorm=com.jetbrains.WebStorm              # free for non-commercial use
    rustrover=com.jetbrains.RustRover            # free for non-commercial use
    clion=com.jetbrains.CLion                    # free for non-commercial use
    rider=com.jetbrains.Rider                    # free for non-commercial use
    datagrip=com.jetbrains.DataGrip              # free for non-commercial use
    android_studio=com.google.AndroidStudio      # Google's IntelliJ-based Android IDE
    vscodium=com.vscodium.codium                 # VS Code without Microsoft telemetry
  )
  mapfile -t jetbrains < <(pick_wanted "${jetbrains[@]}")
  flatpak_install "${jetbrains[@]}"
}

dev_run() {
  if want docker; then _dev_docker; fi
  _dev_tools
  _dev_js
  _dev_editors
}
