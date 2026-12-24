# Silverfire ECDSA Audit & Diátaxis Developer Manual

For current builds see the [Silverfire dependency guide](../SILVERFIRE-DEPENDENCIES.md). Building the worker requires Linux headers with `CLONE_AUTOREAP`. Check them with `scripts/silverfire-doctor.sh worker` from the repository root.

> **Current `master` RC3 status (`28fdeb4c`, `2026-12-23`):** The latest tagged releases are platform `v0.7.0` (`2026-12-12`, [`SELUNE-V070-RELEASE-NOTES.md`](../SELUNE-V070-RELEASE-NOTES.md)) and Silverfire `silverfire-v1.1.0` (`2026-12-22`). `master` (`28fdeb4c`) is ahead of both tags and upgrades the workspace to **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10` in `vendor/moonbitlang_x`), pinned in [`toolchain.lock`](../../toolchain.lock) (raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`). Live verification pins on `master` RC3 are `mars1 1.1.0` (accepting `mars 1.0` and `mars 1.1` modules; `21/21` EARS reader conformance vectors on Linux x86-64; `34` tracked `.mars` files at `28fdeb4c`), `z3 5.5.0`, `cvc5 1.5.0`, `bitwuzla 0.11.1`, `cbmc 6.11.0`, `lean 4.36.0`, `veil 2.0`, `quint 0.35.0`, `jasmin 2026.09.0`, `easycrypt 2026.10`, `binsec 0.11.3`, and `clang 23.1.3` (some architecture-specific binary pins remain `NEEDS-RUN` in `toolchain.lock`). Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. Commands in this manual that `./bin/selune` help does not list, such as `./bin/selune docs sync-receipts` and `./bin/selune formal quint-gate`, remain proposals marked `[proposed: ...]` in the text, not shipped commands.
>
> **Historical `v0.7.0` recheck (recorded `2026-12-11` for the `v0.7.0` tree; not recomputed on `master` RC3 `28fdeb4c`):** This manual is a `v0.3.1` baseline document. Its counts and timings below are the `v0.3.1` stamp and were not recomputed for `v0.7.0`, except for the short checks recorded on `2026-12-11`: `./bin/selune prove crypto` with pinned solvers on `PATH` (`z3 5.5.0` and `cvc5 1.5.0`, never `SELUNE_ALLOW_UNPINNED_SOLVER`) proved `48` goals under the default prelude, and `./bin/selune prove --machine-int crypto` proved `118` goals under the machine-integer prelude (replacing the earlier `48/48` `v0.3.1` figure for `proofs/crypto`). Every other `v0.3.1` ratio in this manual (`606/606`, `14,289/14,289`, `1,938/1,938`, `464/464`, `484/484`, `2,797,493`, and the rest) remained `NEEDS-RUN` for `v0.7.0` with the commands named in the `v0.7.0` release notes; `./bin/selune hygiene --full` does not substitute for them.

Technical audit, tool accounting, pipeline architecture, and four-quadrant Diátaxis developer manual for the **Silverfire** dual-curve ECDSA (`secp256k1`, `P-256`) and `BIP-340` Schnorr cryptographic stack in **Selûne `v0.3.1` ("Silverfire Crucible")**.

---

## Release Baseline Stamp (`v0.3.1` "Silverfire Crucible")

Every latency measurement and benchmark figure below is taken from the six Final RC receipts executed on frozen commit `c4ebcfd` (`c4ebcfdcd08260b26dbcddd4b959fcc9707af88f`, `2026-12-02` UTC); API signatures, documentation, and pinned receipt digests are stated at publication commit `14a7922` (receipt, MARS pin, documentation, and site sync delta over `c4ebcfd`, with zero library source changes):

| Baseline Dimension | Verified `v0.3.1` Stamp |
| --- | --- |
| **Release Tag & Commits** | `v0.3.1` ("Silverfire Crucible") · Execution commit `c4ebcfd` (`2026-12-02` UTC, 6 Final RC receipts) · Publication commit `14a7922` (receipt, MARS pin, documentation, and site delta only) |
| **Native Assurance Ceiling** | **`L2`** (non-upgradable `L0–L3` evidence lattice; `L2` cap on the Jasmin / ARM64 hybrid implementation; deferred to `v0.3.2`: `JasminSf002`, `JasminSf018`; permanently `NonUpgradableEvidence` (`upgradable = false`): `JasminSf023`, `JasminSf024`, `WasmSign030/047/048/049`, `A1–A5`) |
| **MARS 1.0 Ledger Coverage** | **`606/606`** verified `code_pin`s across `7/7` active `.mars` ledgers (`0` diagnostics) |
| **Dual-Host Constant-Time Gate** | **`4/4` `Admitted`** `dudect` receipts pinned at `bf99c7a7` (ARM64 + x86-64, idle + 16-worker saturated; `max \|t\| <= 4.284 < 4.5`; `0` `objdump` leaks across `114` CT symbols / `31` zero-branch kernels) |
| **Formal & Dynamic Verification** | `14,289/14,289` CBMC + Bitwuzla properties · `48/48` dual-prelude `proofs/crypto` `moon prove` · `2,797,493` Tribble fuzz executions (`0` crashes) · `1,938/1,938` Wycheproof v1 strict across 5 pinned files (`openspec/changes/selune-ecdsa/obligations.mars` `EvOracleReplayFourTarget`, 4-target digest `e65dc387`; timed full suites `464/464` `secp256k1` + `484/484` `P-256`) · `9/9` cross-engine checksum `1305428567` |
| **Single-Core Verify (Silverfire / ref)** | `secp256k1`: **16.13** / `17.65 µs` x86-64 (`1.09×`), **18.09** / `18.60 µs` ARM64 (`1.03×`) vs. `libsecp256k1 v0.8.0` · `P-256`: **29.09** / `37.98 µs` x86-64 (`1.31×`), **33.84** / `38.10 µs` ARM64 (`1.13×`) vs. OpenSSL `3.6.5` (lower median bolded) |
| **Single-Core Guarded `mlock`ed Sign (Silverfire / ref)** | Reference faster on all four pairs: `secp256k1`\* `12.99` / **12.40 µs** x86-64 (`0.95×`), `19.24` / **14.19 µs** ARM64 (`0.74×`) vs. `libsecp256k1 v0.8.0` · `P-256` `15.73` / **14.81 µs** x86-64 (`0.94×`), `21.54` / **14.72 µs** ARM64 (`0.68×`) vs. OpenSSL `3.6.5` |
| **Multicore & Linear-Memory Wasm Signer** | Multicore exact `secp256k1` CIP-49 (`3U`, 4,096 items): `516,649/s` (`W=24` x86-64) / `518,153/s` (`W=16` ARM64) · Linear-memory Wasm signer: `231,718 B`, `6/6` BrowserStack PASS (`0.28–0.44 ms` kernel on real iPhone 16 Pro Max) |

\*`secp256k1` guarded sign compares `libsecp256k1 v0.8.0` running with `secp256k1_context_randomize` against Silverfire's native comb running without runtime scalar blinding. Full paired benchmark tables—including timed full Wycheproof suites (`4.66` / **3.18 ms** `secp256k1` and `9.47` / **7.64 ms** `P-256` on x86-64; `5.08` / **3.22 ms** and `10.99` / **7.69 ms** on ARM64), durable custody (`wal.v3` + anchor + `CRYPTO-Q4`), and all receipt digests—are tabulated in [`manual/reference.md`](manual/reference.md) and [`pipelines/12-performance-pipeline.md`](pipelines/12-performance-pipeline.md).

---

## Where to Start — Diátaxis Compass & Reader Routing

The stable `v0.3.1` developer manual (Part III) follows the four-quadrant **Diátaxis** framework ([`docs/diataxis-framework/DIATAXIS-RUBRIC.md`](../diataxis-framework/DIATAXIS-RUBRIC.md)), partitioning craft strictly along **Action vs. Cognition** and **Acquisition (at study) vs. Application (at work)**:

```text
                        ACTION (Practical Steps)
                                  ▲
                                  │
           TUTORIALS              │            HOW-TO GUIDES
   (Study · Learning by doing)    │      (Work · Solving a task)
      manual/tutorials.md         │      manual/how-to-guides.md
                                  │
  AT STUDY ◄──────────────────────┼──────────────────────► AT WORK
 (Acquisition)                    │                     (Application)
                                  │
          EXPLANATION             │              REFERENCE
     (Study · Understanding)      │     (Work · Consulting facts)
      manual/explanation.md       │        manual/reference.md
                                  │
                                  ▼
                       COGNITION (Knowledge)
```

Pick your starting document by what you need right now:

| Your Goal | Mode / Axis | Start Here |
| --- | --- | --- |
| **Learn Silverfire hands-on** from a clean checkout (first verification, guarded signing, Wasm signer, MARS check, multicore pool) | **Tutorial** (`Action · Study`) | [`manual/tutorials.md`](manual/tutorials.md) |
| **Accomplish a concrete engineering task** (verify CIP-49/DER, wire durable custody, call FFI from C/Rust/TS/Haskell, run CT/Jasmin gates, onboard a primitive) | **How-to Guide** (`Action · Work`) | [`manual/how-to-guides.md`](manual/how-to-guides.md) |
| **Look up exact facts mid-task** (package APIs, error codes, C ABI symbols, CLI flags, paired benchmarks, receipt digests, MARS/Warden IDs, limits) | **Reference** (`Cognition · Work`) | [`manual/reference.md`](manual/reference.md) |
| **Understand why Silverfire is built this way** (GC retention physics, `mlock`ed vault geometry, `nm == 0` process isolation, Jasmin vs. C compilers, glue-gap negative invariants, non-upgradable `L0–L3` lattice, linear Wasm vs. WasmGC) | **Explanation** (`Cognition · Study`) | [`manual/explanation.md`](manual/explanation.md) |
| **Inspect subsystem-level code, arithmetic rationale & security findings** (`Fe9`/SafeGCD30 in `audit/01`, RCB vs. Jacobian/XYZZ in `audit/02`, file/line audit trails, invariants, open risks per layer) | **Component Audits** (Part I) | [Part I — Deep Component Audits](#part-i--deep-component-audits) (`audit/01`–`08`) |
| **Audit verification tooling & end-to-end architecture** (tool inventory, 11-stage assurance, 6 execution environments, performance waterfall + SVGs) | **Tools & Pipelines** (Part II) | [Part II — Tool Accounting & Three Orthogonal Pipelines](#part-ii--tool-accounting--three-orthogonal-pipelines) (`tools/09`, `pipelines/10`–`12`) |
| **Review prospective `v0.3.2+` upgrades & primitive onboarding blueprint** (closing `JasminSf002`/`JasminSf018` at `L2`, onboarding `Ed25519`, `BLS12-381`, `ML-DSA`, `ML-KEM`) | **Roadmap** (Part IV · Separate from Stable Manuals) | [`manual/formalism-pipeline-recommendations.md`](manual/formalism-pipeline-recommendations.md) |

---

## Complete Manual Index (15 Numbered Deliverables, 17 Documents)

### Part I — Deep Component Audits

Line-grounded engineering and security audits across all eight architectural layers of Silverfire `v0.3.1`:

| # | Deliverable | Subsystems Covered | Focus & Key Audit Outcomes |
| --- | --- | --- | --- |
| **01** | [`audit/01-core-field-safegcd.md`](audit/01-core-field-safegcd.md) | `libs/crypto_core`, `libs/crypto_field`, `libs/crypto_codec`, `libs/silverfire_ct` | `9×29` flat `Fe9` representation and reduction rationale, opaque encapsulation, zero-mul Solinas, SafeGCD30/62 inversion, canonical DER/SHA-256/HMAC codecs, and CT verification |
| **02** | [`audit/02-curve-rcb-der-cip49-schnorr.md`](audit/02-curve-rcb-der-cip49-schnorr.md) | `libs/crypto_curve`, `libs/crypto_ecdsa` (wire & curve) | Complete Renes–Costello–Batina projective laws vs. Jacobian/XYZZ public verify rationale, GLV endomorphism + wNAF, strict BIP-66 DER / CIP-49 / BIP-340 wire parsers, `1,938/1,938` Wycheproof v1 parity across 5 pinned files (`EvOracleReplayFourTarget`, digest `e65dc387`; timed full suites `464/464` + `484/484`), and Lean 4 algebra mapping |
| **03** | [`audit/03-ecdsa-rfc6979-q4-sign-verify.md`](audit/03-ecdsa-rfc6979-q4-sign-verify.md) | `libs/crypto_ecdsa`, `libs/crypto_field/secret_rfc6979.mbt` | ECDSA sign/verify orchestration, `SF-01` fixed-window branchless RFC 6979, managed-target capability denial, `CRYPTO-Q4` stored-`Q` self-verify, and residual boundary findings |
| **04** | [`audit/04-ffi-mlocked-vault-arena.md`](audit/04-ffi-mlocked-vault-arena.md) | `libs/crypto_ffi`, `libs/crypto_ffi/csrc/mbcrypto.{h,c}` | `PROT_NONE`/`MADV_DONTFORK`/`MADV_DONTDUMP`/`mlock` guarded arena, `768 B` zero-stack `sf_sign_workspace_t`, split-FFI handle binding (`F:F-03`), Clang 23 `neg_mask` barriers, and `4/4` `dudect` closure |
| **05** | [`audit/05-jasmin-x86-arm64-hybrid.md`](audit/05-jasmin-x86-arm64-hybrid.md) | `libs/crypto_jasmin`, `gen/JASMIN-MANIFEST.json` | Jasmin `v2026.09.0` x86-64 ADX/BMI2 kernels (`30/30` DOIT+SCT, `26/26` `checksafety`), ARMv8-A hybrid C11 + stock leaves + `PSTATE.DIT` readback, `JasminSf002` (`8/9`) and `JasminSf018` (`v0.3.2` deferrals), and `JasminSf023`/`JasminSf024` (permanently `NonUpgradableEvidence`) status |
| **06** | [`audit/06-custody-wal-v3-rollback-anchor.md`](audit/06-custody-wal-v3-rollback-anchor.md) | `libs/crypto_custody`, `spec/CustodyWalAnchor.qnt` | `O(1)` authenticated binary `wal.v3` journal, immediate monotonic external `.anchor` persistence (`S:F-01`), verified `ftruncate` fencing, crash-reopen validation, and bounded/sampled Quint positive traces and negative-control checks (`5/5` unit tests, `2,000 × 25` simulation traces) |
| **07** | [`audit/07-multicore-silverfire-mt-schnorr-msm.md`](audit/07-multicore-silverfire-mt-schnorr-msm.md) | `libs/silverfire_mt`, `libs/silverfire_mt_web`, `libs/crypto_execution`, `ffi/c`, `bindings/{cpp,rust,haskell,ts}` | Process-isolated `posix_spawn+exec` `selune_mcw` workers (`nm -a` `0` secret symbols), exact `7U` vs. opt-in `8U` BIP-340 Schnorr MSM, 6-surface ABI parity, and mirror-checked `coordinator.mbt` saturation fence (`advance_ticket_fence` proved in `proofs/crypto/crypto_kernels.mbt`, body parity checked by Warden `WD-DRIFT-001`; `MtPool` itself carries no `moon prove` contracts) |
| **08** | [`audit/08-wasm-linear-memory-signer-browserstack.md`](audit/08-wasm-linear-memory-signer-browserstack.md) | `libs/crypto_wasm_signer`, `bindings/wasm-signer` | Dedicated `231,718 B` zero-GC linear-memory Wasm signer, compile-fail `js`/`wasm-gc` isolation, 384-bit scalar blinding + hedged nonces, `ws_clear` + `4 MiB` host-readback wipe (`OR == 0`), COI worker framing, and `6/6` BrowserStack receipts |

---

### Part II — Tool Accounting & Three Orthogonal Pipelines

Accounting of every assurance tool in the toolchain plus three orthogonal architectural analyses with vector architecture diagrams:

| # | Deliverable | Companion Diagram | Scope |
| --- | --- | --- | --- |
| **09** | [`tools/09-silverfire-assurance-tools-accounting.md`](tools/09-silverfire-assurance-tools-accounting.md) | — | Accounting of every compiler, prover, model checker, fuzzer, CT scanner, and governance tool (`v0.3.1` baseline: `moonc`, MARS 1.0, Quint, Lean 4.35.0, Jasmin `v2026.09.0`, CBMC `6.11.0` + Bitwuzla `0.11.0`, Tribble, `dudect`/`objdump`, `formal_bridge`, Warden; includes a separate `master` RC3 `28fdeb4c` current-pin note), what each checks or proves, and what each cannot establish |
| **10** | [`pipelines/10-assurance-pipeline.md`](pipelines/10-assurance-pipeline.md) | [`pipelines/diagrams/assurance-pipeline.svg`](pipelines/diagrams/assurance-pipeline.svg) | **Orthogonal Pipeline 1 — Assurance:** The 11-stage formal & empirical verification pipeline, non-upgradable `L0–L3` evidence lattice (`L2` native ceiling), and explicit deferred/non-upgradable boundary wall |
| **11** | [`pipelines/11-environments-pipeline.md`](pipelines/11-environments-pipeline.md) | [`pipelines/diagrams/environments-pipeline.svg`](pipelines/diagrams/environments-pipeline.svg) | **Orthogonal Pipeline 2 — Execution Environments:** Six execution environments (x86-64 Jasmin native, ARM64 hybrid native, process-isolated `silverfire_mt` + C/C++/Rust/Haskell/TS FFI, zero-SAB `wasm-gc`, portable `js`, and dedicated linear-memory browser Wasm signer) and the asymmetric verify-everywhere / sign-only-where-memory-safe boundary |
| **12** | [`pipelines/12-performance-pipeline.md`](pipelines/12-performance-pipeline.md) | [`pipelines/diagrams/performance-pipeline.svg`](pipelines/diagrams/performance-pipeline.svg) | **Orthogonal Pipeline 3 — Performance & Security Cost Accounting:** Five speedup layers from boxed structs to Jasmin ADX/BMI2, chunked batch inversion, and BIP-340 GLV MSM, paired with latency accounting for `mlock`ed signing, `wal.v3` + `CRYPTO-Q4` custody, and strict malformed-DER parsing |

---

### Part III — Stable Four-Quadrant Diátaxis Developer Manual

Strictly separated four-quadrant documentation for shipped `v0.3.1`, following [`DIATAXIS-RUBRIC.md`](../diataxis-framework/DIATAXIS-RUBRIC.md):

| # | Deliverable | Quadrant / Role | What You Find Inside |
| --- | --- | --- | --- |
| **13a** | [`manual/tutorials.md`](manual/tutorials.md) | **Tutorial** (`Action · Study`) | Linear, repeatable hands-on lessons: first `secp256k1` verification, guarded native signing with `CRYPTO-Q4`, linear-memory Wasm signer E2E, MARS 1.0 + `formal_bridge` audit, and running a zero-secret `silverfire_mt` worker pool |
| **13b** | [`manual/how-to-guides.md`](manual/how-to-guides.md) | **How-to Guide** (`Action · Work`) | Task-oriented operational procedures: multi-profile verification, guarded custody deployment, multicore worker setup (`nm -a` gate), C/C++/Rust/Haskell/TS FFI integration, dedicated COI Wasm origin setup, Jasmin/CT/benchmark execution, and primitive onboarding recipes |
| **14a** | [`manual/reference.md`](manual/reference.md) | **Reference** (`Cognition · Work`) | Austere, consultable specification of MoonBit packages, public types/signatures, 18-symbol C11 ABI (`ffi/c/include/silverfire.h`), wire opcodes & error codes, CLI commands, Warden gate IDs, MARS ledgers, paired Final RC benchmarks, and all `v0.3.1` receipt digests |
| **14b** | [`manual/explanation.md`](manual/explanation.md) | **Explanation** (`Cognition · Study`) | Reflective architectural essays on GC retention physics and `RLIMIT_MEMLOCK` guarded vault geometry, `nm == 0` process isolation over MoonBit's non-atomic RC, linear-memory Wasm vs. WasmGC, Jasmin vs. optimizing C compilers (Clang 23 `neg_mask` and ARM64 hybrid), the Formal Methods Glue Gap, non-upgradable `L0–L3` evidence, and system composition (for `Fe9` limb arithmetic rationale see [`audit/01-core-field-safegcd.md`](audit/01-core-field-safegcd.md); for complete RCB vs. Jacobian/XYZZ curve rationale see [`audit/02-curve-rcb-der-cip49-schnorr.md`](audit/02-curve-rcb-der-cip49-schnorr.md)) |

---

### Part IV — Separate Engineering Roadmap & Primitive Factory Blueprint

Published separately from the stable `v0.3.1` Diátaxis manuals above (outside the four Diátaxis quadrants), capturing prospective `v0.3.2+` upgrades and primitive onboarding exit criteria:

| # | Deliverable | Document Role | Scope |
| --- | --- | --- | --- |
| **15** | [`manual/formalism-pipeline-recommendations.md`](manual/formalism-pipeline-recommendations.md) | **Roadmap & Prospective Blueprint** | Thirteen prioritized upgrades (`P0` `v0.3.2` hardening & automation, `P1` `v0.3.2` `JasminSf002`/`JasminSf018` closure under the native `L2` cap plus `v0.4.0` matched-blinding benchmarks and `Ed25519`/`BLS12-381`/`ML-DSA`/`ML-KEM` factory packs, `P2` long-horizon machine-code safety/equivalence evidence beneath the `L2` cap preserving `JasminSf023`/`024` permanently open) plus the **8-Step Crypto Primitive Factory Blueprint** |

---

## Companion Knowledge & Governance Artifacts

This manual is cross-linked with the repository's primary structural, verification, and editorial authorities:

- **Diátaxis Corpus & Editorial Rubric:** [`docs/diataxis-framework/README.md`](../diataxis-framework/README.md) · [`docs/diataxis-framework/DIATAXIS-RUBRIC.md`](../diataxis-framework/DIATAXIS-RUBRIC.md)
- **Structural Knowledge Graph & Ontologies:** [`graphify-out/GRAPH_REPORT.md`](../../graphify-out/GRAPH_REPORT.md) (`38,343` nodes, `71,790` edges, `1,276` communities across `2,434` tracked paths, built at `d742cbd9` on `2026-12-23`; `v0.3.1` snapshot was `14,010` nodes, `21,738` edges at `5b90d017`) · [`docs/architecture/selune-ontology.json`](../architecture/selune-ontology.json) (`v7`, `207` nodes, `620` edges, built at `5b90d017`) · [`docs/jasmin-crypto/jasmin-ontology.json`](../jasmin-crypto/jasmin-ontology.json) · [`docs/audit-governance/audit-ontology.json`](../audit-governance/audit-ontology.json)
- **Repository wiki & recurring-defect register:** [overview](../../llm-wiki/wiki/overview.md) · [glue-gap concept](../../llm-wiki/wiki/concepts/FormalMethodsGlueGapAndNegativeInvariants.md) · [defect register](../../llm-wiki/SIM.md)
- **Cryptographic Hard Gates & Formal Implementation Strategy:** [`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`](../crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md) (`CAG-01`–`CAG-36`) · [`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`](../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md)
