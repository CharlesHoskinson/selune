#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$here/../.." && pwd)"
moon_lib="$repo/libs/crypto_field"
lean_bin="$here/.lake/build/bin/crossing-bench"
moon_bin="$moon_lib/_build/native/release/build/hoskinson/agentic_crypto_field/cmd/ref_bench/ref_bench.exe"

(cd "$here" && lake build crossing-bench)
(cd "$moon_lib" && moon build --release --target native --deny-warn)

lean_result="$("$lean_bin")"
moon_result="$("$moon_bin")"
if [[ "$lean_result" != "227700000" || "$moon_result" != "$lean_result" ]]; then
  echo "Checksum mismatch: Lean=$lean_result MoonBit=$moon_result" >&2
  exit 1
fi

echo "Both native executables returned $lean_result for 7,900,000 UInt64 remainder operations."
hyperfine --warmup 3 --runs 25 --export-json "${1:-/tmp/selune-crossing-benchmark.json}" "$lean_bin" "$moon_bin"
