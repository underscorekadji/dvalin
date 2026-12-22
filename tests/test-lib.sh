#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "lib"

# PERL
assert_eq "PERL is set" "yes" "$([ -n "$PERL" ] && echo yes)"
assert_eq "PERL is not MSWin32" "no" "$([ "$("$PERL" -e 'print $^O')" = MSWin32 ] && echo yes || echo no)"

# to_posix / to_mixed
mkdir -p "$T/sp ace Ä"
m="$(to_mixed "$T/sp ace Ä")"
assert_eq "to_mixed -> to_posix round-trips (space, Ä)" "$T/sp ace Ä" "$(to_posix "$m")"
assert_eq "to_posix leaves a POSIX path alone" "/tmp/a b" "$(to_posix "/tmp/a b")"

# real_dir
mkdir -p "$T/real dir"
if ln -s "$T/real dir" "$T/link" 2>/dev/null && [ -L "$T/link" ]; then
  want="$(cd "$T/real dir" && pwd -P)"
  assert_eq "real_dir resolves a symlinked dir" "$want" "$(real_dir "$T/link")"
else
  echo "skip real_dir symlink (ln -s unsupported)"
fi
assert_exit "real_dir of a missing path exits 3" 3 real_dir "$T/nope"

# is_cloud_path
HOME="$T/h"; mkdir -p "$HOME"
for p in "$HOME/Library/Mobile Documents/x" "$HOME/Library/CloudStorage/Dropbox/x" "/c/Users/a/OneDrive/x" \
         "/c/Users/a/OneDrive - Corp/x" "/d/Google Drive/x" "/d/Box/x"; do
  if is_cloud_path "$p"; then ok "is_cloud_path true: $p"; else bad "is_cloud_path true: $p"; fi
done
for p in "$HOME/print-archive" "$HOME/Documents/print-archive" "/c/Users/a/Boxes/x"; do
  if is_cloud_path "$p"; then bad "is_cloud_path false: $p"; else ok "is_cloud_path false: $p"; fi
done
# Documents is cloud only when iCloud Desktop & Documents sync is on (macOS)
if [ "$(uname -s)" = Darwin ]; then
  mkdir -p "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Documents"
  if is_cloud_path "$HOME/Documents/print-archive"; then ok "is_cloud_path Documents with iCloud sync"; else bad "is_cloud_path Documents with iCloud sync"; fi
fi

# is_os_junk
for n in .DS_Store ._a Thumbs.db desktop.ini; do
  if is_os_junk "$n"; then ok "is_os_junk true: $n"; else bad "is_os_junk true: $n"; fi
done
if is_os_junk a.stl; then bad "is_os_junk false: a.stl"; else ok "is_os_junk false: a.stl"; fi

# make_tmp
mkdir -p "$T/arch"
d="$(make_tmp "$T/arch")"
mt=no; if [ -d "$d" ] && [ "${d#"$T/arch/.dvalin/tmp."}" != "$d" ]; then mt=yes; fi
assert_eq "make_tmp makes a dir under .dvalin" yes "$mt"

# json_set / json_get
f="$T/cfg/x.json"
json_set "$f" a.b '"Ä \"q\""'
assert_eq "json_set/json_get round-trips" 'Ä "q"' "$(json_get "$f" a.b)"
assert_grep "json_set writes pretty JSON with the key" '"a"' "$f"
json_set "$f" n '3'; json_set "$f" o '{"z":1,"y":[1,2]}'
assert_eq "json_get of a number" "3" "$(json_get "$f" n)"
assert_eq "json_get of an object is compact JSON" '{"y":[1,2],"z":1}' "$(json_get "$f" o)"
assert_eq "json_set keeps other keys" 'Ä "q"' "$(json_get "$f" a.b)"
json_set "$f" "a.Ä" 5
assert_eq "json_get non-ASCII key round-trips" 5 "$(json_get "$f" "a.Ä")"
assert_grep "file holds the literal Ä key" "\"Ä\"" "$f"
cp "$f" "$T/before.json"
assert_exit "json_set through a non-object exits 2" 2 json_set "$f" n.t 2
case "$ASSERT_OUT" in *"n is not an object"*) ok "message names the prefix";; *) bad "message names the prefix"; echo "     output: $ASSERT_OUT";; esac
assert_eq "file unchanged after refusal" same "$(cmp -s "$f" "$T/before.json" && echo same)"
assert_eq "get a.b still intact" "Ä \"q\"" "$(json_get "$f" a.b)"
assert_exit "json_get of a missing key exits 3" 3 json_get "$f" a.nope
assert_exit "json_get of a missing file exits 3" 3 json_get "$T/none.json" a
assert_exit "json_set rejects invalid JSON value" 1 json_set "$f" k '{oops'
assert_eq "no temp files left behind" "1" "$(ls "$T/cfg" | wc -l | tr -d ' ')"

# json_set write failure is reported, not ignored (read-only dir; chmod does not bind on Windows/root)
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) echo "skip json_set read-only test (Windows)";;
  *)
    if [ "$(id -u)" = 0 ]; then echo "skip json_set read-only test (root)"; else
      mkdir -p "$T/ro"; chmod 555 "$T/ro"
      assert_exit "json_set into a read-only dir fails" 1 json_set "$T/ro/x.json" a '1'
      case "$ASSERT_OUT" in *"cannot write $T/ro/x.json"*) ok "json_set reports 'cannot write <path>'";; *) bad "json_set reports 'cannot write <path>'"; echo "     output: $ASSERT_OUT";; esac
      assert_no_path "no file created in the read-only dir" "$T/ro/x.json"
      chmod 755 "$T/ro"
    fi;;
esac


# json_str / json_valid
assert_eq "json_str escapes quotes, keeps Ä" '"Ä \"x\""' "$(printf '%s' 'Ä "x"' | json_str)"
assert_eq "json_str chomp strips exactly one CRLF" '"a\r\n"' "$(printf 'a\r\n\r\n' | json_str chomp)"
assert_eq "json_str without chomp keeps the newline" '"a\n"' "$(printf 'a\n' | json_str)"
assert_exit "json_valid accepts a scalar" 0 json_valid true
assert_exit "json_valid rejects junk" 1 json_valid '{nope'

t_end
t_summary
