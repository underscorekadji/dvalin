#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

U="$S/update-index.sh"
mk() { # mk <dir>: minimal archive
  mkdir -p "$1/projects"; printf '{"schema":1,"modules":{"index":true}}\n' > "$1/dvalin.json"
  cp "$DVALIN_ROOT/templates/archive/README.md" "$1/README.md"
}

t_begin "update-index: add"
A="$T/arch"; mk "$A"
printf '%s\n' 'Desk | [clip]' | assert_exit "add exit 0" 0 bash "$U" --root "$A" add desk-clip 2026-01-02
ASSERT_OUT=""
printf '%s\n' 'Desk | [clip]' > "$T/title"
bash "$U" --root "$A" add second 2026-01-03 < "$T/title"
assert_grep "row escaped" '| [Desk \| \[clip\]](projects/desk-clip/) | 2026-01-02 |' "$A/README.md"
assert_eq "rows before end marker" "second-row-order" "$(awk '/index:start/{s=1} /index:end/{s=0} s&&/desk-clip/{a=NR} s&&/second/{b=NR} END{print (a<b)?"second-row-order":"bad"}' "$A/README.md")"
assert_eq "end marker last" "<!-- project-index:end -->" "$(grep -n 'index:end' "$A/README.md" | tail -1 | cut -d: -f2-)"
printf '' | assert_exit "empty title exit 2" 2 bash "$U" --root "$A" add x 2026-01-03
printf 'a\nb\n' | assert_exit "two-line title exit 2" 2 bash "$U" --root "$A" add x 2026-01-03
printf 'T\n' | assert_exit "bad slug exit 2" 2 bash "$U" --root "$A" add Bad 2026-01-03
printf 'T\n' | assert_exit "bad date exit 2" 2 bash "$U" --root "$A" add x 01-03
assert_exit "bad verb exit 2" 2 bash "$U" --root "$A" frob
assert_exit "missing root exit 3" 3 bash "$U" --root "$T/nope" check
# the README keeps its mode (meaningless on Windows, so not checked there)
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) echo "skip README mode check (Windows)";;
  *)
    chmod 640 "$A/README.md"
    printf 'Mode\n' | bash "$U" --root "$A" add mode-kept 2026-01-04
    assert_eq "README mode kept" "-rw-r-----" "$(ls -l "$A/README.md" | cut -c1-10)"
    chmod 644 "$A/README.md"
    printf 'Mode 2\n' | bash "$U" --root "$A" add mode-kept-2 2026-01-05
    assert_eq "README mode 644 kept" "-rw-r--r--" "$(ls -l "$A/README.md" | cut -c1-10)"
    ;;
esac
t_end

t_begin "update-index: CRLF"
A="$T/arch"; mk "$A"; perl -pi -e 's/\n/\r\n/' "$A/README.md"
printf 'Crlf title\n' | bash "$U" --root "$A" add crlf-one 2026-02-01
lines="$(wc -l < "$A/README.md" | tr -d ' ')"
crlf="$(perl -ne '$n++ if /\r\n\z/; END{print $n+0}' "$A/README.md")"
assert_eq "every line still CRLF" "$lines" "$crlf"
assert_eq "no bare LF" 0 "$(perl -ne '$n++ if /[^\r]\n\z/ || /^\n\z/; END{print $n+0}' "$A/README.md")"
assert_eq "row line ends in CR LF" 1 "$("$PERL" -e 'open(my $f, "<:raw", $ARGV[0]) or exit 1; my $r = 0; while (<$f>) { $r = 1 if /crlf-one/ && /\r\n\z/ } print $r' "$A/README.md")"
assert_eq "row sits right before end marker" "crlf-one" "$(grep -B1 'index:end' "$A/README.md" | head -1 | sed 's/.*projects\/\(crlf-one\).*/\1/')"
assert_exit "check on CRLF ok" 0 bash "$U" --root "$A" check
t_end

t_begin "update-index: broken markers"
good() { A="$T/arch"; rm -rf "$A"; mk "$A"; }
case_bad() { # case_bad <desc> ; README already modified in $A
  cp "$A/README.md" "$T/before"
  printf 'T\n' | assert_exit "$1: add exit 4" 4 bash "$U" --root "$A" add some-slug 2026-03-01
  cmp -s "$T/before" "$A/README.md" && ok "$1: byte-identical" || bad "$1: file changed"
  assert_exit "$1: check exit 4" 4 bash "$U" --root "$A" check
  assert_eq "$1: no temp left" "" "$(ls -A "$A" | grep 'tmp' || true)"
}
good; assert_exit "check good exit 0" 0 bash "$U" --root "$A" check
good; perl -ni -e 'print unless /index:start/' "$A/README.md"; case_bad "missing start"
good; perl -ni -e 'print unless /index:end/' "$A/README.md"; case_bad "missing end"
good; printf '<!-- project-index:end -->\n' >> "$A/README.md"; case_bad "duplicate end"
good; printf '<!-- project-index:start -->\n' >> "$A/README.md"; case_bad "duplicate start"
good; printf '# Swapped\n<!-- project-index:end -->\n<!-- project-index:start -->\n' > "$A/README.md"; case_bad "swapped"
good; perl -pi -e 's/^(<!-- project-index:end -->)/  $1/' "$A/README.md"; case_bad "indented marker"
good; rm "$A/README.md"; assert_exit "no README exit 4" 4 bash "$U" --root "$A" check
t_end
t_summary
