---
title: Cryptographic Assurance Workflow Skill
type: source
date: 2026-12-01
source_file: skills/crypto-assurance/SKILL.md
source_url: local
tags: crypto-assurance, skills, cag, formal-bridge, dudect, lattice, governance
sources: skills/crypto-assurance/SKILL.md; docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md
last_updated: 2026-12-01
---

## Summary

`skills/crypto-assurance/SKILL.md` codifies Selune's end-to-end cryptographic engineering and release-gating workflow, binding the 36-gate `CAG-01` to `CAG-36` checklist, the 3-layer implementation-verification ladder (MARS 1.0, Quint, Lean 4 `bv_decide`, `moon prove`, LLVM-IR CT SMT, `dudect`, Wycheproof, ASan/UBSan/TSan, `MADV_DONTFORK`, `nm`), the non-upgradable L0 to L3 evidence lattice, pre-audit knowledge-graph checks, and 3-family `bounded-audit` review.

## Key Claims

- **Mandatory 3-layer verification ladder (specified)**: Combines Layer 1 specification/protocol assurance (MARS 1.0, Quint, Lean 4), Layer 2 implementation verification (`libs/formal_bridge/`, Lean 4 `bv_decide`, `moon prove`, LLVM-IR CT SMT, CBMC/BINSEC/CryptoLine/SAW), and Layer 3 empirical and OS-boundary testing (Wycheproof, `dudect`, ASan/UBSan/TSan, `MADV_DONTFORK`, `nm` zero-secret gate).
- **Non-upgradable L0 to L3 evidence lattice (specified)**: Strictly forbids upgrading tests or negative controls (`L1`/`L2`) into formal implementation proofs (`L3`), enforcing [[NonUpgradableEvidence]] across all cryptographic releases.
- **Pre-audit CAG gate before 3-family review (measured)**: Requires clearing all 36 `CAG-01` to `CAG-36` checks and Warden `WD-CAG-001` to `WD-CAG-003` gates prior to launching external multi-family `T3` audits.

## Key Quotes

- Every cryptographic primitive, custody boundary, multicore verifier, and ledger signature path passes the 36-gate checklist and non-upgradable evidence lattice before external audit.

## Connections

- Primary source for [[CryptoAssuranceChecklist]], [[SkillsAndAuditGovernance]], [[FormalVerificationBridge]], and [[SilverfireCrypto]].
- Complements [[selune-warden-skill]], [[bounded-audit-protocol]], and [[halmos-skill]].

## Contradictions

- None recorded.
