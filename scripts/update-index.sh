#!/usr/bin/env bash
set -euo pipefail
_src="${BASH_SOURCE[0]}"; case "$_src" in *\\*) _src="$(cygpath -u "$_src")";; esac
DVALIN_ROOT="$(cd "$(dirname "$_src")/.." && pwd)"
. "$DVALIN_ROOT/scripts/lib.sh"

# update-index.sh [--root R] add <slug> <YYYY-MM-DD>   (title on stdin)
# update-index.sh [--root R] check
# Exit: 0 ok, 1 error, 2 usage/bad title, 3 no archive, 4 README markers broken.
usage() { echo "usage: update-index.sh [--root R] add <slug> <YYYY-MM-DD> | check   (title on stdin for add)" >&2; exit 2; }

root=""
if [ "${1:-}" = "--root" ]; then
  [ $# -ge 2 ] || usage
  root="$(real_dir "$2")" || { echo "dvalin: error: archive folder not found: $2. Run /dvalin:setup." >&2; exit 3; }
  shift 2
fi
[ $# -ge 1 ] || usage
verb="$1"; shift
case "$verb" in
  add) [ $# -eq 2 ] || usage
       slug="$1"; date_s="$2"
       case "$slug" in ""|*[!abcdefghijklmnopqrstuvwxyz0123456789-]*|-*|*-|*--*) echo "dvalin: error: invalid slug '$slug'" >&2; exit 2;; esac
       case "$date_s" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) echo "dvalin: error: date must be YYYY-MM-DD: '$date_s'" >&2; exit 2;; esac;;
  check) [ $# -eq 0 ] || usage;;
  *) usage;;
esac

if [ -z "$root" ]; then
  root="$(bash "$DVALIN_ROOT/scripts/resolve-root.sh")" || exit $?
  root="$(real_dir "$root")" || exit 3
fi
readme="$root/README.md"
[ -f "$readme" ] || refuse "$readme not found; cannot update the project index"

tmp="$readme.tmp.$$"
trap 'rm -f "$tmp"' EXIT
# Markers are matched after stripping a trailing CR; the row uses the file's own line ending.
VERB="$verb" SLUG="${slug:-}" DATE_S="${date_s:-}" "$PERL" -e '
use strict; use warnings;
my ($readme, $tmp) = @ARGV;
my $verb = $ENV{VERB};
my $title;
if ($verb eq "add") {
  local $/; binmode(STDIN); $title = <STDIN>; $title = "" unless defined $title;
  $title =~ s/\r?\n\z//;
  if ($title !~ /\S/ || $title =~ /[\r\n]/) { print STDERR "dvalin: error: title must be one non-empty line\n"; exit 2 }
}
open(my $in, "<:raw", $readme) or do { print STDERR "dvalin: error: cannot read $readme: $!\n"; exit 1 };
my @lines = <$in>; close $in;
my ($s, $e, $ns, $ne) = (-1, -1, 0, 0);
for my $i (0 .. $#lines) {
  (my $l = $lines[$i]) =~ s/\r?\n\z//;
  if    ($l eq "<!-- project-index:start -->") { $ns++; $s = $i }
  elsif ($l eq "<!-- project-index:end -->")   { $ne++; $e = $i }
}
if ($ns != 1 || $ne != 1) { print STDERR "dvalin: error: README.md must contain each project-index marker exactly once (found $ns start, $ne end); fix it by hand\n"; exit 4 }
if ($s > $e) { print STDERR "dvalin: error: the project-index start marker must come before the end marker in README.md\n"; exit 4 }
exit 0 if $verb eq "check";
my $eol = $lines[$s] =~ /\r\n\z/ ? "\r\n" : "\n";
$lines[$e] .= $eol if $lines[$e] !~ /\n\z/;
(my $t = $title) =~ s/\|/\\|/g; $t =~ s/\]/\\]/g; $t =~ s/\[/\\[/g;
my $row = "| [$t](projects/$ENV{SLUG}/) | $ENV{DATE_S} |$eol";
splice(@lines, $e, 0, $row);
open(my $out, ">:raw", $tmp) or do { print STDERR "dvalin: error: cannot write $readme: $!\n"; exit 1 };
print $out @lines or do { print STDERR "dvalin: error: cannot write $readme: $!\n"; exit 1 };
close $out or do { print STDERR "dvalin: error: cannot write $readme: $!\n"; exit 1 };
' "$readme" "$tmp" || { rc=$?; rm -f "$tmp"; exit "$rc"; }
if [ "$verb" = add ]; then
  if [ ! -f "$tmp" ]; then die "internal error: no temp file"; fi
  # keep the README's mode. GNU stat (Git Bash, Linux) first: it reads "-f %Lp" as a file-system
  # query and prints junk instead of failing. Only an octal mode ever reaches chmod.
  m="$(stat -c %a "$readme" 2>/dev/null)" || m=""
  case "$m" in [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) ;; *) m="$(stat -f %Lp "$readme" 2>/dev/null)" || m="";; esac
  case "$m" in [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) chmod "$m" "$tmp" 2>/dev/null || true;; esac
  e="$(mv -f "$tmp" "$readme" 2>&1)" || _write_fail "$readme" "$e"
fi
