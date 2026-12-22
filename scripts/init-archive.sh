#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# init-archive.sh <target>   (JSON document on stdin) -> prints the archive's mixed path.
# Exit: 0 ok, 1 error, 2 usage/invalid document, 4 target not empty.

[ $# -eq 1 ] && [ -n "$1" ] || { echo "usage: init-archive.sh <target>  (JSON document on stdin)" >&2; exit 2; }
target="$(to_posix "$1")"
while [ "${#target}" -gt 1 ] && [ "${target%/}" != "$target" ]; do target="${target%/}"; done

git lfs version >/dev/null 2>&1 || die "git lfs is not available; install Git LFS first (macOS: brew install git-lfs)"
git --version >/dev/null 2>&1 || die "git is not available"

# --- the target must be absent or empty (OS junk and a local-settings-only .claude allowed);
# nothing is written before this passes
if [ -e "$target" ] || [ -L "$target" ]; then
  [ -d "$target" ] || refuse "$target exists and is not a folder"
  entries="$(ls -A "$target")" || die "cannot read $target"
  if [ -n "$entries" ]; then
    while IFS= read -r name; do
      is_os_junk "$name" && continue
      # a .claude folder with only Claude Code's local settings counts as empty (the archive ignores it)
      if [ "$name" = .claude ] && is_local_claude_dir "$target/.claude"; then continue; fi
      refuse "$target is not empty (found '$name'); choose an empty folder"
    done <<EOT
$entries
EOT
  fi
fi

# --- one perl pass: validate stdin, resolve the model, render into a staging dir next to the target
res="$("$PERL" -MJSON::PP -MFile::Temp=tempdir -MFile::Path=make_path -e '
use strict; use warnings;
my ($target, $tdir) = @ARGV;
sub usage_fail { print STDERR "dvalin: error: $_[0]\n"; exit 2 }
sub wfail {
  my ($path, $err) = @_; $err =~ s/\s+at \S+ line \d+.*//s; $err =~ s/\n.*//s;
  if ($err =~ /Operation not permitted/) { print STDERR "dvalin: error: cannot write $path (blocked by the Claude Code sandbox?)\n" }
  else { print STDERR "dvalin: error: cannot write $path" . ($err ne "" ? ": $err" : "") . "\n" }
  exit 1;
}
sub slurp { my ($f) = @_; open(my $fh, "<:raw", $f) or wfail($f, "$!"); local $/; my $c = <$fh>; close $fh; utf8::decode($c); $c }

local $/; binmode(STDIN); my $raw = <STDIN>; $raw = "" unless defined $raw;
my $d = eval { JSON::PP->new->utf8->decode($raw) };
usage_fail("invalid JSON on stdin") if !defined $d;
usage_fail("stdin must be a JSON object") unless ref $d eq "HASH";

sub is_str { my $v = shift; defined $v && !ref $v && !JSON::PP::is_bool($v) }
sub is_bool { JSON::PP::is_bool($_[0]) }
my $exp = $d->{experience};
usage_fail("experience must be beginner, some or confident") unless is_str($exp) && $exp =~ /\A(?:beginner|some|confident)\z/;
my %mod = (index => 1, remote => 0, bambu_slicer => 1);
if (exists $d->{modules}) {
  usage_fail("modules must be an object") unless ref $d->{modules} eq "HASH";
  for my $k (keys %{$d->{modules}}) {
    usage_fail("unknown module $k") unless exists $mod{$k};
    usage_fail("modules.$k must be true or false") unless is_bool($d->{modules}{$k});
    $mod{$k} = $d->{modules}{$k} ? 1 : 0;
  }
}
my $id = $d->{git_identity};
if (defined $id) {
  usage_fail("git_identity must be null or {name,email}") unless ref $id eq "HASH" && is_str($id->{name}) && is_str($id->{email}) && length $id->{name} && length $id->{email};
  usage_fail("git_identity must not contain line breaks") if $id->{name} =~ /[\r\n]/ || $id->{email} =~ /[\r\n]/;
}
my $p = $d->{printer};
usage_fail("printer must be an object") unless ref $p eq "HASH";
usage_fail("printer.model is required") unless is_str($p->{model}) && $p->{model} =~ /\S/;
for my $k (qw(nozzle nozzle_type plate ams)) {
  usage_fail("printer.$k must be a string") if exists $p->{$k} && !(is_str($p->{$k}) || (defined $p->{$k} && !ref $p->{$k} && $k eq "nozzle"));
}
my $man = $p->{manual};
if (defined $man) {
  usage_fail("printer.manual must be null or an object") unless ref $man eq "HASH";
  for my $k (qw(build_volume enclosure ams)) { usage_fail("printer.manual.$k must be a string") unless is_str($man->{$k}) && length $man->{$k} }
  usage_fail("printer.manual.enclosure must be enclosed or open") unless $man->{enclosure} =~ /\A(?:enclosed|open)\z/;
  usage_fail("printer.manual.nozzles is required") unless defined $man->{nozzles} && !ref $man->{nozzles} && !is_bool($man->{nozzles}) && length $man->{nozzles};
}
my $mats = exists $p->{materials} ? $p->{materials} : [];
usage_fail("printer.materials must be an array") unless ref $mats eq "ARRAY";
for my $m (@$mats) {
  usage_fail("each material needs string brand, type and colour") unless ref $m eq "HASH" && is_str($m->{brand}) && is_str($m->{type}) && is_str($m->{colour});
}

# --- model table (case-insensitive on the model column)
my %row;
{
  my $tsv = slurp("$tdir/printer-models.tsv"); my $first = 1;
  for my $line (split /\r?\n/, $tsv) {
    next if $line !~ /\S/;
    if ($first) { $first = 0; next }
    my @f = split /\t/, $line, -1;
    next unless @f >= 7;
    $row{lc $f[0]} ||= { model => $f[0], vol => $f[1], encl => $f[2], noz => $f[3], stock => $f[4], ams => $f[5], date => $f[6] };
  }
}
my $r = $row{lc do { (my $m = $p->{model}) =~ s/^\s+|\s+$//g; $m }};
my %v;   # table / manual derived values, each tagged
my $src;
if (defined $man) {
  %v = (vol => $man->{build_volume}, encl => $man->{enclosure}, noz => $man->{nozzles}, stock => "unknown", ams => $man->{ams});
  $src = "manual entry";
} elsif ($r) {
  %v = (vol => $r->{vol}, encl => $r->{encl}, noz => $r->{noz}, stock => $r->{stock}, ams => $r->{ams});
  $src = $r->{date};
} else {
  usage_fail("unknown printer model \"" . $p->{model} . "\"; provide printer.manual (build_volume, enclosure, nozzles, ams)");
}
my $model = (defined $man || !$r) ? $p->{model} : $r->{model};

sub cell { my $s = defined $_[0] ? $_[0] : ""; $s =~ s/\r\n|\r|\n/ /g; $s =~ s/\|/\\|/g; $s =~ s/^\s+|\s+$//g; $s }
my $amsname = defined $p->{ams} ? $p->{ams} : "";
my %val = (
  MODEL => cell($model), BUILD_VOLUME => cell($v{vol}) . " (verify)", ENCLOSURE => cell($v{encl}) . " (verify)",
  NOZZLES => cell($v{noz}) . " (verify)", STOCK_NOZZLE => cell($v{stock}) . " (verify)",
  DEFAULT_AMS => cell($v{ams}) . " (verify)",
  NOZZLE => cell($p->{nozzle}), NOZZLE_TYPE => cell($p->{nozzle_type}), PLATE => cell($p->{plate}),
  AMS => cell($amsname), SOURCE_DATE => cell($src),
);
my $rows = join "", map { "| " . join(" | ", map { cell($_) } @{$_}{qw(brand type colour)}) . " | |\n" } @$mats;
my $notes = "";
if    ($amsname eq "AMS 2 Pro") { $notes = "- Can dry filament; printing from the AMS pauses while it dries **(verify)**\n" }
elsif ($amsname eq "AMS HT")    { $notes = "- Has its own heater for drying filament **(verify)**\n" }
elsif ($amsname eq "AMS lite" || $amsname eq "AMS") { $notes = "- Flexible filaments (TPU) bypass the AMS: use the external spool **(verify)**\n" }

sub render {
  my ($t) = @_;
  my %b = (MATERIALS_ROWS => $rows, AMS_NOTES => $notes);   # block values: end in a newline or are empty
  $t =~ s/\{\{([A-Z_]+)\}\}(\n?)/exists $b{$1} ? $b{$1} : exists $val{$1} ? $val{$1} . $2 : $&/ge;
  $t;
}

# --- everything valid: create parents and the staging dir
my $parent = $target =~ m{^(.*)/[^/]*$} ? ($1 eq "" ? "/" : $1) : ".";
unless (-d $parent) {
  make_path($parent, { error => \my $err });
  if ($err && @$err) { my ($f, $m) = %{$err->[0]}; wfail($f || $parent, $m) }
}
my $stg = eval { tempdir(".dvalin-init.XXXXXX", DIR => $parent) };
wfail($parent, $@) unless defined $stg;
my $ok = eval {
  chmod(0777 & ~umask, $stg) or die "$!";
  my $put = sub {
    my ($rel, $content) = @_; my $f = "$stg/$rel";
    if ($rel =~ m{^(.*)/}) { make_path("$stg/$1") }
    open(my $fh, ">:raw", $f) or die "$f: $!\n";
    utf8::encode($content); print $fh $content or die "$f: $!\n"; close $fh or die "$f: $!\n";
  };
  my $a = "$tdir/archive";
  $put->(".gitattributes", slurp("$a/gitattributes.tmpl"));
  $put->(".gitignore", slurp("$a/gitignore.tmpl"));
  $put->("CLAUDE.md", slurp("$a/CLAUDE.md"));
  $put->("README.md", slurp($mod{index} ? "$a/README.md" : "$a/README-noindex.md"));
  $put->("docs/printer.md", render(slurp("$tdir/printer.md")));
  $put->("projects/.gitkeep", "");
  my $dj = { schema => 1 + 0, created => do { my @t = localtime; sprintf("%04d-%02d-%02d", $t[5]+1900, $t[4]+1, $t[3]) },
             experience => $exp,
             modules => { map { $_ => ($mod{$_} ? JSON::PP::true : JSON::PP::false) } keys %mod } };
  $put->("dvalin.json", JSON::PP->new->canonical->pretty->encode($dj));
  1;
};
if (!$ok) { my $e = $@; require File::Path; File::Path::remove_tree($stg); wfail($stg, $e) }
my ($in, $ie) = defined $id ? ($id->{name}, $id->{email}) : ("", ""); utf8::encode($in); utf8::encode($ie);
print $stg, "\n", $in, "\n", $ie, "\n";
' "$target" "$DVALIN_ROOT/templates")" || exit $?
stg="$(printf "%s\n" "$res" | sed -n 1p)"
id_name="$(printf "%s\n" "$res" | sed -n 2p)"; id_email="$(printf "%s\n" "$res" | sed -n 3p)"
[ -n "$stg" ] && [ -d "$stg" ] || die "staging failed"
trap 'rm -rf "$stg"' EXIT
NL='
'
# --- git repo with LFS rules in place (inside staging, .git is not path dependent); no commit
g() { local o; o="$(git -C "$stg" "$@" 2>&1)" || die "git $* failed: $o"; }
g init -q
g config core.precomposeunicode true
if [ -n "$id_name" ]; then
  g config --local user.name "$id_name"
  g config --local user.email "$id_email"
fi
g lfs install --local >/dev/null

# --- placement is the last step: the staging dir already holds the finished repo
if [ -d "$target" ]; then
  moved=""
  set +e
  fail=""
  for p in "$stg"/* "$stg"/.[!.]* "$stg"/..?*; do
    [ -e "$p" ] || [ -L "$p" ] || continue
    n="${p##*/}"
    e="$(mv "$p" "$target/" 2>&1)" || { fail="$e"; break; }
    moved="$moved${moved:+$NL}$n"
  done
  if [ -n "$fail" ]; then
    # roll back: put what was moved back, so the target holds only its original content
    while IFS= read -r n; do [ -n "$n" ] && mv "$target/$n" "$stg/" 2>/dev/null; done <<EOT
$moved
EOT
    set -e
    _write_fail "$target" "$fail"
  fi
  set -e
  rm -rf "$stg"
else
  e="$(mv "$stg" "$target" 2>&1)" || _write_fail "$target" "$e"
fi
trap - EXIT
git -C "$target" rev-parse --git-dir >/dev/null 2>&1 || die "$target was placed but is not a git repository"
[ -f "$target/.git/hooks/pre-push" ] || die "git lfs hooks missing in $target/.git/hooks"
to_mixed "$(real_dir "$target")"
