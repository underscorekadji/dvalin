#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# check-location.sh <path>: classify a proposed archive folder (setup step 1, Archive location).
# stdout: <state>\t<mixed real path>\tcloud=<yes|no>
# state: archive | old-style | inside-repo | new | other-content (first match wins).
# Exit 4: the path (as given or resolved) contains a single quote, which the skills' quoted
# command lines can't carry.
[ $# -eq 1 ] && [ -n "$1" ] || { echo "usage: check-location.sh <path>" >&2; exit 2; }
QUOTE_MSG="contains a single quote ('), which Dvalin can't use in its commands; choose a folder whose path has none"
case "$1" in *"'"*) refuse "the path $1 $QUOTE_MSG";; esac

p="$(to_posix "$1")"
# strip trailing slashes (keep a lone "/")
while [ "${#p}" -gt 1 ] && [ "${p%/}" != "$p" ]; do p="${p%/}"; done

# Resolve the real path first: the nearest existing directory ancestor, resolved with
# cd -P (follows symlinks), plus the missing components appended.
rest=""; base="$p"
while [ ! -d "$base" ]; do
  name="${base##*/}"
  case "$name" in .|..|"") die "cannot resolve $1 (unsupported path component)";; esac
  rest="$name${rest:+/$rest}"
  if [ "$base" = "$name" ]; then base="."; else base="${base%/*}"; [ -n "$base" ] || base="/"; fi
done
existing="$(real_dir "$base")" || die "cannot resolve $1"
if [ -n "$rest" ]; then
  case "$existing" in */) real="$existing$rest";; *) real="$existing/$rest";; esac
else
  real="$existing"
fi
case "$real" in *"'"*) refuse "the path $1 leads to $(to_mixed "$real"), which $QUOTE_MSG";; esac
exists=0; [ -z "$rest" ] && exists=1
# An existing non-directory (a file, a dangling link) is content in the way.
if [ "$exists" -eq 0 ] && { [ -e "$base/$rest" ] || [ -L "$base/$rest" ]; }; then exists=2; fi

cloud=no; if is_cloud_path "$real"; then cloud=yes; fi

state=""
if [ "$exists" -eq 2 ]; then
  state=other-content
elif [ "$exists" -eq 1 ] && [ -f "$real/dvalin.json" ]; then
  state=archive
else
  if [ "$exists" -eq 1 ]; then
    for f in "$real"/projects/*/LOG.md; do
      if [ -f "$f" ]; then state=old-style; break; fi
    done
  fi
  if [ -z "$state" ]; then
    top="$(git -C "$existing" rev-parse --show-toplevel 2>/dev/null || true)"
    if [ -n "$top" ]; then
      top="$(real_dir "$top" 2>/dev/null || true)"
      if [ -n "$top" ] && [ "$top" != "$real" ]; then state=inside-repo; fi
    fi
  fi
  if [ -z "$state" ]; then
    if [ "$exists" -eq 0 ]; then
      state=new
    else
      state=new
      for f in "$real"/* "$real"/.[!.]* "$real"/..?*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        is_os_junk "${f##*/}" && continue
        # a .claude folder with only Claude Code's local settings is not content
        if [ "${f##*/}" = .claude ] && is_local_claude_dir "$f"; then continue; fi
        state=other-content; break
      done
    fi
  fi
fi

printf '%s\t%s\tcloud=%s\n' "$state" "$(to_mixed "$real")" "$cloud"
