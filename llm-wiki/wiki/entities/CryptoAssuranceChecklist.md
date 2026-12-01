---
title: Cryptographic Assurance Skill and 36-Gate Hard-Gate Checklist
type: entity
tags: crypto-assurance, cag, audit, checklist, warden, constant-time, custody
sources: docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md; skills/crypto-assurance/SKILL.md; docs/crypto-assurance/crypto-hard-gate-checklist.json; docs/audit-governance/audit-ontology.json
last_updated: 2026-12-01
---

## Overview

Selune's Cryptographic Assurance stack pairs the 36-gate Cryptographic Hard-Gate Checklist (`CAG-01` to `CAG-36`, documented in `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md` and encoded in `docs/crypto-assurance/crypto-hard-gate-checklist.json`) with the reusable `skills/crypto-assurance/` workflow skill, full indexing inside `docs/audit-governance/audit-ontology.json`, and permanent automated enforcement in [[SeluneWarden]] (`WD-CAG-001` to `WD-CAG-003`).

## Pre-Audit Gate Outcomes and Evidence Lattice

- **36 non-waivable cryptographic gates (`CAG-01` to `CAG-36`)**: Grounded in 12 pinned primary standards under `docs/crypto-assurance/sources/` (`MANIFEST.sha256`), spanning SafeCurves, Wycheproof, BearSSL CT, `dudect`/Minerva timing, FIPS 186-5, SP 800-186, SEC1 v2, RFC 6979, BIP-66/BIP-146/CIP-49 malleability, HACL*/Fiat/libsecp256k1 invariants, and OS memory isolation.
- **3 genuine P0 defects caught before external 3-family audit (measured)**:
  1. Unsafe raw array boundary on `fe9` field limbs, remediated by making `Fe9` opaque with `0` measurable performance regression.
  2. Infinite loop in `inv_mod_odd_u256_public(0)` on zero input.
  3. Fail-open epoch and journal handling in `sign.mbt`.
- **3-layer verification ladder and L0 to L3 lattice**: Enforces non-upgradable separation between empirical tests/negative controls (`L1`/`L2`) and machine-checked implementation proofs (`L3` via [[FormalVerificationBridge]]).

## Related Pages

- Primary sources: [[crypto-audit-checklist]], [[crypto-assurance-skill]].
- Enforcing and audited systems: [[SeluneWarden]], [[SilverfireCrypto]], [[SilverfireMulticore]], [[FormalVerificationBridge]], [[SkillsAndAuditGovernance]], [[NonUpgradableEvidence]].
- Recorded SIM root cause: [[SelfImprovementMemory]] (`pre-audit-cag-gate-p0-catch`).
