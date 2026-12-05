# Primary Source 03 — Jazzline: Composable CryptoLine Functional Correctness Proofs for Jasmin Programs (ACM CCS 2025)

## Bibliographic & Provenance Metadata

- **Title:** Jazzline: Composable CryptoLine Functional Correctness Proofs for Jasmin Programs
- **Authors:** José Bacelar Almeida, Manuel Barbosa, Gilles Barthe, Lionel Blatter, Gustavo Delerue, João Diogo Duarte, Benjamin Grégoire, Tiago Oliveira, Miguel Quaresma, Pierre-Yves Strub, Ming-Hsien Tsai, Bow-Yaw Wang, Bo-Yin Yang
- **Venue:** Proceedings of the 2025 ACM SIGSAC Conference on Computer and Communications Security (CCS '25), Taipei, Taiwan, October 13–17, 2025, pp. 1409–1423
- **DOI:** `https://doi.org/10.1145/3719027.3744814`
- **Primary Artifact Verified:**
  - Author PDF downloaded cleanly via `curl -fsSL https://mquaresma.dev/assets/jazzline.pdf`
  - **PDF SHA-256:** `7d846e955ae6d6079bad984811321d52a57f04dcd84360fa35d5081f1dffe432` (`1,086` extracted layout lines)
  - Implementation branch: `https://github.com/MQuaresma/jasmin/tree/cryptoline-mc` (HEAD commit `f76165c0851a6197186796d6df98dc574737e5bb`, 2025-05-29) and early prototype `https://github.com/MQuaresma/jazzline`
  - Upstream CryptoLine engine: `https://github.com/fmlab-iis/cryptoline` (Singular CAS + Boolector/Bitwuzla SMT)

---

## 1. Problem Statement: Scaling Verification of Low-Level Multi-Limb Arithmetic

- **EasyCrypt strengths & limits:** EasyCrypt excels at high-level compositional protocol proofs (e.g., X-Wing hybrid KEM combining SHAKE-256, X25519, and ML-KEM) and bit-level/relational reasoning, but proving heavily optimized architecture-specific leaf arithmetic (`4×64` `MULX`/`ADCX`/`ADOX` field multiplication/squaring/reduction or AVX2 NTT) interactively in EasyCrypt is labor-intensive and hard to amortize across architectures.
- **CryptoLine strengths & limits:** CryptoLine automatically verifies straight-line, SSA multi-precision assembly via a dual backend:
  - **Range predicates (bitvector SMT solvers, e.g., Bitwuzla/Boolector):** overflow freedom, carry bit bounds (`carry = 0@1`), limb range bounds.
  - **Algebraic predicates (Computer Algebra System, e.g., Singular Gröbner-basis ideal membership):** exact polynomial/modular congruences (`eqmod (limbs 64 [r8, r9, r10, r11]) (a * a) (2^255 - 19)`).
  - *Classic limitation:* Traditional CryptoLine proofs start from an unverified `.gas` debugger trace rewritten by hand-crafted scripts, are self-contained (not composable into larger protocol proofs), and rely on human inspection to validate `assume` bridges between range `assert`s and algebraic `assume`s.
- **Jazzline's breakthrough:** Extends the Jasmin language and Coq-verified compiler with certified trace-preserving simplification into CryptoLine AND automatic extraction of the CryptoLine proof semantics into composable EasyCrypt Hoare lemmas—yielding the first formally verified implementation of the **X-Wing** hybrid KEM (ML-KEM + X25519 + SHAKE-256).

---

## 2. Annotated Jasmin & Trace-Preserving Certified Compilation

### 2.1 Source-Level Annotations (Section 3)
Jasmin functions and statements are extended with:
- Function contracts: `requires { ... }` and `ensures { ... }`, tagged with prover intent (`#[prover=smt]` for bitvector range predicates, `#[prover=cas]` for integer/polynomial algebraic predicates).
- Inline ghost annotations: `#[kind=Assert, prover=smt] assert (e);` and `#[kind=Assume, prover=cas] assert (e);`.
- Higher-order integer fold operators (`\all`, `\sum`) and abstract predicates (`u64i`, `u16i`, `b2i`, `eqmod_int`, `eqmod`, `mon`, `mon0`) that carry no runtime code-generation semantics.

### 2.2 Certified Simplification Pipeline & Trace Theorems (Section 4)
Jazzline adds a dedicated **CryptoLine compilation pipeline** inside Jasmin that unrolls `for` loops, removes branches, expands arrays into scalar SSA variables, propagates constants/global tables, and partially evaluates big operators (`\sum`, `\all`) into straight-line SSA Jasmin (`T(c)`). Programs with dynamic memory aliasing or unresolved array indices are rejected.

The Coq operational semantics is enriched with an annotation trace $t$ (list of `(Assert|Assume, bool)` pairs), with caller/callee contract duality at call boundaries (caller asserts callee pre / assumes post; callee assumes pre / asserts post):
- **Theorem 1 (Preserving Trace):** $\forall \sigma, s, t.\; (c, \sigma) \Downarrow^* (s, t) \implies \exists s'.\; (T(c), \sigma) \Downarrow^* (s', t)$.
- **Theorem 2 (Trace Reflection for Safe Programs):** Because Jasmin semantics is deterministic, for safe programs $T(c)$ reflects source traces: $(T(c), \sigma) \Downarrow^* (s, t) \implies \exists s'.\; (c, \sigma) \Downarrow^* (s', t)$.
- **Theorem 3 (Complete Validity Splitting):** Defining sub-trace validity $\mathrm{valid}(t)_k$ (all kind-$k$ annotations hold up to the first failing annotation of another kind), $\mathrm{valid}(t)_{\text{assert}} \land \mathrm{valid}(t)_{\text{assume}} \implies \mathrm{valid}(t)$.
- **Theorem 4 & Theorem 5 (Composable Total Correctness Soundness):** If:
  1. $c$ is safe,
  2. $\{T(P)\}\, T(c)\, \{T(Q)\}_{\text{assert}}$ (discharged automatically by **CryptoLine** via Theorem 6), and
  3. $\{P\}\, c\, \{Q\}_{\text{assume}}$ (discharged in **EasyCrypt**, machine-checking the range-to-algebraic `assume` cuts!),
  then total correctness $[P]\, c\, [Q]$ holds on the source Jasmin program $c$.

---

## 3. Jasmin -> CryptoLine Extraction & Algebraic + Range Composition

### 3.1 Modular Pretty-Printing (Section 6)
A lightweight pretty-printer $\mathcal{P}$ translates simplified SSA Jasmin into `.cl` CryptoLine scripts in either **unsigned** or **signed** mode:
- **Modular calls without full inlining:** A subroutine call `r = g(a)` is pretty-printed as `assert(P(pre(g))); assume(P(post(g)))`, enabling compositional verification across a call tree where each leaf function is verified once (Theorem 6 proves soundness by lexicographical induction over the acyclic call graph).
- **Exact instruction modeling:** Default lowering preserves exact wraparound carry bits (e.g., `adds NONE@uint1 g_135@uint64 g_130@uint64 j_131@uint64`), while optional modifiers emit overflow-checked `add` when carry-freedom is provable.

### 3.2 How 256-Bit Elliptic-Curve Field Operations Are Verified (Section 8.1, Figure 9)
Jazzline's flagship elliptic-curve benchmark verifies BOTH a reference and an optimized `4×64` `MULX`/`ADCX`/`ADOX` **X25519** (`F_{2^{255}-19}`) implementation in Jasmin:

```jasmin
// Leaf helper __mul4_c1 bridges SMT range facts into CAS algebraic equations:
( hi, lo ) = #MULX ( f, g[0] );
of, h[1]   = #ADOX ( h[1], lo, of );
cf, h[2]   = #ADCX ( h[2], hi, cf );
...
#[kind=Assert, prover=smt] assert (!cf);
#[kind=Assume, prover=cas] assert (b2i(cf) == 0);
#[kind=Assert, prover=smt] assert (!of);
#[kind=Assume, prover=cas] assert (b2i(of) == 0);
```

And the outer field multiplication contract (`__mul4_rsr`):
```jasmin
ensures #[prover=cas] {
  eqmod (
    \sum (ii \in 0:4) (pow(2, 64*ii) * u64i(result.0[ii])),
    \sum (ii \in 0:4) (pow(2, 64*ii) * u64i(fs[ii])) *
    \sum (ii \in 0:4) (pow(2, 64*ii) * u64i(g[ii])),
    single((pow(2, 255)) - 19)
  )
}
```
1. **CryptoLine SMT (`Bitwuzla`/`Boolector`)** proves `!cf` and `!of` at every row end (no carry leak) and bitvector safety.
2. **CryptoLine CAS (`Singular`)** uses the assumed `b2i(cf) == 0`, `b2i(of) == 0` polynomial cuts to prove exact modular congruence over $\mathbb{Z} / (2^{255}-19)\mathbb{Z}$ across the entire 4×64 `MULX`/`ADCX`/`ADOX` schoolbook + reduction pipeline.
3. **EasyCrypt trace extraction (Section 7)** emits:
   - An admitted `_assert` lemma witnessing CryptoLine's discharge,
   - An `_assume` proof obligation cleanly discharging the trivial implication `(!cf) ==> (b2i(cf) == 0)` (eliminating the manual-inspection gap of standalone CryptoLine!), and
   - A synthesized total-correctness Hoare lemma (`hoare [M.__mul4_rsr : inzpRep4 fs = _f /\ inzpRep4 g = _g ==> inzpRep4 res = _f * _g]`) composed directly into the Montgomery-ladder X25519 and X-Wing proofs.
4. **Case-split composition for canonical reduction:** For modular reduction across input ranges (e.g., $[0, 2^{255}-19)$ vs $[2^{255}-19, 2^{256})$), Jazzline runs CryptoLine per range case and composes the resulting Hoare lemmas in EasyCrypt to cover the full domain.

### 3.3 Vectorized Extension (Section 8.2)
Jazzline also verifies the AVX2 ML-KEM-768 NTT by typing 256-bit registers as CryptoLine scalar vectors (`%v` via `u256_as_16u16` unpacking) and factoring Barrett reduction / permutation leaves out to EasyCrypt via relational `equiv` contracts.

---

## 4. TCB & Direct Application to Selûne (`secp256k1` & `P-256`)

- **Jazzline TCB:** CryptoLine (`cv`, Singular CAS, SMT solver), the simplified-Jasmin-to-CryptoLine pretty-printer $\mathcal{P}$, the small EasyCrypt semantic bridge (`u64i`, `eqmod_int`, `eqmod`), and Jasmin's standard Coq/EasyCrypt TCB. Notably, **all loop unrolling, array expansion, and constant propagation before `.cl` emission are Coq-certified**, removing manual `.gas` script bugs.
- **Direct Selûne Mapping:**
  - Selûne's `libs/formal_bridge/` (`selune.formal-bridge.v1`, `L2` `implementation-verified(cryptoline)`) ALREADY defines a CryptoLine lane (`Singular` + `Bitwuzla`) for 256-bit field arithmetic (`CAG-02`, `CAG-03`).
  - For our planned **4×64 `secp256k1` Solinas** (`p = 2^256 - 2^32 - 977`) and **4×64 `P-256` Montgomery** (`p = 2^256 - 2^224 + 2^192 + 2^96 - 1`, `R = 2^256`) Jasmin kernels on `x86-64`, Jazzline's exact `Assert(smt) -> Assume(cas)` carry-clearing pattern provides a direct blueprint:
    - Prove `cf == 0 && of == 0` at every `MULX`/`ADCX`/`ADOX` row boundary via SMT,
    - Prove `eqmod (limbs 64 [r0..r3]) (a * b * R^-1) p_256` (or `a * b mod p_secp`) via Singular Gröbner bases,
    - Compose per-range canonicalization proofs for final conditional subtraction (`[0, 2p) -> [0, p)`),
    - Record live SHA-256 `code_pin` receipts with seeded-bug positive controls (`L2` closure; never mislabeled as `L3` Lean kernel proof because Singular/Bitwuzla sit inside the `L2` TCB).
- **Important Caveat:** Jazzline's certified annotation branch currently lives in `MQuaresma/jasmin` (`cryptoline-mc`, based on 2025 Jasmin) rather than upstream `jasmin-lang/jasmin` `v2026.09.0` (though `v2026.09.0` *did* upstream PR #1392 and PR #1417 adding `requires`/`ensures` and `assert` safety expressions!). Until upstream merges full `.cl` extraction, Selûne can run `cv` (CryptoLine) directly on compiled Jasmin assembly or use `MQuaresma/jasmin` for annotation-driven extraction on x86-64.
