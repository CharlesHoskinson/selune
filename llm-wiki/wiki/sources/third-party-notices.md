---
title: Third-Party Notices and Licensing Inventory
type: source
date: 2026-11-30
source_file: THIRD_PARTY_NOTICES.md
source_url: local
tags: licensing, apache-2.0, compliance, third-party, governance
sources: THIRD_PARTY_NOTICES.md
last_updated: 2026-11-30
---

## Summary

`THIRD_PARTY_NOTICES.md` records Selune's clean Apache-2.0 release licensing posture and enumerates all attributed third-party schemas, browser assets, and pinned Apache-2.0 test-vector oracles (`C2SP/wycheproof` ECDSA vectors and `IntersectMBO/cardano-ledger` Conway rules and Imp specs).

## Key Claims

- **Canonical Apache-2.0 license (measured)**: Root `LICENSE` matches the verbatim canonical Apache-2.0 text (11,358 bytes, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc2523d30`), fixing P0-17 alterations.
- **Third-party study cleanup (measured)**: Removed 233 redistributed third-party files (approximately 4.0 MiB) from `docs/effect-concurrency-study/` and `docs/quint-veil-study/` to eliminate unlicensed redistribution risk (P0-18).
- **Retained attributed schemas and oracles (measured)**: Attributes `ogs-1.1.0.schema.json` (Apache-2.0), Three.js `r170` (MIT), self-hosted fonts (SIL OFL-1.1), Project Wycheproof ECDSA `secp256k1` and `secp256r1` vectors (`c0cfeee0654850a5f407628a00381e6e685227cd`, Apache-2.0) under `examples/oracles/ecdsa/wycheproof/`, and Cardano Ledger Conway rule/Imp files (`1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`, Apache-2.0) under `examples/oracles/cardano-ledger/conway/`.

## Key Quotes

- Vendor repositories are fetched on demand against pinned commits in `toolchain.lock` rather than copied ad hoc without license bundles.

## Connections

- Grounds release compliance in [[SelunePlatform]], [[toolchain-lock]], and [[WorkstreamStatus]].
- Reinforces provenance hygiene described in [[wiki-llm-workflow]].

## Contradictions

- Round-1 Astra audit (P0-17, P0-18) flagged altered Apache-2.0 clauses and 233 unbundled study files; both defects are resolved and recorded here.
