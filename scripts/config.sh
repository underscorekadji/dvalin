#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

usage() {
  cat >&2 <<'USAGE'
usage: config.sh --archive [--root R] get <key> | set <key> <string> | set <key> - | set-json <key> <json> | set-json <key> -
       config.sh --state get <key> | set <key> <string> | set <key> - | set-json <key> <json> | set-json <key> - | clear
       config.sh --pointer get | set <path> | clear
USAGE
  exit 2
}

CFG_DIR="${DVALIN_CONFIG_DIR:-$HOME/.config/dvalin}"
[ $# -ge 1 ] || usage
mode="$1"; shift

# kv_verb <file>: get/set/set-json on a JSON file. Values reach perl via stdin/argv, never a shell eval.
kv_verb() {
  local file="$1" verb key val
  [ $# -ge 2 ] || usage
  verb="$2"; shift 2
  case "$verb" in
    get)
      [ $# -eq 1 ] || usage
      json_get "$file" "$1" || { rc=$?; [ "$rc" -ne 3 ] || echo "dvalin: error: key not found: $1" >&2; exit "$rc"; }
      ;;
    set)
      [ $# -eq 2 ] || usage
      key="$1"
      if [ "$2" = "-" ]; then val="$(json_str chomp)"; else val="$(printf '%s' "$2" | json_str)"; fi
      json_set "$file" "$key" "$val"
      ;;
    set-json)
      [ $# -eq 2 ] || usage
      key="$1"
      if [ "$2" = "-" ]; then val="$(cat)"; else val="$2"; fi
      json_valid "$val" || { echo "dvalin: error: invalid JSON for $key" >&2; exit 2; }
      json_set "$file" "$key" "$val"
      ;;
    *) usage;;
  esac
}

case "$mode" in
  --archive)
    root=""
    if [ "${1:-}" = "--root" ]; then
      [ $# -ge 2 ] || usage
      root="$(real_dir "$2")" || { echo "dvalin: error: archive folder not found: $2. Run /dvalin:setup." >&2; exit 3; }
      shift 2
    else
      [ $# -ge 1 ] || usage
      root="$(bash "$DVALIN_ROOT/scripts/resolve-root.sh")" || exit $?
      root="$(to_posix "$root")"
    fi
    if [ ! -f "$root/dvalin.json" ]; then
      echo "dvalin: error: no dvalin.json in $(to_mixed "$root"). Run /dvalin:setup." >&2
      exit 3
    fi
    kv_verb "$root/dvalin.json" "$@"
    ;;
  --state)
    [ $# -ge 1 ] || usage
    state="$CFG_DIR/setup-state.json"
    if [ "$1" = clear ]; then
      [ $# -eq 1 ] || usage
      e="$(rm -f "$state" 2>&1)" || _write_fail "$state" "$e"
    else
      kv_verb "$state" "$@"
    fi
    ;;
  --pointer)
    [ $# -ge 1 ] || usage
    ptr="$CFG_DIR/archive-path"
    case "$1" in
      get)
        [ $# -eq 1 ] || usage
        [ -f "$ptr" ] || { echo "dvalin: error: no saved archive location. Run /dvalin:setup." >&2; exit 3; }
        line=""; IFS= read -r line < "$ptr" || true
        printf '%s\n' "${line%$'\r'}"
        ;;
      set)
        [ $# -eq 2 ] || usage
        dir="$(real_dir "$2")" || { echo "dvalin: error: folder not found: $2" >&2; exit 3; }
        [ -f "$dir/dvalin.json" ] || refuse "$(to_mixed "$dir") has no dvalin.json; run init-archive.sh first (the pointer is written only after the archive exists)"
        _mkdir_p "$CFG_DIR"
        tmp="$ptr.tmp.$$"
        e="$({ printf '%s\n' "$(to_mixed "$dir")" > "$tmp"; } 2>&1)" || { rm -f "$tmp" 2>/dev/null; _write_fail "$ptr" "$e"; }
        e="$(mv -f "$tmp" "$ptr" 2>&1)" || { rm -f "$tmp" 2>/dev/null; _write_fail "$ptr" "$e"; }
        ;;
      clear)
        [ $# -eq 1 ] || usage
        e="$(rm -f "$ptr" 2>&1)" || _write_fail "$ptr" "$e"
        ;;
      *) usage;;
    esac
    ;;
  *) usage;;
esac
