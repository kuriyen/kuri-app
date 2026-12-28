#!/usr/bin/env bash
# Puts the fonts Flutter falls back on beside a build, each as
# tools/fallback-fonts.sha256 has it:
#
#   tools/fallback-fonts.sh BUILD
#
# They are fetched from Google once, into FONT_CACHE, which may be read-only
# if it has them all. A build that names a font the list lacks, or no longer
# names one it has, fails, and so does a font with other bytes, whether it was
# just fetched or is in FONT_CACHE. It needs the GNU tools (sha256sum,
# cp --parents).
#
# After a change of Flutter's version, or to take a font Google has changed:
#
#   tools/fallback-fonts.sh --write BUILD
#
# fetches every font the build names anew, not from FONT_CACHE, and writes the
# list. Its difference is what to look at in the pull request.
#
# With PUB_OFFLINE set the fonts come only from FONT_CACHE, and one that it
# lacks fails the build.
set -euo pipefail
write=
if [ "${1-}" = --write ]; then
  write=1
  shift
fi
out=$(cd "${1:?which build?}" && pwd)
cache=$(realpath -m -- "${FONT_CACHE:-${CARGO_TARGET_DIR:-$(dirname "$0")/../target}/flutter-fallback-fonts}")
cd "$(dirname "$0")"
sums=fallback-fonts.sha256
export LC_ALL=C

named=$(grep -o -E '"[a-z0-9]+/v[0-9]+/[^"]+\.woff2"' "$out/main.dart.js" | tr -d '"' | sort -u || true)
count=$(grep -c . <<<"$named" || true)
if [ "$count" -lt 100 ]; then
  echo "only $count fallback fonts named in main.dart.js: has Flutter changed how it names them?" >&2
  exit 1
fi

# Fetches the fonts named on stdin into $new, a directory made for them.
fetch() {
  local wanted
  mkdir -p "$cache"
  new=$(mktemp -d "$cache/new.XXXXXX")
  trap 'rm -r "$new"' EXIT
  wanted=$(while read -r font; do
    printf 'url = "https://fonts.gstatic.com/s/%s"\noutput = "%s"\n' "$font" "$new/$font"
  done)
  curl --proto '=https' --tlsv1.2 -fsS --retry 3 --create-dirs --parallel \
    --parallel-max 16 --config - <<<"$wanted"
}

if [ -n "$write" ]; then
  fetch <<<"$named"
  while read -r font; do
    if [ "$(head -c 4 "$new/$font" | tr -d '\0')" != wOF2 ]; then
      echo "what came for $font is not a font" >&2
      exit 1
    fi
  done <<<"$named"
  (cd "$new" && xargs -d '\n' sha256sum) <<<"$named" >"$new/sums"
  mv "$new/sums" "$sums"
  echo "$count fallback fonts in tools/$sums"
  exit
fi

# sha256sum writes 64 digits and 2 spaces before each name.
listed=$(cut -c67- "$sums" | sort)
if [ "$named" != "$listed" ]; then
  echo "the fallback fonts this build names are not those in tools/$sums (< the list, > the build):" >&2
  diff <(echo "$listed") <(echo "$named") | grep '^[<>]' >&2 || true
  echo "if Flutter was changed: tools/fallback-fonts.sh --write BUILD" >&2
  exit 1
fi

lack=$(while read -r font; do [ -e "$cache/$font" ] || echo "$font"; done <<<"$named")
if [ -n "$lack" ] && [ -n "${PUB_OFFLINE:-}" ]; then
  printf 'offline, and %s lacks these fonts: the prepared environment does not have them; a person adds them to the base and prepares from that\n%s\n' \
    "$cache" "$lack" >&2
  exit 1
fi
if [ -n "$lack" ]; then
  fetch <<<"$lack"
  # What is wrong never comes under its own name.
  if ! wrong=$(cd "$new" && awk 'NR == FNR { lack[$0]; next } substr($0, 67) in lack' \
    <(echo "$lack") "$OLDPWD/$sums" | sha256sum -c --quiet 2>&1); then
    printf 'fetched, but not as tools/%s has it:\n%s\n' "$sums" "$wrong" >&2
    exit 1
  fi
  while read -r font; do
    mkdir -p "$(dirname "$cache/$font")"
    mv "$new/$font" "$cache/$font"
  done <<<"$lack"
fi

mkdir -p "$out/fonts"
(cd "$cache" && xargs -d '\n' cp --no-preserve=mode --parents -t "$out/fonts") <<<"$named"
# What is served is what is checked.
if ! wrong=$(cd "$out/fonts" && sha256sum -c --quiet 2>&1 <"$OLDPWD/$sums"); then
  printf 'in %s, but not as tools/%s has it (delete it there to fetch it again):\n%s\n' "$cache" "$sums" "$wrong" >&2
  exit 1
fi
echo "$count fallback fonts in $out/fonts"
