# Dvalin shared helpers. Sourced by every script, never executed.
# Sets PERL on source; prints nothing on source. Bash 3.2 compatible.

die()    { echo "dvalin: error: $*" >&2; exit 1; }
refuse() { echo "dvalin: error: $*" >&2; exit 4; }
warn()   { echo "dvalin: warning: $*" >&2; }

# --- perl: prefer the system perl; reject only a native Windows perl ($^O = MSWin32).
if [ -x /usr/bin/perl ]; then PERL=/usr/bin/perl; else PERL="$(command -v perl 2>/dev/null || true)"; fi
[ -n "$PERL" ] || die "perl not found (needed for JSON handling)"
if [ "$("$PERL" -e 'print $^O' 2>/dev/null)" = MSWin32 ]; then
  die "found a native Windows perl ($PERL); Dvalin needs the perl that ships with Git for Windows (/usr/bin/perl)"
fi

# --- paths
# to_posix <path>: native Windows form (C:\x, D:/x) -> POSIX via cygpath; unchanged elsewhere.
to_posix() {
  case "$1" in
    *\\*|[A-Za-z]:*) if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; return; fi;;
  esac
  printf '%s\n' "$1"
}
# to_mixed <path>: C:/x form on Windows (cygpath -m); unchanged where there is no cygpath.
to_mixed() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi
}
# real_dir <path>: resolved real POSIX path of a directory; returns 3 if it is missing.
real_dir() {
  local p; p="$(to_posix "$1")"
  [ -d "$p" ] || return 3
  ( cd -P "$p" 2>/dev/null && pwd -P ) || return 3
}
# is_cloud_path <posix path>: 0 if inside a cloud-synced folder, else 1.
is_cloud_path() {
  local p="$1"
  case "$p/" in
    */Library/Mobile\ Documents/*|*/Library/CloudStorage/*) return 0;;
    */OneDrive*/*|*/Dropbox/*|*/Google\ Drive/*|*/GoogleDrive*/*|*/Box/*) return 0;;
  esac
  # Desktop & Documents only count when iCloud syncs them (macOS).
  if [ "$(uname -s)" = Darwin ] && [ -n "${HOME:-}" ]; then
    case "$p/" in
      "$HOME"/Documents/*|"$HOME"/Desktop/*)
        [ -d "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Documents" ] && return 0;;
    esac
  fi
  return 1
}
# is_os_junk <name>: 0 for files the OS creates that do not count as content.
is_os_junk() {
  case "$1" in .DS_Store|._*|Thumbs.db|desktop.ini) return 0;; esac
  return 1
}
# is_local_claude_dir <path>: 0 for a real .claude folder that holds nothing but Claude Code's
# local settings (settings.local.json) and OS junk, e.g. after "don't ask again" in a session
# started inside an empty target. The archive's .gitignore ignores that file, so it doesn't
# count as content.
is_local_claude_dir() {
  local f n
  [ -d "$1" ] && [ ! -L "$1" ] || return 1
  for f in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    n="${f##*/}"
    if [ "$n" = settings.local.json ] && [ -f "$f" ] && [ ! -L "$f" ]; then continue; fi
    is_os_junk "$n" || return 1
  done
  return 0
}

# --- write failures
# _write_fail <path> <captured error text>: never ignore a failed write.
_write_fail() {
  case "$2" in
    *"Operation not permitted"*) die "cannot write $1 (blocked by the Claude Code sandbox?)";;
    *) die "cannot write $1${2:+: $2}";;
  esac
}
# _mkdir_p <dir>
_mkdir_p() {
  local e; e="$(mkdir -p "$1" 2>&1)" || _write_fail "$1" "$e"
}

# make_tmp <archive>: prints a new <archive>/.dvalin/tmp.XXXXXX; the caller sets the trap.
make_tmp() {
  local d e; d="$1/.dvalin"
  _mkdir_p "$d"
  e="$(mktemp -d "$d/tmp.XXXXXX" 2>&1)" || _write_fail "$d" "$e"
  printf '%s\n' "$e"
}

# --- JSON (perl JSON::PP, canonical + pretty)
# json_get <file> <dotted key>: scalar raw; object/array as compact JSON; exit 3 if missing.
json_get() {
  [ -f "$1" ] || return 3
  "$PERL" -MJSON::PP -e '
    my ($file, $key) = @ARGV;
    utf8::decode($key);
    open(my $fh, "<:raw", $file) or exit 1;
    local $/; my $doc = <$fh>; close $fh;
    my $d = eval { JSON::PP->new->utf8->decode($doc) };
    if (!defined $d && $@) { print STDERR "dvalin: error: cannot parse $file\n"; exit 1 }
    for my $k (split /\./, $key) {
      if (ref $d eq "HASH" && exists $d->{$k}) { $d = $d->{$k} }
      elsif (ref $d eq "ARRAY" && $k =~ /^\d+$/ && $k < @$d) { $d = $d->[$k] }
      else { exit 3 }
    }
    my $out;
    if (ref $d) { $out = JSON::PP->new->utf8->canonical->encode($d) }
    elsif (!defined $d) { $out = "null" }
    elsif (JSON::PP::is_bool($d)) { $out = $d ? "true" : "false" }
    else { $out = "$d"; utf8::encode($out) }
    print $out, "\n";
  ' "$1" "$2"
}

# json_set <file> <dotted key> <json-encoded value>: atomic write (temp + mv), creates the file.
json_set() {
  local file="$1" key="$2" val="$3" out e rc=0 tmp
  out="$("$PERL" -MJSON::PP -e '
    my ($file, $key, $val) = @ARGV;
    utf8::decode($key);
    my $d = {};
    if (-e $file) {
      open(my $fh, "<:raw", $file) or do { print STDERR "cannot read $file\n"; exit 1 };
      local $/; my $doc = <$fh>; close $fh;
      if ($doc =~ /\S/) {
        $d = eval { JSON::PP->new->utf8->decode($doc) };
        if (ref $d ne "HASH") { print STDERR "cannot parse $file\n"; exit 1 }
      }
    }
    my $v = eval { JSON::PP->new->utf8->allow_nonref->decode($val) };
    if ($@) { print STDERR "invalid JSON value for $key\n"; exit 2 }
    my @k = split /\./, $key; my $last = pop @k; my $c = $d;
    my @seen;
    for my $k (@k) {
      push @seen, $k;
      # Intended: a null (or missing) intermediate becomes {}. Setup relies on it: it saves
      # init.printer.manual null, then init.printer.manual.build_volume for a manual printer.
      $c->{$k} = {} if !defined $c->{$k};
      if (ref $c->{$k} ne "HASH") { my $p = join(".", @seen); utf8::encode($p); print STDERR "dvalin: error: $p is not an object\n"; exit 7 }
      $c = $c->{$k};
    }
    $c->{$last} = $v;
    print JSON::PP->new->utf8->canonical->pretty->encode($d);
  ' "$file" "$key" "$val")" || rc=$?
  [ "$rc" -ne 7 ] || exit 2
  [ "$rc" -eq 0 ] || die "json_set $key in $file failed (invalid JSON value or unreadable/invalid file)"
  _mkdir_p "$(dirname "$file")"
  tmp="$file.tmp.$$"
  e="$({ printf '%s\n' "$out" > "$tmp"; } 2>&1)" || { rm -f "$tmp" 2>/dev/null; _write_fail "$file" "$e"; }
  e="$(mv -f "$tmp" "$file" 2>&1)" || { rm -f "$tmp" 2>/dev/null; _write_fail "$file" "$e"; }
}

# json_str [chomp]: reads stdin, prints it as one JSON string literal (bytes kept, UTF-8 passes through).
# With "chomp", exactly one trailing newline (\n or \r\n) is removed first. Value never touches a shell or perl code.
json_str() {
  "$PERL" -MJSON::PP -e '
    local $/; binmode(STDIN); my $s = <STDIN>; $s = "" if !defined $s;
    if ($ARGV[0] eq "chomp") { $s =~ s/\r?\n\z// }
    binmode(STDOUT);
    print JSON::PP->new->allow_nonref->encode($s);
  ' "${1:-}"
}
# json_valid <json text>: 0 if it parses (any JSON value), else 1.
json_valid() {
  "$PERL" -MJSON::PP -e 'eval { JSON::PP->new->utf8->allow_nonref->decode($ARGV[0]); 1 } or exit 1' "$1"
}
