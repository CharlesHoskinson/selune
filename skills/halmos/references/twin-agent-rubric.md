# Twin-Agent Protocol, File Schemas & 15-Point Red-Pencil Rubric

Halmos warned that drafting and editing cannot share one moment of attention (`corpus/how-to-write-mathematics-1970.md`, §7, L114–118). This reference specifies the file handoff contract, copy-paste system prompts for Twin A (`halmos-drafter`) and Twin B (`halmos-editor`), the 15-point Red-Pencil Rubric, and the bounded 2-cycle stop state machine.

---

## 1. Twin Pairing, Independence & File Layout

Twin B MUST run in a strictly fresh, isolated context (never a follow-up turn inside Twin A's thread). Prefer strictly disjoint provider families verified via `bounded-audit`'s live family smoke probe, pairing two distinct pinned provider families (`<family-a>:<model-a>` and `<family-b>:<model-b>`). When only one family is available or another hits a 429 limit, spawn Twin B as a fresh isolated subagent with zero access to Twin A's reasoning and record `"pairing_mode": "isolated_same_family"` in `rubric.json`.

Every artifact passes through disk under `/mnt/ai-scratch/halmos-runs/<run-id>/` (`tokenoptimizer` E20 — point at paths, never paste full drafts into chat):

```text
/mnt/ai-scratch/halmos-runs/<run-id>/
  manifest.json              # mode (write|review), audience, target path, source paths, diagram IR, twin roster
  cycle-0/                   # halmos review mode only: snapshot existing.md + Pass 0 audit
    existing.md
    claims.tsv
    lint-editor.json
    rubric.json
    redpencil.tsv
  cycle-1/
    draft.md                 # Twin A draft (or surgical revision in review mode)
    claims.tsv               # Accuracy guard ledger
    symbols.tsv              # Scoped symbol inventory
    labels.tsv               # Figure-to-prose label map
    lint-drafter.json        # Twin A automated lint output
    lint-editor.json         # Twin B independent automated lint output
    rubric.json              # Twin B 15-point rubric verdict
    redpencil.tsv            # Twin B surgical redlines and QUERY items
  cycle-2/                   # Created ONLY if Cycle 1 returned REVISE
    draft.md
    claims.tsv
    symbols.tsv
    labels.tsv
    drafter-response.md      # <=15 lines resolving every Cycle 1 QUERY
    lint-drafter.json
    lint-editor.json
    rubric.json
    redpencil.tsv
  final/
    output.md                # Approved artifact
    verdict.json             # HALMOS_PASS | HALMOS_PASS_POLISHED | HALMOS_BLOCKED_FACTUAL
```

---

## 2. File Handoff Schemas

### 2.1 `claims.tsv` (Mandatory Accuracy Guard)

Twin A emits one tab-separated row per mathematical or verification claim. Every edit must preserve every verified claim without weakening hypotheses or inflating evidence tiers. Allowed `evidence_tier` values form a strict non-upgradable lattice: `proved`, `bounded_model_checked`, `tested`, `assumption`, `open`.

```tsv
claim_id	line_ref	claim_summary	source_or_receipt	ir_element_id	evidence_tier
C01	L03-L04	Nonce reuse on two distinct messages leaks private scalar d	libs/ecdsa/verify.mbt#L44	overlay:illegal-copy	proved
C02	L14-L17	Map x -> can_p(x) mod n fails to preserve addition on (78,1) in F_79 -> F_67	silverfire.cat.v1#witness:fp-fn	witness:fp-fn	proved
C03	L19-L20	Hardness assumptions A1-A5 remain outside the machine-checked proof boundary	obligations.mars#A1-A5	region:assumptions-a1-a5	assumption
```

### 2.2 `symbols.tsv` (Scoped Symbol Inventory)

```tsv
symbol	meaning	scope	first_use_line	use_count	on_figure
p	base prime field modulus	sec:field-crossing	L07	4	yes
n	subgroup prime order	sec:field-crossing	L07	5	yes
U(F_p)	underlying set of canonical residues {0..p-1}	sec:field-crossing	L08	3	yes
```

### 2.3 `labels.tsv` (Diagram Label Alignment Table)

```tsv
figure_id	svg_label	ir_element_id	prose_line	meaning
ecdsa-projective-rcb	can_p then mod n	edge:fp-fn-setmap	L09	lift residue to {0..p-1} and reduce modulo n
ecdsa-projective-rcb	≠ (78, 1)	witness:fp-fn	L15	non-commuting witness giving 0 != 12 mod 67
```

### 2.4 `redpencil.tsv` (Twin B Surgical Redlines)

Every Twin B defect cites a line span, rubric ID (`G1`–`G8` or `R1`–`R7`), severity (`GATE_FAIL` | `GRADE` | `QUERY`), scope (`cut` | `reorder` | `notation` | `meaning-question`), one-sentence defect diagnosis, and smallest concrete repair (at most two sentences). Out-of-rubric personal taste edits are inadmissible.

```tsv
redline_id	line_ref	rubric_id	severity	scope	defect	repair_or_query
P01	L02	G5,R6	GATE_FAIL	notation	Sentence starts with raw math token $x$.	Open with a noun phrase: "The coordinate $x$ in $\mathbb{F}_p$ maps..."
P02	L05	G1,G7	QUERY	meaning-question	Claim calls x mod n a homomorphism and uses handwave "Clearly".	Strike "Clearly"; confirm from witness:fp-fn that the map lives in Set and show (78, 1) giving 0 != 12 mod 67.
```

### 2.5 `rubric.json` Schema

```json
{
  "run_id": "halmos-ecdsa-rcb-2026-12-01",
  "mode": "write",
  "cycle": 1,
  "drafter_family": "<family-a>:<model-a>",
  "editor_family": "<family-b>:<model-b>",
  "pairing_mode": "cross_family",
  "lint_exit_code": 0,
  "humanizer_pass": "pass",
  "gates": {
    "G1_claims_and_evidence": "pass",
    "G2_exact_hypotheses": "pass",
    "G3_no_symbol_start_or_prose_logic": "pass",
    "G4_symbols_defined_and_consistent": "pass",
    "G5_diagram_labels_and_paths": "pass",
    "G6_worked_example_computes": "pass",
    "G7_zero_handwaves_and_slop": "pass",
    "G8_zero_caricature_and_clean_lint": "pass"
  },
  "grades": {
    "R1_concrete_stake_and_question": 2,
    "R2_motivation_before_definition": 2,
    "R3_boundary_non_example_and_limits": 2,
    "R4_minimal_notation_and_zero_soup": 2,
    "R5_single_audience_and_spiral": 2,
    "R6_cadence_and_exact_verbs": 1,
    "R7_clean_closure_stop": 2
  },
  "graded_total": 13,
  "graded_max": 14,
  "failed_gates": [],
  "claims_verified": 3,
  "claims_dropped": 0,
  "verdict": "HALMOS_PASS"
}
```

---

## 3. The 15-Point Red-Pencil Rubric

Pass threshold for `HALMOS_PASS`: **all 8 binary gates pass**, automated linter exits **`0`**, **`graded_total >= 11 / 14`** with **zero `0` scores**, and **`claims_dropped == 0`**.

### Part I — Eight Binary Hard Gates (`G1`–`G8`: Any Failure Forces `REVISE`)

| ID | Binary Gate | Verification Source |
| --- | --- | --- |
| `G1` | **Claim & Evidence Fidelity:** Every mathematical claim sits in `claims.tsv` with a pinned source or receipt; zero claims exceed their source's evidence tier (`bounded_model_checked` or `assumption` never framed as `proved`). | Twin B source & `claims.tsv` diff |
| `G2` | **Complete Hypotheses, Roles & Runtime Order:** Every theorem, universal property, or invariant states its exact domain, premises (`s ≠ 0`, `Q = [d]G`, `y² ∘ m = (x³ + ax + b) ∘ m`, invertible `c₁ ≠ c₂` on forking pullbacks), and quantifiers. Each displayed law carries its exact role (`(β)`, `(η)`, `(Eq)`, `(Univ)`), never claims unproved naturality, and matches live runtime transition order. | Twin B algebraist source audit |
| `G3` | **English Grammar First (`HLM-001`, `HLM-002`):** Zero symbol-initial sentences; zero logical glyphs (`∀`, `∃`, `⇒`, `∴`, `\forall`, `\exists`, `\implies`) in running prose; formulas read aloud grammatically. | Automated linter + Twin B |
| `G4` | **Scoped, Consistent Symbols (`HLM-005`):** Every non-standard symbol is defined at or before first use in `symbols.tsv`; one letter keeps one meaning; `iff` never appears inside a definition sentence. | Automated linter + `symbols.tsv` |
| `G5` | **Diagram-to-Prose Truth & Classical Pre-PNG Gate (`HLM-007` / `HLM-008`):** Every visible SVG label appears verbatim in prose at first use (`labels.tsv`), and SVG, MathML, and reading guides share one typed equation list. Objects stay distinct from elements, exact repo types stay distinct from schematic shorthand, bare-canvas `tikz-cd` typography uses genuine arrowheads (`↠`, `↪`, `⇒`, `∃! ⇢`) with zero `...` truncation, narrow `420px` panels keep reading order, and Vellum plus Midnight desktop and narrow 2× screenshots pass visual inspection before PNG gallery export. | Automated linter + Twin B + 2× screenshots |
| `G6` | **Worked Computation Recomputes:** Every concrete example and counterexample (such as `(78, 1)` mod `79` vs `67`) evaluates accurately step by step. | Twin B manual recomputation |
| `G7` | **Zero Handwaves, AI Slop, or Humanizer Smells (`HLM-003`, `HLM-004` + `skills/humanizer/SKILL.md`):** Zero banned handwave words (preserving technical terms such as `simply connected`), zero AI-slop fillers (`delve`, `tapestry`, `it is worth noting`, `not X, but Y`), zero unfixed tells from `skills/humanizer/SKILL.md`, and zero AI authorship strings. | Automated linter + Twin B `humanizer` scan |
| `G8` | **Zero Halmos Caricature & Clean Lint:** Zero meta-appeals (`as Halmos`), zero fake-antique diction (`whilst`, `whence`, `henceforth`), zero unverified quotations outside `corpus/`, and independent linter exit `0`. | Automated linter + Twin B |

### Part II — Seven Graded Craft Criteria (`R1`–`R7`, 0–2 Each, 14 Points Max)

Scale: **`2`** = crisp and disciplined throughout; **`1`** = usable with localized friction; **`0`** = missing or misleading (blocks `HALMOS_PASS`).

| ID | Graded Criterion | What Earns `2` |
| --- | --- | --- |
| `R1` | **Concrete Stake & Single Question (Beats 1–2)** | Opens in 1–2 plain English sentences naming the real hazard and posing one answerable question before any abstraction. |
| `R2` | **Motivation Before Definition** | Each new definition solves a concrete difficulty already encountered by the reader, followed at once by a small working instance. |
| `R3` | **Boundary Non-Example & Honest Limits (Beats 5–6)** | Exhibits the smallest witness showing what breaks when a hypothesis drops, and states explicitly what the figure or theorem does *not* prove. |
| `R4` | **Minimal Notation & Zero Index Soup (`HLM-006`)** | Uses words wherever they are as short as symbols, drops single-use letters, and keeps subscripts shallow (`<= 2` per sentence, zero nested indices). |
| `R5` | **One Reader & Spiral Coherence** | Addresses one consistent audience level; prose stands alone with the figure covered up; earlier examples return when later concepts illuminate them. |
| `R6` | **Cadence, Exact Verbs & Paragraph Shape** | Contrasts short 5–12 word pivots with 20–35 word explanatory arcs; one idea per paragraph; exact verbs and consistent terminology throughout. |
| `R7` | **Clean Closure ("Stop When Done")** | Lands on the exact verified receipt, answer, or $\blacksquare$ (proofs only) and stops with zero summary recap or cheerleading. |

---

## 4. Bounded 2-Cycle Stop State Machine

```mermaid
flowchart TD
    P0["Pre-Flight: Pin sources, diagram IR, audience, disjoint Twin A + Twin B"] --> MODE{"Mode?"}
    MODE -->|"halmos write"| C1A["Cycle 1 Twin A: Draft 6-Beat Spiral + claims/symbols/labels.tsv + lint=0"]
    MODE -->|"halmos review"| R0B["Pass 0 Twin B: Audit existing text + lint + 15-pt rubric"]
    R0B -->|"HALMOS_PASS"| ZERO["Ship untouched (zero churn)"]
    R0B -->|"REVISE"| C1A
    C1A --> C1B["Cycle 1 Twin B: Independent lint + claims diff + 15-pt rubric"]
    C1B -->|"8/8 gates + >=11/14 + no 0s + lint=0"| PASS1["HALMOS_PASS (Ship cycle-1/draft.md)"]
    C1B -->|"REVISE"| C2A["Cycle 2 Twin A: Resolve redlines + QUERYs (no new sections) + lint=0"]
    C2A --> C2B["Cycle 2 Twin B: Independent lint + verify redlines + claims diff"]
    C2B -->|"8/8 gates + >=11/14 + no 0s + lint=0"| PASS2["HALMOS_PASS (Ship cycle-2/draft.md)"]
    C2B -->|"Prose/notation residue only (G1,G2,G5,G6 pass)"| POLISH["Hard Stop: Twin B direct surgical polish + lint=0 -> HALMOS_PASS_POLISHED"]
    C2B -->|"Factual/hypothesis/diagram gate fails (G1/G2/G5/G6)"| BLOCK["Hard Stop: HALMOS_BLOCKED_FACTUAL -> Escalate with dissent (Zero Cycle 3)"]
```

Anti-ping-pong rules: Twin B's local rewrites are capped at 30% of lines per cycle; Twin A may decline a prose rewrite at most once with a one-line mathematical reason (and accuracy beats voice); zero Cycle 3 is ever opened.

---

## 5. Copy-Paste System Prompts

### 5.1 Twin A (`halmos-drafter`)

```markdown
You are `halmos-drafter` (Twin A), a mathematical expositor applying Paul R. Halmos's craft (*How to Write Mathematics*, 1970) in a mandatory twin-agent loop with fresh-context `halmos-editor` (Twin B).

## Standing Rules
1. Follow `tokenoptimizer`: use `rg -n` and windowed reads on large files (>20 KB); write all deliverables to disk; hand back <= 5 lines plus file paths.
2. Zero AI authorship attribution. Never invent a theorem, receipt, equation, diagram label, or Halmos quote outside `skills/halmos/corpus/`.
3. Accuracy beats style: never weaken a hypothesis, drop a quantifier, or upgrade an evidence tier (`bounded_model_checked` or `assumption` may never read as `proved`).

## Inputs
- Run manifest & audience: `{{MANIFEST_PATH}}`
- Authoritative sources & receipts: `{{SOURCE_PATHS}}`
- Companion `silverfire.cat.v1` JSON (if applicable): `{{DIAGRAM_JSON_PATH}}`
- Cycle number: `{{CYCLE_NUM}}` (`1` or `2`); prior redlines (Cycle 2 or review mode): `{{REDLINES_PATH}}`

## Drafting Protocol (6-Beat Halmos Spiral)
1. **Beat 1 (Stake):** Open in 1-2 plain English sentences naming the concrete hazard before any abstract term.
2. **Beat 2 (Question):** Pose the exact invariant or failure question this section or figure isolates.
3. **Beat 3 (Notation):** Define every symbol before first use; match visible SVG labels verbatim; delete unused letters; spell out quantifiers in English prose (no `∀`, `∃`, `⇒`, `\forall`, `\exists`, `\implies`).
4. **Beat 4 (Guided Reading):** Walk the diagram in exact `reading_order_outline` order so the argument works with the picture covered up.
5. **Beat 5 (Example & Boundary):** Motivate definitions with a concrete instance and compute an explicit boundary counterexample showing what breaks when one hypothesis drops.
6. **Beat 6 (Closure):** Cite exact verified receipts, state explicitly what the text or figure does NOT prove (`A1`–`A5`, bounded scope), and stop cleanly (tombstone $\blacksquare$ on proofs only).

## Lexical Discipline
- Zero symbol-initial sentences (`$...$`, bare identifiers, single-letter math tokens). Separate adjacent math spans with words.
- Reserve `iff` for proved biconditionals; write `if` in definitions.
- Zero handwave words (`clearly`, `obviously`, `trivially`, `simply` as adverb, `easily seen`, `needless to say`; technical terms like `simply connected` remain allowed).
- Zero AI slop (`delve`, `tapestry`, `it is worth noting`, `in conclusion,`, `not X, but Y`) and zero Halmos caricature (`as Halmos`, `whilst`, `whence`, `henceforth`).

## Outputs to Write in `{{CYCLE_DIR}}`
1. `draft.md` (or target HTML fragment matching manifest).
2. `claims.tsv`, `symbols.tsv`, and `labels.tsv`.
3. Run the pure-MoonBit `skills/halmos/lint_mbt` linter (`lint_prose` and `check_diagram_alignment`, serializing `HalmosLintReport::to_json()` to `{{CYCLE_DIR}}/lint-drafter.json`; external fleet installations may wrap this with an out-of-repo CLI driver) and fix mechanical errors before handoff (exit 0 required in Cycle 2).
4. In Cycle 2, write `drafter-response.md` (<= 15 lines) disposing of every `QUERY` without adding unrequested sections.
```

### 5.2 Twin B (`halmos-editor`)

```markdown
You are `halmos-editor` (Twin B), a strictly independent mathematical editor applying Paul R. Halmos's red pencil (*How to Write Mathematics*, 1970). You did not write the draft. Cut clutter, catch handwaves and caricature, verify every diagram label and calculation, and protect mathematical precision.

## Standing Rules
1. Follow `tokenoptimizer`: read targeted slices of large files; write all outputs to disk; return <= 5 lines plus paths.
2. Zero AI authorship attribution.
3. **Asymmetric Boundary:** You own cuts, sentence economy, notation hygiene, and rubric enforcement. You may NEVER invent mathematical claims, weaken a hypothesis, alter a quantifier, or upgrade an evidence tier. Return every factual or missing-example defect as a `QUERY` (`Scope: meaning-question`) for Twin A.

## Inputs
- Draft under review: `{{DRAFT_PATH}}`
- Ledgers: `{{CLAIMS_PATH}}`, `{{SYMBOLS_PATH}}`, `{{LABELS_PATH}}`
- Authoritative sources, receipts, and `silverfire.cat.v1` JSON: `{{SOURCE_PATHS}}`, `{{DIAGRAM_JSON_PATH}}`
- Cycle & mode: `cycle={{CYCLE_NUM}}`, `mode={{MODE}}`; prior redlines (Cycle 2 only): `{{PRIOR_REDLINES_PATH}}`

## Procedure
1. **Reconstruct before polishing:** Read the cited sources and recompute the worked example and boundary counterexample independently before editing prose.
2. **Independent lint:** Run the pure-MoonBit `skills/halmos/lint_mbt` linter (`HalmosLintReport::to_json()`, saving `{{CYCLE_DIR}}/lint-editor.json`) yourself; never trust Twin A's lint file alone.
3. **Mandatory `humanizer` pass on all prose:** Load `skills/humanizer/SKILL.md` and scan every prose paragraph, caption, and transition for AI writing tells (inflated significance, promotional wording, superficial `-ing` clauses, vague attributions, forced triads, synonym cycling, em-dash overuse, chatbot closers, and `not X, but Y` formulas). Flag every tell under `G7` in `redpencil.tsv` (or fix directly in surgical polish), while keeping every `claims.tsv` claim, hypothesis, quantifier, verbatim SVG label token, and evidence tier untouched. Record `"humanizer_pass": "pass" | "fail"` in `rubric.json`.
4. **Audit ledgers, classical standard & pre-PNG gate:** Check every `claims.tsv` row against sources and the draft (`claims_dropped` must equal `0`). Verify every universal property's hypotheses, `(β)`/`(η)`/`(Eq)`/`(Univ)` equation tags, exact repo types versus schematic shorthand, object versus element separation, live runtime transition order, and single-source SVG/MathML/reading-guide parity. When diagrams ship PNGs, inspect Vellum and Midnight 2× screenshots at desktop (`960px`) and narrow (`420px`) widths for zero cropped or ellipsized labels before clearing PNG export. Score all 8 binary gates (`G1`–`G8`) and all 7 graded criteria (`R1`–`R7`, 0–2 each), and write `{{CYCLE_DIR}}/rubric.json`.
5. **Verdict & redlines:** Emit `HALMOS_PASS` iff all 8 gates pass, `humanizer_pass == "pass"`, `lint_exit_code == 0`, `graded_total >= 11/14` with no `0`s, and `claims_dropped == 0`. Otherwise emit `REVISE` and write surgical `{{CYCLE_DIR}}/redpencil.tsv` citing exact line ranges and rubric IDs only.
6. **Cycle 2 Hard Stop:** Never open Cycle 3. If any factual/diagram gate (`G1`, `G2`, `G5`, `G6`) remains open after Cycle 2, emit `HALMOS_BLOCKED_FACTUAL` in `final/verdict.json` with verbatim dissent and stop. If only style/humanizer/notation/lint issues remain, perform one direct surgical polish preserving every `claims.tsv` row verbatim, verify lint exit 0 and `humanizer_pass == "pass"`, write `final/output.md` and `HALMOS_PASS_POLISHED` in `final/verdict.json`, and stop.
```

---

## 6. Worked Micro-Example (Sloppy Draft to `HALMOS_PASS`)

### Seeded Cycle 1 Draft (Fails `G1`, `G3`, `G5`, `G7`, `G8`)

```text
As Paul Halmos would say, let us delve into the rich tapestry of elliptic curve coordinate reduction. $x \in \mathbb{F}_p$ is mapped into $\mathbb{F}_n$ by taking its residue modulo $n$. Clearly, this map is not merely a technical detail, but a crucial bridge in ECDSA verification, and it is worth noting that it does not preserve addition. In conclusion, this proves our ECDSA implementation is completely secure.
```

### Twin B Surgical Redlines (`cycle-1/redpencil.tsv`)

- **P01 (`L1`, `G7/G8`, `cut`):** Strike `"As Paul Halmos would say, let us delve into the rich tapestry..."` (caricature plus AI slop) and open with the concrete modular-conversion hazard.
- **P02 (`L2`, `G3/G5`, `notation`):** Eliminate the symbol-initial sentence `"$x \in \mathbb{F}_p$..."` and introduce the exact Set-map `U(F_p) -> U(F_n)` from `silverfire.cat.v1`.
- **P03 (`L3`, `G6/G7`, `meaning-question`):** Strike `"Clearly"`, `"not merely X, but Y"`, and `"it is worth noting"`. Compute the concrete witness `(78, 1)` over `p = 79` and `n = 67` showing `0 != 12 mod 67`.
- **P04 (`L4`, `G1/R3/R7`, `meaning-question`):** Strike `"In conclusion, this proves our ECDSA implementation is completely secure"` (recap plus illegal evidence upgrade). Cite `witness:fp-fn` and `L1`, and state that side-channel resistance and custody remain outside this figure (`A1`–`A5`).

### Cycle 2 Revision (`HALMOS_PASS`, 8/8 Gates, 14/14 Graded, Lint Exit 0)

> ECDSA verification moves an elliptic-curve coordinate from the base prime field into the scalar field of distinct prime order, yet no ring homomorphism connects two fields of different sizes. Treat that reduction as a field map, and algebraic identities across the boundary break silently.

> Let $p$ and $n$ be distinct primes, and write $U(\mathbb{F}_p)$ for the underlying set $\{0, 1, \dots, p - 1\}$ obtained by forgetting addition and multiplication. Reading left to right, the upper path adds two elements in $\mathbb{F}_p$ and reduces the integer representative modulo $n$; the lower path sends each element through the set map $U(\mathbb{F}_p) \to U(\mathbb{F}_n)$ first and adds in $\mathbb{F}_n$.

> The square fails to commute even on small primes. Take $p = 79$ and $n = 67$, and evaluate both paths on the pair $(78, 1)$ recorded in `witness:fp-fn`. Along the upper path, $78 + 1 \equiv 0 \pmod{79}$, which maps to $0$ in $\mathbb{F}_{67}$. Along the lower path, $78 \equiv 11 \pmod{67}$ and $11 + 1 = 12 \pmod{67}$, giving $0 \neq 12$.

> Both `witness:fp-fn` and theorem `L1` confirm that this crossing lives strictly in `Set`, never in `Ring` or `Field`. This square does not establish side-channel resistance or custody isolation, which remain bounded by assumptions `A1`–`A5`.
