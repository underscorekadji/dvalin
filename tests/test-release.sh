#!/usr/bin/env bash
# Tests for .github/scripts/bump-version.sh (used by the release workflow).
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
. "$S/lib.sh"
B="$DVALIN_ROOT/.github/scripts/bump-version.sh"

# mk <version>: a plugin.json like the real one, with the given version value.
mk() {
  printf '{\n  "name": "dvalin",\n  "version": "%s",\n  "description": "A \\"quoted\\" text, with: commas",\n  "author": { "name": "x" }\n}\n' "$1" > "$T/plugin.json"
}

t_begin "patch, minor and major raise the right part and reset the lower ones"
for c in "patch 0.2.1 0.2.2" "minor 0.2.1 0.3.0" "major 0.2.1 1.0.0" "patch 1.9.9 1.9.10" "minor 1.9.9 1.10.0"; do
  set -- $c
  mk "$2"
  out="$(bash "$B" "$1" "$T/plugin.json")"
  assert_eq "$1 $2 prints $3" "$3" "$out"
  got="$("$PERL" -MJSON::PP -e 'local $/; open my $h, "<", $ARGV[0] or die; print JSON::PP->new->decode(<$h>)->{version}' "$T/plugin.json")"
  assert_eq "$1 $2 writes $3" "$3" "$got"
done
t_end

t_begin "only the version line changes; the rest of the file keeps its bytes"
mk 0.2.1; cp "$T/plugin.json" "$T/before.json"
bash "$B" patch "$T/plugin.json" >/dev/null
assert_eq "one changed line" "1" "$(diff "$T/before.json" "$T/plugin.json" | grep -c '^>')"
assert_grep "description kept" 'A \"quoted\" text, with: commas' "$T/plugin.json"
t_end

t_begin "bad input is refused and leaves the file untouched"
mk 0.2.1; cp "$T/plugin.json" "$T/before.json"
assert_exit "unknown part -> usage (2)" 2 bash "$B" build "$T/plugin.json"
assert_exit "no arguments -> usage (2)" 2 bash "$B"
assert_exit "missing file -> error (1)" 1 bash "$B" patch "$T/nope.json"
assert_eq "file unchanged after the refusals" "" "$(diff "$T/before.json" "$T/plugin.json")"
for v in 2026.12 v0.2.1 01.2.3 0.2.1-rc.1 ""; do
  mk "$v"
  assert_exit "version '$v' is not MAJOR.MINOR.PATCH -> error (1)" 1 bash "$B" patch "$T/plugin.json"
done
printf '{ "name": "dvalin" }\n' > "$T/plugin.json"
assert_exit "no version field -> error (1)" 1 bash "$B" patch "$T/plugin.json"
printf '{ "version": "0.1.0", "x": { "version": "0.1.0" } }\n' > "$T/plugin.json"
assert_exit "two version lines -> error (1)" 1 bash "$B" patch "$T/plugin.json"
t_end

t_summary
