# Diátaxis Editorial Rubric & Audit Checklist

Actionable, verifiable editorial standard derived directly from the official Diátaxis corpus in [`sources/`](sources/). Designed for authoring, revising, and independently auditing the 15-cell Silverfire Developer Manual and companion technical documentation.

---

## 1. Authoritative Grounding

Every rule ID in this rubric traces directly to the mirrored primary pages:

- **Axes & Completeness:** [`sources/foundations.md`](sources/foundations.md), [`sources/map.md`](sources/map.md)
- **Classification Tool:** [`sources/compass.md`](sources/compass.md), [`sources/start-here.md`](sources/start-here.md)
- **Quadrant Standards:** [`sources/tutorials.md`](sources/tutorials.md), [`sources/how-to-guides.md`](sources/how-to-guides.md), [`sources/reference.md`](sources/reference.md), [`sources/explanation.md`](sources/explanation.md)
- **Boundary Enforcement:** [`sources/tutorials-how-to.md`](sources/tutorials-how-to.md), [`sources/reference-explanation.md`](sources/reference-explanation.md)
- **Quality Theory:** [`sources/quality.md`](sources/quality.md)
- **Execution Workflow:** [`sources/how-to-use-diataxis.md`](sources/how-to-use-diataxis.md)

---

## 2. The Diátaxis Compass Decision Matrix (`DX-COMP`)

Diátaxis rests on two orthogonal dimensions of technical craft (`sources/foundations.md`):

1. **Action vs. Cognition** — practical steps (*doing*, knowing *how*) vs. theoretical/propositional knowledge (*thinking*, knowing *that*).
2. **Acquisition vs. Application** — the user is **at study** (acquiring craft/skill) vs. **at work** (applying existing craft/skill).

Because these two dimensions completely partition the territory of practitioner craft, there are strictly four documentation quadrants — neither three nor five.

### Compass Truth Table

| If the content… | …and serves the user's… | …then it must belong to… | User's core question | Analogy |
| --- | --- | --- | --- | --- |
| **Informs action** (practical steps, doing) | **Acquisition of skill** (study) | **Tutorial** | *"Can you teach me to…?"* | Teaching a child to cook; medical lab suturing lesson |
| **Informs action** (practical steps, doing) | **Application of skill** (work) | **How-to guide** | *"How do I…?"* | Recipe in a cookery book; clinical appendectomy manual |
| **Informs cognition** (propositional knowledge) | **Application of skill** (work) | **Reference** | *"What is…?"* | Nutrition/ingredients table on a food packet; marine chart |
| **Informs cognition** (propositional knowledge) | **Acquisition of skill** (study) | **Explanation** | *"Why…?" / "Can you tell me about…?"* | Harold McGee's *On Food and Cooking*; tidal science essay |

### Verifiable Compass Rules

- **`DX-COMP-01` (Single-Quadrant Commitment):** Every document or chapter declares exactly one primary quadrant (`Tutorial`, `How-to guide`, `Reference`, or `Explanation`) consistent with the Compass truth table.
- **`DX-COMP-02` (Multi-Scale Compass Check):** Reviewers apply the two Compass questions (*action or cognition?*, *acquisition or application?*) at three levels: whole document, section heading, and individual paragraph (`sources/compass.md`).
- **`DX-COMP-03` (Four Diagnostic Probes):** Whenever an author or reviewer feels doubt or friction, evaluate the passage against all four probes from `sources/compass.md`:
  1. Do I think I am writing for *x* or *y*?
  2. Is the writing actually in front of me engaged in *x* or *y*?
  3. Does the user at this moment need *x* or *y*?
  4. Do I want to *x* or *y*?
- **`DX-COMP-04` (Link, Never Bleed):** When material from another quadrant becomes relevant, replace inline drift with a concise cross-link to the canonical document in the appropriate quadrant.

---

## 3. Quadrant Editorial Checklists

### 3.1 Tutorials (`DX-TUT`) — Learning-Oriented Lessons

*Source:* [`sources/tutorials.md`](sources/tutorials.md), [`sources/tutorials-how-to.md`](sources/tutorials-how-to.md).
*Purpose:* Provide a safe, repeatable, hands-on learning experience in which the author ("absent teacher") bears full responsibility for what the learner does and for their success.

| Rule ID | Criterion | Verification Test (Pass / Fail) |
| --- | --- | --- |
| `DX-TUT-01` | **Destination shown upfront** | Opening states concretely what the reader will build/accomplish (`"In this tutorial, we will..."`). **FAIL** if it uses the presumptuous `"In this tutorial you will learn..."` pattern. |
| `DX-TUT-02` | **Action-first, don't-try-to-teach** | Learning happens strictly through doing meaningful, concrete steps, not through upfront lectures or abstract theory before hands-on activity. |
| `DX-TUT-03` | **Early and frequent visible results** | Every step produces a tangible, comprehensible, verifiable result so the learner connects cause and effect rapidly. |
| `DX-TUT-04` | **Narrative of the expected** | Steps tell the learner what they will see (`"You will notice that..."`, exact/representative output snippets), flag likely mistakes (`"If the output doesn't show..."`), and warn before noisy or slow commands. |
| `DX-TUT-05` | **Active observation cues** | Explicitly points out subtle environmental signs in passing (prompt changes, generated artifacts, state transitions) to close learning loops. |
| `DX-TUT-06` | **Feeling of doing & safe repetition** | Environment is contrived, safe, and reversible/repeatable so the learner can repeat steps without harm and build rhythmic confidence. |
| `DX-TUT-07` | **Ruthless minimisation of explanation** | Explanatory prose is restricted to at most one plain sentence explaining an immediate action (`"We use X because..."`), paired with a link to an Explanation page. **FAIL** on multi-paragraph conceptual digressions. |
| `DX-TUT-08` | **Concrete and particular** | Uses specific, named files, commands, inputs, and tools. **FAIL** on premature abstraction, generalisation, or placeholder-heavy templates that force the learner to invent details. |
| `DX-TUT-09` | **Zero choices or alternatives** | Follows a single managed, linear path from start to completion. **FAIL** if it branches into alternative APIs, optional flags, or "you could also..." diversions. |
| `DX-TUT-10` | **Perfect reliability & tutor voice** | Every command and code snippet executes cleanly from a clean starting state and produces the documented output; prose uses inclusive first-person plural (`We...`, `Let's check...`, `Notice that...`). |

**Explicit Tutorial Bans (the four anti-pedagogical temptations, `sources/tutorials.md`):**
1. Abstraction and generalisation
2. Extended explanation
3. Choices and alternatives
4. Reference information dumps

---

### 3.2 How-to Guides (`DX-HOW`) — Goal-Oriented Directions

*Source:* [`sources/how-to-guides.md`](sources/how-to-guides.md), [`sources/tutorials-how-to.md`](sources/tutorials-how-to.md).
*Purpose:* Guide an already-competent practitioner safely and efficiently through a real-world problem or task to a concrete result.

| Rule ID | Criterion | Verification Test (Pass / Fail) |
| --- | --- | --- |
| `DX-HOW-01` | **User-problem focus, not machinery motions** | Framed around a real human task/project, never trivial tool operation (`"To turn on, press Power"`). May cut across multiple tools/subsystems as required by the goal. |
| `DX-HOW-02` | **Assumes baseline competence** | Assumes the reader knows basic tools, concepts, and what they want to accomplish; does not hand-hold or explain fundamentals. |
| `DX-HOW-03` | **Adaptable to real-world complexity** | General enough to adapt to realistic conditions; explicitly permits conditional branching (`"If you want x, do y. To achieve w, do z."`), multiple entry/exit points, recovery checks, and practitioner judgement. |
| `DX-HOW-04` | **Omit the unnecessary** | Optimises for practical usability rather than end-to-end completeness; starts and ends at sensible, meaningful operational boundaries. |
| `DX-HOW-05` | **Logical sequence & flow** | Steps follow dependency order and cognitive rhythm — minimising context/tool switching and avoiding dangling open mental loops that force backtracking. |
| `DX-HOW-06` | **Action and only action** | Every section advances execution or operational decision-making. **FAIL** if it embeds conceptual essays or exhaustive option matrices (link to Reference/Explanation instead). |
| `DX-HOW-07` | **Strict title naming** | Title explicitly states the task solved, e.g., `How to configure X` or `Troubleshooting Y`. **FAIL** on ambiguous gerunds (`Configuring X`) or bare noun phrases (`X configuration`). |
| `DX-HOW-08` | **Operational language patterns** | Opens by stating the exact problem solved (`"This guide shows you how to..."`), uses clear conditional imperatives, and delegates complete flag/option catalogs (`"Refer to the X reference for a full list of options."`). |

---

### 3.3 Reference (`DX-REF`) — Information-Oriented Technical Description

*Source:* [`sources/reference.md`](sources/reference.md), [`sources/reference-explanation.md`](sources/reference-explanation.md).
*Purpose:* Provide austere, complete, accurate, neutral facts about the machinery for consultation during active work.

| Rule ID | Criterion | Verification Test (Pass / Fail) |
| --- | --- | --- |
| `DX-REF-01` | **Describe and only describe** | Neutral, objective, austere factual description of APIs, types, modules, CLI flags, schemas, defaults, limits, and error codes. **FAIL** on tutorials, task walkthroughs, opinions, marketing copy, or discursive *why* prose. |
| `DX-REF-02` | **Mirrors machinery structure** | Information architecture reflects the logical structure of the product/codebase (package → module → type/function; CLI → subcommand → flags) so code and docs navigate in lockstep. |
| `DX-REF-03` | **Consistent standard patterns** | Uniform template across sibling entries (signature, parameters, types, defaults, return value, invariants/warnings, errors) with consistent terminology and zero stylistic flourish. |
| `DX-REF-04` | **Consultable, not narrative** | Scannable tables, structured lists, and crisp signatures designed for lookup during work rather than sequential cover-to-cover reading. |
| `DX-REF-05` | **Bounded illustrative examples** | Usage examples succinctly illustrate syntax or behaviour without expanding into multi-step guides or explanatory narratives (`sources/reference-explanation.md`). |
| `DX-REF-06` | **Authoritative facts & explicit warnings** | States unambiguous contracts and hard constraints (`"You must use a. You must not apply b unless c. Never d."`), with zero hedge words or speculation. |

---

### 3.4 Explanation (`DX-EXP`) — Understanding-Oriented Discussion

*Source:* [`sources/explanation.md`](sources/explanation.md), [`sources/reference-explanation.md`](sources/reference-explanation.md).
*Purpose:* Deepen and broaden comprehension through reflection away from active work ("readable in the bath").

| Rule ID | Criterion | Verification Test (Pass / Fail) |
| --- | --- | --- |
| `DX-EXP-01` | **Higher, wider reflective perspective** | Addresses a bounded topic from above active tasks and close-up machinery; makes full sense when read away from a terminal or keyboard. |
| `DX-EXP-02` | **Answers *why* with context** | Unfolds implicit design rationale, historical reasons, formal or technical constraints, architecture trade-offs, and consequences. |
| `DX-EXP-03` | **Weaves connections** | Connects the topic to neighbouring subsystems, broader principles, or external analogies so practitioner knowledge forms a coherent web rather than isolated fragments. |
| `DX-EXP-04` | **Admits opinion, perspective & alternatives** | Explicitly weighs competing designs, counter-examples, and trade-offs (`"W is preferred over Z because..."`, `"Some practitioners prefer..."`). |
| `DX-EXP-05` | **"About…" title test** | Title naturally accepts an explicit or implicit `"About "` prefix (e.g., *About algebraic custody guarantees*, *Memory model and ownership*). |
| `DX-EXP-06` | **Closely bounded scope** | Does **not** absorb step-by-step operational procedures (How-to) or exhaustive API/CLI specs (Reference); links out to those quadrants when relevant. |
| `DX-EXP-07` | **Discursive explanatory language** | Uses comparative, causal, and unfolding prose (`"The reason for x is..."`, `"An x in system y is analogous to..."`, `"An x interacts with a y as follows..."`). |

---

## 4. Anti-Collapse & Boundary Rules (`DX-BLUR`)

Every quadrant shares one axis with each of its two neighbours on the Diátaxis map (`sources/map.md`). Those shared affinities create predictable structural drift ("blur"), leading to **partial collapse** (bleeding styles across sections) and eventually **total collapse** (a single undifferentiated mass of prose that serves none of the four needs).

### Adjacent-Quadrant Affinity Matrix

| Shared Dimension | Adjacent Pair | Primary Collapse Failure Mode | Mandatory Structural Remedy |
| --- | --- | --- | --- |
| **Guide action** | Tutorial ↔ How-to guide | Most common and most harmful collapse: "how-to tutorials" that overwhelm beginners with choices while boring working practitioners with hand-holding. | Split strictly by **study vs. work** (see 12-point test below). |
| **Contain propositional knowledge** | Reference ↔ Explanation | Expansive reference examples mutating into *why* essays, or conceptual articles embedding exhaustive option tables. | Split strictly by **work vs. study** (`DX-BLUR-02`). |
| **Serve application of skill (work)** | How-to guide ↔ Reference | How-to guides listing every CLI flag ("exhaustive completeness") or machinery-button walkthroughs; reference pages embedding multi-step recipes. | Keep action sequences in How-to; move parameter catalogs to Reference and cross-link (`DX-BLUR-03`). |
| **Serve acquisition of skill (study)** | Tutorial ↔ Explanation | Anxious authors dumping background theory inside a lesson, breaking learner flow. | Trim tutorial explanation to one plain sentence + link to Explanation (`DX-BLUR-04`). |

### Verifiable Anti-Collapse Rules

- **`DX-BLUR-01` (Tutorial vs. How-to 12-Point Diagnostic — `sources/tutorials-how-to.md`):** Never classify by "basic vs. advanced" — **advanced tutorials** (e.g., an expert learning a new verification workflow in a safe lab) and **basic how-to guides** (e.g., routine operational checklists) both exist. Enforce all 12 distinctions:

  | Dimension | Tutorial (At Study) | How-to Guide (At Work) |
  | --- | --- | --- |
  | Purpose | Help learner acquire competence | Help already-competent user finish a task |
  | Nature | Managed learning experience | Directions for real-world work |
  | Path | Carefully managed start-to-end path | Unmanaged real-world journey to a goal |
  | Familiarity | Introduces tools, terms, behaviours | Assumes familiarity with all of them |
  | Setting | Contrived, prepared learning setting | Real-world environment |
  | Unexpected events | Eliminates the unexpected | Prepares for and handles the unexpected |
  | Branching | Single linear line; no choices | Forks, branches, conditional routes |
  | Safety | Must be safe and reversible | Cannot guarantee safety; stakes may be real |
  | Responsibility | Lies with the teacher/author | Lies with the practitioner/user |
  | Question framing | Learner may not know what to ask | Assumes user asks the right question |
  | Basic mechanics | Explicit about concrete mechanics | Relies on implicit competence |
  | Specificity | Concrete & particular → teaches general skills | General & adaptable → solves a particular task |

- **`DX-BLUR-02` (Reference vs. Explanation Test — `sources/reference-explanation.md`):** Apply the *work vs. study* test: *"Would a practitioner consult this mid-task while hands are on the system, or read it away from work to think about the design?"* Check rules of thumb: lists/tables/dry unmemorable facts → Reference; narrative discussion readable away from the terminal → Explanation. Any reference example that starts explaining *why*, *what if*, or *history* must be excised into Explanation and linked.
- **`DX-BLUR-03` (How-to vs. Reference Boundary):** A How-to guide must never enumerate all flags, error codes, or schema fields; a Reference page must never contain end-to-end operational runbooks.
- **`DX-BLUR-04` (Tutorial vs. Explanation Boundary):** A Tutorial must never contain >1 consecutive paragraph of pure background theory before returning the learner to concrete action.
- **`DX-BLUR-05` (Partial-Collapse Gate):** Any page where >15% of paragraphs belong to a non-declared quadrant (by `DX-COMP-02`) fails the partial-collapse gate and must be refactored by splitting and cross-linking.
- **`DX-BLUR-06` (Total-Collapse Gate):** Reject any omnibus document (e.g., a single "Everything About X" chapter combining onboarding walkthrough, operational runbooks, full API tables, and architectural rationale without clear quadrant separation).

---

## 5. Functional Quality vs. Deep Quality (`DX-QUAL`)

*Source:* [`sources/quality.md`](sources/quality.md).

Diátaxis distinguishes two fundamentally different kinds of documentation quality:

| Property | Functional Quality | Deep Quality |
| --- | --- | --- |
| **Structure of traits** | Independent characteristics (accuracy, completeness, consistency, precision, usefulness) | Interdependent characteristics (flow, fitting human needs, anticipating the user, beauty, feeling good to use) |
| **Epistemic status** | Objective | Subjective |
| **Evaluation standard** | Measured against the world (code, specs, execution) | Assessed against the human practitioner |
| **Dependency** | A prerequisite condition of deep quality | Strictly conditional upon functional quality |
| **Creative mode** | Aspects of **constraint** (must *conform* and re-verify on every release) | Aspects of **liberation** (must *invent* through craft and judgement) |

### Verifiable Quality-Gate Rules

- **`DX-QUAL-01` (Two-Stage Gate Ordering):** Every audit evaluates **Stage 1: Functional Quality** before **Stage 2: Deep Quality**. Because deep quality is strictly conditional upon functional quality (`sources/quality.md`), any document with factual inaccuracies, broken commands, stale API signatures, or internal contradictions **automatically fails** regardless of structure or prose elegance.
- **`DX-QUAL-02` (Functional Quality Verification — Outside Diátaxis Scope):** Diátaxis cannot supply functional quality on its own. Reviewers must objectively verify against the live codebase/toolchain:
  - Accuracy (commands, outputs, symbols, file paths, invariants match current code)
  - Completeness (required interfaces, prerequisites, failure modes, and constraints are covered)
  - Consistency (terminology, formatting, symbols, and cross-references agree across cells)
  - Precision (no ambiguous claims, unverified numbers, or loose specifications)
- **`DX-QUAL-03` (Analytical Exposure Check):** Use Diátaxis compliance explicitly to expose hidden functional defects:
  - Does mirroring code architecture in Reference (`DX-REF-02`) reveal undocumented modules, flags, or error paths?
  - Does stripping explanatory verbiage from Tutorials (`DX-TUT-07`) expose missing steps where the reader was silently expected to guess?
- **`DX-QUAL-04` (Deep Quality Judgement Checks):** Once Stage 1 passes, reviewers make explicit human-centred judgements on:
  - *Fit to user needs:* Does the document match the user's exact moment (study vs. work, action vs. cognition)?
  - *Flow & rhythm:* Are transitions smooth, free of jarring context switches, and free of cross-quadrant interruptions?
  - *Anticipation:* Does the page provide the next needed check, warning, or cross-link at the exact moment a practitioner reaches for it?
- **`DX-QUAL-05` (Limits of Taxonomy):** Passing all structural Diátaxis rules lays down conditions for deep quality, but does not by itself guarantee clarity, visual usability, or editorial excellence. Reviewers must record substantive craft/UX observations separately rather than rubber-stamping compliant taxonomy.

---

## 6. Execution Workflow & Organic Growth Rules (`DX-WORK`)

*Source:* [`sources/how-to-use-diataxis.md`](sources/how-to-use-diataxis.md), [`sources/start-here.md`](sources/start-here.md).

- **`DX-WORK-01` (Guide, Not Top-Down Blueprint):** Use Diátaxis to diagnose and improve real pages rather than forcing content prematurely into rigid boxes.
- **`DX-WORK-02` (Zero Empty Quadrant Skeletons):** **NEVER** create empty `tutorials/`, `how-to/`, `reference/`, or `explanation/` directories or placeholder stubs merely to make the four-quadrant tree look complete. Let top-level headings emerge organically once healthy pages demand grouping.
- **`DX-WORK-03` (Complete, Not Finished):** Like a living plant at any stage of growth, every shipped chapter or manual milestone must be *complete* for its current stage — internally healthy, accurate, self-consistent, and immediately useful, with zero half-written stubs or dangling TODOs.
- **`DX-WORK-04` (Four-Step Iterative Remediation Loop):** Remediate existing or draft documentation one small unit at a time:
  1. **Choose** a concrete unit (a page, section, or paragraph).
  2. **Assess** it against the Compass (`DX-COMP`), quadrant checklist, and anti-collapse rules.
  3. **Decide** the single next edit that yields immediate improvement (rewrite, split, trim, rename, or cross-link).
  4. **Execute** and ship that change as complete, then repeat.

---

## 7. Silverfire Developer Manual Page-Level Audit Worksheet

Use this deterministic template for every chapter/page across the 15-cell manual and during independent multi-reviewer editorial audits:

```markdown
### Audit Record: `<path/to/doc.md>`

- **Declared Quadrant:** `Tutorial` | `How-to guide` | `Reference` | `Explanation`
- **Compass Check (`DX-COMP-01..04`):**
  - Action vs. Cognition: `Action` | `Cognition` | `Mixed (FAIL)`
  - Acquisition (Study) vs. Application (Work): `Study` | `Work` | `Mixed (FAIL)`
  - Compass Result: `MATCH` | `MISMATCH -> reclassify or split`
- **Stage 1 — Functional Quality Gate (`DX-QUAL-01..03`):** `PASS` | `FAIL`
  - Accuracy (verified against live code/commands): `PASS` | `FAIL` (notes)
  - Completeness (gaps exposed by structure): `PASS` | `FAIL` (notes)
  - Consistency & Precision: `PASS` | `FAIL` (notes)
- **Stage 2 — Quadrant Checklist (`DX-TUT` / `DX-HOW` / `DX-REF` / `DX-EXP`):** `PASS` | `FAIL`
  - Failing rule IDs (if any): `<e.g., DX-HOW-07, DX-TUT-09>`
- **Anti-Collapse Gate (`DX-BLUR-01..06`):** `PASS` | `PARTIAL COLLAPSE` | `TOTAL COLLAPSE`
  - Offending sections / paragraphs to split & cross-link: `<lines / headings>`
- **Deep Quality & Workflow (`DX-QUAL-04..05`, `DX-WORK-02..03`):**
  - Flow / Fit / Anticipation notes: `<concise editorial judgement>`
  - Empty stubs / incomplete placeholders check: `CLEAN` | `FAIL`
- **Verdict:** `ACCEPT` | `REVISE` | `SPLIT`
- **Next Single Concrete Remediation (`DX-WORK-04`):** `<exact action>`
```
