#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# resolve-root.sh [--verbose]: print the archive root (mixed form).
# Order: first dvalin.json walking up from the real cwd, then the pointer file.
verbose=0
case $# in
  0) ;;
  1) if [ "$1" = "--verbose" ]; then verbose=1; else echo "usage: resolve-root.sh [--verbose]" >&2; exit 2; fi;;
  *) echo "usage: resolve-root.sh [--verbose]" >&2; exit 2;;
esac

emit() { # <posix dir> <source>
  if [ "$verbose" -eq 1 ]; then printf '%s\t%s\n' "$(to_mixed "$1")" "$2"; else to_mixed "$1"; fi
}

d="$(pwd -P)"
while :; do
  if [ -f "$d/dvalin.json" ]; then emit "$d" cwd; exit 0; fi
  up="$(dirname "$d")"
  [ "$up" != "$d" ] || break
  d="$up"
done

ptr_file="${DVALIN_CONFIG_DIR:-$HOME/.config/dvalin}/archive-path"
line=""
if [ -f "$ptr_file" ]; then
  IFS= read -r line < "$ptr_file" || true
  line="${line%$'\r'}"
fi
if [ -n "$line" ]; then
  p="$(to_posix "$line")"
  if [ -f "$p/dvalin.json" ]; then emit "$p" pointer; exit 0; fi
  echo "dvalin: error: the saved archive folder $line has no dvalin.json (moved or deleted?). Run /dvalin:setup to set it up again." >&2
  exit 3
fi
echo "dvalin: error: no Dvalin archive found from $(to_mixed "$(pwd -P)") and no saved archive location. Run /dvalin:setup." >&2
exit 3
