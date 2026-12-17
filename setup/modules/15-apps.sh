# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=apps
MODULE_DESC="Brave + Chrome, Bitwarden, Obsidian, LocalSend, Discord, Telegram, Spotify, Affinity, ArtCraft, Cloudflare WARP, etc."
MODULE_PAGE=Apps
# id|default|needs|page|description
MODULE_ITEMS=(
  "brave|on|||Brave browser"
  "chrome|on|||Google Chrome"
  "qbittorrent|on|||qBittorrent"
  "bitwarden|on|||Bitwarden"
  "obsidian|on|||Obsidian"
  "anki|on|||Anki"
  "onlyoffice|on|||ONLYOFFICE"
  "localsend|on|||LocalSend + ufw rule for port 53317"
  "telegram|on|||Telegram"
  "vesktop|on|||Vesktop (Discord with Vencord) + Wayland config"
  "discord|alt|||Discord (official client)"
  "spotify|on|||Spotify + Spicetify"
  "easyeffects|on|||EasyEffects (mic noise suppression + EQ)"
  "handbrake|on|||HandBrake"
  "bottles|on|||Bottles"
  "flatseal|on|||Flatseal"
  "gearlever|on|||Gear Lever (AppImage manager)"
  "qalculate|on|||Qalculate calculator"
  "warp|on|||Cloudflare WARP"
  "obs|on||Creative|OBS Studio"
  "gimp|on||Creative|GIMP"
  "krita|on||Creative|Krita"
  "inkscape|on||Creative|Inkscape"
  "darktable|on||Creative|darktable"
  "kdenlive|on||Creative|Kdenlive (+ DaVinci Resolve note)"
  "artcraft|on||Creative|ArtCraft Launcher"
  "affinity|on||Creative|Affinity (AppImage + FUSE 2)"
  "web_whatsapp|on||Web apps|WhatsApp"
  "web_gmail|on||Web apps|Gmail"
  "web_google_calendar|on||Web apps|Google Calendar"
  "web_gemini|on||Web apps|Gemini"
  "web_perplexity|on||Web apps|Perplexity"
  "web_excalidraw|on||Web apps|Excalidraw"
  "web_figma|on||Web apps|Figma"
  "web_canva|on||Web apps|Canva"
  "web_capcut|on||Web apps|CapCut"
  "web_day_one|on||Web apps|Day One"
  "web_sonos|on||Web apps|Sonos"
)
}

# --- Browsers ----------------------------------------------------------------

_apps_browsers() {
  # Brave's script adds its signed apt repo and installs brave-browser
  if want brave; then
    if have brave-browser; then info "Brave already installed"; else install_script https://dl.brave.com/install.sh sh || soft_fail "Brave's install script failed; see https://brave.com/linux"; fi
  fi

  # Chrome's .deb adds Google's apt repo; no checksum for the 'current' .deb (TLS only).
  if want chrome; then
    if have google-chrome-stable; then
      info "Google Chrome already installed"
    else
      local deb="$MODULE_TMP/google-chrome-stable_current_amd64.deb"
      if download https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb "$deb"; then
        apt_install "$deb"
      else
        soft_fail "Google Chrome download failed; get it from https://www.google.com/chrome"
      fi
    fi
  fi
}

# --- Desktop apps ------------------------------------------------------------

# Comfy, the Spicetify theme Noctalia colours: its own color.ini is skipped so Noctalia's stays.
_apps_spicetify_comfy() {
  local themes="${XDG_CONFIG_HOME:-$HOME/.config}/spicetify/Themes" repo="$MODULE_TMP/comfy"
  if [[ -f "$themes/Comfy/user.css" ]]; then
    info "Spicetify Comfy theme already installed"
    return 0
  fi
  if ! run git clone --depth 1 https://github.com/Comfy-Themes/Spicetify.git "$repo"; then
    soft_fail "Spicetify: couldn't clone the Comfy theme (Noctalia's Spotify colours need it); re-run './setup.sh --only apps.spotify'"
    return 0
  fi
  run mkdir -p "$themes/Comfy"
  run cp -rn "$repo/Comfy/." "$themes/Comfy/"
}

# Spicetify: needs Spotify's prefs (open + log in once); re-run after a Spotify update.
_apps_spicetify() {
  local spotify=/var/lib/flatpak/app/com.spotify.Client/current/active/files/extra/share/spotify
  local prefs="$HOME/.var/app/com.spotify.Client/config/spotify/prefs"
  if ! is_dry && [[ ! -d "$spotify" ]]; then
    soft_fail "Spotify's Flatpak files aren't in $spotify; Spicetify not installed"
    return 0
  fi
  mise_use github:spicetify/cli
  _apps_spicetify_comfy
  if [[ -d "$spotify/Apps/xpui" ]]; then
    info "Spicetify is already applied to Spotify"
    return 0
  fi
  if ! is_dry && [[ ! -f "$prefs" ]]; then
    followup manual "Spicetify: open Spotify once and log in, then run './setup.sh --only apps.spotify' to apply it."
    return 0
  fi
  run spicetify config spotify_path "$spotify" prefs_path "$prefs"
  run sudo chmod a+wr "$spotify"
  run sudo chmod -R a+wr "$spotify/Apps"
  run spicetify --no-restart backup apply
  followup manual "Spicetify: restart Spotify to see it. After a Spotify update, run 'spicetify backup apply' (or re-run './setup.sh --only apps.spotify')."
}

# Vesktop config: ~/.config/vesktop (mounted over the Flatpak's); existing one wins, old copy moved.
_apps_vesktop_config() {
  local app=dev.vencord.Vesktop host="${XDG_CONFIG_HOME:-$HOME/.config}/vesktop"
  local old="$HOME/.var/app/dev.vencord.Vesktop/config/vesktop" fs
  if ! is_dry && ! flatpak_installed "$app"; then return 0; fi
  fs="$(flatpak_overrides filesystems "$app")"
  if [[ "$fs" == *";xdg-config/vesktop;"* || "$fs" == *";xdg-config/vesktop:"* ]]; then
    info "Vesktop already reads its config from $host"
    return 0
  fi

  if [[ -d "$old" && -n "$(ls -A "$old" 2>/dev/null)" ]]; then
    # Moving it under a running Vesktop would break its open session files
    if ! is_dry && flatpak_running "$app"; then
      soft_fail "Vesktop is running: quit it (also from the tray), then re-run './setup.sh --only apps.vesktop' to move its config to $host"
      return 0
    fi
    if [[ -e "$host" ]]; then
      run mv "$old" "$old.setup-bak.$TS"
    else
      run mkdir -p "${host%/*}"
      run mv "$old" "$host"
    fi
  fi
  run mkdir -p "$host"
  run flatpak override --user --filesystem=xdg-config/vesktop:create "$app"
}

# Vesktop native Wayland: drop its Flatpak X11 access (per-user override, survives updates).
_apps_vesktop_wayland() {
  if ! is_dry && ! flatpak_installed dev.vencord.Vesktop; then return 0; fi
  local sockets
  sockets="$(flatpak_overrides sockets dev.vencord.Vesktop)"
  if [[ "$sockets" == *";!x11;"* && "$sockets" == *";!fallback-x11;"* ]]; then
    info "Vesktop already runs on Wayland only"
  else
    run flatpak override --user --nosocket=x11 --nosocket=fallback-x11 dev.vencord.Vesktop
  fi
}

# Vesktop as "Discord": local .desktop override, rebuilt each run, removed once Discord is there.
_apps_vesktop_as_discord() {
  local src=/var/lib/flatpak/exports/share/applications/dev.vencord.Vesktop.desktop
  local dest="$HOME/.local/share/applications/dev.vencord.Vesktop.desktop"
  local marker="# pikaos-setup: Vesktop shown as Discord"
  local changed=0 icon=discord tmp="$MODULE_TMP/vesktop.desktop" has_discord=0
  if flatpak_installed com.discordapp.Discord || have discord; then has_discord=1; fi

  if (( has_discord )) || [[ ! -f "$src" ]]; then
    # Discord is installed, or Vesktop isn't: drop an override we made earlier
    if [[ -f "$dest" && "$(head -n1 "$dest")" == "$marker" ]]; then
      run rm -f "$dest"
      changed=1
    elif (( ! has_discord )); then
      info "Vesktop isn't installed; not showing it as Discord"
    fi
  else
    if ! have_icon discord; then
      icon=dev.vencord.Vesktop
      followup manual "Vesktop is shown as Discord but kept its own icon: no 'discord' icon in your icon themes (Papirus has one; the noctalia module installs it)."
    fi
    { printf '%s\n' "$marker"
      sed -e 's/^Name=.*/Name=Discord/' -e "s/^Icon=.*/Icon=$icon/" "$src"
    } >"$tmp"
    # Redirected, not piped: write_file must run in this shell for write_changed
    write_file "$dest" 0644 <"$tmp"
    if write_changed; then changed=1; fi
  fi

  if (( changed )) && have update-desktop-database; then
    run update-desktop-database "$HOME/.local/share/applications"
  fi
}

# Qalculate replaces Otter's calculator once otter-calc is gone (cleanup module handles removal).
_apps_calculator() {
  if pkg_installed otter-calc; then
    info "Otter's calculator (otter-calc) is installed; Qalculate not added"
    return 0
  fi
  flatpak_install io.github.Qalculate
}

_apps_desktop() {
  # (No video player: PikaOS ships mpv. Calculator: see _apps_calculator.)
  if want qbittorrent; then apt_install qbittorrent; fi

  local apps=(
    # Productivity
    bitwarden=com.bitwarden.desktop
    obsidian=md.obsidian.Obsidian
    anki=net.ankiweb.Anki                  # flashcards
    onlyoffice=org.onlyoffice.desktopeditors
    localsend=org.localsend.localsend_app

    # Chat
    telegram=org.telegram.desktop
    vesktop=dev.vencord.Vesktop            # Discord with Vencord + working Wayland screen share
    discord=com.discordapp.Discord         # official client

    # Audio
    spotify=com.spotify.Client
    easyeffects=com.github.wwmm.easyeffects  # mic noise suppression + EQ (replaces rnnoise/JamesDSP)

    # Video
    handbrake=fr.handbrake.ghb             # video transcoding

    # System
    bottles=com.usebottles.bottles         # Windows apps, each in its own Wine "bottle"
    flatseal=com.github.tchx84.Flatseal    # manage Flatpak permissions
    gearlever=it.mijorus.gearlever         # manage AppImages (Affinity etc.)
  )
  mapfile -t apps < <(pick_wanted "${apps[@]}")
  flatpak_install "${apps[@]}"
  if want qalculate; then _apps_calculator; fi
  # LocalSend listens on 53317 (TCP+UDP); ufw's default deny-incoming would block receiving.
  if want localsend && { is_dry || have ufw || [[ -x /usr/sbin/ufw ]]; }; then
    run sudo ufw allow 53317 comment 'LocalSend'
  fi
  if want spotify; then _apps_spicetify; fi
  if want vesktop discord; then _apps_vesktop_as_discord; fi
  if want vesktop; then
    _apps_vesktop_config
    _apps_vesktop_wayland
  fi
}

# --- Creative ----------------------------------------------------------------

# Path of an AppImage Gear Lever integrated, by X-AppImage-Name (Gear Lever moves the file).
_apps_gearlever_appimage() {
  local name="$1" f exe
  for f in "$HOME"/.local/share/applications/*.desktop; do
    if [[ ! -f "$f" ]] || ! grep -qxF "X-AppImage-Name=$name" "$f"; then continue; fi
    exe="$(sed -n '/^TryExec=/{s///p;q}' "$f")"
    if [[ -n "$exe" && -f "$exe" ]]; then printf '%s\n' "$exe"; return 0; fi
  done
  return 1
}

_apps_creative() {
  local apps=(
    obs=com.obsproject.Studio              # screen recording and streaming
    gimp=org.gimp.GIMP
    krita=org.kde.krita
    inkscape=org.inkscape.Inkscape
    darktable=org.darktable.Darktable      # RAW photo editing (product shots)
    kdenlive=org.kde.kdenlive
  )
  mapfile -t apps < <(pick_wanted "${apps[@]}")
  flatpak_install "${apps[@]}"

  # ArtCraft Launcher (getartcraft.com/apps): not in Flathub/apt, so its .deb is from GitHub.
  if want artcraft; then
    if pkg_installed artcraft-launcher; then
      info "ArtCraft Launcher already installed"
    else
      local acl="$MODULE_TMP/artcraft-launcher.deb"
      if gh_download_latest storytold/craft-launcher '-linux-x86_64\.deb$' "$acl"; then
        apt_install "$acl"
        followup manual "ArtCraft Launcher: open it and install PhotoCraft, VectorCraft, FilmCraft and LightCraft (it keeps them updated)."
      else
        soft_fail "ArtCraft Launcher: couldn't download the .deb from the latest storytold/craft-launcher release"
      fi
    fi
  fi

  # Affinity: community AppImage (AffinityOnLinux) with its own Wine setup; needs FUSE 2.
  if want affinity; then
    local appimage="$APPS_DIR/Affinity.AppImage" integrated
    apt_install libfuse2t64
    if integrated="$(_apps_gearlever_appimage Affinity)"; then
      info "Affinity already installed with Gear Lever at $integrated"
    elif [[ -f "$appimage" ]]; then
      info "Affinity AppImage already at $appimage"
    elif gh_download_latest ryzendew/Linux-Affinity-Installer '\.AppImage$' "$appimage"; then
      run chmod +x "$appimage"
      followup manual "Open $appimage with Gear Lever to add it to your launcher, then sign in with your Canva account."
    else
      soft_fail "Affinity: couldn't get the AppImage from the latest ryzendew/Linux-Affinity-Installer release"
    fi
  fi

  if want kdenlive; then
    followup manual "DaVinci Resolve needs a manual download from blackmagicdesign.com (Linux .run installer)."
  fi
}

# --- Network -----------------------------------------------------------------

# Cloudflare WARP apt repo: PikaOS 'nest' isn't published, so Debian 13 'trixie' is used.
_APPS_WARP_KEY_FPR="C068A2B5771775193CBE1F2F6E2DD2174FA1C3BA"   # RPM's gpg-pubkey(4fa1c3ba-61abda35)
_APPS_WARP_KEYRING=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
_apps_warp() {
  local key="$MODULE_TMP/cloudflare-warp.asc" changed=0
  if is_dry; then
    cmd "download https://pkg.cloudflareclient.com/pubkey.gpg, check key fingerprint $_APPS_WARP_KEY_FPR -> $_APPS_WARP_KEYRING"
  elif download https://pkg.cloudflareclient.com/pubkey.gpg "$key"; then
    install_keyring cloudflare-warp "$key" "$_APPS_WARP_KEY_FPR" "$_APPS_WARP_KEYRING"
    if write_changed; then changed=1; fi
  else
    soft_fail "Cloudflare WARP: couldn't download Cloudflare's repo key; see https://pkg.cloudflareclient.com"
    return 0
  fi
  write_file /etc/apt/sources.list.d/cloudflare-client.list < <(
    printf 'deb [signed-by=%s] https://pkg.cloudflareclient.com/ trixie main\n' "$_APPS_WARP_KEYRING")
  if write_changed; then changed=1; fi
  if (( changed )); then apt_update; fi

  if pkg_installed cloudflare-warp; then
    info "Cloudflare WARP already installed"
    return 0
  fi
  if is_dry && ! apt_available cloudflare-warp; then
    cmd "apt-get install cloudflare-warp (from Cloudflare's repo)"
  else
    apt_install cloudflare-warp
  fi
  followup manual "Cloudflare WARP: run 'warp-cli registration new', then 'warp-cli connect'."
}

# --- Web apps ----------------------------------------------------------------

# Web app icon: a theme icon name or PNG URL (cached once); prints the Icon= value, generic if none.
_APPS_WEBAPP_ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/webapp-icons"
_apps_webapp_icon() {
  local slug="$1" icon="$2" dest
  if [[ "$icon" != https://* ]]; then
    if is_dry || have_icon "$icon"; then
      printf '%s\n' "$icon"
    else
      soft_fail "Web app icon '$icon' isn't in your icon themes (Papirus has it; the noctalia module installs it)" >&2
      printf 'web-browser\n'
    fi
    return 0
  fi
  dest="$_APPS_WEBAPP_ICONS/$slug-$(printf '%s' "$icon" | sha256sum | cut -c1-12).png"
  if [[ -s "$dest" ]] || download "$icon" "$dest" >&2; then
    printf '%s\n' "$dest"
  else
    soft_fail "Web app icon for $slug couldn't be downloaded from $icon" >&2
    printf 'web-browser\n'
  fi
}

# Launcher entry that opens a site as a Brave (or Chrome) app window.
_apps_webapp() {
  local name="$1" url="$2" icon="$3"
  local slug file browser="brave-browser" prefix="brave"
  slug="$(tr '[:upper:] ' '[:lower:]-' <<<"$name")"
  file="$HOME/.local/share/applications/webapp-$slug.desktop"
  if ! have brave-browser && have google-chrome-stable; then
    browser="google-chrome-stable"; prefix="chrome"
  fi
  icon="$(_apps_webapp_icon "$slug" "$icon")"

  # Match Chromium's --app window name (<browser>-<host>__<path>-Default) for per-app dock grouping.
  local rest="${url#*://}" host path
  host="${rest%%/*}"
  path="${rest#"$host"}"; path="${path#/}"; path="${path//\//_}"

  write_file "$file" 0644 <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=$name
Comment=$name web app
Exec=$browser --app=$url
StartupWMClass=$prefix-${host}__${path}-Default
Icon=$icon
Terminal=false
Categories=Network;WebApp;
EOF
}

_apps_webapps() {
  # item|Name|URL|icon: a Papirus icon name where it has the brand, else the site's PNG icon URL.
  local dash=https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png
  local webapps=(
    "web_whatsapp|WhatsApp|https://web.whatsapp.com|whatsapp"
    "web_gmail|Gmail|https://mail.google.com|gmail"
    "web_google_calendar|Google Calendar|https://calendar.google.com|$dash/google-calendar.png"
    "web_gemini|Gemini|https://gemini.google.com|$dash/google-gemini.png"
    "web_perplexity|Perplexity|https://www.perplexity.ai|https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/perplexity.png"
    "web_excalidraw|Excalidraw|https://excalidraw.com|excalidraw"
    "web_figma|Figma|https://www.figma.com/files|figma"
    "web_canva|Canva|https://www.canva.com|https://static.canva.com/static/images/apple-touch-180x180-1.png"
    "web_capcut|CapCut|https://www.capcut.com/editor|https://sf16-web-tos-buz.capcutcdn-us.com/obj/capcut-web-buz-tx/pwa/512.png"
    "web_day_one|Day One|https://dayone.me|https://dayone.me/favicons/android-icon-192x192.png"
    "web_sonos|Sonos|https://play.sonos.com|https://play.sonos.com/assets/logo512x512.png"
  )
  local entry item name url icon changed=0
  for entry in "${webapps[@]}"; do
    IFS='|' read -r item name url icon <<<"$entry"
    if ! want "$item"; then continue; fi
    _apps_webapp "$name" "$url" "$icon"
    if write_changed; then changed=1; fi
  done

  # Retired web app (ChatGPT is a real app now, ai.codex): drop the launcher earlier runs made
  local retired="$HOME/.local/share/applications/webapp-chatgpt.desktop"
  if [[ -f "$retired" ]]; then
    run rm -f "$retired"
    changed=1
  fi

  if (( changed )) && have update-desktop-database; then
    run update-desktop-database "$HOME/.local/share/applications"
  fi
}

apps_run() {
  _apps_browsers
  _apps_desktop
  _apps_creative
  _apps_webapps                          # Exec= uses whichever browser is installed
  if want warp; then _apps_warp; fi      # last: a key fingerprint mismatch stops the module
}
