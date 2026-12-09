#!/usr/bin/env bash
# Coverage check for openspec/changes/hearth-reflection.
# Usage: bash checks/coverage.sh [coverage.tsv] [change-dir]
# Compares coverage.tsv with the five source TSVs in run/coverage and resolves every mapped_to value.
set -euo pipefail
export LC_ALL=C
here="$(cd "$(dirname "$0")/.." && pwd)"
cov="${1:-$here/coverage.tsv}"
chg="${2:-$here}"
src_dir="${COVERAGE_SRC_DIR:-/home/charl/code/selune-cells-bevy/run/coverage}"
hrt_manifest="${HRT_MANIFEST:-$here/../selune-bevy-port/requirements.json}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "${tmp:?}"' EXIT
for c in bevy_reflect bevy_world_serialization bevy_scene bevy_remote bevy_settings; do
  tail -n +2 "$src_dir/$c.tsv" | awk -F'\t' -v c="$c" 'NF>=3 {print c"\t"$1"\t"$2"\t"$3}'
done | sort > "$tmp/src"
tail -n +2 "$cov" | awk -F'\t' 'NF>=4 {print $1"\t"$2"\t"$3"\t"$4}' | sort > "$tmp/cov"
# ids that may be referenced
grep -o '"id": "HRF-[0-9]*"' "$chg/requirements.json" | grep -o 'HRF-[0-9]*' | sort -u > "$tmp/ids"
if [ -f "$hrt_manifest" ]; then grep -o '"id": "HRT-[0-9]*"' "$hrt_manifest" | grep -o 'HRT-[0-9]*' | sort -u >> "$tmp/ids"; fi
grep -o '^| EXC-HRF-[0-9]*' "$chg/proposal.md" | grep -o 'EXC-HRF-[0-9]*' | sort -u >> "$tmp/ids" || true
sort -u -o "$tmp/ids" "$tmp/ids"
missing=$(comm -23 "$tmp/src" "$tmp/cov" | wc -l)
extra=$(comm -13 "$tmp/src" "$tmp/cov" | wc -l)
rows=$(wc -l < "$tmp/cov")
src_rows=$(wc -l < "$tmp/src")
tail -n +2 "$cov" | awk -F'\t' '{print $5}' > "$tmp/targets"
empty=$(awk '$0=="" || $0=="UNMAPPED"' "$tmp/targets" | wc -l)
bad=$(awk -v idf="$tmp/ids" 'BEGIN{while((getline l < idf)>0) ok[l]=1}
  /^NOT-API:./ {next}
  { if (!($0 in ok)) n++ } END{print n+0}' "$tmp/targets")
unmapped=$((missing + empty))
printf 'source_rows=%s coverage_rows=%s unmapped=%s extra=%s unresolved_ids=%s\n' "$src_rows" "$rows" "$unmapped" "$extra" "$bad"
awk '{k=$0; if (k ~ /^NOT-API:/) k="NOT-API"; else if (k ~ /^HRF-/) k="HRF"; else if (k ~ /^HRT-/) k="HRT"; else if (k ~ /^EXC-HRF-/) k="EXC-HRF"; else k="other"; n[k]++} END{for (k in n) printf "by_kind %s=%d\n", k, n[k]}' "$tmp/targets" | sort
comm -23 "$tmp/src" "$tmp/cov" | head -5 | sed 's/^/missing: /'
if [ "$unmapped" -ne 0 ] || [ "$extra" -ne 0 ] || [ "$bad" -ne 0 ]; then exit 1; fi
