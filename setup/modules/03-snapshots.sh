# shellcheck shell=bash
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "Modules are sourced by setup.sh, not run directly." >&2; exit 1; }

# shellcheck disable=SC2034  # header variables are read by setup.sh after sourcing
{
MODULE_ID=snapshots
MODULE_DESC="Timeshift snapshots + ufw firewall"
MODULE_PAGE=System
# id|default|needs|page|description
MODULE_ITEMS=(
  "timeshift|on|||Timeshift snapshots"
  "ufw|on|||ufw firewall (deny incoming, allow outgoing)"
)
}

snapshots_run() {
  if want timeshift; then
    apt_install timeshift
    if [[ ! -f /etc/timeshift/timeshift.json ]]; then
      followup manual "Open Timeshift once and choose BTRFS (if root is btrfs) or RSYNC, plus a schedule."
    fi
  fi

  if want ufw; then
    apt_install ufw
    # ufw.conf is world-readable (no sudo, works in dry-run); an enabled firewall keeps your defaults.
    if grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; then
      info "ufw is already enabled"
    else
      run sudo ufw default deny incoming
      run sudo ufw default allow outgoing
      run sudo ufw --force enable
    fi
  fi
}
