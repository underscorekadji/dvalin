#!/usr/bin/env bash
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
. "$(cd "$(dirname "$_src")" && pwd)/helpers.sh"
. "$DVALIN_ROOT/scripts/lib.sh"

t_begin "health"
H="$S/health.sh"
GIT_CONFIG_GLOBAL="$T/gitconfig"; export GIT_CONFIG_GLOBAL
printf '[user]\n\tname = T\n\temail = t@example.com\n' > "$GIT_CONFIG_GLOBAL"
GIT_CONFIG_NOSYSTEM=1; export GIT_CONFIG_NOSYSTEM
HOME="$T/h"; export HOME; mkdir -p "$HOME"
DVALIN_FUSION_URL="http://127.0.0.1:1/mcp"; export DVALIN_FUSION_URL

A="$T/arch dir"
printf '{"experience":"beginner","modules":{"index":true,"remote":false,"bambu_slicer":true},"git_identity":null,"printer":{"model":"P1S","manual":null,"nozzle":"0.4","nozzle_type":"hardened steel","plate":"Textured PEI","ams":"none","materials":[]}}' | bash "$S/init-archive.sh" "$A" >/dev/null
git -C "$A" add -A >/dev/null 2>&1; git -C "$A" commit -q -m init

# line <check>: status of a check from $OUT
line() { printf '%s\n' "$OUT" | awk -F'\t' -v c="$1" '$2==c{print $1; exit}'; }
detail() { printf '%s\n' "$OUT" | awk -F'\t' -v c="$1" '$2==c{print $3; exit}'; }

assert_exit "usage: bad flag -> 2" 2 bash "$H" --bogus
cd "$T"
assert_exit "no archive -> 3" 3 bash "$H"
bash "$S/config.sh" --pointer set "$A"
OUT="$(bash "$H" --root "$A")"; rc=$?
assert_eq "exit 0 without fail" 0 "$rc"
assert_eq "structure ok" ok "$(line structure)"
assert_eq "lfs-hooks ok" ok "$(line lfs-hooks)"
assert_eq "git ok" ok "$(line git)"
assert_eq "pointer ok" ok "$(line pointer)"
assert_eq "cloud ok" ok "$(line cloud)"
assert_eq "config-writable ok" ok "$(line config-writable)"
assert_eq "plain-blobs ok" ok "$(line plain-blobs)"
assert_eq "lfs-size ok" ok "$(line lfs-size)"
assert_eq "lfs-size 0 B" "0 B" "$(detail lfs-size)"
assert_eq "duplicate-fusion ok" ok "$(line duplicate-fusion)"
assert_eq "fusion-mcp warn when unreachable" warn "$(line fusion-mcp)"
assert_eq "fusion-mcp detail" "Fusion not running or MCP off" "$(detail fusion-mcp)"
case "$(line fusion-mcp)" in ok|warn) ok "fusion-mcp never fail";; *) bad "fusion-mcp never fail";; esac
order="$(printf '%s\n' "$OUT" | cut -f2 | tr '\n' ' ')"
assert_eq "check order" "git git-lfs gh lfs-hooks structure cloud pointer fusion-mcp duplicate-fusion plain-blobs lfs-size remote config-writable " "$order"
assert_eq "remote off by default" ok "$(line remote)"
assert_eq "remote off detail" "off: no GitHub backup (modules.remote is false)" "$(detail remote)"

# remote: never pushed for real (no network, no LFS pre-push); the upstream is faked with update-ref
br="$(git -C "$A" symbolic-ref --short HEAD)"
mkdir -p "$T/origin.git"; git init -q --bare "$T/origin.git"
git -C "$A" remote add origin "$T/origin.git"
OUT="$(bash "$H" --root "$A")"
assert_eq "remote off with an origin: ok" ok "$(line remote)"
case "$(detail remote)" in "off: "*"origin exists"*) ok "remote off names the existing origin";; *) bad "remote off names the existing origin: $(detail remote)";; esac
bash "$S/config.sh" --archive --root "$A" set-json modules.remote true
OUT="$(bash "$H" --root "$A")"; rc=$?
assert_eq "remote on, no upstream: warn" warn "$(line remote)"
case "$(detail remote)" in "no upstream: "*"git push -u origin HEAD"*) ok "remote no upstream names the -u push";; *) bad "remote no upstream names the -u push: $(detail remote)";; esac
assert_eq "remote warn keeps exit 0" 0 "$rc"
git -C "$A" update-ref "refs/remotes/origin/$br" HEAD
git -C "$A" branch -q --set-upstream-to="origin/$br"
OUT="$(bash "$H" --root "$A")"
assert_eq "remote pushed: ok" ok "$(line remote)"
assert_eq "remote pushed: detail is the upstream" "origin/$br" "$(detail remote)"
git -C "$A" commit -q --allow-empty -m later
OUT="$(bash "$H" --root "$A")"
assert_eq "remote ahead: warn" warn "$(line remote)"
case "$(detail remote)" in "not pushed: 1 commit(s) not on origin/$br yet"*) ok "remote ahead counts the commit";; *) bad "remote ahead counts the commit: $(detail remote)";; esac
git -C "$A" update-ref "refs/remotes/origin/$br" HEAD
git -C "$A" remote remove origin
OUT="$(bash "$H" --root "$A")"
assert_eq "remote on without origin: warn" warn "$(line remote)"
case "$(detail remote)" in "no origin: "*) ok "remote no origin detail";; *) bad "remote no origin detail: $(detail remote)";; esac
bash "$S/config.sh" --archive --root "$A" set-json modules.remote false

# resolved via cwd as well
OUT="$(cd "$A" && bash "$H")"
assert_eq "root from cwd" ok "$(line structure)"

# real LFS file counted
printf 'solid x\n' > "$A/projects/a.stl"
git -C "$A" add projects/a.stl; git -C "$A" commit -q -m stl
OUT="$(bash "$H" --root "$A")"
assert_eq "lfs-size with a file ok" ok "$(line lfs-size)"
assert_eq "lfs-size nonzero" "8 B of 10.0 GiB free (0%)" "$(detail lfs-size)"

# duplicate fusion
printf '{"mcpServers":{"fusion":{}}}' > "$A/.mcp.json"
OUT="$(bash "$H" --root "$A")"
assert_eq "duplicate-fusion warn" warn "$(line duplicate-fusion)"

# pointer different
mkdir -p "$T/other"; printf '{}' > "$T/other/dvalin.json"
bash "$S/config.sh" --pointer set "$T/other"
OUT="$(bash "$H" --root "$A")"
assert_eq "pointer different warn" warn "$(line pointer)"
assert_eq "pointer repair hint" "repair: config.sh --pointer set $(to_mixed "$(real_dir "$A")")" "$(detail pointer)"
bash "$S/config.sh" --pointer clear
OUT="$(bash "$H" --root "$A")"
assert_eq "pointer missing warn" warn "$(line pointer)"

# plain blob
printf 'solid plain\n' > "$A/projects/b.stl"
git -C "$A" -c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false add projects/b.stl
git -C "$A" -c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false commit -q -m plain
OUT="$(bash "$H" --root "$A")"
assert_eq "plain-blobs warn" warn "$(line plain-blobs)"
case "$(detail plain-blobs)" in *b.stl*) ok "plain-blobs names file";; *) bad "plain-blobs names file: $(detail plain-blobs)";; esac
# every plain blob is named (the repair needs the full list), not just a few examples
for f in c d e; do printf 'solid %s\n' "$f" > "$A/projects/$f.stl"; done
git -C "$A" -c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false add projects/c.stl projects/d.stl projects/e.stl
git -C "$A" -c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false commit -q -m plain2
OUT="$(bash "$H" --root "$A")"
assert_eq "plain-blobs lists all four" "4 file(s) match an LFS rule but are plain git blobs: projects/b.stl, projects/c.stl, projects/d.stl, projects/e.stl" "$(detail plain-blobs)"

# structure fail
mv "$A/docs/printer.md" "$A/docs/printer.md.bak"
OUT="$(bash "$H" --root "$A")"; rc=$?
assert_eq "structure fail" fail "$(line structure)"
assert_eq "fail -> exit 1" 1 "$rc"
mv "$A/docs/printer.md.bak" "$A/docs/printer.md"

# cloud
mkdir -p "$HOME/Library/CloudStorage/Dropbox"
cp -R "$A" "$HOME/Library/CloudStorage/Dropbox/arch"
OUT="$(bash "$H" --root "$HOME/Library/CloudStorage/Dropbox/arch")"
assert_eq "cloud warn" warn "$(line cloud)"

# config-writable
if [ "$(id -u)" -eq 0 ] || [ "$(uname -s | cut -c1-5)" = MINGW ] || [ "$(uname -s | cut -c1-6)" = CYGWIN ]; then
  echo "skip config-writable fail (root or Windows)"
else
  mkdir -p "$T/ro"; chmod a-w "$T/ro"
  OUT="$(DVALIN_CONFIG_DIR="$T/ro" bash "$H" --root "$A")"; rc=$?
  assert_eq "config-writable fail" fail "$(line config-writable)"
  case "$(detail config-writable)" in *allowWrite*"$T/ro"*|*"$T/ro"*allowWrite*) ok "names path and sandbox";; *) bad "names path and sandbox: $(detail config-writable)";; esac
  assert_eq "config fail -> exit 1" 1 "$rc"
  chmod u+w "$T/ro"
fi

# --- --prereqs: no archive needed, exit 0 always
echo "--- health --prereqs"
assert_exit "--prereqs with an extra argument -> 2" 2 bash "$H" --prereqs x
assert_exit "--prereqs with --root -> 2" 2 bash "$H" --prereqs --root "$A"
assert_exit "--root without a value -> 2" 2 bash "$H" --root
# the brew line exists on macOS only; elsewhere it is omitted
case "${OSTYPE:-}" in
  darwin*) PRE_ORDER="git git-lfs gh brew git-identity fusion-app bambu-app ";;
  *) PRE_ORDER="git git-lfs gh git-identity fusion-app bambu-app ";;
esac
# pre [env args...]: run --prereqs (no archive needed); output in $OUT, exit code in $RC
pre() { RC=0; OUT="$(cd "$T" && env "$@" "$BASH" "$H" --prereqs 2>/dev/null)" || RC=$?; }
pre_checks() {
  assert_eq "$1: exit 0" 0 "$RC"
  assert_eq "$1: check order" "$PRE_ORDER" "$(printf '%s\n' "$OUT" | cut -f2 | tr '\n' ' ')"
  case "${OSTYPE:-}" in darwin*) pre_list="brew fusion-app bambu-app";; *) pre_list="fusion-app bambu-app";; esac
  for c in $pre_list; do
    case "$(line "$c")" in ok|warn) ok "$1: $c is ok or warn";; *) bad "$1: $c is ok or warn (got '$(line "$c")')";; esac
  done
}

# identity set and unset through GIT_CONFIG_GLOBAL, real tools
pre GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL"
pre_checks "prereqs with identity"
assert_eq "git-identity ok" ok "$(line git-identity)"
assert_eq "git-identity detail" "T t@example.com" "$(detail git-identity)"
: > "$T/empty-gitconfig"
pre GIT_CONFIG_GLOBAL="$T/empty-gitconfig"
pre_checks "prereqs without identity"
assert_eq "git-identity warn when unset" warn "$(line git-identity)"
assert_eq "git-identity detail not set" "not set" "$(detail git-identity)"
printf '[user]\n\tname = Only Name\n' > "$T/name-only"
pre GIT_CONFIG_GLOBAL="$T/name-only"
assert_eq "git-identity warn with a name but no email" warn "$(line git-identity)"

# stub tools on a PATH of our own: wrappers for what the script itself needs, fake git and gh
SB="$T/stubbin"; mkdir -p "$SB"
wrap() { # <name>: a wrapper in $SB that runs the real tool by its absolute path
  local real; real="$(command -v "$1" 2>/dev/null)" || return 0
  printf '#!%s\nexec "%s" "$@"\n' "$BASH" "$real" > "$SB/$1"; chmod +x "$SB/$1"
}
for tool in dirname cygpath; do wrap "$tool"; done
if [ -n "$(PATH="$SB"; hash -r; command -v git 2>/dev/null)" ]; then
  echo "skip --prereqs missing-tool checks: git is still found on the stub PATH"
else
  pre PATH="$SB"
  pre_checks "no git, no gh"
  assert_eq "git missing -> fail" fail "$(line git)"
  assert_eq "git-lfs missing -> fail" fail "$(line git-lfs)"
  assert_eq "gh missing -> warn" warn "$(line gh)"
  assert_eq "no git -> identity not set" "not set" "$(detail git-identity)"

  # a git that exists but fails (macOS without the Command Line Tools): counts as missing
  printf '#!%s\necho "xcode-select: note: No developer tools were found" >&2; exit 1\n' "$BASH" > "$SB/git"
  chmod +x "$SB/git"
  pre PATH="$SB"
  pre_checks "failing git stub"
  assert_eq "failing git -> fail" fail "$(line git)"
  assert_eq "failing git -> git-lfs fail" fail "$(line git-lfs)"
  assert_eq "failing git -> identity not set" "not set" "$(detail git-identity)"

  # git present without LFS, gh present
  printf '#!%s\ncase "$1" in --version) echo "git version 9.9.9";; lfs) echo "git: lfs is not a git command" >&2; exit 1;; *) exit 1;; esac\n' "$BASH" > "$SB/git"
  printf '#!%s\necho "gh version 8.8.8 (stub)"\n' "$BASH" > "$SB/gh"
  chmod +x "$SB/git" "$SB/gh"
  pre PATH="$SB"
  pre_checks "git without lfs"
  assert_eq "git ok" ok "$(line git)"
  assert_eq "git detail is the version" "git version 9.9.9" "$(detail git)"
  assert_eq "lfs missing -> fail" fail "$(line git-lfs)"
  assert_eq "gh present -> ok" ok "$(line gh)"
  assert_eq "gh detail is the version" "gh version 8.8.8 (stub)" "$(detail gh)"

  # git with LFS
  printf '#!%s\ncase "$1" in --version) echo "git version 9.9.9";; lfs) echo "git-lfs/7.7.7 (stub)";; *) exit 1;; esac\n' "$BASH" > "$SB/git"
  pre PATH="$SB"
  assert_eq "lfs present -> ok" ok "$(line git-lfs)"
  assert_eq "lfs detail is the version" "git-lfs/7.7.7 (stub)" "$(detail git-lfs)"
  assert_eq "stub git without identity -> warn" warn "$(line git-identity)"
fi

# brew (macOS): on PATH -> ok with its path; only at a standard place -> ok naming it, not on PATH; neither -> warn.
# DVALIN_BREW_CANDIDATES stands in for /opt/homebrew/bin/brew and /usr/local/bin/brew, which may exist here.
case "${OSTYPE:-}" in
  darwin*)
    BB="$T/brew bin"; mkdir -p "$BB" "$T/hb"
    printf '#!%s\nexec "%s" "$@"\n' "$BASH" "$(command -v dirname)" > "$BB/dirname"
    printf '#!%s\necho "Homebrew 9.9.9"\n' "$BASH" > "$BB/brew"
    cp "$BB/brew" "$T/hb/brew"; chmod +x "$BB/dirname" "$BB/brew" "$T/hb/brew"
    pre PATH="$BB" DVALIN_BREW_CANDIDATES="$T/none/brew"
    pre_checks "brew on PATH"
    assert_eq "brew on PATH -> ok" ok "$(line brew)"
    assert_eq "brew on PATH: detail is its path" "$BB/brew" "$(detail brew)"
    rm "$BB/brew"
    pre PATH="$BB" DVALIN_BREW_CANDIDATES="$T/none/brew:$T/hb/brew"
    pre_checks "brew off PATH"
    assert_eq "brew only at a standard place -> ok" ok "$(line brew)"
    assert_eq "brew off PATH: detail names the path" "$T/hb/brew (installed, not on this session's PATH)" "$(detail brew)"
    pre PATH="$BB" DVALIN_BREW_CANDIDATES="$T/none/brew:$T/none2/brew"
    pre_checks "no brew"
    assert_eq "no brew -> warn" warn "$(line brew)"
    case "$(detail brew)" in "not found"*) ok "no brew: detail says not found";; *) bad "no brew: detail says not found: $(detail brew)";; esac
    ;;
  *)
    pre GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL"
    if printf '%s\n' "$OUT" | cut -f2 | grep -qx brew; then bad "no brew line outside macOS"; else ok "no brew line outside macOS"; fi
    ;;
esac

# app detection with apps placed where the script looks (real installs are never asserted)
case "${OSTYPE:-}" in
  darwin*)
    mkdir -p "$HOME/Applications/Autodesk Fusion.app" "$HOME/Applications/BambuStudio.app"
    pre GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL" HOME="$HOME"
    assert_eq "fusion-app found in ~/Applications" ok "$(line fusion-app)"
    assert_eq "bambu-app found in ~/Applications" ok "$(line bambu-app)"
    case "$(detail fusion-app)" in *.app) ok "fusion-app detail is the app path";; *) bad "fusion-app detail: $(detail fusion-app)";; esac
    rm -rf "$HOME/Applications/Autodesk Fusion.app"
    # the uninstaller and the service utility are not Fusion
    mkdir -p "$HOME/Applications/Remove Autodesk Fusion.app" "$HOME/Applications/Autodesk Fusion Service Utility.app"
    pre GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL" HOME="$HOME"
    if [ "$(line fusion-app)" = ok ]; then
      case "$(detail fusion-app)" in
        *Remove*|*"Service Utility"*) bad "fusion-app ignores the uninstaller and the service utility: $(detail fusion-app)";;
        *) ok "fusion-app ignores the uninstaller and the service utility (a real install was found)";;
      esac
    else ok "fusion-app ignores the uninstaller and the service utility"; fi
    mkdir -p "$HOME/Applications/Autodesk Fusion 360.app"
    pre GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL" HOME="$HOME"
    assert_eq "fusion-app accepts Autodesk Fusion 360.app" ok "$(line fusion-app)"
    ;;
  msys*|cygwin*)
    mkdir -p "$T/lad/Autodesk/webdeploy/production" "$T/pf/Bambu Studio"
    pre LOCALAPPDATA="$(to_mixed "$T/lad")" PROGRAMFILES="$(to_mixed "$T/pf")" ProgramFiles="$(to_mixed "$T/pf")"
    assert_eq "fusion-app found under LOCALAPPDATA" ok "$(line fusion-app)"
    assert_eq "bambu-app found under PROGRAMFILES" ok "$(line bambu-app)"
    pre LOCALAPPDATA="$(to_mixed "$T/nope")" PROGRAMFILES="$(to_mixed "$T/nope")" ProgramFiles="$(to_mixed "$T/nope")"
    assert_eq "fusion-app missing -> warn" warn "$(line fusion-app)"
    assert_eq "bambu-app missing -> warn" warn "$(line bambu-app)"
    pre -u LOCALAPPDATA -u LocalAppData -u PROGRAMFILES -u ProgramFiles
    assert_eq "fusion-app unknown without LOCALAPPDATA" "unknown: ask the user" "$(detail fusion-app)"
    assert_eq "bambu-app unknown without PROGRAMFILES" "unknown: ask the user" "$(detail bambu-app)"
    # a cygpath that fails must not abort --prereqs (set -e): the answer is "unknown"
    CYS="$T/cygstub"; mkdir -p "$CYS"
    printf '#!%s\ncase "$1" in -u) exit 1;; esac\nexec "%s" "$@"\n' "$BASH" "$(command -v cygpath)" > "$CYS/cygpath"
    chmod +x "$CYS/cygpath"
    pre PATH="$CYS:$PATH" LOCALAPPDATA="$(to_mixed "$T/lad")" PROGRAMFILES="$(to_mixed "$T/pf")" ProgramFiles="$(to_mixed "$T/pf")"
    pre_checks "failing cygpath"
    assert_eq "failing cygpath: fusion-app unknown" "unknown: ask the user" "$(detail fusion-app)"
    assert_eq "failing cygpath: bambu-app unknown" "unknown: ask the user" "$(detail bambu-app)"
    ;;
  *) echo "skip app detection checks: neither macOS nor Git Bash";;
esac

t_end
t_summary
