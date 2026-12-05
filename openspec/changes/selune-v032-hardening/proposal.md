# OpenSpec proposal for Selûne v0.3.2 hardening

## Why

The v0.3.1 release identified gaps between published assurance and the specific code, binaries and fixtures that its checks cover. The next release must make compiled checks complete for their declared scope, preserve public verification outcomes while eliminating redundant work, and ensure signing and custody fail closed at each boundary. Baseline execution is recorded at `c4ebcfd`, baseline publication at `14a7922`.

## What changes

- Scan exact linked symbol ranges for Fe9 and SafeGCD30. Make receipt admission enforce the required family inventory.
- Freeze typed verification and C ABI error precedence before changing DER parsing or native dispatch. Publish matched Wycheproof workload results.
- Tighten guarded signing entry points, Schnorr custody, secret residency, wipe failures and lifecycle setup.
- Simplify ARM64 DIT ownership and bind native manifests, reproducibility and scoped linked relational checks to exact artifacts.
- Harden WAL recovery, worker launch and browser asset admission. Qualify native crash replay and browser timing separately.
- Make model controls, proof drift, primitive manifests, benchmark provenance and publication checks fail closed.

## Impact

The six capability specs define separate acceptance and negative controls. The draft EARS ledger preserves exact canonical statements. Every new requirement has one MARS row. Implementation rows are blocked pending qualification. Five rows specify release conditions for existing open obligations. The corresponding source ledgers remain under their existing change ownership.

Native Jasmin and ARM64 hybrid evidence are capped at L2. Permanent `NonUpgradableEvidence` rows keep their original scopes. Matched blinding experiments and new primitive factory packs belong to [the v0.4.0 crypto factory](../selune-v040-crypto-factory/proposal.md).
