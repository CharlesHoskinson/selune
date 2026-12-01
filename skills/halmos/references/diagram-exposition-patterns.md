# Halmos Diagram Exposition Patterns for Category Theory & Cryptography

This reference defines the division of labor between SVG figures and prose, the 6-Beat Halmos Spiral, worked templates for all six Silverfire diagram families (`silverfire.cat.v1`), hard SVG label budgets grounded in `layout_svg_json.mbt`, and zero-CDN native MathML card rules.

---

## 1. Rule Zero and Surface Division of Labor

Rule Zero governs every illustrated mathematical explanation: **the prose must work with the picture covered up.** The SVG shows structure at a glance; the companion HTML card carries the spoken argument, worked arithmetic, and exact receipt boundaries.

| Surface | Job | Forbidden |
| --- | --- | --- |
| **SVG figure** | Show topology, wire multiplicity (`1`, `≤1`, `ω`), visibility (lock or `[DECLASS]`), state-rail order, and 2-cell status (`=`, `≠`, `?`). | Sentences, proof justifications, full canonical type tag strings, unreferenced symbols. |
| **Companion HTML card** | Deliver the 6-Beat Halmos Spiral in clear mathematical English, exact native MathML equations, concrete counterexample arithmetic, and pinned theorem or receipt IDs. | Repeating the visual inventory verbatim, decorative jargon, cheerleading closers. |
| **Inspector `<details>` drawer** | Expose machine-generated `reading_order_outline`, `semantic_digest`, and canonical schema metadata for auditability and screen readers. | Mixing editorial commentary into machine-generated IR lines. |

Every card respects five orthogonal axes without turning into a glossary:

- **Doctrine** specifies what algebra is legal on the canvas (linear resource wiring, `Set`, $\mathbb{Z}$-modules, or state transitions).
- **Multiplicity** (`One`, `AtMostOne`, `AtLeastOne`, `Many`) stays independent of **Visibility** (`Secret` versus `Public`): a long-lived key is secret and reusable, whereas an ephemeral nonce $k$ is secret and one-use.
- **Box class** (`Pure`, `Causal`, `Effectful(rails)`) determines which boxes commute with copy or discard spiders and which stay pinned to shared state rails.
- **Three-state 2-cells** separate proved equality (`=`, Primary teal), proved non-commutativity (`≠`, Tertiary amethyst — never error rose), and unproven claims (`?`, Warning amber).
- **Segregated counterfactuals** live outside the accepted semantic digest and appear in Error rose strictly to demonstrate a rejected edit.

---

## 2. The 6-Beat Halmos Spiral

Every diagram card walks the same six beats in order. Cut any phrase that fails to sharpen what the reader understands.

1. **Beat 1 — Concrete Stake (1–2 sentences, 15–35 words):** Name the real cryptographic or ledger hazard in plain English before any category-theory term (`functor`, `monoidal`, `quotient`, `poset`, `tensor`) appears.
2. **Beat 2 — Structural Question (1–2 sentences, 15–35 words):** Pose the exact path-equality, linearity, or boundary question that this figure isolates.
3. **Beat 3 — Minimal Notation (30–65 words):** Introduce only the objects, wires, rails, or arrows visible on the figure, using the exact SVG label tokens verbatim at first use. Delete any letter never used again in Beats 4–6.
4. **Beat 4 — Guided Reading (55–110 words):** Walk the figure in the exact order of `reading_order_outline`. Read string diagrams left to right while naming shared state rails; trace squares along both the upper-right and down-bottom routes before naming the 2-cell symbol (`=`, `≠`, or `?`); read assurance posets and functors up to each barred assumption wall.
5. **Beat 5 — Concrete Counterexample / Boundary Test (35–80 words):** Drop one hypothesis and evaluate an explicit concrete input by hand, or trigger the card's exact rejected validator code (`IllegalCopy`, `ErasedTag`, `CharacteristicMismatch`, `InvalidBilinearDomain`, `UnlicensedCycle`, `IllegalDiscard`, `BoundaryViolation`, `StatusMonotonicityViolation`).
6. **Beat 6 — Clean Closure & Limits (1–2 sentences, 15–35 words):** Cite the exact verified theorem, model check, or receipt ID, state in one plain sentence what the figure does *not* prove (such as assumptions `A1`–`A5` or unsupported targets), and stop.

---

## 3. Worked Templates for All Six Silverfire Diagram Families

### Family 1: Substructural SMC String Diagrams with State Rails

- **Presets:** `ecdsa-smc-custody`, `schnorr-sigma-fork`, `conway-ledger-sts`.
- **Doctrine:** `SubstructuralFreydSMC` separating `Pure`, `Causal`, and `Effectful(rails)` boxes with explicit `[DECLASS]` boundaries.
- **Family rule:** Distinguish `Causal` boxes (`derive_k`, `commit_r`, `H_FS`) from `Pure` boxes (causal maps discard cleanly, yet they do not commute with copying), and always name the shared state rail preventing two effectful boxes from swapping.

#### Worked Exposition (`ecdsa-smc-custody`)

> Reuse one ephemeral nonce $k$ across two messages, or sign on P-256 with a key bound to secp256k1, and ECDSA collapses into key recovery or cross-curve confusion. How does the signing pipeline make nonce duplication, silent curve-tag stripping, and journal-after-release reordering structurally unrepresentable?

> Two wires enter on the left: the secret one-use token `KeyUse:secp256k1` (multiplicity `1`, locked) and the public `Transcript` (multiplicity `≤1`). Eight boxes run left to right while four ordered state rails along the bottom lane (`nonce_journal`, `native_hsm`, `stored_authenticated_q`, `custody_journal`) serialize effectful stages. Only `sign_core` carries a `[DECLASS]` boundary.

> Follow the wires from left to right. Pure stages `authorize` and `bind_transcript` verify policy and hash the message without touching state. Stage `reserve` locks a fresh `Nonce` on `nonce_journal` before causal stage `derive_k` produces `EphemeralK`. Inside `sign_core` on `native_hsm`, the nonce `EphemeralK` is consumed once and declassified into a public candidate signature. Stage `self_verify` checks that candidate against `stored_authenticated_q`, stage `record` commits the outcome on `custody_journal`, and stage `release` shares `native_hsm` with `sign_core` so release can never slide ahead of signing or recording.

> Triggering fault `illegal-copy-k` attaches a copy gate $\Delta$ to the linear wire `EphemeralK`; the validator rejects it with `IllegalCopy`, blocking private-key recovery $d = (s_2 z_1 - s_1 z_2) / (r (s_1 - s_2))$. Triggering `erased-curve-tag` strips the curve tag toward P-256 and fails closed with `ErasedTag`.

> This pipeline lifts directly from `protocol_vocab::ecdsa_pipeline` (`ECDSA-015` through `ECDSA-019`) and matches the Quint model check over the 6-tuple custody store (`ECDSA-022`). Hardware side-channel leakage and assumptions `A1`–`A5` remain outside this wiring claim.

- **Sibling anchors:** In `schnorr-sigma-fork`, contrast Cartesian public wires `R` and `c` (which copy cleanly through `Delta_R` and `Delta_c`) against linear secret `r` (`illegal-copy-r` triggers `IllegalCopy`, blocking $x = (z_1 - z_2)/(c_1 - c_2)$). In `conway-ledger-sts`, contrast linear `TxBody` and `Fee/Collateral` against Cartesian `Slot/PParams` across rails `utxo_rail`, `cert_rail`, and `gov_rail` (`unlicensed-gov-cycle` triggers `UnlicensedCycle`; `phase2-collateral-only` triggers `IllegalDiscard`).

---

### Family 2: Projective Refinement & Commuting Verification Squares

- **Presets:** `ecdsa-projective-rcb` (left square, $L_3$) and `ecdsa-verify-lows` (left square, $L_1$).
- **Doctrine:** Commutative diagram in `Set` or `Ab` with Primary teal `=` 2-cell.
- **Family rule:** Trace both composite routes explicitly and state the algebraic identity witnessing equality (for `ecdsa-verify-lows`, show $[u_1]G + [u_2]Q = [z/s]G + [r/s]([d]G) = [(z + r d)/s]G = [k]G$).

#### Worked Exposition (`ecdsa-projective-rcb`, Left Square — $L_3$)

> Textbook affine elliptic-curve addition branches on infinity, doubling, and inverse pairs, and it pays a field inversion at every step. One missed branch introduces either a timing side channel or a wrong point. Does the branch-free Renes–Costello–Batina projective formula (`RCB Alg 7/4 add`) always project to the exact affine group sum on $E(\mathbb{F}_p)$?

> Let $C^\times(\mathbb{F}_p)$ denote the set of valid projective triples representing curve points, let $E(\mathbb{F}_p)$ denote the elliptic-curve group, and write $\pi : C^\times(\mathbb{F}_p) \twoheadrightarrow E(\mathbb{F}_p)$ for the projection sending $(X : Y : Z)$ to $(X / Z, Y / Z)$ or to the identity $\mathcal{O}$ when $Z = 0$.

> Start at the top-left corner $C^\times \times C^\times$ with two admissible representatives $P$ and $Q$. Taking the upper-right route runs `RCB Alg 7/4 add` upstairs and applies $\pi$ once to the result. Taking the down-bottom route applies $\pi \times \pi$ first and adds the affine points via `elliptic +`. The Primary teal `=` badge inside the square records the identity $\pi(\mathrm{RCB\_add}(P, Q)) = \pi(P) + \pi(Q)$ downstairs, where distinct projective triples can represent the same affine point.

> Replace `RCB Alg 7/4 add` with standard affine-chord formulas lacking a doubling branch: on $(P, P)$ the denominator $x_2 - x_1$ vanishes and breaks the square on the diagonal. On `ecdsa-verify-lows`, fault `broken-verify-path` attempts to feed scalar pairs into the wrong codomain and fails statically with `BrokenPathComposition`.

> Lean 4 proves this refinement unconditionally (`L3:rcb_a0_complete_add`, `ECDSA-023`), backed by four-target MoonBit differential checks. Constant-time execution on native hardware is verified separately by `ECDSA-CT`, not by this square.

---

### Family 3: Non-Commuting Witnesses & Forgetful Set-Map Crossings

- **Preset:** `ecdsa-projective-rcb` (right square: $\mathbb{F}_{79} \to \mathbb{F}_{67}$ in `Set`).
- **Doctrine:** Forgetful `SetMap` in `Set` with an accepted **Tertiary amethyst `≠`** 2-cell (a proved mathematical theorem, never an error badge).

#### Worked Exposition (`ecdsa-projective-rcb`, Right Square)

> Every ECDSA verifier handles two distinct prime fields: curve coordinates live modulo $p$, while scalars live modulo the subgroup order $n$. Treat the conversion $r = x \bmod n$ as a field homomorphism, and algebraic laws break across the boundary. Does reducing canonical representatives modulo $n$ respect addition?

> Work on the concrete prime pair $\mathbb{F}_{79}$ and $\mathbb{F}_{67}$ viewed in `Set`. Write $+_{79}$ and $+_{67}$ for their additions, and write `can_p then mod n` for the set map that takes the least nonnegative representative in $\{0, \dots, 78\}$ and reduces it modulo $67$.

> Start at $\mathbb{F}_{79} \times \mathbb{F}_{79}$. Walking right then down adds in $\mathbb{F}_{79}$ first and reduces the sum modulo $67$. Walking down then right reduces each input modulo $67$ first and adds in $\mathbb{F}_{67}$. Between the two routes sits an Amethyst `≠` badge marking a proved failure to commute.

> Evaluate both routes on the witness pair $(78, 1)$. Along the upper route, $78 + 1 \equiv 0 \pmod{79}$, which maps to $0$ in $\mathbb{F}_{67}$. Along the lower route, $78 \equiv 11 \pmod{67}$ and $11 + 1 = 12 \pmod{67}$. Because $0$ and $12$ differ modulo $67$, the square cannot commute. Triggering fault `fake-field-hom` relabels `can_p then mod n` as a `Homomorphism`, and the validator rejects it statically with `CharacteristicMismatch`.

> Nominal field separation (`FpSecp256k1` versus `FnSecp256k1`) and validator guards (`CharacteristicMismatch`, `ContradictoryWitness`) enforce this boundary at compile time. Custody isolation and hardware timing remain outside this figure.

---

### Family 4: Group Quotients & Canonical Sections

- **Preset:** `ecdsa-verify-lows` (right diagram: $C_2$ malleability quotient and `StrictLowS` section, $L_2$).
- **Doctrine:** Quotient epimorphism $q : X \twoheadrightarrow X / C_2$ paired with section $j : X / C_2 \hookrightarrow X$.
- **Family rule:** Keep the two compositions strictly distinct: $q \circ j = \mathrm{id}$ on $X / C_2$ proves $j$ is a section, whereas $j \circ q = \mathrm{normalize\_low\_s}$ is an idempotent projection rather than the identity on $X$.

#### Worked Exposition (`ecdsa-verify-lows`, Right Diagram — $L_2$)

> Given a valid ECDSA signature $(r, s)$ for an odd subgroup order $n$, any observer can replace $s$ with $n - s$ to forge a second valid signature on the same message without the private key. How does the `StrictLowS` policy pick one canonical representative per orbit while leaving verification sound?

> Let $X$ denote the set of valid signature pairs $(r, s)$ with $0 < s < n$, and let the two-element group $C_2$ act on $X$ by sending $(r, s)$ to $(r, n - s)$. Write $q : X \twoheadrightarrow X / C_2$ for the quotient map taking each pair to its two-element orbit, and write $j : X / C_2 \hookrightarrow X$ for the `StrictLowS` section choosing the member with $s \le (n - 1) / 2$.

> Trace the two commuting triangles in Primary teal. Starting in the quotient $X / C_2$, choosing the smaller scalar with $j$ and taking its orbit with $q$ returns the same class, so $q \circ j = \mathrm{id}$ on $X / C_2$. Starting in $X$, taking the orbit with $q$ and lifting with $j$ executes `normalize_low_s`, producing the unique low-$S$ representative in that orbit so $j \circ q = \mathrm{normalize\_low\_s}$ is idempotent.

> Test a high-$S$ signature $(r, s)$ with $s > (n - 1) / 2$. Replacing $s$ with $n - s$ negates the reconstructed point $[k]G$ to $-[k]G$, flipping its $y$-coordinate while preserving $r$. Both pairs occupy one $C_2$-orbit, so $j \circ q$ does not equal $\mathrm{id}_X$ on high-$S$ inputs, and a strict verifier rejects $(r, s)$ while accepting $(r, n - s)$.

> Lean 4 proves both $q \circ j = \mathrm{id}$ on $X / C_2$ and $j \circ q = \mathrm{normalize\_low\_s}$ (`L2:ecdsa_malleability_equiv`). This quotient removes $C_2$ sign-flip malleability only; DER encoding strictness is enforced by a separate parser proof.

---

### Family 5: Bilinear Multi-Arrows & Tensor Domains

- **Preset:** `bls-bilinear-pairing`.
- **Doctrine:** $\mathbb{Z}$-modules (`Mod(Z)`), with pairing $e : \mathbb{G}_1 \otimes_{\mathbb{Z}} \mathbb{G}_2 \to \mathbb{G}_T$ typed strictly on the tensor product (never as a group homomorphism on $\mathbb{G}_1 \times \mathbb{G}_2$). Pairs a Primary `=` face with an honest Amber `?` face.

#### Worked Exposition (`bls-bilinear-pairing`)

> BLS12-381 compresses thousands of validator signatures into one group element, yet naive aggregation without Proof-of-Possession lets a rogue key cancel every honest validator key. Why must the pairing $e$ take the tensor product $\mathbb{G}_1 \otimes_{\mathbb{Z}} \mathbb{G}_2$ as its domain, and why does the aggregation face stay marked `?` until a possession proof is attached?

> Work in `Mod(Z)` with abelian groups $\mathbb{G}_1$ (signatures), $\mathbb{G}_2$ (keys with generator $g_2$), and $\mathbb{G}_T$ (target). Form the tensor object $A = \mathbb{G}_1 \otimes_{\mathbb{Z}} \mathbb{G}_2$ at the diagram corners with induced homomorphism $\tilde{e} : A \to \mathbb{G}_T$. Fix a message hash $H(m)$ in $\mathbb{G}_1$ and secret scalar $\mathrm{sk}$, giving signature $\sigma = [\mathrm{sk}]H(m)$ and public key $\mathrm{pk} = [\mathrm{sk}]g_2$.

> Evaluate the left square on the pure-tensor element $H(m) \otimes_{\mathbb{Z}} g_2$ in $A$. Moving down applies `[sk] ⊗ id` to produce $\sigma \otimes_{\mathbb{Z}} g_2$ and evaluates $\tilde{e}$ at $(\sigma, g_2)$. Moving right applies `id ⊗ [sk]` to produce $H(m) \otimes_{\mathbb{Z}} \mathrm{pk}$ and evaluates $\tilde{e}$ at $(H(m), \mathrm{pk})$. Bilinearity equates both routes to $e(H(m), g_2)^{\mathrm{sk}}$, justifying the Primary `=` face. Proof-of-Possession acts as a separate key-admission predicate rather than a natural transformation, so aggregate verification stays marked `?` until possession checks discharge rogue-key risk.

> Drop Proof-of-Possession: an attacker picks $\alpha$ and registers $\mathrm{pk}^* = [\alpha]g_2 - \mathrm{pk}_{\text{honest}}$, so the combined key collapses to $[\alpha]g_2$ and $\sigma^* = [\alpha]H(m)$ verifies without the victim's key. Drop non-degeneracy, and a constant pairing accepts every signature. Triggering `invalid-grp-product-bilinear` types $e$ as a homomorphism on $\mathbb{G}_1 \times \mathbb{G}_2$, where homomorphisms add rather than multiply scalar factors; the validator rejects it statically with `InvalidBilinearDomain`.

> Single-signature verification commutes by `BLS-BILIN-VERIFY`, and `InvalidBilinearDomain` rules out mis-typed product pairings. Aggregate unforgeability remains `Unknown (?)` until `η_PoP` or distinct-message discipline is discharged alongside pairing-group hardness assumptions.

---

### Family 6: Monotone Assurance Posets, Functors & Barred Evidence Walls

- **Presets:** `ecdsa-assurance-lanes` and `conway-ratify-functor`.
- **Doctrine:** Monotone poset `Unsupported < NonUpgradable < Tested < ModelChecked < Proved` satisfying $\sigma(c) \le \bigwedge_{p \in \mathrm{prem}(c)} \sigma(p)$, or structure-preserving functors between `StateTransition` categories bounded by hatched Amber walls (`NonUpgradableBoundary`, `UnsupportedTarget`).

#### Worked Exposition (`ecdsa-assurance-lanes`)

> Machine-checked curve arithmetic loses credibility the moment a report quietly upgrades ECDLP hardness or an unverified JavaScript runtime into a proved claim. What algebraic law prevents any dependency chain from inflating a weaker evidence tier into a stronger one?

> Map every obligation into the ordered poset `Unsupported < NonUpgradable < Tested < ModelChecked < Proved`. Five active verification lanes sit above the hatched Amber walls: `Lean4` (`ECDSA-023`), `MoonProve` (`ECDSA-021`), `Quint` (`ECDSA-022`), `MultiOracle` (`ECDSA-024`), and `NativeCT` (`ECDSA-CT`). Below the walls sit two barred regions: hardness assumptions `A1..A5` (`NonUpgradable`) and out-of-scope targets `ECDSA-019` (`Unsupported`: `wasm`, `wasm-gc`, and `js` signing plus GC zeroization).

> Read across the five lanes from kernel proofs to empirical controls. Lanes `ECDSA-023` and `ECDSA-021` reach `Proved`; lane `ECDSA-022` reaches `ModelChecked`; lanes `ECDSA-024` and `ECDSA-CT` remain honestly `Tested`. No valid dependency arrow crosses the hatched walls isolating `A1..A5` or `ECDSA-019`, preserving $\sigma(c) \le \bigwedge \sigma(p)$ everywhere.

> Triggering `cross-assumption-wall` attempts an entailment arrow out of `A1..A5` and fails closed with `BoundaryViolation`. Triggering `violate-poset-monotonicity` labels a conclusion `Proved` from a `NonUpgradable` premise and fails with `StatusMonotonicityViolation`.

> Both `libs/silverfire_cat` and `openspec/changes/selune-ecdsa/obligations.mars` enforce this monotone poset identically. Assumptions `A1`–`A5` and targets in `ECDSA-019` remain explicitly outside the proved boundary.

- **Companion anchor (`conway-ratify-functor`):** Display a conservation square stating exact balance premises from `spec/cardano_conway_proofs.lean`, and claim a natural transformation `η : Enact ⇒ Oblig` only after supplying typed source and target functors plus a proof for every generator. Mark concrete repo types (`GovActionState`, `EnactState`) separately from schematic placeholders (`GovQueue`, `LovelaceDelta`). When depicting execution pipelines (`conway-ledger-sts`), match live runtime order (`CERTS → GOV → UTXOW` on `Phase2Valid`, skipping `CERTS` and `GOV` on `Phase2Invalid`).

---

## 4. HTML & SVG Label Budgets and Native MathML Rules

Exact integer widths in `libs/silverfire_cat/layout_svg_json.mbt` scale directly with character counts (`max(195, max(label_chars * 9 + 40, sublabel_chars * 8 + 40))` px for SMC boxes; `max(28, text_chars * 7 + 16)` px for pills). Enforce these hard limits so viewports stay clean on desktop and mobile widths:

| SVG Element | Max Chars | Rule | Moves to HTML Card |
| --- | --- | --- | --- |
| **Figure `<text>` title** | `<= 52` | Concise noun phrase plus theorem tag (`L1`, `L2`, `L3`). | Full stake narrative (Beats 1–2). |
| **Figure `<text>` subtitle** | `<= 88` | One invariant equation (`π ∘ RCB_add = (+) ∘ (π × π)`). | Qualifications and caveats. |
| **SMC box label** | `<= 20` | Short verb or operator (`sign_core`, `derive_k`, `H_FS(R, m)`). | Spec clause explanation. |
| **SMC box sublabel** | `<= 26` | Renderer class and rail (`Eff:native_hsm [DECLASS]`). | Interchange-blocking rationale. |
| **Wire / arrow pill** | `<= 18` | Bare symbol or short map (`k`, `KeyUse`, `[sk] ⊗ id`, `q (mod C₂)`). | Full canonical tag strings. |
| **Object node label** | `<= 22` | Clean object (`C× × C×`, `𝔽₇₉`, `X / C₂`, `𝔾₁ ⊗_ℤ 𝔾₂`). | Membership predicates. |
| **2-cell face badge** | `<= 10` | `=` + tag (`= L1`), Amethyst `≠` + witness, or `?`. | Full counterexample arithmetic (Beat 5). |
| **State-rail lane label** | `<= 24` | Exact rail name (`nonce_journal`, `utxo_rail`). | Concurrency ordering argument. |
| **Counterfactual badge** | `<= 44` | Fault code + trigger (`[IllegalCopy] Δ on Linear k`). | Exploit formula in Beat 5. |

### Zero-CDN HTML, Accessibility, and Color Honesty Rules

1. **Zero `innerHTML` and zero CDNs:** Construct HTML cards and native MathML Core (`http://www.w3.org/1998/Math/MathML`) strictly through `document.createElement`, `document.createElementNS`, and `textContent`. Use at most one block `<math display="block">` equation per card.
2. **Accessible SVG metadata:** Every SVG uses real `<text>` nodes normalized via `math_unicode`, plus `<title>` and `<desc>` matching the caption and full calculation in reading order so the figure reads cleanly with images hidden or colors stripped.
3. **Color semantics (Midnight & Vellum):** Primary teal (`#38E8C6` / `#08665E`) marks proved `=`; Tertiary amethyst (`#B79CFF` / `#6324C9`) marks evidenced `≠`; Warning amber (`#FBBF24` / `#8A3B0B`) marks `?`, `A1..A5`, and `Unsupported`; Error rose (`#FF758F` / `#AD1237`) is reserved exclusively for rejected counterfactual overlays.
4. **Canonical IR tag hygiene:** Full canonical tag strings (`role:custody_native,curve:secp256k1,...`) live exclusively inside the collapsible `<details>` inspector and `semantic_digest`, never on visible pills or in Beats 1–6.

---

## 5. Classical `tikz-cd` / Mac Lane Forge Standard & Pre-PNG Gate

Algebraic diagrams must read like a printed Mac Lane or Hartshorne page rather than a boxed web flowchart. Apply these five layout and precision laws across every preset and standalone export.

### 5.1 Bare-Canvas Typography & Arrowheads

- **Serif mathematics on open canvas:** Set all objects, morphisms, and equations in `STIX Two Text`, `Cambria Math`, `Latin Modern Math`, or Georgia with real Unicode subscripts and operators (`𝔽ₚ`, `𝔽ₙ`, `𝔾₁ ⊗ℤ 𝔾₂`, `∘`, `≠`, `≅`, `η`, `Δ`).
- **Zero SaaS boxes around algebraic objects:** Commutative squares, universal constructions, and functor diagrams place object text directly on the bare canvas. Reserve boxed stages strictly for SMC operational pipelines and barred evidence maps.
- **Genuine SVG arrowheads:** Draw double heads (`↠`) for epimorphisms and quotients, hooked tails (`↪`) for monomorphisms and sections, double shafts (`⇒`) for 2-cells, and dashed unique mediators (`∃! ⇢`) for universal factorizations.

### 5.2 MoonBit ADTs Paired with Universal Properties

Every universal diagram distinguishes **exact repository types** from **schematic shorthand** and **objects** from **elements**:

| Universal Construction | MoonBit ADT | Exact Repo Types vs. Schematic Shorthand | Required Law Roles & Premises |
| --- | --- | --- | --- |
| **Product (`A × B`)** | `struct` | Schematic `Signature { r : Fn, s : Fn }`; concrete curve-specific `RawSigned*` records include nonzero wrappers and retry metadata, while `RawEcdsaSignature` holds two `Bytes` fields. | `(β)`: `π₁ ∘ ⟨f, g⟩ = f`, `π₂ ∘ ⟨f, g⟩ = g`; `(η)`: `⟨π₁, π₂⟩ = id`. |
| **Coproduct (`A + B`)** | `enum` | Concrete `EcdsaVerifyOutcome` has `Valid` (unit) and `Invalid(String)`, so its exact shape is `1 + String`; label `Sig + Err` explicitly as schematic. | `(β)`: `[h₁, h₂] ∘ ι₁ = h₁`, `[h₁, h₂] ∘ ι₂ = h₂`; `(η)`: `[ι₁, ι₂] = id`. |
| **Equalizer (`E_aff(𝔽ₚ) ↪ 𝔽ₚ × 𝔽ₚ ⇉ 𝔽ₚ`)** | Refined affine locus | Concrete finite affine types are `AffinePointSecp256k1` and `AffinePointP256`; the full elliptic-curve group `E(𝔽ₚ)` includes the point at infinity. | `(Eq)`: `y² ∘ e = (x³ + ax + b) ∘ e`; `(Univ)`: premise `y² ∘ m = (x³ + ax + b) ∘ m` implies unique `u` with `e ∘ u = m`. Never stamp `(β/η)` on equalizers. |
| **Quotient Section (`X ↠ Q = X/C₂`)** | Low-$S$ canonicalizer | Schematic `RawSig` and `LowSSig`; domain is verified nonzero scalar pairs at a fixed verification context (`s ≠ 0`, `Q = [d]G`). | `(Eq)` section laws: `q ∘ j = id_Q` and `j ∘ q = norm_s`. |
| **Forking Pullback (Schnorr)** | Transcript pair | Pullback over commitment `R` contains all accepting pairs, including equal-challenge diagonals; extraction holds on the distinct-challenge subset with invertible `c₁ - c₂`. | State `c₁ ≠ c₂` invertible explicitly on the extractor domain; keep a self-paired transcript as witness to the missing diagonal. |

### 5.3 Single-Source Equations, Wrapping & Routing

1. **Single-source typed equation list:** Drive SVG equation blocks, native MathML `<math>`, and companion reading guides from the same typed records so every surface carries matching object roles, schematic markers, law roles (`(β)`, `(η)`, `(Eq)`, `(Univ)`), and evidence status.
2. **Zero-ellipsis line wrapping:** Remove character-budget `...` truncation from panel headers, subtitles, and continuation chips by wrapping long labels onto reserved lines.
3. **Narrow-viewport reading order (`420px`):** Keep compact product, coproduct, and equalizer panels intact with their equations directly underneath instead of detaching `Z` mediators into separate lists.
4. **Explicit lane and port routing:** Place parallel equalizer polynomials and Ratify obligation arcs on separated lanes with shared endpoints, and align port order at challenge and response boxes so wire crossings never resemble junctions.

### 5.4 Mandatory Pre-PNG Release Check

Do not regenerate or publish the standalone 2× PNG gallery until both gates pass in full:

1. **Algebraist verification (Twin B):** Confirm every universal property states all required premises, distinguishes exact types from schematic shorthand and objects from elements, matches live runtime execution order, and cites only genuinely proved theorems.
2. **Dual-theme visual inspection:** Capture and inspect Vellum (classic LaTeX paper) and Midnight 2× screenshots at both desktop (`960px`) and narrow (`420px`) widths, verifying zero cropped labels, zero `...` ellipses, and clean lane routing before exporting standalone PNGs.
