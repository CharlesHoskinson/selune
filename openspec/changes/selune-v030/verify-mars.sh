#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mars=${MARS1_BIN:-mars1}
sha256sum --check --quiet --strict verification/inputs.sha256
expected=$(jq -er '.requirements | length' requirements.json)
diff -u \
  <(jq -r '.requirements[] | .id + "\t" + .statement' requirements.json | LC_ALL=C sort) \
  <(awk '
    /^### Requirement: / { id = $3; next }
    id && NF { print id "\t" $0; id = "" }
  ' specs/*/spec.md | LC_ALL=C sort)
"$mars" check obligations.mars --fresh "$@"
"$mars" coverage obligations.mars --fresh --json | jq -er --argjson expected "$expected" '
  select(.ok and .total_sources == $expected and .covered_sources == .total_sources
    and .uncovered_sources == [] and .stale_sources == [])
  | "MARS source coverage \(.covered_sources)/\(.total_sources)"
'
