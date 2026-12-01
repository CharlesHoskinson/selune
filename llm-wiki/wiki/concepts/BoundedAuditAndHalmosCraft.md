---
title: Bounded Audits, Halmos Twin-Agent Craft, Warden, and Spec-to-Code Bridges
type: concept
tags: governance, bounded-audit, halmos, twin-agent, warden, cag, lyapunov, formal-bridge
sources: docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md; skills/halmos/SKILL.md; skills/warden/SKILL.md; docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md; docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md
last_updated: 2026-12-01
---

## Definition

Selune unites continuous session-start observation, pre-audit cryptographic hard gates, finite-termination code audits, Halmos Twin-Agent mathematical writing, and direct implementation proofs into one governance loop:

1. **Persistent Session-Start Warden (`libs/warden/`, `skills/warden/`)**: Runs 5-minute read-only audit ticks (`docs/warden/WARDEN-LOG.md`), enforces `.gitignore`-aware zero-Python hygiene, word-boundary attribution leak scanning, MARS `code_pin` / `.mbti` / proof-mirror freshness, and permanent `WD-CAG-001` to `WD-CAG-003` checklist integrity (see [[SeluneWarden]]).
2. **Pre-audit 36-gate cryptographic checklist (`CAG-01` to `CAG-36`, `skills/crypto-assurance/`)**: Catches P0 boundary, arithmetic, and custody defects before external 3-family review (see [[CryptoAssuranceChecklist]]).
3. **Bounded risk-tiered audits (`bounded-audit`, `libs/policy/audit_termination.mbt`)**: Enforces Lyapunov-proved round caps (`T0` to `T3`, `14/14` dual-prelude `moon prove` goals), strictly disjoint auditor/arbiter families, blinded one-shot arbitration, and non-waivable deterministic hard blocks (see [[bounded-audit-protocol]]).
4. **Halmos Twin-Agent mathematical writing (`skills/halmos/`, `skills/humanizer/`)**: Separates drafting (`halmos-drafter`) from fresh-context independent editing (`halmos-editor`) under a 15-point Red-Pencil Rubric, pure-MoonBit deterministic linting (`skills/halmos/lint_mbt/`), and a hard `<= 2` cycle cap (see [[halmos-skill]]).
5. **Direct spec-to-implementation proofs (`libs/formal_bridge/`, `libs/cardano_ledger/kernels/`)**: Verifies shipped kernels directly via Lean 4 `bv_decide`, LLVM-IR CT SMT, MARS 6 impl-proof lanes, and `proof_enabled = true` subpackages per [[NonUpgradableEvidence]] and [[DirectProofEnabledKernels]].

## Related Pages

- Subsystem hubs: [[SeluneWarden]], [[CryptoAssuranceChecklist]], [[FormalVerificationBridge]], [[SkillsAndAuditGovernance]], [[SilverfireCrypto]].
- Assurance foundations: [[ThreeLevelAssurance]], [[NonUpgradableEvidence]], [[SelfImprovementMemory]].
