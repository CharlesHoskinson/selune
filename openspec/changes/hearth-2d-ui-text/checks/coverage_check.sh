#!/usr/bin/env bash
# Coverage check for openspec/changes/hearth-2d-ui-text.
# Usage: bash checks/coverage_check.sh [coverage.tsv] [change-dir]
# Compares coverage.tsv with the source TSVs of the ten owned crates (multiset of crate,kind,name,source),
# resolves every mapped_to id against requirements.json, the Wave 1 HRT manifest and the proposal.md
# exception table, and prints counts. Exit 0 only when unmapped=0, extra=0 and unknown_ids=0.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")/.." && pwd)
cov=${1:-$here/coverage.tsv}
chg=${2:-$here}
src_dir=${COVERAGE_DIR:-/home/charl/code/selune-cells-bevy/run/coverage}
hrt=${HRT_MANIFEST:-$here/../selune-bevy-port/requirements.json}
crates="bevy_sprite bevy_sprite_render bevy_text bevy_ui bevy_ui_render bevy_ui_widgets bevy_feathers bevy_input_focus bevy_picking bevy_a11y"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/hui-cov.XXXXXX")
trap 'rm -rf -- "${tmp:?}"' EXIT
for c in $crates; do awk -v c="$c" -F'\t' 'NR>1 && NF>=3 {print c"\t"$1"\t"$2"\t"$3}' "$src_dir/$c.tsv"; done | sort > "$tmp/src"
awk -F'\t' 'NR>1 && NF>=5 {print $1"\t"$2"\t"$3"\t"$4}' "$cov" | sort > "$tmp/cov"
grep -o '"id": "HUI-[0-9]*"' "$chg/requirements.json" | sed 's/.*"\(HUI-[0-9]*\)"/\1/' > "$tmp/ids"
grep -o '"id": "HRT-[0-9]*"' "$hrt" | sed 's/.*"\(HRT-[0-9]*\)"/\1/' >> "$tmp/ids"
grep -o '^| EXC-HUI-[0-9]* ' "$chg/proposal.md" | sed 's/^| \(EXC-HUI-[0-9]*\) /\1/' >> "$tmp/ids" || true
unmapped=$(comm -23 "$tmp/src" "$tmp/cov" | wc -l)
extra=$(comm -13 "$tmp/src" "$tmp/cov" | wc -l)
unknown=$(awk -F'\t' 'NR==FNR {ok[$1]=1; next} FNR>1 && NF>=5 { m=$5; if (m ~ /^NOT-API:./) next; if (!(m in ok)) print m }' "$tmp/ids" "$cov" | sort -u)
nunknown=$(printf '%s' "$unknown" | grep -c . || true)
rows=$(awk 'NR>1 && NF' "$cov" | wc -l)
echo "rows=$rows source_rows=$(wc -l < "$tmp/src") unmapped=$unmapped extra=$extra unknown_ids=$nunknown"
comm -23 "$tmp/src" "$tmp/cov" | head -20 | sed 's/^/UNMAPPED\t/'
comm -13 "$tmp/src" "$tmp/cov" | head -20 | sed 's/^/EXTRA\t/'
printf '%s\n' "$unknown" | grep . | head -20 | sed 's/^/UNKNOWN\t/' || true
awk -F'\t' 'NR>1 && NF>=5 { m=$5; k = (m ~ /^HUI-/) ? "requirement" : (m ~ /^HRT-/) ? "hrt" : (m ~ /^NOT-API:/) ? "not-api" : (m ~ /^EXC-HUI-/) ? "exception" : "other"; n[k]++ } END { for (k in n) print "by_kind " k "=" n[k] }' "$cov" | sort
[ "$unmapped" -eq 0 ] && [ "$extra" -eq 0 ] && [ "$nunknown" -eq 0 ]
