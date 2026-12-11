#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$here/../.." && pwd)"
moon_suite="$repo/examples/oracles/ecdsa/bench/mbt"
lean_bin="$here/.lake/build/bin/secp256k1-verify-ref"
moon_bin="$moon_suite/_build/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"
out="${1:-${TMPDIR:-/tmp}/selune-fast-secp256k1-verify.json}"
count="${2:-1000}"
if [[ ! "$count" =~ ^[1-9][0-9]*$ ]]; then
  echo "Verification count must be a positive decimal integer" >&2
  exit 1
fi

(cd "$here" && lake build fixed-field9-check secp256k1-verify-ref)
(cd "$moon_suite" && moon build native_runner --release --target native --deny-warn)
"$here/.lake/build/bin/fixed-field9-check" check
ECDSA_VERIFY_DIFFERENTIAL=1 ECDSA_VERIFY_COUNT=200 "$lean_bin"

lean_valid="$(ECDSA_VERIFY_IMPL=fe9wnaf5mixedg7 ECDSA_VERIFY_COUNT="$count" "$lean_bin")"
native_valid="$("$moon_bin" --core-verify-k1 "$count")"
moon_valid="$("$moon_bin" --portable-core-verify-k1 "$count")"
lean_invalid="$(ECDSA_VERIFY_IMPL=fe9wnaf5mixedg7 ECDSA_VERIFY_TAMPERED=1 "$lean_bin")"
native_invalid="$("$moon_bin" --core-verify-k1 1 tampered)"
moon_invalid="$("$moon_bin" --portable-core-verify-k1 1 tampered)"
if [[ "$lean_valid" != "$count" || "$native_valid" != "$count" ||
      "$moon_valid" != "$count" || "$lean_invalid" != 0 ||
      "$native_invalid" != 0 || "$moon_invalid" != 0 ]]; then
  echo "Pinned verification mismatch: Lean=$lean_valid Native=$native_valid Portable=$moon_valid LeanTampered=$lean_invalid NativeTampered=$native_invalid PortableTampered=$moon_invalid" >&2
  exit 1
fi

# Run each command through sh with fixed command strings; the paths and
# count reach that shell as quoted environment variables, never as code.
export LEAN_BIN="$lean_bin" MOON_BIN="$moon_bin" BENCH_COUNT="$count"
hyperfine --shell=sh --warmup 3 --runs 25 --export-json "$out" \
  'env ECDSA_VERIFY_IMPL=fe9wnaf5mixedg7 ECDSA_VERIFY_COUNT="$BENCH_COUNT" "$LEAN_BIN"' \
  '"$MOON_BIN" --core-verify-k1 "$BENCH_COUNT"' \
  '"$MOON_BIN" --portable-core-verify-k1 "$BENCH_COUNT"'
