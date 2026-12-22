#!/usr/bin/env bash
# Read-only command selection for tracked changes and new source files.
set -euo pipefail
cd "$(dirname "$0")/.."
base=$(git rev-parse --verify --end-of-options "${1:-HEAD}^{commit}")
if (($# > 1)); then echo 'Usage: selune checklist [BASE]' >&2; exit 2; fi
doctor=$(./bin/selune doctor --json) || [[ -n $doctor ]]
jq -e '.tiers.tier0.ready|type=="boolean"' <<<"$doctor" >/dev/null
show() {
  local status
  status=$(jq -r --arg t "tier$1" '.tiers[$t].state' <<<"$doctor")
  printf '[Tier %s, %s] %s\n' "$1" "$status" "$2"
}
show 0 'git diff --check'
show 1 "./bin/selune warden gate --since $base"
show 1 './bin/selune hygiene'
changes=$(mktemp)
trap 'rm -f "${changes:?}"' EXIT
git diff --no-renames --name-only -z "$base" -- >"$changes"
git ls-files -z --others --exclude-standard >>"$changes"
declare -a modules=()
formal=false
docs=false
while IFS= read -r -d '' file; do
  if [[ $file =~ ^libs/([a-zA-Z0-9_-]+)/ ]]; then modules+=("${BASH_REMATCH[1]}"); fi
  case "$file" in
    *.md|llm-wiki/*) docs=true ;;
    *.lean|*.mbtp|*.qnt|*.mars|*/proofs/*) formal=true ;;
  esac
done <"$changes"
while read -r mod; do
  [[ -n $mod ]] || continue
  show 1 "./bin/selune test $mod"
  if [[ $mod == silverfire_mt ]]; then
    show 0 './bin/selune test --portable silverfire_mt'
  fi
done < <(printf '%s\n' "${modules[@]}" | LC_ALL=C sort -u)
if $docs; then show 1 './bin/selune wiki lint && ./bin/selune wiki sim lint'; fi
if $formal; then show 2 './bin/selune formal verify --help  # select the relevant manifest and receipt'; fi
