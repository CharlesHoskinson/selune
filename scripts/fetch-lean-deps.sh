#!/bin/sh
# Fetch every Lake dependency of a Selune Lake project as a full clone at the
# revision locked in its lake-manifest.json, before any `lake build`.
#
# Why: Lake 4.36 fetches a new dependency as a partial clone
# (remote.origin.partialclonefilter tree:0). The fleet forbids lazy fetches
# (GIT_NO_LAZY_FETCH=1), and a partial checkout then fails. This script makes
# the fetch explicit and full, so `lake build` finds every package already at
# its locked revision and fetches nothing itself.
#
# Usage:
#   scripts/fetch-lean-deps.sh [spec|formal/ecdsa_ref|<project-dir>] ...
# With no argument it fetches both Lake projects (spec and formal/ecdsa_ref).
# The script is idempotent: a package already at its locked revision with no
# partial-clone filter is left alone. A package left by Lake as a partial
# clone has the filter removed and is refetched in full.
# Requires: git, jq, sha256sum (for the quint-lean patch check in spec/).
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

fail() {
  echo "[fetch-lean-deps] ERROR: $1" >&2
  exit 1
}

command -v git >/dev/null 2>&1 || fail "git not found on PATH"
command -v jq >/dev/null 2>&1 || fail "jq not found on PATH (needed to read lake-manifest.json)"

fetch_project() {
  proj="$1"
  case "$proj" in
    /*) proj_dir="$proj" ;;
    *) proj_dir="$ROOT/$proj" ;;
  esac
  manifest="$proj_dir/lake-manifest.json"
  [ -f "$manifest" ] || fail "lake-manifest.json not found: $manifest"
  packages_dir="$proj_dir/.lake/packages"
  mkdir -p "$packages_dir"

  # One "name<TAB>url<TAB>rev" line per package. Lake stores «quint-lean»
  # under .lake/packages/quint-lean, so strip the guillemets from the name.
  pkg_list="$(jq -r '.packages[] | [(.name | gsub("[«»]"; "")), .url, .rev] | @tsv' "$manifest")"
  [ -n "$pkg_list" ] || fail "no packages in $manifest"

  printf '%s\n' "$pkg_list" | while IFS="$(printf '\t')" read -r name url rev; do
    [ -n "$name" ] || continue
    dest="$packages_dir/$name"
    if [ -d "$dest/.git" ]; then
      # Drop any partial-clone state Lake left behind, then confirm the rev.
      git -C "$dest" config --unset remote.origin.partialclonefilter 2>/dev/null || true
      git -C "$dest" config --unset remote.origin.promisor 2>/dev/null || true
      head_rev="$(git -C "$dest" rev-parse HEAD 2>/dev/null || true)"
      if [ "$head_rev" = "$rev" ]; then
        echo "[fetch-lean-deps] $name already at $rev (full clone)"
        continue
      fi
      echo "[fetch-lean-deps] $name at ${head_rev:-unknown}, fetching $rev in full"
      GIT_NO_LAZY_FETCH=1 git -C "$dest" fetch --no-filter origin "$rev" \
        || fail "full fetch failed for $name ($url@$rev)"
      GIT_NO_LAZY_FETCH=1 git -C "$dest" checkout --detach "$rev" \
        || fail "checkout failed for $name at $rev"
    else
      echo "[fetch-lean-deps] cloning $name in full from $url at $rev"
      GIT_NO_LAZY_FETCH=1 git clone --no-checkout "$url" "$dest" \
        || fail "full clone failed for $name ($url)"
      git -C "$dest" config --unset remote.origin.partialclonefilter 2>/dev/null || true
      git -C "$dest" config --unset remote.origin.promisor 2>/dev/null || true
      GIT_NO_LAZY_FETCH=1 git -C "$dest" checkout --detach "$rev" \
        || fail "checkout failed for $name at $rev"
    fi
    got_rev="$(git -C "$dest" rev-parse HEAD)"
    [ "$got_rev" = "$rev" ] || fail "$name is at $got_rev, expected $rev"
    # A partial clone must never survive this script.
    if git -C "$dest" config --get remote.origin.partialclonefilter >/dev/null 2>&1; then
      fail "$name still carries a partialclonefilter after fetch"
    fi
  done
  echo "[fetch-lean-deps] $proj_dir: all packages at their locked revisions"
}

if [ $# -eq 0 ]; then
  set -- spec formal/ecdsa_ref
fi
for proj in "$@"; do
  fetch_project "$proj"
done
