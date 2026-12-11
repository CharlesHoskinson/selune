#!/usr/bin/env bash
set -euo pipefail
dir=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$dir/../../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
cp "$dir"/{Lamp.lean,obligations.mars} "$scratch/"
ledger="$scratch/obligations.mars"
if [[ -n "${MARS_BIN:-}" ]]; then mars=("$MARS_BIN"); else mars=("$root/bin/selune" mars); fi
run() { "${mars[@]}" status "$ledger" --audit --json; }
run > "$scratch/positive.json"
jq -e '.row_closures.ToggleTwice == "implementation-proved" and .check_ok and .release_ready and .by_scope.implementation.proved == 1 and .closure.unconditional == ["ToggleTwice"]' "$scratch/positive.json" >/dev/null
sed -i '/code_pin /d' "$ledger"
run > "$scratch/missing.json" || test "$?" = 1
jq -e '.check_ok and (.release_ready | not) and .by_scope.implementation.proved == 0 and .row_closures.ToggleTwice == "owed"' "$scratch/missing.json" >/dev/null
cp "$dir/obligations.mars" "$ledger"
sed -i 's/symbol "Lamp.toggle"/symbol "Lamp.twice"/' "$ledger"
if run > "$scratch/wrong.json"; then exit 1; fi
grep -q 'must be executable' "$scratch/wrong.json"

sed -i '/scope implementation/d' "$ledger"
run > "$scratch/implicit.json" || test "$?" = 1
jq -e '.check_ok and (.release_ready | not) and .row_closures.ToggleTwice == "owed"' "$scratch/implicit.json" >/dev/null

# A noncomputable target and a reflexive result hidden by an alias fail the kernel audit.
for variant in noncomputable alias; do
  cp "$dir"/{Lamp.lean,obligations.mars} "$scratch/"
  if [[ "$variant" == noncomputable ]]; then
    sed -i 's/^def toggle/noncomputable def toggle/' "$scratch/Lamp.lean"
    diagnostic='safe Lean implementation'
  else
    sed -i '/^theorem twice/i def copy := toggle' "$scratch/Lamp.lean"
    sed -i 's/toggle (toggle s) = s := by cases s <;> rfl/toggle s = copy s := rfl/' "$scratch/Lamp.lean"
    sed -i 's/Lamp.toggle (Lamp.toggle s) = s/Lamp.toggle s = Lamp.copy s/' "$ledger"
    diagnostic='reflexive conclusion'
  fi
  digest=$(sha256sum "$scratch/Lamp.lean" | cut -d' ' -f1)
  sed -i -E "s/sha256 \"[0-9a-f]{64}\"/sha256 \"$digest\"/g" "$ledger"
  if run > "$scratch/rejected.json"; then exit 1; fi
  grep -q "$diagnostic" "$scratch/rejected.json" || { cat "$scratch/rejected.json" >&2; exit 1; }
done

# The shipped escrow example proves a mathematical decrease on Nat.
escrow="$root/mars-next/examples/token_escrow"
cp "$escrow/EscrowFacts.lean" "$scratch/"
awk '/^mars / {print "mars 1.1"; next} /^module / || /^lean-import / {print; next}
     /^(trust |constants |requirement Debit:)/ {keep=1}
     keep && !/^  covers / {print}
     /^end$/ {keep=0}' "$escrow/obligations.mars" > "$ledger"
run > "$scratch/escrow.json" || test "$?" = 1
jq -e '.check_ok and (.release_ready | not) and .by_scope.implementation.proved == 0 and .closure.owed == ["Debit"]' "$scratch/escrow.json" >/dev/null
