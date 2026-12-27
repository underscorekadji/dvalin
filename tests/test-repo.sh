#!/usr/bin/env bash
# Repository-level checks: README drawings, README links, contributor files.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
. "$S/lib.sh"
cd "$DVALIN_ROOT" || exit 1

# --- drawings
echo "--- drawings"
for f in assets/dvalin-assembly.svg assets/dvalin-lifecycle.svg; do
  if [ ! -f "$f" ]; then bad "$f exists"; continue; fi
  ok "$f exists"
  for s in '<svg' 'xmlns="http://www.w3.org/2000/svg"' 'viewBox=' 'role="img"' '<title'; do
    assert_grep "$f has $s" "$s" "$f"
  done
  # root element: fixed numeric width and height (GitHub serves it as <img>)
  if "$PERL" -0ne 'exit(/<svg\b[^>]*\swidth="[0-9]+"[^>]*\sheight="[0-9]+"/ ? 0 : 1)' "$f"; then ok "$f root has numeric width and height"
  else bad "$f root has numeric width and height"; fi
  # a full-width blueprint background, so the drawing reads on light and dark themes
  if "$PERL" -0ne 'my ($h) = /<svg\b[^>]*\sheight="([0-9]+)"/; exit(defined $h && /<rect\b(?=[^>]*\sx="0")(?=[^>]*\sy="0")(?=[^>]*\swidth="900")(?=[^>]*\sheight="$h")(?=[^>]*\sfill="#1f4e8c")[^>]*>/i ? 0 : 1)' "$f"; then ok "$f has the blueprint background rect"
  else bad "$f has the blueprint background rect"; fi
  if grep -niE '<script|foreignObject|<image|[[:space:]]on[a-z]+=' "$f"; then bad "$f has no script, foreignObject, image or event handler"
  else ok "$f has no script, foreignObject, image or event handler"; fi
  if grep -noE 'href="[^#][^"]*"|href='"'"'[^#]' "$f"; then bad "$f has only local #href references"
  else ok "$f has only local #href references"; fi
done
if grep -qE '<rect x="[0-9]+" y="210" width="(1[3-9][0-9]|[2-9][0-9]{2})"' assets/dvalin-assembly.svg; then ok "GitHub box in the assembly is at least 130px wide"; else bad "GitHub box in the assembly is at least 130px wide"; fi
if git ls-files -s assets | grep -q '^100755'; then bad "nothing in assets/ is executable"; else ok "nothing in assets/ is executable"; fi
if git ls-files -co --exclude-standard assets | grep -vqE '\.svg$'; then bad "assets/ holds only .svg files"; else ok "assets/ holds only .svg files"; fi

# --- readme
echo "--- readme"
R=README.md
# every relative link or image target exists with this exact case (GitHub is case-sensitive)
files="$(git ls-files -co --exclude-standard)"
targets="$("$PERL" -ne 'while (/\]\(([^)\s]+)\)|src="([^"]+)"/g) { my $t = defined $1 ? $1 : $2; next if $t =~ m{^(https?:|mailto:|#)}; $t =~ s/#.*//; print "$t\n" }' "$R")"
[ -n "$targets" ] || bad "README has relative links to check"
while IFS= read -r t; do
  [ -n "$t" ] || continue
  if printf '%s\n' "$files" | grep -qxF -- "$t"; then ok "README link $t exists"; else bad "README link $t exists (exact case)"; fi
done <<EOF
$targets
EOF
# section order
want='## How it works|## Requirements|## Install|## First run|## Commands|## Testing and feedback|## Troubleshooting|## Permissions and privacy|## Contributing|## License'
got="$(grep -E '^## ' "$R" | paste -sd'|' -)"
assert_eq "README sections in order" "$want" "$got"
# both drawings, each with a non-empty alt text
for svg in assets/dvalin-assembly.svg assets/dvalin-lifecycle.svg; do
  if grep -qE "!\[[^]]+\]\($svg\)|<img[^>]*alt=\"[^\"]+\"[^>]*src=\"$svg\"|<img[^>]*src=\"$svg\"[^>]*alt=\"[^\"]+\"" "$R"; then ok "README shows $svg with alt text"
  else bad "README shows $svg with alt text"; fi
done
if grep -n '^## Releasing' "$R"; then bad "README has no Releasing section (it lives in CONTRIBUTING.md)"
else ok "README has no Releasing section (it lives in CONTRIBUTING.md)"; fi

# --- repo: contributor files, no working documents left
echo "--- repo"
assert_no_path "docs/ is gone" "$DVALIN_ROOT/docs"
# the pattern is assembled so this file does not match itself
p_docs='docs/(specs|plans|walkthroughs|prototype-findings)'; p_proto='prototype[ -]'"(Q[0-9]|findings)"
left="$(git grep -lE "$p_docs|$p_proto" -- . ':!tests/test-repo.sh' 2>&1)"; rc=$?
# git grep: 1 = no match (good), 0 = matches, anything else = git failed
if [ "$rc" -eq 1 ]; then ok "no tracked file refers to the removed working documents"
else bad "no tracked file refers to the removed working documents (git grep exit $rc)"; echo "     $left"; fi
for h in '## Proposing changes' '## Development rules' '## Tests' '## Releasing'; do
  assert_grep "CONTRIBUTING has $h" "$h" CONTRIBUTING.md
done
assert_grep "README links CONTRIBUTING.md" '(CONTRIBUTING.md)' README.md
for f in .github/ISSUE_TEMPLATE/bug_report.yml .github/ISSUE_TEMPLATE/idea.yml; do
  for k in 'name:' 'description:' 'body:'; do assert_grep "$f has $k" "$k" "$f"; done
done
B=.github/ISSUE_TEMPLATE/bug_report.yml
if [ -f "$B" ] && "$PERL" -0ne 'exit(/body:\s*\n\s*-\s*type:\s*markdown/ ? 0 : 1)' "$B"; then ok "bug form starts with an intro"
else bad "bug form starts with an intro"; fi
for id in steps what-happened expected dvalin-version claude-code-version os permission-mode; do
  if [ -f "$B" ] && ID="$id" "$PERL" -0ne 'for my $blk (split /^  - type:/m) { if ($blk =~ /^\s+id:\s*\Q$ENV{ID}\E\s*$/m) { exit($blk =~ /required:\s*true/ ? 0 : 1) } } exit 1' "$B"; then
    ok "bug form field $id is marked required"
  else bad "bug form field $id is marked required"; fi
done
assert_grep "blank issues are off" 'blank_issues_enabled: false' .github/ISSUE_TEMPLATE/config.yml
assert_file "PR template exists" .github/pull_request_template.md
n_guard="$(grep -c "github.actor == github.repository_owner && github.triggering_actor == github.repository_owner" .github/workflows/release.yml)"
assert_eq "both release jobs run only when the owner started or re-ran them" "2" "$n_guard"

# --- final-review fixes: README says what a tester will really see
assert_grep "README: path A expects a Fusion warning" 'a Fusion warning is expected without Fusion' README.md
if grep -n 'fail silently' README.md; then bad "README does not claim sandbox writes fail silently"; else ok "README does not claim sandbox writes fail silently"; fi
assert_grep "README quotes the sandbox error" 'blocked by the Claude Code sandbox?' README.md
# public repository: the short install form, no private-repo steps
assert_grep "README installs with the short marketplace form" '/plugin marketplace add underscorekadji/dvalin' README.md
if grep -niE 'invite|collaborator|gh auth setup-git|repository is private' README.md CONTRIBUTING.md .github/ISSUE_TEMPLATE/*.yml; then bad "no private-repo wording left"; else ok "no private-repo wording left"; fi
# accuracy fixes from the final review
if grep -n 'CRLF checkout' CONTRIBUTING.md; then bad "CONTRIBUTING does not claim a CRLF checkout"; else ok "CONTRIBUTING does not claim a CRLF checkout"; fi
assert_grep "CONTRIBUTING: check-location.sh refuses quoted paths" '`check-location.sh` refuses such a path' CONTRIBUTING.md
assert_grep "README example names a sliding-fit clearance" 'sliding-fit clearance' README.md
assert_grep "README example credits the FDM defaults" 'from the FDM defaults.' README.md


# release tags are plain vX.Y.Z, like other single-plugin repositories
assert_grep "release tags the commit v<version>" 'tag="v$new"' .github/workflows/release.yml
if git grep -n "dvalin--v" -- . ':!tests/test-repo.sh'; then bad "no dvalin--v tag format left"; else ok "no dvalin--v tag format left"; fi

# --- Actions: readable names, no stray runs
CI=.github/workflows/test.yml; REL=.github/workflows/release.yml
if grep -qx "name: CI" "$CI"; then ok "CI workflow is named CI"; else bad "CI workflow is named CI"; fi
if grep -qx "name: Release" "$REL"; then ok "release workflow is named Release"; else bad "release workflow is named Release"; fi
if grep -q "^run-name: \"Release: \${{ inputs.bump }}" "$REL"; then ok "a release run is titled with its bump"; else bad "a release run is titled with its bump"; fi
if "$PERL" -0ne 'exit(/\n  push:\n    branches: \[main\]\n/ ? 0 : 1)' "$CI"; then ok "CI runs on pushes to main only (not on tags)"; else bad "CI runs on pushes to main only (not on tags)"; fi
for f in "$CI" "$REL"; do
  if "$PERL" -0ne 'my ($j) = /\njobs:\n(.*)\z/s; my @ids = $j =~ /^  ([A-Za-z_-]+):\n/mg; my @bad = grep { $j !~ /^  \Q$_\E:\n(?:    .*\n)*?    name: \S/m } @ids; exit(@ids && !@bad ? 0 : 1)' "$f"; then ok "$f: every job has a display name"; else bad "$f: every job has a display name"; fi
  if grep -n 'actions/checkout@v[0-6]\b' "$f"; then bad "$f uses actions/checkout@v7"; else ok "$f uses actions/checkout@v7"; fi
done
assert_eq "both CI jobs have a time limit" "2" "$(grep -c 'timeout-minutes:' "$CI")"
assert_eq "the release job has a time limit" "1" "$(grep -c 'timeout-minutes:' "$REL")"
assert_grep "CI writes the test result to the run summary" 'GITHUB_STEP_SUMMARY' "$CI"

# the print-result skill is called record (LOG.md keeps its name)
if git grep -n -E "dvalin:log|skills/log/|'log: <slug>" -- . ':!tests'; then bad "no dvalin:log left"; else ok "no dvalin:log left"; fi
if grep -q ">5 RECORD<" assets/dvalin-lifecycle.svg; then ok "lifecycle step 5 is RECORD"; else bad "lifecycle step 5 is RECORD"; fi

# .gitignore covers local state and stray model files, and ignores nothing tracked
for p in .DS_Store Thumbs.db .vscode/ .idea/ .claude/settings.local.json .claude/worktrees/ .claude/.cc-writes/ .superpowers/ .remember/ .env "*.stl" "*.3mf" "*.f3d" "*.step" "*.gcode"; do
  if grep -qxF -- "$p" .gitignore; then ok ".gitignore has $p"; else bad ".gitignore has $p"; fi
done
if [ -n "$(git ls-files -ci --exclude-standard)" ]; then bad "no tracked file is ignored: $(git ls-files -ci --exclude-standard | tr "\n" " ")"; else ok "no tracked file is ignored"; fi

# README badges: CI points at a real workflow, license matches LICENSE
badge_wf=$(sed -n "s|.*actions\/workflows\/\([^/]*\.yml\)\/badge\.svg.*|\1|p" README.md | head -1)
if [ -n "$badge_wf" ] && [ -f ".github/workflows/$badge_wf" ]; then ok "CI badge points at .github/workflows/$badge_wf"; else bad "CI badge points at an existing workflow (got '$badge_wf')"; fi
assert_grep "README has a release badge" "img.shields.io/github/v/release/underscorekadji/dvalin" README.md
assert_grep "README has a Claude Code plugin badge" "img.shields.io/badge/Claude_Code-plugin-" README.md
if grep -q "^MIT License" LICENSE && grep -q "img.shields.io/badge/license-MIT-" README.md; then ok "license badge matches LICENSE"; else bad "license badge matches LICENSE"; fi
if [ "$(sed -n 3p README.md | cut -c1-3)" = "[![" ]; then ok "badges sit right under the title"; else bad "badges sit right under the title"; fi

# tester feedback: background skills one per line; scripts line says what they need
A=assets/dvalin-assembly.svg
for s in workflow fusion-modeling fdm-defaults; do
  if grep -q ">$s</text>" "$A"; then ok "assembly: $s on its own line"; else bad "assembly: $s on its own line"; fi
done
assert_grep "assembly: scripts need only what macOS has" "bash + perl, built into macOS" "$A"
assert_grep "assembly: scripts are readable and tested" "readable · tested in CI" "$A"
if grep -q "no python / node" "$A"; then bad "assembly: old scripts line gone"; else ok "assembly: old scripts line gone"; fi

# tester feedback: structured Requirements and Install, desktop app, project folder in the tree
assert_grep "README: Requirements is a table" "| What | Needed? | What for |" README.md
assert_grep "README: Claude Code desktop app works too" "local session in the desktop app's **Code** tab" README.md
assert_grep "README: everything is typed in the chat" "Everything below is typed into its chat" README.md
assert_grep "README: terminal fallback for /plugin" "claude plugin marketplace add underscorekadji/dvalin && claude plugin install dvalin@dvalin" README.md
assert_grep "README: clone fallback lives in Troubleshooting" "**Adding the marketplace fails.**" README.md
assert_grep "README: tree says desk-clip is a project folder" "# one folder per project" README.md
if grep -q "^On a fresh Mac, install git first" README.md; then bad "README: fresh-Mac step is inside the numbered Install steps"; else ok "README: fresh-Mac step is inside the numbered Install steps"; fi
assert_grep "README mentions print lessons" 'print lessons' README.md
assert_grep "README: ok is enough" 'a plain "ok" is enough' README.md

t_summary
