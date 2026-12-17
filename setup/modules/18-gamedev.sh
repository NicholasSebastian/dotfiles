# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=gamedev
MODULE_DESC="Godot (C#/.NET), Blender, Tiled, Audacity, Aseprite (built from source)"
MODULE_PAGE=Games
# The GodotSharp Flatpak bundles its own .NET 8 SDK
# id|default|needs|page|description
MODULE_ITEMS=(
  "blender|on|||Blender"
  "godot|on|||Godot (C#/.NET)"
  "godot_std|alt|||Godot (standard, GDScript only)"
  "unity|alt|||Unity Hub"
  "tiled|on|||Tiled"
  "audacity|on|||Audacity"
  "pixelorama|alt|||Pixelorama"
  "aseprite|on|||Aseprite (built from source)"
)
}

_gamedev_apps() {
  if want blender; then
    apt_install blender                    # PikaOS build with GPU compute support
  fi

  local apps=(
    godot=org.godotengine.GodotSharp       # Godot with C#/.NET
    godot_std=org.godotengine.Godot        # standard Godot (GDScript only)
    unity=com.unity.UnityHub               # Unity
    tiled=org.mapeditor.Tiled              # tilemap editor
    audacity=org.audacityteam.Audacity     # sound editing
    pixelorama=com.orama_interactive.Pixelorama # pixel art
  )
  mapfile -t apps < <(pick_wanted "${apps[@]}")
  flatpak_install "${apps[@]}"
}

# --- Aseprite ----------------------------------------------------------------

# Latest release, built with its own script; see github.com/aseprite/aseprite/blob/main/INSTALL.md
_gamedev_aseprite() {
  local dir="$SRC_DIR/aseprite" bin="$SRC_DIR/aseprite/build/bin/aseprite"

  # Build dependencies from INSTALL.md (apt skips what runtimes already installed)
  local deps=(
    g++ clang cmake ninja-build unzip
    libx11-dev libxcursor-dev libxi-dev libxrandr-dev
    libgl1-mesa-dev libfontconfig1-dev
  )
  apt_install "${deps[@]}"

  local tag=""
  if is_dry; then
    if [[ -x "$bin" ]]; then
      info "Built: $(git -C "$dir" describe --tags --exact-match 2>/dev/null || echo 'unknown version'); rebuilds only if the latest release tag differs"
    fi
    cmd "look up the latest aseprite/aseprite release tag"
  else
    tag="$(gh_latest_tag aseprite/aseprite || true)"
    [[ -n "$tag" ]] || die "Couldn't find the latest Aseprite release tag"
    info "Latest Aseprite release: $tag"
    if [[ -x "$bin" ]] && [[ "$(git -C "$dir" describe --tags --exact-match 2>/dev/null || true)" == "$tag" ]]; then
      info "Aseprite $tag is already built"
      return 0
    fi
  fi

  # Source
  if [[ -d "$dir/.git" ]]; then
    run git -C "$dir" fetch --tags
    run git -C "$dir" checkout "${tag:-<latest tag>}"
    run git -C "$dir" submodule update --init --recursive
  else
    run mkdir -p "$SRC_DIR"
    run git clone --recursive --branch "${tag:-<latest tag>}" https://github.com/aseprite/aseprite.git "$dir"
  fi

  # --auto --norun; Skia is prebuilt; CMakeCache.txt/.build reset first, compiled objects kept.
  run rm -rf "$dir/.build" "$dir/build/CMakeCache.txt"
  run_in "$dir" ./build.sh --auto --norun

  # Command and launcher entry
  run mkdir -p "$HOME/.local/bin"
  run ln -sf "$bin" "$HOME/.local/bin/aseprite"
  write_file "$HOME/.local/share/applications/aseprite.desktop" 0644 <<EOF
[Desktop Entry]
Type=Application
Name=Aseprite
Comment=Animated sprite editor and pixel art tool
Exec=$bin %F
Icon=$dir/data/icons/ase256.png
Terminal=false
Categories=Graphics;2DGraphics;RasterGraphics;
MimeType=image/x-aseprite;
EOF

  followup manual "Aseprite's EULA allows building for personal use, not redistributing. Re-run './setup.sh --only gamedev.aseprite' to update."
}

gamedev_run() {
  _gamedev_apps
  if want aseprite; then
    _gamedev_aseprite
  fi
}
