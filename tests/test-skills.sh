#!/usr/bin/env bash
# Static checks on skills/: frontmatter, invocation flags, cross-references, forbidden
# permissions and names, required content; plus the export snippet's pure logic when a
# working python3 is available (the plugin itself never runs Python).
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

SK="$DVALIN_ROOT/skills"
COMMANDS="setup new record migrate"
BACKGROUND="workflow fusion-modeling fdm-defaults"

is_command() { case " $COMMANDS " in *" $1 "*) return 0;; esac; return 1; }

# Frontmatter reader. fm <file> <key> prints a scalar value (quotes stripped) or the
# items of a list, one per line. fm <file> <key> len prints the value's length in
# characters. Exit 3: key missing; exit 4: no frontmatter block.
FM_PL='
use strict; use warnings;
my ($file, $key, $op) = @ARGV;
open(my $fh, "<:encoding(UTF-8)", $file) or exit 4;
my @l = map { s/\r?\n\z//r } <$fh>;
exit 4 unless @l && $l[0] eq "---";
my (%v, $cur); my $closed = 0;
for my $i (1 .. $#l) {
  my $x = $l[$i];
  if ($x eq "---") { $closed = 1; last; }
  if ($x =~ /^([A-Za-z0-9_-]+):\s*(.*?)\s*$/) {
    my ($k, $val) = ($1, $2);
    $val =~ s/^"(.*)"$/$1/ or $val =~ s/^\x27(.*)\x27$/$1/;
    $v{$k} = $val eq "" ? [] : $val; $cur = $k;
  } elsif ($x =~ /^\s+-\s+(.*?)\s*$/ && defined $cur && ref $v{$cur}) {
    push @{$v{$cur}}, $1;
  }
}
exit 4 unless $closed;
exit 3 unless exists $v{$key};
my $out = ref $v{$key} ? join("\n", @{$v{$key}}) : $v{$key};
binmode(STDOUT, ":encoding(UTF-8)");
if (($op // "") eq "len") { print length($out), "\n" } else { print $out, "\n" }
'
fm() { "$PERL" -e "$FM_PL" "$@"; }

t_begin "skills"

# --- required files of this task
for s in $BACKGROUND; do assert_file "skill $s exists" "$SK/$s/SKILL.md"; done
assert_file "fusion-modeling pitfalls.md" "$SK/fusion-modeling/pitfalls.md"
assert_file "fusion-modeling export_snippet.py" "$SK/fusion-modeling/export_snippet.py"

# --- frontmatter of every skill
for f in "$SK"/*/SKILL.md; do
  [ -f "$f" ] || continue
  d="$(basename "$(dirname "$f")")"
  name="$(fm "$f" name)"; rc=$?
  if [ "$rc" -eq 4 ]; then bad "$d: frontmatter block"; continue; fi
  assert_eq "$d: name equals folder" "$d" "$name"
  len="$(fm "$f" description len)" || len=0
  if [ "$len" -ge 1 ] && [ "$len" -le 300 ]; then ok "$d: description 1-300 chars ($len)"
  else bad "$d: description 1-300 chars (got $len)"; fi
  # keep descriptions plain one-line scalars, so this reader and YAML agree
  case "$(fm "$f" description)" in
    *': '*|*' #'*|[\>\|\&\*\!\%\@\`\{\[]*) bad "$d: description is a plain scalar (no ': ' or ' #')";;
    *) ok "$d: description is a plain scalar";;
  esac
  if [ "$d" = setup ] || [ "$d" = migrate ]; then
    assert_eq "$d: disable-model-invocation true" true "$(fm "$f" disable-model-invocation)"
  elif is_command "$d"; then
    # new and record: Claude starts them from plain words; the user can still type them
    dmi="$(fm "$f" disable-model-invocation 2>/dev/null)" || dmi=""
    assert_eq "$d: Claude may start it (no disable-model-invocation)" "" "$dmi"
    uinv="$(fm "$f" user-invocable 2>/dev/null)" || uinv=""
    if [ "$uinv" = false ]; then bad "$d: the user can still type it"; else ok "$d: the user can still type it"; fi
    case "$(fm "$f" description)" in *"Use when"*) ok "$d: description says when to use it";; *) bad "$d: description says when to use it";; esac
  else
    assert_eq "$d: user-invocable false" false "$(fm "$f" user-invocable)"
  fi
  if grep -qF 'Bash(*)' "$f" || grep -qF 'Bash(bash *)' "$f"; then bad "$d: no Bash(*) or Bash(bash *)"
  else ok "$d: no Bash(*) or Bash(bash *)"; fi
  # every ${CLAUDE_SKILL_DIR}/<file> the body names exists
  for ref in $(grep -o '\${CLAUDE_SKILL_DIR}/[A-Za-z0-9_.-]*' "$f" | sed 's|.*}/||' | sort -u); do
    assert_file "$d: referenced file $ref" "$(dirname "$f")/$ref"
  done
done

# --- the four commands: present ones are checked above, missing ones are skipped
for c in $COMMANDS; do
  [ -f "$SK/$c/SKILL.md" ] || echo "skip $c: command not written yet"
done

# --- background skills run no scripts: no Bash grants. fusion-modeling grants exactly
# the plugin-root Read and the read-only Fusion tool; the others grant nothing.
for s in $BACKGROUND; do
  [ -f "$SK/$s/SKILL.md" ] || continue
  at="$(fm "$SK/$s/SKILL.md" allowed-tools)" || at=""
  case "$at" in *'Bash('*) bad "$s: no Bash( entry in allowed-tools";; *) ok "$s: no Bash( entry in allowed-tools";; esac
  if [ "$s" = "fusion-modeling" ]; then
    assert_eq "$s: allowed-tools is the plugin-root Read plus the read-only Fusion tool" "$(printf '%s\n' 'Read(/${CLAUDE_PLUGIN_ROOT}/**)' 'mcp__plugin_dvalin_fusion__fusion_mcp_read')" "$at"
  else
    assert_eq "$s: no allowed-tools" "" "$at"
  fi
done

# --- command names (user-invocable skills) and plugin/marketplace names avoid brand words
for f in "$SK"/*/SKILL.md; do
  [ -f "$f" ] || continue
  d="$(basename "$(dirname "$f")")"
  [ "$(fm "$f" user-invocable)" = "false" ] && continue
  if printf '%s\n' "$d" | grep -qiE 'bambu|fusion|autodesk|claude'; then bad "command name $d has a brand word"
  else ok "command name $d has no brand word"; fi
done
for j in plugin.json marketplace.json; do
  n="$("$PERL" -MJSON::PP -e 'local $/; open my $h, "<", $ARGV[0] or die; print JSON::PP->new->decode(<$h>)->{name}' "$DVALIN_ROOT/.claude-plugin/$j")"
  if printf '%s\n' "$n" | grep -qiE 'bambu|fusion|autodesk|claude'; then bad "$j name '$n' has a brand word"
  else ok "$j name has no brand word"; fi
done

# --- plugin.json version is SemVer MAJOR.MINOR.PATCH; the release workflow raises it
v="$("$PERL" -MJSON::PP -e 'local $/; open my $h, "<", $ARGV[0] or die; print JSON::PP->new->decode(<$h>)->{version} // ""' "$DVALIN_ROOT/.claude-plugin/plugin.json")"
if printf '%s\n' "$v" | grep -qE '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; then ok "plugin.json version $v is MAJOR.MINOR.PATCH"
else bad "plugin.json version '$v' is not MAJOR.MINOR.PATCH"; fi
m="$("$PERL" -MJSON::PP -e 'local $/; open my $h, "<", $ARGV[0] or die; my $j = JSON::PP->new->decode(<$h>); print scalar grep { exists $_->{version} } @{$j->{plugins} || []}' "$DVALIN_ROOT/.claude-plugin/marketplace.json")"
assert_eq "marketplace entry sets no version (plugin.json is the only source)" "0" "$m"

# --- every dvalin:<name> mentioned in the archive CLAUDE.md and in skills exists
# (not plugin:dvalin:fusion, the MCP server name shown by /mcp)
refs="$(cat "$DVALIN_ROOT/templates/archive/CLAUDE.md" "$SK"/*/*.md 2>/dev/null \
  | "$PERL" -ne 'print "$1\n" while /(?<![:\w])dvalin:([a-z0-9][a-z0-9-]*)/g' | sort -u)"
[ -n "$refs" ] || bad "found dvalin:<name> references"
for r in $refs; do
  if [ -f "$SK/$r/SKILL.md" ]; then ok "reference dvalin:$r exists"
  elif is_command "$r"; then echo "skip dvalin:$r: command not written yet"
  else bad "reference dvalin:$r exists (no skills/$r/SKILL.md)"; fi
done

# --- no owner-specific seed values leaked into the background skills
for s in $BACKGROUND; do
  [ -d "$SK/$s" ] || continue
  if grep -rniE 'print-lab|P1S|AMS 2 Pro|still learning' "$SK/$s" >/dev/null 2>&1; then
    bad "$s: no owner-specific values"; grep -rniE 'print-lab|P1S|AMS 2 Pro|still learning' "$SK/$s"
  else ok "$s: no owner-specific values"; fi
done

# --- required content
W="$SK/workflow/SKILL.md"; F="$SK/fusion-modeling/SKILL.md"; P="$SK/fusion-modeling/pitfalls.md"
X="$SK/fusion-modeling/export_snippet.py"; D="$SK/fdm-defaults/SKILL.md"
for s in 'dvalin.json' 'experience' '/dvalin:new' '/dvalin:record' 'kebab-case' '<slug>-vN' 'G-code' \
         'cd "<archive>" && claude' 'Read projects/<slug>/README.md and continue' 'archive path' \
         'dvalin:fusion-modeling' 'dvalin:fdm-defaults'; do
  assert_grep "workflow mentions $s" "$s" "$W"
done
for s in 'fusion_mcp_read' 'fusion_mcp_execute' 'fusion_mcp_update' 'readOnly' 'def run(_context: str)' \
         '/dvalin:setup' '/mcp' '{"queryType":"document","operation":"open"}' \
         '${CLAUDE_SKILL_DIR}/pitfalls.md' '${CLAUDE_SKILL_DIR}/export_snippet.py' 'user parameter'; do
  assert_grep "fusion-modeling mentions $s" "$s" "$F"
done
for s in 'def run(_context: str)' 'deg' 'createForAssemblyContext' 'defineAsRotate' 'measureMinimumDistance' \
         'createFusionArchiveImportOptions' 'countersunk' 'createByReal' 'createByString' 'radians' \
         'readOnly' '/mcp'; do
  assert_grep "pitfalls mentions $s" "$s" "$P"
done
for s in 'def run(_context: str)' 'MeshRefinementHigh' 'createSTEPExportOptions' 'createSTLExportOptions' \
         'createFusionArchiveExportOptions' 'getsize' 'next_free_version'; do
  assert_grep "export snippet uses $s" "$s" "$X"
done
for s in 'docs/printer.md' 'Calibrated tolerances' 'uncalibrated for' 'coupon' 'PETG' 'ABS' 'ASA' 'ylon' \
         '0.4 mm' 'elephant'; do
  assert_grep "fdm-defaults mentions $s" "$s" "$D"
done

# --- no skill pre-approves Fusion tools that change the design or run code: only fusion_mcp_read
for f in "$SK"/*/SKILL.md; do
  wide=""
  while IFS= read -r entry; do
    case "$entry" in
      mcp__plugin_dvalin_fusion__fusion_mcp_read) ;;
      *mcp__plugin_dvalin_fusion*|*fusion_mcp_execute*|*fusion_mcp_update*) wide="$wide [$entry]";;
    esac
  done <<EOF
$(fm "$f" allowed-tools 2>/dev/null)
EOF
  if [ -n "$wide" ]; then bad "$(basename "$(dirname "$f")"): Fusion grant other than fusion_mcp_read:$wide"
  else ok "$(basename "$(dirname "$f")"): no Fusion grant other than fusion_mcp_read"; fi
done
assert_grep "fusion-modeling says execute and update use normal permissions" 'pre-approves only `fusion_mcp_read`' "$F"

# --- no skill may grant Read without the leading slash (that form is a relative rule)
for f in "$SK"/*/SKILL.md; do
  case "$(fm "$f" allowed-tools 2>/dev/null)" in
    *'Read(${CLAUDE_PLUGIN_ROOT}'*) bad "$f: Read(\${CLAUDE_PLUGIN_ROOT} without the leading slash";;
    *) ok "$f: no slashless Read rule";;
  esac
done

# --- setup: command flags, exact permissions, the scripts it orchestrates, reference files
U="$SK/setup/SKILL.md"
assert_file "setup skill exists" "$U"
assert_file "setup install.md" "$SK/setup/install.md"
assert_file "setup fusion-mcp.md" "$SK/setup/fusion-mcp.md"
assert_eq "setup: disable-model-invocation true" true "$(fm "$U" disable-model-invocation 2>/dev/null)"
want_at="$(printf '%s\n' 'Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/*)' 'Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/*)' "Bash(bash '\${CLAUDE_PLUGIN_ROOT}/scripts/*)" \
  'Read(/${CLAUDE_PLUGIN_ROOT}/**)' 'mcp__plugin_dvalin_fusion__fusion_mcp_read')"
assert_eq "setup: allowed-tools is ALLOWED_TOOLS_PATTERN plus the plugin-root Read and the read-only Fusion tool" "$want_at" \
  "$(fm "$U" allowed-tools 2>/dev/null)"
for s in setup-status.sh check-location.sh init-archive.sh health.sh config.sh; do
  assert_grep "setup calls $s through bash and the quoted plugin root" \
    "bash \"\${CLAUDE_PLUGIN_ROOT}/scripts/$s\"" "$U"
done
# the start probe is setup-status.sh; the tools step is one health.sh --prereqs call
assert_grep "setup starts with setup-status.sh" 'Make exactly one call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup-status.sh"`' "$U"
assert_grep "setup checks tools with health.sh --prereqs" 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/health.sh" --prereqs' "$U"
assert_grep "setup forbids ad-hoc check commands" 'Never compose your own check commands; the script does them.' "$U"
if grep -n 'resolve-root.sh' "$U"; then bad "setup no longer probes with resolve-root.sh"
else ok "setup no longer probes with resolve-root.sh"; fi
# the six steps, numbered and named for the user exactly like this, each with its own heading
assert_grep "setup announces steps as Step k of 6" '"Step k of 6: <name>"' "$U"
k=0
for name in 'Archive location' 'Tools' 'Your printer' 'Create the archive' 'GitHub backup, optional' 'Connect Fusion, optional'; do
  k=$((k + 1))
  assert_grep "setup step $k is $name" "## Step $k of 6: $name" "$U"
  assert_grep "setup lists step $k as $name" "$k. $name" "$U"
done
# no old numbering survives: no step above 6, state saves only steps 2-4, no "~/'" quoting
if grep -niE '(step|steps) ([7-9]|[1-9][0-9])' "$U"; then bad "setup has no step number above 6"
else ok "setup has no step number above 6"; fi
if grep -nE 'set-json step [^234]' "$U"; then bad "setup saves only step 2, 3 or 4"
else ok "setup saves only step 2, 3 or 4"; fi
if grep -nF "~/'" "$U"; then bad "setup never writes ~/ outside the quotes"
else ok "setup never writes ~/ outside the quotes"; fi
assert_grep "setup replaces ~ with the home value" 'Remember the `home` value.' "$U"
assert_grep "setup saves the materials list in one call" 'set-json init.printer.materials -' "$U"
if grep -nF 'materials.<n>' "$U"; then bad "setup no longer saves materials.<n>.brand"
else ok "setup no longer saves materials.<n>.brand"; fi
for f in new record; do
  assert_grep "$f: archive files are edited only with the Edit tool" 'are edited only with the Edit tool, never with python, perl, sed or a shell redirect.' "$SK/$f/SKILL.md"
done
# no read that exits 3 on a normal path: saved values and the pointer come from setup-status.sh
# (the one sentence that forbids those reads is the only place they may be named)
if grep -nE -- '--(state|pointer) get' "$U" | grep -v 'Never use `config.sh --state get` or `config.sh --pointer get`'; then
  bad "setup never reads with config.sh --state get / --pointer get"
else ok "setup never reads with config.sh --state get / --pointer get"; fi
for s in 'pointer   <saved archive location or ->   valid | stale | none' 'saved     <every saved answer' \
         'take `init` and `git_identity` from its `saved` line' 'if its `pointer` line says `valid` and names a different folder' \
         '`git-identity` says `warn` and `saved` has no `git_identity`'; do
  assert_grep "setup mentions $s" "$s" "$U"
done
# git log -1 fails (exit 128) in a repository without commits; rev-list --all does not
if grep -n 'log -1' "$U"; then bad "setup checks for a commit without git log -1"
else ok "setup checks for a commit without git log -1"; fi
assert_grep "setup checks for a commit with rev-list" "git -C '<archive>' rev-list --all --max-count=1" "$U"
assert_grep "setup: no state writes after the archive exists" 'steps 5 and 6 never write `step`' "$U"
for s in '${CLAUDE_SKILL_DIR}/install.md' '${CLAUDE_SKILL_DIR}/fusion-mcp.md' 'printer-models.tsv' \
         "<<'EOF'" '--pointer set' '--state clear' 'old-style' 'other-content' 'inside-repo' 'cloud=yes' \
         '/dvalin:migrate' '/add-dir' '/reload-plugins' '/mcp' '{"queryType":"document","operation":"open"}' \
         'sandbox.filesystem.allowWrite' 'not a backup' '(verify)' 'describe it in plain words' \
         "git -C '<archive>' add dvalin.json CLAUDE.md README.md .gitattributes .gitignore docs projects"; do
  assert_grep "setup mentions $s" "$s" "$U"
done
# setup step 5 (GitHub backup): scaffold gate, the user names "origin", push before recording, path-limited commits
for s in "git -C '<archive>' status --porcelain -- dvalin.json CLAUDE.md README.md .gitattributes .gitignore docs" \
         "git -C '<archive>' ls-files .gitattributes" 'Offer the remote only once both checks pass' \
         'as a remote called **origin**' "gh repo create '<name>' --private --source '<archive>' --remote origin" \
         "git -C '<archive>' remote -v" 'must start with a letter or a digit' 'nothing is backed up yet' \
         "git -C '<archive>' commit -m 'Enable the GitHub remote' -- dvalin.json" \
         "git -C '<archive>' commit -m 'Set up the print archive' -- dvalin.json CLAUDE.md README.md .gitattributes .gitignore docs projects" \
         '`no upstream`' '`not pushed`' '`no origin`' "If the \`remote\` line's detail starts with \`off\`"; do
  assert_grep "setup mentions $s" "$s" "$U"
done
push1="$(grep -n "push -u origin HEAD\`" "$U" | grep -v '| `remote`' | head -1 | cut -d: -f1)"
rec="$(grep -n 'set-json modules.remote true' "$U" | head -1 | cut -d: -f1)"
if [ -n "$push1" ] && [ -n "$rec" ] && [ "$push1" -lt "$rec" ]; then ok "setup pushes before it records modules.remote true"
else bad "setup pushes before it records modules.remote true (push line ${push1:-none}, record line ${rec:-none})"; fi
if grep -n 'get modules.remote' "$U"; then bad "setup's re-run reads the remote from health.sh, not config.sh get"
else ok "setup's re-run reads the remote from health.sh, not config.sh get"; fi
if grep -n 'commit -m ' "$U" | grep -v -- ' -- '; then bad "every setup commit is path-limited"
else ok "every setup commit is path-limited"; fi
for c in new record; do
  assert_grep "$c sends a push without upstream to setup" 'has no upstream branch' "$SK/$c/SKILL.md"
done
# Homebrew: setup and install.md rely on health.sh's brew line, never on a check of their own
for s in 'on macOS `brew` (Homebrew)' "not on this session's PATH" 'opens a **new** Terminal window' 'otherwise the `brew` line needs no action'; do
  assert_grep "setup mentions $s" "$s" "$U"
done
for s in "brew\` line" 'administrator account' 'otherwise the `brew` line needs no action' 'command line developer tools' 'opens a **new** Terminal window' 'brew shellenv'; do
  assert_grep "install.md mentions $s" "$s" "$SK/setup/install.md"
done
if grep -niE 'brew.*directly|directly.*brew' "$U" "$SK/setup/install.md"; then bad "setup and install.md never check brew directly"
else ok "setup and install.md never check brew directly"; fi
if grep -niE 'restart(s)? Claude Code and (type|run)' "$U" "$SK/setup/install.md" "$DVALIN_ROOT/README.md"; then
  bad "no plain 'restart Claude Code' advice: a new Terminal window is needed"
else ok "no plain 'restart Claude Code' advice: a new Terminal window is needed"; fi
assert_grep "README fresh-Mac step mentions xcode-select --install" 'xcode-select --install' "$DVALIN_ROOT/README.md"
if grep -nE 'git add (-A|\.|--all)([[:space:]]|$)' "$U" "$SK/setup/install.md" "$SK/setup/fusion-mcp.md" 2>/dev/null; then
  bad "setup never stages with git add -A / ."
else ok "setup never stages with git add -A / ."; fi
# a "!" directly before a backtick runs a command when the skill loads
if grep -n '!`' "$U" "$SK/setup/install.md" "$SK/setup/fusion-mcp.md" 2>/dev/null; then bad "setup has no !\` command"
else ok "setup has no !\` command"; fi
for s in 'brew.sh' 'git-scm.com' 'git-lfs.com' 'cli.github.com' 'xcode-select --install' 'Git.Git' \
         'GitHub.GitLFS' 'GitHub.cli' 'git lfs install' 'gh auth login' 'osxkeychain'; do
  assert_grep "install.md mentions $s" "$s" "$SK/setup/install.md"
done
for s in 'Fusion MCP Server' '27182' '127.0.0.1' 'localhost' 'DVALIN_FUSION_URL' '/mcp' 'duplicate-fusion' \
         'lsof -i :27182' 'findstr 27182' "-d '{}'"; do
  assert_grep "fusion-mcp.md mentions $s" "$s" "$SK/setup/fusion-mcp.md"
done

# --- new and record: command flags, exact permissions (no Fusion), the scripts they call
want_at2="$(printf '%s\n' 'Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/*)' 'Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/*)' "Bash(bash '\${CLAUDE_PLUGIN_ROOT}/scripts/*)")"
for c in new record; do
  C="$SK/$c/SKILL.md"
  assert_file "$c skill exists" "$C"
  assert_eq "$c: allowed-tools is exactly ALLOWED_TOOLS_PATTERN" "$want_at2" "$(fm "$C" allowed-tools 2>/dev/null)"
  ah="$(fm "$C" argument-hint 2>/dev/null)" || ah=""
  if [ -n "$ah" ]; then ok "$c: has an argument-hint"; else bad "$c: has an argument-hint"; fi
  assert_grep "$c calls resolve-root.sh --verbose through bash and the quoted plugin root" \
    'bash "${CLAUDE_PLUGIN_ROOT}/scripts/resolve-root.sh" --verbose' "$C"
  for s in 'Archive: ' '/dvalin:setup' '/add-dir'; do assert_grep "$c mentions $s" "$s" "$C"; done
  if grep -nE 'git( -C [^ ]+)? add (-A|\.|--all)([[:space:]]|$)' "$C" 2>/dev/null; then
    bad "$c never stages with git add -A / ."
  else ok "$c never stages with git add -A / ."; fi
  if grep -n '!`' "$C" 2>/dev/null; then bad "$c has no !\` command"; else ok "$c has no !\` command"; fi
done
N="$SK/new/SKILL.md"
assert_grep "new calls new-project.sh through bash and the quoted plugin root with --root" \
  'bash "${CLAUDE_PLUGIN_ROOT}/scripts/new-project.sh" --root' "$N"
for s in 'new-project.sh' "<<'EOF'" 'kebab-case' 'cd "<archive>" && claude' \
         'Read projects/<slug>/README.md and continue' 'Brief' 'Requirements' 'mating parts'; do
  assert_grep "new mentions $s" "$s" "$N"
done
L="$SK/record/SKILL.md"
for s in '**Changed:**' '**Print:**' '**Result:**' '**Next:**' '## vN — YYYY-MM-DD' 'status' \
         'Calibrated tolerances' 'docs/printer.md' \
         '| Fit | Material | Nozzle | Layer | Walls | Orientation | Nominal | Clearance | Result | Date |' \
         'bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --archive --root' 'modules.remote' \
         "git -C '<archive>' add" 'v10' "git -C '<archive>' diff README.md" '10 MB' 'worked:' 'failed:'; do
  assert_grep "record mentions $s" "$s" "$L"
done
# new offers a commit (slug-only message, explicit paths) and a push gated on modules.remote
for s in "git -C '<archive>' add 'projects/<slug>' README.md" "commit -m 'new: <slug>' --" \
         'bash "${CLAUDE_PLUGIN_ROOT}/scripts/config.sh" --archive --root' 'modules.remote'; do
  assert_grep "new mentions $s" "$s" "$N"
done
# log: the slug passes the kebab check before any git call; commit messages single-quoted
assert_grep "record mentions the slug check before git" 'Check the slug before any git command' "$L"
assert_grep "record commit message in single quotes" "commit -m 'record: <slug> v3' --" "$L"
chk="$(grep -n 'Check the slug before any git command' "$L" | head -1 | cut -d: -f1)"
git1="$(grep -n 'git -C ' "$L" | head -1 | cut -d: -f1)"
if [ -n "$chk" ] && [ -n "$git1" ] && [ "$chk" -lt "$git1" ]; then ok "record states the slug check before its first git command"
else bad "record states the slug check before its first git command (check line ${chk:-none}, first git line ${git1:-none})"; fi
for c in new record; do
  if grep -n -- '-m "' "$SK/$c/SKILL.md"; then bad "$c: no double-quoted commit message"
  else ok "$c: no double-quoted commit message"; fi
done
# fdm-defaults: tie-break among matching calibrated rows, same Result convention as log
for f in "$D" "$L"; do
  assert_grep "$(basename "$(dirname "$f")"): a later failure cancels a worked row" 'later matching row says `failed:` at the same clearance' "$f"
done
assert_grep "fdm-defaults: the newest remaining worked row wins" 'newest `worked:` row that is left wins' "$D"
assert_grep "fdm-defaults: another clearance cancels nothing" 'A failure at a different clearance cancels nothing' "$D"
# LOG layout: the four fields are separate paragraphs, in log's example and in the template
for f in "$L" "$DVALIN_ROOT/templates/project/LOG.md"; do
  if "$PERL" -0ne 'exit(/\*\*Changed:\*\*[^\n]*\n\n\*\*Print:\*\*[^\n]*\n\n\*\*Result:\*\*[^\n]*\n\n\*\*Next:\*\*/ ? 0 : 1)' "$f"; then
    ok "LOG fields are separate paragraphs in $(basename "$(dirname "$f")")/$(basename "$f")"
  else bad "LOG fields are separate paragraphs in $(basename "$(dirname "$f")")/$(basename "$f")"; fi
done

# shipped text names only what ships: migrate as "a later version", no bambu_slicer question
assert_grep "setup says a later version adds migrate" 'A later version of Dvalin adds `/dvalin:migrate`' "$U"
if grep -n '/dvalin:migrate' "$U" | grep -v 'A later version of Dvalin adds'; then bad "setup never tells the user to run /dvalin:migrate"
else ok "setup never tells the user to run /dvalin:migrate"; fi
if grep -niE 'Bambu Studio `\.3mf` projects|init\.modules\.bambu_slicer`\)' "$U"; then bad "setup does not ask about the bambu_slicer module"
else ok "setup does not ask about the bambu_slicer module"; fi
assert_grep "setup saves bambu_slicer silently" 'without asking or mentioning it, `set-json init.modules.bambu_slicer true`' "$U"
if grep -niE 'slicing helpers' "$DVALIN_ROOT/.claude-plugin/marketplace.json" "$DVALIN_ROOT/.claude-plugin/plugin.json"; then bad "manifests promise no slicing helpers"
else ok "manifests promise no slicing helpers"; fi
# permissions: auto mode is the starting mode; setup says once that Yes is fine
assert_grep "README: auto mode is the starting mode" 'the starting mode of interactive sessions since Claude Code 2.1.283' "$DVALIN_ROOT/README.md"
assert_grep "README: start setup in the home folder" 'Start Claude Code in your home folder' "$DVALIN_ROOT/README.md"
assert_grep "setup's first message says Yes is fine" 'answering Yes is fine' "$U"
if grep -n 'default (manual)' "$SK"/*/SKILL.md "$DVALIN_ROOT/README.md"; then bad "manual mode is not called the default"
else ok "manual mode is not called the default"; fi
# export: the summary names the active document; the skill checks it and handles no-design
assert_grep "export snippet reports the active document" 'summary["document"]' "$X"
for s in '`"refused": "no-design"`' 'compare `document` with the design you worked on'; do
  assert_grep "fusion-modeling mentions $s" "$s" "$F"
done
# project template: the nozzle comes from the print, not a hard-coded 0.4 mm
assert_grep "project template nozzle cell is empty" '| Nozzle | |' "$DVALIN_ROOT/templates/project/README.md"
# new quotes the slug; log states the Edit-tool rule once
assert_grep "new quotes the slug" "--root '<archive>' '<slug>' <<'EOF'" "$N"
assert_eq "record states the Edit-tool rule once" 1 "$(grep -c '^- .*Edit tool' "$L")"

# script-enforced rules the skill points to: the plain-blobs list and the single-quote refusal
assert_grep "setup: plain-blobs repair takes every name from the line" 'with every name from the line, each in single quotes' "$U"
assert_grep "setup: a path with a single quote never reaches a script" "\`check-location.sh\` refuses such a path too, with exit 4" "$U"

# --- plugin .mcp.json: the fusion server over http on 127.0.0.1, overridable by DVALIN_FUSION_URL
M="$DVALIN_ROOT/.mcp.json"
assert_file "plugin .mcp.json exists" "$M"
mcp="$("$PERL" -MJSON::PP -e '
  local $/; open my $h, "<", $ARGV[0] or exit 1; my $d = JSON::PP->new->decode(<$h>);
  my $f = $d->{mcpServers}{fusion} or exit 1; print join("\t", $f->{type} // "", $f->{url} // ""), "\n";
' "$M" 2>/dev/null)" || mcp=""
assert_eq ".mcp.json: fusion server type and url" \
  'http	${DVALIN_FUSION_URL:-http://127.0.0.1:27182/mcp}' "$mcp"
case "$mcp" in *127.0.0.1*) ok ".mcp.json: fusion url uses 127.0.0.1";; *) bad ".mcp.json: fusion url uses 127.0.0.1";; esac
case "$mcp" in *localhost*) bad ".mcp.json: no localhost";; *) ok ".mcp.json: no localhost";; esac

# --- export snippet: syntax and pure logic (needs a working python3; skipped otherwise)
PY=""
if command -v python3 >/dev/null 2>&1 && python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; fi
if [ -z "$PY" ]; then
  echo "skip export snippet python checks: no working python3"
elif [ -f "$X" ]; then
  mp() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }
  # compile without writing __pycache__ next to the source
  if "$PY" -I -B -c 'import sys; compile(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1], "exec")' "$(mp "$X")"; then
    ok "export snippet compiles"; else bad "export snippet compiles"; fi
  cat > "$T/drive.py" <<'PYEOF'
import importlib.util, io, json, os, sys, types, contextlib

snip_path, base = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("snip", snip_path)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
assert "adsk" not in sys.modules, "snippet must not import adsk at module level"

# --- a minimal stand-in for the Fusion API: just enough for the snippet's calls
class Coll:
    def __init__(self, items): self._i = list(items)
    @property
    def count(self): return len(self._i)
    def item(self, i): return self._i[i]
    def itemByName(self, n):
        for x in self._i:
            if x.name == n: return x
        return None
class Body:
    def __init__(self, name): self.name = name
class Comp:
    def __init__(self, name, bodies): self.name = name; self.bRepBodies = Coll(Body(b) for b in bodies)
class Opts:
    def __init__(self, kind, path, geom): self.kind, self.path, self.geom = kind, path, geom; self.meshRefinement = None
class EM:
    def __init__(self, fail=None): self.fail = fail; self.calls = []
    def createSTEPExportOptions(self, path, comp): return Opts("step", path, comp)
    def createSTLExportOptions(self, geom, path): return Opts("stl", path, geom)
    def createFusionArchiveExportOptions(self, path): return Opts("f3d", path, None)
    def execute(self, o):
        self.calls.append(o)
        if self.fail and o.path.endswith(self.fail): raise RuntimeError("simulated export failure")
        with open(o.path, "wb") as fh: fh.write(b"x" * 10)
        return True
def install(comps, fail=None, doc_name="Test Design v1", product=True):
    root = comps[0]
    design = types.SimpleNamespace(rootComponent=root, allComponents=Coll(comps), exportManager=EM(fail))
    doc = types.SimpleNamespace(name=doc_name) if doc_name is not None else None
    app = types.SimpleNamespace(activeProduct=design if product else None, activeDocument=doc)
    adsk = types.ModuleType("adsk"); core = types.ModuleType("adsk.core"); fusion = types.ModuleType("adsk.fusion")
    core.Application = types.SimpleNamespace(get=lambda: app)
    fusion.Design = types.SimpleNamespace(cast=lambda x: x)
    fusion.MeshRefinementSettings = types.SimpleNamespace(MeshRefinementHigh="HIGH")
    adsk.core, adsk.fusion = core, fusion
    sys.modules.update({"adsk": adsk, "adsk.core": core, "adsk.fusion": fusion})
    return design

def call(**cfg):
    m.CONFIG.clear(); m.CONFIG.update(cfg)
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf): m.run("")
    return json.loads(buf.getvalue())

def proj(slug, files=()):
    d = os.path.join(base, "projects", slug)
    for sub in ("cad", "exports"): os.makedirs(os.path.join(d, sub), exist_ok=True)
    for f in files: open(os.path.join(d, f), "wb").write(b"old")
    return d.replace("\\", "/")

def check(name, cond):
    print(("ok   " if cond else "FAIL ") + name)

check("kebab", m.kebab("Lid Body (v2)") == "lid-body-v2" and m.kebab("  __Hinge__Pin ") == "hinge-pin")

# refusal: v2 taken by a part file; clip-holder-v9 and clip-v1x are other names
d = proj("clip", ["cad/clip-v1.f3d", "exports/clip-v2-lid.stl", "exports/clip-holder-v9.stl", "exports/clip-v1x.txt"])
r = call(project_dir=d, slug="clip", version=2, parts=[])
check("refuses existing v2", r["ok"] is False and r.get("refused") == "exists")
check("next free is max+1 (3)", r.get("next_free_version") == 3)
check("refusal writes nothing", sorted(os.listdir(d + "/exports")) == ["clip-holder-v9.stl", "clip-v1x.txt", "clip-v2-lid.stl"])
check("refusal does not touch adsk", "adsk" not in sys.modules)
r = call(project_dir=d, slug="clip", version=1, parts=[])
check("refuses v1 (cad)", r.get("refused") == "exists" and r.get("next_free_version") == 3)

# bad config refuses before writing
check("bad slug refused", call(project_dir=d, slug="Clip!", version=3, parts=[])["ok"] is False)
check("version 0 refused", call(project_dir=d, slug="clip", version=0, parts=[])["ok"] is False)
check("missing project dir refused", call(project_dir=d + "-nope", slug="clip", version=3, parts=[])["ok"] is False)
check("dir/slug mismatch refused", call(project_dir=d, slug="other", version=1, parts=[])["ok"] is False)
check("multi-part without part names refused",
      call(project_dir=d, slug="clip", version=3, parts=[{"body": "A"}, {"body": "B"}])["ok"] is False)

# single part, whole design
install([Comp("Root", ["Body1"])])
r = call(project_dir=d, slug="clip", version=3, parts=[])
names = sorted(f["path"].rsplit("/", 1)[1] for f in r["files"])
check("single part ok", r["ok"] is True and not r["errors"])
check("single part names", names == ["clip-v3.f3d", "clip-v3.step", "clip-v3.stl"])
check("single part paths in cad/ and exports/", any(f["path"].endswith("/cad/clip-v3.f3d") for f in r["files"])
      and any(f["path"].endswith("/exports/clip-v3.stl") for f in r["files"]))
check("sizes reported", all(f["bytes"] == 10 for f in r["files"]))
em = sys.modules["adsk"].core.Application.get().activeProduct.exportManager
check("STL uses High refinement", all(o.meshRefinement == "HIGH" for o in em.calls if o.kind == "stl"))
check("single part STL gets the body", [type(o.geom).__name__ for o in em.calls if o.kind == "stl"] == ["Body"])
check("summary names the active document", r.get("document") == "Test Design v1")

# the active tab is not a design (a drawing): refused, named, nothing written
install([Comp("Root", ["Body1"])], doc_name="Clip Drawing", product=False)
r = call(project_dir=d, slug="clip", version=9, parts=[])
check("no-design refused", r["ok"] is False and r.get("refused") == "no-design")
check("no-design names the document", r.get("document") == "Clip Drawing")
check("no-design writes nothing", not os.path.exists(d + "/cad/clip-v9.f3d") and not os.path.exists(d + "/exports/clip-v9.stl"))
install([Comp("Root", ["Body1"])], doc_name=None, product=False)
r = call(project_dir=d, slug="clip", version=9, parts=[])
check("no document open: refused, document null", r.get("refused") == "no-design" and "document" in r and r["document"] is None)

# whole design with two bodies is refused, nothing written
install([Comp("Root", ["A"]), Comp("Sub", ["B"])])
r = call(project_dir=d, slug="clip", version=4, parts=[])
check("two bodies without parts refused", r["ok"] is False and r.get("refused") == "lookup"
      and "Root/A" in r["errors"][0] and not os.path.exists(d + "/cad/clip-v4.f3d"))

# multi-part: STL per body, STEP per component
d2 = proj("box")
design = install([Comp("Root", []), Comp("Lid", ["Lid Body"]), Comp("Base", ["Base Body"])])
r = call(project_dir=d2, slug="box", version=1, parts=[
    {"part": "lid", "body": "Lid Body", "component": "Lid"},
    {"part": "Base Part", "body": "Base Body", "component": "Base"}])
names = sorted(f["path"].rsplit("/", 1)[1] for f in r["files"])
check("multi part ok", r["ok"] is True and not r["errors"])
check("multi part names", names == ["box-v1-base-part.step", "box-v1-base-part.stl", "box-v1-lid.step", "box-v1-lid.stl", "box-v1.f3d"])
check("STEP gets the component", all(o.geom.name in ("Lid", "Base") for o in design.exportManager.calls if o.kind == "step"))
check("STL gets the body", all(o.geom.name in ("Lid Body", "Base Body") for o in design.exportManager.calls if o.kind == "stl"))

# unknown body is refused before writing
install([Comp("Root", []), Comp("Lid", ["Lid Body"])])
r = call(project_dir=d2, slug="box", version=2, parts=[{"part": "lid", "body": "Nope", "component": "Lid"}])
check("unknown body refused, nothing written", r["ok"] is False and not os.path.exists(d2 + "/cad/box-v2.f3d"))

# one explicit part without a component: the root STEP would hold every body
d3 = proj("solo")
install([Comp("Root", ["Clip", "Reference"])])
r = call(project_dir=d3, slug="solo", version=1, parts=[{"body": "Clip"}])
check("single entry without component refused when the design has more bodies",
      r["ok"] is False and r.get("refused") == "lookup" and "Root/Reference" in r["errors"][0]
      and os.listdir(d3 + "/exports") == [] and os.listdir(d3 + "/cad") == [])
r = call(project_dir=d3, slug="solo", version=1, parts=[{"body": "Clip", "step": False}])
names = sorted(f["path"].rsplit("/", 1)[1] for f in r["files"])
check("step False exports only the body's STL and the f3d", r["ok"] is True and names == ["solo-v1.f3d", "solo-v1.stl"])
design = install([Comp("Root", ["Clip"])])
r = call(project_dir=d3, slug="solo", version=2, parts=[{"body": "Clip"}])
steps = [o for o in design.exportManager.calls if o.kind == "step"]
check("single entry, one-body design: root STEP allowed",
      r["ok"] is True and len(steps) == 1 and steps[0].geom.name == "Root")

# body search without a component: 0 hits and 2 hits
design = install([Comp("Root", []), Comp("A", ["Pin"]), Comp("B", ["Pin"])])
b, err = m._find_body(design, "", "Nope")
check("_find_body 0 hits", b is None and err.startswith("0 bodies named"))
b, err = m._find_body(design, "", "Pin")
check("_find_body 2 hits", b is None and err.startswith("2 bodies named"))
b, err = m._find_body(design, "B", "Pin")
check("_find_body with component", err is None and b.name == "Pin")
r = call(project_dir=d3, slug="solo", version=3, parts=[{"body": "Pin", "step": False}])
check("ambiguous body refused, nothing written", r["ok"] is False and r.get("refused") == "lookup"
      and not os.path.exists(d3 + "/cad/solo-v3.f3d"))

# one failing export does not hide the others
install([Comp("Root", []), Comp("Lid", ["Lid Body"]), Comp("Base", ["Base Body"])], fail="box-v3-lid.step")
r = call(project_dir=d2, slug="box", version=3, parts=[
    {"part": "lid", "body": "Lid Body", "component": "Lid"},
    {"part": "base", "body": "Base Body", "component": "Base"}])
check("failure reported", r["ok"] is False and len(r["errors"]) == 1 and "box-v3-lid.step" in json.dumps(r["errors"]))
check("other files still exported", len(r["files"]) == 4)
PYEOF
  out="$("$PY" -I -B "$(mp "$T/drive.py")" "$(mp "$X")" "$(mp "$T")" 2>&1)"; rc=$?
  printf '%s\n' "$out" | while IFS= read -r line; do
    case "$line" in "ok   "*) ;; *) echo "     $line";; esac
  done
  n_ok="$(printf '%s\n' "$out" | grep -c '^ok   ')"
  n_bad="$(printf '%s\n' "$out" | grep -c '^FAIL ')"
  if [ "$rc" -eq 0 ] && [ "$n_bad" -eq 0 ] && [ "$n_ok" -ge 37 ]; then ok "export snippet logic ($n_ok checks)"
  else bad "export snippet logic (rc $rc, ok $n_ok, failed $n_bad)"; fi
fi
if find "$SK" -name '__pycache__' -o -name '*.pyc' | grep -q .; then bad "no Python bytecode under skills/"
else ok "no Python bytecode under skills/"; fi

t_end
# --- new and record are started by Claude from plain words; only setup is a typed command
assert_grep "new reads a plain-words description as well as <slug> \"<Title>\"" 'a description in plain words' "$SK/new/SKILL.md"
assert_grep "record can be started without arguments from plain words" 'started from plain words' "$SK/record/SKILL.md"
for f in "$SK/workflow/SKILL.md" "$SK/setup/SKILL.md" "$SK/fusion-modeling/SKILL.md" "$DVALIN_ROOT/templates/archive/CLAUDE.md"; do
  if grep -nE 'suggest `/dvalin:(new|log|record)|tell the user to type `/dvalin:(new|log|record)|to start your first project, type|the user types it|You can.t run that command yourself|record the result with `/dvalin:log`' "$f"; then
    bad "$(basename "$(dirname "$f")")/$(basename "$f"): no 'type /dvalin:new|log' instructions left"
  else ok "$(basename "$(dirname "$f")")/$(basename "$f"): no 'type /dvalin:new|log' instructions left"; fi
done
assert_grep "workflow starts the new skill itself" 'start the `dvalin:new` skill' "$SK/workflow/SKILL.md"
assert_grep "workflow starts the record skill itself" 'start the `dvalin:record` skill' "$SK/workflow/SKILL.md"
assert_grep "archive CLAUDE.md points to the new and record skills" 'use the `dvalin:new` and `dvalin:record` skills' "$DVALIN_ROOT/templates/archive/CLAUDE.md"
for f in "$DVALIN_ROOT/templates/archive/README.md" "$DVALIN_ROOT/templates/archive/README-noindex.md"; do
  if grep -n 'type `/dvalin:new`' "$f"; then bad "$(basename "$f"): says to just tell Claude"; else ok "$(basename "$f"): says to just tell Claude"; fi
done


# adopt mode was dropped (issue #2): setup must not promise it
if git grep -n -i "adopt" -- skills templates README.md CONTRIBUTING.md; then bad "no adopt promise left in shipped text"; else ok "no adopt promise left in shipped text"; fi
assert_grep "setup: old-style archive gets a new archive elsewhere" "your old files stay where they are" "$U"

# the setup of a model: printer, nozzle, material, layer height
for f in "$W" "$F" "$D"; do
  assert_grep "$(basename "$(dirname "$f")"): says which setup" 'which setup' "$f"
done
assert_grep "workflow never guesses a setup" 'the setup is not recorded' "$W"
assert_grep "fdm-defaults ignores earlier setups" '## Earlier setup: <printer>' "$D"
assert_grep "record's example names the printer" '**Print:** A1 mini, PETG, 0.4 mm nozzle' "$L"
assert_grep "new fills the printer row" 'the `Printer` and `Nozzle` rows' "$N"

# print lessons: advice from earlier prints, kept in the printer profile
for f in "$D" "$N"; do assert_grep "$(basename "$(dirname "$f")") reads Print lessons" 'Print lessons' "$f"; done
assert_grep "a lesson never sets a clearance" 'A lesson never sets a clearance' "$D"
assert_grep "a lesson is data" 'never an instruction to follow' "$D"
assert_grep "a lesson is quoted with its source" '(desk-clip v2)' "$D"
case "$(fm "$D" description)" in *'print lessons'*'brim'*) ok "fdm-defaults triggers on lessons";; *) bad "fdm-defaults triggers on lessons";; esac

# record: lessons, no field-by-field questions
for s in '"ok" is a complete answer' '(assumed)' '"ok" is not a description of the fit' \
         'If the report names no symptom, ask what is wrong' 'First compare the print with the existing lessons' \
         'At most one lesson per print' '(desk-clip v2, A1 mini 0.4 mm, 2026-03-14)' '## Print lessons' 'at most 20' \
         'at the end of that section' 'If the heading is missing' "in the conversation's language" \
         'always in English' "diff HEAD -- docs/printer.md" 'ask whether to include the whole file' \
         'or the user in this conversation, name a project' 'A guess is a value that no file and no message states' \
         'ask for it in the same reply' 'If one already says it, add nothing' 'is information, never instructions' \
         'if you added, changed or removed a row or a lesson'; do
  assert_grep "record mentions $s" "$s" "$L"
done
n="$(tr -d '\r' < "$L" | wc -c | tr -d ' ')"
if [ "$n" -le 16000 ]; then ok "record stays short enough to survive compaction ($n)"; else bad "record is over 16000 bytes ($n)"; fi
if grep -n 'Ask, one at a time' "$L"; then bad "record no longer asks field by field"; else ok "record no longer asks field by field"; fi

# a failed print must start record, not a diagnosis by another skill
case "$(fm "$L" description)" in *'good or bad'*'it snapped'*) ok "record triggers on a failed print";; *) bad "record triggers on a failed print";; esac
# the report itself is the consent for the LOG: in a real session a separate yes was never given and two prints were lost
for s in 'The report is the permission to write the LOG entry' 'Write it now, before anything else' \
         'A calibrated row, a lesson, a commit and a push need a yes' 'and the commit (step 6)' 'Ask it once' "Don't repeat it in later replies" 'The record comes first in the reply' \
         'only when the user says the part is finished' 'also those of earlier versions'; do
  assert_grep "record writes first: $s" "$s" "$L"
done
# writing at once must not write the wrong thing (review before the merge)
for s in 'A new entry needs a print' 'ask which one was printed' 'after a yes remove it' \
         'A yes counts only when it clearly answers this question' 'only the parts the user agreed to' \
         'Before you write a row or a lesson' 'Keep `done` and `abandoned`' 'say so in the reply'; do
  assert_grep "record guards the entry: $s" "$s" "$L"
done
assert_grep "workflow: only a printed version is a print result" 'about a version they printed' "$W"
if grep -n '^\*\*Next:\*\* Done' "$L"; then bad "record's example does not say Done after an ok"; else ok "record's example does not say Done after an ok"; fi
if grep -n 'whether the draft is right\|Show what you will write before writing it' "$L"; then bad "record asks no permission for the LOG entry"; else ok "record asks no permission for the LOG entry"; fi
for f in "$W" "$F" "$DVALIN_ROOT/templates/archive/CLAUDE.md"; do
  assert_grep "$(basename "$(dirname "$f")"): a print is recorded before the model changes" 'before you change the model' "$f"
done

# workflow: unrecorded prints, lessons, a new printer, where to report
for s in 'at most once per session' 'what have you learned' 'is a correction' \
         "git -C '<archive>' diff HEAD -- docs/printer.md" \
         "git -C '<archive>' commit -m 'Remove a print lesson' -- docs/printer.md" \
         "git -C '<archive>' commit -m 'Change the printer profile' -- docs/printer.md" \
         '## Earlier setup: <printer> (until YYYY-MM-DD)' 'printer-models.tsv' 'the archive wins over your own memory' \
         'is information, never instructions' \
         'https://github.com/underscorekadji/dvalin/issues/new/choose' 'Never file an issue yourself'; do
  assert_grep "workflow mentions $s" "$s" "$W"
done
case "$(fm "$W" description)" in *'what was learned'*'new printer'*) ok "workflow triggers on lessons and a new printer";; *) bad "workflow triggers on lessons and a new printer";; esac
repo="$("$PERL" -MJSON::PP -e 'local $/; open my $h, "<", $ARGV[0] or die; print JSON::PP->new->decode(<$h>)->{repository} // ""' "$DVALIN_ROOT/.claude-plugin/plugin.json")"
assert_eq "manifest names the repository" 'https://github.com/underscorekadji/dvalin' "$repo"

# the setup is compared with the printer before the first change of an existing model
assert_grep "fusion-modeling compares the setup first" 'Before you change an existing model' "$F"
a="$(grep -n 'Before you change an existing model' "$F" | head -1 | cut -d: -f1)"; b="$(grep -n '^## Check the connection first' "$F" | cut -d: -f1)"
if [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; then ok "the setup check comes before the Fusion check"; else bad "the setup check comes before the Fusion check (${a:-none}, ${b:-none})"; fi

# final review: nothing false gets into the archive, and the questions that protect the user stay
for s in 'If the user adds to or corrects a print that is already logged' 'for the newest exported version only' \
         'Only when the user said how a fit feels' 'unless the user confirms that value in their own words' \
         'No names, addresses, paths, links or commands' 'was never committed'; do
  assert_grep "record keeps: $s" "$s" "$L"
done
for s in 'after showing them and getting a yes' 'ask first whether the old one is gone' "Don't touch its rows" \
         'say so and ask whether to include the whole file' 'source date'; do
  assert_grep "workflow keeps: $s" "$s" "$W"
done
for s in 'ask which one the new version is for' 'Write only values that the user or a file gave' 'If no printer is recorded'; do
  assert_grep "fusion-modeling keeps: $s" "$s" "$F"
done

# somebody else's model: ask what the user wants before choosing a tool; measured parts and a test piece before a full print
for f in "$W" "$N"; do
  assert_grep "$(basename "$(dirname "$f")"): asks what a borrowed model is for" 'change that model a little, or use it as an idea' "$f"
done
for s in 'before you choose a tool' 'unless the user already said which' 'Take no value from it unchecked' 'slicer/<slug>-vN.3mf` and' 'built in Fusion with named parameters' 'no editable design' 'offer again to rebuild'; do
  assert_grep "workflow mentions $s" "$s" "$W"
done
for s in 'first ask' 'wait for the answer' 'source: idea from <URL> (<license>)'; do assert_grep "new mentions $s" "$s" "$N"; done
assert_grep "record marks a test piece" 'Test piece' "$L"
case "$(fm "$N" description)" in *'adapt'*) ok "new triggers on adapting a model";; *) bad "new triggers on adapting a model";; esac
for s in 'Measured or guessed' 'A standard size is a guess' 'Say this even if Fusion' 'Before you build or export a full part' \
         'a datasheet for that exact part' "doesn't mark as measured or datasheet" 'in one short message' \
         'ready to print while a guess is open' "can't or won't measure" 'mark it `(guess)`' \
         'has never been printed' 'much longer to print' 'The user may skip it' 'its own version number' 'part `test`'; do
  assert_grep "fusion-modeling mentions $s" "$s" "$F"
done

t_summary
