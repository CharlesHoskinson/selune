# Why Algebra Makes the Right Skeleton for Cryptographic Software

Cryptographic libraries rarely fail because a programmer mis-typed a single curve formula. They fail at the seams. A nonce gets reused across two messages, or a base-field coordinate gets reduced modulo the scalar order in the wrong place. A malleable high-$S$ signature slips past a consensus rule, an unvalidated point enters projective arithmetic or a signing routine releases output before its custody journal commits. Testing catches individual instances of these failures. Typed algebraic interfaces eliminate whole classes of misuse at compile time, while formal proofs and runtime tests cover the execution boundaries.

## The Central Idea: Turn Mathematical Laws into Program Structure

An algebraic structure is a carrier set paired with operations and the equations those operations obey. Examples are a prime field $\mathbb{F}_p$, an elliptic-curve group $E(\mathbb{F}_p)$, a quotient by a two-element group $X / C_2$ and a substructural monoidal category of single-use resources. When a language supports algebraic data types (`struct` products, `enum` coproducts and opaque wrapper types), those structures stop being comments in a specification PDF. They become the load-bearing skeleton of the codebase.

Every optimization we later perform plugs into that fixed algebraic frame. These range from $9 \times 29$-bit limb arithmetic and Solinas folding to Montgomery reduction, GLV endomorphism splits and 16-worker safe multicore dispatch. Speed changes the representation inside a module. The algebraic interfaces and commuting laws between modules stay invariant.

## Five Bones of Silverfire's Cryptographic Skeleton

### 1. Distinct Prime Fields ($\mathbb{F}_p \neq \mathbb{F}_n$) as Separate Opaque Types

ECDSA operates over two prime fields at once. Point coordinates live in the curve's base field $\mathbb{F}_p$. Private keys, nonces and signature components $(r, s)$ live in the subgroup's scalar field $\mathbb{F}_n$. Because $p \neq n$, lifting a canonical residue modulo $p$ and reducing modulo $n$ is a map of sets, never a group homomorphism. On the toy-field BigInt oracle curve $E(\mathbb{F}_{79})$ of order $n = 67$ (an exhaustive toy oracle distinct from the order-13 subgroup tests over shipped code), adding $78 + 1$ in $\mathbb{F}_{79}$ gives $0$, which maps to $0 \pmod{67}$. Mapping first gives $11 + 1 = 12 \pmod{67}$.

Representing both fields as raw 32-byte arrays invites silent domain confusion. Giving $\mathbb{F}_p$ and $\mathbb{F}_n$ separate opaque MoonBit types (`FpSecp256k1`, `FnSecp256k1`, `FpP256`, `FnP256`) forces the single non-additive crossing $\operatorname{can}_p \bmod n$ to appear at one explicit, auditable boundary. The compiler rejects every accidental mix of coordinates and scalars.

### 2. Curve Points as an Equalizer and Projective Arithmetic as a Commuting Square

The finite affine points of a short Weierstrass curve form an equalizer in $\mathbf{Set}$:

$$E_{\mathrm{aff}}(\mathbb{F}_p) \hookrightarrow \mathbb{F}_p \times \mathbb{F}_p \rightrightarrows \mathbb{F}_p,$$

where the two parallel maps send $(x, y)$ to $y^2$ and $x^3 + ax + b$. The full group adds the point at infinity: $E(\mathbb{F}_p) = E_{\mathrm{aff}}(\mathbb{F}_p) \cup \{\mathcal{O}\}$. The opaque constructors of `AffinePointSecp256k1` and `AffinePointP256` check the curve equation at runtime, so a consumer receives a point of $E_{\mathrm{aff}}(\mathbb{F}_p)$ and not an arbitrary pair of integers. Both curves have cofactor one under their pinned parameters, so every finite point on the curve lies in the prime-order group. The conversion `to_affine` returns `None` for infinity.

Fast constant-time signing cannot afford a modular inversion at every point addition, so execution moves into homogeneous projective coordinates with the complete Renes–Costello–Batina (RCB) formulas. The design contract between the projective engine and the textbook group is one commuting square:

$$\pi \circ \mathrm{RCB\_add} = (+) \circ (\pi \times \pi),$$

where $\pi : \mathcal{C}^{\times} \twoheadrightarrow E(\mathbb{F}_p)$ is projectivization. Lean 4.35.0 proves the component laws of this projective RCB addition and doubling contract in `spec/ecdsa_algebra_proofs.lean`, leaving the square as separate component theorems rather than one combined statement. That Lean file covers projective RCB addition and doubling and does not prove the Jacobian verification fast path. The theorems `rcb_a0_complete_add` (curve $a = 0$, RCB Algorithm 7) and `rcb_am3_complete_add` (curve $a = -3$) hold over any field in which $2 \neq 0$, under the premise `NoTwoTorsion` for the curve coefficients. They prove projective closure `onCurveProj` with the degenerate origin $(0, 0, 0)$ excluded, the identity and inverse laws and agreement with doubling. They also prove agreement with the affine chord and tangent rules unconditionally, deriving $Z \neq 0$ for the output without any circular hypothesis. Alongside the toy-field oracle witnesses over $\mathbb{F}_{67}$ and $\mathbb{F}_{79}$, the Lean file proves primality, no two-torsion, complete RCB addition and doubling and generator membership for the real `secp256k1` and `P-256` primes and curves with zero `sorry` and standard axioms only.

The signing path runs flat `Fe9Secp256k1` and `Fe9P256` copies of the RCB doubling and mixed addition (`secp_rcb_dbl_ct`, `secp_rcb_add_mixed_ct`), and verification runs Jacobian coordinates with GLV and joint wNAF. Exhaustive order-13 subgroup tests over the shipped field and curve code, differential suites and the Wycheproof corpora check those production paths, separate from the toy-field $E(\mathbb{F}_{79})$ BigInt oracle. Separately, the kernel-checked natural-number lemma `secp256k1_fe9_mul_no_u64_overflow` bounds one nine-term schoolbook column sum below $2^{64}$ when each limb is below $2^{30}$. The 51× speedup over the earlier reference field comes from the measured benchmark receipts on those production kernels.

### 3. Products (`struct`) and Coproducts (`enum`) for Fail-Closed Verification

In category theory, a product $A \times B$ carries projections $\pi_1, \pi_2$ and a unique mediating map $\langle f, g \rangle$. A coproduct $A + B$ carries injections $\iota_1, \iota_2$ and forces every consumer to supply handlers $[h_1, h_2]$ for every case. In MoonBit, a `struct` is a product and an `enum` is a coproduct.

A signature is a typed product of two nonzero scalars (`struct Signature`). Verification returns a typed coproduct separating acceptance from exact rejection causes (malformed DER, non-canonical low-$S$, invalid public key, algebraic equation mismatch). It does not hide parser and mathematical errors behind a bare boolean. A MoonBit `match` on the outcome must cover every variant, by name or through a catch-all, on every target (`native`, `wasm`, `wasm-gc` and `js`). The foreign bindings (`C11`, `C++20`, `Rust`, `TypeScript` and `Haskell`) receive the outcome through their own result codes, and that compile-time rule does not reach them.

### 4. Signature Malleability as a Split Quotient Section ($X \twoheadrightarrow Q$)

If $(r, s)$ satisfies the ECDSA verification equation, then $(r, n - s)$ satisfies it too. Valid signature pairs therefore carry a free action of the two-element group $C_2 = \mathbb{Z}/2\mathbb{Z}$ swapping $s$ with $n - s$. Malleability bugs happen when one subsystem treats the raw pair $(r, s)$ as unique while another accepts its twin.

Algebra names the fix precisely. Form the orbit quotient $Q = X / C_2$ with projection $q : X \twoheadrightarrow Q$. Then choose a canonical section $j : Q \hookrightarrow X$ selecting $\min(s, n - s)$ for odd prime $n$. Requiring $q \circ j = \mathrm{id}_Q$ and $j \circ q = \mathrm{normalize\_low\_s}$ turns low-$S$ canonicalization from an ad-hoc bit trick into a provable algebraic invariant. That invariant is shared by Wycheproof, Bitcoin BIP-62 and Cardano CIP-49.

### 5. Custody and Side Effects as a Substructural Monoidal Category

Algebra governs values, and it also governs resource discipline and execution order. Reusing one ephemeral scalar $k$ across two digests $z_1$ and $z_2$ exposes the private key immediately:

$$d \equiv (s_2 z_1 - s_1 z_2) \cdot \bigl(r (s_1 - s_2)\bigr)^{-1} \pmod n.$$

Modeling the signing pipeline inside a substructural Freyd monoidal category assigns private keys and ephemeral nonces linear usage (`1`, without a diagonal copy map $\Delta$). Public transcripts and commitments stay Cartesian (`ω`). Ordered effect rails serialize nonce reservation, native signing, post-sign self-verification against the stored public key, custody journaling and signature release. String-diagram validation in `silverfire_cat` is a typed architecture check over hand-written pipeline graphs, not a security proof. The preset validator flags counterfactual diagrams that copy $k$ or drop a curve tag, while runtime security across adversary wires rests on the custody signer, Quint models and [docs/crypto-assurance/THREAT-MODEL-INTERFACES.md](crypto-assurance/THREAT-MODEL-INTERFACES.md). Two test suites tie the diagram to the signer. The suite `custody_code_parity_wbtest.mbt` reads the signer source and checks its stage order and wire disciplines against the diagram. The native suite `custody_live_execution_native_wbtest.mbt` runs the real signer with a sealed vault and a `FileJournalSink` and checks the observed run against the diagram.

## What the Algebraic Skeleton Does Not Prove

Algebra stops at a sharp line. Commuting squares, equalizers, quotient sections and linear wires guarantee structural and mathematical soundness. They cannot by themselves prove computational hardness assumptions (ECDLP, SHA-256 collision resistance, HMAC-SHA256 PRF), silence microarchitectural timing channels or guard process memory across `fork()`.

Silverfire pairs its algebraic skeleton with a layered verification stack. Lean 4.35.0 checks 58 Silverfire declarations among the 128 declarations audited by `ProofAudit.lean`, 33 in `EcdsaAlgebra` and 25 in `SilverfireFieldBV`, with zero `sorry` and standard axioms only. The native `bv_decide` tactic appears solely in the two negative controls, where it refutes a broken constant-time mask and a widened `Fe9` limb bound by concrete counterexample; `ProofAudit` excludes native `bv_decide` from L3 positive proofs. The checker `moon prove` proves 31 standalone mirror and kernel contract goals in `proofs/crypto` under both the default and machine-integer preludes alongside in-place production kernels in `libs/crypto_proof_kernels/`. The LLVM-IR SMT proofs (`Z3`/`cvc5`) cover pinned C model fixtures at level L2, and `release-manifest.json` pins the SHA-256 digests of the five `production_sources` (`fe9.mbt`, `mont.mbt`, `verify.mbt`, `sign.mbt` and `mbcrypto.c`) alongside those fixtures. An `objdump` inspection on aarch64 finds no secret-dependent branch and no division instruction in the 69 scanned symbols of the timing harness, and an x86_64 audit finds no `div` or `idiv` instruction.

Idle and 16-worker saturated `dudect` runs time the harness operations on aarch64 hardware. Native secrets sit behind `MADV_DONTFORK` plus `PROT_NONE` guard pages. Verify-only workers launched with `posix_spawn`+`exec` deliver safe multicore scaling with zero shared secret state.
