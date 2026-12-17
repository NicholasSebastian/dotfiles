#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# post-install setup for PikaOS; modules in modules/NN-<id>.sh are sourced, not run.

set -Eeuo pipefail
shopt -s inherit_errexit

SETUP_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"

# shellcheck source=config.sh
source "$SETUP_DIR/config.sh"
# shellcheck source=lib/core.sh
source "$SETUP_DIR/lib/core.sh"
# shellcheck source=lib/pkg.sh
source "$SETUP_DIR/lib/pkg.sh"
# shellcheck source=lib/github.sh
source "$SETUP_DIR/lib/github.sh"
# shellcheck source=lib/env.sh
source "$SETUP_DIR/lib/env.sh"

usage() {
  cat <<EOF
Usage: ${0##*/} [options] [module|module.item...]

  (no options)      tick what to install on a few checklist pages (defaults
                    pre-ticked; Tab ticks, Enter next page, Ctrl-B back, Esc quits)
  --all             every module with its on and off items ('alt' items only
                    when named)
  --only a,b        only these, plus what they need: a module name runs its
                    on/off items, module.item (e.g. ai.claude) one item
  --skip a,b        leave these out (module or module.item); items that need
                    them are left out too
  --yes, -y         no menu: run the 'on' items (or the --only/--all ones)
  --force           don't ask before risky modules ([!] in the menu, 'risky'
                    in --list); --yes alone still asks
                    (cleanup always asks, even with --force)
  --dry-run         show what would happen; no sudo, no network, no changes
  --list            list modules, their items (on/off/alt) and what each needs
  -h, --help        this help

Module names given without a flag work like --only; --pick is the old name
for the checklist. Run 'pikman upgrade' first. Logs: $LOG_DIR
EOF
}

# --- Registry ----------------------------------------------------------------

# Checklist pages, in display order; every module and item names one of them.
PAGES=(System "Shell & runtimes" Desktop Development AI Apps "Web apps" Creative Games Virtualization)

declare -a MOD_ORDER=() ITEMS=()     # ITEMS: item keys (module.item) in file, then declaration order
declare -A MOD_DESC=() MOD_PAGE=() MOD_RISKY=() MOD_NUM=() MOD_ITEMS=()
declare -A ITEM_DESC=() ITEM_DEFAULT=() ITEM_NEEDS=() ITEM_PAGE=()

in_pages() {
  local p
  for p in "${PAGES[@]}"; do
    if [[ "$p" == "$1" ]]; then return 0; fi
  done
  return 1
}

# label KEY: how an item is shown: "mod" when the item is named like its module, else "mod.item".
label() {
  local m="${1%%.*}" i="${1#*.}"
  if [[ "$m" == "$i" ]]; then printf '%s' "$m"; else printf '%s' "$1"; fi
}

load_modules() {
  local f base num id entry iid idef ineeds ipage idesc key k n nm km ids
  for f in "$SETUP_DIR"/modules/[0-9][0-9]-*.sh; do
    [[ -e "$f" ]] || die "No modules found in $SETUP_DIR/modules"
    base="${f##*/}"; base="${base%.sh}"
    num="${base%%-*}"; id="${base#*-}"

    unset MODULE_ID MODULE_DESC MODULE_PAGE MODULE_RISKY
    MODULE_ITEMS=()
    # Modules are shellchecked on their own, so the dynamic path isn't resolved here.
    # shellcheck source=/dev/null
    source "$f"

    [[ "${MODULE_ID:-}" == "$id" ]] || die "$base: MODULE_ID '${MODULE_ID:-}' doesn't match the file name"
    declare -F "${id}_run" >/dev/null || die "$base: no ${id}_run function"
    [[ -n "${MODULE_DESC:-}" ]] || die "$base: MODULE_DESC is empty"
    in_pages "${MODULE_PAGE:-}" || die "$base: MODULE_PAGE '${MODULE_PAGE:-}' is not one of the pages"
    (( ${#MODULE_ITEMS[@]} )) || die "$base: MODULE_ITEMS is empty"

    MOD_ORDER+=("$id")
    MOD_NUM[$id]="$num"
    MOD_DESC[$id]="$MODULE_DESC"
    MOD_PAGE[$id]="$MODULE_PAGE"
    MOD_RISKY[$id]="${MODULE_RISKY:-0}"

    ids=""
    for entry in "${MODULE_ITEMS[@]}"; do
      IFS='|' read -r iid idef ineeds ipage idesc <<<"$entry"
      [[ "$iid" =~ ^[a-z0-9_]+$ ]] || die "$base: bad item id '$iid'"
      key="$id.$iid"
      [[ -z "${ITEM_DEFAULT[$key]:-}" ]] || die "$base: duplicate item '$iid'"
      [[ "$idef" == on || "$idef" == off || "$idef" == alt ]] || die "$base: item '$iid' default must be on, off or alt"
      if [[ -n "$ipage" ]]; then in_pages "$ipage" || die "$base: item '$iid' has unknown page '$ipage'"; fi
      [[ -n "$idesc" ]] || die "$base: item '$iid' has no description"

      ITEMS+=("$key")
      ITEM_DEFAULT[$key]="$idef"
      ITEM_NEEDS[$key]="$ineeds"
      ITEM_PAGE[$key]="${ipage:-$MODULE_PAGE}"
      ITEM_DESC[$key]="$idesc"
      ids+=" $iid"
    done
    MOD_ITEMS[$id]="${ids# }"
    # A lone item stands for the module, so it is shown and named as the module.
    (( ${#MODULE_ITEMS[@]} > 1 )) || [[ "$iid" == "$id" ]] || die "$base: the only item must be called '$id', not '$iid'"
  done

  # Needs must exist and come from the same or an earlier module, so run order = file order
  for k in "${ITEMS[@]}"; do
    for n in ${ITEM_NEEDS[$k]}; do
      [[ -n "${ITEM_DEFAULT[$n]:-}" ]] || die "$k needs unknown item '$n'"
      nm="${n%%.*}"; km="${k%%.*}"
      (( 10#${MOD_NUM[$nm]} <= 10#${MOD_NUM[$km]} )) || die "$k needs $n, which runs later"
    done
  done
}

list_modules() {
  local id iid key risky def n needs
  printf '  %-3s %-17s %-6s %-17s %s\n' "#" "module" "risky" "page" "description"
  for id in "${MOD_ORDER[@]}"; do
    if (( MOD_RISKY[$id] )); then risky="${C_YELLOW}yes${C_RESET}   "; else risky="      "; fi
    printf '  %-3s %-17s %s %-17s %s\n' "${MOD_NUM[$id]}" "$id" "$risky" "${MOD_PAGE[$id]}" "${MOD_DESC[$id]}"
    for iid in ${MOD_ITEMS[$id]}; do
      key="$id.$iid"
      case "${ITEM_DEFAULT[$key]}" in
        on) def="${C_GREEN}on ${C_RESET}" ;;
        *)  def="${C_DIM}${ITEM_DEFAULT[$key]}${C_RESET}" ;;
      esac
      needs=""
      for n in ${ITEM_NEEDS[$key]}; do needs+="${needs:+ }$(label "$n")"; done
      printf '        %-22s %s  %-30s %s\n' "$iid" "$def" "${needs:--}" "${ITEM_DESC[$key]}"
    done
  done
}

# --- Arguments ---------------------------------------------------------------

DRY_RUN=0 FORCE=0 ASSUME_YES=0 LIST=0 MODE=menu
declare -a ONLY=() SKIP=()

# add_ids ARRAY LIST: append the ids in a comma/space separated LIST to ARRAY.
add_ids() {
  local -n _arr="$1"; local IFS=', ' _id; local -a _ids
  read -ra _ids <<<"$2"
  for _id in "${_ids[@]}"; do if [[ -n "$_id" ]]; then _arr+=("$_id"); fi; done
}

parse_args() {
  while (( $# )); do
    case "$1" in
      --all)       MODE=all ;;
      --only)      (( $# > 1 )) || die "--only needs a list"; add_ids ONLY "$2"; MODE=only; shift ;;
      --only=*)    add_ids ONLY "${1#*=}"; MODE=only ;;
      --skip)      (( $# > 1 )) || die "--skip needs a list"; add_ids SKIP "$2"; shift ;;
      --skip=*)    add_ids SKIP "${1#*=}" ;;
      --yes|-y)    ASSUME_YES=1 ;;
      --force)     FORCE=1 ;;
      --dry-run)   DRY_RUN=1 ;;
      --list)      LIST=1 ;;
      --pick)      MODE=menu ;;
      -h|--help)   usage; exit 0 ;;
      -*)          die "Unknown option: $1 (see --help)" ;;
      *)           add_ids ONLY "$1"; MODE=only ;;
    esac
    shift
  done
}

# resolve_ids only|skip TOKEN...: print the item keys the tokens (module or module.item) stand for.
# A module is its on+off items for 'only' (alt items need naming) and all its items for 'skip'.
# Errors go to stderr: callers capture stdout.
resolve_ids() {
  local mode="$1" tok iid key; shift
  for tok in "$@"; do
    if [[ -n "${ITEM_DEFAULT[$tok]:-}" ]]; then
      printf '%s\n' "$tok"
    elif [[ -n "${MOD_NUM[$tok]:-}" ]]; then
      for iid in ${MOD_ITEMS[$tok]}; do
        key="$tok.$iid"
        if [[ "$mode" == skip || "${ITEM_DEFAULT[$key]}" != alt ]]; then printf '%s\n' "$key"; fi
      done
    else
      die "Unknown module or item: $tok (see --list)" >&2
    fi
  done
}

# resolve_keys ARRAY MODE TOKEN...: ARRAY = resolve_ids output (die runs in the substitution and exits us).
resolve_keys() {
  local -n _keys="$1"; local out k
  out="$(resolve_ids "${@:2}")"
  _keys=()
  while IFS= read -r k; do
    if [[ -n "$k" ]]; then _keys+=("$k"); fi
  done <<<"$out"
}

# --- Selection ---------------------------------------------------------------

# ITEM_ON: selected keys (what want reads); ITEM_AUTO: pulled in as a need; ITEM_REASON: why a
# selected item was dropped; SKIPPED: keys named by --skip.
declare -A ITEM_ON=() ITEM_AUTO=() ITEM_REASON=() SKIPPED=() STATUS=() REASON=()
declare -a RUN_ORDER=()

# Settle ITEM_ON: drop --skip items, pull in needs, drop what lacks a need, drop unused pulled-in
# items. Safe to repeat on its own output.
resolve_selection() {
  local k n j changed needed
  for k in "${!ITEM_ON[@]}"; do
    if [[ -n "${SKIPPED[$k]:-}" ]]; then unset 'ITEM_ON[$k]'; ITEM_REASON[$k]="--skip"; fi
  done

  changed=1
  while (( changed )); do
    changed=0
    for k in "${!ITEM_ON[@]}"; do
      for n in ${ITEM_NEEDS[$k]}; do
        if [[ -z "${ITEM_ON[$n]:-}" && -z "${SKIPPED[$n]:-}" ]]; then
          ITEM_ON[$n]=1; ITEM_AUTO[$n]=1; changed=1
        fi
      done
    done
  done

  changed=1
  while (( changed )); do
    changed=0
    for k in "${!ITEM_ON[@]}"; do
      for n in ${ITEM_NEEDS[$k]}; do
        [[ -z "${ITEM_ON[$n]:-}" ]] || continue
        if [[ -z "${ITEM_AUTO[$k]:-}" ]]; then
          if [[ -n "${SKIPPED[$n]:-}" ]]; then
            ITEM_REASON[$k]="needs $(label "$n"), which was skipped"
          else
            ITEM_REASON[$k]="needs $(label "$n"), which was left out"
          fi
        fi
        unset 'ITEM_ON[$k]' 'ITEM_AUTO[$k]'
        changed=1
        break
      done
    done
  done

  changed=1
  while (( changed )); do
    changed=0
    for k in "${!ITEM_AUTO[@]}"; do
      needed=0
      for j in "${!ITEM_ON[@]}"; do
        if [[ " ${ITEM_NEEDS[$j]} " == *" $k "* ]]; then needed=1; break; fi
      done
      if (( ! needed )); then unset 'ITEM_ON[$k]' 'ITEM_AUTO[$k]'; changed=1; fi
    done
  done
}

# --- Menu: one checklist page per category, then a review page ---------------

declare -A TICK=()                      # keys currently ticked in the menu
declare -a MENU_KEYS=() MENU_LINES=()   # lines of the page (or review) being shown, and their keys
MENU_ACTION="" MENU_COUNT=0 MENU_MODS=0

# menu_page_items PAGE: the offerable items of PAGE, in ITEMS order.
menu_page_items() {
  local k m mark
  MENU_KEYS=(); MENU_LINES=()
  for k in "${ITEMS[@]}"; do
    if [[ "${ITEM_PAGE[$k]}" != "$1" || -n "${SKIPPED[$k]:-}" ]]; then continue; fi
    m="${k%%.*}"; mark=""
    if (( MOD_RISKY[$m] )); then mark="[!] "; fi
    MENU_KEYS+=("$k")
    MENU_LINES+=("$(printf '%-26s %s%s' "$(label "$k")" "$mark" "${ITEM_DESC[$k]}")")
  done
}

# menu_review_items: resolve the ticks (needs get pulled in) and list what would run.
menu_review_items() {
  local k last=""
  ITEM_ON=(); ITEM_AUTO=(); ITEM_REASON=()
  for k in "${!TICK[@]}"; do ITEM_ON[$k]=1; done
  resolve_selection
  MENU_LINES=(); MENU_COUNT=0; MENU_MODS=0
  for k in "${ITEMS[@]}"; do
    [[ -n "${ITEM_ON[$k]:-}" ]] || continue
    MENU_COUNT=$(( MENU_COUNT + 1 ))
    if [[ "${k%%.*}" != "$last" ]]; then last="${k%%.*}"; MENU_MODS=$(( MENU_MODS + 1 )); fi
    if [[ -n "${ITEM_AUTO[$k]:-}" ]]; then MENU_LINES+=("$(label "$k") (+dep)"); else MENU_LINES+=("$(label "$k")"); fi
  done
  if (( MENU_COUNT == 0 )); then MENU_LINES=("(nothing ticked)"); fi
  ITEM_ON=(); ITEM_AUTO=(); ITEM_REASON=()
}

# menu_page_fzf PAGE P N: sets MENU_ACTION (next|back) and the page's ticks. Enter with nothing
# ticked is an empty page: fzf's {+n} would otherwise name the line under the cursor.
menu_page_fzf() {
  local page="$1" i k idx out load="load:"
  local -a res=()
  for i in "${!MENU_KEYS[@]}"; do
    if [[ -n "${TICK[${MENU_KEYS[$i]}]:-}" ]]; then load+="pos($(( i + 1 )))+toggle+"; fi
  done
  # shellcheck disable=SC2016  # $FZF_SELECT_COUNT is expanded by fzf's shell, not here
  out="$(printf '%s\n' "${MENU_LINES[@]}" | fzf --multi --no-sort --layout=reverse --with-shell 'bash -c' \
    --prompt="$page> " --marker='✓ ' \
    --header="Page $2/$3 · $page — Tab ticks/unticks, Enter next page, Ctrl-B previous page, Esc quits. [!] asks again before changing boot/login state." \
    --bind "${load}first" --bind 'tab:toggle' \
    --bind 'enter:become(echo next; if [[ $FZF_SELECT_COUNT -gt 0 ]]; then printf "%s\n" {+n}; fi)' \
    --bind 'ctrl-b:become(echo back; if [[ $FZF_SELECT_COUNT -gt 0 ]]; then printf "%s\n" {+n}; fi)')" || exit 0
  mapfile -t res <<<"$out"
  MENU_ACTION="${res[0]:-}"
  for k in "${MENU_KEYS[@]}"; do unset 'TICK[$k]'; done
  for idx in "${res[@]:1}"; do
    if [[ "$idx" =~ ^[0-9]+$ ]]; then TICK[${MENU_KEYS[$idx]}]=1; fi
  done
}

# menu_page_text PAGE P N: the same without fzf; numbers toggle, Enter = next page.
menu_page_text() {
  local page="$1" i k mark reply t
  local -a toks=()
  while true; do
    printf '\n== Page %s/%s: %s ==\n' "$2" "$3" "$page"
    for i in "${!MENU_KEYS[@]}"; do
      k="${MENU_KEYS[$i]}"
      if [[ -n "${TICK[$k]:-}" ]]; then mark=x; else mark=' '; fi
      printf '  %2d) [%s] %s\n' "$(( i + 1 ))" "$mark" "${MENU_LINES[$i]}"
    done
    printf 'Numbers toggle ticks, Enter next page, b back, q quit: '
    IFS= read -r reply </dev/tty || exit 0
    case "$reply" in
      "")  MENU_ACTION=next; return 0 ;;
      b|B) MENU_ACTION=back; return 0 ;;
      q|Q) exit 0 ;;
    esac
    add_ids toks "$reply"
    for t in "${toks[@]}"; do
      if [[ "$t" =~ ^[0-9]+$ ]] && (( t >= 1 && t <= ${#MENU_KEYS[@]} )); then
        k="${MENU_KEYS[$(( t - 1 ))]}"
        if [[ -n "${TICK[$k]:-}" ]]; then unset 'TICK[$k]'; else TICK[$k]=1; fi
      else
        warn "Not a number from the list: $t"
      fi
    done
    toks=()
  done
}

# menu_review_fzf / menu_review_text: sets MENU_ACTION (run|back).
menu_review_fzf() {
  local out
  out="$(printf '%s\n' "${MENU_LINES[@]}" | fzf --no-sort --layout=reverse --with-shell 'bash -c' \
    --prompt='review> ' \
    --header="Review: $MENU_COUNT items in $MENU_MODS modules — Enter runs, Ctrl-B goes back, Esc quits" \
    --bind 'enter:become(echo run)' --bind 'ctrl-b:become(echo back)')" || exit 0
  MENU_ACTION="$out"
}

menu_review_text() {
  local reply
  while true; do
    printf '\nReview: %s items in %s modules\n' "$MENU_COUNT" "$MENU_MODS"
    printf '  %s\n' "${MENU_LINES[@]}"
    printf 'Enter runs, b back, q quit: '
    IFS= read -r reply </dev/tty || exit 0
    case "$reply" in
      "")  MENU_ACTION=run; return 0 ;;
      b|B) MENU_ACTION=back; return 0 ;;
      q|Q) exit 0 ;;
    esac
  done
}

# Ticks the items to run into ITEM_ON (choose_items resolves their needs afterwards).
pick_menu() {
  local k p pi=0 np
  local -a pages=()
  local -A offered=()
  for k in "${ITEMS[@]}"; do
    if [[ "${ITEM_DEFAULT[$k]}" == on && -z "${SKIPPED[$k]:-}" ]]; then TICK[$k]=1; fi
    if [[ -z "${SKIPPED[$k]:-}" ]]; then offered[${ITEM_PAGE[$k]}]=1; fi
  done
  for p in "${PAGES[@]}"; do
    if [[ -n "${offered[$p]:-}" ]]; then pages+=("$p"); fi
  done
  np="${#pages[@]}"

  while true; do
    if (( pi < np )); then
      menu_page_items "${pages[$pi]}"
      if have fzf; then menu_page_fzf "${pages[$pi]}" "$(( pi + 1 ))" "$np"; else menu_page_text "${pages[$pi]}" "$(( pi + 1 ))" "$np"; fi
      case "$MENU_ACTION" in
        next) pi=$(( pi + 1 )) ;;
        back) if (( pi > 0 )); then pi=$(( pi - 1 )); fi ;;
        *)    exit 0 ;;
      esac
    else
      menu_review_items
      if have fzf; then menu_review_fzf; else menu_review_text; fi
      case "$MENU_ACTION" in
        run)  break ;;
        back) pi=$(( np - 1 )); if (( pi < 0 )); then pi=0; fi ;;
        *)    exit 0 ;;
      esac
    fi
  done
  for k in "${!TICK[@]}"; do ITEM_ON[$k]=1; done
}

# Pick the items from the arguments or the menu, settle their needs, and list the modules to run.
choose_items() {
  local k last=""
  local -a only_keys=() skip_keys=()
  resolve_keys only_keys only "${ONLY[@]}"
  resolve_keys skip_keys skip "${SKIP[@]}"
  for k in "${skip_keys[@]}"; do SKIPPED[$k]=1; done

  case "$MODE" in
    all)  for k in "${ITEMS[@]}"; do if [[ "${ITEM_DEFAULT[$k]}" != alt ]]; then ITEM_ON[$k]=1; fi; done ;;
    only) for k in "${only_keys[@]}"; do ITEM_ON[$k]=1; done ;;
    menu)
      if (( ASSUME_YES )); then
        for k in "${ITEMS[@]}"; do if [[ "${ITEM_DEFAULT[$k]}" == on ]]; then ITEM_ON[$k]=1; fi; done
      else
        has_tty || die "No terminal for the menu: use --yes, --all or --only"
        pick_menu
      fi ;;
  esac
  resolve_selection

  for k in "${ITEMS[@]}"; do
    if [[ -n "${ITEM_ON[$k]:-}" && "${k%%.*}" != "$last" ]]; then last="${k%%.*}"; RUN_ORDER+=("$last"); fi
  done
}

# --- Running -----------------------------------------------------------------

# Run a function in an isolated strict subshell; result in STEP_RC (0 ok, 3 skipped), not `||`.
STEP_RC=0
run_step() {
  local id="$1" fn="$2"
  set +e
  (
    set -Eeuo pipefail
    trap 'on_err "$?" "${BASH_SOURCE[0]:-$0}" "$LINENO" "$BASH_COMMAND"' ERR
    MODULE="$id"
    MODULE_TMP="$SETUP_TMP/mod-$id"
    mkdir -p "$MODULE_TMP"
    cd "$HOME"
    "$fn"
  )
  STEP_RC=$?
  set -e
  hash -r
}

# selected_items MODULE: print the ids of the module's selected items, in declaration order.
selected_items() {
  local iid
  for iid in ${MOD_ITEMS[$1]}; do
    if [[ -n "${ITEM_ON[$1.$iid]:-}" ]]; then printf '%s\n' "$iid"; fi
  done
}

# drop_unrunnable MODULE: unselect items whose needs didn't come through (other module not ok, or
# the item itself was dropped), then those needing a dropped item of this module.
drop_unrunnable() {
  local id="$1" iid k n nm changed=1
  for iid in ${MOD_ITEMS[$id]}; do
    k="$id.$iid"
    [[ -n "${ITEM_ON[$k]:-}" ]] || continue
    for n in ${ITEM_NEEDS[$k]}; do
      nm="${n%%.*}"
      [[ "$nm" != "$id" ]] || continue
      if [[ "${STATUS[$nm]:-}" != ok ]]; then
        unset 'ITEM_ON[$k]'
        ITEM_REASON[$k]="needs $(label "$n"), but $nm ${STATUS[$nm]:-did not run}"
        break
      elif [[ -z "${ITEM_ON[$n]:-}" ]]; then
        unset 'ITEM_ON[$k]'
        ITEM_REASON[$k]="needs $(label "$n"), which didn't run"
        break
      fi
    done
  done
  while (( changed )); do
    changed=0
    for iid in ${MOD_ITEMS[$id]}; do
      k="$id.$iid"
      [[ -n "${ITEM_ON[$k]:-}" ]] || continue
      for n in ${ITEM_NEEDS[$k]}; do
        if [[ "${n%%.*}" == "$id" && -z "${ITEM_ON[$n]:-}" ]]; then
          unset 'ITEM_ON[$k]'
          ITEM_REASON[$k]="needs $(label "$n"), which didn't run"
          changed=1
          break
        fi
      done
    done
  done
}

run_modules() {
  local id i=0 n="${#RUN_ORDER[@]}" chosen
  local -a ids=() declared=()
  for id in "${RUN_ORDER[@]}"; do
    i=$(( i + 1 ))
    drop_unrunnable "$id"
    mapfile -t ids < <(selected_items "$id")
    if (( ${#ids[@]} == 0 )); then
      log "[$i/$n] $id - skipped"
      STATUS[$id]=skipped; REASON[$id]="none of its items can run (see below)"
      warn "${REASON[$id]}"
      continue
    fi

    log "[$i/$n] $id - ${MOD_DESC[$id]}"
    read -ra declared <<<"${MOD_ITEMS[$id]}"
    if (( ${#declared[@]} > 1 )); then
      chosen="${ids[*]}"
      info "Items: ${chosen// /, }"
    fi
    run_step "$id" "${id}_run"
    # Exit 3 is a skip only if the reason file exists; otherwise 3 is a failure.
    if (( STEP_RC == 0 )); then
      STATUS[$id]=ok
    elif (( STEP_RC == 3 )) && [[ -f "$RUN_DIR/skip.$id" ]]; then
      STATUS[$id]=skipped; REASON[$id]="$(<"$RUN_DIR/skip.$id")"
    else
      STATUS[$id]=failed; err "$id failed (exit $STEP_RC); continuing with the next module"
    fi
  done
}

# Stop apt from installing another display manager (already installed ones are left alone).
block_display_managers() {
  local dm
  local -a blocked=()
  for dm in gdm3 sddm lightdm lxdm xdm slim wdm nodm ly; do
    pkg_installed "$dm" || blocked+=("$dm")
  done
  (( ${#blocked[@]} )) || return 0
  printf '%s\n' \
    "# Written by ~/.config/setup: no extra display managers (you use otter-greeter or greetd)." \
    "Package: ${blocked[*]}" \
    "Pin: release *" \
    "Pin-Priority: -1" | write_file /etc/apt/preferences.d/99-no-display-managers
}

preflight() {
  apt_update                               # once for the whole run
  apt_install curl ca-certificates gnupg jq
  block_display_managers
}

# Safety net: if the login screen changed without a module meaning to, switch it back.
check_display_manager() {
  local before="$1" expected after
  expected="$(cat "$RUN_DIR/dm_expected" 2>/dev/null || printf '%s' "$before")"
  after="$(dm_unit)"
  if is_dry || [[ -z "$expected" || "$after" == "$expected" ]]; then return 0; fi
  warn "Login screen changed to '${after:-none}', restoring '$expected'"
  if ! sudo systemctl enable --force "$expected"; then
    followup manual "Couldn't restore the login screen: run 'sudo systemctl enable --force $expected'"
  fi
}

# --- Logging & cleanup -------------------------------------------------------

LOGGER_PID="" KEEPALIVE_PID="" OUT_FD="" ERR_FD=""

# Terminal output is unchanged; the log gets timestamps, no colours, final \r states (awk: fast).
log_writer() {
  tee >(awk '{ sub(/.*\r/, ""); gsub(/\033\[[0-9;?]*[A-Za-z]/, "")
               print strftime("%F %T"), $0; fflush() }' >>"$1")
  wait "$!"                              # until the log file is written
}

start_logging() {
  mkdir -p "$LOG_DIR"
  LOG_FILE="$LOG_DIR/setup-$TS.log"
  ln -sfn "${LOG_FILE##*/}" "$LOG_DIR/latest.log"
  exec {OUT_FD}>&1 {ERR_FD}>&2
  exec > >(log_writer "$LOG_FILE") 2>&1
  LOGGER_PID=$!
}

cleanup() {
  local rc=$? i
  if [[ -n "$KEEPALIVE_PID" ]]; then kill "$KEEPALIVE_PID" 2>/dev/null || true; fi
  if [[ -n "$LOGGER_PID" ]]; then
    exec 1>&"$OUT_FD" 2>&"$ERR_FD"      # close the pipe so the logger drains
    for (( i = 0; i < 10; i++ )); do
      kill -0 "$LOGGER_PID" 2>/dev/null || break
      sleep 0.2
    done
  fi
  if [[ -n "${SETUP_TMP:-}" && -d "$SETUP_TMP" ]]; then rm -rf "$SETUP_TMP"; fi
  exit "$rc"
}

start_sudo() {
  info "Asking for your password once; sudo is used only for commands that need it"
  sudo -v || die "sudo is required"
  # Keep the sudo timestamp fresh until we exit (killed in cleanup)
  ( while sleep 50; do sudo -n true 2>/dev/null || exit 0; done ) >/dev/null 2>&1 &
  KEEPALIVE_PID=$!
}

# --- Summary -----------------------------------------------------------------

# collect_skips ARRAY: "name: reason" lines for skipped modules, then for dropped items.
collect_skips() {
  local -n _lines="$1"; local id k
  _lines=()
  for id in "${MOD_ORDER[@]}"; do
    if [[ "${STATUS[$id]:-}" == skipped ]]; then _lines+=("$id: ${REASON[$id]:-}"); fi
  done
  for k in "${ITEMS[@]}"; do
    if [[ -n "${ITEM_REASON[$k]:-}" ]]; then _lines+=("$(label "$k"): ${ITEM_REASON[$k]}"); fi
  done
}

print_summary() {
  local id kind text f
  local -a ok_ids=() fail_ids=() skip_lines=()
  for id in "${MOD_ORDER[@]}"; do
    case "${STATUS[$id]:-}" in
      ok)      ok_ids+=("$id") ;;
      failed)  fail_ids+=("$id") ;;
    esac
  done
  collect_skips skip_lines

  log "Summary$(is_dry && echo ' (dry run)')"
  printf '%sSucceeded (%d):%s %s\n' "$C_GREEN" "${#ok_ids[@]}" "$C_RESET" "${ok_ids[*]:-–}"
  if (( ${#skip_lines[@]} )); then
    printf '%sSkipped (%d):%s\n' "$C_YELLOW" "${#skip_lines[@]}" "$C_RESET"
    printf '  - %s\n' "${skip_lines[@]}"
  fi
  if (( ${#fail_ids[@]} )); then
    printf '%sFailed (%d):%s\n' "$C_RED" "${#fail_ids[@]}" "$C_RESET"
    for id in "${fail_ids[@]}"; do printf '  - %s (see the log for the failing line)\n' "$id"; done
  fi

  local warned=0
  for f in "$RUN_DIR"/warn.*; do
    [[ -e "$f" ]] || continue
    (( warned )) || printf '%sWarnings:%s\n' "$C_YELLOW" "$C_RESET"
    warned=1
    while IFS= read -r text; do printf '  - %s: %s\n' "${f##*/warn.}" "$text"; done <"$f"
  done

  if [[ -s "$RUN_DIR/followups" ]]; then
    local -A seen=() title=([relogin]="Re-login needed" [reboot]="Reboot needed" [manual]="Manual steps")
    for kind in relogin reboot manual; do
      local -a items=()
      while IFS=$'\t' read -r f text; do
        [[ "$f" == "$kind" && -z "${seen[$text]:-}" ]] || continue
        seen[$text]=1; items+=("$text")
      done <"$RUN_DIR/followups"
      (( ${#items[@]} )) || continue
      printf '\n%s%s:%s\n' "$C_YELLOW" "${title[$kind]}" "$C_RESET"
      printf '  - %s\n' "${items[@]}"
    done
  fi
  printf '\nLog: %s\n' "$LOG_FILE"
  (( ${#fail_ids[@]} == 0 ))
}

# --- Main --------------------------------------------------------------------

main() {
  local id iid
  local -a skip_lines=()
  parse_args "$@"
  (( EUID != 0 )) || die "Run this as your normal user, not root: \$HOME, user-level installs and file ownership would all be wrong. sudo is used where needed."

  USER_NAME="$(id -un)"
  TS="$(date +%Y%m%d-%H%M%S)"
  load_modules
  if (( LIST )); then list_modules; exit 0; fi

  choose_items
  if (( ${#RUN_ORDER[@]} == 0 )); then
    warn "Nothing to run"
    collect_skips skip_lines
    if (( ${#skip_lines[@]} )); then printf '  - %s\n' "${skip_lines[@]}"; fi
    exit 0
  fi

  SETUP_TMP="$(mktemp -d -t setup.XXXXXXXX)"
  RUN_DIR="$SETUP_TMP/run"
  mkdir -p "$RUN_DIR"
  trap cleanup EXIT
  trap 'exit 130' INT TERM

  start_logging
  local -a shown=() ids=() tagged=()
  for id in "${RUN_ORDER[@]}"; do
    mapfile -t ids < <(selected_items "$id")
    tagged=()
    for iid in "${ids[@]}"; do
      if [[ -n "${ITEM_AUTO[$id.$iid]:-}" ]]; then tagged+=("$iid(+dep)"); else tagged+=("$iid"); fi
    done
    if [[ "${MOD_ITEMS[$id]}" == "$id" ]]; then
      shown+=("$id${tagged[0]#"$id"}")
    else
      shown+=("${id}[$(IFS=,; echo "${tagged[*]}")]")
    fi
  done
  echo "=== setup $(date '+%F %T')$(is_dry && echo ' (dry run)') ==="
  echo "Modules: ${shown[*]}"

  setup_env
  is_dry || start_sudo

  # From here on nothing reads stdin, so a hidden prompt fails instead of hanging.
  exec </dev/null

  local dm_before
  dm_before="$(dm_unit)"

  log "preflight - apt update, prerequisites, display-manager pin"
  run_step preflight preflight
  (( STEP_RC == 0 )) || die "Preflight failed; nothing else was run"

  run_modules

  if [[ "${STATUS[shell]:-}" == ok || "${STATUS[runtimes]:-}" == ok ]]; then
    log "shell rc - tool paths in ~/.bashrc and ~/.zshrc"
    run_step shellrc write_shell_env
    (( STEP_RC == 0 )) || err "Updating ~/.bashrc / ~/.zshrc failed"
  fi

  check_display_manager "$dm_before"
  print_summary
}

main "$@"
