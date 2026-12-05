# Primary Source 01 — Jasmin: High-Assurance and High-Speed Cryptography (ACM CCS 2017)

## Bibliographic & Provenance Metadata

- **Title:** Jasmin: High-Assurance and High-Speed Cryptography
- **Authors:** José Bacelar Almeida, Manuel Barbosa, Gilles Barthe, Arthur Blot, Benjamin Grégoire, Vincent Laporte, Tiago Oliveira, Hugo Pacheco, Benedikt Schmidt, Pierre-Yves Strub
- **Venue:** Proceedings of the 2017 ACM SIGSAC Conference on Computer and Communications Security (CCS '17), pp. 1807–1823
- **DOI:** `https://doi.org/10.1145/3133956.3134078`
- **Retrieval & Gate Honesty Note (2026-12-01):**
  - Target PDF URL `https://hal.archives-ouvertes.fr/hal-01649140/document` (and `https://hal.science/hal-01649140`) returned an **Anubis proof-of-work anti-bot challenge**; access was halted immediately without attempting to solve or bypass the gate.
  - All technical details below are directly verified from three clean, non-gated primary sources:
    1. OpenAlex bibliographic and abstract API record for `doi:10.1145/3133956.3134078`.
    2. The direct successor paper *The Last Mile: High-Assurance and High-Speed Cryptographic Implementations* (`arXiv:1904.04606v1`, Appendix A "Overview of Jasmin design choices" and Sections 3–4, SHA-256 `f7ca3c64981f94779b1030d0498c72fd4c828cca32dd6fd4d5b3ca3b33016324`), written by the same core Jasmin authors.
    3. Official Jasmin `v2026.09.0` reference documentation (`docs/source/about.md`, `language/semantics/*.md`, `tools/safety_checker.md`, `tools/jasmin2ec.md`) and Coq compiler source (`jasmin-lang/jasmin` tag `v2026.09.0`).

---

## 1. Core Design Philosophy: "Assembly in the Head"

Jasmin bridges high-level verification ergonomics and low-level hand-tuned assembly predictability in a single language:

- **Zero hidden costs / predictability:** The compiler never silently introduces hidden heap allocations, implicit temporary spills, or opaque optimizer rewrites that break performance or side-channel discipline. Register allocation fails rather than silently spilling registers unless the programmer explicitly writes stack transfers (`stack u64` / `#spill` / `#unspill`).
- **Explicit storage classes:** Every scalar or array variable declares its storage class:
  - `reg`: hardware register (general-purpose `u8`/`u16`/`u32`/`u64` or vector `u128`/`u256`).
  - `stack`: function-local stack frame slot, disjoint from caller-owned external memory at the source-semantics level and mapped into explicit `RSP`-relative offsets only during stack allocation and linearization.
  - `inline int`: compile-time mathematical integers used for loop bounds, array indices, and meta-programming unrolling; completely eliminated during constant propagation and loop unrolling.
  - `global` (extended in S&P 2019/2020): compile-time read-only constants stored in the code segment (RIP-relative on x86-64).
- **Explicit flags and carries as `reg bool`:** Processor status flags (`CF`, `OF`, `ZF`, `SF`, `PF` on x86-64; `NF`, `ZF`, `CF`, `VF` on ARM) are represented explicitly as boolean variables (`reg bool cf, of;`). Multi-precision carry chains (`cf, a += b + cf;` or `#ADCX`/`#ADOX`) become pure functional dataflow assignments with no hidden side effects, simplifying both compiler proofs and deductive/SMT reasoning.
- **Compile-time functional arrays & `inline` functions:**
  - `reg u64[4]` represents a fixed register array expanded to four independent scalar registers during `array_expansion` (`zero` runtime indexing cost; indices must resolve at compile time).
  - `stack u64[N]` represents a stack-allocated array supporting linear in-place mutation (`reg ptr` / `stack ptr` references without hidden copies) and sub-array views/type punning across byte/word widths.
  - `inline fn` functions and `for` loops over `inline int` indices are fully inlined and unrolled prior to lowering, replicating C macro metaprogramming cleanly inside a typed language.

---

## 2. Formal Semantics & Coq Compiler Correctness

- **Executable operational semantics in Coq (`proofs/lang/sem.v`, `psem.v`):** Jasmin defines a precise operational semantics for source programs, intermediate representations (`uprog`, `sprog`, `lprog`), and target assembly (`asm_prog`).
- **Partiality & safety precondition:** The compiler correctness theorem states that for any **well-typed, safe** source program accepted by the compiler, the emitted assembly preserves the observable input/output semantics and memory updates of the source program. Because the compiler is partial (for example, rejecting programs that cannot be register-allocated without spilling), compilation success + safety is a prerequisite for semantic transfer.
- **No implicit runtime or allocator:** Exported functions obey the target platform C ABI (`SysV AMD64` on Linux x86-64, Windows x64, and `AAPCS64` on ARMv8-A in `v2026.09.0`), accessing only caller-supplied memory pointers plus their statically bounded stack frame.
- **Historical evolution from CCS 2017 to `v2026.09.0`:**
  - CCS 2017 targeted x86-64 with a big-step Coq semantics requiring termination as part of safety.
  - S&P 2019/2020 ("The Last Mile") introduced instruction descriptors, richer memory/stack-array sub-word views, dynamic globals, and AVX2 vector instructions.
  - Release `v2026.09.0` migrated the Coq formal semantics to **Interaction Trees (ITrees)** (`proofs/compiler/it_compiler_proof.v`), extending compiler correctness to non-terminating programs and decoupling safety from mandatory termination checks.

---

## 3. Automated Safety Checker (`jasmin-checksafety`)

- **Abstract interpretation via Apron + PPL:** Jasmin includes an automated static analyzer (`compiler/safetylib/`, originally `-checksafety`, standalone `jasmin-checksafety` in `v2026.09.0`) combining symbolic points-to analysis with Apron numerical domains (intervals, octagons, and convex polyhedra via Parma Polyhedra Library `libppl`) plus congruence/symbolic-equality domains.
- **Safety properties checked:**
  1. Absence of out-of-bounds array accesses and uninitialized reads.
  2. Absence of division-by-zero and invalid arithmetic operands (`wint` range assertions).
  3. Valid alignment and allocated memory bounds for all raw pointer loads/stores (`[p + off]`).
- **Inferred symbolic preconditions:** Rather than requiring manual memory contracts on every function, the analyzer infers sufficient polyhedral memory-region bounds over input pointers and lengths (e.g., `mem_p in [0; 8 * inv_n]`, alignment `in 64`).
- **TCB boundary:** The safety analyzer is an unverified OCaml static analyzer (trusted component), though alternative safety proofs can be carried out directly in EasyCrypt (as practiced by `formosa-libjade`).

---

## 4. EasyCrypt Extraction (`jasmin2ec`) & Constant-Time Discipline

- **Extraction to EasyCrypt:** `jasmin2ec` translates Jasmin source programs into EasyCrypt imperative procedures operating over machine-word theories (`W8`..`W256`, `JWord`, `JModel_x86`, `JModel_armv8a`) and an abstract byte-addressed global memory (`Glob.mem`).
- **Leakage instrumentation (`--model=CT`):** For cryptographic constant-time verification, `jasmin2ec --model=CT` instruments every branch condition, loop bound, array index, and memory address into an explicit `leakages` trace (`LeakAddr`, `LeakCond`), enabling relational non-interference proofs (`x1 ≡_pub x2 ==> l1 = l2`) in EasyCrypt via `sim` tactics.
- **Automated CT type system (`jasmin-ct`):** Complementing deductive EasyCrypt proofs, Jasmin provides a fast polymorphic information-flow type checker (`public` vs `secret`, plus explicit `#declassify` escape hatches) that rejects secret-dependent branches and secret-dependent memory/array indices automatically.

---

## 5. Relevance to Selûne / Silverfire Assurance Architecture

| Jasmin CCS 2017 Mechanism | Direct Mapping to Selûne (`CAG-01`..`CAG-36` & `L0`–`L3`) |
|---|---|
| `reg u64[4]` + `reg bool cf, of` carry chains | Eliminates `9×29` software limb emulation (`Fe9`) in `libs/crypto_field/` on x86-64 with zero hidden heap allocations (`CAG-02`, `CAG-03`) |
| Explicit stack frames + zero hidden spills | Prevents compiler-introduced secret spills and guarantees predictable disassembly (`CAG-19`, `CAG-24`) |
| Coq-verified compilation (`jasminc`) | Closes the C-compiler gap (`gcc`/`clang` silently introducing branches or breaking CT) at `L2`/`L3` (`CAG-17`, `CAG-18`, `CAG-19`) |
| `jasmin-checksafety` + `jasmin-ct` | Automates memory-bounds and control-flow/address CT gates on x86-64 (`CAG-17`, `CAG-18`), paired with Layer B `BINSEC/Rel` and `dudect` (`CAG-20`) |
| EasyCrypt extraction (`jasmin2ec`) | Connects to Jazzline/CryptoLine (`03-jazzline-ccs2025.md`) for modular 256-bit curve arithmetic verification (`CAG-02`, `CAG-03`, `CAG-34`) |
