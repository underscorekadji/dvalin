#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "setup-status"
SS="$S/setup-status.sh"
C="$S/config.sh"
TAB="$(printf '\t')"
# $T already holds a space and a non-ASCII character; HOME inherits both.
HOME="$T/h ome"; export HOME; mkdir -p "$HOME"
mkdir -p "$T/elsewhere" "$T/arch/projects/x"
H_LINE="home${TAB}$(to_mixed "$HOME")"

# run_ss <dir>: run the probe from <dir>; output in $OUT, exit code in $RC
run_ss() { RC=0; OUT="$(cd "$1" && bash "$SS" 2>"$T/err")" || RC=$?; }
lines() { printf '%s\n' "$@"; }
nth() { printf '%s\n' "$OUT" | sed -n "$1p"; }

# usage
assert_exit "an argument is a usage error (exit 2)" 2 bash "$SS" --verbose
case "$ASSERT_OUT" in *usage:*) ok "usage line on stderr";; *) bad "usage line on stderr: $ASSERT_OUT";; esac
assert_exit "two arguments exit 2" 2 bash "$SS" a b

# nothing set up
run_ss "$T/elsewhere"
assert_eq "nothing set up: exit 0" 0 "$RC"
assert_eq "nothing set up: five lines" "$(lines "$H_LINE" "archive${TAB}-${TAB}none" "progress${TAB}-${TAB}-" "pointer${TAB}-${TAB}none" "saved${TAB}{}")" "$OUT"
assert_eq "nothing set up: stderr empty" "" "$(cat "$T/err")"
assert_no_path "probe writes no config dir" "$DVALIN_CONFIG_DIR"

# progress saved
bash "$C" --state set-json step 3
printf '%s\n' "$T/new archive" | bash "$C" --state set archive_path -
run_ss "$T/elsewhere"
assert_eq "progress saved: exit 0" 0 "$RC"
SAVED='saved'"$TAB"'{"archive_path":"'"$T"'/new archive","step":3}'
assert_eq "progress saved: all lines" "$(lines "$H_LINE" "archive${TAB}-${TAB}none" "progress${TAB}3${TAB}$T/new archive" "pointer${TAB}-${TAB}none" "$SAVED")" "$OUT"

# saved: user text with quotes, a tab and a newline stays on one line, as escaped JSON
printf 'Ä "q"\ttab\nline2' | bash "$C" --state set init.printer.plate -
bash "$C" --state set-json init.modules.index true
run_ss "$T/elsewhere"
assert_eq "saved: still five lines" 5 "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
SAVED='saved'"$TAB"'{"archive_path":"'"$T"'/new archive","init":{"modules":{"index":true},"printer":{"plate":"Ä \"q\"\ttab\nline2"}},"step":3}'
assert_eq "saved: escaped compact JSON" "$SAVED" "$(nth 5)"
assert_eq "saved: no git_identity key until it is answered" "" "$(nth 5 | grep -F git_identity)"

# step saved, archive_path not yet
bash "$C" --state clear
bash "$C" --state set-json step 2
run_ss "$T/elsewhere"
assert_eq "step without archive_path" "progress${TAB}2${TAB}-" "$(printf '%s\n' "$OUT" | sed -n 3p)"
bash "$C" --state clear

# an unreadable state file still exits 0, reads as "-" and warns
mkdir -p "$DVALIN_CONFIG_DIR"; printf '{not json' > "$DVALIN_CONFIG_DIR/setup-state.json"
run_ss "$T/elsewhere"
assert_eq "broken state: exit 0" 0 "$RC"
assert_eq "broken state: progress -" "progress${TAB}-${TAB}-" "$(printf '%s\n' "$OUT" | sed -n 3p)"
assert_eq "broken state: saved {}" "saved${TAB}{}" "$(nth 5)"
case "$(cat "$T/err")" in *"dvalin: warning:"*setup-state.json*) ok "broken state: warning names the file";; *) bad "broken state: warning names the file: $(cat "$T/err")";; esac
bash "$C" --state clear

# archive in the cwd (from a subfolder)
printf '{"schema":1}\n' > "$T/arch/dvalin.json"
want="$(to_mixed "$(real_dir "$T/arch")")"
run_ss "$T/arch/projects/x"
assert_eq "cwd archive: exit 0" 0 "$RC"
assert_eq "cwd archive: archive line" "archive${TAB}${want}${TAB}cwd" "$(printf '%s\n' "$OUT" | sed -n 2p)"

# archive via the pointer
bash "$C" --pointer set "$T/arch"
run_ss "$T/elsewhere"
assert_eq "pointer archive: exit 0" 0 "$RC"
assert_eq "pointer archive: archive line" "archive${TAB}${want}${TAB}pointer" "$(printf '%s\n' "$OUT" | sed -n 2p)"
assert_eq "pointer archive: pointer valid" "pointer${TAB}${want}${TAB}valid" "$(nth 4)"
run_ss "$T/arch/projects/x"
assert_eq "cwd archive with a pointer: pointer line still reported" "pointer${TAB}${want}${TAB}valid" "$(nth 4)"

# archive plus saved progress: both lines are reported
bash "$C" --state set-json step 4
printf '%s\n' "$want" | bash "$C" --state set archive_path -
run_ss "$T/elsewhere"
SAVED='saved'"$TAB"'{"archive_path":"'"$want"'","step":4}'
assert_eq "pointer + progress" "$(lines "$H_LINE" "archive${TAB}${want}${TAB}pointer" "progress${TAB}4${TAB}${want}" "pointer${TAB}${want}${TAB}valid" "$SAVED")" "$OUT"
bash "$C" --state clear

# the pointer's folder lost its dvalin.json: moved, with the pointer's path
rm "$T/arch/dvalin.json"
run_ss "$T/elsewhere"
assert_eq "moved: exit 0" 0 "$RC"
assert_eq "moved: archive line" "archive${TAB}${want}${TAB}moved" "$(printf '%s\n' "$OUT" | sed -n 2p)"
assert_eq "moved: stderr empty" "" "$(cat "$T/err")"
assert_eq "moved: pointer stale" "pointer${TAB}${want}${TAB}stale" "$(nth 4)"

# the pointer names a folder that is gone
printf '%s\n' "$T/gone dir" > "$DVALIN_CONFIG_DIR/archive-path"
run_ss "$T/elsewhere"
assert_eq "pointer to a missing folder: exit 0" 0 "$RC"
assert_eq "pointer to a missing folder: moved" "archive${TAB}$T/gone dir${TAB}moved" "$(printf '%s\n' "$OUT" | sed -n 2p)"
assert_eq "pointer to a missing folder: stale" "pointer${TAB}$T/gone dir${TAB}stale" "$(nth 4)"

# an empty pointer file counts as no pointer
: > "$DVALIN_CONFIG_DIR/archive-path"
run_ss "$T/elsewhere"
assert_eq "empty pointer: none" "archive${TAB}-${TAB}none" "$(printf '%s\n' "$OUT" | sed -n 2p)"
assert_eq "empty pointer: pointer none" "pointer${TAB}-${TAB}none" "$(nth 4)"
assert_eq "empty pointer: exit 0" 0 "$RC"

t_end
t_summary
