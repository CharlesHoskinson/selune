# Primary Source 02 — The Last Mile: High-Assurance and High-Speed Cryptographic Implementations (IEEE S&P 2020 / arXiv 2019)

## Bibliographic & Provenance Metadata

- **Title:** The Last Mile: High-Assurance and High-Speed Cryptographic Implementations
- **Authors:** José Bacelar Almeida, Manuel Barbosa, Gilles Barthe, Benjamin Grégoire, Adrien Koutsos, Vincent Laporte, Tiago Oliveira, Pierre-Yves Strub
- **Preprint:** `arXiv:1904.04606v1 [cs.CR]` (9 April 2019) — Published at *2020 IEEE Symposium on Security and Privacy (S&P 2020)*, pp. 965–982, DOI `https://doi.org/10.1109/SP40000.2020.00028`
- **Primary Artifact Verified:** Downloaded cleanly via `curl -fsSL https://arxiv.org/pdf/1904.04606`
  - **PDF SHA-256:** `f7ca3c64981f94779b1030d0498c72fd4c828cca32dd6fd4d5b3ca3b33016324` (`767 KiB`, `1,086` extracted layout lines)

---

## 1. Core Thesis: Going "The Last Mile"

Existing verified C crypto libraries (HACL\*, Fiat-Crypto, VST) either:
1. Compile with unverified optimizing compilers (`gcc`/`clang`), implicitly trusting that optimization preserves functional correctness and constant-time mitigations, or
2. Compile with CompCert, forfeiting hand-tuned vector/carry-chain assembly performance (e.g., `~2×` slower than scalar Jasmin and `~10×` slower than AVX2 Jasmin on ChaCha20 in Section 6, Figure 12).

*The Last Mile* closes this gap by combining:
1. **Extensible Coq-verified Jasmin compiler** driven by **instruction descriptors**, supporting x86-64 scalar + SSE/AVX2 SIMD, sub-word stack-array views, and RIP-relative dynamic `global` constants.
2. **EasyCrypt verification by "game hopping"**: prove a readable reference implementation against a high-level mathematical specification (Hoare logic), then step-by-step prove relational equivalence (`pRHL` / `equiv`) across algebraic, vectorization, memory-layout, and spilling optimizations.
3. **End-to-end constant-time preservation** from Jasmin source programs down to x86-64 assembly.

---

## 2. Instruction Descriptors & Memory Model Refinements

### 2.1 Instruction Descriptors (Section 3.1)
Rather than scattering ISA semantics across every compiler pass and proof, each hardware instruction is specified once via a Coq **instruction descriptor** containing:
- Destination list (implicit registers/flags plus explicit operands, e.g., `#x86_MUL sz` writes `[:: R OF; R CF; R SF; R PF; R ZF; R RDX; R RAX]`),
- Source list (e.g., `[:: R RAX; E sz 0]`),
- Operand types, emitted assembly opcode, well-formedness obligations (discharged by computation), and a local semantic correctness lemma connecting functional source semantics to imperative assembly semantics.
- **Pseudo-instructions** such as `#set0` (compiled to `XOR r, r`) resolve source-level undefined-variable restrictions while emitting zero-cost idioms.

### 2.2 Refined Memory & Stack-Array Semantics (Section 3.2)
- **Dual semantics for partial words:** Source semantics treats sub-64-bit writes cleanly, while compiler semantics models undefined upper bits in 64-bit registers; operators implicitly truncate inputs, allowing sound compilation to `MOV` instructions.
- **Byte-addressable stack arrays (`stack u64[N]`):** At the source level, stack arrays remain disjoint value-typed variables (no aliasing with external memory or other stack arrays), while allowing sub-word views (`s[u8 (int) j]`) for variable-length tail processing (type punning scoped strictly to one array).
- **Dynamic `global` constants:** Local compile-time-known constants (such as SIMD shuffle/rotation masks) are placed in the read-only code segment and addressed RIP-relatively, with deduplication of equal globals.

---

## 3. Constant-Time Preservation: Source to Assembly & Spilling / Register Allocation

### 3.1 Source-Level Constant-Time Verification (Section 4.4)
- Jasmin programs are extracted to EasyCrypt instrumented with a `leakages` trace recording every conditional branch, loop bound, raw memory load/store address (`LeakAddr [to_uint (p + off)]`), and stack-array index (`LeakAddr [idx]`).
- Standard non-interference requires that for all public-equivalent initial states $x_1 \equiv_{\text{pub}} x_2$, the emitted leakage traces coincide: $\ell_1 = \ell_2$.
- EasyCrypt's `sim` tactic performs dependency analysis over identical-control-flow self-compositions, automatically inferring the set of inputs whose equality guarantees leakage equality; checking that all inferred inputs are public discharges CT.

### 3.2 Compiler Preservation of CT, Register Allocation, and Spilling (Sections 3.1, 3.3, 4.4)
- **Explicit spilling as a security boundary:** Because Jasmin's register allocator **refuses to insert implicit spills** (failing compilation if registers are exhausted), all register-to-stack spills appear explicitly in the source program (`stack` variables) and are therefore already visible to the source-level leakage model and `sim` equivalence proofs (Section 4.4 notes `sim` directly proves spilling does not alter control flow or secret-dependent addresses).
- **Register allocation & stack-slot assignment:** Every stack variable maps to a statically fixed `RSP + const` offset, and register allocation preserves control flow and memory access addresses deterministically.
- **Honest Formal Status of CT Preservation (Explicitly Checked Against Paper & Current Compiler):**
  - In *The Last Mile* (Section 2, p. 4 / line 339 of `arXiv:1904.04606`), the authors state candidly: *"Almeida et al. [1] informally argue that the Jasmin compiler preserves mitigations against timing attacks in the constant-time model. This informal claim has been reinforced by a formal proof that many optimization passes preserve such mitigations [Barthe et al. 2019/POPL 2020], although the connection between these two works has not been established yet."*
  - Consistent with this, `formosa-libjade/docs/assurance.md` (checked Nov 2026) explicitly confirms that while **semantic preservation** is machine-checked in Rocq/Coq for the live compiler, **constant-time preservation is not machine-checked for the current production compiler version**.
  - **Consequence for Selûne:** Jasmin dramatically reduces compiler-induced CT hazards compared to `gcc`/`clang` (zero silent branches, zero silent spills, explicit flags), **and** we still enforce independent Layer B binary verification (`BINSEC/Rel`, `objdump` zero-division/zero-branch audits) plus Layer C `dudect` (`CAG-18`, `CAG-19`, `CAG-20`).

---

## 4. Trusted Computing Base (TCB) Boundaries

From Sections 3.3, 4.2, and 4.3 of *The Last Mile* (cross-checked with `formosa-libjade/docs/assurance.md`):

| Component | Verification Status | TCB Inclusion |
|---|---|---|
| Coq compiler middle/back-end passes (lowering, stack/reg alloc, linearization, asm gen) | Machine-checked in Coq (semantic preservation) | Outside TCB (modulo Coq kernel + OCaml extraction) |
| Coq kernel & OCaml extraction / runtime | Standard proof-assistant kernel | Inside TCB |
| Jasmin front-end parser, type-checker, and assembly pretty-printer | Unverified OCaml | Inside TCB |
| External assembler (`as`/`clang`) and linker (`ld`) | Unverified system toolchain | Inside TCB |
| Static safety checker (`jasmin-checksafety`, Apron/PPL) | Unverified OCaml abstract interpreter | Inside TCB (unless safety is proved in EasyCrypt) |
| EasyCrypt logic, `jasmin2ec` extractor, and `eclib` (`JWord`/`JModel_*`) | Axiomatic embedding (not Coq-certified equivalence) | Inside TCB (soundness requires source safety) |
| Target x86-64 / ARMv8-A ISA semantics vs real silicon | Formalized against vendor manuals (and differential silicon test on ARMv8-A) | Inside TCB (hardware timing/microarchitecture = `A4`) |
| C ABI `.h` declarations & calling wrappers | Hand-audited C headers | Inside TCB (covered in Selûne by `CBMC` + FFI tests) |

---

## 5. Benchmarks & Multi-Limb Verification Takeaways

- **Case studies:** ChaCha20 (scalar & AVX2), Poly1305 (26-bit/64-bit delayed-carry multi-limb scalar & AVX2), and Gimli (SSE).
- **Performance (Intel i7-6500U Skylake, SUPERCOP 20190110):**
  - Vectorized Jasmin ChaCha20 matches OpenSSL AVX2 and beats CompCert-compiled HACL\* by `~10×` (scalar Jasmin beats CompCert HACL\* by `~2×`).
  - Vectorized Jasmin Poly1305 outperforms OpenSSL and Vale-verified Poly1305 across message lengths.
- **Multi-limb verification lesson:** EasyCrypt's generic word/limb range library handles addition and schoolbook multiplication well, while prime-specific modular reduction (e.g., `2^130 - 5`, `2^255 - 19`, `secp256k1`, `P-256`) requires specialized algebraic reasoning — directly motivating **Jazzline** (`03-jazzline-ccs2025.md`).
