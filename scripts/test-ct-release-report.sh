#!/usr/bin/env bash
# Work only in a disposable repository. No receipt or ledger edits in the source.
set -euo pipefail
cd "$(dirname "$0")/.."
report=$PWD/scripts/ct-release-report.mjs
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
dir=openspec/changes/selune-ecdsa
receipt=$dir/receipts/ecdsa-native-ct-receipt.json
mapfile -t sources < <(jq -r '.digest_provenance.canonical_source_files[]' "$receipt")
git archive HEAD toolchain.lock "$dir" "${sources[@]}" | tar -xf - -C "$tmp"
cd "$tmp"
git init -qb master
git add .
git commit -qm 'Release provenance fixture'
node "$report" | jq -e '.status=="open" and (.receipts|length)==4 and all(.receipts[];
 .integrity.result=="match" and .checks.source.result=="match" and .checks.binary.result=="unknown")'
old=$(sha256sum "$receipt" | cut -d' ' -f1)
lock=$(sha256sum toolchain.lock | cut -d' ' -f1)
moonc=$(sed -n 's/^moonc = "\(.*\)"/\1/p' toolchain.lock)
jq --arg tc "moonc=$moonc;clang=23.1.3;tc:sha256:$lock" '.tuple.toolchain_version=$tc' "$receipt" >temp.json
mv temp.json "$receipt"
new=$(sha256sum "$receipt" | cut -d' ' -f1)
sed -i "s/$old/$new/g" "$dir/obligations.mars"
git add .
git commit -qm 'Refresh one fixture receipt'
jq '{aarch64:.tuple.binary_digest}' "$receipt" >independent.json
node "$report" --harness-digests independent.json | jq -e '
  .status=="open" and [.receipts[].classification]==["current","historical","historical","historical"]'
printf '\n' >>toolchain.lock
git add toolchain.lock
git commit -qm 'Change lock bytes only'
node "$report" --harness-digests independent.json | jq -e 'all(.receipts[]; .classification=="historical")'
