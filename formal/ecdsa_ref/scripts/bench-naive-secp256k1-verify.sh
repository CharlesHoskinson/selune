#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$here/../.." && pwd)"
moon_suite="$repo/examples/oracles/ecdsa/bench/mbt"
lean_bin="$here/.lake/build/bin/secp256k1-verify-ref"
moon_bin="$moon_suite/_build/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"
count="${2:-10}"
if [[ ! "$count" =~ ^[1-9][0-9]*$ ]]; then
  echo "Verification count must be a positive decimal integer" >&2
  exit 1
fi

(cd "$here" && lake build secp256k1-verify-ref)
(cd "$moon_suite" && moon build native_runner --release --target native --deny-warn)

lean_result="$(ECDSA_VERIFY_COUNT="$count" ECDSA_VERIFY_IMPL=euclid "$lean_bin")"
moon_result="$("$moon_bin" --naive-verify-k1 "$count")"
lean_invalid="$(ECDSA_VERIFY_IMPL=euclid ECDSA_VERIFY_TAMPERED=1 "$lean_bin")"
moon_invalid="$("$moon_bin" --naive-verify-k1 1 tampered)"
if [[ "$lean_result" != "$count" || "$moon_result" != "$count" ||
      "$lean_invalid" != "0" || "$moon_invalid" != "0" ]]; then
  echo "Naive verifier mismatch: Lean=$lean_result MoonBit=$moon_result LeanInvalid=$lean_invalid MoonBitInvalid=$moon_invalid" >&2
  exit 1
fi

echo "Both BigInt affine references accepted $count valid signatures and rejected the tampered digest."
# Run each command through sh with fixed command strings; the paths and
# count reach that shell as quoted environment variables, never as code.
export LEAN_BIN="$lean_bin" MOON_BIN="$moon_bin" BENCH_COUNT="$count"
hyperfine --shell=sh --env "ECDSA_VERIFY_COUNT=$count" --warmup 3 --runs 25 \
  --export-json "${1:-${TMPDIR:-/tmp}/selune-naive-secp256k1-verify.json}" \
  'env ECDSA_VERIFY_IMPL=euclid "$LEAN_BIN"' \
  '"$MOON_BIN" --naive-verify-k1 "$BENCH_COUNT"'
