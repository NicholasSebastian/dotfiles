# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=shell
MODULE_DESC="zsh + plugins, Starship, modern CLI tools, fastfetch, lazygit, lazydocker"
MODULE_PAGE="Shell & runtimes"
# id|default|needs|page|description
MODULE_ITEMS=(
  "zsh|on|||zsh + autosuggestions + syntax highlighting"
  "tmux|on|||tmux"
  "zellij|alt|||Zellij (terminal multiplexer)"
  "starship|on|||Starship prompt"
  "fastfetch|on|||fastfetch"
  "cli_tools|on|||ripgrep, fd, bat, eza, fzf, zoxide, dust, tldr"
  "yazi|on|||yazi (terminal file manager)"
  "btop|on|||btop"
  "lazygit|on|||lazygit"
  "lazydocker|on|||lazydocker"
  "gum|on|||gum"
)
}

# The tool-path block in ~/.bashrc and ~/.zshrc comes from lib/env.sh; personal module sets up zsh.
shell_run() {
  local tools=(
    zsh=zsh
    zsh=zsh-autosuggestions                # fish-style suggestions as you type
    zsh=zsh-syntax-highlighting            # fish-style command colouring
    tmux=tmux                              # or tick zellij; one multiplexer is enough
    "zellij=|zellij"
    "starship=starship|starship"
    "fastfetch=fastfetch|fastfetch"
    "cli_tools=ripgrep|ripgrep"
    "cli_tools=fd-find|fd"
    "cli_tools=bat|bat"
    "cli_tools=eza|eza"
    "cli_tools=fzf|fzf"
    "cli_tools=zoxide|zoxide"
    "yazi=yazi|yazi"                       # terminal file manager
    "btop=btop|btop"
    "cli_tools=du-dust|dust"               # disk usage
    cli_tools=tealdeer                     # tldr
    "lazygit=lazygit|lazygit"
    "lazydocker=|lazydocker"
    "gum=|gum"
  )
  mapfile -t tools < <(pick_wanted "${tools[@]}")
  apt_or_mise "${tools[@]}"

  if ! want cli_tools; then return 0; fi

  # Debian ships bat and fd as batcat and fdfind
  local pair real alias_name
  for pair in batcat:bat fdfind:fd; do
    real="${pair%%:*}"; alias_name="${pair#*:}"
    if have "$real" && ! have "$alias_name"; then
      run mkdir -p "$HOME/.local/bin"
      run ln -sf "$(command -v "$real")" "$HOME/.local/bin/$alias_name"
    fi
  done

  # tldr pages: download once; tealdeer keeps them fresh itself after that
  if have tldr && [[ ! -d "${XDG_CACHE_HOME:-$HOME/.cache}/tealdeer/tldr-pages" ]]; then
    run tldr --update || soft_fail "tldr --update failed"
  fi
}
