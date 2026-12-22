#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "config"
C="$S/config.sh"
ST="$DVALIN_CONFIG_DIR/setup-state.json"

# --- usage
assert_exit "no args exits 2" 2 bash "$C"
assert_exit "unknown mode exits 2" 2 bash "$C" --bogus get x
assert_exit "unknown verb exits 2" 2 bash "$C" --state frob x
assert_exit "get without key exits 2" 2 bash "$C" --state get

# --- state: strings (caller passes the mixed form of a path)
mkdir -p "$T/a b"
bash "$C" --state set archive_path "$(to_mixed "$T/a b")"
assert_file "state file created on first set" "$ST"
assert_eq "state get archive_path (space path)" "$(to_mixed "$T/a b")" "$(bash "$C" --state get archive_path)"
bash "$C" --state set "git_identity.name" "Ä Üser"
assert_eq "dotted set creates nested object, keeps Ä" "Ä Üser" "$(bash "$C" --state get git_identity.name)"
bash "$C" --state set step 7
assert_grep "string 7 is stored quoted" '"step" : "7"' "$ST"

# --- set-json
bash "$C" --state set-json init '{"printer":{"materials":[{"brand":"Ä \"x\""}]}}'
out="$(bash "$C" --state get init.printer.materials)"
case "$out" in *'Ä \"x\"'*) ok "set-json keeps Ä and escaped quotes";; *) bad "set-json keeps Ä and escaped quotes"; echo "     got: $out";; esac
bash "$C" --state set-json step 3
assert_grep "set-json stores a number" '"step" : 3' "$ST"
before="$(cat "$ST")"
assert_exit "set-json with invalid JSON exits 2" 2 bash "$C" --state set-json init '{nope'
assert_eq "invalid JSON leaves the file untouched" "$before" "$(cat "$ST")"
# intended: a null intermediate becomes an object. Setup's manual printer entry relies on it:
# it saves init.printer.manual null, then init.printer.manual.build_volume and the rest.
bash "$C" --state set-json init.printer.manual null
assert_eq "set-json null is stored as null" null "$(bash "$C" --state get init.printer.manual)"
bash "$C" --state set init.printer.manual.build_volume - <<'EOF'
300x300x300
EOF
bash "$C" --state set-json init.printer.manual.nozzles 2
assert_eq "null intermediate became an object" '{"build_volume":"300x300x300","nozzles":2}' "$(bash "$C" --state get init.printer.manual)"
case "$(bash "$C" --state get init.printer.materials)" in *brand*) ok "the other keys under init.printer stay";; *) bad "the other keys under init.printer stay";; esac

# --- set-json <key> - (JSON on stdin: structured values that hold user text)
MAT='[{"brand":"Ä \"q\" \\ | $(echo x)","type":"PLA","colour":"Тёмно-синий"},{"brand":"Prusa","type":"PETG","colour":"a|b"}]'
want_mat="$(printf '%s' "$MAT" | "$PERL" -MJSON::PP -e 'local $/; binmode(STDIN); binmode(STDOUT); print JSON::PP->new->utf8->canonical->encode(JSON::PP->new->utf8->decode(<STDIN>))')"
got_mat() { bash "$C" "$@" | "$PERL" -MJSON::PP -e 'local $/; binmode(STDIN); binmode(STDOUT); print JSON::PP->new->utf8->canonical->encode(JSON::PP->new->utf8->decode(<STDIN>))'; }
cd "$T"
bash "$C" --state set-json init.printer.materials - <<EOF
$MAT
EOF
assert_eq "--state set-json - round-trips the array exactly" "$want_mat" "$(got_mat --state get init.printer.materials)"
assert_no_path "set-json - ran nothing from the text" "$T/x"
before="$(cat "$ST")"
assert_exit "--state set-json - with invalid JSON exits 2" 2 bash -c 'printf "%s\n" "[{nope" | bash "$1" --state set-json init.printer.materials -' _ "$C"
assert_eq "--state invalid stdin leaves the file untouched" "$before" "$(cat "$ST")"
assert_exit "--state set-json - with empty stdin exits 2" 2 bash -c 'bash "$1" --state set-json init.printer.materials - < /dev/null' _ "$C"
assert_eq "--state empty stdin leaves the file untouched" "$before" "$(cat "$ST")"
mkdir -p "$T/jarch"; printf '{"schema":1}\n' > "$T/jarch/dvalin.json"
bash "$C" --archive --root "$T/jarch" set-json printer.materials - <<EOF
$MAT
EOF
assert_eq "--archive set-json - round-trips the array exactly" "$want_mat" "$(got_mat --archive --root "$T/jarch" get printer.materials)"
before="$(cat "$T/jarch/dvalin.json")"
assert_exit "--archive set-json - with invalid JSON exits 2" 2 bash -c 'printf "%s\n" "{x" | bash "$1" --archive --root "$2" set-json printer.materials -' _ "$C" "$T/jarch"
assert_exit "--archive set-json - with empty stdin exits 2" 2 bash -c 'bash "$1" --archive --root "$2" set-json printer.materials - < /dev/null' _ "$C" "$T/jarch"
assert_eq "--archive invalid/empty stdin leaves the file untouched" "$before" "$(cat "$T/jarch/dvalin.json")"

# --- dangerous strings (Review Focus 4)
cd "$T"
printf '%s\n' '"; touch x; "' | bash "$C" --state set note -
assert_eq "stdin value stored verbatim, one newline stripped" '"; touch x; "' "$(bash "$C" --state get note)"
assert_no_path "no file x was created" "$T/x"
bash "$C" --state set note2 - <<'EOT'
$(touch y) `touch y` | 'q' "d" \ back
EOT
assert_eq "heredoc value verbatim" '$(touch y) `touch y` | '"'q'"' "d" \ back' "$(bash "$C" --state get note2)"
assert_no_path "no file y was created" "$T/y"
printf 'a\n\n' | bash "$C" --state set two -
assert_eq "only ONE trailing newline is stripped" "$(printf 'a\n')" "$(bash "$C" --state get two)"
printf 'a\r\n' | bash "$C" --state set crlf -
assert_eq "a trailing CRLF is stripped" "a" "$(bash "$C" --state get crlf)"
bash "$C" --state set arg '$(touch z)'
assert_eq "dangerous argument stored verbatim" '$(touch z)' "$(bash "$C" --state get arg)"
assert_no_path "no file z was created" "$T/z"

# --- missing keys
assert_exit "get missing.key exits 3" 3 bash "$C" --state get missing.key
assert_exit "get through a scalar exits 3" 3 bash "$C" --state get step.deeper
assert_exit "set through a scalar exits 2" 2 bash "$C" --state set step.deeper x

# --- state clear
bash "$C" --state clear
assert_no_path "--state clear removes the file" "$ST"
assert_exit "--state clear when absent is ok" 0 bash "$C" --state clear
assert_exit "--state get with no file exits 3" 3 bash "$C" --state get step

# --- archive
mkdir -p "$T/arch"
assert_exit "--archive without dvalin.json exits 3" 3 bash "$C" --archive --root "$T/arch" get modules.index
case "$ASSERT_OUT" in */dvalin:setup*) ok "message names /dvalin:setup";; *) bad "message names /dvalin:setup"; echo "     got: $ASSERT_OUT";; esac
assert_exit "--archive set without dvalin.json exits 3" 3 bash "$C" --archive --root "$T/arch" set-json modules.index true
assert_no_path "config.sh never creates dvalin.json" "$T/arch/dvalin.json"
printf '{"schema":1}\n' > "$T/arch/dvalin.json"
bash "$C" --archive --root "$T/arch" set-json modules.index true
assert_eq "--archive --root get modules.index" "true" "$(bash "$C" --archive --root "$T/arch" get modules.index)"
assert_eq "--archive get schema" "1" "$(bash "$C" --archive --root "$T/arch" get schema)"
assert_exit "--archive missing key exits 3" 3 bash "$C" --archive --root "$T/arch" get nope
assert_exit "--archive --root to a missing dir exits 3" 3 bash "$C" --archive --root "$T/none" get schema
# without --root: found from cwd like resolve-root.sh
mkdir -p "$T/arch/projects/x"
assert_eq "--archive without --root walks up from cwd" "true" "$(cd "$T/arch/projects/x" && bash "$C" --archive get modules.index)"
assert_exit "--archive without --root and no archive exits 3" 3 bash -c 'cd "$1" && bash "$2" --archive get schema' _ "$T/config" "$C"

# --- pointer
PTR="$DVALIN_CONFIG_DIR/archive-path"
assert_exit "--pointer get with no pointer exits 3" 3 bash "$C" --pointer get
assert_exit "--pointer clear when absent is ok" 0 bash "$C" --pointer clear
mkdir -p "$T/empty dir"
assert_exit "--pointer set to a missing dir exits 3" 3 bash "$C" --pointer set "$T/nowhere"
assert_exit "--pointer set without dvalin.json exits 4" 4 bash "$C" --pointer set "$T/empty dir"
assert_no_path "refused pointer set wrote nothing" "$PTR"
mkdir -p "$T/arch2 Ä"; printf '{"schema":1}\n' > "$T/arch2 Ä/dvalin.json"
bash "$C" --pointer set "$T/arch2 Ä"
assert_file "pointer file written" "$PTR"
want="$(to_mixed "$(real_dir "$T/arch2 Ä")")"
assert_eq "pointer is one line in mixed form" "$(printf '%s\n' "$want")" "$(cat "$PTR")"
assert_eq "--pointer get prints it" "$want" "$(bash "$C" --pointer get)"
assert_eq "no tmp files left behind" "archive-path" "$(ls "$DVALIN_CONFIG_DIR" | tr '\n' ' ' | sed 's/ $//')"
rm "$T/arch2 Ä/dvalin.json"
assert_eq "--pointer get does not validate the target" "$want" "$(bash "$C" --pointer get)"
bash "$C" --pointer clear
assert_no_path "--pointer clear removes the file" "$PTR"

t_end
t_summary
