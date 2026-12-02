# Add the production Cardano ledger track

## Why

The demonstration Conway ledger and its existing evidence provide a baseline for integration. The production claim requires pins and parity receipts for actual ledger and Plutus behavior. A typed failure, its order and its payload are part of that claim.

## What changes

- Add seven capability specifications and a DrWatt and MARS binding for the 59 numbered clauses in `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md`. Preserve the assigned IDs and exact statements.
- Pin Babbage, Conway and Dijkstra wire inputs. Implement Conway parity and qualify Dijkstra against a pre-activation baseline pinned by commit and protocol version. Dijkstra coverage is fixture-only until an eligible interval exists. Replay both declared era transitions.
- Qualify rewards, governance, Plutus V1–V3 and isolated Safe Multicore under a serial commit contract.
- Qualify Cardano profile integration using the shared operation IDs and the digest-pinned CFP-021 activation record.
- Require differential and live replay coverage for each advertised matrix cell. Freeze the proposed nonempty matrix at M1 and verify its exact scope again at M6.

## Reserved requirement IDs

CL-REQ-007–009, CL-REQ-018–019, CL-REQ-039 and CL-REQ-058–059 are reserved. They carry no obligation. The registry owner must approve a source entry before an ID can be used.

## Scope

The v0.4.0+ claim names the pinned era, protocol versions, networks, targets and replay intervals. Babbage is a wire compatibility and translation input. Declare Conway and Dijkstra live claims only where eligible intervals exist. Peer networking, chain selection and block production remain outside this change. Praos VRF and KES are interfaces at the node boundary.

## Impact

The change extends `libs/cardano_ledger`, `libs/cardano_cek` and their conformance tools. It consumes versioned job and reply frames from `libs/silverfire_mt` and profile capabilities from Silverfire. Existing demonstration inputs and receipts retain their original scope.
