#!/usr/bin/env bash
# A library is of one version in all of this tree: otherwise a package is
# tested with one and built into a page with another. Each package has a lock
# file of its own, which tools/check-apps.sh reads and a shell elsewhere that
# takes the package alone relies on; so they are compared here.
#
#   tools/check-locks.sh
#
# To bring one in line, in the directory it names: flutter pub upgrade LIBRARY
set -euo pipefail
cd "$(dirname "$0")/.."

locks=$(git ls-files '*pubspec.lock')
[ -n "$locks" ] || { echo 'no lock file was found to check' >&2; exit 1; }
# Library, then its version and, for one taken from git, its commit.
each=$(awk '/^  [a-z0-9_]+:$/ { name = $1; at = "" }
  /^      resolved-ref:/ { at = " at " $2 }
  /^    version:/ { print name, $2 at }' $locks | sort -u)
twice=$(cut -d' ' -f1 <<<"$each" | uniq -d)
for name in $twice; do
  echo "${name%:} is locked at more than one version:" >&2
  for lock in $locks; do
    awk -v name="$name" '/^  [a-z0-9_]+:$/ { on = $1 == name; at = "" }
      on && /^      resolved-ref:/ { at = " at " $2 }
      on && /^    version:/ { print "  " FILENAME ": " $2 at }' "$lock" >&2
  done
done
[ -z "$twice" ] || exit 1
echo "$(wc -l <<<"$locks") lock files agree on $(wc -l <<<"$each") libraries"
