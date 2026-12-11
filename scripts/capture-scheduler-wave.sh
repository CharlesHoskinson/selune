#!/usr/bin/env bash
# Build two independent candidate commits, then let the queue choose the batch operations.
set -euo pipefail
if [[ $# != 2 || ( $2 != clean && $2 != bisect ) ]]; then
  echo 'Usage: selune sim capture-wave clean|bisect' >&2
  exit 2
fi
runner=$1
mode=$2
lab=$(mktemp -d)
trap 'rm -rf "${lab:?}"' EXIT
repo="$lab/repo"
mkdir -p "$repo" "$lab/worktrees"
export GIT_NO_LAZY_FETCH=1
git -C "$repo" init -q -b master
git -C "$repo" config user.name 'Charles Hoskinson'
git -C "$repo" config user.email 'charles.hoskinson@gmail.com'
printf 'name = "selune/scheduler_capture"\nversion = "0.1.0"\n' > "$repo/moon.mod"
touch "$repo/moon.pkg"
printf 'pub fn baseline() -> Int { 1 }\n' > "$repo/base.mbt"
git -C "$repo" add .
git -C "$repo" commit -qm 'Initialize scheduler capture'
commits=()
for member in 1 2; do
  git -C "$repo" checkout -q --detach master
  symbol="candidate_$member"
  if [[ $mode == bisect ]]; then symbol=duplicate_symbol; fi
  printf 'pub fn %s() -> Int { %s }\n' "$symbol" "$member" > "$repo/member_$member.mbt"
  git -C "$repo" add "member_$member.mbt"
  git -C "$repo" commit -qm "Add candidate $member"
  commits+=("$(git -C "$repo" rev-parse HEAD)")
done
git -C "$repo" checkout -q master
# Bind the compiler and build driver used by the Git adapter to this capture.
toolchain=$(for tool in moon moonc; do sha256sum < "$(command -v "$tool")"; done | sha256sum | cut -d' ' -f1)
"$runner" capture-git "$repo" "$lab/worktrees" "${commits[@]}" "tc:sha256:$toolchain" "$(moon version)"
