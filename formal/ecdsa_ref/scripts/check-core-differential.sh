#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$here/../.." && pwd)"
corpus="$repo/examples/oracles/ecdsa/frozen-corpus.json"
lean_bin="$here/.lake/build/bin/secp256k1-verify-ref"
moon_dir="$repo/examples/oracles/ecdsa/bench/mbt"
moon_bin="$moon_dir/_build/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"

(cd "$here" && lake build secp256k1-verify-ref)
(cd "$moon_dir" && moon build native_runner --release --target native --deny-warn)

zero=0000000000000000000000000000000000000000000000000000000000000000
one=0000000000000000000000000000000000000000000000000000000000000001
order=fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141
prime=fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f
checked=0

check_case() {
  local label="$1" expected="$2" pub="$3" digest="$4" r="$5" s="$6"
  local lean moon
  lean="$("$lean_bin" --core-case "$pub" "$digest" "$r" "$s")"
  moon="$("$moon_bin" --core-case "$pub" "$digest" "$r" "$s")"
  if [[ "$lean" != "$expected" || "$moon" != "$expected" ]]; then
    echo "FAIL $label: expected=$expected Lean=$lean MoonBit=$moon" >&2
    exit 1
  fi
  checked=$((checked + 1))
}

while IFS=$'\t' read -r id pub digest r s high_s; do
  if [[ "$pub" == 02* ]]; then opposite="03${pub:2}"; else opposite="02${pub:2}"; fi
  check_case "$id/valid" 1 "$pub" "$digest" "$r" "$s"
  check_case "$id/high-s" 0 "$pub" "$digest" "$r" "$high_s"
  check_case "$id/zero-digest" 0 "$pub" "$zero" "$r" "$s"
  check_case "$id/one-digest" 0 "$pub" "$one" "$r" "$s"
  check_case "$id/zero-r" 0 "$pub" "$digest" "$zero" "$s"
  check_case "$id/order-r" 0 "$pub" "$digest" "$order" "$s"
  check_case "$id/zero-s" 0 "$pub" "$digest" "$r" "$zero"
  check_case "$id/order-s" 0 "$pub" "$digest" "$r" "$order"
  check_case "$id/opposite-key" 0 "$opposite" "$digest" "$r" "$s"
  check_case "$id/out-of-range-key" 0 "02$prime" "$digest" "$r" "$s"
done < <(jq -r '.secp256k1[] | [.id, .pub_compressed_hex, .sha256_hex, .r_hex, .s_low_hex, .s_high_hex] | @tsv' "$corpus")

if [[ "$checked" -ne 100 ]]; then
  echo "Expected 100 core cases, got $checked" >&2
  exit 1
fi
echo "Lean reference and MoonBit core verifier agree with expected verdicts on $checked cases."
