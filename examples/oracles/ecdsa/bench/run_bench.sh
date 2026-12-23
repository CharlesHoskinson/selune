#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$(realpath -m -- "${BENCH_BUILD_DIR:-$SCRIPT_DIR/_build}")"
export BENCH_BUILD_DIR="$BUILD_DIR"
export BENCH_RECEIPT_PATH="${BENCH_RECEIPT_PATH:-$BUILD_DIR/ecdsa-benchmarks.json}"

echo "[1/4] Regenerating Wycheproof v1 shared fixtures (zero Python)..."
node "$SCRIPT_DIR/gen_wycheproof_fixtures.mjs"

echo "[2/4] Building C -O3 benchmark harness (OpenSSL, libgcrypt, Nettle, libsecp256k1)..."
make -C "$SCRIPT_DIR" OUT_DIR="$BUILD_DIR"

echo "[3/4] Building Silverfire MoonBit --release targets (native, wasm, wasm-gc, js)..."
(
  cd "$SCRIPT_DIR/mbt"
  moon build --release --target native --deny-warn --target-dir "$BUILD_DIR" native_runner
  for t in wasm wasm-gc js; do
    moon build --release --target "$t" --deny-warn --target-dir "$BUILD_DIR" wasm_js_exports
  done
)

echo "[4/4] Running full 9-engine benchmark & Matt Corallo cross-verification suite..."
node "$SCRIPT_DIR/run_bench.mjs"
