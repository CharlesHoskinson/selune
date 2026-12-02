# About the 11-Stage Assurance Pipeline

- **Diátaxis Quadrant:** Explanation (`DX-COMP-01`)
- **Release Scope:** Selûne `v0.3.1` ("Silverfire Crucible") — Final RC receipts executed on source commit `c4ebcfd` (`c4ebcfdcd08260b26dbcddd4b959fcc9707af88f`), published at release commit `14a7922` (tag `v0.3.1`), with dual-host native CT receipts pinned to the 46-file canonical CT source digest `bf99c7a7`
- **Evidence Ceiling:** `L2` (implementation deductive / binary audited); linked relational binary verification (`JasminSf018`) and `p256_point_pub.s` cross-host byte parity (`JasminSf002`) are deferred to `v0.3.2`, `WasmSign051` stays open for empirical follow-up, `L3` model proofs never promote compiled binaries, and the six permanent silicon, compiler-cone, and browser-host boundaries stay explicitly open (`upgradable = false`)
- **Related Manuals & Primary Specifications:** [Assurance Tool Accounting (Cell 09)](../tools/09-silverfire-assurance-tools-accounting.md), [Reference Manual (§4 Evidence Lattice & Receipt Registry)](../manual/reference.md#4-evidence-lattice-l0l3-mars-vocabulary-and-receipt-registry), [How-To Guides](../manual/how-to-guides.md), [`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`](../../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md), [`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`](../../crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md), [`docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md`](../../audit-governance/BOUNDED-AUDIT-PROTOCOL.md)

---

## Why Silverfire Uses 11 Interlocking Stages

No single verification engine spans natural-language security requirements, prime-field algebra, stateful custody protocols, C11 memory management, compiler instruction selection, and live hardware timing. Kernel theorem provers such as Lean 4 excel at unbounded algebraic laws over prime fields $\mathbb{F}_p$ and scalar rings $\mathbb{Z}/n\mathbb{Z}$, yet they never inspect register allocation or conditional jumps emitted by a C compiler. Bounded C11 model checkers such as CBMC check memory safety and integer bounds across unmodified C sources within declared unwind limits, yet they neither track secret residency into thread stacks nor detect whether an optimizing backend reintroduces a branch at `-O2`. Statistical timing tests such as `dudect` detect live timing discrepancies on physical CPUs, yet finite sample batches cannot prove the absence of rare leaks across all $2^{256}$ private scalars.

Silverfire structures assurance as an **11-stage requirement-to-binary pipeline** governed by two design rules:

1. **Every stage targets a distinct defect class and hands an explicit residual gap to the next stage.** Nothing is silently assumed away across mathematical models, MoonBit sources, Jasmin assembly, C11 vault shims, and compiled executables — and what remains unproved at the end is recorded openly as either deferred `v0.3.2` work or a permanent non-upgradable trust boundary.
2. **Positive functional checks are paired with mechanical negative invariants.** Proving that a modeled counter saturates or a curve law holds is necessary but insufficient; negative gates must independently check for secret escape hatches on public surfaces, discarded error returns, thread-stack secret schedules, unwired proof mirrors, and compiler-synthesized branches.

![Silverfire v0.3.1 11-Stage Assurance Pipeline](diagrams/assurance-pipeline.svg)

[View full-size diagram (SVG)](diagrams/assurance-pipeline.svg)

<details>
<summary>Companion Mermaid Flowchart &amp; Accessible Text Equivalent</summary>

```mermaid
flowchart LR
    subgraph B1["Band I: Spec and Mathematical Model"]
        S1["S1: EARS / OpenSpec<br/>35 Jasmin, 24 ECDSA, 51 Wasm"]
        S2["S2: MARS 1.0 Ledger<br/>606/606 pins, 7/7 ledgers, 433 reqs"]
        S3["S3: Adversarial Quint [L1]<br/>32/32 Silverfire mutants + 2 glue specs"]
        S4["S4: Lean 4.35.0 [L3 Model]<br/>253 theorems, 0 sorry, std axioms"]
        S1 --> S2 --> S3 --> S4
    end

    subgraph B2["Band II: Implementation Deduction, Codegen and Fuzzing"]
        S5["S5: moon prove [L2]<br/>48/48 dual-prelude crypto (Why3/Z3/cvc5)"]
        S6["S6: Jasmin v2026.09.0 [L2]<br/>30/30 DOIT/SCT, 26/26 safe, 8/9 parity"]
        S7["S7: CBMC + Bitwuzla [L2]<br/>14,289/14,289 C11 props"]
        S8["S8: Tribble Fuzzer [L0]<br/>2,797,493 execs, 0 crashes"]
        S5 --> S6 --> S7 --> S8
    end

    subgraph B3["Band III: Binary Timing, Static Scans and Governance Gates"]
        S9["S9: Dual-Host dudect [L0]<br/>4/4 Admitted, bf99c7a7, max |t|=4.284"]
        S10["S10: Disasm, CT ASM, nm &amp; IR SMT<br/>0 flagged in 114 syms; 3-lane -O2; IR SMT [L2]"]
        S11["S11: Warden + Bounded Audit [GATE]<br/>0C/0H, 36/36 CAG, T0-T3, Lyapunov 14/14"]
        S9 --> S10 --> S11
    end

    subgraph OPEN["Open for v0.3.2 (Deferred, Within L2 Cap)"]
        O1["JasminSf002 (native-test)<br/>p256_point_pub.s byte parity (8/9 identical)"]
        O2["JasminSf018 (binsec, L2 cap)<br/>Linked BINSEC/Rel on final release ELFs"]
        O3["WasmSign051 (ct-receipt, L0)<br/>Scoped browser timing empirical follow-up"]
    end

    subgraph WALL["Permanent NonUpgradableEvidence Wall (6 Rows, upgradable = false)"]
        W1["JasminSf023 (A4): Hardware DOITM &amp; PSTATE.DIT"]
        W2["JasminSf024 (Coq): Unlinked Coq CT cone in v2026.09.0"]
        W3["WasmSign030/047/048/049: Host OS, process/JIT, off-RAM wipe, rollback"]
    end

    S4 --> S5
    S8 --> S9
    S11 -. "open, deferred to v0.3.2" .-> OPEN
    S11 -. "permanent, upgradable = false" .-> WALL
```

**Accessible Text Equivalent**

- **Band I — Spec and Mathematical Model (S1–S4):**
  1. *S1 EARS / OpenSpec (`SPEC`):* Pins 35 Jasmin, 24 ECDSA, 51 Wasm signing, 79 core `v0.3.0`, and 24 Conway ledger requirements by UTF-8 SHA-256 clause digest, declaring open and permanent boundaries up front.
  2. *S2 MARS 1.0 Ledger (`PIN`):* Verifies 606/606 live `code_pin` and receipt SHA-256 digests with 0 diagnostics across 7/7 active ledgers (433 requirement declarations; 533 total MARS blocks), checking existential witnesses and premise-drop negative controls.
  3. *S3 Adversarial Quint (`L1` Bounded Model):* Kills 32/32 Silverfire single-fault mutants (16 ECDSA custody, 8 multicore, 8 browser Wasm custody; 8/8 Conway ledger mutants counted separately) with 13/13 reachable negated witnesses, plus 2 adversarial glue specs (`CustodyWalAnchor.qnt` and `VaultSplitFfiProtocol.qnt`).
  4. *S4 Lean 4.35.0 (`L3` Kernel-Audited Model Proof):* Audits 253 theorems (215 platform/Silverfire + 38 standalone Jasmin model theorems) with 0 `sorry` and standard axioms only.
- **Band II — Implementation Deduction, Verified Codegen, and Fuzzing (S5–S8):**
  5. *S5 `moon prove` (`L2` Deductive):* Discharges 48/48 dual-prelude (`default` and `machine-int`) crypto goals via Why3, Z3, and cvc5 alongside in-place kernel suites and 14/14 Lyapunov termination proofs.
  6. *S6 Jasmin `v2026.09.0` (`L2` Verified Codegen):* Compiles x86-64 field and point assembly via a Coq-verified ITree compiler, passing 30/30 DOIT/SCT slices, 26/26 `jasmin-checksafety` field slices, and 8/9 cross-host bit-identical `.s` targets.
  7. *S7 CBMC + Bitwuzla (`L2` Bounded C11 Model Check):* Proves 14,289/14,289 C11 properties with verified unwinding assertions (2,536 C11 TCB + 11,753 ARM64) and refutes its 1-bit negative control.
  8. *S8 Tribble Fuzzer (`L0` Empirical):* Executes 2,797,493 fuzz inputs across 5/5 Tier-1 targets with 0 crashes and 3/3 fail-closed negative controls.
- **Band III — Binary Timing, Static Scans, and Governance Gates (S9–S11):**
  9. *S9 Dual-Host `dudect` (`L0` Empirical Timing):* 4/4 dual-host receipts `Admitted` (source digest `bf99c7a7`, `max |t| = 4.284 < 4.5` across ARM64 and x86-64 idle and 16-worker saturated runs; leaky controls detected at `|t| = 89`–`2,105`).
  10. *S10 Disassembly, 3-Lane CT ASM, `nm`, and IR SMT (`SCAN+IR`):* Static `objdump` reports 0 flagged findings in 114 scanned CT symbols (31 strict zero-branch kernels) on measured `ecdsa_ct_harness.exe` binaries; 3-lane `-O2` GCC/Clang assembly and Clang LLVM-IR checks cover `mbcrypto.c` and 4 ARM64 CT translation units; `nm` reports 0 secret symbols in `selune_mcw.exe` (`JASMIN-SF-022`); `libs/formal_bridge/` adds `L2` Z3+cvc5 LLVM-IR relational CT (`ir_only: true`).
  11. *S11 Permanent Warden + Bounded Audit (`GATE`):* 0 CRITICAL / 0 HIGH Warden regression guards (`WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, `WD-DRIFT-001`), 36/36 CAG hard gates, and `T0`–`T3` bounded external arbitration with 14/14 Lyapunov proofs. Warden tracks open rows and enforces honesty; it does not resolve deferred gaps or permanent walls.
- **Evidence Lattice & Explicit Open Boundaries:**
  - *Lattice:* `L3` (Lean 4.35.0 model theorems) > `L2` release ceiling (`moon prove`, Jasmin, CBMC, LLVM-IR SMT) > `L1` (Quint bounded models) > `L0` (Tribble, `dudect`, Wycheproof, BrowserStack 6/6); static scans (`objdump`, 3-lane CT ASM, `nm`) report scoped disassembly/inspection rather than `L2` proofs.
  - *Open for `v0.3.2` (3 ordinary open rows):* `JasminSf002` (`p256_point_pub.s` byte parity), `JasminSf018` (linked `BINSEC/Rel` on final release ELFs), `WasmSign051` (scoped browser timing empirical follow-up).
  - *Permanent Wall (6 `NonUpgradableEvidence` rows, `upgradable = false`):* `JasminSf023` (`A4` hardware `DOITM`/`PSTATE.DIT`), `JasminSf024` (unlinked Coq CT cone in Jasmin `v2026.09.0`), `WasmSign030` (host OS/browser/WebCrypto/WebAuthn/RNG), `WasmSign047` (OS process placement and speculative isolation), `WasmSign048` (erasure beyond observed 4 MiB linear memory), `WasmSign049` (whole-store OPFS rollback freshness).

</details>

---

## What Each Stage Observes and Hands Downstream

Each row below summarizes the exact scope observed at that stage in `v0.3.1` and the residual gap it passes to the next stage. For full per-tool inventories, proof catalogs, runnable commands, and receipt digests, see [Cell 09: Assurance Tool Accounting](../tools/09-silverfire-assurance-tools-accounting.md), [Manual Reference §4](../manual/reference.md#4-evidence-lattice-l0l3-mars-vocabulary-and-receipt-registry), and [How-To Guides](../manual/how-to-guides.md).

| Stage | Evidence Kind / Rank | What It Observes (`v0.3.1` Scope) | Residual Gap Handed Downstream |
| --- | --- | --- | --- |
| **1. EARS / OpenSpec** | Contract (`Spec`) | Pins `35` Jasmin (`JASMIN-SF-001`..`035`), `24` ECDSA, `51` Wasm signing, `79` core `v0.3.0`, and `24` Conway ledger requirements by UTF-8 SHA-256 clause digest, declaring non-goals and permanent trust boundaries as first-class clauses. | Prose clauses cannot verify file freshness, prove arithmetic laws, or inspect shipped artifacts. |
| **2. MARS 1.0 Ledger** | Traceability (`Pin`) | Checks `606/606` live `code_pin` and receipt SHA-256 digests with `0` diagnostics across `7/7` active ledgers (`433` requirement declarations; `533` total MARS blocks), enforcing existential positive witnesses and premise-drop negative controls. | Pins confirm file freshness and symbol presence, not temporal protocol interleavings or absence of public-API secret escapes. |
| **3. Adversarial Quint** | `L1` Bounded Model | Kills `32/32` Silverfire single-fault mutants (`16` ECDSA custody + `8` multicore in [`ecdsa-quint-mutants-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/ecdsa-quint-mutants-receipt.json), `8` browser Wasm custody in [`quint_custody_receipt.json`](../../../bindings/wasm-signer/dist/quint_custody_receipt.json); `8/8` Conway ledger mutants counted separately) with `13/13` reachable negated witnesses, plus glue models [`spec/CustodyWalAnchor.qnt`](../../../spec/CustodyWalAnchor.qnt) (`SafetyInv`, 3 hardened tests + 2 buggy controls) and [`spec/VaultSplitFfiProtocol.qnt`](../../../spec/VaultSplitFfiProtocol.qnt) (`NoLinearKeyExtraction`, 2 hardened tests + 2 buggy controls). | Finite step bounds (`max_steps = 40`) and small abstract domains cannot prove unbounded 256-bit modular or elliptic-curve identities. |
| **4. Lean 4.35.0** | `L3` Kernel-Audited Model Proof | Audits `253` theorems (`215` in [`spec/ProofAudit.lean`](../../../spec/ProofAudit.lean), including `145` Silverfire declarations in [`spec/EcdsaProofAudit.lean`](../../../spec/EcdsaProofAudit.lean) [`73` `EcdsaAlgebra`, `44` `SilverfireFieldBV`, `28` `WasmSigningAlgebra`], plus `38` standalone Jasmin model theorems in [`spec/JasminSilverfireProofAudit.lean`](../../../spec/JasminSilverfireProofAudit.lean)) with `0 sorry` and standard axioms (`propext`, `Classical.choice`, `Quot.sound`) only. | Proves properties of stated Lean models, not shipped MoonBit implementations, C11 memory layouts, or compiled assembly. |
| **5. `moon prove`** | `L2` Implementation Deductive | Discharges `48/48` dual-prelude (`default` + `machine-int`) crypto goals across [`proofs/crypto/crypto_kernels.mbt`](../../../proofs/crypto/crypto_kernels.mbt), [`proofs/crypto/ecdsa_kernels.mbt`](../../../proofs/crypto/ecdsa_kernels.mbt), and [`proofs/crypto/mont_fe9_kernels.mbt`](../../../proofs/crypto/mont_fe9_kernels.mbt) via Why3 `1.7.2` with Z3 `5.3.3` and cvc5 `1.4.2`, alongside in-place kernel suites (`15/15` `libs/crypto_proof_kernels`, `16/16` `libs/crypto_wasm_signer/prove_kernels`, `14/14` Conway kernels, and `14/14` termination proofs in [`libs/policy/proofs/audit_termination_proofs.mbt`](../../../libs/policy/proofs/audit_termination_proofs.mbt)). | SMT-discharged with Why3/Z3/cvc5 in the trusted base (not kernel-checked `L3`), requires mirror drift checks where unsigned bitwise operators block in-place proving, and stops above C/assembly lowering. |
| **6. Jasmin `v2026.09.0`** | `L2` Verified Codegen | Uses the Coq-verified ITree compiler (`0 Admitted` in upstream compiler proofs) to emit x86-64 ADX/BMI2 field and point assembly with stack zeroing, passing `30/30` x86-64 DOIT/SCT slices, `26/26` `jasmin-checksafety` field slices plus P-256 RCB sub-slices, `4/4` rejected CT negative controls, and `8/9` cross-host bit-identical `.s` targets (`1/9` host-pinned `p256_point_pub.s` open in `JasminSf002`). On ARM64, pairs standalone stock Jasmin add/select leaves with single-TU C11 wide-arithmetic kernels bracketed by `PSTATE.DIT` readback. | Stock ARMv8-A Jasmin omits `UMULH`, `SBCS`, `SLH`, and `checksafety`; Coq CT preservation is not machine-linked into the `v2026.09.0` compiler cone (`JasminSf024`); C11 TCB shims and linked ELFs require C-level and binary checks. |
| **7. CBMC + Bitwuzla** | `L2` Bounded C11 Model Check | Directly includes unmodified production C11 files with verified unwinding assertions (`0` unwinding failures), proving `14,289/14,289` properties (`2,536/2,536` C11 TCB across `mbcrypto_sf01` [`1,170`], `mbcrypto_arena` [`641`], and `sfmt_pool` [`725`] plus `11,753/11,753` ARM64 field/point harnesses) and refuting its 1-bit negative control. | Checks C11 abstract-machine bounds, pointer, shift, and overflow properties over harnessed entry points — not thread-stack secret residency or `-O2` backend branch lowering. |
| **8. Tribble Fuzzer** | `L0` Empirical Fuzzing | Runs `2,797,493` executions with `0` crashes across `5/5` Tier-1 targets (stateful C vault, C RFC 6979 OpenSSL differential, and C worker framing under ASan/UBSan; MoonBit codec bijection; unmodified pinned `231,718 B` Wasm signer ABI) plus `3/3` fail-closed negative controls. | Coverage-guided fuzzing is empirical falsification (`L0`), blind to microarchitectural timing leakage on physical hardware. |
| **9. Dual-Host `dudect`** | `L0` Empirical Timing | Produces `4/4` `Admitted` dual-host receipts pinned to the 46-file CT source digest `bf99c7a7` and the measured `ecdsa_ct_harness.exe` executables on ARM64 and x86-64 (idle and 16-worker saturated; `max \|t\| = 3.194`, `4.284`, `3.607`, `3.430`, all `< 4.5`; leaky controls detected at `\|t\| = 89`–`2,105`), covering both the accelerated vault signer and the forced-fallback harness route. | Finite-sample Welch $t$-tests cannot inspect untaken paths, prove hardware timing contracts (`A4`), or verify symbol exclusion in worker executables. |
| **10. Disassembly, 3-Lane CT ASM, `nm` & IR SMT** | Static Disassembly / Inspection + `L2` IR SMT | Static `objdump` on both measured `ecdsa_ct_harness.exe` binaries reports **zero flagged findings in `114` scanned symbols** (`31` strict zero-branch kernels; `26,333` ARM64 / `44,392` x86-64 instructions). Deterministic 3-lane `-O2` GCC assembly, Clang assembly, and Clang LLVM-IR checks audit `mbcrypto.c` (`check_ct_asm.sh`) and the `4` ARM64 CT C units (`verify_arm64_ct_asm.sh`, with C-source loop checks on point units and a secret-branch negative control rejected across C source and all 3 compiled lanes). `nm` symbol-closure inspection confirms `0` secret, signing, comb, vault, or DIT symbols in `selune_mcw.exe` and verify-only objects (`JASMIN-SF-022` / `CAG-26`). Separately, `libs/formal_bridge/` contributes `L2` LLVM-IR relational CT (`10` dual-solver Z3+cvc5 checks on `libs/formal_bridge/fixtures/silverfire_ct_kernels.c`, `ir_only: true`) plus `4` Lean `L3` fixture proofs and `6/6` refuted negative controls. | TU-level scans, `objdump` opcode audits, and `ir_only` SMT do not close linked-ELF relational verification (`JasminSf018`) or guard against cross-file API escape hatches and review erosion. |
| **11. Permanent Warden + Bounded Audit** | Mechanical Gate / Governance | Enforces `0` CRITICAL / `0` HIGH Warden findings (`WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, `WD-DRIFT-001` across `4/4` mirror pairs, `WD-CAG`, `WD-MARS`, `WD-ABI`, `WD-RCPT`), `36/36` CAG hard gates, and `T0`–`T3` Lyapunov-bounded external arbitration (`libs/policy/audit_termination.mbt`, `14/14` `moon prove` proofs). | Tracks and enforces honesty on the `3` open `v0.3.2` rows and `6` permanent `NonUpgradableEvidence` rows; does not close them. |

The three bands reflect why assurance cannot collapse into one tool. **Band I (S1–S4)** fixes requirements, binds them to live digests, falsifies protocol flaws in bounded models, and proves mathematical laws in a kernel theorem prover. **Band II (S5–S8)** moves from models into shipped MoonBit, Jasmin, and C11 code through SMT source deduction, verified x86-64 codegen, bounded C11 model checking, and multi-runtime fuzzing. **Band III (S9–S11)** measures the compiled `ecdsa_ct_harness.exe` binaries directly on ARM64 and x86-64 silicon — including the forced-fallback harness (`examples/oracles/ecdsa/ct/ct_timer_stub.c` and `ct_sfj_dispatch.c`), which explicitly disables native hardware acceleration, confirms the single-call accelerated entry fails closed with `BACKEND_UNAVAILABLE`, verifies acceleration stays disabled through bound-handle fallback signing, and cleans up inside the harness boundary — then inspects lowered assembly, LLVM IR, and verify-only worker symbol closures before closing the loop with mechanical Warden regression guards and bounded arbitration.

---

## The Glue-Gap Failure Taxonomy

Multi-round cryptographic hardening through commits `f7922a5`, `4c109af`, and `5b90d01` confirmed a recurring pattern documented in [`docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`](../../formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md): **the Formal Methods Glue Gap**. Core mathematical theorems held without defect — no curve-law breakdown and no modeled RFC 6979 nonce reuse — while concrete security defects survived in FFI glue, error-handling paths, POSIX durability boundaries, and compiler-lowered machine code. Those defects fall into four structural root causes:

### 1. Unwired Proof Mirrors

- **Mechanism of failure:** Because `moonc prove` rejects unsigned bitwise operators (`Error [4207]`), bitwise crypto kernels live in mirrored proof files under `proofs/` while production code lives in `libs/`. Without mechanical alignment checks, a proof can verify an uncalled shadow function while production executes an unguarded copy.
- **Concrete `v0.3.1` catch:** [`proofs/crypto/crypto_kernels.mbt`](../../../proofs/crypto/crypto_kernels.mbt) proved `Int64.max_value` saturation safety for `advance_ticket_fence`, yet production [`libs/crypto_execution/coordinator.mbt`](../../../libs/crypto_execution/coordinator.mbt) still performed raw `+ 1L` increments on `next_ticket_id`, `next_snapshot_id`, `attempt_id`, and restart-fencing `epoch` because `WD-DRIFT-001` originally tracked only three mirror pairs.
- **Hardening and guard:** `coordinator.mbt` was updated to route those counters through `advance_monotonic_counter_checked`, matching `advance_ticket_fence`, and `WD-DRIFT-001` now checks canonical mirror alignment across all **`4/4` registered pairs** (`libs/crypto_field/mont.mbt` and `libs/crypto_field/fe9.mbt` ↔ [`proofs/crypto/mont_fe9_kernels.mbt`](../../../proofs/crypto/mont_fe9_kernels.mbt), `libs/cardano_ledger/bbody_exec.mbt` ↔ [`proofs/cardano/conway_kernels.mbt`](../../../proofs/cardano/conway_kernels.mbt), and `libs/crypto_execution/coordinator.mbt` ↔ [`proofs/crypto/crypto_kernels.mbt`](../../../proofs/crypto/crypto_kernels.mbt)).

### 2. Missing Negative API-Surface and Secret-Residency Checks

- **Mechanism of failure:** Positive `code_pin` entries verify that required symbols exist and match their SHA-256 digests, and CBMC checks that pointer accesses stay within bounds. Neither asks a negative surface question: *does any public API copy secrets onto a garbage-collected heap, format a secret scalar via debug output, expose a mutable precomputed table, or place intermediate HMAC state on the thread stack?*
- **Concrete `v0.3.1` catches:**
  - `ScopedSecretBuffer::read_bytes` exposed a public escape hatch copying guarded `mlock`ed arena bytes into immutable, unzeroizable GC `Bytes`.
  - `#derive(Debug)` remained on scalar types (`FnSecp256k1`, `NonZeroScalarSecp256k1`, `FnP256`, `NonZeroScalarP256`), and `pub(all) struct AdditionChain` exposed a mutable `Array[ChainOp]`.
  - Inside [`libs/crypto_ffi/csrc/mbcrypto.c`](../../../libs/crypto_ffi/csrc/mbcrypto.c), thread-stack copies (`x`, `K`, `V`, `k_out`) and the software SHA-256 message schedule `uint32_t sha_w[64]` lived outside the `mlock`ed vault arena even while all `14,289/14,289` CBMC properties passed.
- **Hardening and guards:** `ScopedSecretBuffer::read_bytes` was removed and replaced with FFI-backed wiping (`mbcrypto_mbt_wipe_byte_array` / `wipe_byte_array`) plus fail-closed `live` retention and `WIPE_VERIFY_FAILED` propagation (`libs/crypto_ffi/secret_arena.mbt`); scalar debug derives were replaced with `"<redacted>"`; `AdditionChain` was frozen; and **commit `4c109af` implemented the workspace migration**, packing `x_be`, `h1`, `K`, `V`, `k_be`, HMAC scratch, and `sha_w[64]` inside the `768 B` `mlock`ed `sf_sign_workspace_t` (fitting inside the `60 KiB` arena total under a `64 KiB` `RLIMIT_MEMLOCK` budget, with zero `alloca [64 x i32]` observed in Clang `-O2` LLVM IR). Warden gates **`WD-API-001`** (checking `libs/crypto_ffi/pkg.generated.mbti` and `libs/crypto_field/{secp256k1,p256,params}.mbt`) and **`WD-ARENA-001`** (checking `mbcrypto.h` for `MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES >= 768U` and scanning guarded workspace functions in `mbcrypto.c` for stack secret-array escapes) act as mechanical regression guards on every gate run.

### 3. Unmodeled Glue and Error-Discard Boundaries

- **Mechanism of failure:** High-level protocol models often compress multi-file POSIX durability into an atomic map update and represent multi-step FFI signing as a single pure function, while compilers allow callers to ignore error statuses (`let _ = ...`, unchecked C return values, unchecked shell loops).
- **Concrete `v0.3.1` catches:**
  - **Unanchored `wal.v3` rollback (`S:F-01`):** Earlier custody models omitted the two-file POSIX layout (`wal.v3` plus separate `.anchor` rollback file) and partial-write `ftruncate` failure paths, allowing a lagging anchor rollback to escape earlier simulation until hardened in commit `f7922a5` (`libs/crypto_custody/file_sink_native.mbt`, `custody_fs_stub.c`).
  - **Unguarded split-FFI signing (`F:F-03` / `R1-H7a`):** Single-step ECDSA signing theorems did not model the two-step stateful C FFI sequence `mbcrypto_vault_handle_derive_rfc6979_k` → `mbcrypto_vault_handle_sign_scalar_ct`, where an unbound or replayable nonce handle enables linear private-key extraction.
  - **Silent error discards:** Unchecked `let _ = ffi_secret_wipe_free`, `let _ = tbl.load_into`, ignored `ftruncate` returns in `custody_fs_stub.c`, unguarded `JSON.parse` in `bindings/ts/ecdsa_worker_verifier.mjs`, and unchecked shell loops in `libs/crypto_jasmin/Makefile`.
- **Hardening and guards:** Adversarial glue specs [`spec/CustodyWalAnchor.qnt`](../../../spec/CustodyWalAnchor.qnt) (`SafetyInv`) and [`spec/VaultSplitFfiProtocol.qnt`](../../../spec/VaultSplitFfiProtocol.qnt) (`NoLinearKeyExtraction`) test both the hardened transitions and concrete buggy-variant controls. In [`libs/crypto_ffi/csrc/mbcrypto.c`](../../../libs/crypto_ffi/csrc/mbcrypto.c), the derived nonce slot records `(bound_d_token, bound_d_gen, bound_curve_id, bound_retry_idx, bound_digest32)` together with `rfc6979_bound` and `rfc6979_consumed` single-use flags; on `mbcrypto_vault_handle_sign_scalar_ct`, the signer verifies those slot bindings, marks the slot consumed atomically under mutex, recomputes $r = ([k]G)_x \bmod n$ in constant time (`sf_vault_compute_r_be32_from_k_ct`), and compares it in constant time (`mbcrypto_ct_equal32`) against caller-supplied `r_be32` before computing $s$. Warden gate **`WD-ERR-001`** flags checked error-discard patterns across MoonBit, C, and Makefile targets.

### 4. Compiler Codegen and Binary-Measurement Frontier

- **Mechanism of failure:** Source-level deduction (`Lean 4`, `moon prove`) and C11 model checkers (`CBMC`) run before backend instruction selection and optimization. A branchless C expression can still lower into a secret-dependent branch at `-O2`.
- **Concrete `v0.3.1` catch:** Clang 23 lowered branchless `neg_mask` selection logic into a conditional branch (`jne`) in optimized native output — invisible to source-level and C11 AST checks, caught only by live `dudect` timing measurement and `objdump` disassembly on the compiled harness binary.
- **Hardening and guards:** Inline-assembly optimization barriers (`mbcrypto_ct_value_barrier_u64` in `libs/crypto_ffi/csrc/mbcrypto.c` and `sfj_ct_barrier_u64` in `libs/crypto_jasmin/csrc/aarch64/secp256k1_field.h`) pin constant-time masks under `-O2`, checked mechanically by 3-lane `check_ct_asm.sh` (`mbcrypto.c`), 3-lane `verify_arm64_ct_asm.sh` (across the `4` ARM64 CT translation units with a secret-branch negative control rejected across C source and all 3 compiled lanes), `objdump` disassembly scanning `114` CT symbols (`0` flagged findings) on `ecdsa_ct_harness.exe`, and `4/4` dual-host `dudect` receipts (`bf99c7a7`) — while keeping linked relational binary verification (`JasminSf018`) explicitly open for `v0.3.2` within the `L2` native ceiling.

### Positive × Negative Invariant Interlock Matrix (Scoped)

| Security Property | Positive Check (Scoped to Tested Inputs / Models) | Negative Surface or Codegen Guard (Scoped to Checked Artifacts) |
| --- | --- | --- |
| **Monotonic Fencing** | `moon prove` (`48/48` dual-prelude crypto goals) discharges `Int64` saturation contracts on `advance_ticket_fence` in [`proofs/crypto/crypto_kernels.mbt`](../../../proofs/crypto/crypto_kernels.mbt). | `WD-DRIFT-001` checks canonical source alignment across the `4/4` registered production-to-proof mirror pairs, catching raw `+ 1L` drift in `coordinator.mbt`. |
| **Secret Confinement** | CBMC (`641` arena properties with verified unwinding assertions) checks in-bounds slot indexing, wipe readback, and handle-generation validation across the harnessed `mbcrypto.c` arena routines. | `WD-API-001` scans `libs/crypto_ffi/pkg.generated.mbti` and scalar modules for secret-to-`Bytes` escapes and `Debug` derives; `WD-ARENA-001` guards the `768 B` workspace floor and scans guarded `mbcrypto.c` workspace functions for stack secret arrays; `nm` checks verify-only `selune_mcw.exe` and verify objects for `0` secret symbols (`JASMIN-SF-022`). |
| **Durable Nonce Uniqueness** | Sampled Quint simulations and bounded tests (`16/16` ECDSA custody mutants, `CustodyWalAnchor.qnt` `SafetyInv`, `VaultSplitFfiProtocol.qnt` `NoLinearKeyExtraction`) check stated single-use WAL and split-FFI invariants within finite step bounds (`max_steps = 40`). | `WD-ERR-001` flags unchecked `ffi_secret_wipe`, `load_into`, and `ftruncate` discards in scanned paths; `WD-CAG-006` checks SF-01 `retry_idx + 5` fixed-window nonce generation across the three nonce engines. |
| **Constant-Time Execution** | Jasmin `v2026.09.0` (`30/30` x86-64 DOIT/SCT slices) and `libs/formal_bridge/` (`10` Z3+cvc5 LLVM-IR relational checks, `ir_only: true`) check branchless source/IR semantics on their covered slices and fixtures. | 3-lane `-O2` `check_ct_asm.sh` and `verify_arm64_ct_asm.sh`, `objdump` (`0` flagged findings in `114` scanned CT symbols on `ecdsa_ct_harness.exe`), and `4/4` dual-host `dudect` receipts (`bf99c7a7`) detect compiler-introduced branches and live timing regressions on measured artifacts. |
| **Audit Integrity** | `14/14` `moon prove` proofs in [`libs/policy/proofs/audit_termination_proofs.mbt`](../../../libs/policy/proofs/audit_termination_proofs.mbt) discharge Lyapunov descent and termination properties on the arithmetic termination kernels mirroring `audit_termination.mbt`. | `hard_block` mechanically overrides arbiter verdicts (including `Dismiss`) whenever a required gate fails or returns an inconclusive state, a git tree digest is stale, or a policy violation is present. |

---

## Non-Upgradable Evidence Discipline and Open Boundaries

Silverfire separates verification evidence into strict, non-upgradable ranks so lower-rank checks never silently claim higher-rank guarantees (`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`, `schemas/moonbit-evidence.v1.schema.json`). Two related but distinct vocabularies appear in the repository and must not be conflated:

1. **Crypto Assurance Lattice (`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`):**
   - **`L3` — Kernel-Audited Proof:** Lean `4.35.0` kernel-checked proofs audited via `#print axioms` (`253` theorems, `0 sorry`, standard axioms only). Holds strictly for each theorem's exact mathematical model and never upgrades compiled C11 or assembly binaries without a machine-checked refinement proof.
   - **`L2` — Implementation Deductive / Verified Codegen *(v0.3.1 Release Ceiling)*:** Dual-prelude `moon prove` (`48/48` crypto goals + in-place suites, SMT-discharged through Why3 with Z3 and cvc5 in the trusted base), Jasmin `v2026.09.0` Coq-verified compilation + `jasmin-ct`/`jasmin-checksafety`, CBMC+Bitwuzla with verified unwinding assertions (`14,289/14,289`), and `Z3`+`cvc5` LLVM-IR relational CT (`ir_only: true`).
   - **`L1` — Bounded Formal Model:** Adversarial Quint finite-horizon simulations (`32/32` Silverfire mutants killed, `13/13` negated witnesses reachable, `CustodyWalAnchor.qnt`, `VaultSplitFfiProtocol.qnt`; `8/8` Conway ledger mutants separate).
   - **`L0` — Empirical / Dynamic Evidence:** Tribble fuzzing (`2,797,493` executions, `0` crashes), `4/4` dual-host `dudect` timing (`bf99c7a7`), Wycheproof v1 parity (`464/464` `secp256k1`, `484/484` `P-256`), 9-engine self-check (`1305428567`), and BrowserStack `6/6` targets (`4` desktop browsers and `2` real phones; `90/90` locally oracle-verified).
   - **Static Disassembly and Symbol Inspection (`disassembly` / `inspection` methods):** `objdump` disassembly scans (`0` flagged findings in `114` scanned CT symbols), 3-lane `-O2` CT assembly/IR scripts, and `nm` verify-only symbol-closure checks (`JASMIN-SF-022`) are deterministic static gates reported under their exact inspection scope — they are not promoted to solver-proved `L2`.
2. **MARS 1.0 Native Checker Grades (`libs/mars/src/checker/lattice.mbt`) & Schema Closure Classes (`libs/mars/src/emit/schema_check.mbt`):**
   - The native MARS checker assigns per-row grades `L3` only to kernel-audited `model-proved` / `implementation-proved` rows, `L2` to SMT, `moon prove`, and other solver-checked lanes, `L1` to empirical tests, Quint simulations, and CT measurements, and `L0` to open, blocked, gap, or `NonUpgradableEvidence` rows. Its literal emitted row status classes are `open`, `owed`, `blocked`, `stale-source`, `model-proved`, `implementation-proved`, `evidence`, `assumed`, `refuted`, and `recorded`.

### Open for `v0.3.2` (Ordinary Deferred Rows)

These three rows are ordinary open implementation or empirical obligations — distinct from permanent trust walls — and claim zero release-proof credit in `v0.3.1`:

- **`JasminSf002` (`JASMIN-SF-002`, lane `native-test`, deferred to `v0.3.2`):** Cross-host deterministic code generation across ARM64 and x86-64 build hosts (`openspec/changes/selune-jasmin-silverfire/obligations.mars`). `8/9` Jasmin assembly targets are byte-identical across hosts, while `1/9` public verify artifact (`p256_point_pub.s`) remains host-pinned until `9/9` cross-host byte parity is achieved.
- **`JasminSf018` (`JASMIN-SF-018`, lane `binsec`, deferred to `v0.3.2` within the `L2` native ceiling):** Linked relational binary constant-time, memory-address, and secret-erasure verification (`BINSEC/Rel`) over final release linked ELF objects (`openspec/changes/selune-jasmin-silverfire/obligations.mars`, `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json`). TU-level static assembly checks grant zero credit toward closing `JasminSf018`. In [`openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json`](../../../openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json), `binsec`, `cv` (CryptoLine), and `saw` appear as `tool-error` (not installed on host) under the advisory `external_backend_probes` array while `core_gates_passed` is `true`; because those three probes are advisory rather than required release gates, their host absence does not trigger `HardBlockEscalate`.
- **`WasmSign051` (`WasmSign051ScopedBrowserTiming`, `WASM-SIGN-051`, lane `ct-receipt`, `L0` empirical):** Ordinary open empirical browser timing obligation (`openspec/changes/selune-wasm-signing/obligations.mars`). Its checked-in observation ([`bindings/wasm-signer/dist/scoped_timing_receipt.json`](../../../bindings/wasm-signer/dist/scoped_timing_receipt.json): Wasm `|t| = 1.0167` vs leaky control `15.4933` at `n = 80+80`) is explicitly marked `promotesToConstantTimeProof = false` and remains open for empirical follow-up rather than grouped with the permanent host-boundary rows.

### Permanent `NonUpgradableEvidence` Wall (6 Rows, `upgradable = false`)

Six MARS rows remain permanently `status open` with `x-evidence.upgradable "false"` because software checks cannot discharge hardware or host-environment trust boundaries (zero release-proof credit):

- **Hardware & Compiler-Cone Boundaries (`openspec/changes/selune-jasmin-silverfire/obligations.mars`):**
  1. **`JasminSf023` (`JASMIN-SF-023`, `A4` Hardware Timing Boundary):** Hardware data-operand-independent timing contracts (x86-64 `DOITM` and ARM64 `PSTATE.DIT` bit-24 readback) cannot be proved by software disassembly or timing suites; software brackets `PSTATE.DIT` and checks readback while `A4` stays permanently open.
  2. **`JasminSf024` (`JASMIN-SF-024`, Unlinked Coq CT Cone):** Upstream Jasmin `v2026.09.0` proves ITree semantic preservation (`0 Admitted`), while constant-time preservation is not machine-linked into the live `v2026.09.0` compiler cone. Unlinked proofs receive zero artifact credit.
- **Browser & Host Trust Boundaries (`openspec/changes/selune-wasm-signing/obligations.mars`):**
  3. **`WasmSign030` (`WasmSign030BrowserTrustBoundaries`, `WASM-SIGN-030`):** Host OS, browser binary, served asset delivery, WebCrypto internals, WebAuthn authenticator/PRF semantics, OS RNG quality, and platform storage/leakage limits sit outside Wasm algebraic and artifact closure.
  4. **`WasmSign047` (`WasmSign047ProcessPlacementBoundary`, `WASM-SIGN-047`):** Live `crossOriginIsolated` probes gate strict signer modes, yet browser APIs cannot establish OS process placement or exclude JIT and speculative side channels.
  5. **`WasmSign048` (`WasmSign048ErasureBoundary`, `WASM-SIGN-048`):** The `4 MiB` linear-memory OR-reduction readback (`OR == 0`, tail tamper `0x40` verified at byte `4,194,303`) constrains observed linear memory and owned buffers only; browser engine copies, JIT register spills, discarded backing pages, OS swap, and crash dumps stay permanently outside that claim.
  6. **`WasmSign049` (`WasmSign049WholeStoreFreshnessBoundary`, `WASM-SIGN-049`):** Dual-slot A/B OPFS write-ahead logs detect torn writes, corrupted MACs, and equal-generation divergence, but rolling back the entire origin storage snapshot restores older valid slots and MAC keys together unless anchored to an external freshness authority.

### Standard Cryptographic Assumptions

Separate from hardware and host walls, Silverfire carries four standard non-discharged cryptographic premises (`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`, `openspec/changes/selune-ecdsa/obligations.mars`):

- **`A1` (ECDLP Hardness):** Elliptic-curve discrete logarithm hardness on `secp256k1` and NIST `P-256`.
- **`A2` (SHA-256 Hardness):** SHA-256 collision resistance and random-oracle / preimage modeling for digest binding.
- **`A3` (HMAC-SHA256 PRF):** Pseudorandomness of HMAC-SHA256 underpinning RFC 6979 deterministic nonce derivation.
- **`A5` (Post-Sign Self-Verify Scope):** Stored-`Q` post-sign self-verification detects single-bit faults in `[k]G`, `d`, `r`, or `s`, but cannot alone detect a valid signature produced under a forced constant or repeated nonce `k`.

---

## Stage 11 Governance: Bounded External Arbitration and Lyapunov Hard-Stop

Assurance erodes not only through code defects, but also through defective review loops: unbounded audit oscillation, restating the same finding across rounds to inflate severity, correlated blind spots within a single reviewer group, or informal prose waiving a failing gate. Stage 11 encodes release-audit governance in [`libs/policy/audit_termination.mbt`](../../../libs/policy/audit_termination.mbt) (specified in [`docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md`](../../audit-governance/BOUNDED-AUDIT-PROTOCOL.md) and paired with `14/14` `moon prove` proofs on its standalone arithmetic termination kernels in [`libs/policy/proofs/audit_termination_proofs.mbt`](../../../libs/policy/proofs/audit_termination_proofs.mbt)):

1. **Mechanical Risk × Complexity Classification (`T0`–`T3`):** Every change is classified deterministically from diff scope, protected file classes, and complexity counters ($\text{tier} = \max(\text{risk\_tier}, \text{complexity\_tier})$), latching upward-only and failing closed to `T3` on unknown or malformed input. Cryptography, custody, FFI memory contracts, `.mars`, `.lean`, and `.mbtp` edits unconditionally trigger **`T3`** (default hard cap `X = 3` rounds with independent reviewer groups in Round 1 and machine-receipt closure; preserved-dissent cap `4` available when pinned at episode open).
2. **Round `>= 2` Three-Class Admissibility & Root Replication Invariance:** After Round-1 open discovery, Round `>= 2` admits only `Critical` or `High` findings matching three typed classes: `FixVerification` (referencing an open Round-1 ID), `FixRegression` (mechanically overlapping fix-diff hunks), or `LateWithReproducer` (backed by a verified, decisive machine receipt). Every finding carries a canonical `root_digest = sha256("audit-root-v1\n" + path + "\n" + symbol + "\n" + defect_class + "\n" + mechanism)`; duplicate restatements add zero weight and cannot reopen a closed item.
3. **Lyapunov Hard-Stop & Disjoint External Arbitration:** The production state machine enforces strict descent of the Lyapunov measure on every non-terminal transition (including upward tier latches), reaching `0` on every terminal state:
   $$M(s) = \begin{cases} 0 & \text{if } s.\text{terminal} \\ 3 \cdot \text{eff\_rounds}(s) + 2 \cdot \mathbb{1}[\neg s.\text{arbitration\_used}] + \mathbb{1}[\neg s.\text{recheck\_used}] & \text{otherwise} \end{cases}$$
   where $\text{eff\_rounds}(s) = \max(s.\text{rounds\_left},\; \max(0,\, \text{max\_cap} - s.\text{rounds\_used}))$ (and `tier_local_measure` reduces to $3 \cdot \max(0, s.\text{rounds\_left}) + 2 \cdot \mathbb{1}[\neg s.\text{arbitration\_used}] + \mathbb{1}[\neg s.\text{recheck\_used}]$ when non-terminal). At round cap `X`, unresolved disputes invoke a blinded, one-shot external arbiter from a reviewer group strictly disjoint from all author and auditor groups. An upheld fix enters at most one machine gate-receipt recheck (`FixThenGateRecheck`) with zero prose Round `X+1`.
4. **Non-Waivable Deterministic Hard Blocks:** `hard_block` runs mechanically *before* any arbiter verdict and overrides even `Dismiss`. Any **required** gate returning `Failed`, `Disproved`, `Counterexample`, or a non-green inconclusive state (`Timeout`, `Unknown`, `Unsupported`, `Cancelled`, `ToolError`), any stale git tree digest, any `PolicyViolation`, or any open `Critical` finding with a verified machine reproducer forces `HardBlockEscalate` to the owner. Advisory external host probes (such as uninstalled `binsec`, `cv`, and `saw` probes in `formal-bridge-impl-receipt.json`) are reported openly without altering required-gate enforcement.

---

## Where to Look Next

- **Per-tool inventories, proof counts, and coverage matrices:** [Cell 09 — Assurance Tool Accounting](../tools/09-silverfire-assurance-tools-accounting.md)
- **Canonical Final RC receipt digests (`c4ebcfd`), 4/4 CT receipt hashes (`bf99c7a7`), and MARS ledgers:** [Reference Manual §4](../manual/reference.md#4-evidence-lattice-l0l3-mars-vocabulary-and-receipt-registry)
- **Runnable verification commands and output paths:** [How-To Guides](../manual/how-to-guides.md)
- **Deferred `v0.3.2` closure plan (`JasminSf002`, `JasminSf018`) and future verification roadmap:** [Formalism Pipeline Recommendations](../manual/formalism-pipeline-recommendations.md)
- **Companion pipeline explanations:** [Cell 11 — Environments Pipeline](11-environments-pipeline.md) and [Cell 12 — Performance Pipeline](12-performance-pipeline.md)
