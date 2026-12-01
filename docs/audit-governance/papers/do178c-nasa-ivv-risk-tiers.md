---
title: "Risk-Tiered Software Assurance Gates: DO-178C, NASA IV&V, and Selune Bounded Audit Tiers"
source_url: "local://docs/audit-governance/papers/do178c-nasa-ivv-risk-tiers.md"
captured_at: "2026-12-01T05:00:00Z"
author: "Selune Audit Governance Reference Note"
---

# Risk-Tiered Software Assurance Gates: DO-178C, NASA IV&V, and Selune Bounded Audit Tiers

## 1. Core Principle: Assurance Rigor Scales with Consequence of Failure

Safety-critical and mission-critical software engineering standards reject uniform, unbounded review loops. Instead, they bind verification depth, independence of reviewers, and exit criteria mechanically to the consequence of software failure:

1. **RTCA DO-178C / EUROCAE ED-12C (Software Considerations in Airborne Systems and Equipment Certification)** defines five **Design Assurance Levels (DAL A through DAL E)** derived from system hazard analysis:
   - **DAL A (Catastrophic):** Failure prevents continued safe flight and landing. Requires full requirements-to-code traceability, structural coverage through Modified Condition/Decision Coverage (MC/DC), independent verification of high-level and low-level requirements, and formal-methods supplements (DO-333) where machine-checked proofs replace or augment test obligations.
   - **DAL B (Hazardous):** Severe reduction in safety margins. Requires Decision Coverage and Statement Coverage plus independent review of critical verification artifacts.
   - **DAL C (Major):** Significant workload or safety margin reduction. Requires Statement Coverage and traceability without mandatory reviewer independence on every objective.
   - **DAL D (Minor):** Slight workload increase. High-level functional testing against requirements only.
   - **DAL E (No Safety Effect):** No DO-178C assurance objectives required.

2. **NASA-STD-8739.8 & NASA IV&V Criticality Levels (Software Assurance and Software Safety Standard):**
   - Classifies software by mission risk and safety criticality (**Class A** human-rated / flagship flight software through **Class D/E** ground/utility tools), combined with **Software Safety Criticality** assessments.
   - **Independent Verification & Validation (IV&V)** enforces *technical, managerial, and financial independence* between the developing organization and the assurance reviewer. Independence prevents shared blind spots and correlated design assumptions — the systems-engineering analogue of **disjoint model-family arbitration** and **Root Replication Invariance**.
   - Reviews terminate on **explicit entry/exit criteria** (Fagan 1976, 1986) and **discrepancy report (DR) disposition**, never on open-ended consensus debates. Unresolved high-criticality discrepancies escalate formally to a Change Control Board (CCB) or Program Authority rather than spinning indefinitely in reviewer-author rounds.

## 2. Structural Properties Shared with Fagan Inspections

Across DO-178C, NASA IV&V, and Michael Fagan's formal inspection discipline (1976, 1986), four structural invariants prevent assurance loops from oscillating:

1. **Frozen Scope & Entry Criteria:** Inspection begins only on a sealed artifact baseline with explicit entry criteria. Mid-review scope expansion triggers re-planning or a separate inspection rather than mutating an active cycle.
2. **Closed-Defect Follow-Up (No Unbounded Re-Discovery):** Follow-up verifies that logged defects from the inspection meeting were remediated and introduced no regressions; it does not re-open completed phases without new objective evidence.
3. **Objective Exit Criteria Over Reviewer Sentiment:** An artifact exits inspection when every logged major defect has verified closure evidence against the governing specification. Minor defects are logged for deferred disposition without blocking exit.
4. **Formal Escalation Authority:** When author and reviewer disagree on defect validity or closure, authority transfers to an independent moderator / CCB / certification authority rather than repeating narrative arguments.

## 3. Mapping to Selune Bounded Audit Tiers (T0-T3)

Selune's `libs/policy/audit_termination.mbt` operationalizes DO-178C / NASA IV&V criticality tiering and Fagan exit criteria as a total, mechanically terminating state machine over multi-agent audits:

| Selune Tier | Analogous Assurance Level | Mechanical Triggers (Never Self-Declared) | Round Cap (`X`) | Required Independence & Closure Evidence |
|---|---|---|---|---|
| **T0** | DO-178C DAL E / NASA Class E | Docs, comments, wiki, formatting only; zero protected files; no release-gate change | **1** | Single disjoint auditor family; early stop on clean Round 1. |
| **T1** | DO-178C DAL D-C / NASA Class D-C | Ordinary `Implementation` or unprotected tests; bounded diff (`<= 400` lines, `<= 3` dependent packages) | **2** | 1 disjoint auditor family; Round 2 Fagan follow-up confirms rework. |
| **T2** | DO-178C DAL C-B / NASA Class B | `PackageManifest`, `SnapshotGolden`, `QuintSpec`, FFI consumers, public interfaces, or large blast radius (`> 400` lines / `> 3` packages) | **3** | 1-2 disjoint auditor families; Round 2-3 restricted to 3-class admissibility (`FixVerification`, `FixRegression`, `LateWithReproducer`). |
| **T3** | DO-178C DAL A / NASA Class A IV&V | Cryptography, consensus, money/ledger, `ProofPredicateMbtp`, `requires_spec_review`, obligation changes, `HeldOutTest` adjacency, native FFI memory contracts | **3** (4 under Sol sensitivity envelope; reconciled cap pinned in episode record) | Minimum 2 distinct auditor families in Round 1 + mandatory machine receipts (`moon test`, `moon prove`, Lean 4, Quint, `mars1`) + strictly disjoint blinded external arbiter (`arbiter_family not in author_families union auditor_families`). |

## 4. Non-Waivable Deterministic Hard Blocks & Lyapunov Hard Stop

Mirroring DO-178C objective independence and NASA IV&V safety vetoes:

- **Non-Waivable Conditions:** A failing required test suite, failed/disproved/counterexample proof goal, unproved `timeout`/`unknown`/`unsupported`/`cancelled`/`tool-error` evidence, `PolicyViolation` (`HeldOutProtected`, `ProofDisabled`, `AddedProofAxiomatized`, `WeakenedContract`, `DeletedTest`), Lean `sorry`/new axiom, sanitizer/memory-safety failure, or verified Critical exploit reproducer triggers `HardBlockEscalate -> EscalatedToOwner`. No external arbiter verdict (`Dismiss`) may waive a deterministic hard block.
- **Monotone Tier Latch:** A remediation diff may raise `AuditTier` (updating remaining headroom without resetting `rounds_used`), but may never lower the tier.
- **Lyapunov Termination Guarantee:** Every non-terminal step strictly decreases the well-founded measure `M(s) = 2 * rounds_left + (0 if arbitration_used else 1)`. At round `X`, unresolved admissible Critical/High findings trigger one-shot blinded external arbitration; at most one machine gate-receipt recheck (`FixThenGateRecheck`) may follow, with zero prose Round `X+1`. Any remaining failure terminates in `EscalatedToOwner`.
