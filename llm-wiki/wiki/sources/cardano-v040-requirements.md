---
title: Cardano Ledger v0.4.0+ Full Spec-Conformant Requirements
type: source
date: 2026-12-01
source_file: docs/CARDANO-LEDGER-V040-REQUIREMENTS.md
source_url: local
tags: cardano, roadmap, v0.4.0, conway, dijkstra, cbor, plutus, schnorr, bls12-381
sources: docs/CARDANO-LEDGER-V040-REQUIREMENTS.md; docs/CARDANO-CONWAY-WORKFLOW.md
last_updated: 2026-12-01
---

## Summary

`docs/CARDANO-LEDGER-V040-REQUIREMENTS.md` defines Selune's full specification-conformant Cardano Ledger roadmap for `v0.4.0` and later, enumerating 60 EARS requirements (`CL-REQ-001` to `CL-REQ-067`) organized across six milestones (`M1` to `M6`) spanning upstream Intersect Conway/Dijkstra CDDL and Agda conformance pinning, canonical CBOR, `PULSER`/`RUPD` reward accounting, Plutus V1 to V3 CEK execution, and Silverfire cryptographic extensions.

## Key Claims

- **Upstream conformance pinning (`M1`, planned)**: Pins upstream Intersect Conway and Dijkstra CDDL grammars, formal Agda transition specifications, and official conformance test vectors by immutable SHA-256 manifest.
- **Full wire encoding and epoch accounting (`M2` and `M3`, planned)**: Specifies strict Babbage, Conway, and Dijkstra CBOR codecs alongside complete ledger transitions including `PULSER` and `RUPD` reward-update pulsing and snapshot rotation.
- **Plutus V1 to V3 CEK machine (`M4` and `M5`, planned)**: Specifies deterministic metered Plutus Core CEK evaluation across Plutus V1, V2, and V3 cost models with differential conformance against upstream node replay traces.
- **Silverfire cryptographic extensions (`M4`, planned)**: Extends [[SilverfireCrypto]] with `BIP-340` Schnorr signatures, `BLS12-381` pairing operations, and Praos VRF and KES primitives, gated under `CAG-01` to `CAG-36`, `./bin/selune formal`, persistent Warden (`CL-REQ-066`), and `T3` three-family bounded audit (`CL-REQ-067`, `M6`).

## Key Quotes

- When a ledger engineering session starts, the engineering workflow shall initialize Selune Warden and schedule read-only audit ticks every five minutes (`CL-REQ-066`).

## Connections

- Extends [[CardanoConwayLedger]] and [[cardano-conway-workflow]] from the v0.3.0 Conway prototype (`OOS-01` to `OOS-04`) to full upstream conformance.
- Depends on [[SilverfireCrypto]], [[SilverfireMulticore]], [[FormalVerificationBridge]], [[CryptoAssuranceChecklist]], and [[SeluneWarden]].

## Contradictions

- None recorded; explicitly distinguishes existing v0.3.0 Conway modules from planned `M1` to `M6` v0.4.0+ deliverables per [[NonUpgradableEvidence]].
