#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# health.sh [--root R]: one line per check, "ok|warn|fail<TAB>check<TAB>detail".
# Exit: 0 no fail, 1 any fail, 2 usage, 3 no archive found.
# The remote line's detail starts with a fixed word setup acts on: off, no origin, no upstream,
# not pushed, cannot check; ok with the upstream name (e.g. origin/main) when all is pushed.
# health.sh --prereqs: the tools setup needs, before any archive exists. Same line format,
# checks git, git-lfs, gh, brew (macOS only), git-identity, fusion-app, bambu-app.
# Exit: 0 always, 2 usage.

# Free-plan Git LFS storage on GitHub: 10 GiB (GitHub Free).
# (verify) against GitHub billing docs
# https://docs.github.com/en/billing/concepts/product-billing/git-lfs  (checked 2026-12-21)
LFS_FREE_BYTES=10737418240
FUSION_URL="${DVALIN_FUSION_URL:-http://127.0.0.1:27182/mcp}"
CFG_DIR="${DVALIN_CONFIG_DIR:-$HOME/.config/dvalin}"

usage() { echo "usage: health.sh [--root R] | health.sh --prereqs" >&2; exit 2; }
root=""; prereqs=0
case $# in
  0) ;;
  1) [ "$1" = "--prereqs" ] || usage; prereqs=1;;
  2) [ "$1" = "--root" ] || usage; root="$2";;
  *) usage;;
esac

# first_line <text>: the first line, without external tools
first_line() { printf '%s' "${1%%$'\n'*}"; }

# find_app <path>...: sets $app_found to the first path that exists; 1 if none does.
app_found=""
find_app() {
  local p; app_found=""
  for p in "$@"; do
    if [ -e "$p" ]; then app_found="$p"; return 0; fi
  done
  return 1
}

if [ "$prereqs" -eq 1 ]; then
  line_out() { printf '%s\t%s\t%s\n' "$1" "$2" "$3"; }
  # git counts only if `git --version` works: on a Mac without the Command Line Tools,
  # /usr/bin/git exists but is a stub that fails.
  have_git=0; v=""
  if command -v git >/dev/null 2>&1; then v="$(git --version 2>/dev/null)" || v=""; fi
  [ -z "$v" ] || have_git=1

  # --- git
  if [ "$have_git" -eq 1 ]; then line_out ok git "$(first_line "$v")"
  else line_out fail git "git not found"; fi
  # --- git-lfs
  v=""
  if [ "$have_git" -eq 1 ]; then v="$(git lfs version 2>/dev/null)" || v=""; fi
  if [ -n "$v" ]; then line_out ok git-lfs "$(first_line "$v")"
  else line_out fail git-lfs "git-lfs not found"; fi
  # --- gh
  if command -v gh >/dev/null 2>&1; then line_out ok gh "$(first_line "$(gh --version 2>/dev/null || true)")"
  else line_out warn gh "gh (GitHub CLI) not found; only needed for a GitHub remote"; fi
  # --- brew (macOS only; the line is omitted elsewhere). Homebrew installs git-lfs and gh.
  # A fresh install is often not on this session's PATH yet (its shellenv line is read only by a
  # new login shell), so the standard places are checked too. DVALIN_BREW_CANDIDATES (a
  # colon-separated list) replaces them in tests.
  case "${OSTYPE:-}" in
    darwin*)
      bp="$(command -v brew 2>/dev/null)" || bp=""
      if [ -n "$bp" ]; then line_out ok brew "$bp"
      else
        rest="${DVALIN_BREW_CANDIDATES:-/opt/homebrew/bin/brew:/usr/local/bin/brew}"
        while [ -n "$rest" ]; do
          c="${rest%%:*}"
          case "$rest" in *:*) rest="${rest#*:}";; *) rest="";; esac
          if [ -n "$c" ] && [ -f "$c" ] && [ -x "$c" ]; then bp="$c"; break; fi
        done
        if [ -n "$bp" ]; then line_out ok brew "$bp (installed, not on this session's PATH)"
        else line_out warn brew "not found; Homebrew is the recommended way to install Git LFS and gh"; fi
      fi
      ;;
  esac
  # --- git-identity (global; unset keys make git config exit 1)
  name=""; email=""
  if [ "$have_git" -eq 1 ]; then
    name="$(git config --global user.name 2>/dev/null)" || name=""
    email="$(git config --global user.email 2>/dev/null)" || email=""
  fi
  if [ -n "$name" ] && [ -n "$email" ]; then line_out ok git-identity "$name $email"
  else line_out warn git-identity "not set"; fi

  # --- fusion-app, bambu-app: hints only; "not found" is a warn, never a fail
  case "${OSTYPE:-}" in
    darwin*)
      # Autodesk Fusion.app, or Autodesk Fusion 360.app on older installs; per user or system-wide.
      # Explicit names first: a broad *Fusion*.app glob also matches "Remove Autodesk Fusion.app",
      # "Autodesk Fusion Service Utility.app" and other vendors' apps (VMware Fusion).
      if ! find_app "$HOME/Applications/Autodesk Fusion.app" "/Applications/Autodesk Fusion.app" \
                    "$HOME/Applications/Autodesk Fusion 360.app" "/Applications/Autodesk Fusion 360.app"; then
        shopt -s nullglob
        for a in "$HOME/Applications"/Autodesk\ Fusion*.app /Applications/Autodesk\ Fusion*.app; do
          case "${a##*/}" in *"Service Utility"*) continue;; esac
          app_found="$a"; break
        done
        shopt -u nullglob
      fi
      if [ -n "$app_found" ]; then line_out ok fusion-app "$(to_mixed "$app_found")"
      else line_out warn fusion-app "not found in /Applications or ~/Applications: ask the user"; fi
      if find_app "$HOME/Applications/BambuStudio.app" /Applications/BambuStudio.app; then
        line_out ok bambu-app "$(to_mixed "$app_found")"
      else line_out warn bambu-app "not found in /Applications or ~/Applications: ask the user"; fi
      ;;
    msys*|cygwin*|win32*)
      lad="${LOCALAPPDATA:-${LocalAppData:-}}"; pf="${PROGRAMFILES:-${ProgramFiles:-}}"
      # a failing cygpath must not abort --prereqs (set -e): it then answers "unknown"
      p=""
      if [ -n "$lad" ] && command -v cygpath >/dev/null 2>&1; then p="$(cygpath -u "$lad" 2>/dev/null)" || p=""; fi
      if [ -n "$p" ]; then
        p="$p/Autodesk/webdeploy/production"
        if [ -d "$p" ]; then line_out ok fusion-app "$(to_mixed "$p")"
        else line_out warn fusion-app "not found in $(to_mixed "$p"): ask the user"; fi
      else line_out warn fusion-app "unknown: ask the user"; fi
      p=""
      if [ -n "$pf" ] && command -v cygpath >/dev/null 2>&1; then p="$(cygpath -u "$pf" 2>/dev/null)" || p=""; fi
      if [ -n "$p" ]; then
        p="$p/Bambu Studio"
        if [ -d "$p" ]; then line_out ok bambu-app "$(to_mixed "$p")"
        else line_out warn bambu-app "not found in $(to_mixed "$p"): ask the user"; fi
      else line_out warn bambu-app "unknown: ask the user"; fi
      ;;
    *)
      line_out warn fusion-app "unknown: ask the user"
      line_out warn bambu-app "unknown: ask the user"
      ;;
  esac
  exit 0
fi

if [ -n "$root" ]; then
  root="$(real_dir "$root")" || { echo "dvalin: error: archive folder not found: $2. Run /dvalin:setup." >&2; exit 3; }
else
  root="$(bash "$DVALIN_ROOT/scripts/resolve-root.sh")" || exit $?
  root="$(real_dir "$root")" || exit 3
fi
[ -f "$root/dvalin.json" ] || { echo "dvalin: error: no dvalin.json in $(to_mixed "$root"). Run /dvalin:setup." >&2; exit 3; }
mroot="$(to_mixed "$root")"

fails=0
emit() { # <status> <check> <detail>
  [ "$1" != fail ] || fails=$((fails + 1))
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
}

have_git=0; have_lfs=0; is_repo=0
command -v git >/dev/null 2>&1 && have_git=1
if [ "$have_git" -eq 1 ] && git lfs version >/dev/null 2>&1; then have_lfs=1; fi
if [ "$have_git" -eq 1 ] && [ "$(git -C "$root" rev-parse --is-inside-work-tree 2>/dev/null || true)" = true ]; then is_repo=1; fi

# --- tools
if [ "$have_git" -eq 1 ]; then emit ok git "$(git --version 2>/dev/null | head -n 1)"
else emit warn git "git not found; install it (run /dvalin:setup)"; fi
if [ "$have_lfs" -eq 1 ]; then emit ok git-lfs "$(git lfs version 2>/dev/null | head -n 1)"
else emit warn git-lfs "git-lfs not found; install it (run /dvalin:setup)"; fi
if command -v gh >/dev/null 2>&1; then emit ok gh "$(gh --version 2>/dev/null | head -n 1)"
else emit warn gh "gh (GitHub CLI) not found; only needed to publish the archive"; fi

# --- lfs-hooks
if [ "$have_lfs" -eq 0 ] || [ "$is_repo" -eq 0 ]; then
  emit warn lfs-hooks "cannot check (git-lfs missing or $mroot is not a git repository)"
else
  hooks="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null)/hooks"
  hmiss=""
  for h in pre-push post-checkout post-commit post-merge; do
    if ! { [ -f "$hooks/$h" ] && grep -q 'lfs' "$hooks/$h"; }; then hmiss="$hmiss${hmiss:+ }$h"; fi
  done
  if [ -z "$hmiss" ]; then emit ok lfs-hooks "installed"
  else emit warn lfs-hooks "missing: $hmiss; repair: git lfs install --local (in $mroot)"; fi
fi

# --- structure
smiss=""
[ -f "$root/dvalin.json" ] || smiss="$smiss dvalin.json"
[ -f "$root/docs/printer.md" ] || smiss="$smiss docs/printer.md"
[ -d "$root/projects" ] || smiss="$smiss projects/"
if ! { [ -f "$root/.gitattributes" ] && grep -q 'filter=lfs' "$root/.gitattributes"; }; then
  smiss="$smiss .gitattributes(filter=lfs rules)"
fi
if [ -z "$smiss" ]; then emit ok structure "dvalin.json, docs/printer.md, projects/, LFS rules"
else emit fail structure "missing:$smiss"; fi

# --- cloud
if is_cloud_path "$root"; then emit warn cloud "$mroot is in a cloud-synced folder; sync can corrupt a git repository"
else emit ok cloud "not in a cloud-synced folder"; fi

# --- pointer
ptr="$(bash "$DVALIN_ROOT/scripts/config.sh" --pointer get 2>/dev/null || true)"
pdir=""
[ -z "$ptr" ] || pdir="$(real_dir "$ptr" 2>/dev/null || true)"
if [ -n "$pdir" ] && [ "$pdir" = "$root" ]; then emit ok pointer "$mroot"
else emit warn pointer "repair: config.sh --pointer set $mroot"; fi

# --- fusion-mcp (a POST needs a JSON body, otherwise it hangs)
if ! command -v curl >/dev/null 2>&1; then
  emit warn fusion-mcp "curl not found; cannot probe Fusion"
else
  code="$(curl -s -m 2 -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d '{}' "$FUSION_URL" 2>/dev/null || true)"
  case "$code" in
    ""|000) emit warn fusion-mcp "Fusion not running or MCP off";;
    *) emit ok fusion-mcp "answered HTTP $code";;
  esac
fi

# --- duplicate-fusion
if [ -f "$root/.mcp.json" ]; then
  rc=0; json_get "$root/.mcp.json" mcpServers.fusion >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) emit warn duplicate-fusion "$mroot/.mcp.json defines a fusion server, which duplicates the plugin's";;
    3) emit ok duplicate-fusion "none";;
    *) emit warn duplicate-fusion "cannot read $mroot/.mcp.json";;
  esac
else
  emit ok duplicate-fusion "none"
fi

# --- plain-blobs: tracked files matching an LFS pattern that LFS does not list
if [ "$have_lfs" -eq 0 ] || [ "$is_repo" -eq 0 ]; then
  emit warn plain-blobs "cannot check (git-lfs missing or not a git repository)"
else
  res="$(git -C "$root" ls-files -z | git -C "$root" check-attr -z --stdin filter 2>/dev/null |
    "$PERL" -e '
      local $/; binmode(STDIN); my $s = <STDIN>; $s = "" if !defined $s;
      my @f = split /\0/, $s; my @lfs;
      for (my $i = 0; $i + 2 < @f; $i += 3) { push @lfs, $f[$i] if $f[$i+2] eq "lfs" }
      open(my $fh, "<:raw", $ARGV[0]) or exit 1;
      my %listed; while (<$fh>) { s/\r?\n\z//; $listed{$_} = 1 }
      my @plain = grep { !$listed{$_} } @lfs;
      binmode(STDOUT);
      # every name, so a repair can name them all; control characters would break the line format
      print scalar(@plain), "\n", join(", ", map { (my $n = $_) =~ s/[\x00-\x1f\x7f]/?/g; $n } @plain), "\n";
    ' <(git -C "$root" lfs ls-files -n 2>/dev/null || true))" || res=""
  if [ -z "$res" ]; then
    emit warn plain-blobs "could not check"
  else
    n="$(printf '%s\n' "$res" | head -n 1)"
    if [ "$n" = 0 ]; then emit ok plain-blobs "none"
    else
      names="$(printf '%s\n' "$res" | sed -n 2p)"
      emit warn plain-blobs "$n file(s) match an LFS rule but are plain git blobs: $names"
    fi
  fi
fi

# --- lfs-size
if [ "$have_lfs" -eq 0 ] || [ "$is_repo" -eq 0 ]; then
  emit warn lfs-size "cannot check (git-lfs missing or not a git repository)"
elif ! git -C "$root" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  emit ok lfs-size "0 B"
else
  # Prefer --json (exact bytes); fall back to parsing the "(1.2 MB)" column of -s.
  js="$(git -C "$root" lfs ls-files --json 2>/dev/null || true)"
  if [ -n "$js" ] && json_valid "$js"; then src=json; data="$js"
  else src=text; data="$(git -C "$root" lfs ls-files -s 2>/dev/null || true)"; fi
  res="$(printf '%s' "$data" | "$PERL" -MJSON::PP -e '
    my ($src, $free) = @ARGV; local $/; binmode(STDIN); my $in = <STDIN>; $in = "" if !defined $in;
    my $sum = 0;
    if ($src eq "json") {
      my $d = JSON::PP->new->utf8->decode($in);
      $sum += ($_->{size} || 0) for @{ $d->{files} || [] };
    } else {
      my %m = (B=>1, KB=>1e3, MB=>1e6, GB=>1e9, TB=>1e12, KIB=>1024, MIB=>1024**2, GIB=>1024**3, TIB=>1024**4);
      for my $l (split /\n/, $in) { if ($l =~ /\(([\d.]+)\s*([A-Za-z]+)\)\s*$/ && $m{uc $2}) { $sum += $1 * $m{uc $2} } }
    }
    sub hum { my $b = shift; my @u = ("B","KiB","MiB","GiB","TiB"); my $i = 0;
      while ($b >= 1024 && $i < $#u) { $b /= 1024; $i++ }
      return $i ? sprintf("%.1f %s", $b, $u[$i]) : sprintf("%d B", $b) }
    if ($sum == 0) { print "ok\t0 B\n"; exit }
    my $pct = int($sum * 100 / $free);
    printf "%s\t%s of %s free (%d%%)\n", ($sum * 100 >= $free * 70 ? "warn" : "ok"), hum($sum), hum($free), $pct;
  ' "$src" "$LFS_FREE_BYTES")" || res=""
  if [ -z "$res" ]; then emit warn lfs-size "could not read git lfs ls-files"
  else emit "${res%%$'\t'*}" lfs-size "${res#*$'\t'}"; fi
fi

# --- remote: the GitHub backup. From three facts: modules.remote, a remote named origin,
# and an upstream for the current branch. Setup acts on the detail's first words.
rv="$(json_get "$root/dvalin.json" modules.remote 2>/dev/null)" || rv=""
has_origin=0
if [ "$is_repo" -eq 1 ] && git -C "$root" config --get remote.origin.url >/dev/null 2>&1; then has_origin=1; fi
if [ "$rv" != true ]; then
  if [ "$has_origin" -eq 1 ]; then emit ok remote "off: no GitHub backup recorded (modules.remote is false), but a remote named origin exists"
  else emit ok remote "off: no GitHub backup (modules.remote is false)"; fi
elif [ "$is_repo" -eq 0 ]; then
  emit warn remote "cannot check ($mroot is not a git repository)"
elif [ "$has_origin" -eq 0 ]; then
  emit warn remote "no origin: modules.remote is true but there is no remote named origin; repair: /dvalin:setup step 5"
elif ! up="$(git -C "$root" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)"; then
  emit warn remote "no upstream: this branch was never pushed to origin; repair: git push -u origin HEAD (in $mroot)"
else
  ahead="$(git -C "$root" rev-list --count '@{u}..HEAD' 2>/dev/null)" || ahead=""
  case "$ahead" in
    ""|0) emit ok remote "$up";;
    *) emit warn remote "not pushed: $ahead commit(s) not on $up yet; repair: git push (in $mroot)";;
  esac
fi

# --- config-writable (the Claude Code Bash sandbox can block writes outside the project; Q6)
probe="$CFG_DIR/.probe"
if e="$(mkdir -p "$CFG_DIR" 2>&1 && { : > "$probe"; } 2>&1)" && rm -f "$probe" 2>/dev/null; then
  emit ok config-writable "$(to_mixed "$CFG_DIR")"
else
  emit fail config-writable "cannot write $(to_mixed "$CFG_DIR") (blocked by the Claude Code sandbox? add it to sandbox.filesystem.allowWrite)"
fi

[ "$fails" -eq 0 ] || exit 1
exit 0
