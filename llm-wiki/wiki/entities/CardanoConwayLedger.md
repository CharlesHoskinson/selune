---
title: Cardano Conway Ledger and v0.4.0+ Roadmap
type: entity
tags: cardano, conway, dijkstra, ledger, cip-1694, cip-49, quint, lean, multicore, plutus, roadmap
sources: docs/CARDANO-CONWAY-WORKFLOW.md; docs/CARDANO-LEDGER-V040-REQUIREMENTS.md; models/quint/cardano_conway.qnt; spec/cardano_conway_proofs.lean
last_updated: 2026-12-01
---

## Overview

Selune's Cardano Conway Ledger (`libs/cardano_ledger/`, `libs/cardano_ledger/kernels/`, `proofs/cardano/`, `models/quint/cardano_conway.qnt`, `spec/cardano_conway_proofs.lean`, and `site/cardano-lab/`) implements and verifies Conway-era ledger transition rules (`CLG-001` to `CLG-024`, CIP-1694 governance, and CIP-49 signatures) on top of [[SilverfireCrypto]] and [[SilverfireMulticore]], paired with the full spec-conformant `v0.4.0+` roadmap in `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md`.

## v0.3.0 Verification and Multicore Parity

- **Pinned upstream rules (measured)**: Tracks `IntersectMBO/cardano-ledger` commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0` (`examples/oracles/cardano-ledger/conway/`, 14 Conway rule modules and 7 Imp test modules pinned by `MANIFEST.sha256`, see [[cardano-conway-workflow]] and [[third-party-notices]]).
- **Zero-drift direct proof kernels (proved)**: `libs/cardano_ledger/kernels/` runs with `proof_enabled = true` under MoonBit `moon.work` and discharges `14/14` `moon prove` contracts directly on production kernel code without model-versus-implementation mirror drift (see [[DirectProofEnabledKernels]] and [[FormalVerificationBridge]]).
- **Bounded model checking and Lean 4 proofs (model-checked / proved)**: `models/quint/cardano_conway.qnt` checks 8 `invAll` invariants (`GOV`, `RATIFY`, `ENACT`, `EPOCH`, DRep expiry/dormancy, Phase-2 staging, Ada conservation, deposit obligations), complemented by `proofs/cardano/conway_kernels.mbt` and unbounded theorems in `spec/cardano_conway_proofs.lean`.
- **Multicore deterministic parity and throughput (measured)**: `libs/cardano_ledger/conway_multicore.mbt` reaches `3,572 tx/s` on Conway 4k-tx batches on `muninn` with bit-identical 4-epoch Sparse Merkle Tree `final_root` digests across `W=1..16` workers.
- **Interactive browser lab (`site/cardano-lab/`)**: Runs the compiled MoonBit Conway ledger (`cardano_mbt.mjs`) directly in the browser with live state transitions and governance inspection.

## v0.4.0+ Full Spec-Conformant Roadmap (`CL-REQ-001` to `CL-REQ-067`)

`docs/CARDANO-LEDGER-V040-REQUIREMENTS.md` (see [[cardano-v040-requirements]]) plans 60 EARS requirements across Milestones `M1` to `M6` to close the v0.3.0 out-of-scope boundaries (`OOS-01` to `OOS-04`):

- **`M1` Upstream Conformance Pinning (planned)**: Pin Intersect Conway and Dijkstra CDDL, formal Agda specs, and official conformance vectors.
- **`M2` and `M3` Wire CBOR and Reward Transitions (planned)**: Strict Babbage/Conway/Dijkstra CBOR codecs plus full `PULSER` and `RUPD` reward-update pulsing.
- **`M4` and `M5` Plutus V1 to V3 CEK and Silverfire Primitives (planned)**: Metered Plutus V1 to V3 CEK execution, Silverfire `BIP-340` Schnorr, `BLS12-381`, and VRF/KES primitives, plus upstream differential node replay.
- **`M6` Formal Assurance and Release Freeze (planned)**: Enforce `./bin/selune formal`, `CAG-01` to `CAG-36`, persistent [[SeluneWarden]] (`CL-REQ-066`), and `T3` three-family `bounded-audit` (`CL-REQ-067`).

## Related Pages

- Primary sources: [[cardano-conway-workflow]], [[cardano-v040-requirements]].
- Supporting infrastructure: [[SilverfireCrypto]], [[SilverfireMulticore]], [[FormalVerificationBridge]], [[DirectProofEnabledKernels]], [[CryptoAssuranceChecklist]], [[SeluneWarden]], [[ThreeLevelAssurance]], [[SelunePlatform]].
