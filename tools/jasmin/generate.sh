#!/usr/bin/env bash
# Run from libs/crypto_jasmin. Publish a complete, reviewable directory only.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
out=${1:?build directory}
compiler=${2:?jasminc}
lock=${3:?toolchain.lock}
arch=$(uname -m)
[[ $arch != arm64 ]] || arch=aarch64
profile="jasminc_binary_sha256_linux_$arch"
pin=$(awk -F'"' -v key="$profile" '$1 == key " = " { print $2; exit }' "$lock")
exe=$(command -v -- "$compiler") || { echo "Missing Jasmin compiler: $compiler" >&2; exit 1; }
exe=$(realpath "$exe")
actual=$(sha256sum "$exe" | awk '{print $1}')
if [[ ! $pin =~ ^[0-9a-f]{64}$ || $actual != "$pin" ]]; then
    echo "Compiler mismatch for $profile (expected $pin, observed $actual)" >&2
    exit 1
fi
tmp=$(mktemp -d "$out/.generating.XXXXXXXX")
trap 'rm -rf "${tmp:?}"' EXIT
bash "$tools/build_manifest.sh" . >"$tmp/inventory.json"
jq -e -f "$tools/validate_targets.jq" "$tmp/inventory.json" >/dev/null
jq -r '.artifacts[] | [.source,.generated_asm,.flags] | @tsv' "$tmp/inventory.json" >"$tmp/targets"
mkdir -p "$tmp/gen/"{aarch64,x86_64}
export LC_ALL=C LANG=C TZ=UTC
export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH=$(jq -er '.repro_closure_v040.canonical_build_env.source_date_epoch' "$tmp/inventory.json")
while IFS=$'\t' read -r src asm flags; do
    read -ra args <<<"$flags"
    "$exe" "${args[@]}" -o "$tmp/$asm" "$src"
    test -s "$tmp/$asm"
    if cmp -s "$tmp/$asm" "$asm"; then
        echo "identical $asm"
    else
        echo "different $asm"
    fi
done <"$tmp/targets"
printf '%s\n' "$actual" >"$tmp/jasminc.sha256"
dest="$out/generated.${tmp##*.}"
mv -T "$tmp" "$dest"
trap - EXIT
echo "Generated assembly for review in $dest"
