# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=base
MODULE_DESC="Core packages, Flatpak + Flathub, archive formats, firmware updates, rclone"
MODULE_PAGE=System
# id|default|needs|page|description
MODULE_ITEMS=(
  "core|on|||curl, git, gnupg, jq, fzf, flatpak + Flathub and other essentials"
  "archives|on|||7zip, zip, unzip, unar, zstd"
  "system_tools|on|||rsync, plocate, sensors, smartmontools, disks, fwupd, coredumps"
  "rclone|on|||rclone + fuse3 (Google Drive etc.)"
  "media_cli|on|||ffmpeg, imagemagick"
)
}

base_run() {
  local pkgs=(
    # essentials
    core=curl core=git core=ca-certificates core=gnupg core=jq core=fzf core=pciutils core=xdg-utils
    core=desktop-file-utils core=flatpak
    # archives (PikaOS ships File Roller; these are the formats it hands off to)
    archives=7zip archives=zip archives=unzip archives=unar archives=zstd
    # system
    system_tools=rsync system_tools=plocate system_tools=lm-sensors system_tools=smartmontools
    system_tools=gnome-disk-utility system_tools=fwupd
    system_tools=systemd-coredump          # keeps crash dumps: coredumpctl info <program>
    # cloud sync (Google Drive etc.); fuse3 is needed for 'rclone mount'
    rclone=rclone rclone=fuse3
    # media
    media_cli=ffmpeg media_cli=imagemagick
  )
  mapfile -t pkgs < <(pick_wanted "${pkgs[@]}")
  apt_install "${pkgs[@]}"
  if want core; then flatpak_ensure_flathub; fi
}
