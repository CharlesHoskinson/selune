#!/usr/bin/env bash
# Exercise real collection. Filtering all collection failures would hide genuine project errors.
set -euo pipefail
bin=$(realpath "${1:?path to native Warden}")
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/project/openspec/changes/example" "$tmp/product/libs/warden"
printf '%s\n' 'mars 1.0' 'module Missing version 0.1.0' 'lean-import Missing from "gone.lean" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' > "$tmp/project/openspec/changes/example/obligations.mars"
for scope in project all crypto; do
  "$bin" tick --root "$tmp/project" --scope "$scope" --json > "$tmp/$scope.json"
  jq -e --arg mode "$scope" '
    [.findings[].id] as $ids |
    (.scope==$mode) and
    ($ids|index("WD-RCPT-001")!=null) and
    ($ids|index("WD-MARS-001")!=null) and
    (($ids|index("WD-BOUNDARY-001")!=null)==($mode!="project")) and
    (($ids|index("WD-COLLECT-002")!=null)==($mode!="project"))
  ' "$tmp/$scope.json" > /dev/null || { jq '[.findings[].id]' "$tmp/$scope.json"; exit 1; }
done
reject_root() {
  if "$bin" tick --scope=project "$@" --json > "$tmp/refuse"; then exit 1; else test "$?" -eq 2; fi
  grep -q 'ERROR: --scope project' "$tmp/refuse"
}
reject_root
reject_root --root "$tmp/product"
echo 'project, all, crypto, missing root and Selune root checked'
