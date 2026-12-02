# Primary Source 04 — Let's DOIT (TCHES 2025), Preservation of Speculative Constant-Time (POPL 2025), and Spectre-RSB (ASPLOS 2025)

## Bibliographic & Provenance Metadata

1. **Let's DOIT (TCHES 2025)**
   - **Title:** Let's DOIT: Using Intel's Extended HW/SW Contract for Secure Compilation of Crypto Code
   - **Authors:** Santiago Arranz Olmos, Gilles Barthe, Benjamin Grégoire, Jan Jancar, Vincent Laporte, Tiago Oliveira, Peter Schwabe
   - **Venue:** *IACR Transactions on Cryptographic Hardware and Embedded Systems (TCHES)*, 2025(3), pp. 644–667
   - **DOI:** `https://doi.org/10.46586/tches.v2025.i3.644-667`
   - **Retrieval & Gate Honesty Note (2026-12-01):** Target page `https://tches.iacr.org/index.php/TCHES/article/view/12229` returned an **Anubis proof-of-work anti-bot challenge**; access was halted immediately without attempting to solve or bypass the gate (and no alternate PDF mirrors were downloaded to work around the gate). Technical facts for *Let's DOIT* below are verified strictly from (a) the clean OpenAlex API record (`doi:10.46586/tches.v2025.i3.644-667`, full title/authors/abstract), and (b) the authors' own production implementation inside `jasmin-lang/jasmin` `v2026.09.0` (`docs/source/tools/ct.md`, `proofs/compiler/x86_instr_decl.v`, `proofs/compiler/armv8a_instr_decl.v`, `compiler/src/ct_checker_forward.ml`).

2. **Preservation of Speculative Constant-Time by Compilation (POPL 2025)**
   - **Title:** Preservation of Speculative Constant-Time by Compilation
   - **Authors:** Santiago Arranz Olmos, Gilles Barthe, Lionel Blatter, Benjamin Grégoire, Vincent Laporte
   - **Venue:** *Proc. ACM Program. Lang.*, Vol. 9, POPL, Article 44 (January 2025), pp. 1293–1325
   - **DOI:** `https://doi.org/10.1145/3704880` (Coq artifact: Zenodo `10.5281/zenodo.14001014`, `sct-preservation.tbz`, 66,681 bytes)
   - **Primary Artifact Verified:** Author PDF downloaded cleanly via `curl -fsSL https://sarranz.github.io/files/2025-sct-preservation.pdf`
   - **PDF SHA-256:** `e8e30064e490288257e74bf73413c68cff18296f42986ac6aee8ce682101d380` (`1,980` extracted layout lines)

3. **Spectre-RSB and All Known Spectre Variants (ASPLOS 2025)**
   - **Title:** Protecting Cryptographic Code Against Spectre-RSB: (and, in Fact, All Known Spectre Variants)
   - **Authors:** Santiago Arranz Olmos, Gilles Barthe, Chitchanok Chuengsatiansup, Benjamin Grégoire, Vincent Laporte, Tiago Oliveira, Peter Schwabe, Yuval Yarom, Zhiyuan Zhang
   - **Venue:** *ASPLOS '25*, Vol. 2, pp. 933–948
   - **DOI:** `https://doi.org/10.1145/3676641.3716015`
   - **Primary Artifact Verified:** Author PDF downloaded cleanly via `curl -fsSL https://sarranz.github.io/files/2025-spectre-rsb.pdf`
   - **PDF SHA-256:** `64cb76f4fa0ebaa42c6165dafb5c4a6d09ac34e89bad0db042a4149c8e852ea6` (`1,061` extracted layout lines)

---

## 1. Intel DOITM / ARM DIT / RISC-V Zkt Hardware-Software Timing Contract (*Let's DOIT*, TCHES 2025)

### 1.1 The Extended HW/SW Timing Contract
Classical constant-time enforces three rules: (1) no secret-dependent control-flow branches, (2) no secret-dependent memory addresses, and (3) no variable-time arithmetic instructions on secrets. Historically, rule (3) rested on undocumented microbenchmarks with zero forward guarantee on newer CPUs (e.g., data-dependent silent-store/zero-skip optimizations or variable-latency bit-manipulation ops).

Modern CPUs introduce an explicit architectural **Data-Operand-Independent Timing** contract:
- **Intel `DOITM` (Data Operand Independent Timing Mode):** MSR-controlled mode (`IA32_UARCH_MISC_CTL`) guaranteeing that instructions on Intel's official DOIT list execute with operand-independent timing across current and future microarchitectures.
- **ARM `PSTATE.DIT` (Data Independent Timing, FEAT_DIT):** Processor state bit (`MSR DIT, #1` / `MRS ..., DIT`) guaranteeing data-independent timing for ARM's documented DIT instruction subset (verified present in `hw_crypto_flags_present: ["dit", ...]` on `muninn`).
- **RISC-V `Zkt`:** Static hardware vendor attestation (no runtime mode flag) specifying data-independent latency instructions (with `DIV`/`DIVU`/`REM`/`REMU` explicitly marked non-Zkt / non-DOIT in Jasmin `v2026.09.0`, PR #1544).

### 1.2 Enforcement Inside Jasmin `v2026.09.0` (`jasmin-ct --doit`)
- Every instruction descriptor in Coq carries an explicit `id_doit : doit_t` field (`DOIT` or `NOT_DOIT`).
- Running **`jasmin-ct --doit`** checks the program **after instruction selection (`lowering`)** (or any later pass via `--after=...`) so that every emitted hardware instruction is concrete, and rejects any program where a `secret` (or `transient` under `--sct --doit`) operand flows into a `NOT_DOIT` instruction.
- **Concrete `NOT_DOIT` classifications audited directly in `jasmin-lang/jasmin` `v2026.09.0`:**
  - **x86-64 (`proofs/compiler/x86_instr_decl.v`):** `DIV`/`IDIV`, `LZCNT`, `TZCNT`, `POPCNT`, `PEXT`, `PDEP`, `VPMINS`/`VPMAXS` (32-bit elements, fixed in PR #1520), `VMOVLPD`/`VMOVHPD`, `CLFLUSH`, `PREFETCH*`, `LFENCE`/`MFENCE`/`SFENCE`. By contrast, `ADD`, `SUB`, `ADC`, `SBB`, `ADCX`, `ADOX`, `MUL`, `MULX`, `CMOVcc`, `AND`, `OR`, `XOR`, shifts/rotates (`SHL`/`SHR`/`RORX`/`SHLX`/`SHRX`) are `DOIT`.
  - **ARMv8-A (`proofs/compiler/armv8a_instr_decl.v`):** Out of 43 modeled mnemonics, **40 are `DOIT`** (including `ADD`/`ADDS`/`ADC`/`ADCS`/`SUB`/`SUBS`/`NEG`/`MUL`/`MADD`/`MSUB`/`AND`/`ORR`/`EOR`/`MVN`/`ASR`/`LSL`/`LSR`/`ROR`/`MOV`/`MOVZ`/`MOVN`/`MOVK`/`SXTB`..`UXTW`/`CMP`/`TST`/`CSEL`/`LDR*`/`STR*`), and **3 are `NOT_DOIT`**: `SDIV`, `UDIV`, and `ADR`.
- **Trust Boundary (`A4`):** `jasmin-ct --doit` proves the binary only feeds secrets to DOIT/DIT-listed instructions; the host OS/runtime must still probe/enable `PSTATE.DIT` / `DOITM`, and microarchitectural side channels outside the ISA contract remain explicit trust assumption `A4` (`CAG-21`).

---

## 2. Speculative Constant-Time Preservation by Compilation (POPL 2025)

### 2.1 Practical Counterexamples Where Compilers Break SCT (Section 3)
The paper proves that **compilers routinely destroy source-level Spectre-v1 protections**:
1. **GCC `-O1` (12.3.0, Figure 1):** Recognizes that Selective Speculative Load Hardening (selSLH) updates to the misspeculation flag (`msf`) are redundant in sequential execution and **dead-code-eliminates `init_msf` and `protect`**, destroying Spectre-v1 protection.
2. **GCC `-O0` (Figure 2):** Even with optimizations disabled, stack spilling of function arguments enables an out-of-bounds write inside a speculatively entered dead branch (`if (pub != pub) { p[1] = sec; }`) to overwrite a neighboring local variable `r` on the stack, leaking `sec` via `tbl[r]`.
3. **Jasmin Stack-Array Reuse Bug (Section 3.2, Figure 3):** A source Jasmin program spills a secret into `stack u64[N] tmp`, unspills it (`tmp` becomes dead), initializes a fresh `stack u64[N] p` in a loop, and leaks `p[0]` as a memory address. Sequentially, `p[0]` is always initialized to `0`; under Spectre-v1 branch mistraining, the loop is skipped and—because Jasmin's stack allocator **reuses `tmp`'s dead stack slot for `p`**—the speculative load `p[0]` reads the stale secret from `tmp` and leaks it!

### 2.2 Coq Formalization of SCT Preservation (Sections 4–7)
- **Model:** Speculative small-step semantics parameterized by attacker directives (`step`, `force b`, `mem a i`) and leakage observations (`•`, `branch b`, `addr a i`).
- **Theorem 1 (Secure Compilation) & Theorem 2 (Soundness of Backward Simulations) & Theorem 3 (Completeness):** Establishes backward simulation with directive/observation transformers `(T_d, T_o)` as a sound and complete proof technique for preserving $\phi$-SCT across compiler passes.
- **Verified proof-of-concept Coq compiler (Zenodo `10.5281/zenodo.14001014`):** Distills key Jasmin passes (constant propagation, dead-code elimination, array reuse/stack allocation, register allocation, linearization) and proves SCT preservation in Coq, plus **Theorem 4 (End-to-End Security)** combining the patched type system with the verified compiler.
- **Jasmin SCT Type-Checker Fix (Section 8 & Table 1):**
  - Uninitialized variables and arrays must default to `secret` (not `public`) so a speculatively skipped initialization loop cannot leak stale reused stack slots.
  - Table 1 maps all 15 Jasmin compiler passes (`Inlining`, `Function pruning`, `Constant propagation`, `Dead code elimination`, `Unrolling`, `Register array expansion`, `Instruction selection`, `SLH instruction selection`, `Inline propagation`, `Stack allocation`, `Register allocation`, `Linearization`, `Stack zeroization`, `Tunneling`, `Assembly generation`) to their exact directive/observation leakage transformers.
  - Fixing all `libjade` implementations required only minimal explicit `#declassify` annotations (zero runtime cost).

---

## 3. Selective SLH in Jasmin & Protecting Against Spectre-RSB / All Spectre Variants (ASPLOS 2025)

### 3.1 Selective SLH Primitives (`docs/source/tools/sct.md`)
Jasmin implements **Selective Speculative Load Hardening (selSLH)** on x86-64 using a register-resident **Misspeculation Flag (`#msf reg u64 msf`)** with three tracked states (`Exact`, `Conditioned on b`, `Unknown`) and two security levels per variable (sequential vs speculative: `#public`, `#transient`, `#secret`):
- `msf = #init_msf();` — lowers to `lfence; mov msf, 0` (`Exact` state; required at `export` entry because callers may enter while already misspeculating).
- `msf = #update_msf(b, msf);` — lowers to branchless `cmov` (`msf = b ? msf : -1`), restoring `Exact` state inside each branch of `if`/`while` (unrolled `for` loops generate no branch and need no `update_msf`).
- `x = #protect(x, msf);` — lowers to `or x, msf`, masking a `#transient` value back to `#public` before any address/branch use.
- `jasmin-ct --sct [--doit] file.jazz` checks speculative constant-time compliance (note: `jasminc -checkSCT` is documented in older guides, while `jasmin-ct --sct` is the canonical `v2026.09.0` CLI).

### 3.2 Eliminating Spectre-RSB & All Known Spectre Variants (ASPLOS 2025)
Spectre-v1 protections alone leave **Spectre-RSB** (Return Stack Buffer misprediction returning from a helper function `g` to the wrong call site in caller `f`, leaking secrets held in registers/stack into a `leak(x)` site) unmitigated.

The ASPLOS 2025 paper defends against **all known Spectre classes simultaneously**:
- **Spectre-v1 (PHT):** Selective SLH (`init_msf`, `update_msf`, `protect`).
- **Spectre-v2 (BTB):** Jasmin forbids indirect calls/jumps in source code (eliminating BTB targets inside Jasmin code).
- **Spectre-v4 (STL/SSBD):** Hardware Speculative Store Bypass Disable (`SSBD`) flag (avoids expensive software store fences).
- **Spectre-RSB (Return Stack Buffer):**
  1. **Return-Table Compiler Transformation (Section 7, Figure 6 & 7):** Replaces hardware `ret` instructions in non-exported helper functions with an explicit **return tag** passed in a caller-assigned register (`ra_f`), branching via a structured **return table** (binary tree or linear chain of direct conditional jumps protected by `update_msf`!) back to the exact call site. Because return tables use only direct conditional branches (no `ret` / indirect jump), RSB misprediction is structurally eliminated and reduced to PHT (Spectre-v1), which selSLH already tracks!
  2. **Value-Dependent Information-Flow Type System (Section 6, Figure 5):** Tracks function signatures across all call sites so a value that is `secret` at one call site cannot leak speculatively if an RSB/branch misprediction jumps to another continuation.
  3. **Coq Proofs:** **Theorem 1 (Type-System Soundness)** and **Theorem 2 (Preservation of SCT by Return-Table Insertion)** mechanized in Coq.

### 3.3 Measured Performance Overhead on `libjade` (ASPLOS 2025, Table 1, Intel Core i7-11700K)

| Primitive | Variant / Workload | OpenSSL 3.4.0 / Alt (cycles) | Jasmin Base (cycles) | +Spectre-v1 (cycles) | +v1+v4 (cycles) | +All Spectre incl. RSB (cycles) | Total Overhead |
|---|---|---:|---:|---:|---:|---:|---:|
| **X25519** | `mulx` `smult` | 121,730 | 102,848 | 104,150 | 104,424 | 104,428 | **+1.54%** |
| **XSalsa20Poly1305** | `avx2` 16 KiB | 82,642 (libsodium) | 32,598 | 32,574 | 32,604 | 32,602 | **+0.01%** |
| **Kyber512** | `avx2` keypair / enc / dec | 28,802 / 31,032 / 38,816 | 27,676 / 37,050 / 29,302 | 28,106 / 38,332 / 30,444 | 28,040 / 38,876 / 30,590 | 28,090 / 38,792 / 30,714 | **+1.50% / +4.70% / +4.82%** |
| **Kyber768** | `avx2` keypair / enc / dec | 48,036 / 49,016 / 60,682 | 43,432 / 57,006 / 46,138 | 45,708 / 59,316 / 48,418 | 45,860 / 60,028 / 48,532 | 46,548 / 60,674 / 49,294 | **+7.17% / +6.43% / +6.84%** |

---

## 4. Direct Architectural Implications for Selûne

1. **Mandatory `jasmin-ct --doit` Gate (`CAG-17`, `CAG-18`, `CAG-21`):** Every Selûne Jasmin kernel on both `x86-64` and `armv8a` MUST pass `jasmin-ct --arch=<target> --doit` (guaranteeing zero `DIV`/`UDIV`/`SDIV`/`LZCNT`/`ADR` on secret limbs).
2. **Branchless Field Arithmetic Avoids Most SLH Cost:** Straight-line unrolled `4×64` field ops (`mul`, `sqr`, `add`, `sub`, `reduce`, `cmov`/`csel`) have zero runtime branches—meaning `--sct --doit` on x86-64 requires only an entry `#init_msf()` (one `lfence`) and zero loop `update_msf` overhead!
3. **Stack Zeroization & Array Reuse Hygiene (`CAG-24`):** Compile every exported secret-handling Jasmin entry point with `-stack-zero loop` (or `-stack-zero loopSCT` on x86-64) so dead stack frames cannot retain secret limbs across calls or speculatively leak stale spills.
4. **Honest ARMv8-A Limit in `v2026.09.0`:** Because `armv8a_shparams` returns `None` in `v2026.09.0`, SLH lowering (`#init_msf`/`#update_msf`/`#protect`) is **available on `x86-64` only** today; ARMv8-A kernels rely on straight-line branchless code + `jasmin-ct --arch=armv8a --doit` + `PSTATE.DIT` (`A4`) + `BINSEC/Rel` binary verification.
