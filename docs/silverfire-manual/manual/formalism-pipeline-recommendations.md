# Silverfire Formalism Pipeline & Repeatable Crypto Factory Recommendations

> **Document Role:** Engineering Roadmap & Prospective Blueprint — published separately from the stable `v0.3.1` Diátaxis manuals and grounded in `Selûne v0.3.1 "Silverfire Crucible"` (Final RC execution commit `c4ebcfd`, publication commit `14a7922`, native implementation ceiling `L2`).
> **Outside the four Diátaxis quadrants:** This roadmap synthesizes forensic evidence from the [Component Audits](../README.md#part-i--deep-component-audits) and [Pipeline Analyses](../README.md#part-ii--tool-accounting--three-orthogonal-pipelines) into prioritized prospective upgrades, explicit acceptance gates, and an 8-step primitive onboarding specification. For shipped `v0.3.1` lessons, operational procedures, API/receipt lookups, and architectural explanations, consult the four stable manuals: [Tutorials](tutorials.md), [How-to Guides](how-to-guides.md), [Reference](reference.md), and [Explanation](explanation.md).

---

## Executive Summary & Priority Matrix

`Selûne v0.3.1 ("Silverfire Crucible")` verifies single ECDSA signatures faster than `libsecp256k1 v0.8.0` and OpenSSL `3.6.5` on both x86-64 and ARM64 (`secp256k1` **16.13** / `17.65 µs` [`1.09×`] x86-64, **18.09** / `18.60 µs` [`1.03×`] ARM64; `P-256` **29.09** / `37.98 µs` [`1.31×`] x86-64, **33.84** / `38.10 µs` [`1.13×`] ARM64), while guarded `mlock`ed signing (`secp256k1`\* `12.99` / **12.40 µs** [`0.95×`] x86-64, `19.24` / **14.19 µs** [`0.74×`] ARM64; `P-256` `15.73` / **14.81 µs** [`0.94×`] x86-64, `21.54` / **14.72 µs** [`0.68×`] ARM64) and the timed full Wycheproof suites (`4.66` / **3.18 ms** `secp256k1` and `9.47` / **7.64 ms** `P-256` on x86-64; `5.08` / **3.22 ms** and `10.99` / **7.69 ms** on ARM64) remain slower than those references. Across the checked `v0.3.1` scopes, the release records `606/606` verified MARS 1.0 `code_pin`s across `7/7` active ledgers (`0` diagnostics), `14,289/14,289` CBMC + Bitwuzla checks, `4/4` `Admitted` dual-host `dudect` CT receipts (`bf99c7a7`), `1,938/1,938` Wycheproof v1 strict conformance vectors across 5 pinned files (`openspec/changes/selune-ecdsa/obligations.mars` `EvOracleReplayFourTarget`, 4-target digest `e65dc387`), and `16,000/16,000` multi-oracle cross-verifications (`openspec/changes/selune-ecdsa/receipts/cag31-multi-oracle-receipt.json`, `0` mismatches). The pre-release hardening commits (`9e25bf3`, `f7922a5`, `4c109af`, `5b90d01`, `c4ebcfd`, `14a7922`) also exposed the exact seams where defects, timing leaks, and stale numbers slipped past positive-only checks: unwired proof mirrors, missing negative API/stack invariants, unmodeled POSIX/FFI state boundaries, compiler lowering surprises (Clang 23 `neg_mask`), cross-host assembly non-determinism (`JasminSf002`), unlinked binary relational CT checks (`JasminSf018`), and manual receipt-to-doc fanout drift.

This roadmap converts every recorded `v0.3.1` finding into **13 prioritized engineering recommendations** across three release horizons plus an **8-step Crypto Primitive Factory Blueprint** for bringing `Ed25519`, `BLS12-381`, `ML-DSA`, and `ML-KEM` to `L2` implementation release readiness without rediscovering invariants by hand. (\*`secp256k1` guarded sign compares `libsecp256k1 v0.8.0` running with `secp256k1_context_randomize` against Silverfire's native comb without scalar blinding; see `REC-P1-03`.)

| ID | Tier | Pillar | Upgrade Title | Primary `v0.3.1` Evidence Trigger |
| --- | --- | --- | --- | --- |
| [`REC-P0-01`](#rec-p0-01-mandatory-wd-drift-001-auto-registration--direct-proof_enabled-policy) | **P0 (`v0.3.2`)** | 1 · Glue Gaps | Mandatory `WD-DRIFT-001` auto-registration & direct `proof_enabled` policy | Unwired `advance_ticket_fence` vs. raw `+ 1L` in `coordinator.mbt` |
| [`REC-P0-02`](#rec-p0-02-primitive-manifest-parameterized-warden-negative-invariant-packs) | **P0 (`v0.3.2`)** | 1 · Glue Gaps | Primitive-manifest-parameterized Warden negative packs (`WD-API`/`WD-ERR`/`WD-ARENA`/`WD-CAG-006`) | Hardcoded ECDSA paths in `libs/warden/checks.mbt` (`4508–6429`) |
| [`REC-P0-03`](#rec-p0-03-mandatory-adversarial-quint-negative-control-gate--5-steps) | **P0 (`v0.3.2`)** | 1 · Glue Gaps | Mandatory adversarial Quint `buggy_control` gate (`<= 5` steps) on FFI & custody PRs | `S:F-01` lagging anchor & `F:F-03` unbound 2-step FFI key-extraction oracle |
| [`REC-P0-04`](#rec-p0-04-unified-selune-ct-gate-subcommand-for-all-c-and-jasmin-primitives) | **P0 (`v0.3.2`)** | 2 · Native `L2` CT | Unified `selune ct-gate` subcommand (GCC/Clang `-O2 -S`, LLVM-IR, linked `objdump`) | Clang 23 `neg_mask` conditional branch + split `check_ct_asm.sh`/`verify_arm64_ct_asm.sh` |
| [`REC-P0-05`](#rec-p0-05-pre-cut-rc-benchmark-provenance-gate--automated-receipt-to-doc-drift-checker) | **P0 (`v0.3.2`)** | 3 · Benchmarks | Pre-cut RC benchmark provenance lock & Warden receipt-to-doc drift checker | T3 `mlock`ed-vault signing-median shift to `12.99 µs` + defect-register `stale-metric-drift` (regressed) |
| [`REC-P0-06`](#rec-p0-06-warden-staleness-gates-for-knowledge-graph-ontologies--diátaxis-manual) | **P0 (`v0.3.2`)** | 5 · KG & Docs | Automated Graphify, ontology, repository wiki, and Diátaxis staleness checks (`WD-KG-001`/`WD-DOC-001`) | `graphify-out/` pinned to `5b90d017` vs. `c4ebcfd`/`14a7922`; `receipt-producer-consumer-fanout-drift` (4×) |
| [`REC-P1-01`](#rec-p1-01-resolve-p256_point_pubs-cross-host-byte-parity-jasminsf002) | **P1 (`v0.3.2`)** | 2 · Native `L2` Repro | Resolve `p256_point_pub.s` cross-host byte parity (`JasminSf002`: `8/9 -> 9/9`) | OCaml `Hashtbl` UID tie-break (`356e5a0f...` x86-64 vs. `e5f48125...` aarch64); reproducibility evidence at `L2` |
| [`REC-P1-02`](#rec-p1-02-linked-elf-binsecrel-ci-lane-closing-jasminsf018) | **P1 (`v0.3.2`)** | 2 · Native `L2` CT | Linked-ELF `BINSEC/Rel` CI lane closing `JasminSf018` (CT & erasure on shipped ELFs) | `JasminSf018` open under native `L2` cap; empirical `dudect` cannot prove all-$2^{256}$ paths |
| [`REC-P1-03`](#rec-p1-03-matched-blinding-benchmark-mode--reference-dispatch-pinning) | **P1 (`v0.4.0`)** | 3 · Benchmarks | Matched-blinding benchmark mode (`secp256k1_context_randomize` on/off vs. native blinding) | Unmatched blinding posture in `c_bench.c:1216` vs. native comb (`README.md:983` note 3) |
| [`REC-P1-04`](#rec-p1-04-primitive-family-factory-packs-ed25519-bls12-381-ml-dsa-ml-kem) | **P1 (`v0.4.0`)** | 4 · Factory | Primitive-family factory packs for `Ed25519`, `BLS12-381`, `ML-DSA`, and `ML-KEM` | Hardcoded secp256k1/P-256 curve allowlists & 256-bit workspace assumptions |
| [`REC-P2-01`](#rec-p2-01-full-loop-jasmin-checksafety-across-point-loops-and-armv8-a) | **P2 (Supplementary `L2`)** | 2 · Machine-Code Evidence | Full-loop `jasmin-checksafety` for point/NTT loops & ARMv8-A upstream parity | `26/26` field safety only; point loops & ARMv8-A lack `jasmin-checksafety` in `v2026.09.0` |
| [`REC-P2-02`](#rec-p2-02-certified-easycrypt--coq--lean-equivalence-bridges-bound-to-mars-code_pins) | **P2 (Supplementary `L2`)** | 2 · Machine-Code Evidence | Certified EasyCrypt / Coq / Lean functional-equivalence bridges bound to MARS `code_pin`s | `gap:jazzline-not-in-202609`, `moonbitlang/moonbit-docs#1384`, mirror-only arithmetic proofs |
| [`REC-P2-03`](#rec-p2-03-upstream-ct-preservation-tracking--linear-wasm-symbolic-gate) | **P2 (Supplementary Evidence)** | 2 · Machine-Code Evidence | Upstream CT-Preservation Tracking & Linear-Wasm Symbolic Gate | Permanent `NonUpgradableEvidence` rows `JasminSf023`/`JasminSf024` & `WasmSign030/047/048/049` |

---

## 1. Empirical Evidence Baseline (`v0.3.1` Forensic Grounding)

Every recommendation below targets a measured defect, open MARS gap, or recurring operational failure recorded in `Selûne v0.3.1` (Final RC execution commit `c4ebcfd`, publication commit `14a7922`, native implementation ceiling `L2`):

1. **Four Formal Methods Glue-Gap Root Causes (`f7922a5`, `4c109af`, `5b90d01`):**
   - *Unwired proof mirrors:* `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` discharged `Int64.max_value` saturation under `moon prove`, yet `libs/crypto_execution/coordinator.mbt` still ran raw `+ 1L` on `next_ticket_id`, `next_snapshot_id`, `attempt_id`, and `epoch` because `WD-DRIFT-001` tracked 3 mirror pairs before `5b90d01` (expanded to 4 after `5b90d01`).
   - *Missing negative API-surface and secret-residency checks:* Positive `code_pin` rows (`606/606`) and memory-safety CBMC (`14,289/14,289`) verified symbol existence and object bounds without banning `ScopedSecretBuffer::read_bytes` (copying arena secrets into unzeroizable GC `Bytes`), scalar `#derive(Debug)` (`FnSecp256k1`, `NonZeroScalarSecp256k1`, `FnP256`, `NonZeroScalarP256`), mutable `pub(all) struct AdditionChain`, or thread-stack secret buffers (`x`, `K`, `V`, `k_out`, and software SHA-256 `w[64]`) outside the `768 B` `mlock`ed `sf_sign_workspace_t`.
   - *Unmodeled POSIX/FFI boundaries & error discards:* Abstract custody specs omitted the two-file `wal.v3` + `.anchor` layout and partial-write `ftruncate` failure paths (`S:F-01`); pure single-step Lean signing omitted the two-step stateful C FFI `derive_k -> sign_scalar` handle-binding protocol (`F:F-03`); and silent discards (`let _ = ffi_secret_wipe_free`, `let _ = tbl.load_into`, `(void)ftruncate`, unguarded `JSON.parse`, unchecked Makefile `for` loops) bypassed positive tests.
   - *Compiler codegen frontier (native compiled-binary boundary):* Source-level proofs and AST checks missed Clang 23 lowering branchless `neg_mask` select expressions into conditional jumps (`jne` on x86-64 / conditional branch on ARM64 in `mbcrypto.c` low-S normalization and ARM64 comb selection), caught only by live `dudect` and `objdump` disassembly on the shipped binary and fixed with `mbcrypto_ct_value_barrier_u64` / `sfj_ct_barrier_u64` plus fail-closed disassembly gates.
2. **T3 `mlock`ed-Vault Benchmark Shift & `stale-metric-drift` Regression (`14a7922`):**
   - Relocating all signing scratch including software SHA-256 `sha_w[64]` into the `768 B` `mlock`ed workspace (`4c109af`) and enforcing `SF-01` fixed-window branchless RFC 6979 (`9e25bf3`) shifted native signing, durable-custody, and multicore medians from pre-hardening runs to the Final RC `c4ebcfd` values. On `c4ebcfd`, single-core verification stayed faster than both references (**16.13** / `17.65 µs` [`1.09×`] x86-64 and **18.09** / `18.60 µs` [`1.03×`] ARM64 `secp256k1` vs. `libsecp256k1 v0.8.0`; **29.09** / `37.98 µs` [`1.31×`] x86-64 and **33.84** / `38.10 µs` [`1.13×`] ARM64 `P-256` vs. OpenSSL `3.6.5`), while guarded `mlock`ed signing is slower than both references on both hosts (`secp256k1`\* `12.99` / **12.40 µs** [`0.95×`] x86-64 and `19.24` / **14.19 µs** [`0.74×`] ARM64; `P-256` `15.73` / **14.81 µs** [`0.94×`] x86-64 and `21.54` / **14.72 µs** [`0.68×`] ARM64) and durable custody (`wal.v3` + immediate monotonic rollback anchor + `CRYPTO-Q4` stored-`Q` self-verify) measures `71.99 µs` (`secp256k1`) and `89.40 µs` (`P-256`) on x86-64 and `103.81 µs` (`secp256k1`) and `121.30 µs` (`P-256`) on ARM64.
   - Because the [defect register](../../../llm-wiki/SIM.md) records `stale-metric-drift` as `regressed` and `receipt-producer-consumer-fanout-drift` recurred `4×` across Warden ticks (`30`, `53`, `70`, `71`), superseded pre-hardening numbers had to be scrubbed manually across `README.md`, `site/silverfire/index.html`, and the [repository wiki](../../../llm-wiki/wiki/overview.md) immediately prior to `v0.3.1`.
3. **Open `v0.3.2` Deferrals & Permanent `NonUpgradableEvidence` Boundaries (`openspec/changes/selune-jasmin-silverfire/obligations.mars`):**
   - **`JasminSf002` (`status open`, deferred to `v0.3.2`, `x-evidence.lane "native-test"`):** `8/9` Jasmin assembly targets build byte-identically on `muninn` (ARM64) and `huginn` (x86-64), but `gen/x86_64/p256_point_pub.s` exhibits an OCaml `Hashtbl` UID tie-break during variable renaming on branchy public code (`356e5a0f...9908` on x86-64 vs. `e5f48125...28c2` on aarch64), forcing a host-pinned exception in `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`. Closing `JasminSf002` establishes deterministic build-reproducibility evidence under the native `L2` cap.
   - **`JasminSf018` (`status open`, deferred to `v0.3.2`, `x-evidence.lane "binsec"`):** Requires a scoped relational `BINSEC/Rel` check of linked-ELF control flow, memory addresses, and secret erasure across both analyzer input classes under the native `L2` cap.
   - **`JasminSf023` & `JasminSf024` (`status open`, permanently `NonUpgradableEvidence`, `x-evidence.upgradable "false"`):** Hardware `DOITM`/`PSTATE.DIT` silicon timing (`A4`, `obligations.mars:400–414`) and unlinked `v2026.09.0` Coq constant-time preservation (`obligations.mars:416–430`) are permanently open non-upgradable trust boundaries, alongside `WasmSign030/047/048/049` and `A1–A5`.
   - **Defect-register operational lessons ([defect register](../../../llm-wiki/SIM.md)):** `optimization-cell-mars-pin-drift`, `pre-commit-hygiene-gate-drift`, `crypto-raw-fixedarray-unsafe-ban`, `silverfire-6surface-abi-parity`, `shell-errexit-swallowed-test-failures`, and `ci-host-portability-drift` demonstrate that read-only alerts without blocking pre-commit/CI gates allow regressions to accumulate across concurrent changes.

---

## 2. Priority Tier P0 — Immediate Upgrades for `v0.3.2`

These six upgrades require zero upstream compiler changes, target each glue-gap and drift failure observed during `v0.3.1`, and turn passive checks into fail-closed gates.

### `REC-P0-01`: Mandatory `WD-DRIFT-001` Auto-Registration & Direct `proof_enabled` Policy

- **Target Problem (grounded in `v0.3.1` fact):** `libs/warden/checks.mbt::default_mirror_registry()` (`lines 4695–4702`) hardcodes 4 production-to-proof pairs (`mont.mbt`, `fe9.mbt`, `bbody_exec.mbt`, `coordinator.mbt`—expanded from 3 in `5b90d01`). During `v0.3.1`, `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` was proved under `moon prove`, yet `libs/crypto_execution/coordinator.mbt` bypassed it with raw `+ 1L` increments until manually wired in `5b90d01`. Meanwhile, `libs/cardano_ledger/kernels/` demonstrated that pure integer kernels can live in a directly imported `proof_enabled = true` subpackage (`14/14` goals, zero mirror drift; defect-register entry `proof-mirror-implementation-drift`).
- **Concrete Mechanism:**
  1. Require every `proofs/**/*.mbt` file that proves a function with a production counterpart to carry a machine-parsed header pragma (`/// @mirror-of <prod_path>::<prod_fn> [mode=body-sha256|file-mtime]`) or `/// @proof-scope model-only`.
  2. Replace `default_mirror_registry()`'s static 4-element list in `libs/warden/checks.mbt` with an auto-discovery pass that parses all `proofs/**/*.mbt` headers, emits HIGH `WD-DRIFT-001` on any untagged proof file (fail-closed against forgotten registration), and generalizes `extract_mbt_fn_param_and_impl_body` + `normalize_fence_guard_body` to check function-level normalized body SHA-256 parity for every `@mirror-of` pair.
  3. Enforce a Direct-First Rule: any new pure integer/arithmetic `moon prove` kernel without unsigned bitwise operators (`&`, `|`, `^`, `<<`, `>>`, `.lnot()`) must be placed in a `libs/<pkg>/kernels/` subpackage with `proof_enabled = true` and imported directly by production code (matching `libs/cardano_ledger/kernels/` and `libs/crypto_wasm_signer/prove_kernels/`), prohibiting shadow mirrors unless blocked by upstream `moonbitlang/moonbit-docs#1384`.
- **Files/Subsystems Touched:** `libs/warden/checks.mbt`, `libs/warden/cmd/selune_warden/main.mbt`, `libs/warden/wbtest.mbt`, `proofs/crypto/*.mbt`, `proofs/cardano/*.mbt`, `bin/selune` (`cmd_warden` / `cmd_hygiene`).
- **Acceptance Gate:** `moon test` in `libs/warden/` includes negative tests for (a) an untagged `proofs/` file triggering `WD-DRIFT-001`, (b) a 1-token body edit in any `@mirror-of` production function triggering `WD-DRIFT-001`, and (c) `./bin/selune warden gate` `[shipped v0.3.1]` passing with `0` mirror drift findings across all `proofs/` packages.
- **Risk & Prerequisites:** Pure MoonBit change inside `libs/warden/` with no upstream toolchain dependency; header annotation format is additive and deterministic, with zero impact on compiled crypto hot paths.

---

### `REC-P0-02`: Primitive-Manifest-Parameterized Warden Negative-Invariant Packs

- **Target Problem (grounded in `v0.3.1` fact):** All four cryptographic negative-invariant gates in `libs/warden/checks.mbt` — `WD-CAG-006` (`lines 4508–4688`), `WD-API-001` (`lines 5235–5427`), `WD-ERR-001` (`lines 5884–6063`), and `WD-ARENA-001` (`lines 6272–6429`) — hardcode exact `secp256k1`/`P-256` file paths, struct names (`FnSecp256k1`, `AdditionChain`), C function names (`sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl`), and curve constants (`CURVE_ORDER_SECP256K1`, `CURVE_ORDER_P256`). Adding `Ed25519` or `ML-DSA` under `libs/crypto_ed25519/` or `libs/crypto_mldsa/` would silently return `[]` from every one of these gates.
- **Concrete Mechanism:**
  1. Introduce a canonical JSON manifest schema `docs/crypto-assurance/primitive-manifests/<primitive>.json` (starting with `ecdsa-secp256k1-p256.json`), declaring:
     - `secret_handle_types` & `mbti_paths` (scanned by `WD-API-001` for any `-> Bytes` / `-> String` escape hatch),
     - `redacted_scalar_types` & `immutable_precomp_structs` (scanned by `WD-API-001` for `#derive(...Debug...)` and public mutable arrays),
     - `fail_closed_calls` (`ffi_secret_wipe*`, `.load_into(`, `ftruncate`, `fsync`, `rename`, Makefile `check-*` loops scanned by `WD-ERR-001`),
     - `mlocked_workspaces` (`header`, `min_slot_bytes`, `guarded_c_fns`, `forbidden_stack_types`, `required_ws_helpers` scanned by `WD-ARENA-001`),
     - `ct_source_hygiene_rules` (fixed-window rejection constants, supported-parameter allowlists, banned early-break patterns scanned by `WD-CAG-006`),
     - `raw_fixedarray_ban_pkgs` (closing defect-register entry `crypto-raw-fixedarray-unsafe-ban` by scanning every `libs/crypto_*` package for public `FixedArray` / unchecked `.unsafe_get` / `.unsafe_set` outside allowlisted opaque wrappers).
  2. Refactor `libs/warden/checks.mbt` and `libs/warden/cmd/selune_warden/main.mbt` to iterate over every manifest in `docs/crypto-assurance/primitive-manifests/*.json`, and fail closed (`WD-MANIFEST-001` `[proposed: REC-P0-02]`) if any `libs/crypto_*` library on disk is not owned by a manifest.
- **Files/Subsystems Touched:** `docs/crypto-assurance/primitive-manifests/ecdsa-secp256k1-p256.json` (new), `libs/warden/types.mbt`, `libs/warden/checks.mbt`, `libs/warden/cmd/selune_warden/main.mbt`, `libs/warden/wbtest.mbt`.
- **Acceptance Gate:** Existing ECDSA `WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, and `WD-CAG-006` unit tests pass via the generated manifest; a synthetic mock primitive manifest (`test_ed25519.json`) catches injected `-> Bytes`, `#derive(Debug)`, stack `uint8_t sk[32]`, and `let _ = ffi_secret_wipe` violations without editing Warden source; an unregistered `libs/crypto_mock/` directory triggers `WD-MANIFEST-001`.
- **Risk & Prerequisites:** Schema design must preserve existing comment/literal stripping and AST-like brace matching in `libs/warden/checks.mbt` to avoid regex-bypass loopholes.

---

### `REC-P0-03`: Mandatory Adversarial Quint Negative-Control Gate (`<= 5` Steps)

- **Target Problem (grounded in `v0.3.1` fact):** Abstract protocol specs in `v0.3.0` missed two critical glue defects — lagging `.anchor` silent rollback (`S:F-01`) and unbound 2-step FFI `derive_k -> sign_scalar` key extraction (`F:F-03`) — because POSIX durability and multi-call FFI handle lifetimes were not modeled with adversarial faults. In `5b90d01`, `spec/CustodyWalAnchor.qnt` (`sf01SilentRollback4StepTest` fails in 4 steps, `unverifiedTruncate2StepTest` fails in 2 steps) and `spec/VaultSplitFfiProtocol.qnt` (`ff03LinearKeyExtraction3StepTest` and `ff03ForgeR3StepTest` fail in 3 steps) demonstrated that executable positive/negative Quint suites refute both defects in at most 4 steps.
- **Concrete Mechanism:**
  1. Codify a repository merge invariant (enforced by `./bin/selune warden gate` `[shipped v0.3.1]` and `.github/workflows/ci.yml`): any PR introducing or modifying a stateful FFI protocol (`libs/crypto_ffi/csrc/*`, `ffi/c/*`) or durable custody sink (`libs/crypto_custody/*`, `bindings/wasm-signer/src/*wal*`) must reference a paired Quint spec under `spec/` containing:
     - a parameterized `*Core(INIT_MODE = ...)` module,
     - a `*Safe` module whose invariants pass under `quint test` and `quint run --max-samples=2000 --max-steps=20`,
     - at least one `*Buggy*` negative-control module whose deterministic counterexample `run` test refutes the safety invariant in **`<= 5` steps** (`not(SafetyInv)`), and
     - explicit reachability witnesses (`Wit*`) confirming every adversary action class executes.
  2. Add a pure-MoonBit Quint runner wrapper in `bin/selune` (`./bin/selune formal quint-gate` `[proposed: REC-P0-03]`) that executes `spec/*Glue*.qnt`, `spec/CustodyWalAnchor.qnt`, `spec/VaultSplitFfiProtocol.qnt`, and `models/quint/silverfire_multicore.qnt`, verifies every declared `Buggy*` module violates its target invariant within 5 steps, and emits a pinned `ExternalProofReceipt` (`L1` bounded protocol exploration).
- **Files/Subsystems Touched:** `bin/selune` (`cmd_formal`), `libs/formal_bridge/runner_native.mbt`, `libs/warden/checks.mbt` (presence check against `primitive-manifests/*.json`), `.github/workflows/ci.yml`, `openspec/changes/*/obligations.mars`.
- **Acceptance Gate:** `./bin/selune formal quint-gate` `[proposed: REC-P0-03]` passes on `spec/CustodyWalAnchor.qnt` (`5/5` tests), `spec/VaultSplitFfiProtocol.qnt` (`4/4` tests), and `models/quint/silverfire_multicore.qnt` (`8/8` single-fault mutants `MTM1..MTM8` killed per `openspec/changes/selune-ecdsa/receipts/ecdsa-quint-mutants-receipt.json`); mutating a `Buggy*` test so it fails to trigger `not(SafetyInv)` or exceeds 5 steps causes `quint-gate` to exit nonzero.
- **Risk & Prerequisites:** Reuses the pinned `quint 0.35.0` binary already declared in `toolchain.lock` and provisioned by `scripts/fetch-vendor.sh`.

---

### `REC-P0-04`: Unified `selune ct-gate` Subcommand for All C and Jasmin Primitives

- **Target Problem (grounded in `v0.3.1` fact):** Constant-time static and binary verification is currently fragmented across three separate, curve-specific entry points:
  1. `libs/crypto_ffi/csrc/check_ct_asm.sh` (hardcodes `TARGET_SYMS=("mbcrypto_rfc6979_select_candidate_ct" "mbcrypto_safegcd62_divsteps_ct" "mbcrypto_ct_modinv_u256")`),
  2. `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` (ARM64 field/point 3-lane script checking GCC `.s`, Clang `.s`, and Clang `.ll`), and
  3. `libs/silverfire_ct/objdump_audit.mbt` (linked binary `objdump -d` scanner with hardcoded `default_ct_symbol_substrings()`).
  When Clang 23 lowered branchless `neg_mask` into a secret-dependent branch, only live `dudect` + `objdump` caught it because not every CT C symbol passed through a single uniform multi-compiler assembly + LLVM-IR + linked-`objdump` gate with mandatory negative controls.
- **Concrete Mechanism:**
  1. Ship a single reusable pure-MoonBit subcommand `./bin/selune ct-gate --manifest <primitive-ct.json>` `[proposed: REC-P0-04]` (backed by `libs/silverfire_ct/` and `libs/formal_bridge/`), taking a declarative JSON manifest of CT translation units, symbol lists, allowed loop-bound symbols, and linked binaries.
  2. Execute four fail-closed lanes in one invocation on every target host:
     - **Lane A (GCC `-O2 -S`):** Rejects forbidden conditional jumps/branches (`cbz`/`cbnz`/`tbz`/`tbnz`/`b.<cc>`/`bc.<cc>` on ARM64; `j<cc>`/`j*cxz`/`loop*` on x86-64) and variable-time division (`udiv`/`sdiv`/`div`/`idiv`).
     - **Lane B (Clang `-O2 -S`):** Same ISA ban under Clang 23+ (explicitly catching `neg_mask` branch lowering regressions).
     - **Lane C (Clang `-O2 -S -emit-llvm`):** Rejects `br i1`, `condbr i1`, `switch`, `indirectbr`, `udiv`/`sdiv`/`urem`/`srem`, and `alloca` of secret-sized arrays (`[64 x i32]`, `[32 x i8]`) inside `mlock`ed workspace functions (mechanically enforcing the `4c109af` zero-`alloca` guarantee).
     - **Lane D (Linked binary `objdump -d` + Negative Control):** Runs `libs/silverfire_ct/objdump_audit.mbt` over the exact linked binary SHA-256 and compiles a built-in leaky C control (`if (secret & 1)`) verifying that Lanes A, B, C, and D all reject it.
  3. Emit one canonical `ExternalProofReceipt` (`schema_version = "selune.ct-gate.v1"`) pinning compiler versions, `CFLAGS`, source SHA-256s, and binary SHA-256 (observed compiled-code evidence under the native `L2` cap; does not replace linked-ELF relational `BINSEC/Rel` for `JasminSf018`).
- **Files/Subsystems Touched:** `libs/silverfire_ct/objdump_audit.mbt`, `libs/silverfire_ct/receipt.mbt`, `libs/cli/cmd/` (new `ct-gate` command), `bin/selune` (`cmd_ct_gate`), `libs/crypto_ffi/csrc/check_ct_asm.sh` and `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` (delegated or retired to wrappers), `.github/workflows/ci.yml`.
- **Acceptance Gate:** `./bin/selune ct-gate --manifest docs/crypto-assurance/primitive-manifests/ecdsa-ct-gate.json` `[proposed: REC-P0-04]` passes on both `muninn` (ARM64) and `huginn` (x86-64) across all `114` CT symbols / `31` zero-branch kernels and catches both a seeded `neg_mask` without `mbcrypto_ct_value_barrier_u64` and a seeded `uint32_t w[64]` stack `alloca`.
- **Risk & Prerequisites:** Parser must handle both Clang dotted (`b.ne`) and GCC undotted (`bne`) ARM64 mnemonics plus Armv8.8 `bc.*` and x86-64 Intel/AT&T syntax variants without false positives on public fixed-iteration loop counters (handled via explicit symbol-level `zero_branch` vs. `public_counted_loop` profiles).

---

### `REC-P0-05`: Pre-Cut RC Benchmark Provenance Gate & Automated Receipt-to-Doc Drift Checker

- **Target Problem (grounded in `v0.3.1` fact):** Two recurring failures hit `v0.3.1` immediately before release:
  1. **Unpinned benchmark provenance:** `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` (`schema_version = 2`) logs `toolchains` version strings (`libsecp256k1: "0.8.0"`, `openssl: "OpenSSL 3.6.5"`) and `hw_crypto_flags_present`, but does not pin the actual linked shared-library SHA-256s (`libsecp256k1.so`, `libcrypto.so`, `libgcrypt.so`, `libhogweed.so`), exact `CFLAGS` / `-march` flags used to build `c_bench`, or OpenSSL runtime backend dispatch (`OPENSSL_ia32cap`, `OPENSSL_armcap`, active EVP provider/ASM path).
  2. **Manual receipt-to-doc drift (defect-register entries `stale-metric-drift` [regressed] and `receipt-producer-consumer-fanout-drift` [4× recurrence]):** When T3 `mlock`ed-vault hardening shifted every signing, durable-custody, and multicore median to the Final RC `c4ebcfd` values (superseded figures are held only inside the automated `superseded_numbers` denylist, never in prose), `WD-RCPT-001` only verified balanced JSON syntax (`libs/warden/checks.mbt:3424–3470`), leaving stale figures in `README.md`, `site/silverfire/index.html`, and the [repository wiki](../../../llm-wiki/wiki/overview.md) until a manual purge in `14a7922`.
- **Concrete Mechanism:**
  1. **Provenance-locked benchmark receipts (`schema_version = 3`):** Extend `examples/oracles/ecdsa/bench/c_bench.c` and `run_bench.mjs` to emit a mandatory `provenance` block containing: `git_head`, `git_dirty == false` (enforced under `--rc-cut`), exact `cflags` and `ldflags`, SHA-256 of every linked reference `.so`/`.a` (via `dl_iterate_phdr` / `ldd`), `openssl_caps` (`OPENSSL_ia32cap` / `OPENSSL_armcap` / `EVP_PKEY` provider and active kernel name when available), and `blinding_posture` per engine.
  2. **Canonical metric table + Warden drift gate (`WD-BENCH-001` `[proposed: REC-P0-05]`):** Generate a single compact JSON summary `openspec/changes/selune-ecdsa/receipts/rc-metrics-lock.json` directly from the committed RC receipts (single-core x86-64/ARM64, `silverfire_mt` x86-64/ARM64, `dudect` 4/4, BrowserStack 6/6) together with a `superseded_numbers` denylist from the prior release. Add `WD-BENCH-001` (HIGH) to `libs/warden/checks.mbt` and a deterministic propagator command `./bin/selune docs sync-receipts --check|--apply` `[proposed: REC-P0-05]` that:
     - verifies every receipt SHA-256 embedded in `obligations.mars`, `libs/silverfire_cat/{errors_evidence,presets}.mbt`, `README.md`, `site/silverfire/index.html`, and `docs/silverfire-manual/**` matches live disk receipts (closing `receipt-producer-consumer-fanout-drift`), and
     - validates tagged metric slots (`<!-- metric:k1_verify_x86_us -->16.13<!-- /metric -->` or structured data tables) across `README.md`, `site/`, `docs/silverfire-manual/**`, and any canonical release summary (`rc-metrics-lock.json` / `FINAL-RC-NUMBERS.md`) against `rc-metrics-lock.json` by exact string equality, while scanning those same surfaces against the `superseded_numbers` denylist and failing closed before any release tag (`./bin/selune tag-check`).
- **Files/Subsystems Touched:** `examples/oracles/ecdsa/bench/c_bench.c`, `examples/oracles/ecdsa/bench/run_bench.mjs`, `libs/warden/checks.mbt` (`WD-BENCH-001` & cross-repo receipt-digest fanout check), `libs/silverfire_cat/{errors_evidence,presets}.mbt`, `bin/selune` (`cmd_docs`, `cmd_tag_check`), `README.md`, `site/silverfire/index.html`, `docs/silverfire-manual/**`.
- **Acceptance Gate:** Editing a single benchmark number in `README.md`, `site/silverfire/index.html`, or `docs/silverfire-manual/**` by `0.01 µs`, inserting a denylisted number from `superseded_numbers`, or regenerating one receipt JSON without running `./bin/selune docs sync-receipts --apply` `[proposed: REC-P0-05]` causes `./bin/selune warden gate` and `./bin/selune tag-check` to fail with `WD-BENCH-001`.
- **Risk & Prerequisites:** HTML comments or structured data attributes keep rendered Markdown and HTML clean while avoiding regex fragility on prose numbers; requires adding the `provenance` block to `c_bench.c` and `run_bench.mjs` before the next RC cut.

---

### `REC-P0-06`: Warden Staleness Gates for Knowledge Graph, Ontologies & Diátaxis Manual

- **Target Problem (grounded in `v0.3.1` fact):** `graphify-out/GRAPH_REPORT.md` records `Built from commit: 5b90d017`, and `docs/architecture/selune-ontology.json` records `source_rev: v031-unified-ontology-v7-5b90d0172312` (`207` nodes, `620` edges), while `HEAD` moved two commits ahead (execution `c4ebcfd`, publication `14a7922`) and `docs/jasmin-crypto/jasmin-ontology.json` + `docs/audit-governance/audit-ontology.json` remain at `2026-12-01` revisions. Without an automated staleness check, the knowledge graph, JSON ontologies, [repository wiki](../../../llm-wiki/wiki/overview.md), and `docs/silverfire-manual/` silently drift from live packages and receipts—yet blindly committing large auto-generated dumps on every micro-commit bloats Git history.
- **Concrete Mechanism:**
  1. Add two lightweight, pure-MoonBit Warden checks (`WD-KG-001` and `WD-DOC-001` `[proposed: REC-P0-06]`) wired into `./bin/selune warden tick` (WARN on feature commits) and `./bin/selune warden gate` / `./bin/selune tag-check` (HIGH blocking on release cuts):
     - **`WD-KG-001` (Graph & Ontology Integrity):**
       - Verifies every `file_path` property in `docs/architecture/selune-ontology.json`, `docs/jasmin-crypto/jasmin-ontology.json`, and `docs/audit-governance/audit-ontology.json` exists on disk (`0` dangling paths) and every `libs/*` package directory is represented as a `Package` node in `selune-ontology.json`.
       - Checks `graphify-out/GRAPH_REPORT.md` commit freshness against the latest structural commit (commits modifying `libs/`, `proofs/`, `spec/`, `ffi/`, `bindings/`) and enforces a hard size ceiling (`graphify-out/` tracked artifacts limited to compact `GRAPH_REPORT.md` + `graph.json`; zero PNG/HTML/cache bloat via `.gitignore`).
     - **`WD-DOC-001` (Diátaxis & Repository Wiki Link/Hygiene Integrity):**
       - Scans `docs/silverfire-manual/**/*.md` and `llm-wiki/wiki/**/*.md` for broken relative Markdown links, ignored-by-`.gitignore` link targets, empty stub headings (`DX-WORK-02`/`DX-WORK-03`), missing Diátaxis quadrant header declarations (`DX-COMP-01`), and stale `docs/diataxis-framework/sources/MANIFEST.sha256` checksums.
       - Runs `./bin/selune wiki lint` `[shipped v0.3.1]` and `./bin/selune wiki sim lint` `[shipped v0.3.1]` inside `warden gate`.
  2. Schedule `graphify update .` `[shipped v0.3.1]` and ontology refresh at milestone/release boundaries rather than per micro-commit, keeping Git packfile growth bounded.
- **Files/Subsystems Touched:** `libs/warden/checks.mbt`, `libs/warden/cmd/selune_warden/main.mbt`, `libs/warden/wbtest.mbt`, `bin/selune` (`cmd_tag_check`), `.gitignore`, `docs/architecture/selune-ontology.json`, `docs/silverfire-manual/`.
- **Acceptance Gate:** Removing a referenced file, matching a published chapter against `.gitignore`, or breaking one relative link in `docs/silverfire-manual/README.md` triggers `WD-DOC-001`; adding a new `libs/crypto_foo/` directory without an ontology node triggers `WD-KG-001`; tracked size of `graphify-out/` stays below a 15 MiB ceiling check (currently `12 MiB`).
- **Risk & Prerequisites:** Pure file-existence, JSON key-scan, `.gitignore` check, and relative-link resolution in MoonBit with no external dependencies beyond `git` and the existing `wiki-tool` binary.

---

## 3. Priority Tier P1 — `v0.3.2` Open-Row Closure (`JasminSf002`, `JasminSf018`) & `v0.4.0` Multi-Primitive Factory

The first two Tier P1 items (`REC-P1-01` and `REC-P1-02`) are scheduled for **`v0.3.2`** under the **native `L2` cap** to close the two open `v0.3.1` Jasmin implementation rows (`JasminSf002` build-reproducibility parity and `JasminSf018` linked-ELF relational CT). The remaining two items (`REC-P1-03` and `REC-P1-04`) target **`v0.4.0`** to add matched-blinding benchmarks and parameterize the assurance stack for `Ed25519`, `BLS12-381`, `ML-DSA`, and `ML-KEM`.

### `REC-P1-01`: Resolve `p256_point_pub.s` Cross-Host Byte Parity (`JasminSf002`)

- **Target Problem (grounded in `v0.3.1` fact):** In `openspec/changes/selune-jasmin-silverfire/obligations.mars` (`lines 61–74`) and `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` (`lines 276–286`, `395–405`), `8/9` Jasmin `v2026.09.0` assembly artifacts compile byte-identically on `muninn` (ARM64) and `huginn` (x86-64), but `gen/x86_64/p256_point_pub.s` produces two different SHA-256 digests (`e5f48125...28c2` on aarch64 vs. `356e5a0f...9908` on x86-64). Root cause: an OCaml `Hashtbl` UID tie-break in Jasmin's variable-renaming pass triggered by branchy public control flow in `jazz/x86_64/p256_point_pub.jazz`. This single exception keeps `JasminSf002` `status open` as a `v0.3.2` build-reproducibility gap under the native `L2` cap.
- **Concrete Mechanism:**
  1. **Immediate Refactor (Source-Level Canonicalization):** Diff the two emitted assembly files (`muninn` vs. `huginn`) to isolate the exact basic blocks/registers experiencing renaming tie-breaks in `libs/crypto_jasmin/jazz/x86_64/p256_point_pub.jazz`. Refactor colliding temporary names/nested branch blocks into explicit, uniquely named non-shadowed Jasmin stack/reg locals (mirroring `secp256k1_point_pub.jazz`, which already achieves cross-host byte parity) and re-verify with `make -C libs/crypto_jasmin check-repro` `[shipped v0.3.1]` on both `muninn` and `huginn`.
  2. **Upstream & Manifest Hardening:** File a minimal reproducer upstream against `jasmin-lang/jasmin` (replacing unstable `Hashtbl` iteration order with deterministic `Map` / UID sort during renaming), remove the `host_pinned_exception` carve-out from `JASMIN-MANIFEST.json` and `libs/crypto_jasmin/Makefile`, and close `JasminSf002` as **`L2` deterministic build-reproducibility evidence** (`x-evidence.lane "native-test"`, without raising the native `L2` cap) once `9/9` targets match byte-for-byte.
  3. **Policy for New Primitives:** Enforce `dual_host_bit_identical == true` as a hard CI gate for every future `.jazz` kernel (`Ed25519`, `BLS12-381`, `ML-DSA`, `ML-KEM`) — zero new host-pinned exceptions permitted.
- **Files/Subsystems Touched:** `libs/crypto_jasmin/jazz/x86_64/p256_point_pub.jazz`, `libs/crypto_jasmin/gen/x86_64/p256_point_pub.s`, `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`, `libs/crypto_jasmin/Makefile` (`check-repro`), `openspec/changes/selune-jasmin-silverfire/obligations.mars` (`JasminSf002`).
- **Acceptance Gate (`v0.3.2`):** `make -C libs/crypto_jasmin check-repro` `[shipped v0.3.1]` yields one identical SHA-256 across both `muninn` (`aarch64`) and `huginn` (`x86_64`) for `9/9` `.s` files (`dual_host_bit_identical_count == "9/9"`), `test_p256_point` passes `10,000+` OpenSSL differential vectors with zero verify-latency regression (`<= 29.09 µs` x86-64), and `./bin/selune mars check openspec/changes/selune-jasmin-silverfire/obligations.mars --fresh` `[shipped v0.3.1]` validates `JasminSf002` with zero gap-waiver at `L2` reproducibility scope.
- **Risk & Prerequisites:** Requires dual-host rebuild access on `muninn` and `huginn`; if the tie-break arises inside Jasmin's register allocator rather than source-level shadowing, an upstream deterministic-sort patch pinned in `toolchain.lock` provides the fallback.

---

### `REC-P1-02`: Linked-ELF `BINSEC/Rel` CI Lane Closing `JasminSf018`

- **Target Problem (grounded in `v0.3.1` fact):** `JasminSf018` (`openspec/changes/selune-jasmin-silverfire/obligations.mars:325–338`) remains `status open` (`x-evidence.lane "binsec"`, deferred to `v0.3.2` under the native `L2` cap). While `4/4` dual-host `dudect` receipts (`bf99c7a7`) provide `L0` empirical statistical timing evidence and `objdump` disassembly (`0` leaks across `114` CT symbols) provides static binary inspection, neither proves secret-independence across all $2^{256}$ scalar inputs, nor can source-level C checks prove that Clang 23 / GCC 16 did not dead-store-eliminate `mbcrypto_secure_zero` or introduce secret-dependent memory indexing across linked call boundaries (`mbcrypto.o` + `sf_jasmin_ct_bridge.o` + `secp256k1_point_ct.o` + `p256_point_ct.o`).
- **Concrete Mechanism:**
  1. Provision user-space `BINSEC/Rel 0.11.3` + `unisim_archisec` + `Bitwuzla 0.11.0` on both `muninn` (ARM64 via `opam`) and `huginn` (x86-64 via `opam` or pinned container digest), pinning versions and hashes in `toolchain.lock`.
  2. Author deterministic `BINSEC/Rel` DBA scripts under `tools/binsec/` covering:
     - **Control-flow & memory-address CT (`-sse -checkct`):** Linked ARM64 and x86-64 ELFs for `sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl`, `mbcrypto_rfc6979_select_candidate_ct`, `mbcrypto_ct_modinv_u256`, `ct_comb_select_row32`, and Jasmin `sfj_{k1,p256}_sign_core_ct`. Reject any unmodeled instruction or silent exit (`JasminSf018` note).
     - **Secret-erasure check (`check secret erasure`):** Verify that every byte of `sf_sign_workspace_t` (`768 B`) and `k_out` is provably overwritten with `0x00` on both normal return and error-exit paths in the final compiled machine code.
     - **Mandatory leaky positive controls:** Compile deliberately leaky ELFs (secret-dependent branch on bit 0, secret-indexed table load, omitted `mbcrypto_secure_zero`) and verify `BINSEC/Rel` reports `Program status is : insecure` on every control.
  3. Wire `./bin/selune formal binsec` `[proposed: REC-P1-02]` (`libs/formal_bridge/runner_native.mbt`) to execute both architectures, emit `ExternalProofReceipt` (`backend: BinsecRelCt | BinsecSecretErasure`, `host_arch`), and bind the receipts into `openspec/changes/selune-jasmin-silverfire/obligations.mars` (`JasminSf018`).
- **Files/Subsystems Touched:** `toolchain.lock`, `scripts/fetch-vendor.sh`, `tools/binsec/*.cfg` (new), `libs/formal_bridge/runner_native.mbt`, `libs/formal_bridge/bundle.mbt`, `openspec/changes/selune-jasmin-silverfire/obligations.mars` (`JasminSf018`), `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json`, `.github/workflows/ci.yml` (nightly/release lane).
- **Acceptance Gate (`v0.3.2`):** `./bin/selune formal binsec` `[proposed: REC-P1-02]` returns `UnboundedProved` (or an explicitly documented bounded scope if symbolic loop bounds apply, never silently promoted) on both ARM64 and x86-64 linked ELFs, catches `100%` of seeded leaky/unwiped positive controls, rejects any unmodeled opcode, and closes `JasminSf018` under the native `L2` cap in `./bin/selune mars check openspec/changes/selune-jasmin-silverfire/obligations.mars --fresh` `[shipped v0.3.1]` with zero diagnostics (while keeping `JasminSf023` and `JasminSf024` permanently open).
- **Risk & Prerequisites:** Requires `BINSEC/Rel` + `unisim_archisec` + `Bitwuzla` pinned in `toolchain.lock` on both hosts; full 256-bit scalar loops can hit symbolic path/memory budgets unless factored modularly (verify per-phase straight-line kernels + full 32-entry comb scan + erasure wrapper, using `systemd-run --user --scope -p MemoryMax=16G` and explicit `assumptions[]` for kernel syscalls such as `mlock`).

---

### `REC-P1-03`: Matched-Blinding Benchmark Mode & Reference-Dispatch Pinning

- **Target Problem (grounded in `v0.3.1` fact):** As disclosed in root `README.md:983` (methodology note 3) and `examples/oracles/ecdsa/bench/c_bench.c:1216`, `libsecp256k1 v0.8.0` runs steady-state signing with context randomization (`secp256k1_context_randomize`), whereas Silverfire's native comb runs without scalar/point blinding (while `libs/crypto_wasm_signer/blinding.mbt` already implements 384-bit fixed-width scalar blinding `K = k + r1 * n`, multiplicative inversion blinding, and additive private-key sharing). The OpenSSL `3.6.5` `P-256` backend dispatch is not recorded in the `v0.3.1` receipts. Without matched-posture benchmarking and recorded backend dispatch, readers cannot separate raw arithmetic speed from blinding defense-in-depth cost or verify which OpenSSL `P-256` kernel executed.
- **Concrete Mechanism:**
  1. Add an opt-in native scalar/point blinding profile to `libs/crypto_ffi/csrc/mbcrypto.c` and `libs/crypto_jasmin/` (porting the proved 384-bit scalar blinding + multiplicative inversion blinding scheme from `libs/crypto_wasm_signer/blinding.mbt` into the `mlock`ed workspace, expanding `MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES` under `WD-ARENA-001`).
  2. Extend `examples/oracles/ecdsa/bench/c_bench.c` and `run_bench.mjs` with two explicit benchmark modes recorded in `ecdsa-benchmarks*.json`:
     - `unblinded_kernel`: `libsecp256k1` without `secp256k1_context_randomize` vs. Silverfire native unblinded comb (pure arithmetic comparison).
     - `blinded_hardened`: `libsecp256k1` with `secp256k1_context_randomize` vs. Silverfire native with scalar + inversion blinding enabled (matched hardened custody comparison).
  3. Capture and record exact OpenSSL runtime dispatch (active `P-256` backend/kernel name when captured, `OPENSSL_ia32cap` / `OPENSSL_armcap`, and active EVP provider) inside the JSON receipt so silent fallback to portable C OpenSSL cannot go unrecorded.
- **Files/Subsystems Touched:** `libs/crypto_ffi/csrc/mbcrypto.c`, `libs/crypto_ffi/csrc/mbcrypto.h`, `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c`, `examples/oracles/ecdsa/bench/c_bench.c`, `examples/oracles/ecdsa/bench/run_bench.mjs`, `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks*.json`.
- **Acceptance Gate (`v0.4.0`):** `run_bench.mjs` produces both `unblinded_kernel` and `blinded_hardened` columns with `self_check_checksum` parity (`1305428567` on identical vectors), `4/4` `dudect` receipts stay `Admitted` (`max |t| < 4.5`) with blinding active, and `ecdsa-benchmarks*.json` records non-empty OpenSSL backend-dispatch and shared-library SHA-256 fields.
- **Risk & Prerequisites:** Additive blinding requires fail-closed CSPRNG entropy injection (`getrandom(2)`) inside the guarded vault and updating CBMC harnesses (`tools/cbmc/harness_mbcrypto_arena.c`) for the expanded workspace slot.

---

### `REC-P1-04`: Primitive-Family Factory Packs (`Ed25519`, `BLS12-381`, `ML-DSA`, `ML-KEM`)

- **Target Problem (grounded in `v0.3.1` fact):** Silverfire's `v0.3.1` assurance machinery solved deep problems for 256-bit Weierstrass ECDSA (`secp256k1` / `P-256`), but upcoming Selûne primitives introduce structurally new invariant classes that ECDSA rules alone do not catch:
  - **`Ed25519` (RFC 8032 / ZIP-215):** Cofactor-8 small-subgroup torsion, non-canonical `R`/`A` encodings, SHA-512 clamping/expansion, and consensus verification semantics (strict vs. ZIP-215 batch parity).
  - **`BLS12-381` (Cardano Plutus / CIP-381):** 381-bit prime field `Fp` (`6×64` limbs), quadratic/sextic/dodecic extension towers (`Fp2`/`Fp6`/`Fp12`), `G1`/`G2` subgroup membership checks (endomorphism-accelerated vs. cofactor clearing), Miller loop + final exponentiation, and hash-to-curve (`RFC 9380`).
  - **Post-Quantum `ML-DSA` (FIPS 204) & `ML-KEM` (FIPS 203):** NTT polynomial rings (`Z_q[X]/(X^256+1)`), Montgomery/Barrett coefficient bounds, **rejection-sampling timing leaks** (exact analogue of `SF-01` RFC 6979 early-break leaks), implicit-rejection FO transform (`ML-KEM`), and multi-KiB `mlock`ed signing workspaces (`>= 16–64 KiB` vs. ECDSA's `768 B`).
- **Concrete Mechanism:**
  1. Generalize `libs/crypto_ffi/csrc/mbcrypto.c` vault arenas from a single fixed `768 B` signing scratch size to **tiered page-aligned `mlock`ed workspace classes** (`SMALL_1K` for ECDSA/Ed25519, `MEDIUM_8K` for BLS12-381, `LARGE_64K` for ML-DSA/ML-KEM) with per-class `WD-ARENA-001` floor assertions in the primitive manifest.
  2. Add three family-specific negative-invariant rule packs to `libs/warden/` + `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`:
     - **`CAG-ED` (Twisted Edwards):** Enforce canonical point/scalar decoding, explicit cofactor policy enum (`StrictRfc8032` vs. `Zip215Batch`), and zero secret-dependent SHA-512 clamping branches.
     - **`CAG-PAIR` (Pairing Curves):** Enforce mandatory `G1`/`G2` prime-order subgroup checks on every untrusted input, point-at-infinity identity handling in Miller loops, and `Fp12` cyclotomic inversion zero guards.
     - **`CAG-PQ` (Lattice Post-Quantum):** Enforce constant-time NTT butterfly and coefficient centering, fixed-budget or provably public-abort rejection sampling (banning secret-dependent norm-check short-circuits in `ML-DSA` signing), and constant-time FO implicit rejection in `ML-KEM` decapsulation (using `mbcrypto_ct_value_barrier_u64` + `selune ct-gate` `[proposed: REC-P0-04]`).
  3. Provide a MoonBit generator subcommand `./bin/selune init-primitive <name> --family weierstrass|edwards|pairing|lattice` `[proposed: REC-P1-04]` that emits the manifest, MARS ledger skeleton, Quint template, and directory layout matching the Section 5 exit criteria.
- **Files/Subsystems Touched:** `libs/crypto_ffi/csrc/mbcrypto.{h,c}`, `libs/warden/checks.mbt`, `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`, `docs/crypto-assurance/crypto-hard-gate-checklist.json`, `docs/crypto-assurance/primitive-manifests/`, `libs/cli/cmd/`.
- **Acceptance Gate (`v0.4.0`):** `Ed25519` (first pilot under `REC-P1-04`) satisfies all 8 Factory Blueprint exit gates in Section 5 — including Wycheproof `ed25519_test.json`, `ZIP-215` edge vectors, `./bin/selune ct-gate` `[proposed: REC-P0-04]`, `4/4` dual-host `dudect`, CBMC, adversarial Quint, and `./bin/selune mars check openspec/changes/selune-ed25519/obligations.mars --fresh` `[shipped v0.3.1]` with `0` diagnostics — with zero edits to core Warden engine code.
- **Risk & Prerequisites:** Depends on `REC-P0-02` (manifest-driven Warden packs) and `REC-P0-04` (`selune ct-gate`); `ML-DSA` rejection-sampling aborts reveal the *attempt count* by design (public abort), so CT specifications must cleanly separate permitted public rejection events (after binding to a fresh uniform mask) from banned secret-polynomial timing leaks.

---

## 4. Priority Tier P2 — Long-Horizon Machine-Code Equivalence & Supplementary Evidence (Native `L2` Cap)

These three investments add machine-code-level safety, functional-equivalence, and symbolic evidence beneath the native `L2` cap; none promotes a permanently open `NonUpgradableEvidence` boundary (`JasminSf023`, `JasminSf024`, `WasmSign030/047/048/049`, `A1–A5`). Any future kernel-checked proof linking compiled artifacts to a formal theorem must be introduced as a **distinct new MARS proposition** pinned to its own artifact and compiler-release digests rather than upgrading an existing `NonUpgradableEvidence` row.

### `REC-P2-01`: Full-Loop `jasmin-checksafety` Across Point Loops and ARMv8-A

- **Target Problem (grounded in `v0.3.1` fact):** In `libs/crypto_jasmin/Makefile` (`lines 200–243`), `jasmin-checksafety` (Apron + PPL abstract interpretation) verifies `26/26` x86-64 straight-line field exports (`K1_FP`, `K1_FN`, `P256_FP`, `P256_FN`), while **both** x86-64 point kernels (`secp256k1_point_ct.jazz`, `p256_point_ct.jazz`, which contain scalar-multiplication loops and comb table indexing) and **all** ARMv8-A Jasmin leaves (`sfj_arm_leaves.jazz`, `gap:armv8a-no-checksafety` in `jasmin-ontology.json`) lack `jasmin-checksafety` discharge in Jasmin `v2026.09.0`.
- **Concrete Mechanism:**
  1. **x86-64 Point Loops:** Structure scalar-multiplication loop counters and comb table offsets in `secp256k1_point_ct.jazz` and `p256_point_ct.jazz` with explicit loop-unroll/relational-domain hints (`--param` ranges, split comb-scan helper slices) so Apron/PPL converges on `100%` of x86-64 CT point exports within a bounded memory scope (`MemoryMax=16G`), verifying zero out-of-bounds table accesses and zero uninitialized reads across full signing loops.
  2. **ARMv8-A Upstream Tracking & Interim Compensation:** Track upstream `jasmin-lang/jasmin` ARMv8-A `jasmin-checksafety`, `UMULH`, and `SBCS` lowering (`gap:armv8a-no-umulh`, `gap:armv8a-no-sbcs`, `gap:armv8a-no-checksafety`). Until upstream lands, maintain CBMC + Bitwuzla (`--unwinding-assertions`) over `libs/crypto_jasmin/csrc/aarch64/*.c` as the explicit `L2` safety backstop, migrating ARM64 point kernels to pure Jasmin once ARMv8-A `UMULH`/`SBCS` + `jasmin-checksafety` ship.
- **Files/Subsystems Touched:** `libs/crypto_jasmin/jazz/x86_64/{secp256k1,p256}_point_ct.jazz`, `libs/crypto_jasmin/Makefile` (`check-jasmin-x86`, `check-jasmin-arm`), `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`, `openspec/changes/selune-jasmin-silverfire/obligations.mars`.
- **Acceptance Gate:** `make -C libs/crypto_jasmin check-jasmin-x86` `[shipped v0.3.1]` runs `jasmin-checksafety` cleanly (`0` alarms) on `100%` of x86-64 field and CT point exports (`30/30` DOIT+SCT+Safety) with receipts pinned in `JASMIN-MANIFEST.json`; ARMv8-A safety receipts update upon upstream Jasmin toolchain bump in `toolchain.lock`.
- **Risk & Prerequisites:** ARMv8-A support is gated on upstream `jasmin-lang/jasmin`; Apron polyhedra/octagons can time out on deeply unrolled point loops unless decomposed into modular safety-checked helper slices (comb select, affine/Jacobian add, doubling, inversion).

---

### `REC-P2-02`: Certified EasyCrypt / Coq / Lean Equivalence Bridges Bound to MARS `code_pin`s

- **Target Problem (grounded in `v0.3.1` fact):** Today, Lean 4 (`spec/ecdsa_algebra_proofs.lean`, `spec/silverfire_field_bv_proofs.lean`, `spec/wasm_signing_algebra_proofs.lean`) proves abstract elliptic-curve algebra, limb carry bounds, and blinding equations at `L3` model scope, while the shipped x86-64 Jasmin assembly (`libs/crypto_jasmin/gen/x86_64/*.s`) and flat `9×29` MoonBit arithmetic (`libs/crypto_field/fe9.mbt`) are linked to those theorems via differential testing (`1,938/1,938` Wycheproof v1 across 5 pinned files [`EvOracleReplayFourTarget`, digest `e65dc387`], `10,000+` OpenSSL vectors, `2,797,493` Tribble inputs). Two upstream gaps — `gap:jazzline-not-in-202609` (Jasmin-to-CryptoLine/EasyCrypt extraction not yet merged in `v2026.09.0`) and `moonbitlang/moonbit-docs#1384` (`moonc prove` rejects unsigned bitwise operators `& | ^ << >> .lnot()` with `Error [4207]`) — sustain this gap.
- **Concrete Mechanism:**
  1. **Jasmin Assembly -> Functional Equivalence (`jasmin2ec` + `CryptoLine`):**
     - Run `jasmin2ec` (`v2026.09.0`, already indexed in `jasmin-ontology.json`) to extract EasyCrypt `2026.07` models of `secp256k1_fp`, `secp256k1_fn`, `p256_fp_mont`, and `p256_fn_mont` and prove algebraic congruence $\bmod p$ / $\bmod n$ against canonical big-integer specifications (or extract to `CryptoLine` `.cl` via Jazzline / ELF `x86_64.rules` and discharge with `Singular` Gröbner basis + `Bitwuzla` under `./bin/selune formal cryptoline` `[proposed: REC-P2-02]`).
     - Bind each `.ec` / `.cl` proof artifact directly to the exact `code_pin` SHA-256 of both the `.jazz` source and the generated `.s` file inside `openspec/changes/selune-jasmin-silverfire/obligations.mars` using MARS 1.0 `proof cryptoline` / `proof easycrypt` lanes (`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`, Section 4.2).
  2. **MoonBit Emitted C -> Algebraic Equivalence (`CryptoLine` / `SAW` + `moonbitlang/moonbit-docs#1384`):**
     - Immediately: run `./bin/selune formal extract-c` `[proposed: REC-P2-02]` + `CryptoLine` (`Singular` + `Bitwuzla`) on `libs/crypto_field/fe9.mbt` emitted C/ELF (`fe9_secp_mul`, `fe9_secp_reduce_d17`, `fe9_p256_reduce_d17`) and `SAW 1.6` on `huginn` (LLVM bitcode equivalence against Cryptol reference) to discharge `L2` algebraic soundness on the shipped compiled code.
     - Medium-term (when upstream `moonbitlang/moonbit-docs#1384` lands): migrate `proofs/crypto/{ecdsa_kernels,mont_fe9_kernels}.mbt` directly into `libs/crypto_field/kernels/` (`proof_enabled = true`) and eliminate the bitwise proof mirrors.
  3. **Lean Bridge Discipline:** Keep Lean 4 standard-axiom kernel proofs (`propext`, `Classical.choice`, `Quot.sound`, `0 sorry`) as the `L3` mathematical model anchor, linking exported EasyCrypt/CryptoLine postconditions to the Lean `EcdsaAlgebra` theorem preconditions via explicit MARS assumption-closure edges (`admits` / `backs`) without elevating unlinked implementation rows past `L2`.
- **Files/Subsystems Touched:** `libs/formal_bridge/{adapters,bundle,runner_native}.mbt`, `libs/mars/src/{syntax/parser,checker/checker}.mbt` (optional `easycrypt` lane), `tools/cryptoline/*.cl`, `tools/easycrypt/*.ec`, `openspec/changes/selune-jasmin-silverfire/obligations.mars`, `openspec/changes/selune-ecdsa/obligations.mars`.
- **Acceptance Gate:** All four x86-64 field kernels (`sfj_k1_fp_mul`, `sfj_k1_fn_mul`, `sfj_p256_fp_mul_mont`, `sfj_p256_fn_mul`) and `fe9_{secp,p256}_mul` carry `UnboundedProved` `CryptoLine`/`EasyCrypt` receipts with `100%` passing negative controls (e.g., dropped carry bit refuted), exact live `code_pin` SHA-256 match, and `0` diagnostics from `./bin/selune mars check openspec/changes/selune-jasmin-silverfire/obligations.mars --fresh` and `./bin/selune mars check openspec/changes/selune-ecdsa/obligations.mars --fresh` `[shipped v0.3.1]`.
- **Risk & Prerequisites:** Requires `CryptoLine` (`Singular` + `Bitwuzla`) or `EasyCrypt 2026.07` pinned in `toolchain.lock`, plus upstream `moonbitlang/moonbit-docs#1384` for direct bitwise `moon prove`; prioritize automated `CryptoLine` Gröbner-basis proofs on 4×64 / 9×29 field kernels before point-level EasyCrypt proofs.

---

### `REC-P2-03`: Upstream CT-Preservation Tracking & Linear-Wasm Symbolic Gate

- **Target Problem (grounded in `v0.3.1` fact):** `JasminSf023` (silicon `DOITM`/`PSTATE.DIT` `A4`, `obligations.mars:400–414`) and `JasminSf024` (unlinked `v2026.09.0` Coq CT preservation, `obligations.mars:416–430`) are permanently `NonUpgradableEvidence` (`x-evidence.upgradable "false"`); this item adds supplementary evidence and promotes neither. Likewise, inside the dedicated linear-memory Wasm signer (`libs/crypto_wasm_signer/`, `231,718 B`), `libs/crypto_wasm_signer/prove_kernels/` discharges `moon prove` contracts and BrowserStack verifies `6/6` desktop/mobile targets (`ws_clear` + `4 MiB` host-readback wipe `OR = 0`, `90/90` locally verified), while the emitted `.wasm` bytecode itself has no symbolic trap-freedom or memory-bounds check and host boundaries `WasmSign030/047/048/049` remain permanently `NonUpgradableEvidence` (`x-evidence.upgradable "false"`).
- **Concrete Mechanism:**
  1. **Upstream Coq CT-Preservation Tracking (Distinct Future Proposition):** Preserve `JasminSf023` and `JasminSf024` permanently open at `x-evidence.upgradable "false"` as the `v2026.09.0` boundary records. Track upstream Formosa/Jasmin releases; if a future release links a machine-checked CT-preservation theorem into its Coq extraction build, verify that proof cone inside a pinned hermetic CI container (`coqchk`), bind its checked `.vo` digest into `JASMIN-MANIFEST.json`, and record the result under a **distinct new MARS proposition** scoped strictly to that compiler release and artifact set. Until then, pair `jasmin-ct` with `REC-P1-02` (`BINSEC/Rel` on the final linked ELF, closing `JasminSf018` at `L2`).
  2. **Linear-Wasm Symbolic Gate (`libs/crypto_wasm_signer/`):** Add an optional isolated linear-Wasm symbolic check (e.g., `Owi` CLI invoked out-of-process over the `231,718 B` `wasm` linear-memory artifact—strictly linear Wasm, never `wasm-gc`, keeping AGPL tooling strictly external CLI-only) checking absence of unreachable traps, integer division-by-zero, and linear-memory out-of-bounds accesses across `libs/crypto_wasm_signer/wasm_export/export.mbt`, while keeping `WasmSign030/047/048/049` permanently non-upgradable.
- **Files/Subsystems Touched:** `openspec/changes/selune-jasmin-silverfire/obligations.mars` (new future-release proposition only; `JasminSf023`/`024` untouched), `openspec/changes/selune-wasm-signing/obligations.mars`, `libs/crypto_wasm_signer/scripts/`, `libs/formal_bridge/adapters.mbt`.
- **Acceptance Gate:** `JasminSf023`, `JasminSf024`, and `WasmSign030/047/048/049` retain `status open` and `x-evidence.upgradable "false"`; if a future Jasmin release ships a machine-linked CT-preservation cone, `coqchk` exits `0` and binds its `.vo` digest as supplementary evidence under a new compiler-pinned proposition; for linear-Wasm, symbolic execution checks all exported ABI entry points with `0` traps and catches a seeded out-of-bounds write positive control.
- **Risk & Prerequisites:** Coq CT-preservation tracking is gated on upstream Formosa/Jasmin releases; linear-Wasm symbolic checking requires pinning the external CLI verifier outside the core MIT/Apache build closure and preserving Selûne's strict non-upgradable lattice so host-OS, silicon, and browser-engine boundaries (`A4`, `JasminSf023`, `JasminSf024`, `WasmSign030/047/048/049`) are never falsely promoted.

---

## 5. Pillar 4 — Repeatable "Crypto Primitive Factory" Blueprint (8-Step Exit Specification)

Each stage below defines the required deliverables and fail-closed exit criteria for onboarding a new cryptographic primitive (`Ed25519`, `BLS12-381`, `ML-DSA`, `ML-KEM`) onto Selûne's assurance stack without rediscovering `v0.3.1` failure modes. Every command is tagged `[shipped v0.3.1]` when available in the current repository or `[proposed: REC-...]` when introduced by this roadmap.

### Step 1 — Directory Layout, Nominal Types & Primitive Manifest

Step 1 is complete when pure portable MoonBit algebra, native C11/Jasmin acceleration, proof kernels, adversarial models, and linear-Wasm signing are physically separated so verify-only workers (`selune_mcw`) can never link secret symbols (`nm -a == 0`):

```text
libs/crypto_<prim>/                  # Portable 4-target MoonBit (native, wasm-gc, wasm, js)
├── moon.mod / moon.pkg              # Strict nominal types; zero pub FixedArray / unsafe_*
├── types.mbt                        # Nominal Fp / Fn / PublicKey / Signature (redacted Debug)
├── verify.mbt                       # Public verification path (zero secret imports)
├── kernels/                         # Direct proof_enabled = true subpackage (zero mirror drift)
│   ├── moon.pkg                     # proof_enabled = true
│   └── kernels.mbt                  # Pure integer/bounds guards proved by moon prove
libs/crypto_jasmin/
├── jazz/{x86_64,aarch64}/<prim>_*.jazz
├── csrc/{x86_64,aarch64}/<prim>_{pub,ct}.c
└── gen/{x86_64,aarch64}/<prim>_*.s  # Dual-host SHA-256 pinned in JASMIN-MANIFEST.json
libs/crypto_wasm_signer_<prim>/      # Dedicated linear-memory Wasm signer (targets: wasm, native only)
├── compile_fail_fixtures/{js_reject,wasm_gc_reject}/
├── prove_kernels/                   # Direct proof_enabled = true wipe/framing/bounds kernels
└── wasm_export/                     # Flat linear-memory ABI + ws_clear() & host-readback check
proofs/crypto/<prim>_kernels.mbt     # Only for bitwise kernels blocked by moonbitlang/moonbit-docs#1384 (+ @mirror-of)
spec/<prim>_algebra_proofs.lean      # Lean 4 standard-axiom L3 model proofs (0 sorry)
spec/<Prim>GlueProtocol.qnt          # Adversarial FFI / custody Quint model + <=5-step Buggy control
openspec/changes/selune-<prim>/
├── requirements.json                # EARS requirements (DrWatt schema)
├── obligations.mars                 # MARS 1.0 ledger (1 primary evidence lane per row)
└── receipts/                        # Provenance-locked JSON receipts (CT, bench, formal, E2E)
docs/crypto-assurance/primitive-manifests/<prim>.json  # Drives WD-API/ERR/ARENA/CAG/CT-GATE [proposed: REC-P0-02]
examples/oracles/<prim>/{bench,ct,wycheproof}/
```

**Step-1 Exit Criteria:**
- No secret scalar, nonce, seed, or signing key struct carries `#derive(Debug)` or `#derive(Show)`; each implements explicit `"<redacted>"` formatting.
- No public function exposes `ScopedSecretBuffer | VaultHandle -> Bytes`; secret handles stay inside the `mlock`ed C11 arena and return only public outputs (signature bytes, public key bytes).
- `docs/crypto-assurance/primitive-manifests/<prim>.json` `[proposed: REC-P0-02]` is registered before writing C or Jasmin code so Warden gates fire on the first edit (scaffolded via `./bin/selune init-primitive <name> --family weierstrass|edwards|pairing|lattice` `[proposed: REC-P1-04]`).

---

### Step 2 — MARS 1.0 Obligation Skeleton (`openspec/changes/selune-<prim>/obligations.mars`)

Step 2 is complete when the primitive ships a valid `mars 1.0` ledger enforcing **strictly one primary evidence lane per atomic requirement** (`FM-Q2`), explicit non-upgradable hardness/PRF/hardware trust boundaries (`A1`–`A5`), `code_pin` SHA-256 locks, and mandatory `witness` + `drop` non-vacuity pairs:

```text
mars 1.0
module Selune<Prim> version 0.1.0
source drwatt "requirements.json"
lean-import <Prim>AlgebraProofs from "../../../spec/<prim>_algebra_proofs.lean" sha256 "<64-hex>"
lean-import ProofAudit from "../../../spec/ProofAudit.lean" sha256 "<64-hex>"

policy NoSorry:
  THE MODULE SHALL NOT USE `sorryAx`
end

policy NoCustomAxioms:
  THE MODULE SHALL NOT DECLARE axioms
end

trust NonUpgradableAssumptions:
  admits A1_HARDNESS, A2_HASH_CR, A3_PRF, A4_HardwareMicroarch, A5_SingleFaultSelfVerify
  note "Foundational hardness, PRF, and physical hardware boundaries (A1-A5). Never upgradable by tests or proofs."
end

requirement <Prim>001HardnessBoundary:
  trust NonUpgradableAssumptions
  GIVEN A1_HARDNESS
  status open
  scope model
  priority MUST
  owner "cryptographic assurance"
  role gap
  x-evidence.lane "NonUpgradableEvidence"
  x-evidence.upgradable "false"
  intent "Pin primary hardness assumption as a non-upgradable L0-to-L3 boundary."
  covers "<ears-uuid>" digest "sha256-ears-utf8-v1:<64-hex>"
end

requirement <Prim>002FieldBounds:
  status stubbed
  scope implementation
  priority MUST
  owner "arithmetic library"
  role gap
  code_pin "../../../libs/crypto_<prim>/field.mbt" sha256 "<64-hex>" symbol "<mul_symbol>"
  x-evidence.lane "lean_bv_decide"
  x-cag.gate "CAG-03"
  subject a : `BitVec 64`
  WHERE ha : `a < (1#64 <<< <limb_bits>)`
  THE `<prim>_limb_no_overflow` SHALL PROVE `<exact_postcondition>`
  proof lean_bv_decide `<RECEIPT-ID>` receipt "receipts/formal-bridge-impl-receipt.json" sha256 "<64-hex>"
  witness `<RECEIPT-ID>`
  drop ha `<NEG-CONTROL-RECEIPT-ID>`
  covers "<ears-uuid>" digest "sha256-ears-utf8-v1:<64-hex>"
end
```

**Step-2 Exit Gate `[shipped v0.3.1]`:** `./bin/selune mars check openspec/changes/selune-<prim>/obligations.mars --fresh` exits `0` with `0` diagnostics and `0` `drop=0` vacuity warnings.

---

### Step 3 — Dual-Prelude `moon prove` & Zero-Drift Kernel Wiring

Step 3 is complete when:
1. Every non-bitwise guard (counter saturation, batch-size caps, framing lengths, retry bounds, DER/encoding lengths, wipe-tail checks) resides inside `libs/crypto_<prim>/kernels/` (`proof_enabled = true`) and is imported directly by production code (`libs/cardano_ledger/kernels/` pattern).
2. Any bitwise limb kernel still blocked by `moonbitlang/moonbit-docs#1384` resides in `proofs/crypto/<prim>_kernels.mbt` with a `/// @mirror-of libs/crypto_<prim>/<file>.mbt::<fn>` header (`[proposed: REC-P0-01]`).
3. Every kernel passes under both `default` and `--machine-int` preludes via `./bin/selune prove <pkg>` and `./bin/selune prove --machine-int <pkg>` `[shipped v0.3.1]` (`ProofGatePolicy` rejecting cross-prelude swaps or dropped goals).

---

### Step 4 — Adversarial Quint Negative-Control Template (`spec/<Prim>GlueProtocol.qnt`)

Step 4 is complete when the **operational boundary** (multi-step FFI handles, stateful sessions, two-file WAL/anchor durability, partial writes, crashes, key rotation—not only abstract math) is modeled with executable positive and negative controls:

```quint
module <Prim>GlueTypes {
  type GlueMode =
    | FixedSafe
    | BuggyControl1   // e.g., unbound nonce handle / lagging anchor / unchecked wipe
}

module <Prim>GlueCore {
  import <Prim>GlueTypes.*
  const INIT_MODE: GlueMode
  // State variables + adversarial transitions + SafetyInv + reachability Wit* values
}

module <Prim>GlueSafe {
  import <Prim>GlueTypes.*
  import <Prim>GlueCore(INIT_MODE = FixedSafe).*
  run allAdversariesBlockedTest = init.then(...).expect(SafetyInv and WitAllBlocked)
}

module <Prim>GlueBuggyControl {
  import <Prim>GlueTypes.*
  import <Prim>GlueCore(INIT_MODE = BuggyControl1).*
  // Mandatory: must refute SafetyInv in <= 5 concrete steps
  run buggyBreaksSafetyInAtMost5StepsTest =
    init.then(Step1).then(Step2).then(Step3).expect(not(SafetyInv))
}
```

**Step-4 Exit Gates:**
- `[shipped v0.3.1]` `quint test spec/<Prim>GlueProtocol.qnt` passes both `*Safe` and `*Buggy*` tests; `quint run --main=<Prim>GlueSafe --invariant=SafetyInv --max-samples=2000 --max-steps=20` reports `0` violations; `quint run --main=<Prim>GlueBuggyControl --invariant=SafetyInv` finds a concrete counterexample in `<= 5` steps.
- `[proposed: REC-P0-03]` `./bin/selune formal quint-gate` passes across all registered glue specs and emits a pinned `L1` receipt.

---

### Step 5 — Guarded Vault C11 / Jasmin Kernel, CBMC & Constant-Time Static Gates

Step 5 is complete when:
1. **Zero-Stack Workspace (`WD-ARENA-001`):** One typed `mlock`ed workspace struct (`sf_<prim>_workspace_t`) is allocated inside the `PROT_NONE` + `MADV_DONTFORK` + `MADV_DONTDUMP` guarded arena (`libs/crypto_ffi/csrc/mbcrypto.c`), holding all secret scalars, hash message schedules, NTT scratch polynomials, and temporary accumulators inside `ws->*` (`0` stack `alloca`).
2. **Compiler Barriers & Fail-Closed Status (`WD-ERR-001` / `WD-CAG-006`):** Every secret-derived bitmask (`neg_mask`, `take_mask`, `keep_mask`) is wrapped in `mbcrypto_ct_value_barrier_u64` / `sfj_ct_barrier_u64`; rejection-sampling loops use pure public fixed-iteration windows (zero early `break` on secret validity); and every wipe/truncate/bounds status propagates fail-closed.
3. **Verify-Only Split (`nm -a == 0`):** Public verification objects compile with `-DSFJ_PUB_ONLY=1` so `selune_mcw` worker binaries contain `0` secret/CT/sign/vault/DIT symbols.
4. **CBMC + Bitwuzla `[shipped v0.3.1]`:** `tools/cbmc/harness_<prim>_arena.c` and `libs/crypto_jasmin/csrc/cbmc_harness_<prim>.c` pass under `./bin/selune formal cbmc` (`--bitwuzla --unwinding-assertions`), verifying pointer/bounds/overflow safety, slot-generation isolation, wipe readback, and a seeded out-of-bounds positive control.
5. **Multi-Compiler Assembly, LLVM-IR & Linked `objdump` Gates:**
   - `[shipped v0.3.1]` `libs/crypto_ffi/csrc/check_ct_asm.sh`, `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` (on ARM64), and `libs/silverfire_ct` linked `objdump` verification pass with `0` forbidden instructions.
   - `[proposed: REC-P0-04]` `./bin/selune ct-gate --manifest docs/crypto-assurance/primitive-manifests/<prim>-ct-gate.json` passes GCC `-O2 -S`, Clang `-O2 -S`, Clang `-O2 -S -emit-llvm` (zero `br i1`, zero `alloca` secret arrays), and linked `objdump -d` across both `muninn` (ARM64) and `huginn` (x86-64).

---

### Step 6 — Dual-Host `dudect` Forced-Fallback & Rare-Event CT Template

Step 6 is complete when the native primitive emits **4 `Admitted` `ConstantTimeEvidenceReceipt` files** pinned to one identical canonical `source_digest`:

1. **Four mandatory measurement matrices:**
   - `muninn` (ARM64, `cntvct_el0`, `PSTATE.DIT` readback-verified): **idle** + **16-worker CPU-saturated**
   - `huginn` (x86-64, `lfence; rdtsc; lfence`): **idle** + **16-worker CPU-saturated**
2. **Mandatory workload classes (learned from `SF-01` & `4c109af`):**
   - **Shipped production fast path:** Native Jasmin/ARM64 accelerated vault route.
   - **Forced software-fallback path:** Interpose CPU-feature dispatch via a harness-only override matching `examples/oracles/ecdsa/ct/ct_sfj_dispatch.c:24–39` (`ct_harness_set_force_sw_fallback(1)` overriding `sfj_cpu_has_adx_bmi2()` and `sfj_cpu_has_arm_dit()` so `sfj_vault_ct_available()` returns `0`) and drive the shipped fallback route (`ct_stub_ecdsa_vault_fallback_begin_k` at `examples/oracles/ecdsa/ct/ct_timer_stub.c:1051` -> portable CT `[k]G` -> `ct_stub_ecdsa_vault_fallback_finish_sign` at `ct_timer_stub.c:1114`, which runs `mbcrypto_vault_handle_sign_scalar_ct` / `sf_vault_scalar_mul_base_ct_sw`, wipes the ephemeral nonce, and restores hardware dispatch; abort cleanup via `ct_stub_ecdsa_vault_fallback_abort`). Where a primitive also dispatches between hardware-accelerated and software hashing (for example `sha256_compress_blocks_ws` vs. `sha256_compress_sw_ws` in `libs/crypto_ffi/csrc/mbcrypto.c`), exercise the software hash path under a separate explicit dispatch override as well.
   - **Pre-mined rare-event natural-rejection fixtures:** Inputs whose first candidate is naturally rejected, catching rejection-loop leaks missed by uniform random sampling.
   - **Mandatory leaky positive controls:** Seeded secret branch / early-exit loop that must register `|t| >= 10.0`, verifying measurement sensitivity.
3. **Admission threshold (`L0` empirical CT gate):** `N >= 10,000` samples per workload (`20,000` preferred), `max |t| < 4.5` across all production and forced-fallback workloads, `objdump_gate_passed == true`, and tool-computed `source_digest` + `binary_digest` (CLI overrides rejected).

---

### Step 7 — Dedicated Zero-GC Linear-Memory Wasm Signer Template

Native custody signing is never exposed on `wasm-gc` or `js` (where GC heaps cannot guarantee deterministic zeroization). When browser signing is required, Step 7 is complete when a dedicated signer replicates `libs/crypto_wasm_signer/` + `bindings/wasm-signer/`:

1. **Compile-time target lock:** Secret modules in `moon.pkg` restrict targets to `["wasm", "native"]` only, backed by negative `compile_fail_fixtures/{js_reject,wasm_gc_reject}/` tests proving `wasm-gc` and `js` builds fail closed at compile time.
2. **Browser side-channel & memory hygiene:**
   - Fixed-width scalar/operation blinding (`libs/crypto_wasm_signer/blinding.mbt` pattern) and hedged nonce derivation (combining CSPRNG entropy with deterministic PRF).
   - Exported in-module wipe `ws_clear()` (`libs/crypto_wasm_signer/wasm_export/export.mbt:148`, executing WebAssembly `memory.fill` over the declared secret arena `[0x1000..0x3000)`) verified by **host-side readback** (`orReduceRange` in `bindings/wasm-signer/src/signing_core.mjs` / `bindings/wasm-signer/src/types.mjs`, asserting `OR == 0` over the declared secret arena pre-fallback and over all `4 MiB` of linear memory, backed by the `0x40` non-zero tail-sentinel test in `bindings/wasm-signer/test/conformance.mjs`).
   - Dedicated Web Worker execution under `Cross-Origin-Opener-Policy: same-origin` / `Cross-Origin-Embedder-Policy: require-corp` (`COI Y/Y`), single immutable Wasm fetch, `WeakMap` provenance binding, and persistent OPFS WAL where custody state is required.
3. **Conformance & Real-Device Gate:** Local Node conformance tests (`>= 16` cases), local Playwright Chromium E2E, and real-device BrowserStack matrix (desktop Safari/Chrome/Edge/Firefox + real iOS & Android handsets) pass with pinned `.wasm` and worker SHA-256 receipts.
4. **Honest Host Boundaries:** Browser-OS, process-timing, external-erasure, and whole-store-rollback boundaries are declared explicitly in `openspec/changes/selune-<prim>/obligations.mars` with `x-evidence.lane "NonUpgradableEvidence"` and `x-evidence.upgradable "false"` (mirroring `WasmSign030/047/048/049`).

---

### Step 8 — Receipt-Locked Benchmarks, KG/Ontology Registration & Diátaxis Gate

Step 8 is complete before opening a release PR or tagging when:

1. **Benchmarks (`[proposed: REC-P0-05, REC-P1-03]`):** Multi-engine reference differential + median/p95 benchmarks run on both `muninn` and `huginn` with `git_dirty == false`, cross-engine self-check checksum parity, library SHA-256 + `CFLAGS` + backend dispatch provenance, and matched blinding posture.
2. **Atomic Receipt Fanout:**
   - `[shipped v0.3.1]` Update receipt digests across `obligations.mars`, `libs/silverfire_cat/`, `README.md`, `site/`, and `docs/silverfire-manual/`, then verify consistency with `./bin/selune hygiene`.
   - `[proposed: REC-P0-05]` Run `./bin/selune docs sync-receipts --apply` to update `rc-metrics-lock.json`, MARS evidence digests, `libs/silverfire_cat` presets, `README.md`, `site/`, and `docs/silverfire-manual/**` atomically and verify with `WD-BENCH-001`.
3. **KG & Repository Wiki Sync:** Register new packages, kernels, receipts, and trust boundaries in `docs/architecture/selune-ontology.json`, run `graphify update .` `[shipped v0.3.1]`, update the [repository wiki](../../../llm-wiki/wiki/overview.md), and verify `./bin/selune wiki lint` `[shipped v0.3.1]` and `./bin/selune wiki sim lint` `[shipped v0.3.1]` pass cleanly (plus `WD-KG-001` / `WD-DOC-001` `[proposed: REC-P0-06]`).
4. **Diátaxis Manual Gate (`docs/diataxis-framework/DIATAXIS-RUBRIC.md`):** Add primitive coverage cleanly to the four separate stable quadrants (`tutorials.md`, `how-to-guides.md`, `reference.md`, `explanation.md`) with zero mixed-quadrant collapse (`DX-BLUR-01..06`), Stage 1 Functional Quality verified against live commands before Stage 2 Deep Quality (`DX-QUAL-01`), and one Page-Level Audit Worksheet per modified chapter.
5. **Final Blocking Gates:**
   - `[shipped v0.3.1]` `./bin/selune warden gate` exits `0`.
   - `[shipped v0.3.1]` `./bin/selune mars check <ledger> --fresh` exits `0` (`0` diagnostics) on every active ledger — `spec/SELUNE.mars`, `openspec/changes/selune-v030/obligations.mars`, `openspec/changes/selune-v030/verification/multicore/obligations.mars`, `openspec/changes/selune-ecdsa/obligations.mars`, `openspec/changes/selune-cardano-ledger/obligations.mars`, `openspec/changes/selune-wasm-signing/obligations.mars`, `openspec/changes/selune-jasmin-silverfire/obligations.mars`, plus `openspec/changes/selune-<prim>/obligations.mars` (also swept collectively by `./bin/selune hygiene` `[shipped v0.3.1]`).
   - `[shipped v0.3.1]` `./bin/selune tag-check` exits `0` (extended with blocking `WD-BENCH-001`, `WD-KG-001`, and `WD-DOC-001` `[proposed: REC-P0-05, REC-P0-06]`).

---

## 6. Phased Rollout Schedule & Release Exit Gates

| Release Target | Recommendations Landed | Concrete Exit Gate | Assurance Ceiling |
| --- | --- | --- | --- |
| **`v0.3.2` (Hardening, Automation & Open-Row Closure)** | `REC-P0-01` through `REC-P0-06`, `REC-P1-01` (`JasminSf002`), `REC-P1-02` (`JasminSf018`) | `0` hardcoded Warden ECDSA paths; `100%` `@mirror-of` auto-checked; `./bin/selune ct-gate` live on x86-64 + ARM64; `WD-BENCH-001`, `WD-KG-001`, `WD-DOC-001` blocking in `tag-check`; `<= 5`-step Quint gate in CI; `JasminSf002` `9/9` cross-host byte-identical (build-reproducibility evidence); `JasminSf018` `BINSEC/Rel` CI lane green on ARM64 + x86-64 | **`L2`** (native cap unchanged; zero glue-gap / metric-drift recurrence; `JasminSf002` reproducibility & `JasminSf018` linked-ELF CT closed at `L2`) |
| **`v0.4.0` (Multi-Primitive Factory & Matched Benchmarks)** | `REC-P1-03`, `REC-P1-04` | Matched-blinding benchmark receipts (`unblinded_kernel` & `blinded_hardened`) with captured OpenSSL backend dispatch & library SHA-256 provenance; `Ed25519` + `BLS12-381` onboarded via Section 5 Factory Blueprint exit criteria | **`L2`** (native cap unchanged; multi-family factory at `L2`) |
| **`v0.5.0 – v1.0.0` (Machine-Code Equivalence & Supplementary Evidence)** | `REC-P2-01` through `REC-P2-03` | `30/30` x86-64 `jasmin-checksafety` (field + point loops); `CryptoLine` / `EasyCrypt` field equivalence bound to MARS `code_pin`s; `ML-KEM` / `ML-DSA` onboarded; `moonbitlang/moonbit-docs#1384` zero-mirror migration; upstream Coq CT tracking recorded under a distinct new compiler-pinned proposition if shipped; linear-Wasm symbolic gate passing | **`L2`** (native cap unchanged; equivalence receipts bound to `code_pin`s; `JasminSf023`/`JasminSf024`, `A1–A5`, and `WasmSign030/047/048/049` permanently `NonUpgradableEvidence`) |
