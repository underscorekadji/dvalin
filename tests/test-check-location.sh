#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "check-location"
C="$S/check-location.sh"
GIT_CONFIG_GLOBAL="$T/gitconfig"; export GIT_CONFIG_GLOBAL; : > "$GIT_CONFIG_GLOBAL"
GIT_CONFIG_NOSYSTEM=1; export GIT_CONFIG_NOSYSTEM
HOME="$T/h"; export HOME; mkdir -p "$HOME"

# state_of <path>: first field of the output
state_of() { bash "$C" "$1" | cut -f1; }
real="$(real_dir "$T")"

assert_exit "no argument -> 2" 2 bash "$C"
assert_eq "missing path -> new" "new	$(to_mixed "$real")/missing	cloud=no" "$(bash "$C" "$T/missing")"
assert_eq "missing nested path -> new" "new" "$(state_of "$T/missing/a/b")"

mkdir "$T/junk"; : > "$T/junk/.DS_Store"; : > "$T/junk/._x"
assert_eq "OS junk only -> new" new "$(state_of "$T/junk")"
mkdir "$T/empty"
assert_eq "empty dir -> new" new "$(state_of "$T/empty")"

# a .claude folder with only Claude Code's local settings (and OS junk) is not content
mkdir -p "$T/lcl/.claude"; : > "$T/lcl/.claude/settings.local.json"; : > "$T/lcl/.DS_Store"
assert_eq ".claude/settings.local.json only -> new" new "$(state_of "$T/lcl")"
mkdir -p "$T/lce/.claude"
assert_eq "empty .claude -> new" new "$(state_of "$T/lce")"
mkdir -p "$T/lcs/.claude"; : > "$T/lcs/.claude/settings.json"
assert_eq ".claude/settings.json -> other-content" other-content "$(state_of "$T/lcs")"
mkdir -p "$T/lcm/.claude"; : > "$T/lcm/.claude/settings.local.json"; : > "$T/lcm/model.stl"
assert_eq ".claude plus a model -> other-content" other-content "$(state_of "$T/lcm")"

# a single quote in the path: refused (exit 4), as given or after resolving a symlink
assert_exit "path with a single quote -> 4" 4 bash "$C" "$T/Dad's prints"
case "$ASSERT_OUT" in *"single quote"*) ok "single quote refusal says why";; *) bad "single quote refusal says why: $ASSERT_OUT";; esac
mkdir -p "$T/it's here"
if ln -s "$T/it's here" "$T/plainlink" 2>/dev/null && [ -L "$T/plainlink" ]; then
  assert_exit "symlink to a path with a single quote -> 4" 4 bash "$C" "$T/plainlink"
else
  echo "skip single quote behind a symlink (ln -s unsupported)"
fi

mkdir "$T/other"; : > "$T/other/notes.txt"
assert_eq "notes.txt -> other-content" other-content "$(state_of "$T/other")"

mkdir "$T/old"; mkdir -p "$T/old/projects/a"; : > "$T/old/projects/a/LOG.md"
assert_eq "projects/a/LOG.md -> old-style" old-style "$(state_of "$T/old")"

printf '{"schema":1}\n' > "$T/old/dvalin.json"
assert_eq "dvalin.json beats old-style -> archive" archive "$(state_of "$T/old")"

mkdir -p "$T/repo/sub"; git init -q "$T/repo"
assert_eq "dir inside repo -> inside-repo" inside-repo "$(state_of "$T/repo/sub")"
assert_eq "missing path inside repo -> inside-repo" inside-repo "$(state_of "$T/repo/sub/new/x")"

assert_eq "repo top itself -> other-content (it has .git)" other-content "$(state_of "$T/repo")"

# archive inside a repo is still an archive (rule 1 first)
mkdir -p "$T/repo/arch"; printf '{"schema":1}\n' > "$T/repo/arch/dvalin.json"
assert_eq "archive inside repo -> archive" archive "$(state_of "$T/repo/arch")"

# cloud
mkdir -p "$HOME/Library/CloudStorage/Dropbox"
out="$(bash "$C" "$HOME/Library/CloudStorage/Dropbox/arch")"
assert_eq "cloud path -> cloud=yes" "new	$(to_mixed "$(real_dir "$HOME")")/Library/CloudStorage/Dropbox/arch	cloud=yes" "$out"
assert_eq "output is one line" 1 "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"

# symlink: real path is printed and classified
if ln -s "$T/other" "$T/link" 2>/dev/null && [ -L "$T/link" ]; then
  assert_eq "symlink -> real path + state" "other-content	$(to_mixed "$real")/other	cloud=no" "$(bash "$C" "$T/link")"
  ln -s "$HOME/Library/CloudStorage/Dropbox" "$T/cloudlink"
  mkdir -p "$HOME/Library/CloudStorage/Dropbox/real"
  assert_eq "symlink into cloud -> cloud=yes" "cloud=yes" "$(bash "$C" "$T/cloudlink/real" | cut -f3)"
else
  echo "skip symlink cases (ln -s unsupported)"
fi

t_end
t_summary
