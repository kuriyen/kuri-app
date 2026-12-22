#!/usr/bin/env bash
# An app reaches its service, the network and the browser through its shell
# alone (packages/kuri_shell/README.md): that is what lets one package run in
# more than one shell. So each package here that is an app, which is each that
# takes kuri_shell but the shell's own kuri_home and kuri_frame, may neither
# depend on a transport, itself or through another package, nor import one.
#
#   tools/check-apps.sh
#
# Reads each package's pubspec.lock, which CI holds to its pubspec.yaml.
set -euo pipefail
cd "$(dirname "$0")/.."

packages='kuri_link|kuri_home|kuri_frame|http|web'
libraries='dart:(io|html|js|js_util|js_interop|js_interop_unsafe|ui_web|ffi)'
wrong=0
apps=0
for package in packages/*/; do
  package=${package%/}
  case $package in packages/kuri_home | packages/kuri_frame) continue ;; esac
  grep -qE '^  kuri_shell:' "$package/pubspec.yaml" || continue
  apps=$((apps + 1))
  if found=$(grep -E "^  ($packages):" "$package/pubspec.lock"); then
    echo "$package depends on" $found >&2
    wrong=1
  fi
  # However it is named: imported, exported, or in place of another file.
  if grep -rnE "['\"]($libraries['\"]|package:($packages)/)" \
    --include='*.dart' "$package/lib" >&2; then
    wrong=1
  fi
done
[ "$apps" -gt 0 ] || { echo 'no app was found to check' >&2; exit 1; }
[ "$wrong" = 0 ] || { echo 'an app goes through its shell' >&2; exit 1; }
echo "$apps checked"
