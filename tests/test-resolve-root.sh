#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "resolve-root"
R="$S/resolve-root.sh"
C="$S/config.sh"
TAB="$(printf '\t')"
mkdir -p "$T/arch/projects/x" "$T/other dir"
printf '{"schema":1}\n' > "$T/arch/dvalin.json"
want="$(to_mixed "$(real_dir "$T/arch")")"

assert_eq "from a project dir prints the archive (mixed)" "$want" "$(cd "$T/arch/projects/x" && bash "$R")"
assert_eq "--verbose adds TAB cwd" "$want${TAB}cwd" "$(cd "$T/arch/projects/x" && bash "$R" --verbose)"
assert_eq "from the root itself" "$want" "$(cd "$T/arch" && bash "$R")"
assert_exit "unknown option exits 2" 2 bash "$R" --bogus
assert_exit "extra arg exits 2" 2 bash "$R" --verbose x

# neither cwd nor pointer
assert_exit "neither exits 3" 3 bash -c 'cd "$1" && bash "$2"' _ "$T/other dir" "$R"
case "$ASSERT_OUT" in */dvalin:setup*) ok "neither: stderr names /dvalin:setup";; *) bad "neither: stderr names /dvalin:setup"; echo "     got: $ASSERT_OUT";; esac

# pointer from "/"
bash "$C" --pointer set "$T/arch"
assert_eq "from / uses the pointer" "$want${TAB}pointer" "$(cd / && bash "$R" --verbose)"
assert_eq "pointer without --verbose" "$want" "$(cd / && bash "$R")"
assert_eq "cwd wins over the pointer" "$want${TAB}cwd" "$(cd "$T/arch/projects/x" && bash "$R" --verbose)"

# a different archive in cwd beats the pointer
mkdir -p "$T/arch3"; printf '{"schema":1}\n' > "$T/arch3/dvalin.json"
assert_eq "cwd archive beats the pointer" "$(to_mixed "$(real_dir "$T/arch3")")${TAB}cwd" "$(cd "$T/arch3" && bash "$R" --verbose)"

# symlinked cwd resolves to the real path
if ln -s "$T/arch/projects/x" "$T/link x" 2>/dev/null && [ -L "$T/link x" ]; then
  assert_eq "walks up from the real path of a symlinked cwd (source is cwd, not pointer)" "$want${TAB}cwd" "$(cd "$T/link x" && bash "$R" --verbose)"
else
  echo "skip resolve-root symlinked cwd (ln -s unsupported)"
fi

# stale pointer
rm "$T/arch/dvalin.json"
assert_exit "stale pointer, no cwd match, exits 3" 3 bash -c 'cd "$1" && bash "$2"' _ "$T/other dir" "$R"
case "$ASSERT_OUT" in *"/dvalin:setup"*) ok "stale: stderr names /dvalin:setup";; *) bad "stale: stderr names /dvalin:setup"; echo "     got: $ASSERT_OUT";; esac
case "$ASSERT_OUT" in *"$want"*) ok "stale: stderr names the stale path";; *) bad "stale: stderr names the stale path"; echo "     got: $ASSERT_OUT";; esac

# pointer to a missing folder is also stale
printf '%s\n' "$T/gone" > "$DVALIN_CONFIG_DIR/archive-path"
assert_exit "pointer to a missing dir exits 3" 3 bash -c 'cd "$1" && bash "$2"' _ "$T/other dir" "$R"

t_end
t_summary
