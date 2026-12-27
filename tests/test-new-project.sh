#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

N="$S/new-project.sh"
today="$(date +%F)"
mk() { # mk <dir> [index true|false]: minimal archive
  mkdir -p "$1/projects"
  printf '{"schema":1,"modules":{"index":%s}}\n' "${2:-true}" > "$1/dvalin.json"
  cp "$DVALIN_ROOT/templates/archive/README.md" "$1/README.md"
}
np() { printf '%s\n' "$2" | bash "$N" --root "$A" "$1"; }   # np <slug> <title>
tmps() { ls -A "$A/.dvalin" 2>/dev/null | grep -c '^tmp\.' || true; }

# 1. Happy path
t_begin "1 happy path"
A="$T/arch"; mk "$A"
out="$(np desk-cable-clip "Desk Cable Clip")"; rc=$?
assert_eq "creates project, exit 0" 0 "$rc"
p="$A/projects/desk-cable-clip"
assert_eq "stdout is the project path" "$(to_mixed "$(real_dir "$p")")" "$out"
for d in cad exports slicer images; do assert_file "has $d/.gitkeep" "$p/$d/.gitkeep"; done
assert_grep "yaml title" 'title: "Desk Cable Clip"' "$p/README.md"
assert_grep "created date" "created: $today" "$p/README.md"
assert_grep "print settings name the printer" '| Printer | |' "$p/README.md"
assert_grep "log heading" '# Desk Cable Clip' "$p/LOG.md"
assert_grep "slug in LOG" 'desk-cable-clip-v1.step' "$p/LOG.md"
if grep -q '{{' "$p/README.md" "$p/LOG.md"; then bad "leftover placeholders"; else ok "no leftover placeholders"; fi
assert_grep "index row" "| [Desk Cable Clip](projects/desk-cable-clip/) | $today |" "$A/README.md"
assert_eq "row inside markers" 1 "$(awk '/project-index:start/{s=1} /project-index:end/{s=0} s' "$A/README.md" | grep -cF desk-cable-clip)"
assert_eq "no tmp left" 0 "$(tmps)"
t_end

# 2. Special characters in title
t_begin "2 special-character title"
A="$T/arch"; mk "$A"
title='Bits & Pieces / A|B "quoted" back\slash [x]'
np bits-and-pieces "$title" >/dev/null; assert_eq "accepted" 0 "$?"
p="$A/projects/bits-and-pieces"
assert_grep "title verbatim in LOG" '# Bits & Pieces / A|B "quoted" back\slash [x]' "$p/LOG.md"
assert_grep "title yaml-escaped" 'title: "Bits & Pieces / A|B \"quoted\" back\\slash [x]"' "$p/README.md"
assert_grep "pipe and brackets escaped in index" '| [Bits & Pieces / A\|B "quoted" back\slash \[x\]](projects/bits-and-pieces/) |' "$A/README.md"
np unicode "Ünï Ä ключ" >/dev/null; assert_grep "non-ASCII title verbatim" 'title: "Ünï Ä ключ"' "$A/projects/unicode/README.md"
t_end

# 3. Invalid slugs
t_begin "3 invalid slugs"
A="$T/arch"; mk "$A"
for bad in "Desk-Clip" "desk clip" "-desk" "desk-" "desk--clip" "" "desk_clip" "../x"; do
  printf 'Title\n' | assert_exit "rejects slug '$bad'" 2 bash "$N" --root "$A" "$bad"
  assert_eq "no files for '$bad'" "" "$(ls -A "$A/projects")"
done
t_end

# 4. Empty title and wrong arg count
t_begin "4 empty title / args"
A="$T/arch"; mk "$A"
printf '   \n' | assert_exit "rejects blank title" 2 bash "$N" --root "$A" ok-slug
printf '' | assert_exit "rejects empty stdin" 2 bash "$N" --root "$A" ok-slug
assert_exit "rejects missing slug" 2 bash "$N" --root "$A" < /dev/null
assert_no_path "no project for blank title" "$A/projects/ok-slug"
printf 'T\r\n' | bash "$N" --root "$A" crlf-title >/dev/null; assert_grep "CRLF title stripped" 'title: "T"' "$A/projects/crlf-title/README.md"
t_end

# 5. Existing project
t_begin "5 existing project"
A="$T/arch"; mk "$A"
np twice "First" >/dev/null
echo keep > "$A/projects/twice/LOG.md"
printf 'Second\n' | assert_exit "refuses existing slug (4)" 4 bash "$N" --root "$A" twice
assert_eq "existing untouched" keep "$(cat "$A/projects/twice/LOG.md")"
t_end

# 6. Missing markers: no partial project
t_begin "6 missing markers"
A="$T/arch"; mk "$A"; printf '# README without markers\n' > "$A/README.md"
printf 'No\n' | assert_exit "refuses without markers (4)" 4 bash "$N" --root "$A" no-markers
assert_no_path "no partial project" "$A/projects/no-markers"
assert_eq "no tmp left" 0 "$(tmps)"
t_end

# 7. Other cwd
t_begin "7 other cwd"
A="$T/arch"; mk "$A"
( cd / && printf 'E\n' | bash "$N" --root "$A" from-elsewhere >/dev/null 2>&1 )
assert_file "works from other cwd" "$A/projects/from-elsewhere/README.md"
( cd "$A/projects" && printf 'Walk\n' | bash "$N" walk-up >/dev/null 2>&1 )
assert_file "walk-up finds the archive" "$A/projects/walk-up/README.md"
t_end

# 8. Multi-line title
t_begin "8 multi-line title"
A="$T/arch"; mk "$A"
printf 'Line one\nLine two\n' | assert_exit "rejects multi-line title" 2 bash "$N" --root "$A" multi-line
assert_no_path "no project for multi-line title" "$A/projects/multi-line"
t_end

# 9. Marker strictness
t_begin "9 marker strictness"
A="$T/arch"; mk "$A"; perl -pi -e 's/^(<!-- project-index:end -->)/  $1/' "$A/README.md"
printf 'I\n' | assert_exit "rejects indented end marker" 4 bash "$N" --root "$A" indented
assert_no_path "no project for indented marker" "$A/projects/indented"
mk "$A"; printf '\n<!-- project-index:end -->\n' >> "$A/README.md"
printf 'D\n' | assert_exit "rejects duplicate end marker" 4 bash "$N" --root "$A" duplicate
assert_no_path "no project for duplicate" "$A/projects/duplicate"
printf '# Swapped\n<!-- project-index:end -->\n<!-- project-index:start -->\n' > "$A/README.md"
printf 'S\n' | assert_exit "rejects swapped markers" 4 bash "$N" --root "$A" swapped
assert_no_path "no project for swapped" "$A/projects/swapped"
assert_eq "no tmp left" 0 "$(tmps)"
t_end

# New tests
t_begin "template override"
A="$T/arch"; mk "$A"; mkdir -p "$A/templates/project"
printf 'custom {{SLUG}} {{TITLE}} {{DATE}}\n' > "$A/templates/project/README.md"
np ovr "Over" >/dev/null
assert_eq "archive template used" "custom ovr Over $today" "$(cat "$A/projects/ovr/README.md")"
assert_no_path "plugin template not used" "$A/projects/ovr/LOG.md"
t_end

t_begin "modules.index=false"
A="$T/arch"; mk "$A" false; printf '# no markers here\n' > "$A/README.md"
np noidx "No Index" >/dev/null; assert_eq "created" 0 "$?"
assert_file "project exists" "$A/projects/noidx/README.md"
assert_eq "README unchanged" "# no markers here" "$(cat "$A/README.md")"
t_end

t_begin "dangerous title"
A="$T/arch"; mk "$A"
evil='"; touch x; " $(echo pwned)'
mkdir "$T/cwd"
( cd "$T/cwd" && printf '%s\n' "$evil" | bash "$N" --root "$A" evil >/dev/null )
assert_eq "exit 0" 0 "$?"
assert_no_path "no x in cwd" "$T/cwd/x"
assert_no_path "no x in T" "$T/x"
assert_no_path "no x in archive" "$A/x"
assert_grep "verbatim in LOG" '# "; touch x; " $(echo pwned)' "$A/projects/evil/LOG.md"
assert_grep "yaml-escaped" 'title: "\"; touch x; \" $(echo pwned)"' "$A/projects/evil/README.md"
assert_grep "verbatim in index" '| ["; touch x; " $(echo pwned)](projects/evil/) |' "$A/README.md"
printf 'Back\\1 $& {{SLUG}}\n' | bash "$N" --root "$A" tricky >/dev/null
assert_grep "perl-special title verbatim" '# Back\1 $& {{SLUG}}' "$A/projects/tricky/LOG.md"
t_end

t_begin "failed run leaves nothing"
A="$T/arch"; mk "$A"; perl -ni -e 'print unless /index:start/' "$A/README.md"
printf 'Bad\n' | assert_exit "bad markers exit 4" 4 bash "$N" --root "$A" badmk
assert_eq "projects empty" "" "$(ls -A "$A/projects")"
assert_eq "no .dvalin/tmp.*" 0 "$(tmps)"
t_end

t_begin "pointer only, cwd /"
A="$T/arch"; mk "$A"; mkdir -p "$DVALIN_CONFIG_DIR"
printf '%s\n' "$A" > "$DVALIN_CONFIG_DIR/archive-path"
( cd / && printf 'Ptr\n' | bash "$N" ptr-proj >/dev/null 2>"$T/err" ); rc=$?
assert_eq "exit 0" 0 "$rc"
assert_file "created in pointer archive" "$A/projects/ptr-proj/README.md"
assert_grep "index row added" 'projects/ptr-proj/' "$A/README.md"
rm "$DVALIN_CONFIG_DIR/archive-path"
( cd / && printf 'N\n' | bash "$N" nope >/dev/null 2>&1 ); assert_eq "no archive -> exit 3" 3 "$?"
t_end
t_summary
