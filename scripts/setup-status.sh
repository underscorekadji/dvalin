#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# setup-status.sh: the probe /dvalin:setup uses instead of any read that can exit 3. Prints five
# tab-separated lines, "-" for an empty value:
#   home<TAB><home dir, mixed form>
#   archive<TAB><root path or -><TAB><cwd|pointer|none|moved>
#   progress<TAB><step or -><TAB><archive_path or ->
#   pointer<TAB><saved archive location or -><TAB><valid|stale|none>
#   saved<TAB><the whole setup-state.json as one line of compact JSON, or {}>
# Exit: 0 always, except 2 for usage. "No archive" and "no saved progress" are answers, not errors.

[ $# -eq 0 ] || { echo "usage: setup-status.sh" >&2; exit 2; }

# --- home
home="${HOME:-}"
if [ -n "$home" ]; then home="$(to_mixed "$home")"; else home="-"; fi
printf 'home\t%s\n' "$home"

# --- archive: resolve-root.sh decides cwd/pointer; on "not found" the pointer tells moved from none
rc=0; out="$(bash "$DVALIN_ROOT/scripts/resolve-root.sh" --verbose 2>/dev/null)" || rc=$?
if [ "$rc" -eq 0 ] && [ -n "$out" ]; then
  printf 'archive\t%s\t%s\n' "${out%%$'\t'*}" "${out#*$'\t'}"
else
  # resolve-root.sh exits 3 both when nothing is set up and when the saved folder lost its
  # dvalin.json ("the saved archive folder … has no dvalin.json (moved or deleted?)").
  # A non-empty pointer is what separates the two.
  ptr=""; ptr="$(bash "$DVALIN_ROOT/scripts/config.sh" --pointer get 2>/dev/null)" || ptr=""
  if [ -n "$ptr" ]; then printf 'archive\t%s\tmoved\n' "$ptr"
  else printf 'archive\t-\tnone\n'; fi
fi

# --- progress: the saved setup state (honours DVALIN_CONFIG_DIR through config.sh).
# A missing key reads as "-". An unreadable state file also reads as "-", with a warning on
# stderr (still exit 0), so setup can offer to start over.
unreadable=0
state_get() { # <key>: sets $val
  local r=0
  val="$(bash "$DVALIN_ROOT/scripts/config.sh" --state get "$1" 2>/dev/null)" || r=$?
  if [ "$r" -ne 0 ]; then val=""; [ "$r" -eq 3 ] || unreadable=1; fi
  [ -n "$val" ] || val="-"
}
val=""
state_get step; step="$val"
state_get archive_path; apath="$val"
printf 'progress\t%s\t%s\n' "$step" "$apath"

# --- pointer: the saved archive location, and whether that folder still has dvalin.json
ptr=""; ptr="$(bash "$DVALIN_ROOT/scripts/config.sh" --pointer get 2>/dev/null)" || ptr=""
if [ -z "$ptr" ]; then printf 'pointer\t-\tnone\n'
elif [ -f "$(to_posix "$ptr")/dvalin.json" ]; then printf 'pointer\t%s\tvalid\n' "$ptr"
else printf 'pointer\t%s\tstale\n' "$ptr"; fi

# --- saved: every answer saved so far, so setup never probes single keys (a missing key exits 3).
# Compact JSON is one line: newlines and tabs inside strings are escaped.
saved=""; r=0
saved="$(json_get "${DVALIN_CONFIG_DIR:-$HOME/.config/dvalin}/setup-state.json" "" 2>/dev/null)" || r=$?
if [ "$r" -ne 0 ]; then saved=""; [ "$r" -eq 3 ] || unreadable=1; fi
[ -n "$saved" ] || saved="{}"
printf 'saved\t%s\n' "$saved"

if [ "$unreadable" -eq 1 ]; then
  warn "cannot read the saved setup progress in $(to_mixed "${DVALIN_CONFIG_DIR:-$HOME/.config/dvalin}")/setup-state.json"
fi
exit 0
