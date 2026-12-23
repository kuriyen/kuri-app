#!/usr/bin/env bash
# Builds one of the pages for the web: its native library (crates/kuri-pub-ffi)
# for wasm32-unknown-unknown on the repository's toolchain, the library's glue
# as an ES module, then the Flutter app, with nothing fetched from a CDN at run
# time.
#
#   tools/build-page.sh PAGE [ARGS for cargo...]
#
# PAGE is the page's directory. What it is served from ends up in
# PAGE/build/web.
#
# Flutter draws its own text. For a character its bundled fonts lack it loads
# a fallback font, which by default comes from Google's font CDN; a page
# loads them from its own fonts/ instead (web/flutter_bootstrap.js). This
# script fetches the files the engine names, once, into FONT_CACHE, and copies
# them there: about 35 MB, split so that a browser loads only what it shows.
#
# wasm-bindgen (the CLI) must be the same version as the wasm-bindgen crate in
# Cargo.lock: cargo install wasm-bindgen-cli --version <that version>.
#
# With PUB_OFFLINE set, Dart packages come only from the pub cache, as where a
# home builds its own copy with no way out; cargo reads CARGO_NET_OFFLINE
# itself. The fonts then come only from FONT_CACHE.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: $0 PAGE [ARGS for cargo...]" >&2; exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd)
here=$(cd "$1" && pwd)
shift
target=${CARGO_TARGET_DIR:-$root/target}
fonts=${FONT_CACHE:-$target/flutter-fallback-fonts}

cargo build --release --locked -p kuri-pub-ffi --target wasm32-unknown-unknown \
  --manifest-path "$root/Cargo.toml" "$@"
wasm-bindgen --target web --no-typescript --out-dir "$here/web/pkg" \
  "$target/wasm32-unknown-unknown/release/kuri_pub_ffi.wasm"

# The shared packages' own dependencies too, so that their tests can run.
for package in "$root"/packages/*/ "$here"; do
  (cd "$package" && flutter pub get ${PUB_OFFLINE:+--offline})
done
cd "$here"
# The packages were just got; without --no-pub the build gets them again, and
# asks pub.dev for advisories.
flutter build web --release --no-pub --no-web-resources-cdn --csp

# A page fetches every font of its manifest before its first frame. The kit's
# Chinese faces come off it, and the page loads the one it draws with after,
# its common cut first (packages/kuri_look). The others, 63 MB, are not served
# at all.
(cd "$root/packages/kuri_look" && dart run wabisabi:defer_web_fonts "$here/build/web")
kit=build/web/assets/packages/wabisabi/assets/fonts
rm "$kit"/WabZhengKai*.ttf "$kit"/WabKaiCommon-Medium.ttf "$kit"/WabKai-Medium.ttf
for font in WabKaiCommon-Regular.ttf WabKai-Regular.ttf; do
  [ -s "$kit/$font" ] || { echo "the kit has no $font" >&2; exit 1; }
done
# A font under the Open Font License is served with the licence beside it.
from=$(sed -n '/"name": "wabisabi"/{n;s|.*"rootUri": "file://\([^"]*\)".*|\1|p}' \
  "$root/packages/kuri_look/.dart_tool/package_config.json")
cp "$from"/assets/fonts/OFL-*.txt "$kit/" || { echo "the kit's fonts have no licence text" >&2; exit 1; }

# The fallback fonts this engine names, as paths under Google's /s/.
grep -o -E '"[a-z0-9]+/v[0-9]+/[^"]+\.woff2"' build/web/main.dart.js | tr -d '"' | sort -u \
  > build/fallback-fonts.txt
count=$(wc -l < build/fallback-fonts.txt)
if [ "$count" -lt 100 ]; then
  echo "found only $count fallback fonts in main.dart.js: has Flutter changed how it names them?" >&2
  exit 1
fi
while read -r font; do
  if [ ! -s "$fonts/$font" ]; then
    if [ -n "${PUB_OFFLINE:-}" ]; then
      echo "offline, and $fonts lacks $font: the prepared environment does not have" \
        "this font; a person adds it to the base and prepares from that" >&2
      exit 1
    fi
    mkdir -p "$(dirname "$fonts/$font")"
    curl --proto '=https' --tlsv1.2 -fsS -o "$fonts/$font.part" "https://fonts.gstatic.com/s/$font"
    mv "$fonts/$font.part" "$fonts/$font"
  fi
  mkdir -p "$(dirname "build/web/fonts/$font")"
  cp "$fonts/$font" "build/web/fonts/$font"
done < build/fallback-fonts.txt
echo "$count fallback fonts in build/web/fonts"
