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

lean_result="$(ECDSA_VERIFY_COUNT="$count" "$lean_bin")"
moon_result="$("$moon_bin" --core-verify-k1 "$count")"
if [[ "$lean_result" != "$count" || "$moon_result" != "$lean_result" ]]; then
  echo "Pinned secp256k1 verification mismatch: Lean=$lean_result MoonBit=$moon_result" >&2
  exit 1
fi
lean_invalid="$(ECDSA_VERIFY_TAMPERED=1 "$lean_bin")"
moon_invalid="$("$moon_bin" --core-verify-k1 1 tampered)"
if [[ "$lean_invalid" != "0" || "$moon_invalid" != "0" ]]; then
  echo "Tampered secp256k1 digest unexpectedly accepted: Lean=$lean_invalid MoonBit=$moon_invalid" >&2
  exit 1
fi

echo "Both native executables accepted $count valid signatures and rejected the tampered digest."
hyperfine --env "ECDSA_VERIFY_COUNT=$count" --warmup 3 --runs 25 --export-json "${1:-/tmp/selune-secp256k1-core-verify.json}" "$lean_bin" "$moon_bin --core-verify-k1 $count"
