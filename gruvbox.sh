#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# gruvbox.sh - Gruvbox palette helper for the MacTahoe icon theme
#
# Adds a single Gruvbox folder-color variant to MacTahoe, matching the
# Gruvbox-Orange-Dark GTK theme (accent #fe8019, fg1 #ebdbb2, bg0 #282828),
# and keeps it working across upstream
# (github.com/vinceliuice/MacTahoe-icon-theme) updates.
#
# SUBCOMMANDS:
#   build                (re)generate colors/color-gruvbox and (re)apply the
#                        gruvbox patch to install.sh
#   update               restore upstream install.sh -> git pull --ff-only ->
#                        rebuild -> reinstall. One command, conflict-free.
#   install              install the gruvbox variant via ./install.sh -t gruvbox,
#                        then recolor app/system icons onto the gruvbox
#                        palette (gruvboxify.py; disable with GRUVBOX_APPS=0)
#   remove               uninstall the gruvbox icon themes
#   check                fetch upstream and list commits you don't have yet
#   help                 show this help
#
# VARIANT: gruvbox - orange #fe8019, the Gruvbox-Orange-Dark accent.
#
# Any argument starting with '-' is passed through to ./install.sh
# (e.g. -b for bold panel icons, -d /custom/icons, -n NAME).
# For -d DIR / -n NAME the following argument is passed through as well.
#
# The folder "paper" and glyph colors can be overridden with env vars:
#   GRUVBOX_FG    #ebdbb2 by default (gruvbox fg1, replaces macOS white)
#   GRUVBOX_DARK  #282828 by default (gruvbox bg0, replaces pure black)
#   GRUVBOX_APPS  1 by default; set 0 to keep app/system icons stock
#
# Requirements: bash 4+, git, sed, awk; python3 for the app recoloring
# (without python3 everything still installs, just with stock app colors).
# -----------------------------------------------------------------------------
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_VARIANT_DIR="${REPO_DIR}/colors/color-blue"
INSTALL_SH="${REPO_DIR}/install.sh"
CREAM="${GRUVBOX_FG:-#ebdbb2}"    # gruvbox fg1
DARKBG="${GRUVBOX_DARK:-#282828}" # gruvbox bg0

GRUVBOX_VARIANTS=(gruvbox)

# accent (folder body) + inner-folder gradient tints.
# Matches the Gruvbox-Orange-Dark GTK theme: ac_orange #fe8019 and
# ac_orange_l #ff9a3d; the light inner tint is derived with the same
# lightness offset upstream uses for blue (#006efd -> #7cc1ea / #56a1d3).
declare -A ACCENT=(       [gruvbox]=#fe8019 )
declare -A INNER_LIGHT=(  [gruvbox]=#feb87f )
declare -A INNER_DARK=(   [gruvbox]=#ff9a3d )

log()  { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() { sed -n '2,30p' "${BASH_SOURCE[0]}"; }

is_variant() {
  local v
  for v in "${GRUVBOX_VARIANTS[@]}"; do [[ "$1" == "$v" ]] && return 0; done
  return 1
}

# default icon destination, mirrors install.sh behaviour
icon_dest() {
  if [[ "${ICON_DEST:-}" ]]; then printf '%s' "$ICON_DEST"
  elif [[ "$(id -u)" -eq 0 ]]; then printf '/usr/share/icons'
  else printf '%s/.local/share/icons' "$HOME"
  fi
}

# ---------------------------------------------------------------------------
# detect the accent hex of the source variant, so we survive upstream
# changing their blue (#006efd) to something else
# ---------------------------------------------------------------------------
detect_source_accent() {
  local dir="$1" tokens
  tokens="$(grep -ohE '#[0-9a-f]{6}' "$dir"/*.svg \
            | grep -vxE '#(ffffff|000000|7cc1ea|56a1d3|4d4d4d)' \
            | sort | uniq -c | sort -rn | head -n1)"
  tokens="${tokens##* }"
  [[ "$tokens" =~ ^#[0-9a-f]{6}$ ]] || die "could not detect the source accent color in '$dir'."
  printf '%s' "$tokens"
}

# ---------------------------------------------------------------------------
# build: regenerate colors/color-gruvbox* from the source variant and
# (re)apply the install.sh patch. Both steps are idempotent.
# ---------------------------------------------------------------------------
cmd_build() {
  [[ -d "$SRC_VARIANT_DIR" ]] || die "'$SRC_VARIANT_DIR' not found.
The upstream repo layout changed - please report this at:
https://github.com/vinceliuice/MacTahoe-icon-theme/issues"

  local src_accent && src_accent="$(detect_source_accent "$SRC_VARIANT_DIR")"
  if [[ "$src_accent" != '#006efd' ]]; then
    warn "source variant accent is now '$src_accent' (was #006efd); adapting automatically."
  fi

  local v out f n_in n_out
  for v in "${GRUVBOX_VARIANTS[@]}"; do
    out="${REPO_DIR}/colors/color-${v}"
    rm -rf "$out"; mkdir -p "$out"
    for f in "$SRC_VARIANT_DIR"/*.svg; do
      sed -E \
        -e "s/${src_accent}([^0-9a-fA-F]|\$)/${ACCENT[$v]}\1/g" \
        -e "s/#7cc1ea([^0-9a-fA-F]|\$)/${INNER_LIGHT[$v]}\1/g" \
        -e "s/#56a1d3([^0-9a-fA-F]|\$)/${INNER_DARK[$v]}\1/g" \
        -e "s/#4d4d4d([^0-9a-fA-F]|\$)/${DARKBG}\1/g" \
        -e "s/#ffffff([^0-9a-fA-F]|\$)/${CREAM}\1/g" \
        -e "s/#fff([^0-9a-fA-F]|\$)/${CREAM}\1/g" \
        -e "s/#000000([^0-9a-fA-F]|\$)/${DARKBG}\1/g" \
        "$f" > "${out}/$(basename "$f")"
    done
    n_in=$(find "$SRC_VARIANT_DIR" -name '*.svg' | wc -l)
    n_out=$(find "$out" -name '*.svg' | wc -l)
    [[ "$n_in" -eq "$n_out" ]] || die "variant $v: generated $n_out of $n_in icons."
    if grep -rq "$src_accent" "$out"; then
      warn "variant $v: some elements still use the source accent '$src_accent' (upstream may have added new colors to the template)."
    fi
    log "colors/color-${v}: $n_out icons, accent ${ACCENT[$v]}"
  done

  # keep the generated dirs out of git status without touching tracked files
  if [[ -d "${REPO_DIR}/.git" ]]; then
    mkdir -p "${REPO_DIR}/.git/info"
    grep -q 'colors/color-gruvbox' "${REPO_DIR}/.git/info/exclude" 2>/dev/null \
      || printf 'colors/color-gruvbox*\n' >> "${REPO_DIR}/.git/info/exclude"
  fi

  patch_install_sh
}

# ---------------------------------------------------------------------------
# patch_install_sh: add the gruvbox variants to install.sh.
# Pure text insertion, idempotent, verified afterwards.
# ---------------------------------------------------------------------------
patch_install_sh() {
  [[ -f "$INSTALL_SH" ]] || die "install.sh not found in '$REPO_DIR'."

  if grep -q "'-gruvbox'" "$INSTALL_SH"; then
    log "install.sh: gruvbox patch already applied."
    return 0
  fi

  cp -p "$INSTALL_SH" "${INSTALL_SH}.gruvbox-bak"
  local mode && mode="$(stat -c '%a' "$INSTALL_SH")"

  # 1) append the gruvbox suffix to the THEME_VARIANTS array
  awk -v ins=" '-gruvbox')" '
    !d && /^THEME_VARIANTS=/ { sub(/\)[[:space:]]*$/, ins); d=1 }
    { print }' "$INSTALL_SH" > "${INSTALL_SH}.tmp" && mv "${INSTALL_SH}.tmp" "$INSTALL_SH"

  # 2) insert the case entry before the `all)` case label
  local block
  block="$(printf '          gruvbox)\n            themes+=(\x27-gruvbox\x27)\n            shift\n            ;;\n')"
  awk -v ins="$block" '
    !d && /^[[:space:]]*all\)[[:space:]]*$/ { print ins; d=1 }
    { print }' "$INSTALL_SH" > "${INSTALL_SH}.tmp" && mv "${INSTALL_SH}.tmp" "$INSTALL_SH"

  # 3) mention the new variant in the help text
  sed -i 's/nord|all]/nord|gruvbox|all]/' "$INSTALL_SH"

  # restore the executable bit (awk/sed rewrites drop it)
  chmod "$mode" "$INSTALL_SH"

  # verify the patch actually landed
  if ! grep -q "'-gruvbox')" "$INSTALL_SH" || ! grep -q "gruvbox)" "$INSTALL_SH"; then
    mv "${INSTALL_SH}.gruvbox-bak" "$INSTALL_SH" 2>/dev/null || true
    die "could not patch install.sh (upstream may have restructured it).
A backup of the original is kept as install.sh.gruvbox-bak."
  fi
  if ! bash -n "$INSTALL_SH"; then
    mv "${INSTALL_SH}.gruvbox-bak" "$INSTALL_SH" 2>/dev/null || true
    die "patched install.sh failed the syntax check; original restored."
  fi
  rm -f "${INSTALL_SH}.gruvbox-bak"
  log "install.sh: gruvbox variant registered (-t gruvbox)."
}

# ---------------------------------------------------------------------------
# install / update / remove
# ---------------------------------------------------------------------------
split_args() { # -> VARIANTS=() EXTRA=()
  VARIANTS=(); EXTRA=()
  local a
  while [[ $# -gt 0 ]]; do
    a="$1"; shift
    if is_variant "$a"; then
      VARIANTS+=("$a")
    else
      EXTRA+=("$a")
      [[ "$a" == '-d' || "$a" == '--dest' || "$a" == '-n' || "$a" == '--name' || "$a" == '-t' || "$a" == '--theme' ]] \
        && [[ $# -gt 0 ]] && { EXTRA+=("$1"); shift; }
    fi
  done
  ((${#VARIANTS[@]})) || VARIANTS=("${GRUVBOX_VARIANTS[@]}")
}

installed_gruvbox_variants() { # print variants present in the icon dest
  local dest v d
  dest="$(icon_dest)"
  for v in "${GRUVBOX_VARIANTS[@]}"; do
    for d in "$dest/${THEME_NAME:-MacTahoe}-${v}" \
             "$dest/${THEME_NAME:-MacTahoe}-${v}-light" \
             "$dest/${THEME_NAME:-MacTahoe}-${v}-dark"; do
      [[ -d "$d" ]] && { printf '%s\n' "$v"; break; }
    done
  done
}

# ---------------------------------------------------------------------------
# app-icon recoloring: remap every installed non-folder icon onto the
# gruvbox palette with gruvboxify.py (hue-snapped accents + warm neutral
# ladder). places/ scalable folders are a fixed point of the mapping, so
# they can be safely included; status/ and cursors stay untouched.
# ---------------------------------------------------------------------------
gruvboxify_installed() {
  local dest="$1" name="$2" v base sub
  [[ "${GRUVBOX_APPS:-1}" == "1" ]] || { log "app recoloring skipped (GRUVBOX_APPS=0)"; return 0; }
  command -v python3 >/dev/null 2>&1 \
    || { warn "python3 not found - app icons left at stock colors."; return 0; }
  for v in "${VARIANTS[@]}"; do
    for base in "$dest/${name}-${v}" "$dest/${name}-${v}-dark"; do
      [[ -d "$base" ]] || continue
      for sub in actions apps categories devices emblems emotes mimes \
                 preferences places animations cursors_scalable; do
        [[ -d "$base/$sub" ]] && python3 "$REPO_DIR/gruvboxify.py" "$base/$sub"
      done
    done
  done
  log "app + system icons recolored onto the gruvbox palette."
}

cmd_install() {
  split_args "$@"
  [[ -d "$SRC_VARIANT_DIR" ]] || cmd_build
  # honour ICON_DEST for install.sh too, unless the user passed -d themselves
  local a have_dest=0 dest="" name="${THEME_NAME:-MacTahoe}"
  for a in ${EXTRA[@]+"${EXTRA[@]}"}; do
    [[ "$a" == '-d' || "$a" == '--dest' ]] && have_dest=1
  done
  # resolve -d/-n values from EXTRA
  set -- ${EXTRA[@]+"${EXTRA[@]}"}
  while [[ $# -gt 0 ]]; do
    if [[ "$1" == '-d' || "$1" == '--dest' ]] && [[ $# -ge 2 ]]; then
      dest="$2"; shift 2; continue
    fi
    if [[ "$1" == '-n' || "$1" == '--name' ]] && [[ $# -ge 2 ]]; then
      name="$2"; shift 2; continue
    fi
    shift
  done
  if [[ -z "$dest" ]]; then
    if [[ "${ICON_DEST:-}" ]]; then dest="$ICON_DEST"
    elif [[ "$(id -u)" -eq 0 ]]; then dest='/usr/share/icons'
    else dest="$HOME/.local/share/icons"; fi
  fi
  if [[ "${ICON_DEST:-}" && "$have_dest" -eq 0 ]]; then
    EXTRA=(-d "$ICON_DEST" ${EXTRA[@]+"${EXTRA[@]}"})
  fi
  log "installing: ${VARIANTS[*]}${EXTRA[*]:+ (extra args: ${EXTRA[*]})}"
  "$INSTALL_SH" -t "${VARIANTS[@]}" ${EXTRA[@]+"${EXTRA[@]}"}
  gruvboxify_installed "$dest" "$name"
  log "done. Select '${name}-gruvbox' in your theme settings."
}

cmd_update() {
  cd "$REPO_DIR"
  [[ -d .git ]] || die "this is not a git checkout; 'update' needs the upstream history."

  # 1) only install.sh may differ (it carries our disposable patch);
  #    anything else means the user has local work - do not touch it.
  local dirty
  dirty="$(git diff HEAD --name-only | grep -v '^install\.sh$' || true)"
  if [[ -n "$dirty" ]]; then
    die "you have local modifications to:
$dirty
Commit or stash them first, then re-run ./gruvbox.sh update."
  fi
  git checkout -- install.sh 2>/dev/null || true   # drop our patch so the pull cannot conflict

  # 2) pull upstream
  local old_head new_head
  old_head="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
  log "git pull --ff-only ..."
  if ! git pull --ff-only; then
    warn "git pull failed (offline, or history diverged). Rebuilding from the current tree anyway."
  fi
  new_head="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
  if [[ "$old_head" != "$new_head" ]]; then
    log "new upstream commits:"
    git log --oneline "$old_head..$new_head" 2>/dev/null | head -n 15 || true
  else
    log "no new upstream commits."
  fi

  # 3) rebuild + reinstall
  cmd_build
  if [[ $# -gt 0 ]]; then
    cmd_install "$@"
  else
    local vars=() v
    while IFS= read -r v; do vars+=("$v"); done < <(installed_gruvbox_variants)
    ((${#vars[@]})) || vars=(gruvbox)
    cmd_install "${vars[@]}"
  fi
}

cmd_remove() {
  local dest v d n a
  if [[ $# -gt 0 ]]; then
    split_args "$@"
    # honour an explicit -d / --dest pair if given, else ICON_DEST, else default
    dest=""
    set -- ${EXTRA[@]+"${EXTRA[@]}"}
    while [[ $# -gt 0 ]]; do
      if [[ "$1" == '-d' || "$1" == '--dest' ]] && [[ $# -ge 2 ]]; then
        dest="$2"; shift 2; continue
      fi
      shift
    done
  else
    VARIANTS=("${GRUVBOX_VARIANTS[@]}")
  fi
  dest="${dest:-$(icon_dest)}"
  log "removing from '$dest' ..."
  for v in "${VARIANTS[@]}"; do
    for d in "$dest/MacTahoe-${v}" "$dest/MacTahoe-${v}-light" "$dest/MacTahoe-${v}-dark"; do
      if [[ -e "$d" ]]; then
        rm -rf "$d"
        log "removed '$d'"
      fi
    done
  done
}

cmd_check() {
  cd "$REPO_DIR"
  [[ -d .git ]] || die "not a git checkout."
  log "git fetch origin ..."
  git fetch origin || warn "git fetch failed - are you offline?"
  local behind
  behind="$(git rev-list --count HEAD..@{u} 2>/dev/null || echo 0)"
  if [[ "$behind" -gt 0 ]]; then
    log "$behind new upstream commit(s) available:"
    git log --oneline HEAD..@{u} | head -n 15
    log "run './gruvbox.sh update' to apply them."
  else
    log "already up to date with upstream."
  fi
}

main() {
  [[ "${BASH_VERSINFO[0]}" -ge 4 ]] || die "bash 4+ required (associative arrays)."
  local cmd="${1:-help}"; [[ $# -gt 0 ]] && shift
  case "$cmd" in
    build)   cmd_build ;;
    install) cmd_install "$@" ;;
    update)  cmd_update "$@" ;;
    remove)  cmd_remove "$@" ;;
    check)   cmd_check ;;
    help|-h|--help) usage ;;
    *) die "unknown subcommand '$cmd' - try './gruvbox.sh help'" ;;
  esac
}

main "$@"
