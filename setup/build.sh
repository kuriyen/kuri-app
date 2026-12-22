#!/usr/bin/env bash
# Builds this page into setup/build/web, which is what to serve: see
# tools/build-page.sh.
exec "$(dirname "$0")/../tools/build-page.sh" "$(dirname "$0")" "$@"
