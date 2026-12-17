# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=fonts
MODULE_DESC="JetBrains Mono + Iosevka Nerd Fonts, Noto, emoji, CJK, Microsoft core fonts"
MODULE_PAGE=Desktop
# id|default|needs|page|description
MODULE_ITEMS=(
  "noto|on|||Noto, emoji, CJK"
  "mscore|on|||Microsoft core fonts"
  "nerd_fonts|on|||JetBrains Mono + Iosevka Nerd Fonts"
)
}

fonts_run() {
  if want noto; then apt_install fonts-noto-core fonts-noto-color-emoji fonts-noto-cjk; fi

  # Microsoft core fonts (Arial, Times New Roman...). Needs the contrib repo.
  if ! want mscore; then
    :
  elif pkg_installed ttf-mscorefonts-installer; then
    info "Microsoft core fonts already installed"
  elif apt_available ttf-mscorefonts-installer; then
    debconf_preseed 'ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true'
    apt_install ttf-mscorefonts-installer
  else
    warn "ttf-mscorefonts-installer not available (contrib repo off?), skipping"
  fi

  # Nerd Fonts from the latest release (GitHub sha256); font-file check lets failed installs retry.
  local nerd_fonts=(
    JetBrainsMono                          # code
    Iosevka                                # narrow alternative
  )
  local font dir changed=0
  if ! want nerd_fonts; then nerd_fonts=(); fi
  for font in "${nerd_fonts[@]}"; do
    dir="$HOME/.local/share/fonts/${font}Nerd"
    if compgen -G "$dir/*.ttf" >/dev/null; then
      info "$font Nerd Font already installed"
      continue
    fi
    if gh_download_latest ryanoasis/nerd-fonts "^${font}\\.tar\\.xz\$" "$MODULE_TMP/$font.tar.xz"; then
      run mkdir -p "$dir"
      run tar -xJf "$MODULE_TMP/$font.tar.xz" -C "$dir"
      changed=1
    else
      soft_fail "Nerd Font $font couldn't be downloaded"
    fi
  done
  if (( changed )); then run fc-cache -f; fi
}
