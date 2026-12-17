# shellcheck shell=bash
# Settings; override any for one run from the env, e.g. AI_DIR=/data/AI ./setup.sh --only ai.comfyui

: "${JAVA_VERSION:=27}"                  # Temurin major version (falls back to OpenJDK)
: "${DOTFILES_REPO:=https://github.com/NicholasSebastian/dotfiles.git}"   # dotfiles module: cloned by 'chezmoi init' on a new machine

: "${AI_DIR:=$HOME/AI}"                  # ComfyUI workspace
: "${APPS_DIR:=$HOME/Applications}"      # AppImages
: "${SRC_DIR:=$HOME/src}"                # source builds (Aseprite)
: "${VM_DIR:=$HOME/VMs}"                 # virtio driver ISO

: "${LOG_DIR:=${XDG_STATE_HOME:-$HOME/.local/state}/setup}"
