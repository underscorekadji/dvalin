#!/usr/bin/env bash
# bump-version.sh <patch|minor|major> [plugin.json]
# Raises one part of the SemVer "version" in plugin.json in place, resets the
# lower parts, and prints the new version. Only the version string changes;
# the rest of the file keeps its bytes. Used by .github/workflows/release.yml.
# Exit: 0 ok, 1 error (file or version), 2 usage.
set -u
case "${1:-}" in patch|minor|major) ;; *) echo "usage: bump-version.sh <patch|minor|major> [plugin.json]" >&2; exit 2;; esac
part="$1"
file="${2:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/.claude-plugin/plugin.json}"
[ -f "$file" ] || { echo "bump-version: no such file: $file" >&2; exit 1; }
if [ -x /usr/bin/perl ]; then PERL=/usr/bin/perl; else PERL=perl; fi

PART="$part" "$PERL" -MJSON::PP -e '
  my $f = $ARGV[0];
  open my $in, "<:raw", $f or die "bump-version: cannot read $f\n";
  my $text = do { local $/; <$in> }; close $in;
  my $n = () = $text =~ /"version"\s*:/g;
  $n == 1 or die "bump-version: expected exactly one \"version\" field in $f, found $n\n";
  $text =~ /"version"\s*:\s*"([^"]*)"/ or die "bump-version: \"version\" in $f is not a string\n";
  my $old = $1;
  my ($ma, $mi, $pa) = $old =~ /\A(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z/
    or die "bump-version: version \"$old\" in $f is not MAJOR.MINOR.PATCH\n";
  my $p = $ENV{PART};
  my $new = $p eq "major" ? ($ma + 1) . ".0.0"
          : $p eq "minor" ? "$ma." . ($mi + 1) . ".0"
          :                 "$ma.$mi." . ($pa + 1);
  $text =~ s/("version"\s*:\s*")[^"]*(")/$1$new$2/;
  my $check = eval { JSON::PP->new->decode($text) };
  ($check && ($check->{version} // "") eq $new) or die "bump-version: result does not parse as JSON with version $new\n";
  open my $out, ">:raw", "$f.tmp" or die "bump-version: cannot write $f.tmp\n";
  print {$out} $text; close $out or die "bump-version: cannot write $f.tmp\n";
  rename "$f.tmp", $f or die "bump-version: cannot replace $f\n";
  print "$new\n";
' "$file" || exit 1
