---
title: Cryptographic Hard-Gate Audit Checklist (CAG-01 to CAG-36)
type: source
date: 2026-12-01
source_file: docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md
source_url: local
tags: crypto-assurance, cag, audit, checklist, constant-time, custody, governance
sources: docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md; docs/crypto-assurance/crypto-hard-gate-checklist.json; docs/audit-governance/audit-ontology.json
last_updated: 2026-12-01
---

## Summary

`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md` and its machine-readable companion `docs/crypto-assurance/crypto-hard-gate-checklist.json` define Selune's 36-gate Cryptographic Hard-Gate Checklist (`CAG-01` to `CAG-36`), grounded in 12 pinned primary standards under `docs/crypto-assurance/sources/`, indexed in `docs/audit-governance/audit-ontology.json`, and guarded permanently by Warden (`WD-CAG-001` to `WD-CAG-003`).

## Key Claims

- **Complete 36-gate cryptographic checklist (specified / measured)**: Covers curve/field arithmetic invariants, constant-time execution, RFC 6979 determinism, BIP-66/BIP-146/CIP-49 canonical encoding, Wycheproof differential vectors, `dudect` statistical timing gates, custody isolation, `MADV_DONTFORK` memory protection, multicore verify-only boundaries, and non-upgradable L0 to L3 release provenance.
- **Pre-audit P0 defect catch (measured)**: Running the internal `CAG-01` to `CAG-36` gate ahead of external 3-family review caught 3 genuine P0 defects (`fe9` unsafe raw array boundary fixed via opaque `Fe9` with `0` performance regression, `inv_mod_odd_u256_public(0)` infinite loop, and `sign.mbt` epoch/journal fail-open).
- **Governance KG and Warden enforcement (measured)**: Indexed into `docs/audit-governance/audit-ontology.json` and continuously enforced by `libs/warden/checks.mbt` (`WD-CAG-001` to `WD-CAG-003`) so any deletion or truncation below 36 gates raises an automatic `HIGH` finding.

## Key Quotes

- Cryptographic hard gates run before external multi-family audit and are non-waivable across the L0 to L3 evidence lattice.

## Connections

- Primary source for [[CryptoAssuranceChecklist]], [[SilverfireCrypto]], [[SeluneWarden]], and [[SelfImprovementMemory]] (`pre-audit-cag-gate-p0-catch`).
- Operationalized by [[crypto-assurance-skill]] and [[bounded-audit-protocol]].

## Contradictions

- None recorded.
