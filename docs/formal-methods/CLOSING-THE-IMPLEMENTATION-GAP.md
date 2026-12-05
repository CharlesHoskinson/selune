# Closing the Implementation Gap: Formally Verifying Selûne's Optimized Code, C TCB Shims, and Compiled Binaries

- **Scope:** Extending Selûne's formal assurance stack (`MARS 1.0`, `Quint`, `Lean 4.35.0`, `moon prove`) from specifications, state machines, and pure mathematical models to **optimized MoonBit implementations, C FFI TCB shims, and compiled ARM64 / x86_64 machine code**, packaged as **general-purpose reusable Selûne frameworks** (`libs/formal_bridge/`, `mars1` proof lanes, and `selune formal` CLI drivers).
- **Host Fleet Target:** `muninn` (Arch Linux ARM / Omarchy `aarch64`, 20 cores, 120 GiB unified memory, Clang 23.1.3, GCC 16.1.1, Lean 4.35.0, Z3 5.3.3, CVC5 1.4.2, Docker 29.9.1) and `huginn` (Linux `x86_64`).
- **Primary Evidence Corpus:** 37 primary upstream sources pinned with SHA-256 in [`sources/MANIFEST.sha256`](sources/MANIFEST.sha256) (fetched via `gh` and `scrapling`).

---

## 1. Blunt Diagnosis: What Our Current Formal Stack Covers vs. What Remains Exposed

Selûne v0.3.0 / Silverfire enforces strict honesty in `MARS 1.0`, with zero false `proved` claims and zero `sorry` across 128 audited Lean 4.35.0 declarations (including 58 Silverfire declarations in `EcdsaAlgebra` and `SilverfireFieldBV` using `Std` and standard core axioms only). Dual-prelude `moon prove` discharges `31/31` `proofs/crypto` goals alongside in-place production kernels in `libs/crypto_proof_kernels/` and `14/14` `proofs/cardano` goals, paired with killed Quint single-fault mutants. That stack proves **protocol safety, governance/ledger laws, and algebraic soundness**—not the full optimized machine code shipped to users.

Eight concrete implementation surfaces currently rely on testing (`Wycheproof`, differential oracles, `ASan`/`UBSan`, `Playwright`), statistical timing (`dudect`), or human/LLM audits rather than machine-checked proofs:

1. **Optimized `9×29`-bit Base-Field Arithmetic & Zero-Mul Solinas (`libs/crypto_field/fe9.mbt`):** `fe9_secp_mul` (81 `UInt64` muls), `fe9_secp_sqr` (45 muls), `fe9_secp_reduce_d17`, `fe9_secp_store_canon`, and zero-mul FIPS 186-4 P-256 Solinas reduction (`fe9_p256_reduce_d17`, `fe9_p256_mul`, `fe9_p256_sqr`). Carry propagation bounds, signed borrow offsets, and canonical reduction `< p` are tested differentially—not formally proved.
2. **GLV Babai Lattice Decomposition & Fast Curve Formulas (`libs/crypto_curve/fast_secp256k1.mbt`, `fast_p256.mbt`):** `glv_split_secp256k1` (endomorphism scalar split), Jacobian `3M+4S`/`3M+5S` (`secp_jac_add`, `p256_jac_dbl`, `p256_jac_add_mixed`), `verify_x_matches_r_secp256k1`, and 16×16 constant-time Comb (`secp_scalar_mul_base_comb_ct`). Lean proves projective RCB addition and doubling laws in `spec/ecdsa_algebra_proofs.lean`, not the shipped Jacobian/GLV/Comb fast path.
3. **Binary-Level Constant-Time & Secret Erasure (`native` ELF on ARM64 & x86_64):** `libs/silverfire_ct` runs Welch's t-test (`dudect`) over finite sample batches (`max |t| <= 4.5`). Statistical timing cannot prove absence of rare secret-dependent branches or memory-index leaks across all $2^{256}$ secret scalars, nor can it prove Clang/GCC did not dead-store-eliminate `mbcrypto_secure_zero` (`explicit_bzero`) on a given optimization level.
4. **C11 TCB Shims (`libs/crypto_ffi/csrc/mbcrypto.c`, `libs/silverfire_mt/csrc/sfmt_pool.c`):** 1,460+ lines of C managing 256-slot generation-tagged secret arenas, `mlock`/`explicit_bzero`, HMAC slices, POSIX `poll`, non-blocking pipes, signal handlers, and worker process spawning. The sanitizer suite (`ASan`/`UBSan`) catches only executed paths, never all pointer/bounds/integer-overflow states.
5. **MoonBit-to-C-to-Machine-Code Compiler Gap:** MoonBit `native` compiles directly to clean single-TU C (`#include "moonbit.h"`, flat `uint64_t` arrays and straight-line arithmetic functions—observed in `libs/*/_build/native/release/**/*.c`), then Clang/GCC lowers that C to LLVM IR and ARM64/x86_64 ELF. A source-level MoonBit proof says nothing if `moonc` or `clang -O2` introduces a branch (`cbz`/`csel` mis-lowering) or miscompiles a limb shift.
6. **Mirror Drift Between `proofs/` and `libs/` (`proofs/crypto/ecdsa_kernels.mbt`, `proofs/cardano/conway_kernels.mbt`):** Because `moonc prove` rejects unsigned bitwise operators (`&`, `|`, `^`, `<<`, `>>`, `.lnot()`) with `Error [4207]` ([`moonbitlang/moonbit-docs#1384`](sources/gh-moonbit-issue-1384.md)), bitwise crypto kernels stay in `proofs/crypto` paired with generated-mirror parity checks while pure integer guards move directly into `libs/crypto_proof_kernels/`.
7. **Wasm & WasmGC Target Parity (`--target wasm`, `--target wasm-gc`, `--target js`):** Verified by 4-target deterministic digest equality across test vectors, not formal equivalence of emitted Wasm/WasmGC bytecode.
8. **SVG Sanitizer & Injective ID Escaping (`libs/silverfire_cat/reflow_svg.mbt`, `layout_svg_json.mbt`):** `encode_svg_id_injective`, `build_svg_root_id`, and `escape_xml_str` are verified by unit tests and Playwright, not exhaustive character-domain proofs of injectivity and XSS-metacharacter exclusion.

**Structural Advantage:** MoonBit emits readable C11 (`native`) that compiles directly to **LLVM IR** (`clang -O2 -emit-llvm`) and **ARM64/x86_64 ELF** binaries. Selûne can therefore deploy C, LLVM, and binary verification engines immediately with zero changes to the MoonBit compiler, while keeping Lean 4.35.0 standard-axiom kernel proofs at L3 (native `bv_decide` restricted to negative-control refutations) and tracking `moonc prove` `#1384` upstream.

---

## 2. Capability Matrix: Mapping All 8 Selûne Gaps to the Best Formal Tools

| # | Selûne "Other-Half" Gap | Target Code / Artifacts | Primary Best Tool | Secondary / Companion Tool | What It Formally Proves | Known Boundary / What Remains Out of Scope |
|---|---|---|---|---|---|---|
| **1** | `9×29`-bit limb carry & zero-mul P-256 Solinas | `libs/crypto_field/fe9.mbt` (`fe9_secp_mul`, `fe9_secp_reduce_d17`, `fe9_p256_reduce_d17`) via MoonBit-emitted C / ELF | **CryptoLine** (`Singular` Gröbner basis + `Bitwuzla` SMT) | **SAW 1.6** (on `huginn` x86_64 LLVM IR) for non-mul steps | Full algebraic congruence $\bmod p$ **and** absence of 64-bit limb overflow across all $2^{256}\times 2^{256}$ inputs | Extraction script (`itrace`/`to_zdsl`) must stay pinned to emitted ELF/C symbol; loop-free straight-line functions only |
| **2** | GLV Babai lattice split, Jacobian `3M+4S`/`3M+5S`, 16×16 CT Comb | `libs/crypto_curve/fast_secp256k1.mbt` (`glv_split_secp256k1`, `secp_jac_add`, `secp_scalar_mul_base_comb_ct`), `fast_p256.mbt` | **Lean 4 kernel proofs** (standard axioms, plus native `bv_decide` negative controls) + **CryptoLine** (field ops) | **BINSEC/Rel 0.11.3** (for CT Comb table scan) | Exact Babai rounding error bound $|k_1|, |k_2| < 2^{128}$, $k_1 + \lambda k_2 \equiv k \pmod n$, Jacobian-to-affine equivalence, and zero-branch Comb scan | MoonBit-to-Lean syntax bridge for Jacobian/GLV still requires either extracted C/LLVM check or `moonc prove` `#1384` |
| **3** | Binary-level constant-time & secret erasure (beyond `dudect`) | Shipped `native` ELF (`secp_scalar_mul_base_comb_ct`, `fe9_secp_inv_ct`, `fe9_ct_select`, `mbcrypto_secure_zero`) | **BINSEC/Rel 0.11.3** (`binsec -sse -checkct` + `check secret erasure`) | Hardware `PSTATE.DIT` / `DOITM` + `dudect` (microarchitectural timing check) | **All-$2^{256}$-secret** control-flow and memory-address independence + proof that compiler did not dead-store-eliminate secret wipes in machine code | Standard CT leakage model (PC + memory addresses); does not model unmodeled speculative/power/EM channels (`A4_HardwareMicroarch`) |
| **4** | C11 TCB shim memory safety, UB freedom & concurrency | `libs/crypto_ffi/csrc/mbcrypto.c`, `libs/silverfire_mt/csrc/sfmt_pool.c` | **CBMC 6.11.0** (`--bounds-check --pointer-check --signed-overflow-check --bitwuzla`) | **Frama-C 33.0 / 34.0~beta** (`EVA` + `WP` for unbounded loops) | Absence of OOB reads/writes, null/dangling pointers, signed overflow, UAF, double-free, and slot-generation invariants up to bound $k$ (CBMC) or unbounded (Frama-C) | POSIX kernel side effects (`fork`/`poll`/`mlock`) require explicit C harness stubs; CBMC is bounded unless unwinding assertions pass (`--unwinding-assertions`) |
| **5** | MoonBit → C → Clang/GCC → ELF compiler trust gap | MoonBit emitted `*.c` + compiled ARM64 / x86_64 ELF | **BINSEC/Rel 0.11.3** (CT/erasure on final ELF) + **CryptoLine** (arithmetic on final ELF via `aarch64.rules`/`x86_64.rules`) | **SAW 1.6** (LLVM bitcode equivalence on `huginn`) | Verifies the **actual compiled binary / LLVM IR**, eliminating `moonc` and Clang `-O2` miscompilation from the TCB for checked functions | MoonBit GC/runtime allocator (`moonbit_malloc_array`) is stubbed or bypassed via core-dump snapshots (`make_coredump.sh`) |
| **6** | `proofs/` vs. `libs/` mirror drift | `proofs/cardano/conway_kernels.mbt` vs. `libs/cardano_ledger/`; `proofs/crypto/ecdsa_kernels.mbt` vs. `libs/crypto_*` | **Direct package import** (`libs/crypto_proof_kernels/`, `libs/cardano_ledger`) + **`moonc prove` `#1384`** | **Bitwuzla 0.11.0** SMT backend for Why3 / `moonc prove` | Eliminates duplicate mirror code completely: the proved MoonBit function *is* the executed function across all 4 targets | `libs/crypto_*` bitwise kernels stay mirror-bridged with content-digest diffs until upstream `moonc prove` resolves `#1384` |
| **7** | Wasm & WasmGC target parity | `--target wasm` / `--target wasm-gc` outputs | **Source-level `moon prove` (post-`#1384`)** + 4-target deterministic digest parity | **Owi** (`OCamlPro/owi`, linear Wasm only — *NOT* WasmGC; AGPL CLI only) | Source-level safety holds identically before backend lowering; linear Wasm symbolic checking catches linear-memory traps | No production automated verifier exists in 2026 for WasmGC (`--target wasm-gc`) binaries |
| **8** | SVG escaping & injective ID encoding completeness | `libs/silverfire_cat/reflow_svg.mbt` (`encode_svg_id_injective`, `escape_xml_str`) | **Lean 4 kernel proofs** (native `bv_decide` for negative controls) + **`moon prove`** | **CBMC** on emitted C for `escape_xml_str` byte loop | Exhaustive proof over all 256 byte values (`UInt8`) that `encode_svg_id_injective` is injective and `escape_xml_str` emits zero raw `<`, `>`, `"`, `'`, `&`, or control bytes | Browser DOM/CSS parser quirks outside XML escaping remain covered by Playwright E2E |

---

## 3. Exact User-Space Availability: Arch Linux ARM (`muninn`, `aarch64`) vs. `x86_64` (`huginn`)

Every entry below was verified live on `muninn` (`pacman -Ss`, `which`) and against upstream GitHub release asset tables (2026-11-30). **Zero root privileges are required for user-space `~/.local/` or `opam` installs** (except optional one-time system package installs via `pacman` if `opam`/`cmake`/`singular` are not yet present).

| Tool & Verified 2026 Version | `muninn` (`aarch64` Arch Linux ARM / Omarchy) | `huginn` (`x86_64` Linux) | Install Path & Friction | Primary Source |
|---|---|---|---|---|
| **Lean 4** (`v4.35.0` kernel proofs; native `bv_decide` negative controls only) | **INSTALLED NOW** (`~/.elan/bin/lean`, `aarch64`); official `lean-4.36.0-linux_aarch64.tar.zst` | Official `lean-4.36.0-linux.tar.zst` via `elan` | **Zero friction** (already live on both hosts; standard axioms for L3, native CaDiCaL LRAT for negative controls) | [`gh-lean4-bv-decide.md`](sources/gh-lean4-bv-decide.md) |
| **Bitwuzla** (`v0.11.0`, 2026-11-21) | **5.2 MB static binary**: `Bitwuzla-Linux-arm64-static.zip` (unzip into `~/.local/bin/bitwuzla`; zero shared libs!) | **5.7 MB static binary**: `Bitwuzla-Linux-x86_64-static.zip` into `~/.local/bin/bitwuzla` | **Zero friction** (<30 sec drop-in on both hosts; powers CBMC, BINSEC, CryptoLine, Why3) | [`gh-bitwuzla.md`](sources/gh-bitwuzla.md), [`web-bitwuzla-install.md`](sources/web-bitwuzla-install.md) |
| **CBMC** (`v6.11.0`, 2026-08-21) | **Prebuilt ARM64 `.deb`** (`ubuntu-24.04-arm64-cbmc-6.11.0-Linux.deb`) OR native CMake/Ninja build (Arch ARM `extra/cmake 4.4.4`, `extra/ninja 1.13.2`, `extra/cadical 3.0.1`) OR Docker ARM64 (`docker 29.9.1` present). *Not in Arch `extra`.* | **Prebuilt x86_64 `.deb`** (`ubuntu-24.04-cbmc-6.11.0-Linux.deb`) OR native CMake/Ninja build into `~/.local/bin/cbmc` | **Low friction** (10–15 min source build into `~/.local/bin/cbmc` with `-DCMAKE_INSTALL_PREFIX=$HOME/.local`, or instant ARM64/x86_64 container) | [`gh-cbmc.md`](sources/gh-cbmc.md), [`web-cbmc-docs.md`](sources/web-cbmc-docs.md) |
| **BINSEC / BINSEC/Rel** (`v0.11.3`, 2026-08-26; POPL 2026 tutorial) | **Native ARM64 build via `opam`** (`extra/opam 2.6.1`, `extra/ocaml 5.5.0`, `core/gmp 6.3.0` all in Arch ARM repos!): `opam install binsec unisim_archisec` + `Bitwuzla 0.11.0` (`bitwuzla` binary or `ocaml-bitwuzla`). Supports **`AARCH64` + `x86_64` ELF + core dumps**. | **Native x86_64 build via `opam`** (`opam install binsec unisim_archisec bitwuzla`) OR official Docker image `binsec/binsec` | **Low-Medium friction** (15–20 min user-space `~/.opam` switch; pure OCaml + GMP; zero sudo after `opam` binary) | [`gh-binsec.md`](sources/gh-binsec.md), [`gh-binsec-install-and-ct.md`](sources/gh-binsec-install-and-ct.md), [`web-binsec-0.11.md`](sources/web-binsec-0.11.md) |
| **CryptoLine** (`master`, pushed 2026-10-30, MIT) | **Native ARM64 build via `opam` + `dune`**: Arch ARM `extra` ALREADY ships **`ocaml 5.5.0`** (exact match to upstream containerfile!), **`opam 2.6.1`**, and **`singular 4.4.1.p5`**! Pair with `~/.local/bin/z3` (5.3.3) or `Bitwuzla 0.11.0`. Includes `scripts/aarch64.rules`! | **Native x86_64 build via `opam` + `dune`** OR `docker build -f misc/ubuntu26.04.opam.containerfile`. Includes `scripts/x86_64.rules`! | **Medium friction** (requires `apron` + `zarith` + `domainslib` in opam + `singular` + `bitwuzla`/`z3`; containerfile works cleanly on both arches) | [`gh-cryptoline.md`](sources/gh-cryptoline.md), [`gh-cryptoline-build-and-translators.md`](sources/gh-cryptoline-build-and-translators.md) |
| **Galois SAW** (`v1.6`, 2026-09-17, BSD-3-Clause) | **NO Linux `aarch64` prebuilt tarball** (v1.6 ships `macos-15-ARM64` + `ubuntu-24.04-X64` only). Native `muninn` requires heavy GHC 9.8/9.12 + Cabal 3.14 source build (`saw-1.6-sources.tar.gz` `./build.sh`). **Recommended: dispatch SAW jobs over SSH to `huginn`.** | **Zero-build drop-in tarball**: `saw-1.6-ubuntu-24.04-X64-with-solvers.tar.gz` (203 MB, includes solvers!) unpacked into `~/.local/saw-1.6/` | **Zero friction on `huginn` (`x86_64`)**; **High friction native on `muninn` (`aarch64`)** -> host on `huginn` via remote runner | [`gh-saw-script.md`](sources/gh-saw-script.md), [`web-saw-home.md`](sources/web-saw-home.md) |
| **Frama-C** (`v33.0 Arsenic` / `v34.0~beta Selenium`, 2026-11) | **NO Linux `aarch64` `.run` installer** (`frama-c-linux-x86-64-33.0-Arsenic.run` is x86_64-only). Native `muninn` installs cleanly via user-space **`opam install frama-c`** (OCaml switch + GMP + Z3/CVC5). | **Prebuilt installer** `frama-c-linux-x86-64-33.0-Arsenic.run` OR user-space `opam install frama-c` | **Medium friction** (`opam` switch ~15–25 min on ARM64; already have Z3 5.3.3 & CVC5 1.4.2 locally for WP!) | [`web-framac-home.md`](sources/web-framac-home.md), [`web-framac-install.md`](sources/web-framac-install.md) |

> **Key Architectural Takeaway for `muninn` vs. `huginn`:**
> - **Run locally on BOTH `muninn` (`aarch64`) and `huginn` (`x86_64`):** Lean 4 kernel proofs (plus native `bv_decide` negative controls), `Bitwuzla 0.11.0`, `CBMC 6.11.0`, `BINSEC/Rel 0.11.3`, `CryptoLine`, and `Frama-C` (via shared user-space `~/.opam` switch!).
> - **Pin to `huginn` (`x86_64`) with remote receipt collection:** `SAW 1.6` (instant prebuilt `X64-with-solvers` tarball, zero Haskell build pain) and cross-ISA `x86_64` `BINSEC/Rel` / `CryptoLine` verification!

---

## 4. General-Purpose Reusable Selûne Architecture (`libs/formal_bridge/` + `mars1` Proof Lanes)

To avoid one-off scripts trapped inside `libs/crypto_*`, we bring these tools into Selûne as a **reusable, language-agnostic verification bus** that ANY MoonBit package (`libs/crypto_*`, `libs/cardano_ledger`, `libs/ramdisk`, `libs/silverfire_cat`, `libs/silverfire_mt`, future protocols) can plug into with one manifest and zero Python.

### 4.1 `libs/formal_bridge/` — Portable Receipt, Policy, and Positive-Control Contract

A new zero-IO, 4-target portable MoonBit package `libs/formal_bridge/` (depending ONLY on `hoskinson/agentic_crypto_types` and `hoskinson/agentic_crypto_codec`) defines the canonical wire contract for all external formal engines—extending the exact pattern already proved in `libs/crypto_types/contracts.mbt` (`ProofReceipt`, `GoalVerdictRecord`):

```moonbit
///| External formal engine lane (strictly separated; never conflated in MARS).
#derive(Eq, Debug)
pub(all) enum FormalBackend {
  MoonProve(PreludeMode)       // Direct MoonBit source contract (default | machine-int)
  LeanBvDecide                 // Lean 4.35.0+ kernel-verified CaDiCaL LRAT proof
  CryptoLine                   // Algebraic Groebner-basis (Singular) + SMT bitvector
  BinsecRelCt                  // Relational binary constant-time (PC + memory addresses)
  BinsecSecretErasure          // Relational binary machine-code secret wipe check
  CbmcBounded(Int)             // C11 bounded model check with explicit unwind bound k
  FramaCEvaWp                  // C11 sound abstract interpretation (EVA) + deductive WP
  SawLlvmEquiv                 // LLVM IR / machine-code symbolic equivalence vs Cryptol
}

///| Non-upgradable verdict separating unbounded proof, bounded check, and failures.
#derive(Eq, Debug)
pub(all) enum FormalVerdict {
  UnboundedProved              // Complete proof over all inputs (Lean, CryptoLine, SAW,
                               // Frama-C WP, moon prove, BINSEC explore-all exhaustive)
  BoundedVerified(Int)         // Sound up to explicit bound k (CBMC unwind k, bounded paths)
  Refuted(String)              // Concrete counterexample digest / TOML model hash
  Timeout
  Unknown
  Unsupported
  ToolError(String)
}

///| Mandatory positive-control witness proving the harness is non-vacuous.
#derive(Eq, Debug)
pub(all) struct PositiveControlRecord {
  control_id : String          // e.g. "cbmc-oob-mutant", "binsec-leaky-branch-control"
  mutated_artifact_sha256 : String
  expected_failure : String    // e.g. "Refuted" / "Program status is : insecure"
  observed_verdict : FormalVerdict
  control_detected : Bool      // Gate FAILS CLOSED unless control_detected == true!
}

///| Canonical receipt emitted by `selune formal ...` and verified by `mars1 check`.
#derive(Eq, Debug)
pub(all) struct ExternalProofReceipt {
  schema_version : String      // "selune.formal-bridge.v1"
  package_name : String        // e.g. "hoskinson/agentic_crypto_field"
  symbol : String              // e.g. "fe9_secp_mul" or "mbcrypto_mbt_secret_wipe_free"
  backend : FormalBackend
  host_arch : @ct.TargetArch   // NativeAarch64 | NativeX86_64
  toolchain_version : String   // e.g. "binsec 0.11.3; bitwuzla 0.11.0; clang 23.1.3"
  git_tree : String            // Clean git tree hash (refused if dirty on release gate)
  source_path : String         // Module-relative path to .mbt or .c source
  source_sha256 : String       // Live SHA-256 of source file
  lowered_ir_sha256 : String?  // Optional SHA-256 of emitted .c / .bc / .cl script
  binary_sha256 : String?      // Required for BinsecRelCt / BinsecSecretErasure / ELF CryptoLine
  script_or_harness_sha256 : String // SHA-256 of .cfg / harness.c / .cl / .saw
  assumptions : Array[String]  // Explicit stubbed syscalls, skipped opcodes, preconditions
  positive_controls : Array[PositiveControlRecord]
  verdict : FormalVerdict
  verdict_details_sha256 : String // Hash of raw solver/TOML/XML log
  receipt_digest : @ct.Digest32   // Canonical length-prefixed SHA-256 over all fields
}
```

**The policy function `FormalGatePolicy::verify(receipt, live_disk_hashes)` enforces five fail-closed invariants:**
1. **Hash lock:** `source_sha256`, `script_or_harness_sha256`, and (when present) `binary_sha256` / `lowered_ir_sha256` MUST equal live disk bytes.
2. **Non-vacuity:** `positive_controls` MUST be non-empty and every entry MUST have `control_detected == true` (e.g., a seeded off-by-one bug in CBMC, a seeded secret-dependent `if` in BINSEC/Rel, a dropped carry in CryptoLine).
3. **No silent bounded promotion:** `CbmcBounded(k)` can NEVER emit `UnboundedProved` unless `--unwinding-assertions` succeeded with zero loop unwind truncations and zero unverified assumptions; otherwise it strictly emits `BoundedVerified(k)`.
4. **No silent opcode/syscall drops:** Any `replace opcode` (BINSEC) or stubbed syscall (`mlock`/`poll` in CBMC) MUST appear in `assumptions[]` and match a declared `trust` catalog in MARS.
5. **Cross-host attestation:** Receipts carry `host_arch` (`aarch64` vs `x86_64`), so an `x86_64` SAW/BINSEC receipt on `huginn` cannot falsely satisfy an `aarch64` binary-CT policy on `muninn` (and vice versa!).

### 4.2 `mars1` Proof-Lane Extensions & Non-Upgradable Evidence Lattice

In `libs/mars/src/syntax/parser.mbt` (`Word("proof")` at line 1346) and `libs/mars/src/checker/checker.mbt` (`compute closure` at line 3213), extend the MARS 1.0 grammar with typed implementation-level proof lanes while **strictly preserving the non-upgradable lattice**:

```text
-- Proposed MARS 1.1 implementation proof lanes (valid ONLY on `scope implementation` rows
-- that carry a matching live `code_pin`; NEVER accepted on `scope model` rows):

proof cryptoline "<spec.cl>" sha256 "<64-hex>" receipt "<r.json>" sha256 "<64-hex>"
proof binsec_rel "<script.cfg>" sha256 "<64-hex>" mode ct|erasure receipt "<r.json>" sha256 "<64-hex>"
proof cbmc "<harness.c>" sha256 "<64-hex>" unwind <k> receipt "<r.json>" sha256 "<64-hex>"
proof saw "<spec.saw>" sha256 "<64-hex>" receipt "<r.json>" sha256 "<64-hex>"
proof frama_c "<contract.c>" sha256 "<64-hex>" receipt "<r.json>" sha256 "<64-hex>"
proof moon_prove "<symbol>" policy "<p.json>" sha256 "<64-hex>" receipt "<r.json>" sha256 "<64-hex>"
```

**Non-Upgradable Lattice Enforced by `mars1 check --fresh` & `mars1 audit`:**

| Lattice Rank | Closure Tag in `mars1 status` | Allowed Proof / Evidence Lanes | Can Upgrade To Higher Rank? |
|---|---|---|---|
| **L0 — Empirical** | `open` (backed by `evidence`) | Unit tests, Wycheproof, differential oracles, `ASan`/`UBSan`, `Playwright`, statistical `dudect` (`ConstantTimeEvidenceReceipt`) | **NEVER.** `dudect` cannot satisfy `proof binsec_rel`; Wycheproof cannot satisfy `proof cryptoline`. |
| **L1 — Bounded Formal** | `bounded-verified` | `quint` simulation, `proof cbmc ... unwind k` (when loops bounded), bounded `binsec_rel` | **NEVER without full unwinding/exhaustive proof.** Explicitly reports bound `k` in `mars-graph.v1`. |
| **L2 — Implementation Deductive / Algebraic / Binary Exhaustive** | `implementation-verified(<lane>)` | `proof moon_prove` (directly imported symbol, both preludes), `proof cryptoline`, `proof saw`, `proof binsec_rel` (`explore all` exhaustive), `proof frama_c` (WP), `proof cbmc` (zero-unwinding-assertion total) | Requires valid `ExternalProofReceipt`, passing positive control, matching live `code_pin` SHA-256, and `trust` catalog admitting backend solver/assumptions. |
| **L3 — Kernel-Audited Proof** | `model-proved` / `implementation-proved` | `proof lean` (Lean 4.35.0 kernel via `mars1 audit` + `ProofAudit`, standard axioms only, 0 `sorry`) and `proof veil` | Highest rank; kernel-checked independently of external SMT/CAS TCBs. |

### 4.3 Reusable MoonBit CLI Drivers (`bin/selune formal ...`, Zero Python)

Add a `formal` subcommand group to `libs/cli/` (compiled native MoonBit calling external binaries inside `systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G`, zero Python files in repo):

- **C extraction (`selune formal extract-c <pkg> --out-dir <dir>`):** Runs `moon build --target native --release` in `<pkg>`, locates the emitted `.c` translation unit in `_build/native/release/.../*.c`, and optionally emits LLVM bitcode via `clang -O2 -g -emit-llvm -c` (for SAW) and debug-symbol ELF via `clang -O2 -g` (for BINSEC/Rel & CryptoLine).
- **CBMC driver (`selune formal cbmc --target <cfile> --harness <h.c> --control <bad.c> --unwind <k> --out <receipt.json>`):** Invokes `cbmc --json-ui --bitwuzla --bounds-check --pointer-check --signed-overflow-check --unwinding-assertions`, runs the mandatory negative control, and emits a signed-digest `ExternalProofReceipt`.
- **BINSEC/Rel driver (`selune formal binsec --elf <bin> --script <ct.cfg> --control-elf <leaky_bin> --mode ct|erasure --out <receipt.json>`):** Runs `binsec -sse -checkct -checkct-stats-file <toml>` (and `make_coredump.sh` when `--from-core` is set), parses the TOML verdict + leak count, confirms the leaky control fails, and emits `ExternalProofReceipt`.
- **CryptoLine driver (`selune formal cryptoline --spec <file.cl> --control <bad.cl> --out <receipt.json>`):** Runs `cv -s bitwuzla -algebra_solver singular -jobs 8`, verifies negative control failure, emits `ExternalProofReceipt`.
- **SAW driver (`selune formal saw --spec <file.saw> --bc <mod.bc> --host local|huginn --out <receipt.json>`):** Runs `saw` locally on `x86_64` or dispatches hermetically over SSH to `huginn` from `muninn`, returning `ExternalProofReceipt` with `host_arch: NativeX86_64`.

### 4.4 Eliminating `proofs/` vs. `libs/` Mirrors Directly

1. **Immediate (Zero MoonBit Compiler Changes) — `libs/cardano_ledger`:** `proofs/cardano/conway_kernels.mbt` uses **zero unsigned bitwise operators** (`Int64`/`UInt64` checked addition, multiplication, rational threshold comparison—14/14 goals on both `default` and `--machine-int`). Add `"hoskinson/selune_cardano_proofs"` to `libs/cardano_ledger/moon.pkg` and route `checked_add_coin`, `collateral_meets_percentage`, and `meets_rational_threshold` directly through the proved kernels (matching how `libs/ramdisk/` already imports `hoskinson/agentic_ramdisk/proofs`!). Mirror count for Cardano drops to **zero**.
2. **Medium-Term (`v0.4.0`) — `libs/crypto_*` via Upstream `moonbitlang/moonbit-docs#1384` + `Bitwuzla`:** Upstream issue `#1384` (filed 2026-12-01) tracks adding `&`, `|`, `^`, `<<`, `>>`, `.lnot()` on `UInt`/`UInt64` to `moonc prove`'s Why3 lowering (`bv.BV32` / `bv.BV64`). Pairing that lowering with **`Bitwuzla 0.11.0`** in Why3's solver portfolio eliminates the `proofs/crypto/ecdsa_kernels.mbt` mirror completely for limb carry/mask/low-S/DER/CT-lookup kernels. Until `#1384` lands, **`CryptoLine`** verifies the actual shipped `fe9.mbt` code at the C/ELF level with zero mirror gap.

---

## 5. Tiered Adoption Plan (Ranked by ROI & Deployment Friction)

### Tier 1 — Deploy This Week on `muninn` / `huginn` (ZERO MoonBit Compiler Changes!)

| Priority | Tool / Action | Exact Selûne Target | Host | Setup Time | ROI Rationale |
|---|---|---|---|---|---|
| **T1.1** | **Bitwuzla 0.11.0** static binary drop-in (`arm64` + `x86_64`) | Shared SMT bitvector backend for CBMC, BINSEC/Rel, CryptoLine, Why3 | `muninn` + `huginn` | **< 2 min** | 5.2 MB static binary, zero deps, 10–100× faster than Z3 on 64/256-bit bitvectors; unblocks all other Tier-1 tools |
| **T1.2** | **CBMC 6.11.0** (`--bitwuzla`) | `libs/crypto_ffi/csrc/mbcrypto.c` (secret arena, HMAC slices, handle generations) & `libs/silverfire_mt/csrc/sfmt_pool.c` (path copy, non-blocking I/O, poll loops) | `muninn` + `huginn` | **15 min** | Highest immediate bug-killing ROI per hour. Proves memory safety, UB freedom, and generation-tag invariants across ALL inputs (exact pattern AWS now prefers for `mlkem-native`/`mldsa-native` C code!) |
| **T1.3** | **BINSEC/Rel 0.11.3** (`-sse -checkct` + `check secret erasure`) | Compiled native ELF for `secp_scalar_mul_base_comb_ct`, `fe9_ct_select`, `fe9_secp_inv_ct`, and `mbcrypto_mbt_secret_wipe_free` (`explicit_bzero`) | `muninn` (`aarch64`) + `huginn` (`x86_64`) | **20 min** (`opam`) | **Game-changer:** upgrades CT from statistical `dudect` to **all-$2^{256}$-secret machine-code proof**, AND formally proves GCC/Clang did not optimize away `explicit_bzero` in `mbcrypto.c`, using `make_coredump.sh` to skip MoonBit runtime init |
| **T1.4** | **Wire `proofs/cardano` directly into `libs/cardano_ledger`** | `libs/cardano_ledger/{value,utxo}.mbt` importing `proofs/cardano/conway_kernels.mbt` | Repo-wide (4 targets) | **1–2 hours** | Eliminates the Cardano `proofs/` mirror immediately with zero new tools or compiler changes |
| **T1.5** | **Lean 4 kernel proofs** (already installed `v4.35.0`; native `bv_decide` negative controls only) | `glv_split_secp256k1` Babai lattice bounds + `fe9_ct_select` mask soundness + `encode_svg_id_injective` / `escape_xml_str` byte-level proofs | `muninn` + `huginn` | **0 min** (live now) | Zero install; standard-axiom kernel proofs feed directly into `spec/ProofAudit.lean` and `mars1 audit`, while native `bv_decide` stays restricted to negative-control refutations |
| **T1.6** | **CryptoLine** (`Singular 4.4.1` + `Bitwuzla 0.11.0` + `OCaml 5.5.0`) | MoonBit-emitted `fe9_secp_mul`, `fe9_secp_sqr`, `fe9_secp_reduce_d17`, `fe9_p256_mul`, `fe9_p256_reduce_d17` | `muninn` (`aarch64.rules`) + `huginn` (`x86_64.rules`) | **30–45 min** (`opam`/Docker) | **Only automated tool** that discharges 256-bit modular multiplication & Solinas carry chains in seconds (via Singular Gröbner basis) without SMT bit-blasting blowup |

### Tier 2 — Selûne v0.4.0 General-Purpose Platform Extensions

1. **Ship `libs/formal_bridge/` + `bin/selune formal ...` CLI drivers:** Reusable receipt/policy library + MoonBit native drivers wrapping CBMC, BINSEC/Rel, CryptoLine, and SAW with mandatory negative-control execution.
2. **Ship MARS 1.1 Proof Lanes in `libs/mars`:** Add `proof cbmc`, `proof binsec_rel`, `proof cryptoline`, `proof saw`, `proof frama_c`, `proof moon_prove` with live SHA-256 verification and strict non-upgradable lattice rules (`L0`–`L3`).
3. **Host Galois SAW 1.6 on `huginn` (`x86_64`) via SSH runner:** Drop in `saw-1.6-ubuntu-24.04-X64-with-solvers.tar.gz` to prove LLVM bitcode equivalence (`clang -O2 -emit-llvm`) for medium-width MoonBit-emitted C routines (CBOR/DER parsers, constant-time lookups, non-mul field add/sub/select, HMAC-DRBG state transitions) against Cryptol specs.
4. **Frama-C 33.0/34.0 (`EVA` + `WP`) via `opam`:** Add unbounded ACSL loop-invariant proofs for `mbcrypto.c` and `sfmt_pool.c` wherever CBMC loop bounds are finite.
5. **Upstream `moonbitlang/moonbit-docs#1384` + Why3 `Bitwuzla` driver:** Eliminate the `proofs/crypto/` mirror once `moonc prove` lowers unsigned bitwise ops to Why3 `BV64` and invokes `Bitwuzla`.

### Tier 3 — Research Frontier / Explicit Skip List (Do NOT Spend Time Here in v0.3/v0.4)

| Tool | Why to Skip Now (Primary Evidence) |
|---|---|
| **Fiat-Crypto** (`mit-plv/fiat-crypto`) | Emits C/Rust/Go/Java/Zig/Bedrock2 via Rocq 9.0 (`~70 min` Coq build), **NOT MoonBit**; rewriting `fe9.mbt` in C sacrifices 4-target portability (`wasm`/`wasm-gc`/`js`). Use at most as an offline test-vector oracle if desired. ([`gh-fiat-crypto.md`](sources/gh-fiat-crypto.md)) |
| **Jasmin** (`jasmin-lang/jasmin` v2026.09.0) | Requires rewriting crypto from scratch in Jasmin assembly DSL (separate Rocq/EasyCrypt stack); cannot verify MoonBit-emitted C or target Wasm/JS. ([`gh-jasmin.md`](sources/gh-jasmin.md)) |
| **Verus** / **Kani** / **hax** | **Rust-only** verification stacks (`verus-lang/verus`, `model-checking/kani`, `pereq-dev/hax`). Zero support for MoonBit or C11 TCB shims. ([`gh-verus.md`](sources/gh-verus.md), [`gh-kani.md`](sources/gh-kani.md), [`gh-hax.md`](sources/gh-hax.md)) |
| **LNSym** (`leanprover/LNSym`) & **lean-mlir** | Active research prototypes (no stable release for LNSym; `lean-mlir` Blase is x86_64 prerelease `v0.0.1`). High proof-engineering cost compared to BINSEC/Rel + CryptoLine today; revisit in 2027 once ARMv8 symbolic automation matures. ([`gh-lean-lnsym.md`](sources/gh-lean-lnsym.md), [`gh-lean-mlir.md`](sources/gh-lean-mlir.md)) |
| **Abacus** (`s3team/Abacus`) | Abandoned since May 2022; README explicitly warns *"not production ready"*. Completely superseded by BINSEC 0.11.3. ([`gh-abacus.md`](sources/gh-abacus.md)) |
| **SMACK / CT-Verif** | Heavy LLVM-to-Boogie pipeline requiring older LLVM versions and brittle self-composition annotations; BINSEC/Rel verifies the final compiled binary directly (including Clang 23 codegen!). ([`gh-smack-ctverif.md`](sources/gh-smack-ctverif.md)) |
| **WASP** / **Owi** / **WasmCert-Rocq** / **K-Framework** | `WASP` is deprecated/superseded by `OCamlPro/owi` (AGPL-3.0, linear Wasm only, **no WasmGC**); `WasmCert-Rocq v2.2.1` mechanizes Wasm semantics rather than verifying emitted programs; `K-Framework` requires authoring a full MoonBit/Wasm semantics. Zero near-term ROI over `moon prove` + 4-target determinism. ([`gh-wasp.md`](sources/gh-wasp.md), [`gh-owi-wasm.md`](sources/gh-owi-wasm.md), [`gh-wasmcert.md`](sources/gh-wasmcert.md), [`web-kframework-home.md`](sources/web-kframework-home.md)) |
| **s2n-bignum** (`awslabs/s2n-bignum`) | Verified assembly library in HOL Light (different prover family from Lean 4) for native C/asm only; useful as a design reference for proof structure, not a verifier for MoonBit code. ([`gh-s2n-bignum.md`](sources/gh-s2n-bignum.md), [`gh-aws-lc-verification.md`](sources/gh-aws-lc-verification.md)) |

---

## 6. Concrete Proof-of-Concept Recipes on Shipped Silverfire Code

All commands below run in user-space inside `systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G`, use zero Python, and target real files already in the `moonbit-agentic-platform` repository root.

### PoC #1: `Bitwuzla 0.11.0` + `CBMC 6.11.0` on `mbcrypto.c` & `sfmt_pool.c` (Memory Safety, UB Freedom & Arena Generation Invariants)

**Step 1 — User-space install of Bitwuzla 0.11.0 (works identically on `muninn` `arm64` and `huginn` `x86_64`):**
```bash
ARCH=$(uname -m)
ASSET=$( [ "$ARCH" = "aarch64" ] && echo "Bitwuzla-Linux-arm64-static.zip" || echo "Bitwuzla-Linux-x86_64-static.zip" )
mkdir -p /mnt/ai-scratch/tools-stage "$HOME/.local/bin"
gh release download 0.11.0 --repo bitwuzla/bitwuzla --pattern "$ASSET" --dir /mnt/ai-scratch/tools-stage
unzip -o "/mnt/ai-scratch/tools-stage/$ASSET" -d /mnt/ai-scratch/tools-stage/bwz
install -m 755 /mnt/ai-scratch/tools-stage/bwz/bin/bitwuzla "$HOME/.local/bin/bitwuzla"
rm -rf /mnt/ai-scratch/tools-stage
bitwuzla --version
```

**Step 2 — CBMC harness verifying `libs/crypto_ffi/csrc/mbcrypto.c` secret-arena allocation, bounds, generation-tag rejection, and wipe-before-free (run in `/mnt/ai-scratch/cbmc-poc/`):**
```c
/* /mnt/ai-scratch/cbmc-poc/harness_mbcrypto_arena.c */
#include <assert.h>
#include <stdint.h>
#include <stddef.h>
#include "mbcrypto.h"

extern uint64_t mbcrypto_mbt_secret_alloc(int32_t len, uint64_t *out_status);
extern uint64_t mbcrypto_mbt_secret_load(uint64_t h, const uint8_t *src, int32_t len);
extern uint64_t mbcrypto_mbt_secret_read(uint64_t h, uint8_t *dst, int32_t len);
extern uint64_t mbcrypto_mbt_secret_wipe_free(uint64_t h);
extern int mbcrypto_secret_arena_slot_is_wiped(uint64_t h);

void harness_secret_arena_lifecycle(void) {
  int32_t len;
  __CPROVER_assume(len >= 1 && len <= 64);

  uint8_t secret_in[64];
  uint8_t secret_out[64];
  uint64_t st = 0;

  uint64_t h = mbcrypto_mbt_secret_alloc(len, &st);
  if (st == 0) {
    uint64_t rc_load = mbcrypto_mbt_secret_load(h, secret_in, len);
    assert(rc_load == 0);
    uint64_t rc_read = mbcrypto_mbt_secret_read(h, secret_out, len);
    assert(rc_read == 0);
    for (int32_t i = 0; i < len; i++) {
      assert(secret_out[i] == secret_in[i]);
    }
    uint64_t rc_free = mbcrypto_mbt_secret_wipe_free(h);
    assert(rc_free == 0);
    assert(mbcrypto_secret_arena_slot_is_wiped(h) == 1);
    /* Stale handle reuse MUST fail closed (generation fence) */
    assert(mbcrypto_mbt_secret_read(h, secret_out, len) != 0);
    assert(mbcrypto_mbt_secret_wipe_free(h) != 0);
  }
}
```

**Step 3 — Run CBMC 6.11.0 (plus mandatory negative control on `sfmt_copy_abs_path`):**
```bash
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  cbmc \
    libs/crypto_ffi/csrc/mbcrypto.c \
    /mnt/ai-scratch/cbmc-poc/harness_mbcrypto_arena.c \
    -I libs/crypto_ffi/csrc \
    --function harness_secret_arena_lifecycle \
    --bitwuzla \
    --bounds-check --pointer-check --pointer-overflow-check \
    --signed-overflow-check --div-by-zero-check --memory-leak-check \
    --unwind 66 --unwinding-assertions \
    --json-ui > /mnt/ai-scratch/cbmc-poc/mbcrypto_arena.cbmc.json

# Companion C TCB check on libs/silverfire_mt/csrc/sfmt_pool.c (path truncation, OOB, poll fd bounds):
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  cbmc \
    libs/silverfire_mt/csrc/sfmt_pool.c \
    /mnt/ai-scratch/cbmc-poc/harness_sfmt_pool.c \
    --function harness_sfmt_copy_and_nb_io \
    --bitwuzla --bounds-check --pointer-check --signed-overflow-check \
    --unwind 128 --unwinding-assertions \
    --json-ui > /mnt/ai-scratch/cbmc-poc/sfmt_pool.cbmc.json
```
- **Mandatory Positive Control:** Seed an off-by-one (`len + 1` in `mbcrypto_mbt_secret_load` or drop the stale-handle `!= 0` check) and confirm CBMC outputs `"status": "FAILURE"` with a concrete counterexample trace before `libs/formal_bridge` admits the receipt.

---

### PoC #2: `BINSEC/Rel 0.11.3` (`-sse -checkct` + `check secret erasure`) on Shipped Native ECDSA ELF & `mbcrypto.c` (ARM64 & x86_64)

**Step 1 — User-space install of BINSEC 0.11.3 on `muninn` (`aarch64`) or `huginn` (`x86_64`):**
```bash
# Requires opam (extra/opam 2.6.1 on Arch ARM) + gmp (core/gmp 6.3.0 already installed)
opam init --bare --disable-sandboxing -y
opam switch create selune-formal 5.5.0 -y
eval "$(opam env --switch=selune-formal)"
opam install -y dune zarith menhir ocamlgraph toml binsec unisim_archisec
binsec -version
```

**Step 2 — Compile a thin C driver wrapping MoonBit-emitted `fe9_ct_select` / `secp_scalar_mul_base_comb_ct` (or `mbcrypto_mbt_secret_wipe_free`) with DWARF `-g -O2` and capture a clean core dump (bypassing MoonBit GC init):**
```bash
# 1. Build native C + debug ELF for the target function harness:
clang -O2 -g -I libs/crypto_ffi/csrc \
  /mnt/ai-scratch/binsec-poc/ct_harness.c \
  libs/crypto_ffi/csrc/mbcrypto.c \
  -o /mnt/ai-scratch/binsec-poc/mbcrypto_ct_elf

# 2. Capture concrete initial snapshot at harness entry via BINSEC 0.11 make_coredump.sh:
make_coredump.sh /mnt/ai-scratch/binsec-poc/mbcrypto_ct.core \
  /mnt/ai-scratch/binsec-poc/mbcrypto_ct_elf
```

**Step 3 — BINSEC/Rel configuration proving BOTH all-input constant-time AND machine-code secret erasure (`ct_and_erasure.cfg`):**
```text
# /mnt/ai-scratch/binsec-poc/ct_and_erasure.cfg
starting from core

secret global secret_scalar_buf   # 32-byte secret key / scalar under test
public global public_msg_buf      # 32-byte public message / digest

# 1. Relational constant-time: zero secret-dependent PC branches or memory addresses
# 2. Machine-code secret erasure: zero secret bytes remain in memory at return
check secret erasure over <harness_sign_and_wipe>

halt at <harness_done>
explore all
```

**Step 4 — Run `binsec -sse -checkct` with `Bitwuzla 0.11.0` and capture TOML counterexample stats:**
```bash
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  binsec -sse -checkct \
    -smt-solver bitwuzla \
    -sse-script /mnt/ai-scratch/binsec-poc/ct_and_erasure.cfg \
    -checkct-stats-file /mnt/ai-scratch/binsec-poc/report.toml \
    /mnt/ai-scratch/binsec-poc/mbcrypto_ct.core
```
- **Expected Pass Output:** `[checkct:result] Program status is : secure` with `0` control-flow leaks, `0` memory-access leaks, and `0` secret-erasure leaks across `explore all`.
- **Mandatory Positive Control:** Compile an identical binary with `-DLEAKY_CONTROL=1` (branching on `secret_scalar_buf[0] & 1`, or replacing `explicit_bzero` with plain `memset` at `-O2`) and verify BINSEC outputs `Program status is : insecure` plus concrete `secret1`/`secret2` counterexamples in `report.toml` mapped back to exact source lines via `objdump --dwarf=decodedline`.

---

### PoC #3 (Algebraic Limb Closure): `CryptoLine` on MoonBit-Emitted `fe9_secp_mul` / `fe9_p256_reduce_d17`

Once `fe9.mbt` is compiled to native ELF (`moon build --target native --release` in `libs/crypto_field/`), extract the straight-line assembly trace for `fe9_secp_mul` or `fe9_p256_reduce_d17` using CryptoLine's built-in `scripts/aarch64.rules` (`muninn`) or `scripts/x86_64.rules` (`huginn`) into `fe9_secp_mul.cl`, attach the 2-line algebraic + range contract:

```text
(* Precondition: 9x29-bit canonical limbs: 0 <= a_i, b_i < 2^29, a_8, b_8 < 2^24 *)
(* Postcondition (algebraic mod p_secp256k1 AND range):
   eqmod (radix29(out_0..out_8)) (radix29(a_0..a_8) * radix29(b_0..b_8)) (2^256 - 2^32 - 977)
   /\ all limbs out_0..out_7 < 2^29 /\ out_8 < 2^24 /\ no 64-bit overflow on any intermediate add/mul *)
```

Run:
```bash
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  cv -s bitwuzla -algebra_solver singular -jobs 8 /mnt/ai-scratch/cl-poc/fe9_secp_mul.cl
```
The algebra engine `Singular` discharges the polynomial identity $\bmod p$ via Gröbner-basis ideal membership in seconds while `Bitwuzla` proves every intermediate `uint64_t` operation is overflow-free—closing the exact carry/Solinas gap that pure SMT bit-blasters cannot touch.

---

## 7. Primary Sources Index (37 Pinned Sources)

All 37 primary upstream excerpts live in `docs/formal-methods/sources/` and are hash-pinned in [`sources/MANIFEST.sha256`](sources/MANIFEST.sha256):

- **Bitvector & Algebraic Verification:** [`gh-cryptoline.md`](sources/gh-cryptoline.md), [`gh-cryptoline-build-and-translators.md`](sources/gh-cryptoline-build-and-translators.md), [`gh-saw-script.md`](sources/gh-saw-script.md), [`web-saw-home.md`](sources/web-saw-home.md), [`gh-bitwuzla.md`](sources/gh-bitwuzla.md), [`web-bitwuzla-home.md`](sources/web-bitwuzla-home.md), [`web-bitwuzla-install.md`](sources/web-bitwuzla-install.md), [`gh-lean4-bv-decide.md`](sources/gh-lean4-bv-decide.md), [`web-lean4-home.md`](sources/web-lean4-home.md), [`gh-lean-smt.md`](sources/gh-lean-smt.md), [`gh-fiat-crypto.md`](sources/gh-fiat-crypto.md), [`gh-s2n-bignum.md`](sources/gh-s2n-bignum.md), [`gh-aws-lc-verification.md`](sources/gh-aws-lc-verification.md), [`gh-lean-lnsym.md`](sources/gh-lean-lnsym.md), [`gh-lean-mlir.md`](sources/gh-lean-mlir.md).
- **Binary Constant-Time & Secret Erasure:** [`gh-binsec.md`](sources/gh-binsec.md), [`gh-binsec-install-and-ct.md`](sources/gh-binsec-install-and-ct.md), [`gh-binsec-relse-erasure.md`](sources/gh-binsec-relse-erasure.md), [`web-binsec-home.md`](sources/web-binsec-home.md), [`web-binsec-0.11.md`](sources/web-binsec-0.11.md), [`web-binsec-popl26-tutorial.md`](sources/web-binsec-popl26-tutorial.md), [`gh-jasmin.md`](sources/gh-jasmin.md), [`gh-smack-ctverif.md`](sources/gh-smack-ctverif.md), [`gh-abacus.md`](sources/gh-abacus.md).
- **C11 Memory Safety, Rust & Wasm Verification:** [`gh-cbmc.md`](sources/gh-cbmc.md), [`web-cbmc-home.md`](sources/web-cbmc-home.md), [`web-cbmc-docs.md`](sources/web-cbmc-docs.md), [`web-framac-home.md`](sources/web-framac-home.md), [`web-framac-install.md`](sources/web-framac-install.md), [`gh-verus.md`](sources/gh-verus.md), [`gh-kani.md`](sources/gh-kani.md), [`gh-hax.md`](sources/gh-hax.md), [`gh-wasmcert.md`](sources/gh-wasmcert.md), [`gh-wasp.md`](sources/gh-wasp.md), [`gh-owi-wasm.md`](sources/gh-owi-wasm.md), [`web-kframework-home.md`](sources/web-kframework-home.md).
- **Selûne / MoonBit Upstream Tracking:** [`gh-moonbit-issue-1384.md`](sources/gh-moonbit-issue-1384.md).
