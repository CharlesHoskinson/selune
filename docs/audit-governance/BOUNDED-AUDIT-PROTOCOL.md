# Bounded Risk-Tiered Audit Termination & External Tie-Breaker Arbitration Protocol

**Status:** Canonical Governance Specification  
**Enforcing Module:** `libs/policy/audit_termination.mbt` (`hoskinson/agentic_policy`)  
**Formal Verification Kernels:** `libs/policy/proofs/audit_termination_proofs.mbt` (`hoskinson/agentic_policy/proofs`)  
**Provenance:** Synthesized from blinded Cross-Family Review Seat A and Cross-Family Review Seat B proposals.

---

## 1. Purpose and Failure Modes Prevented

Iterative code and specification audits without a formal termination protocol fail in five predictable ways:

1. **Unbounded audit oscillation:** Reviewers re-litigate closed findings or demand infinite follow-up prose rounds without converging on a terminal decision.
2. **Prose replication mistaken for corroboration:** Restating the same defect mechanism across rounds or seats inflates perceived disagreement without adding independent evidence.
3. **Downward severity bias and subjective stalling:** Informal "not yet satisfied" prose blocks release even after mandatory machine gates pass and typed checklist items are closed.
4. **Correlated blind spots and self-adjudication:** Reusing an author or auditor family as tie-breaker reproduces correlated failure modes instead of introducing independent judgment.
5. **Silent hard-gate waivers:** Allowing an adjudicator to waive a failing test, disproved proof goal, non-green gate (`Timeout`/`Unknown`/`ToolError`), policy violation, or verified exploit undermines release soundness.

Selûne eliminates these failure modes by enforcing a pure, total, deterministic state machine in `libs/policy/audit_termination.mbt`, backed by dual-prelude `moon prove` termination and dominance proofs in `libs/policy/proofs/audit_termination_proofs.mbt`.

---

## 2. Deterministic Risk × Complexity Tier Classification (`T0`–`T3`)

The episode tier is computed mechanically from the normalized diff, `ProtectedClassification` (`libs/policy/policy_types.mbt`), complexity counters, and protected scope metadata—never from self-declaration:

$$\text{tier} = \max(\text{risk\_tier}, \text{complexity\_tier})$$

| Tier | Risk Trigger | Complexity Floor (all must hold) | Default Cap (`X`) | Preserved Dissent Cap |
| :--- | :--- | :--- | ---: | ---: |
| **T0** | Prose/docs only (`.md`, `.txt`, `.rst`, `.adoc`, `README`/`CHANGELOG`/`LICENSE`); zero protected files; no sensitive scope, obligation change, or public interface change | `<= 3` files, `<= 80` lines, `<= 1` dependent component | **1** | 1 |
| **T1** | Ordinary `Implementation` outside sensitive scopes | `<= 12` files, `<= 400` lines, `<= 2` dependent components | **2** | 2 |
| **T2** | Non-sensitive protected paths (`MoonBitTest`, `QuintSpec`, `SnapshotGolden`, `PackageManifest`), other protected non-sensitive files, or public interface floor (`public_interface_changed = true`) | `<= 30` files, `<= 1,200` lines, `<= 5` dependent components | **3** | 3 |
| **T3** | `HeldOutTest` / `never_in_context_pack`, `ProofPredicateMbtp` (`.mbtp`), obligation/proof files (`.mars`, `.lean`), sensitive scopes (crypto, consensus, ledger/monetary state, secret custody, native FFI memory contracts), `obligation_changed`, `requires_spec_review` on `Implementation`, or any unknown/indeterminate input | `> 30` files, `> 1,200` lines, `> 5` dependent components, or unknown blast radius | **3** | **4** |

### Fail-Closed and Monotone Latching Rules

- **Fail-closed on indeterminate inputs:** `unknown_input == true`, any negative counter (`diff_lines < 0`, `files_changed < 0`, `dependents < 0`), `files_changed > 0` with an empty classification array, or an empty file path unconditionally classifies as `T3`.
- **Upward-only tier latch:** A rework diff in a later round may raise the episode tier (`effective_tier = max_tier(state.tier, new_tier)`). The tier can **never** decrease, and `rounds_used` **never** resets.
- **Reconciled Default Caps & Preserved Dissent:**
  - **Canonical Default (`default_policy_caps()`):** `T0=1, T1=2, T2=3, T3=3`. Cross-Family Review Seat A argued that a fourth prose round at `T3` adds replication rather than corroboration; `T3` instead buys assurance through multi-family Round 1 discovery and mandatory machine-receipt closure for blocking findings.
  - **Preserved Dissent (`dissent_t3_four_policy_caps()`):** Cross-Family Review Seat B argued for `T3=4` to provide three confirmation rounds for dependent repairs with hard-to-reverse consequences. `PolicyCaps` exposes this preset cleanly when explicitly pinned at episode open (`open_audit_episode(..., caps=dissent_t3_four_policy_caps())`). `sanitize_policy_caps` enforces `1 <= t0 <= t1 <= t2 <= t3` on any custom configuration.

---

## 3. Ten-Value Evidence Vocabulary and Early Stop

Termination decisions and verification evidence are strictly separate types. No arbiter or reviewer verdict may synthesize `Passed` or `Proved`.

| Category | `AuditEvidence` Values | Predicate |
| :--- | :--- | :--- |
| **Green (Releasable)** | `Proved`, `Passed` | `is_green(e) == true` |
| **Hard Machine Failure** | `Failed`, `Disproved`, `Counterexample` | `is_hard_fail(e) == true` |
| **Non-Green / Inconclusive** | `Timeout`, `Unknown`, `Unsupported`, `Cancelled`, `ToolError` | `is_green(e) == false && is_hard_fail(e) == false` |

**Early Stop (`Accepted`):** A round may terminate early as `Accepted(deferred_ids)` when ALL four conditions hold:

1. `hard_block` returns `None` (every required gate is green and bound to the current `tree`, zero `PolicyViolation` entries, zero open Critical findings with a verified machine reproducer).
2. At least one verified gate receipt is present (`gates.length() > 0`).
3. Zero open blocking (`Critical` or `High`) findings remain (`open_ids.length() == 0`).
4. No new blocking finding was admitted during the current round.

Open `Medium` and `Low` findings are recorded in the deferred ledger (`deferred_ids`) and **never** block release.

---

## 4. Round >= 2 Three-Class Admissibility and Root Replication Invariance

To prevent oscillation and prose inflation after Round 1 discovery:

- **Round 1 (`Discovery`):** Open discovery across heterogeneous reviewer families. Blocking (`Critical`/`High`) discoveries enter `open_ids` and `open_r1_ids`; `Medium`/`Low` findings route to `deferred_ids`.
- **Round >= 2 (Three Admissible Classes Only):** Only `Critical` and `High` findings belonging to one of three typed classes are admissible:
  1. **`FixVerification`:** Names an open Round 1 finding ID (`references_r1_id ∈ state.open_r1_ids`) and demonstrates that the fix is incomplete or incorrect.
  2. **`FixRegression`:** Located mechanically inside the fix-diff hunks (`in_fix_hunk == true`).
  3. **`LateWithReproducer`:** Located anywhere in scope and backed by a verified machine reproducer receipt (`is_verified_reproducer(rep)` — bound to non-empty `gate`, `tree`, and `receipt_digest` with decisive evidence `Proved | Passed | Failed | Disproved | Counterexample`; never `Timeout`/`Unknown`/`ToolError`).
- **Deferred Routing:** Prose-only late `Discovery` findings, out-of-hunk `FixRegression` claims, `LateWithReproducer` claims without a verified machine receipt, and all `Medium`/`Low` findings at Round >= 2 are routed to `deferred_ids` and never block.
- **Root Replication Invariance:** Every finding carries a canonical `root_digest = sha256("audit-root-v1\n" + path + "\n" + symbol + "\n" + defect_class + "\n" + mechanism)`. Any finding whose `root_digest` already appears in `state.seen_roots` is unconditionally rejected as a replication: it adds zero weight and **cannot reopen a `Closed` item**. A closed finding may only be reopened by a `LateWithReproducer` carrying a brand-new `root_digest` and a contradicting verified machine receipt.

---

## 5. Non-Waivable Hard Blocks

`hard_block` is evaluated mechanically **before** any arbiter verdict is consulted and overrides every verdict (including `Dismiss`):

1. Any required gate with `Failed`, `Disproved`, or `Counterexample`.
2. Any required gate with non-green evidence (`Timeout`, `Unknown`, `Unsupported`, `Cancelled`, `ToolError`).
3. Any missing pinned required gate, empty receipt metadata, or stale gate tree (`gate.tree != candidate_tree`).
4. Any `PolicyViolation` on the diff (`HeldOutProtected`, `DeletedTest`, `SkippedTest`, `ProofDisabled`, `AddedProofAxiomatized`, `WeakenedContract`, etc.).
5. Any active (`Open` or `Disputed`) `Critical` finding backed by a verified machine reproducer receipt.

At cap or during arbitration, any active hard block unconditionally produces `EscalatedToOwner("hard_block:...")` and seals `terminal = true`.

---

## 6. Disjoint-Family Blinded External Tie-Breaker Arbitration

When an episode reaches its cap (`rounds_left == 0`) with open blocking findings and no immediate machine hard block, the state machine emits `ArbitrationRequired` and seals the candidate for one-shot external arbitration:

1. **Strict Family Disjointness (`arbiter_independent`):**
   - Requires non-empty `arbiter_family`, non-empty `author_families`, and non-empty `auditor_families`.
   - Enforces `normalize(arbiter_family) ∉ author_families ∪ auditor_families ∪ state.auditor_families` (case-insensitive and whitespace-trimmed, checked against both the packet and cumulative round history so prior-round auditors cannot be omitted).
   - If no disjoint family is available, arbitration fails closed to `EscalatedToOwner("no_disjoint_arbiter_family")`.
2. **Blinded Packet:**
   - The review packet contains only neutral finding IDs, root digests, exact `tree` and `diff_digest`, typed gate receipts, policy violations, and bounded Party A / Party B brief digests—zero chat history and zero family labels (`compute_arbitration_packet_digest` excludes family metadata).
3. **Six-Value `TieBreakerVerdict` and Deterministic Fold:**
   - `Dismiss`: Defect rejected or out of scope (valid ONLY when zero hard blocks exist).
   - `DeferToLedger`: Real advisory issue; moved to `deferred_ids`.
   - `UpholdFixRequired`: Confirmed blocker solvable by one bounded fix verified strictly by machine gates.
   - `UpholdEscalate`: Confirmed blocker requiring owner adjudication.
   - `InsufficientEvidenceEscalate`: Missing, stale, or inconclusive evidence -> owner escalation.
   - `HardBlockEscalate`: Machine hard-block escalation.
   - **Missing or conflicting verdict:** Any open or disputed blocking ID missing a verdict (or carrying conflicting duplicate verdicts) is folded as `UpholdEscalate`.
   - **Fold priority:** Any hard block -> `EscalatedToOwner`; else any `HardBlockEscalate` / `InsufficientEvidenceEscalate` / `UpholdEscalate` -> `EscalatedToOwner`; else any `UpholdFixRequired` -> `FixThenGateRecheck(ids)`; else -> `Accepted(deferred_ids)`.
   - There is **no** "continue auditing" verdict and **no** second arbitration ticket (`arbitration_used` flips to `true` atomically).
4. **Single Post-Arbitration Gate-Receipt Recheck (`step_recheck`):**
   - Allowed **at most once** (`!recheck_used`) when `arbitration_used == true` and `pending_fix_ids` is non-empty, with **zero auditor prose**.
   - Every gate receipt must share one non-empty candidate tree, satisfy all pinned `required_gates`, carry strictly green evidence (`Proved | Passed`), and have zero `PolicyViolation` entries.
   - All green -> `Accepted(deferred_ids)`; anything else -> `EscalatedToOwner(...)`. Always transitions to `terminal = true`.
5. **Monotonic Deadline Expiration (`step_expire`) & Terminal Absorption:**
   - Expiration never grants another round: it either seals an overdue review round directly to cap (`ArbitrationRequired`, `rounds_left = 0`) when permitted or stops immediately as `EscalatedToOwner("expired")`.
   - Once `state.terminal == true`, **every** transition (`step_round`, `step_arbitrate`, `step_recheck`, `step_expire`) is a strict no-op returning `(state, state.last_decision)` unchanged (idempotent replay).

---

## 7. Machine-Proved Lyapunov Termination Guarantee

Define the non-negative Lyapunov termination measure on `AuditState`:

- **Fixed-tier local measure (`tier_local_measure`):**
  $$M_{\text{local}}(s) = \begin{cases} 0 & \text{if } s.\text{terminal} \\ 3 \cdot s.\text{rounds\_left} + 2 \cdot \mathbf{1}[\neg s.\text{arbitration\_used}] + \mathbf{1}[\neg s.\text{recheck\_used}] & \text{otherwise} \end{cases}$$
- **Tier-latch-safe global measure (`measure`):**
  $$M(s) = \begin{cases} 0 & \text{if } s.\text{terminal} \\ 3 \cdot \max\bigl(s.\text{rounds\_left},\; \text{cap}(T3) - s.\text{rounds\_used}\bigr) + 2 \cdot \mathbf{1}[\neg s.\text{arbitration\_used}] + \mathbf{1}[\neg s.\text{recheck\_used}] & \text{otherwise} \end{cases}$$

Using `cap(T3) - rounds_used` guarantees that **even when a fix diff latches the tier upward** (e.g., `T1 -> T3`) during a round, `rounds_used` still strictly increments by `1`, so $M(s)$ strictly drops by at least `3` on every `step_round`, by at least `2` on `step_arbitrate`, to `0` on `step_recheck`, and to `0` (or by `3 * rounds_left >= 3`) on `step_expire`. Because $M(s) \in \mathbb{N}$ is bounded above by $3 \cdot \text{cap}(T3) + 3$ (12 under default caps, 15 under `T3=4` dissent caps), every audit episode terminates in at most $\text{cap}(T3) + 2$ state transitions.

### Formal `moon prove` Obligations (`libs/policy/proofs/audit_termination_proofs.mbt`)

All kernels below are verified under **both** `moon prove` default (unbounded mathematical integer) and `--machine-int` (32-bit signed `Int`) preludes with zero `proof_axiomatized` assumptions:

| Proof Kernel | Machine-Verified Property |
| :--- | :--- |
| `audit_lyapunov_measure` | Measure is non-negative and `terminal <==> (measure == 0)` on all reachable states |
| `audit_measure_decreases_round` | Every non-terminal `step_round` strictly decreases `measure` and preserves `rounds_left >= 0` |
| `audit_measure_decreases_round_with_tier_latch` | Upward tier latching never resets `rounds_used`, keeps `rounds_used <= max_cap`, and strictly decreases global `measure` |
| `audit_measure_decreases_arbitrate` | `step_arbitrate` at `rounds_left == 0 && !arbitration_used` strictly decreases `measure` |
| `audit_measure_decreases_recheck` | Single `step_recheck` (`!recheck_used`) strictly decreases `measure` to terminal `0` |
| `audit_rounds_bounded_by_cap` | `rounds_used <= cap`; once `rounds_used == cap`, no further round is granted |
| `audit_hard_block_dominates` | `has_hard_block || !arbiter_independent || has_uphold_escalate` unconditionally forces `EscalatedToOwner` (never `Accepted`) |
| `audit_tier_cap_monotone` | Monotone tier join `max(tier_a, tier_b)` never decreases effective cap and stays bounded by `cap(T3)` |
| `audit_terminal_absorbing` | Terminal states hold `measure == 0` under replayed events |

### MARS Receipt Integration

Each audit episode emits a deterministic receipt recording `tier`, `caps`, `rounds_used`, `scope_digest`, `arbiter_family`, `compute_arbitration_packet_digest(packet)`, per-finding verdicts, and the terminal `AuditTerminationDecision`. Downstream release gates reject any candidate lacking a terminal `Accepted` receipt bound to the exact tree digest or an explicit owner ruling ID following `EscalatedToOwner`.
