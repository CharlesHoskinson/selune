# Silverfire ECDSA Multi-Target Benchmark Suite

Zero-Python reproducible benchmark and cross-implementation interoperability suite comparing **Silverfire** (MoonBit `--release` across `native`, `wasm-gc`, `wasm`, and `js`) against **Bitcoin Core `libsecp256k1 0.8.0`**, **OpenSSL 3.6.5**, **`libgcrypt 1.12.4`**, **Nettle/Hogweed 4.0**, and **Node.js `node:crypto`**.

## Covered Workloads

1. **Single-Vector Throughput** (pinned frozen vectors from `../frozen-corpus.json`, warmup + 25 timed batches >= 5 ms each):
   - `sha256_32b`, `sha256_1kib`, `hmac_sha256_32b`
   - `secp256k1_verify`, `p256_verify`, `rfc6979_a25_p256_verify` (RFC 6979 Appendix A.2.5 `P-256` `"sample"`)
   - `secp256k1_sign_ct`, `p256_sign_ct` (`native` ONLY for Silverfire; `wasm-gc`, `wasm`, `js` explicitly enforce `unsupported_custody_policy`; `libsecp256k1` runs RFC 6979 + DER serialization on a context randomized via `secp256k1_context_randomize`)
2. **Known Public Wycheproof v1 Corpora** (`../wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json` — 464 tests [162 valid / 302 invalid]; `../wycheproof/ecdsa_secp256r1_sha256_test.json` — 484 tests [174 valid / 310 invalid]):
   - Valid subsets across all supporting engines (including `libsecp256k1`, `libgcrypt`, & Nettle),
   - Full valid + invalid DER suites across DER-native engines (timing + strictness pass score; both Silverfire and Bitcoin Core `libsecp256k1` achieve 464/464 strict BIP-66 DER + low-S on `secp256k1_bitcoin`).
3. **Cross-Implementation Signing & $N \times M$ Cross-Verification Proof** on exact 51-byte UTF-8 message:
   `Matt Corallo likes ponies a little too much..... :)`
   - Proves bit-for-bit RFC 6979 equality across Silverfire `native`, OpenSSL 3.6.5, and `libgcrypt 1.12.4` on both `secp256k1` and `P-256`, plus bit-for-bit RFC 6979 + BIP-62 low-S equality between Silverfire `native` (`Secp256k1BitcoinDer`) and Bitcoin Core `libsecp256k1` on `secp256k1`,
   - Cross-verifies every signer's live signature (plus a 1-bit flipped tamper control) across all supporting verifiers.

## Optional `libsecp256k1` Discovery

`Makefile` automatically probes `PKG_CONFIG_PATH="$HOME/.local/lib/pkgconfig:$HOME/.local/lib64/pkgconfig:$PKG_CONFIG_PATH" pkg-config --exists libsecp256k1`, links with `-DHAVE_LIBSECP256K1=1` and `-Wl,-rpath`, and falls back cleanly on hosts without `libsecp256k1` installed.

## Re-Running in One Command

```bash
chmod +x ./run_bench.sh
systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- ./run_bench.sh
```

Outputs:
- `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` (override with `BENCH_RECEIPT_PATH`)
- `/mnt/ai-scratch/mbt-cells/bench-cell-09/benchmark-table.md` (override with `BENCH_TABLE_MD_PATH`)

## Lean reference comparison

The native runner also accepts `--core-verify-k1 <count>` and optionally
`tampered` after the count. This mode prepares typed inputs from the frozen
secp256k1 vector once, then calls the production `verify_core_secp256k1`
function `count` times and prints the number accepted. The paired Lean native
reference and its 25-sample comparison runner live in
`formal/ecdsa_ref/scripts/bench-secp256k1-core-verify.sh`. That comparison
measures core verification; it does not include DER or SEC1 parsing in the
repeated operation.

`--naive-verify-k1 <count>` uses the existing unbounded-`BigInt` affine oracle
in `examples/oracles/ecdsa/reference` on the same frozen vector. The paired
Lean extended-Euclid affine comparison is
`formal/ecdsa_ref/scripts/bench-naive-secp256k1-verify.sh`. Both modes reject
the same modified-digest control.
