# Silverfire & Selûne Assurance Tools Accounting

- **Release:** Selûne `v0.3.1` (`"Silverfire Crucible"` — Final RC receipt execution commit `c4ebcfd`; release publication tag commit `14a7922`)
- **Declared Diátaxis Quadrant:** `Reference` (`DX-COMP-01`, `DX-REF-01..06`)
- **Canonical Toolchain Lock:** [`toolchain.lock`](../../../toolchain.lock) (`ToolchainDigest`: `tc:sha256:ea963b821b50400d8baae74c56e76d0e992f46effd2a5faea9885e04ac8730b7`)
- **Primary Architecture & Governance Anchors:** [`docs/architecture/selune-ontology.json`](../../architecture/selune-ontology.json) (`v7`, structural index built at `5b90d017`; not authoritative for Final RC `c4ebcfd` metrics), [`docs/jasmin-crypto/jasmin-ontology.json`](../../jasmin-crypto/jasmin-ontology.json) (`v1`), [`docs/audit-governance/audit-ontology.json`](../../audit-governance/audit-ontology.json) (`v1`), [`docs/crypto-assurance/crypto-hard-gate-checklist.json`](../../crypto-assurance/crypto-hard-gate-checklist.json) (`v1.1.0`), [`graphify-out/GRAPH_REPORT.md`](../../../graphify-out/GRAPH_REPORT.md) (indexed at `5b90d017`)

> **Scope and Editorial Contract:** This reference catalogs every specification, model-checking, theorem-proving, assembly/static-CT, bounded-model-checking, fuzzing, side-channel, runtime, site, governance, and knowledge-graph tool in the Silverfire and Selûne `v0.3.1` assurance stack. Architectural and incident rationale live in [`manual/explanation.md`](../manual/explanation.md), [`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`](../../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md), and [`llm-wiki/wiki/concepts/FormalMethodsGlueGapAndNegativeInvariants.md`](../../../llm-wiki/wiki/concepts/FormalMethodsGlueGapAndNegativeInvariants.md); artifact-producing build, benchmark, and receipt-regeneration procedures live in [`manual/how-to-guides.md`](../manual/how-to-guides.md), [`docs/ECDSA-MODELING-WORKFLOW.md`](../../ECDSA-MODELING-WORKFLOW.md), and [`docs/CARDANO-CONWAY-WORKFLOW.md`](../../CARDANO-CONWAY-WORKFLOW.md); paired release latency tables live in [`pipelines/12-performance-pipeline.md`](../pipelines/12-performance-pipeline.md).
>
> **Current `master` RC3 Toolchain Pin Note (`28fdeb4c`, `2026-12-23`):** All rows, versions, commits (`c4ebcfd`, `14a7922`), historical lock digest (`tc:sha256:ea963b821b50400d8baae74c56e76d0e992f46effd2a5faea9885e04ac8730b7`), and receipt metrics below are preserved verbatim as the `v0.3.1` baseline. Current `master` (`28fdeb4c`, ahead of `v0.7.0` `2026-12-12` and `silverfire-v1.1.0` `2026-12-22`) updates [`toolchain.lock`](../../../toolchain.lock) (raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`) to **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10`), `mars1 1.1.0` (`21/21` EARS reader conformance vectors on Linux x86-64; `34` tracked `.mars` files), `bitwuzla 0.11.1`, `z3 5.5.0`, `cvc5 1.5.0`, `lean 4.36.0`, `quint 0.35.0`, `veil 2.0`, `cbmc 6.11.0`, `jasmin 2026.09.0`, `easycrypt 2026.10`, `binsec 0.11.3`, `clang 23.1.3`, `drwatt 0.3.0`, `openspec 2.2.0`, and `graphify 0.9.121` (`38,343` nodes, `71,790` edges, `1,276` communities across `2,434` tracked paths at `d742cbd9`; some architecture-specific binary pins remain `NEEDS-RUN` in `toolchain.lock`). Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

---

## Evidence Vocabularies & Open Trust Boundaries

Silverfire separates its **cryptographic assurance lattice** (used to grade tool evidence lanes in this manual and in `CAG-01`..`CAG-36`) from the **MARS 1.0 checker row grades and literal emitted closure classes** computed mechanically by `mars1`.

### 1. Cryptographic Assurance Evidence Lattice (`L0`–`L3`)

Each evidence lane of a tool is capped at one rank in the cryptographic assurance lattice ([`CRYPTO-AUDIT-CHECKLIST.md`](../../crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md), [`crypto-hard-gate-checklist.json`](../../crypto-assurance/crypto-hard-gate-checklist.json)); a tool with several lanes lists one ceiling per lane. Lower-rank evidence never promotes to a higher rank regardless of sample size or pass count.

| Rank | Method Scope | Promotion Rule |
| :--- | :--- | :--- |
| **`L0`** | Empirical tests, Wycheproof v1, multi-oracle interop, Clang sanitizers (ASan/UBSan/LSan/TSan), Tribble fuzzing, statistical `dudect`, Playwright/BrowserStack E2E, scoped browser timing, static hygiene/governance/index tools, and native Lean `bv_decide` negative controls. | Never upgrades to `L1`, `L2`, or `L3`. |
| **`L1`** | Abstract or bounded protocol exploration: Quint simulation and bounded model checking with killed mutant matrices, Veil/Apalache bounded exploration, and bounded CBMC without unwinding closure. | Never upgrades to `L2` without passing `--unwinding-assertions` or exhaustive state-space closure over the target artifact. |
| **`L2`** | Scoped implementation deductive and compiled/binary checks: Jasmin `2026.09.0` Coq-verified compilation + `jasmin-ct` + `jasmin-checksafety`, total CBMC (`0` unwinding failures on declared harnesses), LLVM-IR relational CT (Z3/cvc5), static multi-compiler CT asm/IR gates, live `objdump`/`nm` binary gates, and dual-prelude `moon prove` on direct or parity-checked mirrored kernels. | Never upgrades to `L3` without a kernel-checked functional proof bound directly to the shipped `code_pin`. |
| **`L3`** | Lean `4.35.0` kernel-checked unbounded proofs (`0` `sorry`, standard axioms `propext`, `Classical.choice`, `Quot.sound` only; native `bv_decide` excluded from positive proofs) under statement-bound `ProofAudit`. In `v0.3.1`, every `L3` proof row is `model-proved`; zero rows are `implementation-proved`. | Highest machine-checked rank; remains bounded by declared trust assumptions `A1`–`A5`. |

### 2. MARS 1.0 Checker Grades & Literal Emitted Closure Classes (`mars1`)

The native MARS checker computes two independent schema fields per ledger row ([`libs/mars/src/checker/lattice.mbt:223-264`](../../../libs/mars/src/checker/lattice.mbt#L223-L264), [`libs/mars/src/emit/schema_check.mbt:423-426`](../../../libs/mars/src/emit/schema_check.mbt#L423-L426)):

- **Checker row grades (`compute_row_evidence_level`):**
  - `L3`: Only kernel-audited `model-proved` or `implementation-proved` rows.
  - `L2`: Rows backed by implementation-proof lanes (`llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, `saw`, `lean_bv_decide`), `moon-prove` / `*.proof-receipt`, `veil`, or unaudited `lean`/`lean4`/`x-lean.audit`.
  - `L1`: Rows backed by empirical tests, conformance, differential/benchmark/measurement receipts, Quint `model-check`/`simulation`/`counterexample`, `ct-receipt`/`dudect`, `c-asan`/`c11-asan-canary`, `adt-compile-fail`, `runtime-gate`, or `dual-host-scaling`.
  - `L0`: Unbacked, `open`, `blocked`, gap, or `assumption` / `NonUpgradableEvidence` rows.
  - **Distinction from Crypto Assurance Lattice:** The crypto assurance lattice grades empirical tests, sanitizers, fuzzing, and `dudect` as **`L0`** (reserving `L1` for bounded formal exploration), whereas `mars1` places backed empirical and Quint evidence rows at checker grade **`L1`** and reserves **`L0`** for unbacked/open/blocked/`NonUpgradableEvidence` rows. Unless explicitly prefixed with `mars1`, ranks throughout this reference refer to the **cryptographic assurance lattice**.
- **Literal emitted row `status` values (`schema_check.mbt:423-426`):**
  - Closure-bearing classes: `recorded`, `evidence`, `model-proved`, `implementation-proved`.
  - Open / non-closed / control statuses: `open`, `owed`, `blocked`, `stale-source`, `assumed`, `refuted`.

### 3. Permanently Open `NonUpgradableEvidence` Trust Boundaries (`upgradable = false`)

Six named MARS rows (`JasminSf023`, `JasminSf024`, `WasmSign030`, `WasmSign047`, `WasmSign048`, `WasmSign049`) plus cryptographic assumptions `A1`–`A5` are permanently non-upgradable in `v0.3.1`:

| ID | Boundary | Status | Canonical Anchor |
| :--- | :--- | :--- | :--- |
| **`A1`–`A3`** | ECDLP hardness (`secp256k1`, `P-256`), SHA-256 collision resistance / random oracle, HMAC-SHA256 PRF. | Permanently open | [`openspec/changes/selune-ecdsa/obligations.mars`](../../../openspec/changes/selune-ecdsa/obligations.mars) |
| **`A4` / `JasminSf023`** | Hardware microarchitectural timing contract (ARM64 `PSTATE.DIT`, x86-64 `DOITM`); transient, speculative, power, and EM side channels outside ISA scope. | Permanently open (`upgradable = false`) | [`openspec/changes/selune-jasmin-silverfire/obligations.mars:400`](../../../openspec/changes/selune-jasmin-silverfire/obligations.mars#L400) |
| **`A5`** | Single-fault post-sign self-verify (`CRYPTO-Q4`): detects single-bit faults in `[k]G`, `d`, `r`, or `s`, not a valid signature produced under a forced constant or repeated nonce `k`. | Permanently open | [`docs/crypto-assurance/crypto-hard-gate-checklist.json`](../../crypto-assurance/crypto-hard-gate-checklist.json) |
| **`JasminSf024`** | Unlinked Coq constant-time preservation and machine-code refinement in live Jasmin `2026.09.0`. | Permanently open (`upgradable = false`) | [`openspec/changes/selune-jasmin-silverfire/obligations.mars:416`](../../../openspec/changes/selune-jasmin-silverfire/obligations.mars#L416) |
| **`WasmSign030` / `047` / `048` / `049`** | Host OS/browser/WebCrypto/authenticator/RNG/asset integrity (`030`), OS process placement and speculative leakage (`047`), secret erasure beyond observed 4 MiB linear memory and owned buffers (`048`), whole-origin-store snapshot rollback (`049`). | Permanently open (`upgradable = false`) | [`openspec/changes/selune-wasm-signing/obligations.mars:595`](../../../openspec/changes/selune-wasm-signing/obligations.mars#L595) |

### 4. Open Obligations Deferred to `v0.3.2` & Open Empirical Follow-Up

| ID | Scope & Gap | Status | Canonical Anchor |
| :--- | :--- | :--- | :--- |
| **`JasminSf002`** | Cross-host deterministic assembly generation (`8/9` targets bit-identical across ARM64 and x86-64; public `p256_point_pub.s` is host-pinned: `e5f48125...` aarch64 vs `356e5a0f...` x86-64). | Open; deferred to `v0.3.2` (`L2` cap; reproduction evidence) | [`openspec/changes/selune-jasmin-silverfire/obligations.mars:61`](../../../openspec/changes/selune-jasmin-silverfire/obligations.mars#L61) |
| **`JasminSf018`** | Scoped linked relational binary constant-time analysis (`BINSEC/Rel`) over final release objects (control flow, addresses, erasure; unprovisioned locally on `aarch64`). | Open; deferred to `v0.3.2` (`L2` cap) | [`openspec/changes/selune-jasmin-silverfire/obligations.mars:325`](../../../openspec/changes/selune-jasmin-silverfire/obligations.mars#L325) |
| **`WasmSign051ScopedBrowserTiming`** | Scoped browser/Wasm Welch t-test timing receipt bound to artifact, runtime, workload, and detectable leaky control (`x-evidence.lane "ct-receipt"`, `promotesToConstantTimeProof = false`). | Open empirical follow-up (`L0` crypto lattice) | [`openspec/changes/selune-wasm-signing/obligations.mars:983`](../../../openspec/changes/selune-wasm-signing/obligations.mars#L983) |

### 5. Finding & Requirement Identifier Legend

| Prefix / ID | Meaning | Anchor |
| :--- | :--- | :--- |
| **`SF-01`** | RFC 6979 fixed-window branchless rejection-sampling and supported-curve order allowlist requirement. | `libs/crypto_ffi/csrc/mbcrypto.c`, `WD-CAG-006` |
| **`F-01`..`F-04`** | External arbitration findings from the Step-6 arbitration round (unsealed sinks/vaults, unverified manifest, Lean receipt pinning). | `SIM: step6-arbitration-fix-recheck` |
| **`S:` / `F:` prefixes** | Independent review-track finding identifiers (`S:F-01` lagging `.anchor` rollback; `F:F-03` unbound two-step FFI nonce handle). | `spec/CustodyWalAnchor.qnt`, `spec/VaultSplitFfiProtocol.qnt` |

---

## Master Tool Lookup Matrix

Every quantitative metric lives exclusively in its corresponding tool section below to prevent table/prose drift.

| # | Tool | Property & Scope / Bounds | Crypto Ceiling (per lane) | Primary Receipt / Artifact | Read-Only Invocation |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1.1** | OpenSpec / EARS Corpus | Structured EARS requirement specs pinned by UTF-8 SHA-256 digests (`sha256-ears-utf8-v1`). | `L0` (spec input) | `openspec/changes/*/requirements.json` | `./bin/selune mars coverage <ledger> --fresh --json` |
| **1.2** | MARS 1.0 Native Checker (`mars1`) | Ledger schema, 64-hex `code_pin`/receipt SHA-256 freshness, witness/drop non-vacuity, and lattice enforcement. | `L0` (integrity enforcer) | `mars check` / `mars audit` diagnostics | `./bin/selune mars check <ledger> --fresh` |
| **2.1** | Quint (+ Veil / Apalache) | Bounded simulation traces, explicit-state MC, BMC, and single-fault mutant kills over custody/FFI/pool protocols. | **`L1`** | `ecdsa-quint-mutants-receipt.json`, `quint_custody_receipt.json`, `spec/receipts/*.receipt.txt` | `quint test <spec.qnt>` / `quint run --max-samples=2000` |
| **3.1** | Lean `4.35.0` + `ProofAudit` | Unbounded algebraic, bitvector, blinding, REDC, SafeGCD, and ABI theorems over Lean definitions (`0` `sorry`). | **`L3`** `model-proved` (neg `bv_decide`: `L0`) | `spec/receipts/lean-build-receipt.json` + `JasminSilverfireProofAudit` stdout | `./bin/selune verify-lean` |
| **3.2** | Selûne Formal Bridge (`selune_formal`) | Manifest-pinned Lean theorem replay, dual-SMT LLVM-IR relational CT (`silverfire_ct_kernels.c`), and external probes. | **`L3`** `model-proved` (Lean) / **`L2`** (LLVM-IR CT) / `L0` (neg `bv_decide`) | `formal-bridge-impl-receipt.json` | `./bin/selune formal verify --manifest <m> --replay <r>` |
| **3.3** | Dual-Prelude `moon prove` + Mirror Verifier | Deductive verification under `default` and `machine-int` preludes + normalized structural mirror parity. | **`L2`** (direct or parity-checked mirrored kernels) | `proofs-crypto.*.proof-receipt.json`, `crypto-proof-kernels.*`, `moon_prove_receipt.json`, `cardano-kernels.*` | `./bin/selune prove crypto` + `./scripts/gen-crypto-mirrors.sh --check` |
| **4.1** | Jasmin `2026.09.0` Compiler, CT & Safety | Coq-verified compilation, static DOIT/SCT typing, Apron safety, and dual-host assembly reproducibility. | **`L2`** | `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` | `make -C libs/crypto_jasmin repro check-jasmin` |
| **4.2** | 3-Lane & 4-Lane Static CT Asm/IR Gates | Single-TU GCC `.s`, Clang `.s`, Clang `.ll`, and C-source branch/division/loop checks + negative control. | **`L2`** (TU-level static) | `JASMIN-MANIFEST.json` (`arm64_c11_three_lane_ct_asm`) | `./libs/crypto_ffi/csrc/check_ct_asm.sh` & `make -C libs/crypto_jasmin check-ct-asm-arm64` |
| **4.3** | Canonical CT Source-Digest Gate | Recomputes sorted SHA-256 over CT-scope sources against committed dual-host CT receipts + chains CT ASM check. | `L0` (integrity gate) | `CT_DIGEST PASS` + `CT_ASM PASS` stdout | `./bin/selune check-ct-digest` |
| **4.4** | Live `objdump -d` & `readelf` Auditor | Linked CT harness disassembly opcode scan and Jasmin ELF `GNU_STACK RW` + ISA opcode check. | **`L2`** (static binary opcode scan) | Embedded `objdump_scan` in `ecdsa-native-ct*.json` | `make -C libs/crypto_jasmin check-elf` |
| **4.5** | Zero-Secret Worker & Export `nm` Gate | Link-level absence of secret/sign/vault/comb/DIT symbols in `selune_mcw.exe` and verify objects; C ABI allowlist. | **`L2`** (static symbol isolation) | `nm_audit` in `silverfire-mt-*-scaling.json`; `JASMIN-MANIFEST.json` | `make -C libs/crypto_jasmin nm-check` & `make -C ffi/c check-exports` |
| **5.1** | CBMC `6.11.0` + Bitwuzla `0.11.0` | Direct `#include` C11 memory, bounds, overflow, and protocol checks under `--unwinding-assertions` + neg control. | **`L2`** (`0` unwind fails) / `L1` (bounded) | `JASMIN-MANIFEST.json` (`arm64_cbmc_bitwuzla`); TCB suite (no committed receipt) | `make -C libs/crypto_jasmin check-cbmc` |
| **5.2** | Clang Sanitizers (ASan/UBSan/LSan/TSan) | Dynamic memory-safety, UB, leak, fork-canary, and 8-thread race checks on C11 vault, FFI client, and pool tests. | **`L0`** | `libs/crypto_ffi/evidence-binding.json` (FFI/pool suites: no committed receipt) | `make -C libs/crypto_ffi/csrc asan` & `make -C ffi/c test-asan test-tsan` |
| **5.3** | Tribble Multi-Runtime Fuzzer | Coverage-guided `libFuzzer`, MoonBit canonical codec bijection, and pinned Wasm ABI fuzzing + negative controls. | **`L0`** | Ephemeral scratch smoke/coverage outputs (campaign: no committed receipt) | `./bin/selune tribble neg-controls` |
| **6.1** | Dual-Host `dudect` Timing Harness | CPU-pinned Welch's t-test on shipped native and forced-fallback CT workloads (idle & 16-worker saturated) + leaky controls. | **`L0`** | `4/4` `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct*.json` | `ecdsa_ct_harness.exe ... --out /mnt/ai-scratch/ct.json` |
| **6.2** | 9-Engine Bench, Wycheproof, CAG-31 & `sfmt_bench` | Cross-engine latency/throughput, strict Wycheproof parity, 1-vector Matt Corallo interop, CAG-31, and multicore scaling. | **`L0`** | `ecdsa-benchmarks{,-huginn}.json`, `cag31-multi-oracle-receipt.json`, `silverfire-mt-*-scaling.json` | `make -C libs/crypto_jasmin field-check point-check` & `sfmt_bench.exe` |
| **6.3** | Playwright E2E, BrowserStack 6/6 & Check F | Browser isolation posture, OPFS WAL custody, 6-target desktop/real-phone matrix, scoped timing, and local oracle verification. | **`L0`** | `playwright_e2e_receipt.json`, `browserstack-wasm-signing-benchmarks.json`, `scoped_timing_receipt.json` | `npm --prefix bindings/wasm-signer run check-wasm` & `test:conformance` |
| **7.1** | Selûne Warden & 36-Gate CAG Checklist | Persistent static governance, negative-invariant rules (`WD-*`), `CAG-01`..`CAG-36`, mirror parity, and host health. | **`L0`** | `docs/warden/WARDEN-LOG.md` | `./bin/selune warden tick --json` & `./bin/selune warden gate` |
| **7.2** | Site & SVG Geometry Verifier (`verify-site`) | Browser DOM/SVG geometry and CSP checks (`G1`–`G6`) backed by `moon prove` gate predicates. | **`L0`** (DOM probe) / **`L2`** (gate predicate) | `SvgVisualGateResult` stdout/exit status | `./bin/selune verify-site` & `./bin/selune verify-mars-site` |
| **7.3** | Codebase Knowledge Graph (`graphify`) | Static AST/structural file, symbol, and community navigation index. | `L0` (navigation index) | `graphify-out/{graph.json,GRAPH_REPORT.md,graph.html}` | `graphify query --budget 1500 "<query>"` |
| **7.4** | Unified Typed JSON Ontologies | Cross-linked typed architectural, Jasmin-constraint, and audit-governance JSON records. | `L0` (architectural index) | `docs/{architecture/selune,jasmin-crypto/jasmin,audit-governance/audit}-ontology.json` | `jq` schema & disk-path checks |
| **7.5** | Compiled `llm-wiki/` & `SIM.md` (`wiki-tool`) | Pure-MoonBit wiki wikilink/schema lint and append-only SIM root-cause memory collector. | `L0` (institutional memory) | `llm-wiki/wiki/index.md`, `llm-wiki/SIM.md` | `./bin/selune wiki lint` & `./bin/selune wiki sim lint` |
| **7.6** | Bounded Independent Audit & Arbitration | Pure MoonBit `T0`–`T3` termination state machine with standalone arithmetic `moon prove` kernels. | **`L2`** (standalone arithmetic kernels) / **`L0`** (review prose) | Terminal `AuditTerminationDecision` + deterministic episode receipt | `(cd libs/policy && moon test --deny-warn)` & `./bin/selune prove libs/policy/proofs` |

### Mapping to Silverfire's 11 Assurance Stages

Stage names match [`pipelines/10-assurance-pipeline.md`](../pipelines/10-assurance-pipeline.md) and [`manual/how-to-guides.md`](../manual/how-to-guides.md#how-to-add-a-new-cryptographic-primitive-to-selûne-using-silverfires-11-stage-workflow):

| Assurance Stage | Cataloged Tools |
| :--- | :--- |
| **Stage 1 — EARS / OpenSpec** | `1.1` OpenSpec / EARS Corpus |
| **Stage 2 — MARS 1.0 Obligation Ledger** | `1.2` MARS 1.0 Native Checker (`mars1`) |
| **Stage 3 — Adversarial Quint Protocol & Glue Models** | `2.1` Quint (+ Veil / Apalache) |
| **Stage 4 — Lean `4.35.0` Algebraic & Bitvector Proofs** | `3.1` Lean `4.35.0` + `ProofAudit`, `3.2` Formal Bridge (Lean lane) |
| **Stage 5 — Dual-Prelude `moon prove` & Mirror Parity** | `3.3` Dual-Prelude `moon prove` + Mirror Verifier |
| **Stage 6 — Jasmin `2026.09.0` Verified Codegen & ARM64 Hybrid** | `4.1` Jasmin Compiler, CT & Safety Suite |
| **Stage 7 — CBMC + Bitwuzla C11 Verification & Sanitizers** | `5.1` CBMC + Bitwuzla, `5.2` Clang Sanitizers |
| **Stage 8 — Tribble Fuzzing, Wycheproof & Multi-Oracle Runtime** | `5.3` Tribble Fuzzer, `6.2` 9-Engine Bench / Wycheproof / CAG-31 / `sfmt_bench`, `6.3` Playwright / BrowserStack / Check F |
| **Stage 9 — Dual-Host Idle & 16-Worker Saturated `dudect`** | `6.1` Dual-Host `dudect` Timing Harness |
| **Stage 10 — Shipped-Binary `objdump`, 3/4-Lane CT ASM, LLVM-IR CT & `nm`** | `3.2` Formal Bridge (LLVM-IR CT lane), `4.2` 3/4-Lane Static CT Asm/IR, `4.3` CT Source-Digest Gate, `4.4` `objdump`/`readelf` Auditor, `4.5` Zero-Secret `nm` Gate |
| **Stage 11 — Permanent Warden, `CAG-01`..`CAG-36` & Bounded Audit Governance** | `7.1` Warden & CAG Checklist, `7.2` `verify-site`, `7.3` `graphify`, `7.4` Ontologies, `7.5` `llm-wiki` & `SIM.md`, `7.6` Bounded Audit & Arbitration |

---

## 1. Specification & Traceability

### 1.1 OpenSpec / EARS Requirements Corpus (`openspec/`)

- **Role:** Authoritative behavioral specification layer capturing Easy Approach to Requirements Syntax (EARS) requirements, proposals, architectural designs, and task checklists across all Silverfire and Selûne subsystems, pinned by canonical UTF-8 SHA-256 requirement digests (`sha256-ears-utf8-v1:<hex>`).
- **Version & Binary / CLI Path:** Schema `sha256-ears-utf8-v1`; tracked under [`openspec/changes/`](../../../openspec/changes/) (`9` structured change directories totaling `361` EARS requirements: `selune-v030` `79`, `selune-ramdisk-context` `70`, `selune-wasm-signing` `51`, `selune-jasmin-silverfire` `35`, `selune-web-v2` `30`, `selune-web` `28`, `selune-ecdsa` `24`, `selune-cardano-ledger` `24`, `selunecraft-survival-depth` `20`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** `L0` / Specification Input (`0` verification or proof credit by itself; provides the hashed requirement targets bound by MARS 1.0 `covers` clauses).
- **Exact Inputs & Scope Bounds:** `openspec/changes/<change>/{proposal.md,design.md,tasks.md,requirements.json,specs/**}` plus curve/profile tables (`openspec/changes/selune-ecdsa/{curve-params.json,profile-matrix.md,category-diagrams-spec.md,html-diagram-rendering-spec.md}`).
- **Exact Outputs / Receipts:** Machine-readable `requirements.json` catalogs binding every requirement UUID (`JASMIN-SF-001`..`035`, `WASM-SIGN-001`..`051`, `ECDSA-*`, etc.) to its canonical `statement_digest` (`sha256-ears-utf8-v1:...`) consumed by `mars1`.
- **Read-Only Invocation:**
  ```bash
  jq '.requirements | length' openspec/changes/selune-jasmin-silverfire/requirements.json
  ./bin/selune mars coverage openspec/changes/selune-jasmin-silverfire/obligations.mars --fresh --json
  ```
- **Defects Caught in `v0.3.1`:** Prevented silent requirement drift across the `35` Jasmin requirements (`JASMIN-SF-001`..`035`) and `51` browser Wasm signing requirements (`WASM-SIGN-001`..`051`) by forcing MARS `covers` digest failures whenever requirement text changed without updating downstream bindings.
- **Seeded Controls Refuted:** None standalone in `v0.3.1` (enforced via `mars1` digest checks).
- **Known Blind Spots / What It Cannot Prove:** Prose EARS requirements cannot detect missing edge cases, unmodeled POSIX/FFI boundaries, or implementation bugs; requirement coverage (`N/N`) measures traceability only, never proof discharge (`status open` rows can still show `100%` requirement coverage).

### 1.2 MARS 1.0 Native Obligation Checker (`libs/mars/`, `./bin/selune mars`)

- **Role:** Pure-MoonBit requirements-to-proof obligation compiler and fail-closed ledger checker binding EARS requirements (`covers`), source files and symbols (`code_pin`), formal proofs (`lean`, `moonprove`, `5` implementation-proof lanes `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, `saw`, plus `1` native negative-control lane `lean_bv_decide` restricted to `L0` negative controls under Silverfire policy), non-vacuity controls (`witness`, `drop`), and machine receipts into a non-upgradable closure ledger.
- **Version & Binary / CLI Path:** `mars1 1.0.0` (native MoonBit 1.0 RC1 binary `libs/mars/_build/native/release/build/hoskinson/agentic_mars/cmd/cmd.exe`, invoked via [`./bin/selune`](../../../bin/selune) `mars`; zero Python code).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** `L0` (Ledger Integrity & Non-Upgradable Closure Enforcer; verifies cryptographic bindings and enforces `mars1` checker grades `L0`–`L3` and literal emitted closure classes `recorded`, `evidence`, `model-proved`, `implementation-proved`, while relying on downstream provers for mathematical soundness).
- **Exact Inputs & Scope Bounds:**
  - `7` active Silverfire/platform `.mars` ledgers containing **`433` `requirement` declarations** (`533` total block declarations including statements, assumptions, trust, policies, evidence, quint, and constants):
    1. [`spec/SELUNE.mars`](../../../spec/SELUNE.mars) (`51` requirements)
    2. [`openspec/changes/selune-v030/obligations.mars`](../../../openspec/changes/selune-v030/obligations.mars) (`144` requirements)
    3. [`openspec/changes/selune-v030/verification/multicore/obligations.mars`](../../../openspec/changes/selune-v030/verification/multicore/obligations.mars) (`22` requirements)
    4. [`openspec/changes/selune-ecdsa/obligations.mars`](../../../openspec/changes/selune-ecdsa/obligations.mars) (`71` requirements)
    5. [`openspec/changes/selune-cardano-ledger/obligations.mars`](../../../openspec/changes/selune-cardano-ledger/obligations.mars) (`52` requirements)
    6. [`openspec/changes/selune-wasm-signing/obligations.mars`](../../../openspec/changes/selune-wasm-signing/obligations.mars) (`51` requirements)
    7. [`openspec/changes/selune-jasmin-silverfire/obligations.mars`](../../../openspec/changes/selune-jasmin-silverfire/obligations.mars) (`42` requirements)
  - Plus `7` additional subsystem/example `.mars` ledgers (`games/selunecraft/obligations.mars` `103`, `libs/ramdisk/obligations.mars` `84`, `libs/jenevelle/obligations.mars` `38`, `libs/jenevelle/obligations_v2.mars` `36`, `mars-next/examples/selune_commit_queue/obligations.mars` `8`, `mars-next/examples/token_escrow/obligations.mars` `8`, `examples/hello-selune/obligations.mars` `4`) = `14` ledgers totaling **`714` `requirement` declarations** and **`606/606`** verified 64-hex `code_pin` and receipt pins.
- **Exact Outputs / Receipts:** Structured check/audit/coverage diagnostics (`0` errors, `0` stale pins across all `7/7` active ledgers), Lean audit files (`emit-lean`), dependency graphs (`emit-graph`), and `ProofGatePolicy` / `ProofReceipt` JSON bundles (`derive-proof-policy`, `prove-receipt`, `verify-proof-receipt`).
- **Read-Only Invocation:**
  ```bash
  ./bin/selune mars check openspec/changes/selune-ecdsa/obligations.mars --fresh
  ./bin/selune mars audit openspec/changes/selune-jasmin-silverfire/obligations.mars --fresh
  ./bin/selune mars verify-proof-receipt \
    --receipt openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json \
    --policy openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.policy.json \
    --package proofs/crypto
  ./bin/selune mars self-test
  ```
- **Defects Caught in `v0.3.1`:**
  - Caught cascading stale `code_pin` digests across optimization waves (`33 -> 51 -> 60 -> 66` stale pins across Warden Ticks 0–10; `22` `code_pin` + `8` evidence pins at Tick 27; `12` stale pins at Tick 228 after edits to `mbcrypto.c` and `worker_controller.mjs`, cleared to `606/606` by Tick 229).
  - Exposed `6` `drop=0` vacuity gaps (`WD-MARS-003`) and missing witness/drop controls in `selune-jasmin-silverfire/obligations.mars`, closed by binding `7` live witnesses and `11` premise-drop countermodels (`e602045`).
- **Seeded Controls Refuted:** Killed mutations `01-L1` (deleted `EvOracleReplayFourTarget` evidence block) and `07-M6` (8-hex truncated SHA-256 `code_pin`) via `mars-check` in [`openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json).
- **Known Blind Spots / What It Cannot Prove:** `code_pin` checks symbol existence and full-file SHA-256 freshness, not universal negative properties over public `.mbti` interfaces (such as secret-to-GC escape hatches or mutable structs; see [`CLOSING-THE-IMPLEMENTATION-GAP.md`](../../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md)). MARS cannot verify code outside pinned files or detect compiler codegen regressions.

---

## 2. Model Checking & Protocol Falsification

### 2.1 Quint Protocol Model Checker & Single-Fault Mutant Suite (+ Veil / Apalache Backends)

- **Role:** Executable state-machine modeling, randomized trace simulation (`quint run`), unit-trace assertions (`quint test`), symbolic bounded model checking (`quint verify` / Apalache), and explicit-state verification (Veil `2.0`) over custody durability, split-FFI handle binding, multicore worker lifecycle, browser OPFS WAL custody, Cardano Conway governance, and platform worktree/commit-queue protocols.
- **Version & Binary / CLI Path:** `quint 0.35.0` (`$HOME/.local/bin/quint`, Node `26.13.1`, pinned in `toolchain.lock`); Veil `2.0` (`verse-lab/veil` commit `57447722e7f25f06c75cff8735d10d41697afc14`, managed via `quint veil`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L1`** (Bounded Formal — simulation traces, bounded BMC depth, and killed mutant matrices never promote to `L2` or `L3`; `mars1` checker grade: `L1` for Quint, `L2` for Veil).
- **Exact Inputs & Scope Bounds:**
  - Adversarial POSIX/FFI glue models:
    - [`spec/CustodyWalAnchor.qnt`](../../../spec/CustodyWalAnchor.qnt) (`5/5` tests; `CustodyWalAnchorSafe` positive model with invariant `SafetyInv` vs `CustodyWalAnchorBuggyLag` and `CustodyWalAnchorBuggyTrunc` across `wal.v3` + `.anchor`, `SIGKILL`, `ftruncate`, and `ReopenStartup`).
    - [`spec/VaultSplitFfiProtocol.qnt`](../../../spec/VaultSplitFfiProtocol.qnt) (`4/4` tests; `VaultSplitFfiSafe` positive model with invariant `NoLinearKeyExtraction` vs `VaultSplitFfiBuggyUnbound` modeling two-step `mbcrypto_vault_handle_derive_rfc6979_k` -> `mbcrypto_vault_handle_sign_scalar_ct`).
  - Core protocol models & **`32/32` Silverfire single-fault mutants** (`40/40` platform total with Conway):
    - [`models/quint/ecdsa_custody.qnt`](../../../models/quint/ecdsa_custody.qnt) + `16` mutants (`models/quint/ecdsa_custody_mutants/m1..m16`).
    - [`models/quint/silverfire_multicore.qnt`](../../../models/quint/silverfire_multicore.qnt) (`7` invariants) + `8` mutants (`models/quint/silverfire_multicore_mutants/mtm1..mtm8`).
    - [`models/quint/wasm_signing_custody.qnt`](../../../models/quint/wasm_signing_custody.qnt) (`maxSteps = 40`, `maxSamples = 2000`) + `8` mutants (`models/quint/wasm_signing_mutants/{accept_divergent_slots,early_release,lockless_slot_write,lost_reservation,omitted_wipe,p256_delete_before_revoke,stale_epoch_replay,worker_reuse}.qnt`).
    - Companion platform models: [`models/quint/cardano_conway.qnt`](../../../models/quint/cardano_conway.qnt) (`8` invariants + `8` mutants `cm1..cm8`), [`spec/cell_lifecycle.qnt`](../../../spec/cell_lifecycle.qnt) (`15,939,310` Veil MC states), [`spec/commit_queue_param.qnt`](../../../spec/commit_queue_param.qnt) (`4,059,693` Veil MC states), [`spec/sqlite_graph_adapter.qnt`](../../../spec/sqlite_graph_adapter.qnt).
- **Exact Outputs / Receipts:**
  - [`openspec/changes/selune-ecdsa/receipts/ecdsa-quint-mutants-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-quint-mutants-receipt.json) (`24/24` ECDSA + multicore mutants killed, `6/6` clean baselines passed, `13/13` negated witnesses violated).
  - [`bindings/wasm-signer/dist/quint_custody_receipt.json`](../../../bindings/wasm-signer/dist/quint_custody_receipt.json) (`8/8` WASM custody mutants killed, `6/6` required tier killed; `32/32` Silverfire mutants combined).
  - `8/8` Cardano Conway mutants killed (no committed receipt).
  - [`spec/receipts/apalache-commit-queue-bmc.receipt.txt`](../../../spec/receipts/apalache-commit-queue-bmc.receipt.txt), [`spec/receipts/veil-commit-queue-mc.receipt.txt`](../../../spec/receipts/veil-commit-queue-mc.receipt.txt), [`spec/receipts/cell-lifecycle-gc-hardened.receipt.txt`](../../../spec/receipts/cell-lifecycle-gc-hardened.receipt.txt).
- **Read-Only Invocation:**
  ```bash
  quint test spec/CustodyWalAnchor.qnt
  quint run --main=CustodyWalAnchorSafe --invariant=SafetyInv --max-samples=2000 spec/CustodyWalAnchor.qnt
  quint test spec/VaultSplitFfiProtocol.qnt
  quint run --main=VaultSplitFfiSafe --invariant=NoLinearKeyExtraction --max-samples=2000 spec/VaultSplitFfiProtocol.qnt
  quint test models/quint/ecdsa_custody.qnt
  quint verify --invariant=invAll models/quint/silverfire_multicore.qnt
  ```
- **Defects Caught in `v0.3.1`:** Caught explicit-state Veil BFS memory exhaustion on unbounded `cell_lifecycle_test.qnt` (`SIM: veil-mc-state-explosion`), resolved via explicit finite state bounds.
- **Seeded Controls Refuted:**
  - Reproduced independent review-track finding `S:F-01` (lagging external `.anchor` rollback) and unverified `ftruncate` short-write tail acceptance in `CustodyWalAnchorBuggyLag` / `CustodyWalAnchorBuggyTrunc` (`0` violations across `2,000` traces on `CustodyWalAnchorSafe`).
  - Reproduced independent review-track finding `F:F-03` (`R1-H7a`, two-step split-FFI linear key-extraction oracle `k = (z1 - z2)/(s1 - s2)`) in `3` steps on `VaultSplitFfiBuggyUnbound` (`0` violations across `2,000` traces on `VaultSplitFfiSafe`).
  - Killed `32/32` Silverfire single-fault mutants (`24/24` in `ecdsa-quint-mutants-receipt.json`, `8/8` in `bindings/wasm-signer/dist/quint_custody_receipt.json`) and `8/8` Cardano Conway mutants (no committed receipt).
- **Known Blind Spots / What It Cannot Prove:** Abstract protocol models verify only modeled transitions within finite bounds (`max-steps`, small abstract domains) and do not check byte-level SHA-256/HMAC framing, finite-field arithmetic mod `p`/`n`, POSIX `flock` PID inheritance, C11 pointer safety, or constant-time execution (see [`CLOSING-THE-IMPLEMENTATION-GAP.md`](../../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md)). Simulation (`quint run`) explores finite trace samples and cannot establish unbounded induction.

---

## 3. Theorem Proving

### 3.1 Lean `4.35.0` Kernel Prover & Statement-Bound `ProofAudit` (`spec/verify_lean.sh`)

- **Role:** Unbounded machine-checked mathematical proof kernel verifying elliptic-curve algebra (complete RCB formulas on `secp256k1` and `P-256` over characteristic $\neq 2$ fields with `NoTwoTorsion`), `9×29`-bit limb non-overflow & CIOS Montgomery bounds, 128-bit Wasm scalar blinding over $\mathbb{Z}/n\mathbb{Z}$, Jasmin `4×64` REDC/fold/SafeGCD/ABI/SF-01 laws, Cardano Conway conservation and ratification thresholds, and platform worktree/commit-queue invariants.
- **Version & Binary / CLI Path:** Lean `4.35.0` (`leanprover/lean4:v4.35.0`, commit `eb6cafb7290e8bd5f2937522d8d804f58f02bafc`; `$HOME/.elan/bin/lean`, `$HOME/.elan/bin/lake`, pinned in `toolchain.lock`), driven by [`spec/verify_lean.sh`](../../../spec/verify_lean.sh) via `./bin/selune verify-lean` (memory-capped under `systemd-run --user --scope -p MemoryMax=16G`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L3` `model-proved`** for positive kernel-audited declarations (`0` `sorry`, axioms strictly subset of `[propext, Classical.choice, Quot.sound]`; zero `implementation-proved` rows in `v0.3.1`); **`L0`** for native `bv_decide` negative controls (excluded from `L3` positive proofs).
- **Exact Inputs & Scope Bounds:**
  - `spec/lakefile.toml`, `spec/lean-toolchain`, and `16` `.lean` files under `spec/`:
    - Core `ProofAudit` (`215` audited declarations in [`spec/ProofAudit.lean`](../../../spec/ProofAudit.lean), including `145` Silverfire declarations independently audited in [`spec/EcdsaProofAudit.lean`](../../../spec/EcdsaProofAudit.lean): `73` in `spec/ecdsa_algebra_proofs.lean`, `44` in `spec/silverfire_field_bv_proofs.lean` / `SilverfireFieldBVStatements.lean`, `28` in `spec/wasm_signing_algebra_proofs.lean`; plus `cardano_conway_proofs.lean`, `cell_lifecycle*_proofs.lean`, `commit_queue*_proofs.lean`, `sqlite_graph_adapter_proofs.lean`, `selunecraft_*_proofs.lean`).
    - Jasmin standalone audit (`38` audited theorems in [`spec/JasminSilverfireProofAudit.lean`](../../../spec/JasminSilverfireProofAudit.lean) covering `P-256`/`secp256k1` REDC, $2^{256}$ fold, SafeGCD59/62 bounds, ABI v1 layout, and `SF-01` `retry_idx + 5` fixed window, with witness and drop theorems).
  - Combined total: **`253` zero-`sorry` audited theorems** (`215` core + `38` Jasmin).
- **Exact Outputs / Receipts:**
  - [`spec/receipts/lean-build-receipt.json`](../../../spec/receipts/lean-build-receipt.json) (`sha256:96ef8592...`; `openspec/changes/selune-ecdsa/receipts/lean-build-receipt.json`, `sha256:0554ffcd...`, is a separate run copy differing in `timestamp_utc` and `git_tree_sha`), recording `git_head`, `git_tree_sha`, `working_tree_dirty`, per-file `lean_file_sha256`, `theorems_audited = 215`, `ecdsa_theorems_audited = 145`, `sorry_count = 0`, and `axioms = ["propext", "Classical.choice", "Quot.sound"]`.
  - Standalone Jasmin `#eval` stdout: `JASMIN_SILVERFIRE_PROOF_AUDIT_OK: 38/38 theorems verified` (not stored as a field in `lean-build-receipt.json`).
- **Read-Only Invocation:**
  ```bash
  (cd spec && lake env lean ProofAudit.lean)
  (cd spec && lake env lean JasminSilverfireProofAudit.lean)
  ```
  *Repo-writing receipt update:* `./bin/selune verify-lean` (invokes `spec/verify_lean.sh`, overwriting `spec/receipts/lean-build-receipt.json`; see [`manual/how-to-guides.md`](../manual/how-to-guides.md#stage-4-prove-algebraic-and-bitvector-invariants-in-lean-4)).
- **Defects Caught in `v0.3.1`:** Closed Step-6 external arbitration finding `F-04` (receipt-backed Lean theorem-pinning gap) by hashing every `spec/*.lean` file and asserting exact theorem signatures and axiom lists at build time, failing closed on dirty working trees unless `--allow-dirty` is explicitly passed.
- **Seeded Controls Refuted:** Killed mutation `LEAN-TRUE` (replacing `secp256k1_fe9_mul_no_u64_overflow` with `True := trivial`) via statement-bound theorem-type checking (`lean-audit` in [`openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json)).
- **Known Blind Spots / What It Cannot Prove:** Proves properties of Lean mathematical definitions, not the compiled MoonBit/C/Jasmin machine binaries (`libs/crypto_field/fe9.mbt`, `mbcrypto.c`, `.s` assembly); does not detect secret-dependent branches, stack leaks, C11 memory bugs, or POSIX durability errors.

### 3.2 Selûne Formal Verification Bridge (`libs/formal_bridge/`, `./bin/selune formal`)

- **Role:** Pure-MoonBit multi-backend verification orchestrator and manifest replay gate linking pinned production source files and proof fixtures to live Lean `4.35.0` kernel checks, Clang `23.1.3` LLVM-IR extraction (`-O2 -emit-llvm`), dual-SMT relational constant-time proofs (Z3 `5.3.3` + cvc5 `1.4.2`), and external backend availability probes (`cbmc`, `bitwuzla`, `binsec`, `cv`/CryptoLine, `saw`).
- **Version & Binary / CLI Path:** Pure MoonBit CLI `libs/formal_bridge/_build/native/release/build/cmd/selune_formal/selune_formal.exe` invoked via `./bin/selune formal <probe|dogfood|verify|refresh-production-pins|cbmc>`; orchestrated solvers: Lean `4.35.0`, Clang `23.1.3`, Z3 `5.3.3` (`$HOME/.local/bin/z3`), cvc5 `1.4.2` (`$HOME/.local/bin/cvc5`), pinned in `toolchain.lock`.
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L3` `model-proved`** on the Lean kernel lane (`4` positive proofs); **`L2`** on the LLVM-IR relational CT lane (`10` positive proofs across Z3 and cvc5); **`L0`** on native `bv_decide` negative controls (`2` refuted controls). Strictly non-upgradable (`upgradable_to_l3: false` on every `L2` entry).
- **Exact Inputs & Scope Bounds:**
  - [`libs/formal_bridge/fixtures/release-manifest.json`](../../../libs/formal_bridge/fixtures/release-manifest.json): pins SHA-256 digests of `25` fixture targets (`14` positive obligations, `6` negative controls, `5` external probes), exact theorem types of the `4` positive Lean obligations, and `production_sources` SHA-256 digests for `libs/crypto_field/fe9.mbt`, `libs/crypto_field/mont.mbt`, `libs/crypto_ecdsa/verify.mbt`, `libs/crypto_ecdsa/sign.mbt`, and `libs/crypto_ffi/csrc/mbcrypto.c`.
  - C model fixture `libs/formal_bridge/fixtures/silverfire_ct_kernels.c`.
- **Exact Outputs / Receipts:** [`openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json): `14/14` positive proved (`4` `L3` `model-proved` Lean + `10` `L2` Z3/cvc5 LLVM-IR CT), `6/6` negative controls refuted (`2` Lean `bv_decide` + `4` Z3/cvc5 leaky-branch), `core_gates_passed: true`, `all_gates_passed: false` (`binsec`, `cv`, `saw` return `tool-error` because they are not installed on this host; `cbmc` returns `disproved` on `silverfire_ct_kernels.c` under `--unsigned-overflow-check`, and `bitwuzla` returns `disproved` with a parser error when probed directly on the C source file).
- **Read-Only Invocation:**
  ```bash
  ./bin/selune formal probe --json
  ./bin/selune formal verify \
    --manifest libs/formal_bridge/fixtures/release-manifest.json \
    --replay \
    openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json
  ```
- **Defects Caught in `v0.3.1`:** Closed Step-6 external arbitration finding `F-03` (unverified release manifest) by making `--manifest` mandatory and adding `--replay` live re-execution (`libs/formal_bridge/live_native_wbtest.mbt` verifies that replacing a re-pinned Lean theorem with `True := trivial` fails theorem-type replay).
- **Seeded Controls Refuted:** Refuted `6/6` negative controls (`silverfire_ct_select_broken_mask_neg`, `silverfire_fe9_limb31_overflow_neg`, `sf_leaky_kernel`, `sf_secret_branch_mutant`) in `formal-bridge-impl-receipt.json`.
- **Known Blind Spots / What It Cannot Prove:** The `10` LLVM-IR relational CT obligations verify `libs/formal_bridge/fixtures/silverfire_ct_kernels.c` rather than the entire linked MoonBit/Jasmin release ELF binary. External engines `binsec_rel`, `cryptoline`, and `saw` are unprovisioned locally on `aarch64` (`tool-error`, zero proof credit). `SF-EXT-PROBE-cbmc` reports the intended unsigned wrap `(uint64_t)0 - c` in `silverfire_ct_kernels.c` as an overflow under `--unsigned-overflow-check`; the probe result is `disproved` and carries no proof credit.

### 3.3 Dual-Prelude MoonBit `moon prove` & Mirror Parity (`./bin/selune prove`, `scripts/gen-crypto-mirrors.sh`)

- **Role:** Deductive source-level verification of MoonBit `proof_enabled = true` kernel packages via Why3 `1.7.2` + Z3 `5.3.3` + cvc5 `1.4.2` under both the unbounded integer prelude (`default`) and 32-bit signed machine-integer prelude (`--machine-int`), coupled with deterministic normalized structural diffs and constant/mask parity checks between production packages and standalone proof mirrors.
- **Version & Binary / CLI Path:** `moon 0.1.20261126` (`$HOME/.moon/bin/moon`), `moonc v1.0.0-rc1+3c0520448`, `moonc-prove` (`$HOME/.moon/bin/moonc-prove`), Why3 `1.7.2` (`$HOME/.moon/lib/why3`), Z3 `5.3.3`, cvc5 `1.4.2` (pinned in `toolchain.lock`); invoked via `./bin/selune prove` (refuses unpinned solvers unless `SELUNE_ALLOW_UNPINNED_SOLVER=1`) and [`scripts/gen-crypto-mirrors.sh`](../../../scripts/gen-crypto-mirrors.sh).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** (Implementation Deductive — direct `proof_enabled = true` packages avoid mirror drift; bitwise crypto mirrors stay bounded at `L2` via normalized structural/constant parity checks; neither verifies `moonc` backend lowering).
- **Exact Inputs & Scope Bounds:**
  - [`proofs/crypto/`](../../../proofs/crypto/) (**`48/48` dual-prelude goals**: `mont_fe9_kernels.mbt`, `ecdsa_kernels.mbt`, `crypto_kernels.mbt` including `advance_ticket_fence`).
  - Direct production proof packages & standalone arithmetic kernels:
    - `libs/crypto_proof_kernels/` (`15/15` dual-prelude goals)
    - `libs/crypto_wasm_signer/prove_kernels/` (`16/16` dual-prelude goals)
    - `libs/cardano_ledger/kernels/` (`14/14` dual-prelude goals) & `proofs/cardano/` (`14/14` dual-prelude goals)
    - `libs/policy/proofs/audit_termination_proofs.mbt` (`9` standalone arithmetic proof kernels — `audit_lyapunov_measure`, `audit_measure_decreases_round`, `audit_measure_decreases_round_with_tier_latch`, `audit_measure_decreases_arbitrate`, `audit_measure_decreases_recheck`, `audit_rounds_bounded_by_cap`, `audit_hard_block_dominates`, `audit_tier_cap_monotone`, `audit_terminal_absorbing` — discharging `14/14` dual-prelude goals; no committed receipt)
    - `games/selunecraft/src/survival/kernel/` (`8/8` dual-prelude goals) & `games/selunecraft/src/formal_kernels/` (`53/53` dual-prelude goals)
    - `site/verify_mbt/proofs/` (pure SVG gate predicates; no committed receipt)
  - **Mirror alignment scope:**
    - `default_mirror_registry()` (`libs/warden/checks.mbt:4695-4702`, enforced by `WD-DRIFT-001`) checks **`4/4` file pairs**: `libs/crypto_field/mont.mbt` ↔ `proofs/crypto/mont_fe9_kernels.mbt`, `libs/crypto_field/fe9.mbt` ↔ `proofs/crypto/mont_fe9_kernels.mbt`, `libs/cardano_ledger/bbody_exec.mbt` ↔ `proofs/cardano/conway_kernels.mbt`, and `libs/crypto_execution/coordinator.mbt` ↔ `proofs/crypto/crypto_kernels.mbt`.
    - `scripts/gen-crypto-mirrors.sh` performs **normalized structural diffs** (via fixed rewrite normalizers requiring zero textual diff, not byte-identical file equality) across 5 function pairs in `fe9.mbt`/`mont.mbt` ↔ `mont_fe9_kernels.mbt`, plus constant/mask/shift parity checks covering `libs/crypto_field/params.mbt` and `libs/crypto_core/limbs.mbt` against `proofs/crypto/{mont_fe9,ecdsa,crypto}_kernels.mbt`.
- **Exact Outputs / Receipts:**
  - [`openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json) & `proofs-crypto.machine-int.proof-receipt.json` (`48/48` goals each) + `*.policy.json`.
  - [`openspec/changes/selune-ecdsa/receipts/crypto-proof-kernels.default.proof-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/crypto-proof-kernels.default.proof-receipt.json) & `crypto-proof-kernels.machine-int.proof-receipt.json` (`15/15` goals each).
  - [`libs/crypto_wasm_signer/dist/moon_prove_receipt.json`](../../../libs/crypto_wasm_signer/dist/moon_prove_receipt.json) (`16/16` goals each prelude).
  - [`openspec/changes/selune-cardano-ledger/receipts/cardano-kernels.default.proof-receipt.json`](../../../openspec/changes/selune-cardano-ledger/receipts/cardano-kernels.default.proof-receipt.json), `cardano-kernels.machine-int.proof-receipt.json` (`14/14` each), and `proofs-cardano.{default,machine-int}.proof-receipt.json` (`14/14` each).
  - [`games/selunecraft/src/formal_kernels/moon-prove.receipt.txt`](../../../games/selunecraft/src/formal_kernels/moon-prove.receipt.txt) (`8` `survival/kernel` + `53` `formal_kernels` = `61` goals each prelude).
- **Read-Only Invocation:**
  ```bash
  ./bin/selune prove crypto
  ./bin/selune prove --machine-int crypto
  ./scripts/gen-crypto-mirrors.sh --check
  ```
  *Artifact-writing receipt emission:* `./bin/selune prove --emit-receipt /mnt/ai-scratch/proofs-crypto.default.proof-receipt.json crypto` writes a new JSON receipt to the specified path (see [`manual/how-to-guides.md`](../manual/how-to-guides.md#stage-5-add-dual-prelude-moon-prove-contracts) for updating committed receipts).
- **Defects Caught in `v0.3.1`:** Exposed the unwired proof-mirror gap where `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` proved `Int64.max_value` saturation while production `libs/crypto_execution/coordinator.mbt` ran unchecked `+ 1L` (`SIM: adversarial-glue-quint-and-mirror-wiring`), resolved by wiring `advance_monotonic_counter_checked` and adding the 4th pair to `default_mirror_registry()`.
- **Seeded Controls Refuted:** Killed `02-K1` (`ecdsa_ct_lookup_window_bound` ignoring input byte, via `prove-crypto`), `02-P1` (`31264UL -> 31263UL` stage-2 fold constant, via `mirror-diff`), and `10-M01` (`977 -> 976` canonical store fold, via `mirror-diff`) in [`openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json).
- **Known Blind Spots / What It Cannot Prove:** Upstream `moonc prove` rejects unsigned bitwise operators (`&`, `|`, `^`, `<<`, `>>`, `.lnot()`) with `Error [4207]` (`moonbitlang/moonbit-docs#1384`), requiring bitwise crypto kernels to use parity-checked mirrors rather than direct `proof_enabled = true` production packages. Source-level `moon prove` cannot observe `moonc` C/Wasm/JS code generation or timing side channels.

---

## 4. Verified Assembly & Static Constant-Time

### 4.1 Jasmin `2026.09.0` Compiler (`jasminc`), CT/SCT Checker (`jasmin-ct`) & Safety Analyzer (`jasmin-checksafety`)

- **Role:** Coq-verified Interaction-Tree (`it_compile_prog_to_asmP`, `0` Coq `Admitted`) cryptographic assembly compiler emitting x86-64 ADX/BMI2 (`MULX`/`ADCX`/`ADOX`) field and coarse point kernels and stock ARMv8-A scalar leaves, paired with static Data-Oblivious / Speculative Constant-Time typing (`jasmin-ct --doit --sct`) and Apron + PPL abstract-interpretation memory/overflow safety checking (`jasmin-checksafety`).
- **Version & Binary / CLI Path:** Jasmin `2026.09.0`: `$HOME/.local/opt/jasmin-2026.09.0/bin/{jasminc,jasmin-ct,jasmin-checksafety}` (symlinked into `$HOME/.local/bin/`; `aarch64` native OCaml 5.2.1 build on `muninn` and `x86_64` Debian Trixie package on `huginn`; SHA-256s pinned in [`JASMIN-MANIFEST.json`](../../../libs/crypto_jasmin/gen/JASMIN-MANIFEST.json) and `toolchain.lock`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** (Coq-verified semantic preservation + static DOIT/SCT + Apron safety; permanently capped below `L3` by `JasminSf024` unlinked Coq CT preservation and `JasminSf023`/`A4` hardware timing boundary).
The [current build inventory](../../JASMIN-BUILD.md) covers nine x86-64 targets, including the noncrypto checksum, and seven ARM64 targets. Six host digest pairs differ and one second-host measurement is missing. Cross-host parity remains open. The historical nine-target count and host exception do not describe the current gate.

Run the local inventory checks separately from release verification.

  ```bash
  make -C libs/crypto_jasmin check-local
  make -C libs/crypto_jasmin check-jasmin
  make -C libs/crypto_jasmin repro RECEIPT_OUT="$PWD/jasmin-repro.json"
  # Concrete per-slice checks (working directory: libs/crypto_jasmin):
  (cd libs/crypto_jasmin && jasmin-ct --arch=x86-64 --doit --slice=sfj_k1_sign_core_ct_x86 jazz/x86_64/secp256k1_point_ct.jazz)
  (cd libs/crypto_jasmin && jasmin-ct --arch=x86-64 --sct  --slice=sfj_k1_sign_core_ct_x86 jazz/x86_64/secp256k1_point_ct.jazz)
  (cd libs/crypto_jasmin && jasmin-checksafety --arch=x86-64 --param="sfj_k1_fp_mul>rp,ap,bp;" jazz/x86_64/secp256k1_fp.jazz)
  (cd libs/crypto_jasmin && jasmin-ct --arch=armv8a --doit --slice=sfj_arm_table_select_ct jazz/aarch64/sfj_arm_leaves.jazz)
  ```
- **Defects Caught in `v0.3.1`:**
  - Surfaced five Jasmin `2026.09.0` `armv8a` backend limitations before implementation (`UMULH`/`Omulu`, `SBCS`/`Osubcarry`, selective `SLH`, AdvSIMD vector support, and `jasmin-checksafety` unimplemented in the `armv8a` backend; architectural rationale in [`manual/explanation.md`](../manual/explanation.md)).
  - Caught x86-64 `#MULX` `RDX` operand pinning conflicts and non-identical cross-host codegen in `p256_point_pub.s` (`JasminSf002`, open and deferred to `v0.3.2`).
- **Seeded Controls Refuted:** Rejected all seeded negative CT controls (`exit 1`) across `x86-64 --doit`, `x86-64 --sct`, and `armv8a --doit`, plus Makefile fail-closed controls (stale `.s` on failed `jasminc`, mutated committed `p256_point_pub.s`) recorded in `JASMIN-MANIFEST.json`.
- **Known Blind Spots / What It Cannot Prove:** `jasmin-ct` is an unverified OCaml checker and live Jasmin `2026.09.0` lacks a linked Coq proof of constant-time preservation (`JasminSf024`). `jasmin-checksafety` is unimplemented in the Jasmin `2026.09.0` `armv8a` backend (`safetyMain.ml:68-70` raises `HiError`) and does not cover full x86-64 point loops. Jasmin does not verify C11 ABI shims, linker boundaries, or hardware DOITM/DIT (`JasminSf023`/`A4`).

### 4.2 3-Lane (`check_ct_asm.sh`) & 4-Lane ARM64 (`verify_arm64_ct_asm.sh`) Static CT Assembly & LLVM-IR Gates

- **Role:** Deterministic zero-Python multi-compiler static constant-time verifiers checking that GCC `-O2 -S`, Clang `-O2 -S`, and Clang `-O2 -S -emit-llvm` do not emit secret-dependent branches, indirect jumps, or variable-time division opcodes in C11 vault RFC 6979 / SafeGCD62 / inversion routines or ARM64 hybrid field/point CT kernels.
- **Version & Binary / CLI Path:**
  - [`libs/crypto_ffi/csrc/check_ct_asm.sh`](../../../libs/crypto_ffi/csrc/check_ct_asm.sh) (`3` mandatory lanes on x86-64 and ARM64: GCC `16.1.1`/`16.2.1` `.s`, Clang `23.1.3` `.s`, Clang `23.1.3` LLVM-IR `.ll`).
  - [`libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh`](../../../libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh) (`4` lanes on ARM64: C-source AST check + GCC `.s` + Clang `.s` + Clang LLVM-IR `.ll` with `-mgeneral-regs-only -fno-lto`, plus mandatory `--neg-control` injecting `if (k[0] & 1ULL)`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** (TU-level static compiler-output inspection; `JasminSf018` linked relational binary CT remains open and deferred to `v0.3.2`).
- **Exact Inputs & Scope Bounds:**
  - `check_ct_asm.sh`: `libs/crypto_ffi/csrc/mbcrypto.c` audited on `mbcrypto_rfc6979_select_candidate_ct`, `mbcrypto_safegcd62_divsteps_ct`, and `mbcrypto_ct_modinv_u256` (forbids ARM64 `cbz`/`cbnz`/`tbz`/`tbnz`/`b.*`/`bc.*`/`udiv`/`sdiv`, x86-64 `j*`/`loop*`/`div*`/`idiv*`, LLVM-IR `br i1`/`switch`/`udiv`/`sdiv`), and confirms zero `alloca [64 x i32]` stack-schedule allocations in Clang `-O2 -emit-llvm` after `4c109af`.
  - `verify_arm64_ct_asm.sh`: `4` ARM64 hybrid CT TUs (`libs/crypto_jasmin/csrc/aarch64/{secp256k1,p256}_{field,point}_ct.c`); confirms `mul` + `umulh` presence, `0` `udiv`/`sdiv`/`br`/`cbz`/`cbnz`/`tbz`/`tbnz`, `0` branches in both field TUs, and every point branch classified as a fixed-bound public loop backedge (e.g., bounds `[21, 22, 9, 32]` on `p256_point_ct.c`) or `__stack_chk_guard`.
- **Exact Outputs / Receipts:** Fail-closed stdout/stderr verdicts (`OK: CT assembly and LLVM-IR gate passed (2 compiler(s), 3 lane(s) checked)` and `PASS [3-lane ARM64 CT negative control] secret if (k[0] & 1) rejected (exit 1 on C, GCC .s, Clang .s, Clang .ll)` — tool string and manifest key say `3-lane`; the gate runs `4` lanes: C source, GCC `.s`, Clang `.s`, Clang `.ll`), summarized in [`JASMIN-MANIFEST.json`](../../../libs/crypto_jasmin/gen/JASMIN-MANIFEST.json) (`assurance_gates.arm64_c11_three_lane_ct_asm`).
- **Read-Only Invocation:** (`make -C libs/crypto_jasmin check-ct-asm-arm64` writes temporary compiler intermediates only under `BUILD_DIR`.)
  ```bash
  ./libs/crypto_ffi/csrc/check_ct_asm.sh --source libs/crypto_ffi/csrc/mbcrypto.c
  make -C libs/crypto_ffi/csrc ct-asm-check
  make -C libs/crypto_jasmin check-ct-asm-arm64
  ```
- **Defects Caught in `v0.3.1`:** Blocked `SF-01` (RFC 6979 fixed-window rejection) secret-dependent early-break `if (valid == 1ULL)` regressions across GCC, Clang, and LLVM-IR (`SIM: rfc6979-rejection-branch-and-order-oracle`).
- **Seeded Controls Refuted:** Automated secret-branch negative control (`if (k[0] & 1ULL)`) rejected independently with `exit 1` across all 4 lanes (C source, GCC `.s`, Clang `.s`, Clang `.ll`).
- **Known Blind Spots / What It Cannot Prove:** Single-translation-unit syntactic/CFG check — cannot prove full relational non-interference over linked release ELFs (`JasminSf018`), cannot track secret-dependent memory-address indexing through arithmetic expressions, and cannot verify hardware `PSTATE.DIT` / `DOITM` enforcement (`A4`).

### 4.3 Canonical CT Source-Digest Gate (`./bin/selune check-ct-digest`)

- **Role:** Fail-closed freshness gate recomputing the canonical sorted SHA-256 manifest digest over all `46` CT-scope source files (explicitly requiring `libs/crypto_ffi/csrc/mbcrypto.c` and all `libs/crypto_jasmin` CT sources), verifying exact match against all `4/4` committed dual-host CT receipts (`verdict == "Admitted"`, `branch_leak_count == 0`), and chaining `check_ct_asm.sh`.
- **Version & Binary / CLI Path:** Implemented in [`bin/selune`](../../../bin/selune) (`cmd_check_ct_digest` / `cmd_check_ct_digest_single`, POSIX bash + `sha256sum` + `jq`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** `L0` / Cryptographic Binding Gate (checks digest alignment between disk sources and `L0`/`L2` CT receipts; proves freshness, not constant-time security itself).
- **Exact Inputs & Scope Bounds:** All `46` files enumerated in `digest_provenance.canonical_source_files` + the `4` dual-host CT receipts under `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct*.json`.
- **Exact Outputs / Receipts:** Deterministic stdout `CT_DIGEST PASS: sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285 (46 CT-scope files including libs/crypto_ffi/csrc/mbcrypto.c)` + `CT_ASM PASS`; exits `1` on any mismatch, missing file, non-`Admitted` verdict, or nonzero `objdump` leak count.
- **Read-Only Invocation:**
  ```bash
  ./bin/selune check-ct-digest
  ```
- **Defects Caught in `v0.3.1`:** Exposed cross-repo CT receipt digest drift during Step-6 arbitration (`SIM: step6-arbitration-fix-recheck` / `SIM-9`).
- **Seeded Controls Refuted:** Rejected `07-M5` (comment edit + `touch` mtime spoofing on `libs/crypto_field/mont.mbt`) and `10-M09` (dropped custody rollback check in CT-scope `file_sink_native.mbt`, also caught semantically by `unit-custody`) via `ct-digest` in [`openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json). Because a SHA-256 source-digest gate flags any un-reverified byte edit to the 46 CT-scope files, these kills verify tamper/freshness sensitivity rather than semantic bug classification.
- **Known Blind Spots / What It Cannot Prove:** Detects post-receipt source modifications only; cannot catch defects already present when the receipt was generated, nor host compiler/kernel/microcode changes outside the pinned source list.

### 4.4 Live `objdump -d` & `readelf` Disassembly Auditor (`libs/silverfire_ct/objdump_audit.mbt`, `make check-elf`)

- **Role:** Live machine-code disassembly and ELF-header auditor executing `objdump -d` directly on the exact compiled native CT harness binary (matched by SHA-256, refusing operator CLI overrides) and checking `GNU_STACK RW`, `.note.GNU-stack`, and expected hardware ISA opcodes (`MULX`/`ADCX`/`ADOX` on x86-64, `MUL`/`UMULH` on ARM64) across Jasmin objects.
- **Version & Binary / CLI Path:** GNU `objdump` and `readelf` (`GNU Binutils 2.46.0`, `/usr/bin/objdump`, `/usr/bin/readelf`), programmatically invoked and parsed by [`libs/silverfire_ct/objdump_audit.mbt`](../../../libs/silverfire_ct/objdump_audit.mbt) (embedded inside `ecdsa_ct_harness.exe`) and [`libs/crypto_jasmin/Makefile`](../../../libs/crypto_jasmin/Makefile) (`check-elf`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** (Binary static opcode inspection on the final linked executable and object files; complementary to `L0` statistical timing).
- **Exact Inputs & Scope Bounds:**
  - Compiled release binary `examples/oracles/ecdsa/ct/_build/native/release/build/hoskinson/ecdsa_ct_harness/ecdsa_ct_harness.exe` (SHA-256 `11f04246...` ARM64, `9aac7a32...` x86-64); scans all `17` default CT symbol prefixes and enforces presence of all `6` mandatory ECDSA symbol families (`signing`, `rfc6979`, `hmac`, `field_inversion`, `sf_ecdsa_vault_sign_s_rfc6979_ct`, `mbcrypto_rfc6979_select_candidate_ct`).
  - Jasmin `.o` objects (`8/8` x86-64, `4/4` ARM64 CT + `sfj_arm_leaves.o`) and `4` test binaries in `make check-elf` (verifying `.note.GNU-stack` non-executable stack markings so linking Jasmin `.s` objects does not flip stack permissions to `RWE`).
- **Exact Outputs / Receipts:** Embedded `objdump_scan` block inside all `4/4` `openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct*.json` receipts:
  - **`114/114` CT symbols scanned** (`26,333` instructions ARM64 / `44,392` instructions x86-64), **`31` strict zero-branch kernels**, **`0` flagged findings** (`0` branch leaks, `0` variable-time `div`/`idiv`/`udiv`/`sdiv`), `objdump_gate_passed: true`.
  - `make check-elf`: `PASS: x86-64 ELF GNU-stack & MULX/ADCX/ADOX disassembly check (8/8 objects)` / `PASS: aarch64 ELF GNU-stack & MUL/UMULH disassembly check (4/4 CT objects)`.
- **Read-Only Invocation:** (`make check-elf` builds objects only under `BUILD_DIR`; the CT harness writes its JSON report to the `--out` scratch path.)
  ```bash
  make -C libs/crypto_jasmin check-elf
  # Embedded live scan inside CT harness (writes JSON to /mnt/ai-scratch/ct-check.json; CLI override flags are hard-rejected):
  examples/oracles/ecdsa/ct/_build/native/release/build/hoskinson/ecdsa_ct_harness/ecdsa_ct_harness.exe \
    --samples 20000 --warmup 1000 --pin-cpu 2 --out /mnt/ai-scratch/ct-check.json
  ```
- **Defects Caught in `v0.3.1`:** Caught LLVM/Clang lowering branchless `neg_mask` select into conditional `jne` instructions on x86-64 (paired with live `dudect`, documented in [`FormalMethodsGlueGapAndNegativeInvariants.md`](../../../llm-wiki/wiki/concepts/FormalMethodsGlueGapAndNegativeInvariants.md)).
- **Seeded Controls Refuted:** None standalone in `v0.3.1` (CLI override flags `--branch-leaks` etc. are unit-tested fail-closed in `libs/silverfire_ct/`).
- **Known Blind Spots / What It Cannot Prove:** Static per-symbol opcode scan without dynamic binary taint tracking (`valgrind`/`ctgrind` not executed); cannot detect secret-dependent memory-address indexing, cache-set collisions, or microarchitectural variable-latency multiplication when `PSTATE.DIT = 0` (`A4`).

### 4.5 Zero-Secret Worker & Public-API Symbol Gate (`nm --defined-only`, `nm -a`, `nm -D`)

- **Role:** Link-level isolation gate enforcing `JASMIN-SF-022` / `CAG-26` (zero signing, nonce, vault, secret comb, Booth, RCB, or DIT symbols inside verify-only multicore workers and public object files; note that `JASMIN-MANIFEST.json:492` carries a legacy string `"JASMIN-SF-020 / CAG-26"`, whereas `JASMIN-SF-022` is the verify-only worker linkage requirement in `openspec/changes/selune-jasmin-silverfire/specs/jasmin-silverfire/spec.md:215`) and dynamic ABI allowlisting (`18/18` `sf_*` symbols only in `libsilverfire.so.1`).
- **Version & Binary / CLI Path:** GNU `nm` (`GNU Binutils 2.46.0`, `/usr/bin/nm`), wired into:
  1. Live worker binary audit [`libs/silverfire_mt/cmd/sfmt_bench/bench_audit_stub.c`](../../../libs/silverfire_mt/cmd/sfmt_bench/bench_audit_stub.c) (`/usr/bin/nm --defined-only` spawned via `posix_spawn` on `selune_mcw.exe`).
  2. Build-time public-object isolation gate [`libs/crypto_jasmin/Makefile`](../../../libs/crypto_jasmin/Makefile) (`nm-check`, running `nm -a` on all verify-only `.o` files built with `-DSFJ_PUB_ONLY=1`).
  3. Dynamic export gate [`ffi/c/Makefile`](../../../ffi/c/Makefile) (`check-exports`, running `nm -D --defined-only libsilverfire.so.1`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** (Link-level binary symbol isolation check on unstripped ELFs and relocatable objects).
- **Exact Inputs & Scope Bounds:** Unstripped `libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe`, verify-only `.o` files (`sf_jasmin_dispatch_pub.o`, `sf_jasmin_pub_bridge.o`, `sf_schnorr_batch_pub.o`, `sf_precomp_{secp,p256}_pub.o`, `{secp256k1,p256}_point_pub.o`), and `ffi/c/build/libsilverfire.so.1`. Forbidden regex: `(sfj_.*_ct|sfj_.*_sign|sfj_vault|sfj_dit|sfj_arm_dit|sfj_k1_comb|sfj_p256_precomp_ct|booth|rcb_add|mbcrypto|rfc6979)`.
- **Exact Outputs / Receipts:**
  - `nm_audit` block in [`openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json`](../../../openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json) (`worker_bin_path`: `.../libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe`, SHA-256 `b53d5e05...`) and [`silverfire-mt-huginn-scaling.json`](../../../openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json) (SHA-256 `0c0cc270...`): `tool: "/usr/bin/nm --defined-only"`, `0` forbidden secret symbols and `0` literal sign matches on both hosts.
  - `JASMIN-MANIFEST.json` (`public_secret_link_isolation`: `make_nm_check = PASS`, `selune_mcw_nm_audit = PASS`).
  - `EXPORT_ALLOWLIST_OK` (`18/18` `sf_*` symbols under version node `SILVERFIRE_1.0`).
- **Read-Only Invocation:**
  ```bash
  make -C libs/crypto_jasmin nm-check
  make -C ffi/c check-exports
  /usr/bin/nm --defined-only \
    libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe
  ```
- **Defects Caught in `v0.3.1`:** None in `v0.3.1` (enforced link-isolation invariants across Hillclimb R5–R10 kernel integration commits `b4461e1` and `8ab7537`).
- **Seeded Controls Refuted:** None standalone in `v0.3.1`.
- **Known Blind Spots / What It Cannot Prove:** Unreliable on stripped binaries (policy requires unstripped symbol tables and link-map inspection); checks static symbol reachability rather than runtime memory maps, `dlopen` behavior, or IPC frame contents.

---

## 5. Bounded Model Checking, Sanitizers & Fuzzing

### 5.1 CBMC `6.11.0` + Bitwuzla `0.11.0` Unmodified C11 Model Checker (`./bin/selune formal cbmc`, `make check-cbmc`)

- **Role:** Bit-precise C11 model checker that `#include`s unmodified production C11 cryptographic, vault, IPC, and ARM64 hybrid field/point sources directly under `--unwinding-assertions` (`0` silent loop truncations) plus a mandatory 1-bit negative control mutant.
- **Version & Binary / CLI Path:** CBMC `6.11.0` (`$HOME/.local/bin/cbmc`, SHA-256 `497c8a37...`) + Bitwuzla `0.11.0` (`$HOME/.local/bin/bitwuzla`, SHA-256 `93a70162...`) + CaDiCaL SAT (pinned in `toolchain.lock`); orchestrated by [`tools/cbmc/run_cbmc.sh`](../../../tools/cbmc/run_cbmc.sh) (`./bin/selune formal cbmc`, `MemoryMax=12G`) and [`libs/crypto_jasmin/Makefile`](../../../libs/crypto_jasmin/Makefile) (`check-cbmc`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** (Total CBMC when `--unwinding-assertions` succeeds with `0` unwinding failures and the mandatory negative control refutes cleanly; capped at `L1` for any bounded harness lacking unwinding closure).
- **Exact Inputs & Scope Bounds (`8` harnesses across `2` independent suites = `14,289/14,289` properties combined, `0` unwind fails):**
  1. **C11 Vault & IPC TCB Suite (`tools/cbmc/run_cbmc.sh`, `2,536/2,536` + `1/1` neg-control; no committed receipt):**
     - `harness_mbcrypto_sf01.c` (`libs/crypto_ffi/csrc/mbcrypto.c`, `--bitwuzla --bounds-check --pointer-check --pointer-overflow-check --signed-overflow-check --div-by-zero-check --undefined-shift-check --unwinding-assertions`, exact loop unwinding): `1,170` properties ($2^{256}$ curve-order allowlist, `ct_sub_u256`, `ct_bits2octets_mod_order`, `ct_mod_add_u256`, `mbcrypto_rfc6979_select_candidate_ct`).
     - `harness_mbcrypto_arena.c` (`mbcrypto.c`, `--sat-solver cadical` + `--conversion-check --unwinding-assertions`, exact loop unwinding): `641` properties (domain isolation, `64+16` slot/scratch bounds, `768 B` workspace, `mbcrypto_secure_zero`, universal $2^{64}$ handle resolution, `(token, gen_epoch, curve_id)` binding, `UINT32_MAX` retirement).
     - `harness_sfmt_pool.c` (`ffi/c/src/silverfire_client.c` + `libs/silverfire_mt/csrc/sfmt_pool.c`, `--sat-solver cadical` + `--unsigned-overflow-check --conversion-check --unwind 18 --unwinding-assertions`): `725` properties (`sf_decode_hdr`/`sf_encode_hdr`, tagged handle tokens, triple framing, `sfmt_copy_abs_path`, all $2^{16}$ `poll` masks).
     - `harness_neg_control.c` (1-bit mutant `cand <= order`, `--sat-solver cadical --unwinding-assertions`): must exit `10` (`cProverStatus == "failure"`, `0` unwind fails) with exact 256-bit `secp256k1` order counterexample.
  2. **ARM64 Hybrid C11 Field & Point Suite (`libs/crypto_jasmin/Makefile` `check-cbmc`, `11,753/11,753`, `--bitwuzla --unwinding-assertions`):**
     - `cbmc_harness_k1_field.c`: `2,540` properties (exact loop unwinding, `--bounds-check --pointer-check --pointer-overflow-check --signed-overflow-check --div-by-zero-check --undefined-shift-check`).
     - `cbmc_harness_p256_field.c`: `2,836` properties (same flags).
     - `cbmc_harness_k1_point.c`: `5,602` properties (same flags).
     - `cbmc_harness_p256_point.c`: `775` properties (`--object-bits 12 --bounds-check --pointer-check --signed-overflow-check --div-by-zero-check --unwinding-assertions`).
- **Exact Outputs / Receipts:**
  - [`libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`](../../../libs/crypto_jasmin/gen/JASMIN-MANIFEST.json) (`assurance_gates.arm64_cbmc_bitwuzla`): **`11,753/11,753`** ARM64 properties (`0` failed, `0` unwind failures).
  - C11 Vault & IPC TCB suite (`tools/cbmc/run_cbmc.sh`, default `--out /mnt/ai-scratch/selune-cbmc/cbmc-receipt.json`): **`2,536/2,536`** properties + `1/1` negative control refuted (no committed receipt). Combined across both suites: **`14,289/14,289`** properties (`0` failed, `0` unwind failures).
- **Read-Only Invocation:** (`formal cbmc` writes its JSON receipt only to the scratch `--out` path; `make check-cbmc` writes no repository files.)
  ```bash
  make -C libs/crypto_jasmin check-cbmc
  ./bin/selune formal cbmc --out /mnt/ai-scratch/selune-cbmc/cbmc-receipt.json
  ```
- **Defects Caught in `v0.3.1`:** None in `v0.3.1` (after `4c109af` moved software SHA-256 `sha_w[64]` into `sf_sign_workspace_t`, re-running the TCB suite expanded coverage from `2,493` to `2,536` properties confirming `768 B` slot sizing and universal $2^{64}$ handle resolution; in `libs/formal_bridge/`, `SF-EXT-PROBE-cbmc` reports the intended unsigned wrap `(uint64_t)0 - c` in `silverfire_ct_kernels.c` as an overflow under `--unsigned-overflow-check`, so that probe returns `disproved` and carries no proof credit).
- **Seeded Controls Refuted:** Refuted `harness_neg_control.c` (1-bit `SF-01` off-by-one `cand <= order`) with `exit 10` (`0` unwind fails) and the exact 256-bit `secp256k1` group order counterexample.
- **Known Blind Spots / What It Cannot Prove:** Memory-safety CBMC harnesses do not track secret-residency taint flow across thread stacks vs `mlock`ed arena—thread-stack copies (`x`, `K`, `V`, `k_out`) and software SHA-256 `w[64]` passed every CBMC property at the pre-`4c109af` count (`2,493` TCB + `11,753` ARM64 = `14,246`) until caught by review and closed via `4c109af` + `WD-ARENA-001`. POSIX syscalls (`mlock`, `fork`, `poll`) are stubbed in C harnesses, and `harness_mbcrypto_sf01.c` omits `--unsigned-overflow-check` because branchless masks (`0ULL - x`) rely on defined ISO C11 modular wrap.

### 5.2 Clang Sanitizers — ASan, UBSan, LSan & TSan (`make asan`, `make test-asan`, `make test-tsan`)

- **Role:** Runtime memory-safety, undefined-behavior, leak, and thread-data-race instrumentation over Silverfire's C11 guarded secret arena, C11 FFI client library (`libsilverfire.so.1`), and multicore POSIX worker pool.
- **Version & Binary / CLI Path:** Clang `23.1.3` (`/usr/bin/clang`) with `-std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fsanitize=address,undefined` (`ASAN_OPTIONS=detect_leaks=1:abort_on_error=1 UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=1`) and `-fsanitize=thread` (`TSAN_OPTIONS=halt_on_error=1`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** (Empirical dynamic instrumentation — observes executed paths only; never upgrades to `L1`–`L3`).
- **Exact Inputs & Scope Bounds:**
  - [`libs/crypto_ffi/csrc/test_mbcrypto.c`](../../../libs/crypto_ffi/csrc/test_mbcrypto.c) (`22` test functions exercising `mbcrypto.c`: `64 KiB` `RLIMIT_MEMLOCK` order independence, RFC 4231, Wycheproof edges, UAF, panic containment, concurrent handles, cancellation race, slot exhaustion/retirement, scoped views, live `fork()` `SIGSEGV` `MADV_DONTFORK` canary, `R1-H7a` bound vault handles, `B6.6` compiled-in SHA-256 stamp).
  - [`ffi/c/tests/test_silverfire_c.c`](../../../ffi/c/tests/test_silverfire_c.c) + [`ffi/c/tests/test_reap_fault.c`](../../../ffi/c/tests/test_reap_fault.c) (`ffi/c/src/silverfire_client.c`).
  - [`libs/silverfire_mt/csrc/test_sfmt_pool.c`](../../../libs/silverfire_mt/csrc/test_sfmt_pool.c) (`sfmt_pool.c` thread-exit lifetime & fd-leak traps).
- **Exact Outputs / Receipts:**
  - `libs/crypto_ffi/csrc`: **`1,650/1,650` C test assertions passed** (`0` failed; pinned workflow target in [`libs/crypto_ffi/evidence-binding.json`](../../../libs/crypto_ffi/evidence-binding.json)).
  - `ffi/c`: **`7,312` assertions** under ASan/UBSan/LSan (+ `36` reap-fault assertions in `test_reap_fault_asan`) and **`7,349` assertions** under TSan with `8` concurrent threads (no committed receipt; recorded in `docs/warden/WARDEN-LOG.md:921`).
  - `libs/silverfire_mt/csrc`: `ALL_C_ASAN_UBSAN_TRAPS_PASS` (`0` leaked file descriptors; no committed receipt).
- **Read-Only Invocation:** (Note: builds transient test binaries inside `libs/crypto_ffi/csrc/` and `ffi/c/build/`; clean with `make clean` or see [`manual/how-to-guides.md`](../manual/how-to-guides.md#1-build-libsilverfire-and-verify-its-exported-symbol-allowlist).)
  ```bash
  make -C libs/crypto_ffi/csrc asan
  make -C ffi/c test-asan test-tsan
  ```
- **Defects Caught in `v0.3.1`:** None in `v0.3.1` (`0` heap/stack overflows, UAF, UB, leak, or 8-thread race failures across the test suites).
- **Seeded Controls Refuted:** Live `fork()` `MADV_DONTFORK` guard-page `SIGSEGV` canary and `B6.6` compiled-in source SHA-256 staleness check in `test_mbcrypto.c`.
- **Known Blind Spots / What It Cannot Prove:** Checks only dynamically executed control paths and concrete inputs; cannot verify unexercised edge states, constant-time execution, or compiler dead-store elimination under `-O2` (runs at `-O1 -g`, and `libs/crypto_ffi/csrc/Makefile` builds a separate Clang binary from MoonBit's native GCC stub).

### 5.3 Tribble Continuous Multi-Runtime Fuzzer (`tools/tribble/`, `./bin/selune tribble`)

- **Role:** Coverage-guided mutation and structured codec/ABI differential fuzzing framework exercising unmodified C11 cryptographic/IPC libraries (`libFuzzer` + ASan/UBSan + OpenSSL oracles), MoonBit strict canonical binary codecs, and the unmodified pinned production WebAssembly signing module (`crypto_wasm_signer.wasm`).
- **Version & Binary / CLI Path:** [`tools/tribble/run_tribble.sh`](../../../tools/tribble/run_tribble.sh) (invoked via `./bin/selune tribble` / `./bin/selune fuzz`), backed by Clang `23.1.3` `libFuzzer` + `llvm-cov`, MoonBit `1.0.0-rc1`, and Node.js `26.13.1`, running inside `systemd-run --user --scope` (`TRIBBLE_MEM_MAX=6G`, `TRIBBLE_SWAP_MAX=2G`, aborts on host disk-governor `STOP`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** (Empirical probabilistic differential fuzzing — never upgrades to `L1`–`L3`).
- **Exact Inputs & Scope Bounds:** `5/5` Tier-1 targets registered in [`tools/tribble/targets.tsv`](../../../tools/tribble/targets.tsv) + curated seeds in `tools/tribble/seeds/<target>/` (`<= 4 KiB`/file, `<= 32 KiB` Tier-1 MVP) + promoted crashes in `tools/tribble/regressions/`:
  1. `c_mbcrypto_stateful` (`tools/tribble/c/fuzz_mbcrypto_stateful.c`, `libFuzzer`, OpenSSL HMAC parity + handle/scope invariants + zero post-run slots/wiped scratch).
  2. `c_mbcrypto_rfc6979` (`tools/tribble/c/fuzz_mbcrypto_rfc6979.c`, `libFuzzer`, `SF-01` allowlist + OpenSSL RFC 6979 parity + `mbcrypto_rfc6979_select_candidate_ct`).
  3. `c_sfmt_wire` (`tools/tribble/c/fuzz_sfmt_wire_c.c`, `libFuzzer`, pure in-memory SFMT v1 wire framing).
  4. `mbt_crypto_codec` (`tools/tribble/mbt/main.mbt`, MoonBit, canonical bijection `encode(decode(x)) == x` across DER, P1363, SEC1, uvarint, UTF-8, `CanonicalValue`, `Transcript`, `silverfire_mt`).
  5. `wasm_signer_abi` (`tools/tribble/wasm/fuzz_wasm_abi.mjs`, Node Wasm, unmodified pinned `crypto_wasm_signer.wasm`, `[WS_SECRET_BASE..+LEN)` wipe, `verify_oracle.mjs` cross-check).
- **Exact Outputs / Receipts:** Ephemeral scratch artifacts under `${SELUNE_TRIBBLE_WORK:-${TMPDIR:-/tmp}/selune-tribble}` (zero repo build pollution), JSON smoke receipt, `llvm-cov` coverage reports, and `v0.3.1` campaign summary: **`2,797,493` executions, `0` crashes, `5/5` targets PASS, `3/3` fail-closed negative controls PASS** (`NC-1` `SF-01` order regression, `NC-2` lenient DER malleability, `NC-3` omitted Wasm wipe; no committed receipt).
- **Read-Only Invocation:** (Writes build/corpus outputs only under scratch `${SELUNE_TRIBBLE_WORK}` or `--receipt /mnt/ai-scratch/...`.)
  ```bash
  ./bin/selune tribble smoke --receipt /mnt/ai-scratch/tribble-smoke.json
  ./bin/selune tribble neg-controls
  ./bin/selune tribble run c_mbcrypto_rfc6979 --seconds 300 --jobs 4
  ./bin/selune tribble coverage c_mbcrypto_rfc6979
  ```
- **Defects Caught in `v0.3.1`:** None in `v0.3.1` (`0` ASan/UBSan crashes, `0` codec round-trip mismatches, `0` Wasm wipe leaks across `2,797,493` mutated inputs).
- **Seeded Controls Refuted:** `3/3` seeded security regressions (`NC-1` `SF-01` order regression, `NC-2` lenient DER malleability, `NC-3` omitted Wasm wipe) crashed/rejected reproducibly.
- **Known Blind Spots / What It Cannot Prove:** Coverage-guided mutation cannot exhaustively cover $2^{256}$ scalar domains, cannot prove absence of timing side channels, and depends on seed/oracle quality; `c_sfmt_wire` excludes live POSIX `spawn`/`kill`/`open` syscalls.

---

## 6. Empirical Side-Channel & Runtime Verification

### 6.1 Dual-Host `dudect` Welch-t Timing Harness (`examples/oracles/ecdsa/ct/`, `libs/silverfire_ct/`)

- **Role:** Live CPU-pinned Welch's t-test statistical timing harness measuring fixed-vs-random execution time across all `28` shipped CT signing, field, scalar, and `SF-01` RFC 6979 primitives (`31` timed workloads) under both idle and 16-worker saturated load on ARM64 (`muninn`) and x86-64 (`huginn`), covering both the shipped hardware-accelerated path and the forced pure-C11 fallback path via `ct_sfj_dispatch.c`, paired with mandatory leaky positive controls and embedded live `objdump -d`.
- **Version & Binary / CLI Path:** Pure-MoonBit + C11 harness `examples/oracles/ecdsa/ct/_build/native/release/build/hoskinson/ecdsa_ct_harness/ecdsa_ct_harness.exe` (`examples/oracles/ecdsa/ct/{main.mbt,workloads.mbt,ffi.mbt,ct_timer_stub.c,ct_sfj_dispatch.c}`, validated by `libs/crypto_core/ct_evidence.mbt::validate_constant_time_receipt` with `ConstantTimeGatePolicy::default_v030`: `|t| <= 4.5`, harness positive control `|t| >= 10.0`, `N >= 10,000` samples, 95th-percentile cropping).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** (Empirical statistical side-channel measurement on specific host microarchitectures — never upgrades to `L1`, `L2`, or `L3`; `mars1` checker grade: `L1` for `ct-receipt`).
- **Exact Inputs & Scope Bounds:**
  - `28` shipped CT primitives (`31` timed workloads) covering `secp256k1` and `P-256` CT scalar mul, CT inversion, guarded vault RFC 6979 signing (`sf_ecdsa_vault_sign_attempt_rfc6979_ct`), pre-mined natural `P-256` `SF-01` first-candidate rejection fixture (`d = 1`, `digest = 0000...94695db3` where $T_0 \ge n$), and `3` forced software-fallback workloads recorded under receipt workload labels `crypto_ffi.sf_ecdsa_vault_sign_attempt_fallback_ct[{secp256k1,p256,p256_sf01_natural_reject}]`. Each fallback workload calls `examples/oracles/ecdsa/ct/ffi.mbt::ecdsa_vault_sign_attempt_fallback_ct`, which invokes `ct_stub_ecdsa_vault_fallback_begin_k` (`examples/oracles/ecdsa/ct/ct_timer_stub.c:1051`, toggling harness-only `ct_sfj_dispatch.c::ct_harness_set_force_sw_fallback(1)` and verifying `BACKEND_UNAVAILABLE`), pure-MoonBit CT `[k]G`, and `ct_stub_ecdsa_vault_fallback_finish_sign` (`ct_timer_stub.c:1114`).
  - `2` mandatory leaky positive controls: `positive_control.leaky_secret_bit_branch_scalar_loop` and `positive_control.m07_vartime_inv_public_on_secret_k`.
  - Hardware timers: `aarch64:cntvct_el0` (`1 GHz` nominal, `16`-tick / `16 ns` quantization step on `muninn`), x86-64 TSC (`huginn`); `20,000` raw samples yielding about `19,000` cropped samples per workload across the two timing classes (roughly `9,500` cropped samples per class under 95th-percentile cropping).
- **Exact Outputs / Receipts:** **`4/4` dual-host `Admitted` receipts** pinned at canonical CT source digest `sha256:bf99c7a75c1fbe0af1de71995f6356011145eede90d46eeb6ccbfd56a6c5e285`:

  | Receipt (`openspec/changes/selune-ecdsa/receipts/`) | Host / Load | Max Shipped \|t\| (`< 4.5`) | Forced Fallback \|t\| Range | Leaky Controls \|t\| | `objdump` Leaks |
  | :--- | :--- | ---: | ---: | ---: | ---: |
  | [`ecdsa-native-ct-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json) | `muninn` ARM64 idle | `3.194` (`ct_lt_u256`) | `0.151`–`0.676` | `101.064` / `2,094.074` | `0` (`114` syms) |
  | [`ecdsa-native-ct-saturated-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json) | `muninn` ARM64 16w (`29.76M` sigs @ `285.4k/s`) | `4.284` (`sign_s_rfc6979_ct[k1]`) | `0.339`–`0.859` | `103.642` / `2,105.401` | `0` (`114` syms) |
  | [`ecdsa-native-ct-huginn-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json) | `huginn` x86-64 idle | `3.607` (`ct_lt_u256`) | `0.373`–`0.787` | `134.067` / `1,515.664` | `0` (`114` syms) |
  | [`ecdsa-native-ct-huginn-saturated-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json) | `huginn` x86-64 16w (`17.20M` sigs @ `339.0k/s`) | `3.430` (`ct_lt_u256`) | `0.380`–`2.042` | `89.414` / `1,141.910` | `0` (`114` syms) |

- **Read-Only Invocation:** (Writes JSON only to the `--out` scratch path; for regenerating committed dual-host receipts under `openspec/changes/selune-ecdsa/receipts/`, see [`manual/how-to-guides.md`](../manual/how-to-guides.md#3-reproduce-and-verify-dual-host-idle-and-16-worker-saturated-dudect-receipts).)
  ```bash
  (cd examples/oracles/ecdsa/ct && moon build --release --target native --deny-warn)
  examples/oracles/ecdsa/ct/_build/native/release/build/hoskinson/ecdsa_ct_harness/ecdsa_ct_harness.exe \
    --samples 20000 --warmup 1000 --pin-cpu 2 \
    --out /mnt/ai-scratch/ecdsa-native-ct-check.json
  ```
- **Defects Caught in `v0.3.1`:**
  - Caught Clang/LLVM lowering branchless `neg_mask` select into conditional `jne` instructions on x86-64 when source-level and C AST checks passed.
  - Exposed the rare-event blind spot of uniform random `dudect` sampling on $2^{-32}$ `P-256` RFC 6979 first-candidate rejections (addressed by `p256_sf01_natural_reject`; see [`CLOSING-THE-IMPLEMENTATION-GAP.md`](../../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md)).
- **Seeded Controls Refuted:** Leaky positive controls exceeded threshold across both hosts and saturation loads at `|t| = 89.4`–`2,105.4`.
- **Known Blind Spots / What It Cannot Prove:** Failing to reject the null hypothesis (`|t| < 4.5`) never proves constant-time execution for all $2^{256}$ inputs. Single-host microarchitectural scope only (`muninn` / `huginn`); invalidates on any compiler, flag, source, or CPU change; covers the `28` timed harness primitives and not end-to-end disk WAL commits; `PSTATE.DIT` is `0` in MoonBit's C backend outside `sfj_arm_dit_enter/leave` (`A4`); non-native targets (`wasm`, `wasm-gc`, `js`) are explicitly `unsupported`.
- **RC3 Qualification Boundary (`28fdeb4c`):** Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

### 6.2 9-Engine Differential Benchmark, Wycheproof v1 Strict Parity, CAG-31, Matt Corallo Interop & Multicore Scaling (`run_bench.sh`, `cag31_runner.mjs`, `sfmt_bench`)

- **Role:** Cross-implementation correctness, RFC 6979 determinism, strict Wycheproof v1 parity, single-core latency benchmarking, and multicore scaling verification comparing Silverfire (`native`, `wasm-gc`, `wasm`, `js`) against four independent external C libraries (`libsecp256k1 v0.8.0`, OpenSSL `3.6.5`, `libgcrypt 1.12.4`, `Nettle 4.0` + `GMP 6.3.0`) plus Node.js `26.13.1` `node:crypto` (which uses bundled OpenSSL `3.5.9`).
- **Version & Binary / CLI Path:** [`examples/oracles/ecdsa/bench/run_bench.sh`](../../../examples/oracles/ecdsa/bench/run_bench.sh) (`gen_wycheproof_fixtures.mjs`, `c_bench.c`, `mbt/bench_core.mbt`, `run_bench.mjs`), [`examples/oracles/ecdsa/cag31_interop/cag31_runner.mjs`](../../../examples/oracles/ecdsa/cag31_interop/cag31_runner.mjs) (`cag31_c_oracle.c`), and [`libs/silverfire_mt/cmd/sfmt_bench/main.mbt`](../../../libs/silverfire_mt/cmd/sfmt_bench/main.mbt) (`sfmt_bench.exe`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** (Empirical differential testing and performance measurement — never upgrades to `L1`–`L3`).
- **Exact Inputs & Scope Bounds:**
  - **Supported timed benchmark operations by engine (`ecdsa-benchmarks{,-huginn}.json`):**
    - `silverfire_native` (11 ops — the only Silverfire core-bench target that performs signing): `sha256_32b`, `sha256_1kib`, `hmac_sha256_32b`, `secp256k1_verify`, `p256_verify`, `secp256k1_sign_ct`, `p256_sign_ct`, `secp256k1_sign_ct_custody_durable`, `p256_sign_ct_custody_durable`, `rfc6979_a25_p256_verify`, `bip340_verify`.
    - `silverfire_wasm_gc`, `silverfire_wasm`, `silverfire_js` (6 ops each, hash and verify only): `sha256_32b`, `sha256_1kib`, `hmac_sha256_32b`, `secp256k1_verify`, `p256_verify`, `rfc6979_a25_p256_verify`.
    - `libsecp256k1 v0.8.0` (2 ops): `secp256k1_verify`, `secp256k1_sign_ct`.
    - OpenSSL `3.6.5`, `libgcrypt 1.12.4`, and Node.js `node:crypto` (OpenSSL `3.5.9`) (8 ops each): hashes, `secp256k1_{verify,sign_ct}`, `p256_{verify,sign_ct}`, `rfc6979_a25_p256_verify`.
    - `Nettle 4.0` (6 ops, `P-256` only; `secp256k1` unsupported upstream): hashes, `p256_{verify,sign_ct}`, `rfc6979_a25_p256_verify`.
  - **One-vector Matt Corallo interop exercise (separate from timed benchmarks):** Single 51-byte message (`"Matt Corallo likes ponies a little too much..... :)"`), cross-verified across **7 `secp256k1` signature rows** (`silverfire_native_rfc6979_raw`, `silverfire_native_low_s`, `libsecp256k1_rfc6979_low_s`, `openssl_rfc6979`, `libgcrypt_rfc6979`, `node_crypto_ecdsa`, plus `tamper_1bit_control`) and **6 `P-256` signature rows** (`silverfire_native_rfc6979`, `openssl_rfc6979`, `libgcrypt_rfc6979`, `nettle_p256`, `node_crypto_ecdsa`, plus `tamper_1bit_control`) against all supporting verifiers (`nettle` marked `unsupported_curve_upstream` on `secp256k1`; `libsecp256k1` marked `unsupported_curve_upstream` on `P-256`).
  - **Wycheproof v1 & four-target oracle corpus:** `5` pinned Wycheproof v1 JSON corpora under `examples/oracles/ecdsa/wycheproof/` (`464` strict `secp256k1` Bitcoin vectors + `484` `P-256` vectors in the headline suites; `1,938/1,938` vectors in the separately pinned four-target oracle corpus `examples/oracles/ecdsa/frozen-corpus.json`).
  - **CAG-31 bidirectional corpus:** `4` external oracles (`OpenSSL 3.6.5`, `libgcrypt 1.12.4`, `Nettle 4.0` + `GMP 6.3.0`, Node.js `node:crypto` backed by OpenSSL `3.5.9`) × `2` directions × `2` curves × `1,000` random cases = `16,000` cross-verifications + `16,000` bit-flip tamper checks.
  - **Jasmin C11 differential suites (`libs/crypto_jasmin/csrc/test_*`):** `50,000` random vectors/op vs OpenSSL BIGNUM & `libsecp256k1 v0.8.0`, `10,000+` `P-256` point vectors + `531` `[k]G` edges + `r + n < p` (`delta = 3`) + `6`-item negated-relation `BIP-340` batch tests.
- **Exact Outputs / Receipts (Final RC `c4ebcfd`; canonical paired tables in [`pipelines/12-performance-pipeline.md`](../pipelines/12-performance-pipeline.md)):**
  - [`openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json) (`sha256:c1b61acf...`) & [`ecdsa-benchmarks.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json) (`sha256:6d5dc6ce...`):
    - Cross-engine self-check checksum: `1305428567` (bit-identical across `9/9` engines on both hosts).
    - Strict Wycheproof parity: `secp256k1` `464/464` (matching `libsecp256k1 v0.8.0`; OpenSSL `3.6.5` `462/464`), `P-256` `484/484`; `1,938/1,938` overall exact on the four-target corpus.
    - Wycheproof timing (x86-64 / ARM64): `secp256k1` valid **2.69** / **2.90 ms** vs `libsecp256k1 v0.8.0` `2.87` / `2.92 ms`; full `4.66` / `5.08 ms` vs `libsecp256k1 v0.8.0` **3.18** / **3.22 ms**. `P-256` valid **5.30** / **5.83 ms** vs OpenSSL `3.6.5` `6.61` / `6.63 ms`; full `9.47` / `10.99 ms` vs OpenSSL `3.6.5` **7.64** / **7.69 ms**.
    - Single-core medians, Silverfire / reference (x86-64; ARM64; lower median bolded in every pair): `secp256k1` verify **16.13** / `17.65 µs` (`1.09×`); **18.09** / `18.60 µs` (`1.03×`) vs `libsecp256k1 v0.8.0`. `P-256` verify **29.09** / `37.98 µs` (`1.31×`); **33.84** / `38.10 µs` (`1.13×`) vs OpenSSL `3.6.5`. Guarded `secp256k1` sign `12.99` / **12.40 µs** (`0.95×`); `19.24` / **14.19 µs** (`0.74×`) vs `libsecp256k1 v0.8.0`. Guarded `P-256` sign `15.73` / **14.81 µs** (`0.94×`); `21.54` / **14.72 µs** (`0.68×`) vs OpenSSL `3.6.5`. Durable custody (`wal.v3` + immediate rollback anchor + `CRYPTO-Q4` self-verify): `71.99` / `89.40 µs` (x86-64 `secp256k1` / `P-256`) and `103.81` / `121.30 µs` (ARM64).
  - [`openspec/changes/selune-ecdsa/receipts/cag31-multi-oracle-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/cag31-multi-oracle-receipt.json) (`16,000/16,000` cross-verifications, `16,000/16,000` tamper kills, `0` mismatches).
  - [`openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json`](../../../openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json) (`d97fb2e2...`, x86-64 `W=24`): exact `3U` `secp256k1` CIP-49 `516,649/s` (`4,096`), exact `5U` `P-256` DER `286,854/s` (`4,096`), exact `7U` `BIP-340` `553,812/s` grouped (`8,192`) / `401,332/s` distinct (`4,096`), opt-in probabilistic 128-bit `8U` `BIP-340` `1,671,495/s` grouped (`8,192`) / `721,126/s` distinct (`4,096`), Conway 4,000-tx block `8,828 tx/s`.
  - [`openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json`](../../../openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json) (`645a140c...`, ARM64 `W=16`): exact `3U` `secp256k1` CIP-49 `518,153/s` (`4,096`), exact `5U` `P-256` DER `268,942/s` (`4,096`), exact `7U` `BIP-340` `485,020/s` grouped (`8,192`) / `327,182/s` distinct (`4,096`), opt-in probabilistic 128-bit `8U` `BIP-340` `1,239,709/s` grouped (`8,192`) / `645,445/s` distinct (`4,096`), Conway 4,000-tx block `3,715 tx/s`; bit-identical cross-arch `table_digest` `aa6136bd...`.
- **Read-Only Invocation:** (The commands below do not overwrite committed receipts; `sfmt_bench.exe` prints scaling JSON to stdout, and `cag31_runner.mjs` writes only to the explicit `--out` scratch path.)
  ```bash
  make -C libs/crypto_jasmin field-check point-check
  node examples/oracles/ecdsa/cag31_interop/cag31_runner.mjs --out /mnt/ai-scratch/cag31-check.json
  (cd libs/silverfire_mt && moon build --release --target native --deny-warn cmd/sfmt_bench cmd/selune_mcw && \
    ./_build/native/release/build/hoskinson/silverfire_mt/cmd/sfmt_bench/sfmt_bench.exe \
      --worker-bin "$PWD/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe" \
      --runs 10 --max-w 16)
  ```
  *Repo-writing benchmark workflow:* `./examples/oracles/ecdsa/bench/run_bench.sh` invokes `gen_wycheproof_fixtures.mjs` (rewriting `examples/oracles/ecdsa/bench/{mbt/wycheproof_corpus.mbt,wycheproof_corpus.h}`) and defaults `BENCH_RECEIPT_PATH` to `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json`; see [`manual/how-to-guides.md`](../manual/how-to-guides.md#2-reproduce-all-9-engine-benchmarks-and-cross-verification) and [`manual/how-to-guides.md`](../manual/how-to-guides.md#3-run-the-scaling-benchmark-and-audit-selune_mcw-for-zero-secret-symbols).
- **Defects Caught in `v0.3.1`:**
  - Exposed the native boxed-struct allocation storm (`~1.36M mi_malloc` calls/verify; `SIM: native-boxed-struct-alloc-storm`; rationale in [`manual/explanation.md`](../manual/explanation.md)).
  - Documented OpenSSL `3.6.5` accepting `2` non-strict `secp256k1` Wycheproof vectors (`462/464`) while Silverfire matched `libsecp256k1 v0.8.0` (`464/464`).
- **Seeded Controls Refuted:** `16,000/16,000` 1-bit tamper rejections in `cag31-multi-oracle-receipt.json` and `tamper_1bit_control` rejection across all supporting engines in `ecdsa-benchmarks{,-huginn}.json`.
- **Known Blind Spots / What It Cannot Prove:** Finite vector corpora cannot prove algebraic correctness over all $2^{256}$ inputs or guarantee constant-time security; latency medians depend on host frequency/thermals and never substitute for `dudect` or formal verification.

### 6.3 Playwright E2E, BrowserStack 6/6 Desktop & Real-Phone Matrix & Local Check F Oracle (`bindings/wasm-signer/`)

- **Role:** End-to-end browser security-posture, custody-protocol, desktop/real-phone cross-browser matrix, and independent cryptographic signature verification suite for Silverfire's `231,718 B` zero-GC linear-memory Wasm signer (`@selune/wasm-signer`). Browser `P-256` signs through WebCrypto with Wasm framing; the kernel timings cover the Wasm `secp256k1` paths.
- **Version & Binary / CLI Path:**
  - Local Playwright Chromium `159.0.8154.6` suite: [`bindings/wasm-signer/test/playwright_e2e.mjs`](../../../bindings/wasm-signer/test/playwright_e2e.mjs) (`npm run test:e2e`, `6/6` E2E scenarios).
  - Node conformance & scoped timing: [`bindings/wasm-signer/test/conformance.mjs`](../../../bindings/wasm-signer/test/conformance.mjs) (`16/16` PASS) & [`bindings/wasm-signer/test/scoped_timing.mjs`](../../../bindings/wasm-signer/test/scoped_timing.mjs) (`|t| = 1.0167` vs leaky `15.4933`, `promotesToConstantTimeProof = false`, open empirical row `WasmSign051ScopedBrowserTiming`).
  - BrowserStack 6-target desktop/real-phone matrix + independent **Check F** local cryptographic oracle [`bindings/wasm-signer/test/verify_oracle.mjs`](../../../bindings/wasm-signer/test/verify_oracle.mjs) (Node `node:crypto` OpenSSL ECDSA + pure BigInt `BIP-340` Schnorr verifying `90/90` BrowserStack signatures outside the Wasm module).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** (Empirical browser and real-phone integration testing — permanently bounded by `NonUpgradableEvidence` `WasmSign030`, `WasmSign047`, `WasmSign048`, `WasmSign049`; `WasmSign051ScopedBrowserTiming` is tracked separately as open empirical follow-up).
- **Exact Inputs & Scope Bounds:** Pinned `crypto_wasm_signer.wasm` (`231,718 B`, `64` pages, `sha256:f487f9590a2e9937022cd06f5ead7331c9a6128c829462abcf6236633d3bc1c4`), immutable hashed worker bundle (`sha256:9555b74d3dbec5e3a5635f4d022e34280769c4cf70e12d47c00deb003dd3a093`), cross-origin test HTTP/HTTPS servers enforcing COOP/COEP/CSP (`connect-src 'none'`, `frame-ancestors`), OPFS dual-slot A/B WAL, WebAuthn PRF & passphrase negative controls, and `3` live Chromium fault mutants (omitted wipe, worker death, second-request worker reuse).
- **Exact Outputs / Receipts (Final RC `c4ebcfd`):**
  - [`bindings/wasm-signer/dist/playwright_e2e_receipt.json`](../../../bindings/wasm-signer/dist/playwright_e2e_receipt.json) (`sha256:268fc610...`, `6/6 PASS` on Linux Chromium `159.0.8154.6`).
  - [`openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json`](../../../openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json): **`6/6` targets PASS** (`4` desktop browsers, `2` real phones — macOS Safari 27.0: `0.20–0.26 ms` kernel; real iPhone 16 Pro Max iOS 27 Safari: `0.28–0.44 ms`; real Samsung Galaxy S24 Android Chrome: `0.39–0.52 ms`; Windows 11 Chrome 158: `0.48–0.56 ms`; Windows 11 Edge 158: `0.47–0.57 ms`; macOS Firefox 161: `0.58–0.82 ms`), `6/6` `StrictTopLevelSigner` COI `Y/Y`, `6/6` `4 MiB` wipe `OR == 0` (tail `0x40`), `1`-fetch immutable worker caching, and **local Check F oracle `90/90` PASS**.
  - [`bindings/wasm-signer/dist/scoped_timing_receipt.json`](../../../bindings/wasm-signer/dist/scoped_timing_receipt.json) (`|t| = 1.0167`, leaky control `|t| = 15.4933`, `promotesToConstantTimeProof = false`) & [`bindings/wasm-signer/dist/wasm_manifest.json`](../../../bindings/wasm-signer/dist/wasm_manifest.json) (`0` `inspect_wasm_artifact` violations).
- **Read-Only Invocation:**
  ```bash
  npm --prefix bindings/wasm-signer run check-wasm
  npm --prefix bindings/wasm-signer run test:conformance
  ```
  *Repo-writing E2E and timing commands:* `npm --prefix bindings/wasm-signer run test:e2e` overwrites `bindings/wasm-signer/dist/playwright_e2e_receipt.json` and `run test:timing` overwrites `bindings/wasm-signer/dist/scoped_timing_receipt.json` (see [`manual/how-to-guides.md`](../manual/how-to-guides.md#4-validate-local-suites-and-deployed-http-headers-before-shipping)).
- **Defects Caught in `v0.3.1`:** Surfaced WebKit Safari absence of `window.originAgentCluster` and JSC BigInt boxing cost on the `4 MiB` `BigUint64Array` wipe scan (`6.46–8.60 ms` vs `0.18–2.39 ms` on V8/Gecko), confirming CA-trusted HTTPS requirements for `isSecureContext`.
- **Seeded Controls Refuted:** Live Chromium fault mutants failed closed (`ERR_OMITTED_WIPE_DETECTED`, `ERR_WORKER_DIED` + `Reserved` WAL fence, `ERR_SINGLE_ATTEMPT_VIOLATION`, `ERR_REPLAY_DETECTED`, `ERR_WAL_DIVERGENT`, `ERR_WAL_CORRUPT`, `ERR_UNAUTHORIZED_PREHASH`) in `playwright_e2e_receipt.json`; leaky Hamming-weight control detected at `|t| = 15.4933` in `scoped_timing_receipt.json`.
- **Known Blind Spots / What It Cannot Prove:** Cannot verify host OS, browser binary, WebCrypto internals, authenticator hardware, or entropy quality (`WasmSign030`); cannot prove OS process isolation or exclude JIT/speculative side channels (`WasmSign047`, plus open empirical timing follow-up `WasmSign051ScopedBrowserTiming`); cannot prove erasure of browser engine copies, JIT register spills, or OS swap beyond observed 4 MiB linear memory (`WasmSign048`); cannot detect whole-origin-store snapshot rollback (`WasmSign049`).

---

## 7. Continuous Governance, Site & Knowledge Tools

### 7.1 Selûne Warden & 36-Gate Cryptographic Hard-Gate Checklist (`libs/warden/`, `./bin/selune warden`, `docs/crypto-assurance/`)

- **Role:** Pure-MoonBit persistent read-only process watcher and blocking pre-commit/pre-freeze release gate enforcing repository hygiene, negative-invariant formalism rules, `36/36` Cryptographic Hard-Gate Checklist (`CAG-01`..`CAG-36`) integrity across domains `D1`–`D8`, `4/4` `default_mirror_registry()` proof-mirror parity, `606/606` MARS pin freshness, 6-surface ABI parity, and host safety.
- **Version & Binary / CLI Path:** Pure MoonBit CLI `libs/warden/_build/native/release/build/cmd/selune_warden/selune_warden.exe` ([`libs/warden/checks.mbt`](../../../libs/warden/checks.mbt), `cmd/selune_warden/main.mbt`), invoked via `./bin/selune warden <init|tick|gate|status|brief>` and `./bin/selune hygiene [--docs|--full|--strict]`. Paired with [`docs/crypto-assurance/crypto-hard-gate-checklist.json`](../../crypto-assurance/crypto-hard-gate-checklist.json) (`v1.1.0`: `36` gates — `33` HardBlock + `3` Required, `31` disk-verified receipts).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** (Continuous Static Governance & Negative-Invariant Gate — blocks regressions and verifies evidence presence/freshness; does not generate mathematical proofs).
- **Exact Inputs & Scope Bounds:** Full repository working tree, `14` `.mars` ledgers, `libs/crypto_ffi/pkg.generated.mbti`, `libs/crypto_field/{secp256k1,p256,params}.mbt`, `libs/crypto_ffi/csrc/mbcrypto.c`, `libs/crypto_field/secret_rfc6979.mbt`, `libs/crypto_wasm_signer/hedged_nonce.mbt`, `libs/crypto_custody/custody_fs_stub.c`, `libs/crypto_jasmin/Makefile`, `4` mirror pairs in `default_mirror_registry()` (`libs/warden/checks.mbt:4695-4702`), `crypto-hard-gate-checklist.json`, `31` cited receipts, host `/run/user/1000/disk-governor/STOP`, `/tmp`, `/mnt/ai-scratch`, and `git worktree list`.
- **Enforced Check Catalog:**
  - `WD-API-001` (HIGH): Rejects any public `ScopedSecretBuffer`/`VaultHandle` function returning `Bytes` in `libs/crypto_ffi/pkg.generated.mbti`, scalar `#derive(...Debug...)` in `libs/crypto_field/{secp256k1,p256}.mbt`, and mutable `pub(all) struct AdditionChain` in `params.mbt`.
  - `WD-ERR-001` (HIGH): Rejects `let _ = ffi_secret_wipe`, `let _ = *.load_into(`, ignored `ftruncate` returns in `custody_fs_stub.c`, and unchecked `for` loops in `libs/crypto_jasmin/Makefile` `check-*` targets.
  - `WD-ARENA-001` (HIGH): Enforces `MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES >= 768U` and absence of thread-stack secret arrays (`x[32]`, `K[32]`, `V[32]`, `k_out[32]`, `w[64]`) inside guarded workspace functions in `mbcrypto.c`.
  - `WD-DRIFT-001` (HIGH): Enforces `4/4` normalized parity across `default_mirror_registry()` (`libs/crypto_field/mont.mbt` ↔ `proofs/crypto/mont_fe9_kernels.mbt`, `libs/crypto_field/fe9.mbt` ↔ `proofs/crypto/mont_fe9_kernels.mbt`, `libs/cardano_ledger/bbody_exec.mbt` ↔ `proofs/cardano/conway_kernels.mbt`, `libs/crypto_execution/coordinator.mbt` ↔ `proofs/crypto/crypto_kernels.mbt`).
  - `WD-PY-001` (HIGH): Zero non-ignored `.py` files anywhere in the repository.
  - `WD-CAG-001..006` (HIGH): Checklist JSON structural integrity (`36/36`, `WD-CAG-001..003`), ban on public raw `FixedArray` / unchecked `unsafe_get` crypto APIs (`WD-CAG-004`), receipt presence (`31/31`, `WD-CAG-005`), and `SF-01` branchless fixed-window RFC 6979 + curve-order allowlist enforcement across C11, MoonBit, and WASM (`WD-CAG-006`).
  - `WD-MARS-001..003` (`606/606` 64-hex pins across `14` ledgers, witness/drop non-vacuity), `WD-ATTR-001/002` (zero authorship trailers or disallowed brand strings), `WD-MBTI-001` (`.mbti` freshness), `WD-RCPT-001` (OpenSpec JSON receipt validity), `WD-ABI-001` (6-surface `SF_ABI_VERSION`/`SFMT_MAGIC` parity), `WD-GIT-001` (stale local branches), `WD-HOST-{STOP,SCRATCH,TMP,WT}`, `WD-COLLECT-001..003`.
- **Exact Outputs / Receipts:** Structured JSON tick reports and append-only audit trail in [`docs/warden/WARDEN-LOG.md`](../../warden/WARDEN-LOG.md#L3901):
  - **Tick 229 (`2026-12-02T13:53:37Z`, `HEAD=f7922a5`):** `gate_pass = true`, `0` CRITICAL, `0` HIGH, `0` project findings, `1` non-project MEDIUM host finding (`WD-HOST-TMP`: `/tmp used=1144 MiB` vs `1024 MiB` limit), `36/36` CAG IDs, `31/31` checklist receipts, `606/606` MARS pins across `14` ledgers, and **`3/3` mirror parity** (pre-`5b90d01` 3-pair registry).
  - **Current mirror registry (`libs/warden/checks.mbt:4695`, expanded in `5b90d01`):** **`4/4` mirror pairs** (adding `coordinator.mbt` ↔ `crypto_kernels.mbt`).
- **Read-Only Invocation:** (Note: `./bin/selune warden init` initializes state; the commands below are read-only.)
  ```bash
  ./bin/selune warden tick --json
  ./bin/selune warden gate
  ./bin/selune warden gate --scope crypto
  ./bin/selune hygiene --full
  ```
- **Defects Caught in `v0.3.1`:**
  - Pre-audit `CAG-01..36` caught `3` P0 defects ahead of external review: `35` `pub fn fe9_*` functions accepting raw `FixedArray[UInt64]` with unchecked `.unsafe_get`/`.unsafe_set` (`CAG-02` -> closed via opaque `Fe9`), `inv_mod_odd_u256_public(0)` infinite loop, and `sign.mbt` epoch/journal fail-open (`SIM: pre-audit-cag-gate-p0-catch`).
  - Across `229` live ticks caught `5` non-ignored `.py` files, `55` `WD-ATTR-002` files, `2` stale `libs/mcp/cmd` `.mbti` interfaces, `4×` receipt producer-consumer fanout drift (`SIM-9`), stale `proofs-crypto` receipts (Tick 24), persistent `/tmp > 1 GiB` host usage (`WD-HOST-TMP`), and `12` transient stale MARS pins (Tick 228).
- **Seeded Controls Refuted:** `warden gate --scope crypto` (which evaluates MARS `code_pin` freshness, `CAG` rules, and mirrors) killed `10-M06` (RFC 6979 DRBG retry reuse), `10-M10` (lenient DER leading `0x00`, also caught semantically by `unit-codec`), and `07-M1` (`ct_select_u64` branch injection) in [`openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json).
- **Known Blind Spots / What It Cannot Prove:** Static syntactic/regex/hash observer — cannot prove semantic equivalence, catch novel anti-patterns outside coded checks, or observe runtime execution; defers ticks (`CT_BUSY=1`) while live `dudect` runs to prevent timing interference.

### 7.2 Pure-MoonBit Site & SVG Geometry Verifier (`site/verify_mbt/`, `./bin/selune verify-site`)

- **Role:** Automated pure-MoonBit JavaScript Playwright verifier enforcing static site health, strict Content-Security-Policy (CSP) hygiene, and rendered SVG visual-geometry gates `G1`–`G6` across documentation pages and Silverfire category-diagram cards (`site/silverfire-cat/`), backed by formally proved gate predicates in `site/verify_mbt/proofs/`.
- **Version & Binary / CLI Path:** Pure MoonBit JS target (`site/verify_mbt/verifier.mbt`, `site/verify_mbt/cmd/`), invoked via `./bin/selune verify-site` (`moon run --target js cmd`, Node `26.13.1`, Playwright Chromium; companion WebGL2 verifier `./bin/selune verify-mars-site` on `mars-site/verify_mbt/`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L0`** for browser DOM/layout probing; **`L2`** (`moon prove`) strictly for the pure decision predicates `svg_visual_gate` and `svg_effective_font_ok` in `site/verify_mbt/proofs/` (no committed receipt).
- **Exact Inputs & Scope Bounds:** Built HTML/CSS/JS/SVG assets under `site/`, `site/silverfire/`, and `site/silverfire-cat/` rendered at desktop (`>= 960px`) and mobile (`420px`) viewports.
- **Enforced Visual & CSP Gates (`G1`–`G6`):**
  - `G1`: Finite positive `viewBox` / screen CTM, uniform aspect ratio `|m.a - m.d| < max_aspect_delta`, reflow SVG scale `>= 0.99`.
  - `G2`: Effective SVG `<text>` size `>= 11.5px`.
  - `G3`: Zero `<text>` elements clipped outside SVG/container bounds (`> 2px`).
  - `G4`: Zero overlapping `<text>` pairs (`> 1.0px` on both axes).
  - `G5`: Unique document-wide DOM `id`s, zero broken `url(#x)` / `href` / marker / `aria-labelledby` / `aria-describedby` references, and `role="img"` + non-empty `<title>` on reflow SVGs.
  - `G6`: Zero CSP `securitypolicyviolation` events.
- **Exact Outputs / Receipts:** Structured per-page `SvgVisualGateResult` failure/warning diagnostics and zero-exit CI gate status.
- **Read-Only Invocation:**
  ```bash
  ./bin/selune verify-site
  ./bin/selune verify-mars-site
  ```
- **Defects Caught in `v0.3.1`:** Caught `5` broken relative links in `site/selunecraft-launcher.html`, clipped/shrunk SVG diagram labels on mobile viewports, duplicate SVG DOM IDs, and CSP violations across `site/` and `mars-site/`.
- **Seeded Controls Refuted:** None in `v0.3.1`.
- **Known Blind Spots / What It Cannot Prove:** Bounding-box geometry gates (`G1`–`G6`) miss semantic/visual defects where non-text graphic strokes collide with wires or labels (`SIM: svg-geometry-misses-visual-overlap`), requiring companion 2× Chromium rendered-SVG inspection.

### 7.3 Full-Codebase Knowledge Graph (`graphify 0.9.121`, `graphify-out/`)

- **Role:** Persistent zero-API-cost AST and structural knowledge graph indexing the repository's files, symbols, architectural communities, and god nodes for cross-layer impact queries and architectural audits.
- **Version & Binary / CLI Path:** `graphify 0.9.121` (`$HOME/.local/bin/graphify`, pinned in `toolchain.lock`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** `L0` / Structural Navigation Index (`0` verification or proof credit).
- **Exact Inputs & Scope Bounds:** `618` repository source, spec, and documentation files (`~1,511,962` words; current snapshot indexed at commit `5b90d017`; does not cover `c4ebcfd` or `14a7922` until regenerated).
- **Exact Outputs / Receipts:** [`graphify-out/GRAPH_REPORT.md`](../../../graphify-out/GRAPH_REPORT.md) (tracked), and `graphify-out/graph.json` and `graphify-out/graph.html` (generated locally by `graphify update .`; not tracked, see `.gitignore`): **`14,010` nodes · `21,738` edges · `679` communities** (`96%` `EXTRACTED`, `4%` `INFERRED` = `857` edges, `0%` `AMBIGUOUS`, `0` dangling/missing/self-loop edges at `5b90d017`).
- **Read-Only Invocation:**
  ```bash
  graphify query --budget 1500 "Silverfire constant-time arena and warden gates"
  ```
  *Repo-writing graph refresh:* `graphify update .` rewrites `graphify-out/{graph.json,GRAPH_REPORT.md,graph.html}` in place.
- **Defects Caught in `v0.3.1`:** None in `v0.3.1` (navigation index only; indexed at `5b90d017` and does not cover `c4ebcfd`; surfaces freshness drift whenever `git rev-parse HEAD` advances past the recorded build commit).
- **Seeded Controls Refuted:** None in `v0.3.1`.
- **Known Blind Spots / What It Cannot Prove:** Heuristic/AST structural extraction is not a sound compiler caller finder (use `moon ide find-references` / LSP for exact references); goes stale immediately after code edits until `graphify update .` is re-run; proves nothing about functional correctness or security.

### 7.4 Unified Typed JSON Ontologies (`selune-ontology.json`, `jasmin-ontology.json`, `audit-ontology.json`)

- **Role:** Three cross-anchored, schema-typed JSON knowledge graphs providing machine-readable inventories of Selûne's architectural planes, Jasmin `2026.09.0` compiler passes and backend gaps, and bounded-audit governance rules + `CAG-01..36` domain mappings.
- **Version & Binary / CLI Path:** Checked-in JSON artifacts queried via `jq`:
  1. [`docs/architecture/selune-ontology.json`](../../architecture/selune-ontology.json): `ontology_version = 7`, `source_id = selune://v0.3.1/platform-ontology`, `source_rev = v031-unified-ontology-v7-5b90d0172312`, `16` classes, **`207` nodes · `620` edges** across `10` architectural planes (`207/207` disk-verified `file_path` anchors; supersedes `v5` `selune-v030-kg-ontology.json`).
  2. [`docs/jasmin-crypto/jasmin-ontology.json`](../../jasmin-crypto/jasmin-ontology.json): `ontology_version = 1`, `source_id = selune://jasmin-crypto/ontology`, `12` classes, `24` relations, **`109` nodes · `421` edges** (cross-anchors `tool:jasminc`, `tool:jasmin-ct`, `tool:cbmc-bitwuzla`, `isa:x86_64-adx-bmi2`, `isa:armv8a-dit`, `lat:L2`, `tb:A4`).
  3. [`docs/audit-governance/audit-ontology.json`](../../audit-governance/audit-ontology.json): `ontology_version = 1`, `source_id = selune://audit-governance/ontology`, `15` classes, `22` relations, **`142` nodes · `406` edges** (cross-anchors `tier:T0..T3`, `domain:D1..D8`, `CAG-01..36`, `inv:lyapunov-strict-descent`).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** `L0` / Machine-Readable Architectural Index (`0` proof credit).
- **Exact Inputs & Scope Bounds:** Verified architecture specs, `JASMIN-MANIFEST.json`, `crypto-hard-gate-checklist.json`, `BOUNDED-AUDIT-PROTOCOL.md`, and live repo file paths.
- **Exact Outputs / Receipts:** Validated JSON ontologies with typed class/relation contracts and disk-verified `file_path` properties (`207/207` verified in `v7`).
- **Read-Only Invocation:**
  ```bash
  jq '{v: .ontology_version, nodes: (.nodes|length), edges: (.edges|length)}' \
    docs/architecture/selune-ontology.json \
    docs/jasmin-crypto/jasmin-ontology.json \
    docs/audit-governance/audit-ontology.json
  jq -r '.nodes[].props.file_path // empty' docs/architecture/selune-ontology.json | xargs -I{} test -e {}
  ```
- **Defects Caught in `v0.3.1`:** Eliminated stale `v0.3.0` plane and package pointers during the `v5 -> v7` upgrade (verifying `207/207` `file_path` anchors against live disk) and codified stock Jasmin `2026.09.0` `armv8a` backend limitations (`UMULH`/`SBCS`/selective `SLH`/`jasmin-checksafety`).
- **Seeded Controls Refuted:** None in `v0.3.1`.
- **Known Blind Spots / What It Cannot Prove:** Hand-curated snapshots can lag live `HEAD` commits (`selune-ontology.json` was built at `5b90d017`; its embedded latency labels predate Final RC `c4ebcfd` and are not authoritative for release metrics); schema validation checks JSON structure and file existence, not live semantic truth of embedded metric strings.

### 7.5 Compiled Knowledge Base (`llm-wiki/`) & Self-Improvement Memory (`SIM.md`, `./bin/selune wiki`)

- **Role:** Deterministic pure-MoonBit compiled Markdown knowledge base (`llm-wiki/wiki/`) and append-only root-cause Self-Improvement Memory (`llm-wiki/SIM.md`, `llm-wiki/sim/*.md`) enforcing pre-deploy falsifiable predictions, 24-hour observation windows, hashed evidence citations, zero-orphan wikilink hygiene, and live metric collectors.
- **Version & Binary / CLI Path:** Pure MoonBit CLI [`llm-wiki/tools/wiki-tool`](../../../llm-wiki/tools/wiki-tool) (source `llm-wiki/tools/mbt/`), invoked via `./bin/selune wiki <lint|index|query|log|sim|status>` (zero Python; fails open if `llm-wiki/` is absent in downstream forks).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** `L0` / Institutional Memory & Structural Lint (primary repository files and receipts always take precedence over wiki summaries).
- **Exact Inputs & Scope Bounds:** `llm-wiki/wiki/{overview.md,index.md,log.md}`, `26` ingested primary-source pages, concept/entity/synthesis pages, and `25` root-cause SIM records under `llm-wiki/sim/` (`21` open, `1` regressed, `3` fixed).
- **Exact Outputs / Receipts:** Structural lint JSON/text verdicts, read-only `sim collect` reports, and (only when explicitly requested via `--write-index`, `sim index`, or `sim collect --save [PATH]`) rebuilt `llm-wiki/wiki/index.md`, `llm-wiki/SIM.md`, and timestamped logs under `llm-wiki/sim/observations/`.
- **Read-Only Invocation:** (Unlike `graphify update .`, `./bin/selune wiki sim collect` is read-only by default and writes to disk only when `--save [PATH]` is passed.)
  ```bash
  ./bin/selune wiki lint
  ./bin/selune wiki sim lint
  ./bin/selune wiki sim collect
  ./bin/selune wiki status --json
  ```
- **Defects Caught in `v0.3.1`:**
  - A tooling audit caught a P0 vulnerability where `agentic_wiki_lint` previously invoked an untrusted target-repo `lint.py` script; replaced with trusted server-owned pure-MoonBit `wiki-tool lint`.
  - Caught `stale-metric-drift` regression (`stale_metric_drift_count = 8` on `2026-11-29`) and flagged an invalid `<24h` same-window recheck (`SIM.md` append-only correction log).
- **Seeded Controls Refuted:** None standalone in `v0.3.1`.
- **Known Blind Spots / What It Cannot Prove:** Wiki prose is derivative and can drift behind rapid commits until updated; `wiki lint` verifies wikilink integrity, frontmatter schema, orphan absence, and SIM record structure, not factual correctness of narrative claims unless backed by an automated SIM metric collector.

### 7.6 Bounded Multi-Round Independent Audit & Blinded External Arbitration (`libs/policy/audit_termination.mbt`)

- **Role:** Pure, total, deterministic MoonBit governance state machine performing typed policy checks over caller-supplied audit records: risk-tiered (`T0`–`T3`) round caps, `Round >= 2` three-class finding admissibility, canonical `root_digest` Root Replication Invariance (RRI), non-waivable deterministic machine hard-block precedence, one-shot blinded arbitration packet checks with disjoint family-string verification, and finite termination with zero prose Round `X+1`.
- **Version & Binary / CLI Path:** Enforcing module [`libs/policy/audit_termination.mbt`](../../../libs/policy/audit_termination.mbt) (`hoskinson/agentic_policy`), standalone arithmetic proof package [`libs/policy/proofs/audit_termination_proofs.mbt`](../../../libs/policy/proofs/audit_termination_proofs.mbt) (`9` standalone pure integer kernels discharging `14/14` dual-prelude `moon prove` goals; no committed receipt), canonical protocol [`docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md`](../../audit-governance/BOUNDED-AUDIT-PROTOCOL.md).
- **Evidence Ceiling (`L0`–`L3`, Crypto Lattice):** **`L2`** for the standalone arithmetic termination, monotonicity, and hard-block-dominance proof kernels in `libs/policy/proofs/audit_termination_proofs.mbt` (`audit_lyapunov_measure`, `audit_measure_decreases_round`, `audit_measure_decreases_round_with_tier_latch`, `audit_measure_decreases_arbitrate`, `audit_measure_decreases_recheck`, `audit_rounds_bounded_by_cap`, `audit_hard_block_dominates`, `audit_tier_cap_monotone`, `audit_terminal_absorbing`; zero `proof_axiomatized` assumptions); **`L0`** for `AuditState` runtime unit tests and for review prose admitted through the protocol (strict type separation forbids any `TieBreakerVerdict` from fabricating `AuditEvidence::Proved` or `AuditEvidence::Passed`).
- **Exact Inputs & Scope Bounds:**
  - Normalized diff metrics (`files_changed`, `diff_lines`, `dependents`, `ProtectedClassification`) computing `tier = max(risk_tier, complexity_tier)` with fail-closed `T3` latch on unknown inputs (default caps `T0=1, T1=2, T2=3, T3=3`; preserved dissent cap `T3=4`).
  - Pinned `required_gates` carrying ten-value `AuditEvidence` (`Proved|Passed`, `Failed|Disproved|Counterexample`, `Timeout|Unknown|Unsupported|Cancelled|ToolError`), `PolicyViolation` entries, Round-1 `Discovery` findings, and `Round >= 2` findings filtered to `FixVerification`, `FixRegression` (in fix hunk), or `LateWithReproducer` (verified machine receipt), deduplicated by `root_digest = sha256("audit-root-v1\n" + path + "\n" + symbol + "\n" + defect_class + "\n" + mechanism)`.
  - At cap (`rounds_left == 0`) with open blockers and zero hard blocks: blinded one-shot packet (`compute_arbitration_packet_digest`, zero chat logs, zero family labels, `<= 60` lines / `2,500` UTF-8 bytes per side) checked for family-string disjointness (`arbiter_family ∉ author_families ∪ auditor_families ∪ history`) and folded over `6` typed `TieBreakerVerdict`s (`Dismiss`, `DeferToLedger`, `UpholdFixRequired`, `UpholdEscalate`, `InsufficientEvidenceEscalate`, `HardBlockEscalate`), followed by at most one zero-prose machine gate recheck (`step_recheck`).
- **Exact Outputs / Receipts:** Deterministic episode receipt recording `tier`, `caps`, `rounds_used`, `scope_digest`, `arbiter_family`, `packet_digest`, per-finding verdicts, and absorbing terminal `AuditTerminationDecision` (`Accepted(deferred_ids)` or `EscalatedToOwner(reason)`). The production Lyapunov measure (`libs/policy/audit_termination.mbt:735-754`) is $M(s) = 0$ when $s.\text{terminal}$, and otherwise $M(s) = 3 \cdot \max(s.\text{rounds\_left},\; \max(0,\; \text{cap}(T3) - s.\text{rounds\_used})) + 2 \cdot \mathbf{1}[\neg s.\text{arbitration\_used}] + \mathbf{1}[\neg s.\text{recheck\_used}]$, strictly descending on every non-terminal transition to terminate in $\le \text{cap}(T3) + 2$ steps.
- **Read-Only Invocation:**
  ```bash
  (cd libs/policy && moon test --deny-warn)
  ./bin/selune prove libs/policy/proofs
  ./bin/selune prove --machine-int libs/policy/proofs
  ```
- **Defects Caught in `v0.3.1`:**
  - Step-6 blinded external arbitration caught `4` boundary-forgery and theorem-pinning gaps (`F-01` unsealed `DurableJournalSink`, `F-02` unsealed `GuardedSecretVault`, `F-03` unverified release manifest, `F-04` receipt-backed Lean proof audit; `SIM: step6-arbitration-fix-recheck`).
  - Independent review rounds caught glue-layer defects `S:F-01` (lagging `.anchor` rollback), `F:F-03` (two-step FFI unbound nonce), `ScopedSecretBuffer::read_bytes` GC secret escape, thread-stack SHA-256 `w[64]` residency, `PROC-01` (`bin/selune` Bash `if` swallowing `11` failing library suites in CI), and `1` P0 + `7` P1 MCP/guard/init defects (`docs/SELUNE-IMPROVEMENTS-LOG.md` #24; causal analysis in [`manual/explanation.md`](../manual/explanation.md)).
- **Seeded Controls Refuted:** `libs/policy` unit suite verifies hard-block dominance over `Dismiss`, non-disjoint `arbiter_family` escalation, and terminal absorption.
- **Known Blind Spots / What It Cannot Prove:** Typed policy checks over `AuditState` enforce bounded termination, non-replication, string-level family disjointness, and hard-block dominance — not that reviewers will detect every latent cryptographic or systems flaw, nor that caller-supplied reviewer identities, blinding hygiene, or gate receipts are authentic outside the pure state machine. Release soundness depends on the coverage and authenticity of pinned `required_gates` and machine-checked lower-layer tools (`Sections 1–6`).
