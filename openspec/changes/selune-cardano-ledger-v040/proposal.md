# Add the production Cardano ledger track

## Why

The demonstration Conway ledger and its existing evidence provide a baseline for integration. The production claim requires pins and parity receipts for actual ledger and Plutus behavior. A typed failure, its order and its payload are part of that claim.

## What changes

- Add seven capability specifications and a DrWatt and MARS binding for the 67 numbered clauses (`CL-REQ-001–009`, `CL-REQ-010–018`, `CL-REQ-020–029`, `CL-REQ-030–039`, `CL-REQ-040–049`, `CL-REQ-050–059`, `CL-REQ-060–068`) in `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md`. Preserve the assigned IDs, UIDs and exact statements.
- Pin Babbage, Conway and Dijkstra wire inputs along with Plutus, node, Cardano base cryptography and native library sources (`CL-REQ-007`), blocking unresolved source disagreements (`CL-REQ-008`) and invalid factory receipts (`CL-REQ-009`). Implement Conway parity and qualify Dijkstra against a pre-activation baseline pinned by commit and protocol version in a separately declared pre-activation scope until an eligible live interval exists. Replay both declared era transitions (`CL-REQ-029`) and active block predicates (`CL-REQ-068`).
- Qualify wire protocol-valid envelopes (`CL-REQ-018`), rewards, governance, Plutus V1–V3 and isolated Safe Multicore under a serial commit contract with canonical pre-state preservation, serial recovery for authorized work and typed cancellation for withdrawn work (`CL-REQ-037`, `CL-REQ-039`).
- Qualify Cardano profile integration using the shared operation IDs, the digest-pinned CFP-021 activation record, M1-pinned Praos ECVRF construction and proof-length profiles (`CL-REQ-044`), and target-qualified guarded custody (`CL-REQ-047`).
- Require differential and live replay coverage for each advertised matrix cell (`CL-REQ-052`, `CL-REQ-057`) and field-sensitive consensus state projection controls (`CL-REQ-059`). Freeze the nonempty parity matrix per advertised claim at M1 (`CL-REQ-058`) and verify its exact scope again at M6.

## Reserved requirement IDs

`CL-REQ-019` remains reserved and unassigned. It carries no obligation. The registry owner must approve a source entry before `CL-REQ-019` can be used.

## Scope

The v0.4.0+ claim names the pinned era, protocol versions, networks, targets and replay intervals. Babbage is a wire compatibility and translation input. Declare Conway and Dijkstra live claims only where eligible intervals exist. Peer networking, chain selection and block production remain outside this change. Praos VRF and KES are interfaces at the node boundary.

## Impact

The change extends `libs/cardano_ledger`, `libs/cardano_cek` and their conformance tools. It consumes versioned job and reply frames from `libs/silverfire_mt` and profile capabilities from Silverfire. Existing demonstration inputs and receipts retain their original scope.
