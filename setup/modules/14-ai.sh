# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=ai
MODULE_DESC="Claude Code (CLI + Desktop), Oh My Pi, Herdr (TUI + Desktop), graphify, Hermes Agent (Docker sandbox, profiles, Mnemosyne), Ollama (+ optional Open WebUI), ComfyUI (CLI + Desktop), Upscayl; optional Codex (CLI + ChatGPT app) and Antigravity (app + CLI)"
MODULE_PAGE=AI
MODULE_ITEMS=(
  "claude|on|||Claude Code (CLI) + Claude Desktop"
  "omp|on|||Oh My Pi"
  "herdr|on|||Herdr (TUI + Desktop)"
  "graphify|on|runtimes.python||graphify"
  "codex|alt|runtimes.bun||Codex CLI + ChatGPT desktop app (includes the Codex app)"
  "gemini|alt|||Google Antigravity app + Antigravity CLI (agy)"
  "opencode|alt|runtimes.bun||opencode"
  "ollama|on|||Ollama + default models"
  "open_webui|alt|dev.docker ai.ollama||Open WebUI (Docker)"
  "lmstudio|alt|||LM Studio"
  "hermes|on|dev.docker ai.ollama||Hermes Agent + Desktop, sandbox image, plugin, Mnemosyne"
  "comfyui|on|runtimes.python||ComfyUI (CLI + Desktop)"
  "upscayl|on|||Upscayl"
)
}

# --- Coding agents -----------------------------------------------------------

# Hermes Desktop: --build-only; entry only after success; GPU forced (NVIDIA fallback = SwiftShader)
_ai_hermes_desktop() {
  local entry="$HOME/.local/share/applications/com.nousresearch.hermes.desktop"
  if [[ -f "$entry" ]]; then
    info "Hermes Desktop already installed"
  else
    if ! is_dry && ! have hermes; then soft_fail "Hermes Desktop not built: the hermes command isn't available"; return 0; fi
    run hermes desktop --build-only || { soft_fail "Hermes Desktop build failed; retry with 'hermes desktop --build-only'"; return 0; }
  fi
  run hermes config set desktop.manage_launcher_entry false || { soft_fail "Couldn't set desktop.manage_launcher_entry; Hermes may rewrite its launcher entry"; return 0; }
  write_file "$entry" 0755 <<EOF
[Desktop Entry]
Type=Application
Name=Hermes
GenericName=Hermes Desktop
Comment=Launch Hermes Desktop
Exec=env HERMES_DESKTOP_DISABLE_GPU=0 HERMES_DESKTOP_NVIDIA_SWIFTSHADER=0 $HOME/.local/bin/hermes desktop --skip-build
Icon=hermes
Terminal=false
Categories=Utility;
StartupNotify=true
StartupWMClass=com.nousresearch.hermes
EOF
}

_ai_cli() {
  if want claude; then
    if have claude; then info "Claude Code already installed"; else install_script https://claude.ai/install.sh bash; fi
  fi

  # Oh My Pi ('omp'). mise's GitHub backend is one of upstream's documented methods.
  if want omp; then mise_use "github:can1357/oh-my-pi"; fi

  if want herdr; then
    # Herdr: agent multiplexer; mise registry entry (aqua backend), an upstream-documented method. Update via mise, not 'herdr update'.
    mise_use herdr

    # Herdr desktop app: upstream installer (only Linux method; checks the build's sha256), adds herdr-core ('hc')
    # if missing. The app updates itself and the core afterwards. Needs a Vulkan driver.
    if [[ -x "${XDG_DATA_HOME:-$HOME/.local/share}/herdr-app/herdr-app" ]]; then
      info "Herdr Desktop already installed"
    else
      install_script https://releases.herdr.dev/app/install.sh sh || soft_fail "Herdr Desktop install failed; retry with 'curl -fsSL https://releases.herdr.dev/app/install.sh | sh'"
      followup manual "Herdr Desktop: usage telemetry is on by default; turn it off in Settings > Privacy if wanted."
    fi
  fi

  # graphify (PyPI 'graphifyy'): the skill is re-registered every run so it matches the package.
  if want graphify; then
    need uv runtimes.python
    if have graphify; then info "graphify already installed"; else run uv tool install graphifyy; fi
    run graphify install --platform agents || soft_fail "graphify: registering the skill failed; retry with 'graphify install --platform agents'"
  fi

  # Hermes Agent: upstream installer (only Linux install); --non-interactive as stdin is /dev/null.
  if want hermes; then
    if have hermes; then
      info "Hermes Agent already installed"
    else
      install_script https://hermes-agent.nousresearch.com/install.sh bash --non-interactive
      followup manual "Hermes Agent: run 'hermes setup' to pick a model provider."
    fi
    _ai_hermes_desktop
  fi

  if want codex; then _ai_chatgpt_desktop; fi
  if want gemini; then _ai_antigravity; fi

  # Extra agents via bun
  local extra=(
    codex=@openai/codex
    opencode=opencode-ai
  )
  mapfile -t extra < <(pick_wanted "${extra[@]}")
  if (( ${#extra[@]} )); then
    need bun runtimes.bun
    run bun add -g "${extra[@]}"
  fi
}

# ChatGPT desktop app (Linux preview, includes the Codex app): its .deb adds OpenAI's signed apt repo,
# so apt updates it afterwards. No checksum for the 'latest' .deb (TLS only).
_ai_chatgpt_desktop() {
  if pkg_installed chatgpt; then info "ChatGPT desktop app already installed"; return 0; fi
  local deb="$MODULE_TMP/chatgpt_amd64.deb"
  if download https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_amd64.deb "$deb"; then
    apt_install "$deb"
    followup manual "ChatGPT: open it from your launcher and sign in; Codex is in the app. It runs via XWayland (native Wayland is experimental: chatgpt --ozone-platform=wayland)."
  else
    soft_fail "ChatGPT desktop app download failed; get the .deb from https://learn.chatgpt.com/docs/linux/linux-app"
  fi
}

# Antigravity app: Linux gets only a versioned tarball (no repo; its updater skips tarballs), so the
# latest build is read off the download page and re-runs update it. agy CLI updates itself.
_AI_ANTIGRAVITY_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/antigravity-app"
_ai_antigravity() {
  local dir="$_AI_ANTIGRAVITY_DIR" stamp="$_AI_ANTIGRAVITY_DIR/.setup-source" url="" icon=antigravity
  local tarball="$MODULE_TMP/antigravity.tar.gz"

  if have agy; then
    info "Antigravity CLI already installed"
  else
    install_script https://antigravity.google/cli/install.sh bash || soft_fail "Antigravity CLI install failed; retry with 'curl -fsSL https://antigravity.google/cli/install.sh | bash'"
  fi

  if is_dry; then
    cmd "look up the latest Antigravity app build for Linux on https://antigravity.google/download/"
  else
    url="$(curl -fsSL --proto '=https' --tlsv1.2 --retry 3 https://antigravity.google/download/ \
      | grep -oE 'https://storage\.googleapis\.com/antigravity-public/antigravity-hub/[^"]+/linux-x64/Antigravity\.tar\.gz' \
      | head -n1 || true)"
  fi
  if [[ -n "$url" && -x "$dir/antigravity" && "$(cat "$stamp" 2>/dev/null)" == "$url" ]]; then
    info "Antigravity app is up to date"
  elif [[ -z "$url" ]] && ! is_dry; then
    soft_fail "Antigravity app: couldn't find the Linux build on https://antigravity.google/download/; download it from there"
    if [[ ! -x "$dir/antigravity" ]]; then return 0; fi
  elif download "${url:-<latest Antigravity.tar.gz>}" "$tarball"; then
    # Replaced whole; a running app keeps its open files until it restarts
    run tar -xzf "$tarball" -C "$MODULE_TMP"
    run rm -rf "$dir"
    run mkdir -p "${dir%/*}"
    run mv "$MODULE_TMP/Antigravity-x64" "$dir"
    if ! is_dry; then printf '%s\n' "$url" >"$stamp"; fi
    followup manual "Antigravity: open it from your launcher and sign in; for the CLI run 'agy'. Re-run './setup.sh --only ai.gemini' to update the app."
  else
    soft_fail "Antigravity app download failed; retry with './setup.sh --only ai.gemini'"
    if [[ ! -x "$dir/antigravity" ]]; then return 0; fi
  fi

  # antigravity.desktop: the name Electron registers for the antigravity:// sign-in links
  if ! is_dry && ! have_icon antigravity; then icon="$dir/resources/app.asar.unpacked/icon.ico"; fi
  write_file "$HOME/.local/share/applications/antigravity.desktop" 0644 <<EOF
[Desktop Entry]
Type=Application
Name=Antigravity
Comment=Google Antigravity agent app
Exec=$dir/antigravity %U
Icon=$icon
Terminal=false
Categories=Development;
MimeType=x-scheme-handler/antigravity;
StartupWMClass=antigravity
EOF
  if write_changed && have update-desktop-database; then
    run update-desktop-database "$HOME/.local/share/applications"
  fi
}

# Claude Desktop (beta): from Anthropic's apt repo (updates via apt); key pinned by fingerprint.
_AI_CLAUDE_KEY_FPR="31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE"
_AI_CLAUDE_KEYRING=/usr/share/keyrings/claude-desktop-archive-keyring.asc
_ai_claude_desktop() {
  local key="$MODULE_TMP/claude-desktop.asc" changed=0 fresh=0
  if is_dry; then
    cmd "download https://downloads.claude.ai/claude-desktop/key.asc, check key fingerprint $_AI_CLAUDE_KEY_FPR -> $_AI_CLAUDE_KEYRING"
  elif download https://downloads.claude.ai/claude-desktop/key.asc "$key"; then
    install_keyring claude-desktop "$key" "$_AI_CLAUDE_KEY_FPR" "$_AI_CLAUDE_KEYRING"
    if write_changed; then changed=1; fi
  else
    soft_fail "Claude Desktop: couldn't download Anthropic's repo key; see https://code.claude.com/docs/en/desktop-linux"
    return 0
  fi
  write_file /etc/apt/sources.list.d/claude-desktop.list <<EOF
deb [arch=amd64,arm64 signed-by=$_AI_CLAUDE_KEYRING] https://downloads.claude.ai/claude-desktop/apt/stable stable main
EOF
  if write_changed; then changed=1; fi
  if (( changed )); then apt_update; fi

  # apt_install skips recommends, so the app's needs are listed; gnome-keyring skipped on KDE.
  local pkgs=(libasound2t64 libayatana-appindicator3-1 bubblewrap socat openssh-client qemu-system-x86 ovmf virtiofsd)
  if ! pkg_installed plasma-workspace; then pkgs+=(gnome-keyring); fi
  if ! pkg_installed claude-desktop; then fresh=1; fi
  if is_dry && ! apt_available claude-desktop; then
    cmd "apt-get install claude-desktop (from Anthropic's repo)"
    apt_install "${pkgs[@]}"
  else
    apt_install claude-desktop "${pkgs[@]}"
  fi
  add_user_to_group kvm                  # Cowork's VM: /dev/kvm and /dev/vhost-vsock
  if (( fresh )) && { is_dry || pkg_installed claude-desktop; }; then
    followup manual "Claude Desktop: open Claude from your launcher (or run 'claude-desktop') and sign in."
  fi
}

# --- Local models ------------------------------------------------------------

_AI_LOCAL_MODEL=qwen3.5:4b                # default local model
_AI_LOCAL_MODEL_64K=qwen3.5:4b-64k        # Hermes' auxiliary model (private_dot_hermes configs name it)
_AI_LOCAL_MODELFILE="$SETUP_DIR/files/ollama/qwen3.5-4b-64k.Modelfile"

_ai_local() {
  if want ollama; then
    if have ollama; then info "Ollama already installed"; else install_script https://ollama.com/install.sh sh; fi

    # Ollama: 65k context (Hermes rejects <64k), flash attention + 8-bit KV cache to fit in VRAM.
    write_file /etc/systemd/system/ollama.service.d/override.conf <<'EOF'
[Service]
Environment="OLLAMA_CONTEXT_LENGTH=65536"
Environment="OLLAMA_FLASH_ATTENTION=1"
Environment="OLLAMA_KV_CACHE_TYPE=q8_0"
EOF
    if write_changed; then
      run sudo systemctl daemon-reload
      run sudo systemctl restart ollama
    fi
  fi

  if want lmstudio; then
    # LM Studio Bionic .deb: adds an AppArmor profile, no apt repo; ~1 GB, no checksum (TLS only).
    if pkg_installed lmstudio-bionic; then
      info "LM Studio Bionic already installed"
    else
      local deb="$MODULE_TMP/lmstudio-bionic.deb"
      if download 'https://lmstudio.ai/download/bionic/latest/linux/x64?format=deb&redirectVersion=2' "$deb"; then
        apt_install "$deb"
      else
        soft_fail "LM Studio Bionic download failed. Get the .deb from https://lmstudio.ai/download"
      fi
    fi
  fi

  if want open_webui; then
    if ! is_dry && sudo docker container inspect open-webui >/dev/null 2>&1; then
      info "Open WebUI container already exists"
      followup manual "Open WebUI: if it shows no models, recreate it: sudo docker rm -f open-webui, then re-run './setup.sh --only ai.open_webui'"
    else
      # Host network: Ollama listens on 127.0.0.1 only; HOST/PORT keep the UI on localhost:3000.
      run sudo docker run -d --name open-webui --restart always \
        --network=host -e HOST=127.0.0.1 -e PORT=3000 \
        -e OLLAMA_BASE_URL=http://127.0.0.1:11434 \
        -v open-webui:/app/backend/data \
        ghcr.io/open-webui/open-webui:main
      followup manual "Open WebUI: http://localhost:3000"
    fi
  fi

  if want ollama; then
    # Default local model, plus a 64K-context variant for Hermes (Hermes refuses models under 64K).
    if is_dry || have ollama; then
      if ! is_dry && ollama show "$_AI_LOCAL_MODEL" >/dev/null 2>&1; then
        info "Ollama: $_AI_LOCAL_MODEL already pulled"
      else
        run ollama pull "$_AI_LOCAL_MODEL" || soft_fail "Ollama: pulling $_AI_LOCAL_MODEL failed; retry with 'ollama pull $_AI_LOCAL_MODEL'"
      fi
      local want_ctx
      want_ctx="$(awk '$1 == "PARAMETER" && $2 == "num_ctx" { print $3 }' "$_AI_LOCAL_MODELFILE")"
      if ! is_dry && ollama show "$_AI_LOCAL_MODEL_64K" --parameters 2>/dev/null | grep -Eq "^num_ctx[[:space:]]+$want_ctx\$"; then
        info "Ollama: $_AI_LOCAL_MODEL_64K already created"
      else
        run ollama create "$_AI_LOCAL_MODEL_64K" -f "$_AI_LOCAL_MODELFILE" || soft_fail "Ollama: creating $_AI_LOCAL_MODEL_64K failed"
      fi
    fi
  fi
}

# --- Hermes Agent setup ------------------------------------------------------

# Sandbox workspace + Obsidian vault, mounted at their host paths;
# keep paths in sync with private_dot_hermes' docker_volumes.
_AI_HERMES_WS="$HOME/hermes-workspace"
_AI_HERMES_MASK="$HOME/.local/share/hermes/vault-private-mask"
_AI_HERMES_IMAGE=nousresearch/hermes-sandbox:desktop   # Hermes' default terminal.docker_image
_AI_HERMES_MNEMOSYNE_PROFILE=bot-boss   # the profile whose config.yaml sets memory.provider: mnemosyne

# Profiles (config.yaml, SOUL.md) come from the dotfiles; this prepares the workspace and installs plugins.
_ai_hermes() {
  if ! is_dry && ! have hermes; then soft_fail "Hermes setup skipped: the hermes command isn't available"; return 0; fi

  # Before Docker's first run, or Docker creates the mount sources owned by root
  run mkdir -p "$_AI_HERMES_WS/research" "$_AI_HERMES_WS/vault/read-only" "$_AI_HERMES_WS/vault/read-write" \
    "$_AI_HERMES_WS/vault/private" "$_AI_HERMES_MASK"

  # The vault is its own git repo; its contents are never touched once there
  if [[ ! -d "$_AI_HERMES_WS/vault/.git" ]]; then run git -C "$_AI_HERMES_WS/vault" init -q; fi
  if [[ ! -e "$_AI_HERMES_WS/vault/.gitignore" ]]; then
    write_file "$_AI_HERMES_WS/vault/.gitignore" <<'EOF'
# Obsidian per-device workspace state
.obsidian/workspace.json
.obsidian/workspace-mobile.json
EOF
  fi

  # Pull the sandbox image now, or Hermes pulls it mid-first-message (60 s probe timeout, minutes).
  if ! is_dry && sudo docker image inspect "$_AI_HERMES_IMAGE" >/dev/null 2>&1; then
    info "Hermes sandbox image already pulled"
  else
    run sudo docker pull "$_AI_HERMES_IMAGE" || soft_fail "Hermes: pulling $_AI_HERMES_IMAGE failed; retry with 'docker pull $_AI_HERMES_IMAGE'"
  fi

  if [[ -d "$HOME/.hermes/plugins/advanced-delegation" ]]; then
    info "Hermes plugin advanced-delegation already installed"
  else
    run hermes plugins install advanced-delegation --enable --yes-deps || soft_fail "Hermes: installing advanced-delegation failed"
  fi

  _ai_hermes_mnemosyne
}

# Mnemosyne: pipx venv must match Hermes' Python major.minor; recreated if not.
_ai_hermes_mnemosyne() {
  local home="$HOME/.hermes/profiles/$_AI_HERMES_MNEMOSYNE_PROFILE" mm venv venv_mm
  local -a force=()
  apt_install pipx
  if is_dry; then
    cmd "pipx install mnemosyne-hermes; mnemosyne-hermes --hermes-home $home install --mode wrapper"
    return 0
  fi
  mm="$(hermes --version 2>/dev/null | sed -n 's/^Python: \([0-9]*\.[0-9]*\).*/\1/p')"
  [[ -n "$mm" ]] || { soft_fail "Mnemosyne: couldn't read Hermes' Python version"; return 0; }
  venv="$(pipx environment --value PIPX_LOCAL_VENVS)/mnemosyne-hermes"
  venv_mm="$("$venv/bin/python" -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null || true)"
  if [[ "$venv_mm" != "$mm" ]]; then
    if [[ -n "$venv_mm" ]]; then run pipx uninstall mnemosyne-hermes; fi
    run pipx install --python "$mm" --fetch-python=missing mnemosyne-hermes || { soft_fail "Mnemosyne: pipx install failed"; return 0; }
    force=(--force)
  fi
  if (( ${#force[@]} )) || [[ ! -d "$home/plugins/mnemosyne" ]]; then
    run "$venv/bin/mnemosyne-hermes" --hermes-home "$home" install --mode wrapper --python "$venv/bin/python" --no-profile-links "${force[@]}" \
      || soft_fail "Mnemosyne: plugin install into the $_AI_HERMES_MNEMOSYNE_PROFILE profile failed"
  else
    info "Mnemosyne already installed for the $_AI_HERMES_MNEMOSYNE_PROFILE profile"
  fi
}

# --- Image generation --------------------------------------------------------

_ai_gpu() {
  local gpus
  gpus="$(lspci 2>/dev/null | grep -Ei 'vga|3d|display' || true)"
  # Word boundaries matter: "Intel Corporation" contains "ati".
  if   grep -qi  'nvidia'               <<<"$gpus"; then echo nvidia
  elif grep -Eqi '\b(amd|ati|radeon)\b' <<<"$gpus"; then echo amd
  else echo cpu
  fi
}

_ai_creative() {
  if want comfyui; then
    need uv runtimes.python
    if have comfy; then info "comfy-cli already installed"; else run uv tool install comfy-cli; fi

    # ComfyUI gets its own Python 3.12 venv: global Python is too new for PyTorch GPU builds.
    local venv="$AI_DIR/.venv"
    if [[ ! -x "$venv/bin/python" ]]; then
      run mkdir -p "$AI_DIR"
      run uv venv --python 3.12 "$venv"
    fi

    local gpu
    gpu="$(_ai_gpu)"
    if [[ "$gpu" == cpu ]]; then warn "No NVIDIA/AMD GPU found, ComfyUI will run on CPU"; fi

    # Checks main.py, not the folder, so a failed install is retried; runs in the venv for comfy-cli.
    if [[ -f "$AI_DIR/ComfyUI/main.py" ]]; then
      info "ComfyUI already installed in $AI_DIR/ComfyUI"
    else
      run env VIRTUAL_ENV="$venv" PATH="$venv/bin:$PATH" \
        comfy --skip-prompt --workspace "$AI_DIR/ComfyUI" install "--$gpu"
    fi

    # Comfy Desktop .deb: postinst adds Comfy's apt repo + AppArmor profile; no checksum, TLS only.
    if pkg_installed comfyui-desktop-2; then
      info "Comfy Desktop already installed"
    else
      local deb="$MODULE_TMP/comfy-desktop.deb"
      if download https://download.comfy.org/linux/deb/x64 "$deb"; then
        apt_install "$deb"
      else
        soft_fail "Comfy Desktop download failed. Get the .deb from https://docs.comfy.org/installation/desktop/linux"
      fi
    fi
    followup manual "Start ComfyUI: source $venv/bin/activate && comfy --workspace $AI_DIR/ComfyUI launch"
    followup manual "Comfy Desktop: on first launch pick Local for a managed install, or use ☰ > Add Existing Instance on $AI_DIR/ComfyUI and set its Virtual Environment to $venv."
    followup manual "Optional: Krita AI Diffusion plugin (uses your ComfyUI), Stability Matrix, LM Studio."
  fi

  if want upscayl; then flatpak_install org.upscayl.Upscayl; fi   # AI image upscaler
}

ai_run() {
  _ai_cli
  _ai_local
  if want hermes; then _ai_hermes; fi    # after _ai_local: Hermes' aux tasks use its 64K model
  _ai_creative
  if want claude; then _ai_claude_desktop; fi   # last: a key fingerprint mismatch stops the module
}
