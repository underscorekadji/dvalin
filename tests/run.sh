#!/usr/bin/env bash
# Runs every tests/test-*.sh with bash; exits non-zero if any fails.
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
HERE="$(cd "$(dirname "$_src")" && pwd)"
failed=0; total=0
echo "bash: ${BASH_VERSION:-unknown} (${BASH:-bash})"
for t in "$HERE"/test-*.sh; do
  [ -e "$t" ] || continue
  total=$((total + 1))
  echo "=== $(basename "$t")"
  if ! "${BASH:-bash}" "$t"; then failed=$((failed + 1)); echo "=== FAILED: $(basename "$t")"; fi
done
echo "test files: $total, failed: $failed"
[ "$failed" -eq 0 ]
