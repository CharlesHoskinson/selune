# Why Algebra Makes the Right Skeleton for Cryptographic Software

Cryptographic libraries rarely fail because a programmer mis-typed a single curve formula. They fail at the seams. A nonce gets reused across two messages, or a base-field coordinate gets reduced modulo the scalar order in the wrong place. A malleable high-$S$ signature slips past a consensus rule, an unvalidated point enters projective arithmetic or a signing routine releases output before its custody journal commits. Testing catches individual instances of these failures. Algebra eliminates whole classes of them before arithmetic ever runs.

## The Central Idea: Turn Mathematical Laws into Program Structure

An algebraic structure is a carrier set paired with operations and the equations those operations obey: a prime field $\mathbb{F}_p$, an elliptic-curve group $E(\mathbb{F}_p)$, a quotient by a two-element group $X / C_2$, a substructural monoidal category of single-use resources. When a language supports algebraic data types (`struct` products, `enum` coproducts and opaque wrapper types), those structures stop being comments in a specification PDF. They become the load-bearing skeleton of the codebase.

Every optimization we later perform, from $9 \times 29$-bit limb arithmetic and Solinas folding to Montgomery reduction, GLV endomorphism splits and 16-worker safe multicore dispatch, plugs into that fixed algebraic frame. Speed changes the representation inside a module. The algebraic interfaces and commuting laws between modules stay invariant.

## Five Bones of Silverfire's Cryptographic Skeleton

### 1. Distinct Prime Fields ($\mathbb{F}_p \neq \mathbb{F}_n$) as Separate Opaque Types

ECDSA operates over two prime fields at once: the curve's base field $\mathbb{F}_p$ (where point coordinates live) and the subgroup's scalar field $\mathbb{F}_n$ (where private keys, nonces and signature components $(r, s)$ live). Because $p \neq n$, lifting a canonical residue modulo $p$ and reducing modulo $n$ is a map of sets, never a group homomorphism. On the small verification curve $E(\mathbb{F}_{79})$ of order $n = 67$, adding $78 + 1$ in $\mathbb{F}_{79}$ gives $0$, which maps to $0 \pmod{67}$; mapping first gives $11 + 1 = 12 \pmod{67}$.

Representing both fields as raw 32-byte arrays invites silent domain confusion. Giving $\mathbb{F}_p$ and $\mathbb{F}_n$ separate opaque MoonBit types (`FpSecp256k1`, `FnSecp256k1`, `FpP256`, `FnP256`) forces the single non-additive crossing $\operatorname{can}_p \bmod n$ to appear at one explicit, auditable boundary. The compiler rejects every accidental mix of coordinates and scalars.

### 2. Curve Points as an Equalizer and Projective Arithmetic as a Commuting Square

Valid affine points on a short Weierstrass curve form an equalizer in $\mathbf{Set}$:

$$E(\mathbb{F}_p) \hookrightarrow \mathbb{F}_p \times \mathbb{F}_p \rightrightarrows \mathbb{F}_p,$$

where the two parallel maps send $(x, y)$ to $y^2$ and $x^3 + ax + b$. An opaque `AffinePoint` constructor checks the curve equation and subgroup membership once at the boundary, so every downstream consumer receives an element of $E(\mathbb{F}_p)$ rather than an arbitrary pair of integers.

Fast constant-time signing and verification cannot afford modular inversions at every point addition, so execution moves into homogeneous projective coordinates (`ProjPoint`) using complete Renes–Costello–Batina formulas. Algebra states the exact correctness contract between the fast engine and the textbook group in one commuting square:

$$\pi \circ \mathrm{RCB\_add} = (+) \circ (\pi \times \pi),$$

where $\pi : \mathcal{C}^{\times} \twoheadrightarrow E(\mathbb{F}_p)$ is projectivization. Because that square is proved in Lean 4 and our $9 \times 29$-bit limb bounds are discharged by `bv_decide`, we can swap in 51× faster field kernels without reopening the high-level group proof.

### 3. Products (`struct`) and Coproducts (`enum`) for Fail-Closed Verification

In category theory, a product $A \times B$ carries projections $\pi_1, \pi_2$ and a unique mediating map $\langle f, g \rangle$, while a coproduct $A + B$ carries injections $\iota_1, \iota_2$ and forces every consumer to supply handlers $[h_1, h_2]$ for every case. In MoonBit, a `struct` is a product and an `enum` is a coproduct.

A signature is a typed product of two nonzero scalars (`struct Signature`). Verification returns a typed coproduct separating acceptance from exact rejection causes (malformed DER, non-canonical low-$S$, invalid public key, algebraic equation mismatch) rather than hiding parser and mathematical errors behind a bare boolean. Pattern matching enforces exhaustive handling across every target (`native`, `wasm`, `wasm-gc` and `js`) and every foreign binding (`C11`, `C++20`, `Rust`, `TypeScript` and `Haskell`).

### 4. Signature Malleability as a Split Quotient Section ($X \twoheadrightarrow Q$)

If $(r, s)$ satisfies the ECDSA verification equation, then $(r, n - s)$ satisfies it too. Valid signature pairs therefore carry a free action of the two-element group $C_2 = \mathbb{Z}/2\mathbb{Z}$ swapping $s$ with $n - s$. Malleability bugs happen when one subsystem treats the raw pair $(r, s)$ as unique while another accepts its twin.

Algebra names the fix precisely: form the orbit quotient $Q = X / C_2$ with projection $q : X \twoheadrightarrow Q$, and choose a canonical section $j : Q \hookrightarrow X$ selecting $\min(s, n - s)$ for odd prime $n$. Requiring $q \circ j = \mathrm{id}_Q$ and $j \circ q = \mathrm{normalize\_low\_s}$ turns low-$S$ canonicalization from an ad-hoc bit trick into a provable algebraic invariant shared by Wycheproof, Bitcoin BIP-62 and Cardano CIP-49.

### 5. Custody and Side Effects as a Substructural Monoidal Category

Algebra governs values, and it also governs resource discipline and execution order. Reusing one ephemeral scalar $k$ across two digests $z_1$ and $z_2$ exposes the private key immediately:

$$d \equiv (s_2 z_1 - s_1 z_2) \cdot \bigl(r (s_1 - s_2)\bigr)^{-1} \pmod n.$$

Modeling the signing pipeline inside a substructural Freyd monoidal category assigns private keys and ephemeral nonces linear usage (`1`, without a diagonal copy map $\Delta$), while public transcripts and commitments stay Cartesian (`ω`). Ordered effect rails serialize nonce reservation, native signing, post-sign self-verification against the stored public key, custody journaling and signature release. Attempting to copy $k$ or drop a curve tag fails the categorical validator before any execution runs.

## What the Algebraic Skeleton Does Not Prove

Honest cryptography draws a sharp line where algebra stops. Commuting squares, equalizers, quotient sections and linear wires guarantee structural and mathematical soundness, yet they cannot by themselves prove computational hardness assumptions (ECDLP, SHA-256 collision resistance, HMAC-SHA256 PRF), silence microarchitectural timing channels or guard process memory across `fork()`.

That is why Silverfire pairs its algebraic skeleton with an impassable **Evidence Wall** and a layered verification stack. Lean 4 `bv_decide` and `moon prove` discharge exact bitvector and modular identities, while LLVM-IR SMT (`Z3`/`cvc5`) and dual-architecture `objdump` checks forbid secret-dependent branches and division instructions. Idle and 16-worker saturated `dudect` runs test real hardware timing, `MADV_DONTFORK` plus `PROT_NONE` guard pages protect native secrets and `posix_spawn`+`exec` verify-only workers deliver safe multicore scaling with zero shared secret state. Algebra gives the cryptography its bones; formal implementation proofs and physical isolation give it its armor.
