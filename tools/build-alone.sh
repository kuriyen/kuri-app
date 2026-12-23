#!/usr/bin/env bash
# Builds one app as a program of its own for the web, from its example/main.dart:
# the package, the least shell there is (package:kuri_shell/testing.dart) and a
# home that is made up. For a look at its pages, and to see that the package
# needs nothing of the program that lists it.
#
#   tools/build-alone.sh PACKAGE
#
# PACKAGE is a name under packages/. What it is served from ends up in
# packages/PACKAGE/build/alone. It is built in a copy: `flutter create`, which
# makes the page around it, writes more into a package than that.
set -euo pipefail
cd "$(dirname "$0")/.."
package=${1-}
[ -f "packages/$package/example/main.dart" ] || {
  echo "usage: $0 PACKAGE, one of:" packages/*/example >&2
  exit 2
}
copy=$(mktemp -d)
trap 'rm -rf "$copy"' EXIT
tar -c --exclude=build --exclude=.dart_tool packages | tar -x -C "$copy"
out=$PWD/packages/$package/build/alone
cd "$copy/packages/$package"
# The icons are the program's to bring, and here the package is the program.
grep -q '^flutter:' pubspec.yaml || printf '\nflutter:\n' >>pubspec.yaml
grep -q 'uses-material-design:' pubspec.yaml ||
  sed -i 's/^flutter:.*/&\n  uses-material-design: true/' pubspec.yaml
flutter create --platforms web --project-name "$package" . >/dev/null
flutter build web -t example/main.dart --no-web-resources-cdn
mkdir -p "$out"
cp -r build/web/. "$out"
echo "in $out"
