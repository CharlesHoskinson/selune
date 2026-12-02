# Tribble — Selûne Continuous Fuzzing Framework

**Tribble** is the multi-layer continuous fuzzing toolchain for Selûne, covering
C11 cryptographic and IPC boundaries (`libFuzzer` + ASan/UBSan + OpenSSL
differential oracles), MoonBit strict binary codecs and SFMT wire parsers, and
the unmodified pinned production WebAssembly signing module (`crypto_wasm_signer.wasm`).

## Architecture & Tier-1 Targets

All targets are registered in [`targets.tsv`](targets.tsv) and driven by
[`run_tribble.sh`](run_tribble.sh):

| Target ID | Tier | Engine | Harness | Security Oracles |
| --- | --- | --- | --- | --- |
| `c_mbcrypto_stateful` | 1 | `libFuzzer` | `c/fuzz_mbcrypto_stateful.c` | Zero ASan/UBSan; OpenSSL HMAC-SHA-256 parity; cross-domain/stale/forged handle rejection; non-reentrant scope guards; zero active slots/scopes & wiped vault scratch post-run |
| `c_mbcrypto_rfc6979` | 1 | `libFuzzer` | `c/fuzz_mbcrypto_rfc6979.c` | SF-01 curve-order allowlist enforcement (`MBCRYPTO_DETAIL_INVALID_ORDER`); `1 <= k < order`; bit-for-bit OpenSSL RFC 6979 parity; branchless `mbcrypto_rfc6979_select_candidate_ct` parity; slot wipe |
| `c_sfmt_wire` | 1 | `libFuzzer` | `c/fuzz_sfmt_wire_c.c` | Pure in-memory SFMT header/handle-token/verdict/verify-triple/SHA-256 subset of `silverfire_client.c` (never invokes spawn, kill, open, or filesystem syscalls) |
| `mbt_crypto_codec` | 1 | `moonbit` | `mbt/main.mbt` | Zero panics + strict canonical round-trip bijection (`encode(decode(x)) == x`) across DER, P1363, SEC1 pubkeys, uvarint, UTF-8, `CanonicalValue`, `Transcript`, and `silverfire_mt` frames |
| `wasm_signer_abi` | 1 | `node-wasm` | `wasm/fuzz_wasm_abi.mjs` | Loads unmodified pinned `crypto_wasm_signer.wasm` via `instantiateVerifiedWasmBytes` (`EXACT_PRODUCTION_EXPORTS`); zero traps; valid ABI return codes; entropy wipe; full `[WS_SECRET_BASE..+LEN)` wipe on `ws_clear`; independent `verify_oracle.mjs` cross-check; `envelope.mjs`/`framing.mjs` fuzzing |

## Usage

```bash
# List registered fuzz targets
./tools/tribble/run_tribble.sh list

# Build all targets into ephemeral scratch (${SELUNE_TRIBBLE_WORK})
./tools/tribble/run_tribble.sh build all

# Run the deterministic <= 30s Tier-1 smoke gate and emit JSON receipt
./tools/tribble/run_tribble.sh smoke --receipt /tmp/tribble-smoke.json

# Run a time-bounded fuzz campaign on one target
./tools/tribble/run_tribble.sh run c_mbcrypto_rfc6979 --seconds 300 --jobs 4

# Reproduce a failing artifact
./tools/tribble/run_tribble.sh repro c_mbcrypto_rfc6979 /path/to/crash-file

# Minimize a failing input or corpus directory
./tools/tribble/run_tribble.sh minimize c_mbcrypto_rfc6979 /path/to/crash-file --out /tmp/min.bin

# Generate LLVM source-based coverage report for a C target
./tools/tribble/run_tribble.sh coverage c_mbcrypto_rfc6979

# Verify all 3 mandatory negative controls fail closed and reproduce cleanly
./tools/tribble/run_tribble.sh neg-controls
```

## Workspace & Corpus Budget Rules

- **Zero repo build pollution:** All compiled binaries, MoonBit build workspaces,
  working corpora, `.profraw`/`.profdata` profiles, and `crash-*` artifacts go
  strictly under `${SELUNE_TRIBBLE_WORK:-${TMPDIR:-/tmp}/selune-tribble}`.
- **Tracked seed budget:** Curated seed inputs live in `tools/tribble/seeds/<target>/`
  with each file `<= 4 KiB` and total tracked seed/regression corpus `<= 2 MiB`
  (Tier-1 MVP curated seeds stay `<= 32 KiB`).
- **Regressions:** Minimized crash inputs that exposed real bugs are promoted into
  `tools/tribble/regressions/<target>/` so `smoke` replays them permanently.
- **Memory safety:** Builds and campaigns run inside `systemd-run --user --scope`
  memory caps (`TRIBBLE_MEM_MAX=6G`, `TRIBBLE_SWAP_MAX=2G`) and abort if the
  host disk-governor `STOP` flag is present.

## Overnight Campaign Recipe

```bash
export SELUNE_TRIBBLE_WORK="${TMPDIR:-/tmp}/selune-tribble-overnight"
./tools/tribble/run_tribble.sh build all
for target in c_mbcrypto_stateful c_mbcrypto_rfc6979 c_sfmt_wire mbt_crypto_codec wasm_signer_abi; do
  ./tools/tribble/run_tribble.sh run "$target" --seconds 3600 --jobs 4
done
./tools/tribble/run_tribble.sh coverage c_mbcrypto_stateful
./tools/tribble/run_tribble.sh coverage c_mbcrypto_rfc6979
./tools/tribble/run_tribble.sh coverage c_sfmt_wire
```
