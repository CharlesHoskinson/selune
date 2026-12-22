# Silverfire v0.3.1 implementation checklist

## Dependency order

R1 precedes R2, R3, R4 and R8. R2 precedes R7. R3 precedes R5. R4 precedes R6. R5, R6 and R8 precede R9. R7 and R9 precede R10. Publish the bridge contract in R1 so R3 and R4 can qualify their distinct field domains independently.

### R1 — Pin the baseline

- [x] Split kernel and durable custody timers in `examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt` and `bench/run_bench.mjs`.
- [x] Recheck the `wasm-gc` harness profile. Freeze workload identities and release flag profiles.
- [x] Wire feature-gated SHA-256 in `libs/crypto_codec/` and `libs/crypto_ffi/csrc/mbcrypto.c`. Qualify the C11 fixed-step vault inverse.
- [x] Record dual-host Jasmin tool hashes and the baseline SF-01, CAG and Warden receipts.

### R2 — Qualify the portable path

- [x] Add `libs/crypto_field/safegcd30.mbt` and isolate secret fixed-step and public inversion.
- [x] Update `libs/crypto_curve/fast_{secp256k1,p256}.mbt` with Global-Z, measured table widths and canonical exceptional-case handling.
- [x] Replay the four-target portable oracle and confirm the browser signing capability boundaries.

### R3 — secp256k1 field and scalar kernels

- [x] Add `libs/crypto_jasmin/Makefile`, `jazz/x86_64/secp256k1_{fp,fn}.jazz` and `gen/x86_64/secp256k1_{fp,fn}.s`.
- [x] Add shared `jazz/aarch64/{add256,table_select}.jazz` (`sfj_arm_leaves.jazz`) and their `gen/aarch64/` output. Add `csrc/aarch64/secp256k1_{fp,fn}.c` (`secp256k1_field_{ct,pub}.c`).
- [x] Add `csrc/sf_jasmin_abi.{h,c}` (`sf_jasmin_abi.h`, `sf_jasmin_{pub,ct}_bridge.c`) and separate public, vault and baseline dispatch objects. Add `gen/JASMIN-MANIFEST.json`.
- [x] Add native routing in `libs/crypto_curve/fast_secp256k1_native.mbt`, `libs/crypto_ecdsa/verify_native.mbt`, and the guarded inversion/signing hook in `mbcrypto.c`. Preserve targeted `moon.pkg` builds. Bind the consumer link stamp.
- [x] Run `field-check SUITE=secp256k1` on each target. Include SafeGCD bounds, carry controls and known-answer cases.

### R4 — P-256 field and scalar kernels

- [x] Add `jazz/x86_64/p256_{fp_mont,fn_mont}.jazz` and their `gen/x86_64/` output. Add `csrc/aarch64/p256_{fp_mont,fn_mont}.c` (`p256_field_{ct,pub}.c`).
- [x] Add native routing in `libs/crypto_curve/fast_p256_native.mbt` and `libs/crypto_ecdsa/verify_native.mbt`. Keep each modulus and Montgomery constant typed.
- [x] Run `field-check SUITE=p256` on each target. Include widened REDC carry and canonical conversion controls.

### R5 — secp256k1 point operations

- [x] Add `jazz/x86_64/secp256k1_point_{pub,ct}.jazz`, their generated assembly, `csrc/aarch64/secp256k1_point_{pub,ct}.c` and `csrc/sf_precomp_secp_{pub,ct}.c`.
- [x] Wire `libs/crypto_curve/fast_secp256k1_native.mbt` and the native `moon.pkg` target. Wire the existing vault signing entry.
- [x] Run `point-check SUITE=secp256k1` for GLV, Global-Z, projective compare, BIP-340 and the signed comb. Repeat the SF-01 and CRYPTO-Q4 tests with the candidate and forced fallback.

### R6 — P-256 point operations

- [x] Add `jazz/x86_64/p256_point_{pub,ct}.jazz`, their generated assembly, `csrc/aarch64/p256_point_{pub,ct}.c` and `csrc/sf_precomp_p256_{pub,ct}.c`.
- [x] Wire `libs/crypto_curve/fast_p256_native.mbt` and the existing vault signing entry.
- [x] Run `point-check SUITE=p256` for Global-Z, a = −3 formulas, projective compare and the signed comb. Repeat the SF-01 and CRYPTO-Q4 tests with the candidate and forced fallback.

### R7 — Browser signing

- [x] Update `libs/crypto_wasm_signer/{blinding,signing}.mbt` with a fully qualified 384-bit comb and fixed-step inversion.
- [x] Update `bindings/wasm-signer/src/{types,wasm_loader,worker_controller,signing_worker,signing_core}.mjs` and `server/signer_server.mjs`. Transfer the compiled module. Cache only the hashed static assets as immutable. Preserve the separate P-256 path.
- [x] Run `browser-check` with cold and warm workers, cancellation, full wipe and an empty standby. Measure kernel, worker setup, wipe and end-to-end separately.

### R8 — Durable custody

- [x] Update `libs/crypto_custody/{journal,file_sink_native}.mbt` and `custody_fs_stub.c`. Frame journal entries and bind the anchor to the locked generation.
- [x] Replay custody crash fixtures `07-04`, `07-05` and `A9`, plus compaction and recovery under concurrent handles.
- [x] Publish durable custody medians and p95. Record the no-fsync path only as a diagnostic.

### R9 — Public multicore verification

- [ ] Update `libs/silverfire_mt/{types,ops,wire,mt_native}.mbt` and `cmd/selune_mcw/main.mbt` inside that module. Add the batch helper in `libs/crypto_curve/batch_verify.mbt`. Keep the public wire op code stable and reserve 7 only if its registry slot is free.
- [ ] Tune chunk sizes 64–128 and reuse public TX/RX buffers. Exclude zero s from ECDSA batch inversion. Preserve per-index errors.
- [ ] Add x86-64 `jazz/x86_64/schnorr_msm.jazz` and its generated output. Use `csrc/aarch64/schnorr_msm.c` for ARM orchestration over the qualified hybrid leaves.
- [ ] Qualify randomized Pippenger as an internal check. Retain exact serial verdicts for the existing API. Test randomized failure, entropy failure, invalid chunks and worker loss.
- [ ] Run `worker-check` for W = 1..16 and audit the final ELF link closure. Measure throughput and tail latency by chunk size.

### R10 — Verify, publish and freeze

- [ ] Rebuild all target slices on both hosts. Verify assembly digests, tool and include pins, ABI checks and final link closure.
- [ ] Run the static, relational, CBMC, sanitizer, parity, oracle and dual-host timing tests. Retain positive controls and require negative controls to fail their check.
- [ ] Record facts in `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` and release receipts. Update the corresponding Lean 4 statements, witness/drop controls and MARS rows with live pins. Keep permanent rows open.
- [ ] Verify the active `CAG-01..36` and `WD-CAG-001..006` gates. Execute the standard bounded audit.
- [ ] Publish per-host comparisons and raw configurations in `reports/benchmark-results.json`. Keep historical targets separate from reproduced comparisons.
- [ ] Enable only qualified variants. Publish target-specific scope and fallback in `README.md` and `site/silverfire/`.

## Make targets to implement

The commands below describe the proposed interface. For supported targets and flags, use the [current build guide](../../../docs/JASMIN-BUILD.md). The Makefile currently uses `BUILD_DIR` and `RECEIPT_OUT`. It has no `bench`, `browser-check`, `worker-check` or `release-check` target.

Implement these targets in `libs/crypto_jasmin/Makefile`. Accept `TARGET=x86_64` or `TARGET=aarch64`. Require an explicit `OUT` directory for generated test and proof artifacts. The commands for each native target run on its native execution host. Run `repro` on both hosts for both targets. Define `SLICE` and the safety parameter map per export in the manifest.

```sh
make -C libs/crypto_jasmin repro TARGET=x86_64 OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin repro TARGET=aarch64 OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin field-check TARGET="$JASMIN_TARGET" SUITE=secp256k1 OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin field-check TARGET="$JASMIN_TARGET" SUITE=p256 OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin point-check TARGET="$JASMIN_TARGET" SUITE=secp256k1 OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin point-check TARGET="$JASMIN_TARGET" SUITE=p256 OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin bench TARGET="$JASMIN_TARGET" OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin browser-check OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin worker-check TARGET="$JASMIN_TARGET" OUT="$JASMIN_OUT"
make -C libs/crypto_jasmin release-check TARGET="$JASMIN_TARGET" OUT="$JASMIN_OUT"
```

- `repro` invokes the pinned tools and verifies full dependency digests. Save normalized assembly, receipt and final-symbol pin separately.
- `field-check` and `point-check` run CryptoLine with the target rules. Run the applicable Jasmin checks and sample the portable and external reference oracles. Use isolated proof harnesses for functional and memory checks.
- `release-check` executes all candidate and fallback gates. Include CBMC/Bitwuzla C11 contracts, BINSEC/Rel over exact linked paths, `objdump -drw` over the objects and ELF, three C11 lanes, sanitizers and dual-host dudect. Run the extended Tribble case matrix with at least 100,000 cases. Keep separate raw, passed and diagnostic receipts.

### Commands used by the targets

Run these representative pinned commands for each source slice and native build variant. `JASMIN_INPUT` and `JASMIN_OUTPUT` designate the selected source and fresh assembly path. The compiler normalizes build paths before digesting output. The x86-64 and ARM snippets use the corresponding inputs.

```sh
jasminc -version
jasminc -arch x86-64 -stack-zero loopSCT -o "$JASMIN_OUTPUT" "$JASMIN_INPUT"
jasmin-ct --arch=x86-64 --doit --slice="$SLICE" "$JASMIN_INPUT"
jasmin-ct --arch=x86-64 --sct --slice="$SLICE" "$JASMIN_INPUT"
jasmin-checksafety --arch=x86-64 --param="$JASMIN_SAFETY_PARAMS" "$JASMIN_INPUT"

jasminc -arch armv8a -stack-zero loop -o "$JASMIN_OUTPUT" "$JASMIN_INPUT"
jasmin-ct --arch=armv8a --doit --slice="$SLICE" "$JASMIN_INPUT"

objdump -drw "$JASMIN_LINKED_ELF"
nm -a "$JASMIN_MC_WORKER"
nm -D "$JASMIN_MC_WORKER"
```

Use the pinned bounds, harness and rules from the release manifest. Capture only synthetic test state for symbolic execution. Run the exact production object with its test-only driver and verify that its selected symbol ranges match the release.

```sh
cbmc "$JASMIN_C_MODEL" "$JASMIN_C_HARNESS" -I libs/crypto_jasmin/csrc \
  --function "$JASMIN_HARNESS_ENTRY" --bitwuzla --bounds-check --pointer-check \
  --pointer-overflow-check --signed-overflow-check --div-by-zero-check \
  --unwind "$JASMIN_UNWIND" --unwinding-assertions --json-ui
cv -s bitwuzla -algebra_solver singular "$JASMIN_CRYPTOLINE_SPEC"
binsec -sse -checkct -smt-solver bitwuzla -sse-script "$JASMIN_REL_SPEC" \
  -checkct-stats-file "$JASMIN_REL_REPORT" "$JASMIN_FIXTURE_CORE"
```

The wrapper records each exit status and writes the tool output to its receipt. Run the existing repository checks alongside the new targets. These commands are for the implementation rounds on a candidate checkout.

```sh
make -C libs/crypto_ffi/csrc ct-asm-check
./bin/selune check-ct-digest
./bin/selune formal cbmc
./bin/selune tribble smoke
./bin/selune mars check openspec/changes/selune-jasmin-silverfire/obligations.mars --fresh
./bin/selune mars audit openspec/changes/selune-jasmin-silverfire/obligations.mars
./bin/selune warden gate
```

Run the applicable MoonBit modules with `moon test --frozen --deny-warn --target "$JASMIN_MOON_TARGET" --target-dir "$JASMIN_BUILD_DIR"`. Use `native`, `wasm`, `wasm-gc` and `js` where the module supports them. Keep the Wasm signer in its dedicated target test. Smoke commands supplement the candidate-specific gates. Missing checks, solver timeouts and stale pins leave the affected route unqualified.
