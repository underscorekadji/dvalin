#!/usr/bin/env bash
# Eval suite self-test: every case is complete and its fixture builds a valid small archive.
# Runs no eval and calls no model.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
. "$S/lib.sh"
E="$DVALIN_ROOT/evals"; TPL="$DVALIN_ROOT/templates/archive/CLAUDE.md"; export TPL

t_begin "eval cases"
for c in failed-row-cancels other-failure-keeps lesson-used lesson-not-a-clearance setup-mismatch record-problem record-ok record-two-remarks record-mid-design own-design unmeasured-part; do
  assert_file "$c: prompt.md" "$E/$c/prompt.md"
  assert_file "$c: case.yaml" "$E/$c/case.yaml"
  assert_file "$c: result grader" "$E/$c/graders/result.md"
  assert_file "$c: skill-fired grader" "$E/$c/graders/skill-fired.md"
  assert_grep "$c: schema version" 'schema_version: "1.1"' "$E/$c/case.yaml"
  assert_grep "$c: case name matches its folder" "name: $c" "$E/$c/case.yaml"
  # scaffold_script counts only inside context:
  if [ -f "$E/$c/case.yaml" ] && "$PERL" -0ne 'exit(/^context:\r?\n  scaffold_script: fixture\.sh\r?$/m ? 0 : 1)' "$E/$c/case.yaml"; then ok "$c: scaffold_script is under context"
  else bad "$c: scaffold_script is under context"; fi

  mkdir "$T/$c" || { bad "$c: temp folder"; continue; }
  if ( cd "$T/$c" && bash "$E/$c/fixture.sh" ) >/dev/null 2>&1; then ok "$c: fixture runs"; else bad "$c: fixture runs"; fi
  for f in dvalin.json docs/printer.md projects/desk-clip/README.md projects/desk-clip/LOG.md; do
    assert_file "$c: fixture creates $f" "$T/$c/$f"
  done
  if [ -f "$T/$c/dvalin.json" ] && json_valid "$(cat "$T/$c/dvalin.json")"; then ok "$c: dvalin.json is valid"; else bad "$c: dvalin.json is valid"; fi
  # a second run must not overwrite an archive
  if [ -f "$E/$c/fixture.sh" ]; then
    ( cd "$T/$c" && bash "$E/$c/fixture.sh" ) >/dev/null 2>&1; assert_eq "$c: fixture refuses an existing archive" 1 "$?"
  else bad "$c: fixture refuses an existing archive"; fi
done
assert_grep "lesson-used: the fixture has lessons" '## Print lessons' "$T/lesson-used/docs/printer.md"
if [ -f "$T/record-problem/docs/printer.md" ] && ! grep -q '## Print lessons' "$T/record-problem/docs/printer.md"; then ok "record-problem: the fixture has no lessons section"
else bad "record-problem: the fixture has no lessons section"; fi
for c in record-problem record-ok record-two-remarks record-mid-design; do assert_file "$c: v2 was exported" "$T/$c/projects/desk-clip/cad/desk-clip-v2.f3d"; done
assert_file "record-mid-design: v3 was exported" "$T/record-mid-design/projects/desk-clip/cad/desk-clip-v3.f3d"
assert_grep "record-mid-design: the log entry must be v3" "## v3 " "$E/record-mid-design/graders/writes-log.md"
# evals don't load an archive's CLAUDE.md, so these cases carry a copy of it as extra system prompt
for c in setup-mismatch own-design; do
  if "$PERL" -0ne 's/\r//g; exit 1 unless /  append_system_prompt: \|\n(.*)\z/s; my $c = $1; $c =~ s/^    //mg; open my $h, "<", $ENV{TPL} or exit 1; my $t = <$h>; $t =~ s/\r//g; exit($c eq $t ? 0 : 1)' "$E/$c/case.yaml"; then ok "$c: carries the archive's CLAUDE.md"
  else bad "$c: carries the archive's CLAUDE.md"; fi
done
if grep -qxF 'evals/results/' "$DVALIN_ROOT/.gitignore"; then ok "eval results are git-ignored"; else bad "eval results are git-ignored"; fi
t_end

t_summary
