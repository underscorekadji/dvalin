#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "init-archive"
I="$S/init-archive.sh"
# never touch the real git config
GIT_CONFIG_GLOBAL="$T/gitconfig"; export GIT_CONFIG_GLOBAL; : > "$GIT_CONFIG_GLOBAL"
GIT_CONFIG_NOSYSTEM=1; export GIT_CONFIG_NOSYSTEM

doc() { # doc <modules json> <identity json> <printer json>
  printf '{"experience":"beginner","modules":%s,"git_identity":%s,"printer":%s}' "$1" "$2" "$3"
}
MODS='{"index":true,"remote":false,"bambu_slicer":true}'
IDENT='{"name":"Änna Test","email":"anna@example.com"}'
PRN='{"model":"P1S","manual":null,"nozzle":"0.4","nozzle_type":"hardened steel","plate":"Textured PEI","ams":"AMS","materials":[{"brand":"Ä \"q\" | $(x)","type":"PLA","colour":"rot"}]}'

# --- happy path
A="$T/new arch"
out="$(doc "$MODS" "$IDENT" "$PRN" | bash "$I" "$A")"; rc=$?
assert_eq "happy: exit 0" 0 "$rc"
assert_eq "happy: stdout is the mixed path" "$(to_mixed "$(real_dir "$A")")" "$out"
assert_eq "dvalin.json schema" 1 "$(json_get "$A/dvalin.json" schema)"
assert_eq "dvalin.json experience" beginner "$(json_get "$A/dvalin.json" experience)"
assert_eq "dvalin.json modules.index" true "$(json_get "$A/dvalin.json" modules.index)"
assert_eq "dvalin.json created is today" "$(date +%Y-%m-%d)" "$(json_get "$A/dvalin.json" created)"
assert_file ".gitattributes" "$A/.gitattributes"
assert_file ".gitignore" "$A/.gitignore"
assert_no_path "no gitattributes.tmpl" "$A/gitattributes.tmpl"
assert_no_path "no gitignore.tmpl" "$A/gitignore.tmpl"
assert_grep "gitattributes has bracket stl rule" '*.[sS][tT][lL] filter=lfs' "$A/.gitattributes"
assert_grep "gitignore ignores worktrees" '.claude/worktrees/' "$A/.gitignore"
assert_file "CLAUDE.md" "$A/CLAUDE.md"
assert_grep "CLAUDE.md names workflow skill" 'dvalin:workflow' "$A/CLAUDE.md"
assert_grep "CLAUDE.md has Local notes" '## Local notes' "$A/CLAUDE.md"
assert_grep "README has index start marker" '<!-- project-index:start -->' "$A/README.md"
assert_grep "README has index end marker" '<!-- project-index:end -->' "$A/README.md"
assert_grep "printer.md brand verbatim, pipe escaped" 'Ä "q" \| $(x)' "$A/docs/printer.md"
assert_grep "printer.md P1S build volume verify" '256x256x256 (verify)' "$A/docs/printer.md"
ct="$(grep -n '^## Calibrated tolerances' "$A/docs/printer.md" | cut -d: -f1)"; pl="$(grep -n '^## Print lessons' "$A/docs/printer.md" | cut -d: -f1)"
if [ -n "$ct" ] && [ -n "$pl" ] && [ "$pl" -gt "$ct" ]; then ok "printer.md has Print lessons after the tolerances"; else bad "printer.md has Print lessons after the tolerances (${ct:-none}, ${pl:-none})"; fi
assert_grep "printer.md user nozzle untagged" '0.4 mm, hardened steel' "$A/docs/printer.md"
assert_file "projects/.gitkeep" "$A/projects/.gitkeep"
assert_eq "is a git repo" true "$(git -C "$A" rev-parse --is-inside-work-tree)"
assert_eq "precomposeunicode" true "$(git -C "$A" config --local core.precomposeunicode)"
assert_eq "local user.name" "Änna Test" "$(git -C "$A" config --local user.name)"
assert_eq "local user.email" anna@example.com "$(git -C "$A" config --local user.email)"
assert_grep "lfs hook installed" lfs "$A/.git/hooks/pre-push"
assert_eq "no commits yet" 0 "$(git -C "$A" rev-list --all 2>/dev/null | wc -l | tr -d ' ')"
assert_eq "no staging leftovers" 0 "$(ls -A "$T" | grep -c '^\.dvalin-init\.')"
assert_eq "dir mode readable" 0 "$([ -x "$A" ] && [ -r "$A" ] && echo 0 || echo 1)"

# --- index module off
doc '{"index":false}' "$IDENT" "$PRN" | bash "$I" "$T/noidx" >/dev/null
assert_file "noindex README" "$T/noidx/README.md"
if grep -q 'project-index' "$T/noidx/README.md"; then bad "noindex README has no markers"; else ok "noindex README has no markers"; fi
assert_eq "partial modules default remote=false" false "$(json_get "$T/noidx/dvalin.json" modules.remote)"
assert_eq "partial modules default bambu_slicer=true" true "$(json_get "$T/noidx/dvalin.json" modules.bambu_slicer)"

# --- unknown model + manual
PM='{"model":"X9","manual":{"build_volume":"300x300x300","enclosure":"open","nozzles":2,"ams":"AMS HT"},"nozzle":"0.4","nozzle_type":"stainless steel","plate":"Smooth PEI","ams":"none","materials":[]}'
doc "$MODS" null "$PM" | bash "$I" "$T/manual" >/dev/null
assert_grep "manual build volume tagged" '300x300x300 (verify)' "$T/manual/docs/printer.md"
assert_grep "manual enclosure tagged" 'open (verify)' "$T/manual/docs/printer.md"
assert_grep "manual source date" 'manual entry' "$T/manual/docs/printer.md"
assert_grep "manual model name" '## X9' "$T/manual/docs/printer.md"

# --- model match is case-insensitive
PL="${PRN/\"P1S\"/\"p1s\"}"
doc "$MODS" null "$PL" | bash "$I" "$T/lower" >/dev/null
assert_grep "lowercase model matches table" '256x256x256 (verify)' "$T/lower/docs/printer.md"

# --- unknown model without manual
PU='{"model":"X9","manual":null,"nozzle":"0.4","nozzle_type":"s","plate":"p","ams":"none","materials":[]}'
assert_exit "unknown model without manual exits 2" 2 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" null "$PU")" "$I" "$T/unk/deep/er"
assert_no_path "unknown model: target not created" "$T/unk/deep/er"
assert_no_path "unknown model: parents not created" "$T/unk"

# --- invalid JSON / schema
assert_exit "invalid JSON exits 2" 2 bash -c 'printf "%s" "{not json" | bash "$1" "$2"' _ "$I" "$T/bad"
assert_no_path "invalid JSON: target not created" "$T/bad"
BADX="$(doc "$MODS" null "$PRN")"; BADX="${BADX/beginner/expert}"
assert_exit "bad experience exits 2" 2 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$BADX" "$I" "$T/bad2/x"
assert_no_path "bad experience: parents not created" "$T/bad2"
assert_exit "non-boolean module exits 2" 2 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc '{"index":"yes"}' null "$PRN")" "$I" "$T/bad3"
assert_exit "no args exits 2" 2 bash "$I"

# --- existing targets
mkdir "$T/junk"; : > "$T/junk/.DS_Store"
doc "$MODS" null "$PRN" | bash "$I" "$T/junk" >/dev/null
assert_file "target with only .DS_Store accepted" "$T/junk/dvalin.json"
assert_file "dotfiles moved in" "$T/junk/.gitignore"
assert_eq "junk target is a repo" true "$(git -C "$T/junk" rev-parse --is-inside-work-tree)"
assert_eq "no staging leftovers after move-in" 0 "$(ls -A "$T" | grep -c '^\.dvalin-init\.')"

# a .claude folder with only Claude Code's local settings counts as empty; it stays, ignored by git
mkdir -p "$T/lcl/.claude"; printf '{"permissions":{}}\n' > "$T/lcl/.claude/settings.local.json"
assert_exit "target with only .claude/settings.local.json accepted" 0 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" null "$PRN")" "$I" "$T/lcl"
assert_file "local settings target: archive created" "$T/lcl/dvalin.json"
assert_eq "local settings kept" '{"permissions":{}}' "$(cat "$T/lcl/.claude/settings.local.json")"
assert_eq "local settings ignored by git" "" "$(git -C "$T/lcl" status --porcelain -- .claude)"
mkdir -p "$T/cl2/.claude"; : > "$T/cl2/.claude/settings.json"
assert_exit "target with .claude/settings.json exits 4" 4 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" null "$PRN")" "$I" "$T/cl2"
assert_no_path "refused .claude target gets no dvalin.json" "$T/cl2/dvalin.json"

mkdir "$T/full"; echo keep > "$T/full/notes.txt"
assert_exit "non-empty target exits 4" 4 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" null "$PRN")" "$I" "$T/full"
assert_eq "notes.txt untouched" keep "$(cat "$T/full/notes.txt")"
assert_eq "non-empty target gets nothing else" 1 "$(ls -A "$T/full" | wc -l | tr -d ' ')"
assert_eq "no staging leftovers after refusal" 0 "$(ls -A "$T" | grep -c '^\.dvalin-init\.')"

# --- identity null
doc "$MODS" null "$PRN" | bash "$I" "$T/noid" >/dev/null
assert_eq "no local user.name when identity is null" "" "$(git -C "$T/noid" config --local user.name || true)"

# --- hostile values (Review Focus 4): verbatim, never executed
mkdir "$T/cwd"
H='\"; touch x; \" $(touch pwned) `touch pwned2` | '"'"'q'"'"' {{MODEL}}'
HN="$H"                      # for fields where a newline is fine, add one in the middle
HL='a\"; touch x; \"\n$(touch pwned) `touch pwned2` | {{MODEL}}'
HP='"; touch x; " $(touch pwned) `touch pwned2` \| '"'"'q'"'"' {{MODEL}}'
HPL='a"; touch x; " $(touch pwned) `touch pwned2` \| {{MODEL}}'   # newline collapsed to a space
PH="{\"model\":\"P1S\",\"manual\":null,\"nozzle\":\"$HL\",\"nozzle_type\":\"$HL\",\"plate\":\"$HL\",\"ams\":\"$HL\",\"materials\":[{\"brand\":\"$HL\",\"type\":\"$HL\",\"colour\":\"$HL\"}]}"
IH="{\"name\":\"$H\",\"email\":\"a\\\"b\$(touch pwned)@x.com\"}"
( cd "$T/cwd" && doc "$MODS" "$IH" "$PH" | bash "$I" "$T/hostile" >/dev/null ); rc=$?
assert_eq "hostile: exit 0" 0 "$rc"
PM="$T/hostile/docs/printer.md"
assert_grep "hostile: brand (newline collapsed, pipe escaped, {{MODEL}} kept)" "| $HPL | $HPL | $HPL | |" "$PM"
assert_grep "hostile: plate" "| Build plate | $HPL |" "$PM"
assert_grep "hostile: nozzle_type" "mm, $HPL |" "$PM"
assert_grep "hostile: ams" "- Fitted: $HPL" "$PM"
assert_grep "hostile: model heading still rendered" "## P1S" "$PM"
assert_eq "hostile: git user.name verbatim" "$(printf '%s' "$H" | sed 's/\\"/"/g')" "$(git -C "$T/hostile" config --local user.name)"
assert_eq "hostile: git user.email verbatim" 'a"b$(touch pwned)@x.com' "$(git -C "$T/hostile" config --local user.email)"
PMN="{\"model\":\"X9\",\"manual\":{\"build_volume\":\"$HL\",\"enclosure\":\"open\",\"nozzles\":\"$HL\",\"ams\":\"$HL\"},\"nozzle\":\"0.4\",\"nozzle_type\":\"s\",\"plate\":\"p\",\"ams\":\"none\",\"materials\":[]}"
( cd "$T/cwd" && doc "$MODS" null "$PMN" | bash "$I" "$T/hostile2" >/dev/null )
assert_grep "hostile manual: build volume verbatim + tagged" "| Build volume (mm) | $HPL (verify) |" "$T/hostile2/docs/printer.md"
for s in x pwned pwned2; do
  assert_no_path "no sentinel $s in cwd" "$T/cwd/$s"
  assert_no_path "no sentinel $s in T" "$T/$s"
done
EMAILNL="{\"name\":\"n\",\"email\":\"a@b\\nc@d\"}"
assert_exit "identity email with newline exits 2" 2 bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" "$EMAILNL" "$PRN")" "$I" "$T/nlmail"
assert_no_path "identity newline: nothing created" "$T/nlmail"

# --- AMS notes only for the matching AMS
doc "$MODS" null "${PRN/\"ams\":\"AMS\"/\"ams\":\"AMS HT\"}" | bash "$I" "$T/amsht" >/dev/null
assert_grep "AMS HT line present for AMS HT" "own heater" "$T/amsht/docs/printer.md"
doc "$MODS" null "${PRN/\"ams\":\"AMS\"/\"ams\":\"none\"}" | bash "$I" "$T/amsnone" >/dev/null
for w in "own heater" "Can dry filament" "TPU"; do
  if grep -qF "$w" "$T/amsnone/docs/printer.md"; then bad "no AMS note '$w' for ams none"; else ok "no AMS note '$w' for ams none"; fi
done
if grep -qF "TPU" "$T/amsht/docs/printer.md"; then bad "AMS HT has no TPU line"; else ok "AMS HT has no TPU line"; fi

# --- git lfs unavailable: exit 1, nothing created
mkdir "$T/fakebin"; REALGIT="$(command -v git)"
printf '#!/bin/sh\nif [ "$1" = lfs ] && [ "$2" = version ]; then exit 1; fi\nexec "%s" "$@"\n' "$REALGIT" > "$T/fakebin/git"; chmod +x "$T/fakebin/git"
assert_exit "no git lfs exits 1" 1 env PATH="$T/fakebin:$PATH" bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" null "$PRN")" "$I" "$T/nolfs/sub"
assert_no_path "no git lfs: nothing created" "$T/nolfs"

# --- move-in failure rolls back and exits 1
mkdir "$T/rb"; : > "$T/rb/.DS_Store"; mkdir "$T/mvbin"
printf '#!/bin/sh\nfor a in "$@"; do case "$a" in */projects) echo "mv: simulated failure" >&2; exit 1;; esac; done\nexec /bin/mv "$@"\n' > "$T/mvbin/mv"; chmod +x "$T/mvbin/mv"
assert_exit "failed move-in exits 1" 1 env PATH="$T/mvbin:$PATH" bash -c 'printf %s "$1" | bash "$2" "$3"' _ "$(doc "$MODS" null "$PRN")" "$I" "$T/rb"
assert_eq "rollback leaves only original junk" ".DS_Store" "$(ls -A "$T/rb")"
assert_eq "rollback leaves no staging" 0 "$(ls -A "$T" | grep -c '^\.dvalin-init\.')"
doc "$MODS" null "$PRN" | bash "$I" "$T/rb" >/dev/null
assert_file "re-run after failed move-in succeeds" "$T/rb/dvalin.json"
assert_eq "repo valid after placement" true "$(git -C "$T/rb" rev-parse --is-inside-work-tree)"

t_end
t_summary
