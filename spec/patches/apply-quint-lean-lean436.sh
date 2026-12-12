#!/bin/sh
# Applies spec/patches/quint-lean-lean436.patch to the quint-lean package that Lake
# puts in spec/.lake/packages/quint-lean. Pure POSIX sh + git + sha256sum.
#
# Why: the pinned Quint Lean embedding (quint-co/quint 8f5ca049, lean/) declares
# Lean 4.35.0. Veil tag v4.36.0 scopes its instances for sets and maps to
# `namespace Veil`, so the embedding does not find them on Lean 4.36.0. No Quint
# revision declares Lean 4.36.0 yet. The patch opens that scope in three places
# and enables one fallback instance; it adds no instance body, axiom or sorry.
# Remove this script and the patch when the pinned Quint revision builds on the
# pinned Lean without them.
#
# Usage: run after Lake has fetched the packages and before `lake build`:
#   (cd spec && ./patches/apply-quint-lean-lean436.sh && lake build)
# The script changes nothing when the patch is already applied.
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
SPEC_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
PATCH="$SCRIPT_DIR/quint-lean-lean436.patch"
PKG="$SPEC_DIR/.lake/packages/quint-lean"
WANT_REV="8f5ca049111972f3cb64e7b4e5c18e71275b4dd3"
WANT_SHA="be67b8f4dbefed86532e50c2dd4f675713829d179275efc31adb24136637b56d"

fail() {
  echo "[apply-quint-lean-lean436] ERROR: $1" >&2
  exit 1
}

if command -v sha256sum >/dev/null 2>&1; then
  GOT_SHA="$(sha256sum "$PATCH" | awk '{print $1}')"
elif command -v shasum >/dev/null 2>&1; then
  GOT_SHA="$(shasum -a 256 "$PATCH" | awk '{print $1}')"
else
  fail "neither sha256sum nor shasum found on PATH"
fi
[ "$GOT_SHA" = "$WANT_SHA" ] || fail "patch sha256 is $GOT_SHA, expected $WANT_SHA"

# Lake fetches the packages of the manifest when it loads the workspace.
if [ ! -d "$PKG/.git" ]; then
  (cd "$SPEC_DIR" && lake env true) || fail "Lake could not fetch the packages"
fi
[ -d "$PKG/.git" ] || fail "package directory not found: $PKG"

GOT_REV="$(git -C "$PKG" rev-parse HEAD)"
[ "$GOT_REV" = "$WANT_REV" ] || fail "quint-lean is at $GOT_REV, expected $WANT_REV"

if git -C "$PKG" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
  echo "[apply-quint-lean-lean436] already applied"
  exit 0
fi
git -C "$PKG" apply --check "$PATCH" || fail "patch does not apply to $GOT_REV"
git -C "$PKG" apply "$PATCH"
echo "[apply-quint-lean-lean436] applied to $GOT_REV"
