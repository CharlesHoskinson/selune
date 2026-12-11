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
lean_projective_result="$(ECDSA_VERIFY_COUNT="$count" ECDSA_VERIFY_IMPL=jacobian "$lean_bin")"
lean_joint_result="$(ECDSA_VERIFY_COUNT="$count" ECDSA_VERIFY_IMPL=joint "$lean_bin")"
lean_glv_result="$(ECDSA_VERIFY_COUNT="$count" ECDSA_VERIFY_IMPL=glv "$lean_bin")"
lean_fe9_result="$(ECDSA_VERIFY_COUNT="$count" ECDSA_VERIFY_IMPL=fe9wnaf5mixedg7 "$lean_bin")"
moon_result="$("$moon_bin" --core-verify-k1 "$count")"
naive_result="$("$moon_bin" --naive-verify-k1 "$count")"
portable_result="$("$moon_bin" --portable-core-verify-k1 "$count")"
if [[ "$lean_result" != "$count" || "$lean_projective_result" != "$count" || "$lean_joint_result" != "$count" || "$lean_glv_result" != "$count" || "$lean_fe9_result" != "$count" || "$moon_result" != "$count" || "$naive_result" != "$count" || "$portable_result" != "$count" ]]; then
  echo "Pinned secp256k1 verification mismatch: Lean=$lean_result ProjectiveLean=$lean_projective_result JointLean=$lean_joint_result GlvLean=$lean_glv_result Fe9Lean=$lean_fe9_result MoonBit=$moon_result NaiveMoonBit=$naive_result PortableMoonBit=$portable_result" >&2
  exit 1
fi
lean_invalid="$(ECDSA_VERIFY_TAMPERED=1 "$lean_bin")"
lean_projective_invalid="$(ECDSA_VERIFY_TAMPERED=1 ECDSA_VERIFY_IMPL=jacobian "$lean_bin")"
lean_joint_invalid="$(ECDSA_VERIFY_TAMPERED=1 ECDSA_VERIFY_IMPL=joint "$lean_bin")"
lean_glv_invalid="$(ECDSA_VERIFY_TAMPERED=1 ECDSA_VERIFY_IMPL=glv "$lean_bin")"
lean_fe9_invalid="$(ECDSA_VERIFY_TAMPERED=1 ECDSA_VERIFY_IMPL=fe9wnaf5mixedg7 "$lean_bin")"
moon_invalid="$("$moon_bin" --core-verify-k1 1 tampered)"
naive_invalid="$("$moon_bin" --naive-verify-k1 1 tampered)"
portable_invalid="$("$moon_bin" --portable-core-verify-k1 1 tampered)"
if [[ "$lean_invalid" != "0" || "$lean_projective_invalid" != "0" || "$lean_joint_invalid" != "0" || "$lean_glv_invalid" != "0" || "$lean_fe9_invalid" != "0" || "$moon_invalid" != "0" || "$naive_invalid" != "0" || "$portable_invalid" != "0" ]]; then
  echo "Tampered secp256k1 digest unexpectedly accepted: Lean=$lean_invalid ProjectiveLean=$lean_projective_invalid JointLean=$lean_joint_invalid GlvLean=$lean_glv_invalid Fe9Lean=$lean_fe9_invalid MoonBit=$moon_invalid NaiveMoonBit=$naive_invalid PortableMoonBit=$portable_invalid" >&2
  exit 1
fi

echo "All eight native paths accepted $count valid signatures and rejected the tampered digest."
echo "Timing five native Lean paths and three native MoonBit paths."
# Run each command through sh with fixed command strings; the paths and
# count reach that shell as quoted environment variables, never as code.
export LEAN_BIN="$lean_bin" MOON_BIN="$moon_bin" BENCH_COUNT="$count"
hyperfine --shell=sh --env "ECDSA_VERIFY_COUNT=$count" --warmup 3 --runs 25 \
  --export-json "${1:-${TMPDIR:-/tmp}/selune-secp256k1-native-comparison.json}" \
  '"$LEAN_BIN"' \
  'env ECDSA_VERIFY_IMPL=jacobian "$LEAN_BIN"' \
  'env ECDSA_VERIFY_IMPL=joint "$LEAN_BIN"' \
  'env ECDSA_VERIFY_IMPL=glv "$LEAN_BIN"' \
  'env ECDSA_VERIFY_IMPL=fe9wnaf5mixedg7 "$LEAN_BIN"' \
  '"$MOON_BIN" --naive-verify-k1 "$BENCH_COUNT"' \
  '"$MOON_BIN" --portable-core-verify-k1 "$BENCH_COUNT"' \
  '"$MOON_BIN" --core-verify-k1 "$BENCH_COUNT"'
