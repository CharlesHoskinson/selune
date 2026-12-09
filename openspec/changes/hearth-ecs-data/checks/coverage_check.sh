#!/usr/bin/env bash
# Coverage check for openspec/changes/hearth-ecs-data (W2-01-ECS-DATA).
# Usage: bash checks/coverage_check.sh [CHANGE_DIR] [COVERAGE_TSV]
# Compares coverage.tsv with the run coverage denominator, row for row as a multiset of
# (crate, kind, name, source), and checks that every mapped_to value names a requirement in
# requirements.json, a Wave 1 HRT id, an exception row of proposal.md, or NOT-API with a reason.
# Exit 0 only when unmapped, extra and invalid counts are all zero.
set -euo pipefail
export LC_ALL=C
CHANGE="${1:-openspec/changes/hearth-ecs-data}"
COV="${2:-$CHANGE/coverage.tsv}"
SRC_DIR="${COVERAGE_SRC_DIR:-/home/charl/code/selune-cells-bevy/run/coverage}"
HRT_MANIFEST="${HRT_MANIFEST:-openspec/changes/selune-bevy-port/requirements.json}"
TMP="$(mktemp -d)"
trap 'rm -r "${TMP:?}"' EXIT
# 1. denominator: rows of the owned crates; bevy_ecs without the paths owned by W2-02.
for c in bevy_ecs bevy_ptr bevy_utils bevy_platform bevy_derive bevy_macro_utils; do
  awk -F'\t' -v c="$c" 'NR>1 && NF>=3 {
    if (c=="bevy_ecs") { p=$3; sub(/:[0-9]+$/,"",p); sub(/^crates\/bevy_ecs\//,"",p);
      if (p ~ /^src\/(query|system|schedule|change_detection|observer|event|message|error)\// ||
          p ~ /^src\/(intern|label|batching|never)\.rs$/ ||
          p ~ /^src\/world\/(command_queue|deferred_world)\.rs$/) next }
    print c "\t" $1 "\t" $2 "\t" $3 }' "$SRC_DIR/$c.tsv"
done | sort > "$TMP/expected"
awk -F'\t' 'NR>1 && NF>=5 { print $1 "\t" $2 "\t" $3 "\t" $4 }' "$COV" | sort > "$TMP/actual"
unmapped=$(comm -23 "$TMP/expected" "$TMP/actual" | wc -l)
extra=$(comm -13 "$TMP/expected" "$TMP/actual" | wc -l)
# 2. valid ids
grep -o '"id": *"HEA-[0-9]*"' "$CHANGE/requirements.json" | grep -o 'HEA-[0-9]*' | sort -u > "$TMP/hea"
grep -o '"id": *"HRT-[0-9]*"' "$HRT_MANIFEST" | grep -o 'HRT-[0-9]*' | sort -u > "$TMP/hrt"
grep -o '^| EXC-HEA-[0-9]*' "$CHANGE/proposal.md" | grep -o 'EXC-HEA-[0-9]*' | sort -u > "$TMP/exc"
cat "$TMP/hea" "$TMP/hrt" "$TMP/exc" > "$TMP/valid"
awk -F'\t' 'NR>1 && NF>=5 { print $5 }' "$COV" > "$TMP/mapped"
invalid=$(awk 'NR==FNR { ok[$0]=1; next }
  /^NOT-API:./ { next }
  !($0 in ok) { n++ } END { print n+0 }' "$TMP/valid" "$TMP/mapped")
empty=$(awk -F'\t' 'NR>1 && (NF<5 || $5=="") { n++ } END { print n+0 }' "$COV")
rows=$(wc -l < "$TMP/expected")
printf 'rows=%s unmapped=%s extra=%s invalid=%s empty=%s\n' "$rows" "$unmapped" "$extra" "$invalid" "$empty"
awk '{ k=$0; if (k ~ /^NOT-API:/) k="NOT-API"; else if (k ~ /^HRT-/) k="HRT"; else if (k ~ /^EXC-HEA-/) k="EXC"; else if (k ~ /^HEA-/) k="HEA"; else k="OTHER"; c[k]++ }
  END { for (k in c) printf "by_kind %s=%d\n", k, c[k] }' "$TMP/mapped" | sort
comm -23 "$TMP/expected" "$TMP/actual" | head -5 | sed 's/^/unmapped: /'
comm -13 "$TMP/expected" "$TMP/actual" | head -5 | sed 's/^/extra: /'
[ "$unmapped" -eq 0 ] && [ "$extra" -eq 0 ] && [ "$invalid" -eq 0 ] && [ "$empty" -eq 0 ]
