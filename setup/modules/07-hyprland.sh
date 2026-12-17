# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=hyprland
MODULE_DESC="What Otter/PikaOS don't ship: image viewer, audio mixer, media keys, clipboard CLI"
MODULE_PAGE=Desktop
# id|default|needs|page|description
MODULE_ITEMS=(
  "imv|on|||imv (image viewer)"
  "pavucontrol|on|||pavucontrol (audio mixer)"
  "playerctl|on|||playerctl (media keys)"
  "wl_clipboard|on|||wl-clipboard (wl-copy/wl-paste)"
  "ghostty|on|||Ghostty terminal"
)
}

# Only what PikaOS's Otter desktop lacks (it has files, shots, lock, idle, OSD, Papers, mpv).

hyprland_run() {
  local pkgs=(
    imv=imv                                # image viewer (PikaOS sets none)
    pavucontrol=pavucontrol                # full audio mixer (per-app devices)
    playerctl=playerctl                    # media keys
    wl_clipboard=wl-clipboard              # wl-copy/wl-paste for the terminal and Neovim
    ghostty=ghostty                        # terminal (the personal module makes it the default)
  )
  mapfile -t pkgs < <(pick_wanted "${pkgs[@]}")
  apt_install "${pkgs[@]}"
}
