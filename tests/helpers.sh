# Test helpers; source from a tests/test-*.sh file.
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
S="$DVALIN_ROOT/scripts"
T_PASS=0; T_FAIL=0; T_NAME=""; T=""

# t_begin <name>: fresh temp dir with a space and a non-ASCII char in its name.
t_begin() {
  T_NAME="$1"
  T="$(mktemp -d "${TMPDIR:-/tmp}/dvalin test Ä.XXXXXX")" || { echo "cannot create temp dir" >&2; exit 1; }
  DVALIN_CONFIG_DIR="$T/config"; export DVALIN_CONFIG_DIR
  echo "--- $T_NAME"
}
t_end() {
  if [ -n "$T" ] && [ -d "$T" ]; then chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"; fi
  T=""
}
ok()  { T_PASS=$((T_PASS + 1)); echo "ok   $1"; }
bad() { T_FAIL=$((T_FAIL + 1)); echo "FAIL $1"; }
assert_eq() {
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1"; echo "     expected: [$2]"; echo "     actual:   [$3]"; fi
}
assert_file() { if [ -f "$2" ]; then ok "$1"; else bad "$1 (missing file: $2)"; fi; }
assert_no_path() { if [ ! -e "$2" ] && [ ! -L "$2" ]; then ok "$1"; else bad "$1 (exists: $2)"; fi; }
assert_grep() {
  if [ -f "$3" ] && grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1 (no '$2' in $3)"; fi
}
# assert_exit <desc> <code> <cmd...>: runs in a subshell; combined output is left in $ASSERT_OUT.
assert_exit() {
  _desc="$1"; _want="$2"; shift 2
  ASSERT_OUT="$( ( "$@" ) 2>&1 )"; _rc=$?
  if [ "$_rc" -eq "$_want" ]; then ok "$_desc"; else bad "$_desc (exit $_rc, wanted $_want)"; echo "     output: $ASSERT_OUT"; fi
}
t_summary() {
  echo "passed: $T_PASS, failed: $T_FAIL"
  [ "$T_FAIL" -eq 0 ]
}
