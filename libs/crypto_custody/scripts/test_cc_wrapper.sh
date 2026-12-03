#!/bin/sh
# Test-only C compiler wrapper for `MOON_CC_WRAPPER` (`B-20`).
# Injects `-DSELUNE_CUSTODY_TEST_HOOKS` ONLY when compiling MoonBit test artifacts
# (`-o` under `*/test/*`). Production builds (`*/build/*`) are ALWAYS compiled
# with `-DSELUNE_RELEASE_BUILD` and NEVER define `SELUNE_CUSTODY_TEST_HOOKS`.
set -eu

out=""
prev=""
for a in "$@"; do
  if [ "$prev" = "-o" ]; then
    out="$a"
    break
  fi
  prev="$a"
done

case "$out" in
  */test/*)
    exec "$@" -DSELUNE_CUSTODY_TEST_HOOKS
    ;;
  *)
    exec "$@" -DSELUNE_RELEASE_BUILD
    ;;
esac
