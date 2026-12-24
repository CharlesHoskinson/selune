#!/usr/bin/env bash
# Exercise each module from its own directory so moon discovers its workspace.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(awk -F'"' '/^x = "/ { print $2 }' toolchain.lock)
checksum=$(awk -F'"' '/^x_checksum = "/ { print $2 }' toolchain.lock)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $checksum =~ ^[a-f0-9]{64}$ ]]
grep -Fxq "version = \"$version\"" vendor/moonbitlang_x/moon.mod
core=$(awk -F'"' '/^core = "/ { print $2 }' toolchain.lock)
node - "$version" "$checksum" "$core" <<'JS'
const adapter = require('./plugins/library-adapters/moonbitlang-x.adapter.json')
const core = require('./plugins/library-adapters/moonbit-core.adapter.json')
const [, , version, checksum, sdk] = process.argv
if (adapter.library_version_pin !== version || adapter.checksum_pin !== 'sha256:' + checksum) {
  throw new Error('The moonbitlang/x adapter disagrees with toolchain.lock')
}
if (!sdk || core.library_version_pin !== sdk) {
  throw new Error('The moonbitlang/core adapter disagrees with toolchain.lock')
}
JS
count=0
while IFS= read -r -d '' manifest; do
  if grep -F 'moonbitlang/x@' "$manifest" | grep -Fv "\"moonbitlang/x@$version\""; then
    echo "Unexpected moonbitlang/x version in $manifest" >&2
    exit 1
  fi
  echo "Checking $manifest"
  moon -C "$(dirname "$manifest")" check --frozen --deny-warn --no-mbti
  ((count += 1))
done < <(git ls-files -z -- moon.mod '*/moon.mod')
((count > 0))
echo "Checked $count MoonBit modules"
