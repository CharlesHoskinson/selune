#!/bin/sh
# Test-only C compiler wrapper for `MOON_CC_WRAPPER` (`B-20`, `SFC-026`).
# Injects `-DSELUNE_CUSTODY_TEST_HOOKS` ONLY when compiling non-release MoonBit
# debug test artifacts (`-o` anchored strictly to `_build/*/debug/test/`).
# Release mode (`SELUNE_RELEASE_BUILD`, `-DSELUNE_RELEASE_BUILD`, or `/release/`
# in any argument/output path) NEVER injects `-DSELUNE_CUSTODY_TEST_HOOKS`.
set -eu

out=""
prev=""
is_release=0
has_release_def=0

if [ -n "${SELUNE_RELEASE_BUILD:-}" ] && [ "${SELUNE_RELEASE_BUILD}" != "0" ]; then
  is_release=1
fi

for a in "$@"; do
  if [ "$prev" = "-o" ]; then
    out="$a"
    prev=""
  else
    case "$a" in
      -o)
        prev="-o"
        ;;
      -o*)
        out="${a#-o}"
        ;;
    esac
  fi

  case "$a" in
    -DSELUNE_RELEASE_BUILD|-DSELUNE_RELEASE_BUILD=1)
      is_release=1
      has_release_def=1
      ;;
    -DSELUNE_RELEASE_BUILD=0)
      ;;
    -DSELUNE_RELEASE_BUILD=*)
      is_release=1
      has_release_def=1
      ;;
    */release/*|release/*)
      is_release=1
      ;;
  esac
done

case "$out" in
  */release/*|release/*)
    is_release=1
    ;;
esac

if [ "$is_release" -eq 1 ]; then
  if [ "$has_release_def" -eq 1 ]; then
    exec "$@"
  else
    exec "$@" -DSELUNE_RELEASE_BUILD
  fi
fi

case "$out" in
  */_build/*/debug/test/*|_build/*/debug/test/*)
    exec "$@" -DSELUNE_CUSTODY_TEST_HOOKS
    ;;
  *)
    if [ "$has_release_def" -eq 1 ]; then
      exec "$@"
    else
      exec "$@" -DSELUNE_RELEASE_BUILD
    fi
    ;;
esac
