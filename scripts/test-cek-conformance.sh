#!/usr/bin/env bash
# Check that malformed or incomplete expectations cannot satisfy the corpus gate.
set -euo pipefail
runner=${1:?specify the native conformance executable}
fixture=$(mktemp -d)
trap 'rm -rf "${fixture:?}"' EXIT
reject() {
  if "$runner" --tests "$fixture" --strict-budget --require "${@:2}" >"$fixture/result" 2>&1; then
    cat "$fixture/result" >&2
    exit 1
  fi
  grep -F -- "$1" "$fixture/result" || { cat "$fixture/result" >&2; exit 1; }
}
printf '(program 1.0.0 (con integer 4))\n' > "$fixture/check.uplc"
cp "$fixture/check.uplc" "$fixture/check.uplc.expected"
reject 'MISSING BUDGET'
printf '({cpu: 12\n| mem: 34})\n' > "$fixture/check.budget.expected"
reject 'BUDGET MISMATCH'
printf 'evaluation failure garbage\n' > "$fixture/check.uplc.expected"
reject 'cannot read the expectation'
printf 'evaluation failure\n' > "$fixture/check.uplc.expected"
printf '(program 1.3.0 (error))\n' > "$fixture/check.uplc"
reject 'admission error instead of evaluation failure'
printf '(program 1.0.0 (error))\n' > "$fixture/check.uplc"
"$runner" --tests "$fixture" --strict-budget --require
cp "$fixture/check.uplc.expected" "$fixture/check.flat.expected"
reject 'failed to read .flat' --with-flat
