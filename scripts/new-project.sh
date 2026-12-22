#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# new-project.sh [--root R] <slug>   (one-line title on stdin) -> prints the project's mixed path.
# Exit: 0 ok, 1 error, 2 usage/invalid slug or title, 3 no archive, 4 refused (exists / broken index markers).
usage() { echo "usage: new-project.sh [--root R] <slug>   (one-line title on stdin)" >&2; exit 2; }

root=""
if [ "${1:-}" = "--root" ]; then
  [ $# -ge 2 ] || usage
  root="$(real_dir "$2")" || { echo "dvalin: error: archive folder not found: $2. Run /dvalin:setup." >&2; exit 3; }
  shift 2
fi
[ $# -eq 1 ] || usage
slug="$1"
case "$slug" in ""|*[!abcdefghijklmnopqrstuvwxyz0123456789-]*|-*|*-|*--*) echo "dvalin: error: slug must be kebab-case (a-z, 0-9, single hyphens): '$slug'" >&2; exit 2;; esac

# title: all of stdin, exactly one trailing newline removed
raw="$(cat; printf x)"; raw="${raw%x}"
title="${raw%$'\n'}"; title="${title%$'\r'}"
case "$title" in *$'\n'*|*$'\r'*) echo "dvalin: error: the title must be a single line" >&2; exit 2;; esac
[ -n "${title//[[:space:]]/}" ] || { echo "dvalin: error: the title must not be empty" >&2; exit 2; }
case "$title" in *[[:cntrl:]]*) echo "dvalin: error: the title must not contain control characters" >&2; exit 2;; esac

if [ -z "$root" ]; then
  root="$(bash "$DVALIN_ROOT/scripts/resolve-root.sh")" || exit $?
  root="$(real_dir "$root")" || exit 3
fi
dest="$root/projects/$slug"
if [ -e "$dest" ] || [ -L "$dest" ]; then refuse "project already exists: projects/$slug"; fi

# modules.index: missing key (exit 3) means on
index=1
rc=0; val="$(bash "$DVALIN_ROOT/scripts/config.sh" --archive --root "$root" get modules.index)" || rc=$?
case "$rc" in
  0) [ "$val" = false ] && index=0;;
  3) ;;
  *) exit "$rc";;
esac
if [ "$index" -eq 1 ]; then
  bash "$DVALIN_ROOT/scripts/update-index.sh" --root "$root" check || exit $?
fi

template="$root/templates/project"
[ -d "$template" ] || template="$DVALIN_ROOT/templates/project"
[ -d "$template" ] || die "project template not found: $template"

tmp="$(make_tmp "$root")"
trap 'rm -rf "$tmp"' EXIT
e="$(cp -R "$template/." "$tmp/" 2>&1)" || _write_fail "$tmp" "$e"
chmod "$(printf '%o' $((0777 & ~$(umask))))" "$tmp"

today="$(date +%F)"
title_yaml="$(printf '%s' "$title" | json_str)"   # JSON string literal is a valid YAML double-quoted scalar
title_yaml="${title_yaml#\"}"; title_yaml="${title_yaml%\"}"   # the template supplies the quotes
TITLE="$title" TITLE_YAML="$title_yaml" SLUG="$slug" DATE="$today" \
  find "$tmp" -type f ! -name .gitkeep -exec "$PERL" -pi -e '
    BEGIN { %v = map { $_ => $ENV{$_} } qw(TITLE TITLE_YAML SLUG DATE) }
    s/\{\{(TITLE_YAML|TITLE|SLUG|DATE)\}\}/$v{$1}/g;' {} + \
  || die "placeholder substitution failed in $tmp"

_mkdir_p "$root/projects"
e="$(mv "$tmp" "$dest" 2>&1)" || _write_fail "$dest" "$e"

if [ "$index" -eq 1 ]; then
  rc=0
  printf '%s\n' "$title" | bash "$DVALIN_ROOT/scripts/update-index.sh" --root "$root" add "$slug" "$today" || rc=$?
  if [ "$rc" -ne 0 ]; then rm -rf "$dest"; exit "$rc"; fi
fi
to_mixed "$dest"
