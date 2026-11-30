# Selûne v0.3.0 cryptographic protocols and Dreamscape tenant authority

## Why

Selûne needs a shared cryptographic foundation for independent jobs, distributed protocols, and ordered ledger transitions. Dreamscape needs tenant-scoped authority for agents across concurrent workspaces. The protocol vocabulary makes interfaces, effects, and failure outcomes explicit before implementation.

## What Changes

- Add versioned cryptographic providers, canonical codecs, bounded execution, and artifact-specific evidence.
- Add Dreamscape tenant and session authority through a pinned X.509 Master CA, delegated issuance, and an isolated daemon.
- Add a checked MoonBit protocol vocabulary with clause IDs shared by OpenSpec EARS and finite Quint projections. Specify interpretation, current-view admission, trace conformance, observation boundaries, and contextual replacement.
- Qualify the combined release through an encrypted-artifact job, distributed signing recovery, ledger schedule parity, and X.509 tenant migration.

## Capabilities

### New Capabilities

- `crypto-foundation` supplies scalar arithmetic, provider boundaries, canonical codecs, deterministic Wasm, simulation, and authenticated state.
- `crypto-execution` supplies independent jobs, session adapters, and ordered ledger execution.
- `crypto-assurance` supplies per-goal proof receipts and release evidence.
- `dreamscape-certificate-authority` supplies owner bootstrap, delegated CAs, session certificates, signed requests, approvals, and revocation.
- `dreamscape-tenant-runtime` supplies tenant isolation, scoped leases, quotas, graph publication, holder transfer, and v0.2.0 migration.
- `algebraic-protocol-vocabulary` supplies checked protocol descriptions, role projection, stable clause IDs, and two acceptance profiles.

## Impact

- Affected areas include native providers, consensus Wasm, scoped FFI, `libs/sim`, `libs/mars`, and Dreamscape `libs/ramdisk`.
- The existing Dreamscape workspace requirements apply within the tenant selected by the v0.3.0 authority. Migration switches the authority format and mutation credentials at one publication boundary. [Integration design](design.md)
- The v0.3.0 crypto scope follows the 29 release requirements. The nine v0.4.0 crypto requirements remain scheduled for the follow-on release. [Ranked crypto requirements](../../../out/MASTER-REQUIREMENTS.md#ranked-ears-requirements)
- The 31 `DMT` requirements preserve the X.509 design and original acceptance controls. The `ALG`, `seal`, `sign`, and `pilot` clauses cover the vocabulary and its acceptance profiles. [Requirement index](requirement-sources.tsv)
- Acceptance requires implementation evidence for the exact release candidate. [Implementation and verification tasks](tasks.md)
