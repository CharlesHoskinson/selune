#!/usr/bin/env bash
set -euo pipefail
dir=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$dir/../../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
cp "$dir"/{Lamp.lean,obligations.mars} "$scratch/"
ledger="$scratch/obligations.mars"
run() { "$root/bin/selune" mars status "$ledger" --audit --json; }
run > "$scratch/positive.json"
jq -e '.check_ok and .release_ready and .by_scope.implementation.proved == 1 and .closure.unconditional == ["ToggleTwice"]' "$scratch/positive.json" >/dev/null
sed -i '/code_pin /d' "$ledger"
run > "$scratch/missing.json" || test "$?" = 1
jq -e '.check_ok and (.release_ready | not) and .by_scope.implementation.proved == 0 and .closure.owed == ["ToggleTwice"]' "$scratch/missing.json" >/dev/null
cp "$dir/obligations.mars" "$ledger"
sed -i 's/symbol "Lamp.toggle"/symbol "Lamp.twice"/' "$ledger"
if run > "$scratch/wrong.json"; then exit 1; fi
grep -q 'must be executable' "$scratch/wrong.json"
