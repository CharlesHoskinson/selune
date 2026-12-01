# OpenSpec Proposal: Selûne Cardano Conway Ledger Rebuild & Reference Oracle Suite

## Why

Stage 3 exercises the complete Selûne cryptographic, execution, storage, simulation, and formal-assurance stack on a real production blockchain transition system: the Cardano Conway-era ledger (`CIP-1694` on-chain governance plus extended UTxO and Plutus script-hook accounting). Rebuilding the Conway state transition systems (STS) inside Selûne dogfoods `libs/crypto_core`, `libs/crypto_codec`, `libs/crypto_ecdsa` (Stage 2 `Secp256k1Cip49`), `libs/crypto_execution` (`UtxoProfile`), `libs/crypto_store`, `libs/crypto_vm`, `libs/protocol_vocab`, `libs/sim`, `libs/mars`, `moon prove`, Quint, and Lean 4 against a pinned upstream Haskell reference oracle snapshot (`IntersectMBO/cardano-ledger` commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`).

All transition rules, canonical CBOR codecs, governance arithmetic, and verification boundaries live in pure MoonBit inside this repository and target bit-for-bit identical execution across `native`, `wasm`, `wasm-gc`, and `js` (`SCR-008`), following the six-gate cryptographic workflow (`G0 Pin -> G1 Model -> G2 Split -> G3 Build -> G4 Evidence -> G5 Release`).

## Reference Oracle Pin

Upstream Haskell Conway STS rule sources (14 rule modules) and Imp reference test suites (7 spec modules) are copied verbatim under Apache-2.0 (`LICENSE` and `NOTICE` preserved intact) into `examples/oracles/cardano-ledger/conway/`, pinned by exact commit SHA and file digests in `examples/oracles/cardano-ledger/MANIFEST.sha256` (commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`, manifest SHA-256 `f26a3c31c41a52b132c303fa2fcac2f720ed6e67223c4f1a999610a38a7c7bd3`).

## Phased Architecture & Selûne Module Dogfooding

| Phase | Conway STS Rules & Scope | Selûne Libraries & Verification Tools Exercised |
| --- | --- | --- |
| **Phase 1: UTxO & Script Boundary** | Canonical CBOR framing, `UTXO`, `UTXOS`, `UTXOW`, Ada value conservation, min-fee & ref-script tiering, deterministic `Phase2Invalid` collateral settlement, metered Plutus script-hook + CIP-49 ECDSA builtin | `libs/crypto_codec`, `libs/crypto_core`, `libs/crypto_ecdsa` (`Secp256k1Cip49`), `libs/crypto_vm`, `moon prove` (Ada & fee kernels) |
| **Phase 2: Certificates & Delegation** | `CERTS`, `CERT`, `DELEG`, `POOL`, `GOVCERT` (stake keys, pool registration/retirement, DRep reg/unreg/update, CC cold-to-hot authorization & irreversible resignation, DRep voting/dormant expiry) | `libs/crypto_core`, `libs/crypto_codec`, `libs/protocol_vocab`, `libs/crypto_store` |
| **Phase 3: CIP-1694 Governance & Epoch** | `GOV`, `RATIFY`, `ENACT`, `EPOCH` (deposits, guardrails script hash, bootstrap vs post-bootstrap voting, CC/SPO/DRep rational thresholds, delaying actions, 7 action enactments, `SNAP`/`POOLREAP`/deposit return/`totalObligation` reconciliation) | `libs/protocol_vocab`, `libs/sim`, `moon prove` (rational threshold kernels), Quint (bounded governance/epoch model + mutants), Lean 4 (ratification & conservation proofs) |
| **Phase 4: Block Composition & Assurance** | `LEDGER`, `BBODY`, ordered parallel execution parity, authenticated SMT ledger commitments, differential Imp oracle parity, 4-target determinism evidence | `libs/crypto_execution` (`UtxoProfile`), `libs/crypto_store`, `libs/sim`, `libs/mars`, `SCR-008` cross-target suite |

## Scope & Target Matrix

| Component | `native` | `wasm` | `wasm-gc` | `js` | Notes |
| --- | --- | --- | --- | --- | --- |
| Conway STS (`UTXO`..`BBODY`), CBOR codec, SMT state root | Supported | Supported | Supported | Supported | Pure deterministic MoonBit; bit-for-bit identical ledger state roots, events, and predicate failures across all 4 targets (`SCR-008`). |
| CIP-49 `verifyEcdsaSecp256k1Signature` hook | Supported | Supported | Supported | Supported | Delegates directly to `libs/crypto_ecdsa` `Secp256k1Cip49` (64-byte raw `r \|\| s`, 33-byte compressed key, strict low-$S$, prehashed 32-byte digest). |
| Differential Imp oracle runner & `moon prove` / Quint / Lean 4 | Supported | N/A | N/A | N/A | Verification harnesses run on host toolchains; compiled MoonBit test vectors execute across all 4 targets. |

## Explicit Out-Of-Scope Ledger (G0)

- **OOS-01 (Ouroboros Consensus Networking):** Full Praos chain selection, VRF slot-leader election, ChainSync, BlockFetch, TxSubmission, KeepAlive, and peer-to-peer Diffusion networking are out of scope. Block entry starts at validated `BBODY` / `LEDGER` inputs plus epoch-boundary ticks.
- **OOS-02 (Full UPLC Interpreter):** A full Untyped Plutus Core (UPLC) CEK evaluator and cost-model interpreter are out of scope. Phase-2 validation executes through a metered, deterministic Plutus script-hook boundary in `libs/crypto_vm` coupled to the real CIP-49 `verifyEcdsaSecp256k1Signature` cryptographic builtin from `libs/crypto_ecdsa`.
- **OOS-03 (Byron Bootstrap & Pre-Conway Historical Replay):** Byron addresses, redeem UTxOs, epoch boundary blocks (EBBs), and historical Shelley/Allegra/Mary/Alonzo/Babbage era transitions prior to Conway entry are out of scope. Ledger initialization begins at a Conway-era genesis or snapshot state.
- **OOS-04 (Off-Chain Wallet & Mempool Gossip):** Live mainnet node sync, mempool eviction/gossip policy, fee coin-selection/balancing, and production wallet key custody are out of scope.

## Capabilities

### New Capabilities

- `cardano-conway` specifies the 24 normative Conway ledger clauses (`CLG-001`..`CLG-024`) mapping exact Haskell STS rules, CIP-1694 governance semantics, CIP-49 script verification, deterministic execution parity, and formal verification obligations. See [Cardano Conway Specification](specs/cardano-conway/spec.md).

## Spec Precedence & Non-Upgradable Assumptions

1. **Normative Transition Semantics:** The pinned Conway STS rules in `examples/oracles/cardano-ledger/conway/rules/*.hs` (commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`) together with CIP-1694 and CIP-49 define normative ledger behavior. Any abstraction at the metered Plutus script-hook boundary (`OOS-02`) MUST preserve `UTXOS` `Phase2Valid` / `Phase2Invalid` accounting and be recorded explicitly.
2. **Checked Arithmetic:** All lovelace (`Coin`), deposit, treasury, fee, ExUnits, and governance rational arithmetic MUST use checked non-wrapping integer arithmetic rejecting overflow and negative amounts where Conway requires non-negative values.
3. **Non-Upgradable Assumptions (`libs/mars`):** Cryptographic hardness of Blake2b-256, Ed25519, and `secp256k1` ECDLP (inherited from Stage 2) and faithfulness of the metered Plutus script-hook oracle (`OOS-02`) are recorded as `NonUpgradableEvidence` in the Gate G2 obligation ledger.

## Impact

- Reuses existing Selûne core packages (`crypto_core`, `crypto_codec`, `crypto_ecdsa`, `crypto_execution`, `crypto_store`, `crypto_vm`, `protocol_vocab`, `sim`, `mars`) without weakening any Stage 1 or Stage 2 security invariant.
- Adds pinned Apache-2.0 Haskell reference oracle files under `examples/oracles/cardano-ledger/` for differential testing and specification traceability.
- Establishes Gate G0 requirements (`CLG-001`..`CLG-024`) prior to Gate G1 Quint modeling, Gate G2 `obligations.mars` + Lean 4/proof splitting, and Gate G3 MoonBit implementation.
