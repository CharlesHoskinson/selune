---
name: halmos
description: Use when writing, narrating, or reviewing mathematical prose, category theory diagrams, cryptographic proofs, ledger transition rules, or companion HTML/SVG exposition cards in the craft of Paul R. Halmos (How to Write Mathematics, 1970). Enforces the 6-Beat Halmos Spiral, Rule Zero for diagrams, a mandatory fresh-context Twin-Agent workflow (halmos-drafter + halmos-editor) capped at 2 cycles, a 15-point Red-Pencil Rubric, and deterministic linting (skills/halmos/lint_mbt in MoonBit repos; scripts/halmos_lint.py in fleet skills). Supports both halmos write and halmos review.
---

# Halmos Mathematical Exposition & Diagram Review

This skill turns Paul R. Halmos's method from *How to Write Mathematics* (1970), *How to Talk Mathematics* (1974), *Naive Set Theory* (1960), *Finite-Dimensional Vector Spaces* (1942), and *A Hilbert Space Problem Book* (1967) into a repeatable writing and review workflow. Every quotation cited by this skill is verified verbatim in `corpus/` (`MANIFEST.sha256`).

Good mathematical writing communicates one exact idea to one real reader. Its tone stays calm and direct; its mathematical content never bends for charm.

---

## 1. Core Halmos Craft Principles

All rules below trace directly to verified primary passages cataloged in [`halmos-style-bible.md`](references/halmos-style-bible.md).

1. **Say something in one sentence.** State the central claim of every section in plain English before any formalism appears. If the thesis cannot fit in one ordinary sentence, the section is not ready to draft.
2. **Speak to one reader.** Name the intended reader and the exact question that reader should be able to answer at the end. Keep that reader's background fixed from the first line to the last.
3. **Write on the Spiral Plan.** Outline roughly, draft ahead until later sections expose flaws in earlier ones, and then rewrite the opening so the path feels forced. In exposition, return to an earlier example once a later concept reveals new structure in it.
4. **Motivate before defining.** Pose a concrete difficulty or small worked example first, introduce the definition to solve it, and follow immediately with both a working instance and a sharp non-example.
5. **Apply the deletion test to notation.** Halmos wrote that the best notation is no notation (`corpus/how-to-write-mathematics-1970.md`, §16). Plan the alphabet once, delete every letter used fewer than three times unless it labels a visible diagram object, and eliminate nested subscript soup.
6. **Keep English grammar in charge.** Never begin a sentence with a symbol, inline math span, or bare identifier token; put a noun in apposition (`The map $f$...`). Keep logical shorthand (`∀`, `∃`, `⇒`, `\forall`, `\exists`, `\implies`) out of running English sentences, separate distinct symbols with words, and punctuate equations as clauses.
7. **Guard exact mathematical diction.** Reserve `iff` for biconditional statements and theorems, never for definitions (write `is called ... if` or `we say ... if`). Use `the` only after uniqueness is proved; use `each` or `every` instead of ambiguous `any`; pair `if` with `then`; separate `contain` ($\in$) from `include` ($\subset$).
8. **State hypotheses out loud and mark the boundary.** Put every hypothesis inside the statement, point out where the proof uses it, and exhibit the smallest counterexample when a hypothesis drops. End every figure or theorem by stating what it does *not* prove, respecting non-upgradable assumptions (`A1`–`A5`) and bounded fixture scope.
9. **Let the argument set the cadence, and stop when done.** Pair short 5–12 word pivots with longer 20–35 word explanatory arcs that carry genuine dependencies. Once the final inference or verified receipt lands, close cleanly (or with $\blacksquare$ on an actual proof) and stop without a recap paragraph.

**Zero-caricature rule:** Never mention Halmos in target prose, never use unverified internet attributions, never add archaic connectives (`whilst`, `whence`, `henceforth`), never stamp $\blacksquare$ onto a non-proof, and never sacrifice a hypothesis for smoother rhythm.

---

## 2. Rule Zero for Diagrams

Every category-theory diagram, cryptographic pipeline, commutative square, or assurance poset card obeys five binding rules detailed in [diagram-exposition-patterns.md](references/diagram-exposition-patterns.md):

1. **The prose works with the picture covered up.** A diagram summarizes an argument the reader earns from the text; it never replaces the argument.
2. **Exact label parity.** Every visible SVG node, wire, box, state rail, equation badge, and counterfactual token appears verbatim in the companion prose at first use.
3. **Reading-order alignment.** Prose walks the diagram in the exact traversal order of `reading_order_outline` (left-to-right for SMC pipelines, top-then-right against down-then-bottom for squares, bottom-to-top or across functor arrows for assurance posets).
4. **Arrow deletion test and honest limits.** Every arrow in the figure must earn a sentence in the prose; if removing an arrow changes no sentence, remove the arrow. Every diagram card follows the **6-Beat Halmos Spiral** (Concrete Stake, Structural Question, Minimal Notation, Guided Reading, Counterexample or Boundary Test, Clean Closure plus what the picture does *not* prove).
5. **Classical `tikz-cd` / Mac Lane forge standard.** Render objects, morphisms, and functors in mathematical serif typography (`STIX Two Text`, `Cambria Math`, `Latin Modern Math`, Georgia) with real Unicode math symbols (`𝔽ₚ`, `𝔽ₙ`, `𝔾₁ ⊗ℤ 𝔾₂`, `∘`, `≠`, `≅`, `η`, `Δ`). Let genuine SVG arrowheads (`↠`, `↪`, `⇒`, dashed `∃! ⇢` unique mediating arrows) replace bracketed ASCII tags. Place algebraic objects directly on the bare canvas in commutative, universal, and functor diagrams with zero SaaS UI rectangles around objects, and seat Frobenius spider dots strictly on the public wire they duplicate.

### Classical `tikz-cd` / Mac Lane Forge Standard & Pre-PNG Release Check

Every algebraic diagram and MoonBit ADT universal figure obeys five additional release rules before PNG export:

1. **Pair MoonBit ADTs with universal properties honestly.** Match `struct` to Product (`×`), `enum` to Coproduct (`+`), refined affine loci to Equalizers (`E_aff(𝔽ₚ)`), and low-$S$ canonicalization to Quotient Sections (`X ↠ Q = X/C₂`). Label exact repository types (`AffinePointSecp256k1`, `ProjectivePointSecp256k1`, `EcdsaVerifyOutcome = 1 + String`) distinctly from schematic shorthand (`Signature { r, s }`, `Sig + Err`), and keep objects (`𝔾₁ ⊗ℤ 𝔾₂`) separate from elements (`H(m) ⊗ g₂`).
2. **Tag exact equation roles and state every premise.** Give each displayed equation its true role (`(β)`, `(η)`, `(Eq)`, or `(Univ)`), never stamping a blanket `(β/η)` legend onto equalizers. State every domain hypothesis explicitly (`s ≠ 0`, `Q = [d]G`, `y² ∘ m = (x³ + ax + b) ∘ m`, distinct invertible `c₁ ≠ c₂` on forking pullbacks), and never claim unproved naturality or reverse runtime transition order.
3. **Drive every surface from one typed equation list.** Generate SVG labels, native MathML, and companion reading guides from the same typed equation records so object roles, schematic flags, law tags, and evidence tiers stay synchronized.
4. **Wrap labels with zero ellipsis and route lanes explicitly.** Wrap long titles, subtitles, and continuation labels onto reserved lines so zero `...` truncation appears at desktop (`960px`) or narrow (`420px`) widths. Keep compact universal panels in reading order at `420px`, separate parallel equalizer and obligation arcs into distinct lanes, and align port order to prevent ambiguous wire crossings.
5. **Pass the pre-PNG algebraist and visual gate.** Before exporting the standalone 2× PNG gallery, Twin B must verify every universal property's hypotheses and proof-to-claim mapping, and visual inspection of Vellum (classic LaTeX paper) and Midnight 2× screenshots at desktop and narrow widths must confirm zero cropped or ellipsized labels.

---

## 3. Mandatory Twin-Agent Workflow (Non-Negotiable)

Single-pass mathematical prose suffers from self-confirmation bias, notation bloat, and silent hypothesis drift. Every `halmos` session runs two strictly separated roles defined in full in [twin-agent-rubric.md](references/twin-agent-rubric.md).

| Role | Agent | Owns | Forbidden |
| --- | --- | --- | --- |
| **Twin A** | `halmos-drafter` | Thesis, 6-Beat Halmos Spiral, concrete example and counterexample, guided diagram narration, `claims.tsv`, `symbols.tsv`, `labels.tsv` | Self-signing `HALMOS_PASS`; fabricating receipts; softening hypotheses; skipping automated lint |
| **Twin B** | `halmos-editor` | Fresh-context review, independent automated lint execution, mandatory `skills/humanizer/SKILL.md` pass on all prose, 15-point Red-Pencil Rubric, surgical redlines (`redpencil.tsv`), `claims.tsv` accuracy audit | Inventing new mathematical claims; weakening hypotheses; changing quantifiers; upgrading evidence tiers; editing on taste outside the rubric |

### Independence and File Handoff (`tokenoptimizer`)

Run Twin B in a strictly independent fresh context, preferring a disjoint model family from the `bounded-audit` roster (or an isolated same-family subagent when only one family is available, recording `pairing_mode` in `rubric.json`). Communicate strictly through files under `/mnt/ai-scratch/halmos-runs/<run-id>/`:

- Twin A hands off `draft.md`, `claims.tsv` (accuracy guard mapping every claim to its source, proof or receipt, and non-upgradable evidence tier), `symbols.tsv` (scoped symbol table), and `labels.tsv` (figure-to-prose label table), after passing the automated linter.
- Twin B independently runs the automated linter and verifies every row of `claims.tsv` against pinned sources. It then runs the in-repo **`skills/humanizer/SKILL.md`** scan on all prose, stripping AI phrasing tells while keeping every claim, hypothesis, quantifier, SVG label token, and evidence tier verbatim. Finally, Twin B grades the **15-point Red-Pencil Rubric** (8 binary hard gates plus 7 graded items out of 14 points) and writes `redpencil.tsv` plus `rubric.json` (recording `humanizer_pass`).
- Any suspected mathematical flaw returns to Twin A as a `QUERY` (`meaning-question`); Twin B never invents mathematics.

### Bounded Convergence (`<= 2` Draft-Edit Cycles Hard Stop)

Every run terminates in at most two draft-edit cycles (`Cycle 1` and `Cycle 2`). Zero Cycle 3 ping-pong is permitted:

1. **Early pass after Cycle 1:** Ship immediately as `HALMOS_PASS` if all 8 binary gates pass, automated lint exits `0`, graded score reaches `>= 11/14` with zero `0` scores, and `claims.tsv` preserves every claim verbatim in strength.
2. **Cycle 2 revision:** Twin A addresses every redline and `QUERY` without adding unrequested sections; automated lint MUST exit `0`. Twin B rechecks Cycle 1 items, verifies `claims.tsv` preservation, and checks for regressions.
3. **Hard stop after Cycle 2:** If all gates pass, ship `HALMOS_PASS`. If only mechanical prose or notation polish remains (zero factual or diagram-truth gate failures), Twin B performs one direct surgical polish preserving every `claims.tsv` row verbatim, confirms lint exit `0`, and ships `HALMOS_PASS_POLISHED`. If any factual, hypothesis, or diagram-truth gate still fails, stop and escalate `HALMOS_BLOCKED_FACTUAL` with verbatim dissent.

### Precedence with `humanizer`, `my-voice`, and `voice-audit`

When mathematical sections live inside a larger essay, report, or site page:

1. Skill `halmos` governs all definitions, theorems, proofs, algebraic examples, and figure narrations, and Twin B runs the in-repo **`skills/humanizer/SKILL.md`** checklist on all prose during every review cycle.
2. Skill `my-voice` governs surrounding narrative framing and owner voice.
3. Neither `skills/humanizer/SKILL.md` nor a closing `voice-audit` pass may alter any sentence backed by a `claims.tsv` row, any hypothesis, any quantifier, any verbatim SVG label token, or any evidence-tier word. Conflicts resolve strictly in order: accuracy, completeness of hypotheses, clarity, natural prose.

---

## 4. Dual Operating Modes (`halmos write` and `halmos review`)

Both modes share the exact same twins, automated linters, 15-point Red-Pencil Rubric, and `<= 2` cycle hard stop.

### Mode 1: `halmos write` (New Exposition or Diagram Cards)

1. Pin the audience, target path, source code or proof receipts, and optional `silverfire.cat.v1` JSON in `manifest.json`.
2. Dispatch **Twin A (`halmos-drafter`)** to draft `cycle-1/draft.md`, `claims.tsv`, `symbols.tsv`, and `labels.tsv`, running the automated linter cleanly before handoff.
3. Dispatch independent **Twin B (`halmos-editor`)** in a fresh context to run the linter, audit `claims.tsv`, and grade the 15-point rubric.
4. Ship immediately on Cycle 1 `HALMOS_PASS`. Otherwise run one final Cycle 2 revision followed by hard-stop resolution.

### Mode 2: `halmos review` (Audit and Tighten Existing Prose)

1. Snapshot the target file into `cycle-0/existing.md` (or `.html`) and pin authoritative sources in `manifest.json`.
2. Dispatch **Twin B (`halmos-editor`) first** (Pass 0) to run the linter, extract `cycle-0/claims.tsv`, and score the 15-point rubric.
3. Return immediately with zero file churn if Pass 0 already satisfies `HALMOS_PASS`.
4. Otherwise dispatch **Twin A (`halmos-drafter`)** for surgical revision preserving existing verified claims and DOM/ARIA structure, returning to Twin B within the strict two-cycle cap.

---

## 5. Automated Linters (Zero Bogus Authenticity Scores)

Automated linters verify mechanical eligibility (`HLM-001` through `HLM-007` or `HLM-008`) and emit structured diagnostics only (`rule_id`, `severity`, `line`, `excerpt`, `detail`). They never emit a numeric authenticity score; motivation, counterexample quality, and mathematical truth belong strictly to Twin B.

- **Pure MoonBit repo linter (`skills/halmos/lint_mbt/`, `hoskinson/halmos_lint@0.3.0`):** Zero Python inside MoonBit repositories; compiles and tests identically across `native`, `wasm`, `wasm-gc`, and `js` with `--deny-warn`. Checks `HLM-001` (symbol-initial sentences), `HLM-002` (prose logic symbols outside display math), `HLM-003` (handwaves with technical exemptions such as `simply connected`), `HLM-004` (caricature and AI slop), `HLM-005` (`iff` inside definitions), `HLM-006` (subscript soup and monotone cadence), and `HLM-007` (`check_diagram_alignment` for verbatim SVG labels).
- **Fleet CLI linter (`~/workflowskills/skills/halmos/scripts/halmos_lint.py`):** Stdlib-only Python CLI installed in `workflowskills` (outside zero-Python MoonBit repos), supporting Markdown, HTML, `--diagram-json <silverfire.cat.v1.json>`, `--json`, and `--self-test`.

---

## 6. Reference Map

- Verified primary precepts, corpus line citations, lexical glossary, and Anti-Caricature Checklist: [`halmos-style-bible.md`](references/halmos-style-bible.md).
- Six-Beat Halmos Spiral, all six Silverfire diagram family templates, HTML/SVG label budgets, and native MathML rules: [diagram-exposition-patterns.md](references/diagram-exposition-patterns.md).
- Copy-paste Twin A and Twin B prompts, `claims.tsv` / `symbols.tsv` / `labels.tsv` / `redpencil.tsv` schemas, 15-point rubric, and 2-cycle hard-stop state machine: [twin-agent-rubric.md](references/twin-agent-rubric.md).
- Verified primary texts and integrity hashes (`sha256sum -c MANIFEST.sha256`): [corpus/README.md](corpus/README.md).
