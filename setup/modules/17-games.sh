# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=games
MODULE_DESC="Minecraft (official, CurseForge, Modrinth) + emulators"
MODULE_PAGE=Games
# id|default|needs|page|description
MODULE_ITEMS=(
  "minecraft|on|||Minecraft (official launcher)"
  "modrinth|on|||Modrinth App"
  "curseforge|on|||CurseForge (.deb)"
  "prism|alt|||Prism Launcher"
  "retroarch|on|||RetroArch (NES-PS1, GBA, DS, PSP)"
  "pcsx2|on|||PCSX2 (PS2)"
  "rpcs3|on|||RPCS3 (PS3)"
  "shadps4|alt|||shadPS4 (PS4, early)"
  "dolphin|on|||Dolphin (GameCube + Wii)"
  "cemu|on|||Cemu (Wii U)"
  "ryujinx|on|||Ryujinx (Switch)"
  "azahar|on|||Azahar (3DS)"
  "xemu|on|||xemu (original Xbox)"
  "flycast|alt|||Flycast (Dreamcast)"
  "heroic|alt|||Heroic Games Launcher (Epic/GOG)"
)
}

games_run() {
  local apps=(
    # Minecraft (CurseForge isn't on Flathub, see below)
    minecraft=com.mojang.Minecraft                   # official launcher (community-packaged Flatpak)
    modrinth=com.modrinth.ModrinthApp                # Modrinth App
    prism=org.prismlauncher.PrismLauncher            # apparently what Linux people typically use to play Minecraft

    # RetroArch covers older systems (NES-PS1, GBA, DS, PSP); standalone emulators below are newer.
    retroarch=org.libretro.RetroArch

    # Sony
    pcsx2=net.pcsx2.PCSX2                        # PS2
    rpcs3=net.rpcs3.RPCS3                        # PS3
    shadps4=net.shadps4.shadPS4                  # PS4 (early, limited compatibility)

    # Nintendo
    dolphin=org.DolphinEmu.dolphin-emu             # GameCube + Wii
    cemu=info.cemu.Cemu                         # Wii U
    ryujinx=io.github.ryubing.Ryujinx              # Switch (Ryubing, maintained Ryujinx fork)
    azahar=org.azahar_emu.Azahar                  # 3DS (Citra successor)

    # Microsoft / Sega
    xemu=app.xemu.xemu                          # original Xbox
    flycast=org.flycast.Flycast                  # Dreamcast

    # PC launchers: Steam and Lutris come with PikaOS (Lutris handles Epic/GOG)
    heroic=com.heroicgameslauncher.hgl          # alternative Epic/GOG launcher to Lutris
  )
  mapfile -t apps < <(pick_wanted "${apps[@]}")
  flatpak_install "${apps[@]}"

  # CurseForge: official .deb (the AppImage can't handle curseforge:// links); TLS only, no hash.
  if want curseforge; then
    if pkg_installed curseforge; then
      info "CurseForge already installed"
    else
      local deb="$MODULE_TMP/curseforge-latest-linux.deb"
      if download https://curseforge.overwolf.com/downloads/curseforge-latest-linux.deb "$deb"; then
        apt_install "$deb"
      else
        soft_fail "CurseForge download failed. Get it from https://www.curseforge.com/download/app"
      fi
    fi
  fi

  if want retroarch pcsx2 rpcs3 shadps4 dolphin cemu ryujinx azahar xemu flycast; then
    followup manual "Emulators need BIOS/firmware/keys from consoles you own (PS2 BIOS, PS3 firmware from Sony, Switch keys)."
  fi
  if want retroarch; then
    followup manual "PS1: use RetroArch's Beetle PSX or SwanStation core (DuckStation dropped its Flatpak)."
  fi
}
