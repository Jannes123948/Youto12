#!/bin/sh
# Builds Youto12/Assets.xcassets/solver.dataset/solver.js from the yt-dlp/ejs solver (public domain),
# lowered to Safari 12 syntax so JavaScriptCore on iOS 12 can run it. Runs in CI before the Xcode build.
set -e
cd "$(dirname "$0")/../.."
OUT=Youto12/Assets.xcassets/solver.dataset
mkdir -p "$OUT"
TMP="${RUNNER_TEMP:-/tmp}/solver.in.js"
{
  cat tools/solver/prelude.js; echo
  cat tools/solver/lib.min.js; echo
  echo 'var meriyah = lib.meriyah, astring = lib.astring;'
  cat tools/solver/core.min.js; echo
} > "$TMP"
npx --yes esbuild@0.24.2 "$TMP" --target=safari12 --charset=utf8 --log-level=warning --outfile="$OUT/solver.js"
ls -l "$OUT/solver.js"
