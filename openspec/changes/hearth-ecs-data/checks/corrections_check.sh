#!/usr/bin/env bash
# Row check for openspec/changes/hearth-ecs-data/corrections.tsv (W3-HEA-CORRECT).
# Usage: bash checks/corrections_check.sh [CHANGE_DIR] [CORRECTIONS_TSV]
# Exit 0 only when the file has exactly one row per requirement id of requirements.json and valid columns.
set -euo pipefail
export LC_ALL=C
CHANGE="${1:-openspec/changes/hearth-ecs-data}"
CORR="${2:-$CHANGE/corrections.tsv}"
TMP="$(mktemp -d)"
trap 'rm -r "${TMP:?}"' EXIT
grep -o '"id": *"HEA-[0-9]*"' "$CHANGE/requirements.json" | grep -o 'HEA-[0-9]*' | sort > "$TMP/req"
awk -F'\t' 'NR>1 { print $1 }' "$CORR" | sort > "$TMP/rows"
req=$(wc -l < "$TMP/req"); rows=$(wc -l < "$TMP/rows")
short=$(comm -23 "$TMP/req" "$TMP/rows" | sort -u | wc -l)
extra=$(comm -13 "$TMP/req" "$TMP/rows" | wc -l)
dup=$(uniq -d "$TMP/rows" | wc -l)
bad=$(awk -F'\t' 'NR>1 && (NF!=5 || $2 !~ /^(correct|partial|wrong)$/ || $3 !~ /^(correct|partial|wrong)$/ || $4 !~ /^(none|(statement|scenario|citation|split|merged)(,(statement|scenario|citation|split|merged))*)$/ || length($5)>200) { n++ } END { print n+0 }' "$CORR")
printf 'requirements=%s rows=%s short=%s extra=%s duplicate=%s bad=%s\n' "$req" "$rows" "$short" "$extra" "$dup" "$bad"
comm -23 "$TMP/req" "$TMP/rows" | head -5 | sed 's/^/missing: /'
[ "$short" -eq 0 ] && [ "$extra" -eq 0 ] && [ "$dup" -eq 0 ] && [ "$bad" -eq 0 ] && [ "$req" -eq "$rows" ]
