# Modeling a ledger in Selûne: the Cardano Conway rules

Selûne treats a ledger as a set of transition rules, and every rule makes claims that need their own evidence. A test replay shows that the hand-ported upstream scenarios produce the expected states. Exact arithmetic on every input needs a proof. A governance invariant over every reachable state needs a model check, and a model check needs mutants that break it. The workflow below assigns that evidence before any ledger code exists.

The Conway-era Cardano ledger is the worked example. It uses Silverfire, the Selûne cryptography library, for the CIP-49 signature builtin and canonical encodings. Silverfire also supplies the execution schedules, the state commitments and the category diagrams. The sources are in `openspec/changes/selune-cardano-ledger/`. The code is in `libs/cardano_ledger/`. The interactive lab at `site/cardano-lab/` runs the compiled ledger in the browser.

## The six gates

Work moves through six gates in order: `G0 Pin`, `G1 Model`, `G2 Split`, `G3 Build`, `G4 Evidence` and `G5 Release`. A gate does not open until the gate before it is closed. The ECDSA workflow in [ECDSA-MODELING-WORKFLOW.md](ECDSA-MODELING-WORKFLOW.md) uses the same gates.

### G0 Pin: fix what the code must agree with

G0 pins the upstream rules by digest. The reference is `IntersectMBO/cardano-ledger` at commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`. Fourteen Conway rule modules and seven `Imp` test modules are copied under Apache-2.0 into `examples/oracles/cardano-ledger/conway/`, with `LICENSE` and `NOTICE` intact.

The manifest `examples/oracles/cardano-ledger/MANIFEST.sha256` lists a digest for each of the 23 files. The manifest itself has SHA-256 `f26a3c31c41a52b132c303fa2fcac2f720ed6e67223c4f1a999610a38a7c7bd3`. A change to any rule file breaks `sha256sum -c`, and every scenario traced to that file must be checked again.

The specification states 24 clauses, `CLG-001` to `CLG-024`, in EARS form. Each rule clause names the Haskell rule it follows. The last four clauses fix parallel parity, four-target determinism, the model and the proofs. CIP-1694 fixes governance, and CIP-49 fixes the signature builtin.

G0 also writes the out-of-scope ledger. These areas are outside the build:

- Exclusion `OOS-01` covers Ouroboros consensus and networking.
- Exclusion `OOS-02` covers a full UPLC interpreter.
- Exclusion `OOS-03` covers Byron and pre-Conway replay.
- Exclusion `OOS-04` covers wallets and the mempool.

Ledger state starts at a Conway genesis or snapshot, and blocks enter at `BBODY`.

### G1 Model: state the rules where a machine can check them

G1 produces a bounded model and a set of unbounded theorems.

The Quint file `models/quint/cardano_conway.qnt` models `GOV`, `RATIFY`, `ENACT`, `EPOCH`, DRep expiry and dormancy, delaying actions, Phase-2 staging and deposit obligations. Eight invariants make up `invAll`:

| Invariant | Rule it checks |
|---|---|
| `invGlobalAdaConserved` | Global Ada equals its initial supply after every step. |
| `invDepositMatchesObligations` | `utxosDeposited` equals the total obligations of accounts, DReps and live proposals. |
| `invPhase2InvalidNoGovLeak` | A `Phase2Invalid` transaction commits no governance change. |
| `invValidationTagChecked` | A transaction whose `isValid` flag disagrees with script evaluation never commits. |
| `invZeroDenomRejected` | A positive threshold over a zero denominator never ratifies. |
| `invSingleDelayingAction` | At most one delaying action enacts per epoch. |
| `invInsertionOrderTies` | Proposals of equal priority keep insertion order. |
| `invPureRefInputPreserved` | Reference inputs stay in the UTxO set. |

Three witnesses show that the interesting states are reachable: `witnessValidTxCommit`, `witnessCollateralSettlement` and `witnessEpochRatifyAndPrune`. An invariant that holds only because the model never reaches the state it guards proves nothing. The witnesses rule that out.

Each of eight mutants in `models/quint/cardano_conway_mutants/` changes one rule and must break one invariant:

| Mutant | Change | Invariant it breaks |
|---|---|---|
| `CM1` | Refund the key deposit from the current parameter | `invGlobalAdaConserved` |
| `CM2` | Skip the refund for pruned siblings | `invDepositMatchesObligations` |
| `CM3` | Leak a staged governance update on `Phase2Invalid` | `invPhase2InvalidNoGovLeak` |
| `CM4` | Skip the `ValidationTagMismatch` check | `invValidationTagChecked` |
| `CM5` | Cross-multiply without the zero-denominator guard | `invZeroDenomRejected` |
| `CM6` | Drop the delaying-action lock | `invSingleDelayingAction` |
| `CM7` | Sort equal-priority ties by `GovActionId` | `invInsertionOrderTies` |
| `CM8` | Delete reference inputs with spend inputs | `invPureRefInputPreserved` |

The Lean file `spec/cardano_conway_proofs.lean` states the same rules without a bound. The audit file `ProofAudit.lean` audits 18 of its declarations in four groups:

- C1: global Ada and multi-asset conservation on the valid and collateral paths, plus refund conservation at the epoch boundary.
- C2: the exact rational threshold, the zero-denominator rejection, zero-threshold acceptance and monotonicity in yes votes. A witness at `t = 2^61 − 1` shows that signed 64-bit cross-multiplication overflows, which is why the kernel widens.
- C3: delaying-action isolation and the single refund per pruned proposal.
- C4: reference inputs survive both the valid and the collateral frames.

Four of the 18 are controls. Each control states that a broken variant fails. The control `ratify_unguarded_zero_denom_bug`, for example, shows that the cross-multiplication without the guard accepts a vote that the guarded rule rejects.

### G2 Split: one claim, one lane of evidence

G2 writes `obligations.mars`. Each row backs one claim with one primary lane: `moon-prove`, `lean4`, `quint`, `oracle-replay`, `sim-parity` or `NonUpgradableEvidence`. The module has 61 rows. Coverage binds every clause `CLG-001` to `CLG-024` to at least one row.

Two assumptions stay `NonUpgradableEvidence`. The first, `A1_ScriptHookFidelity`, assumes that the metered script hook in `libs/crypto_vm` reports pass, fail and ExUnits as a full Plutus evaluator would. The second, `A2_CryptoHardnessConway`, assumes the hardness of Blake2b-256, Ed25519 and `secp256k1`. No test, model or proof can raise either one.

Three implementation rows cover Byron addresses, full UPLC evaluation and Schnorr builtins. Each row has the status `blocked` and states that its feature is intentionally `unsupported`. No evidence lane claims them.

A bounded Quint run records `passed`, never `proved`. A replay of hand-ported scenarios records `passed`, never a GHC-executed differential result.

### The interrogation before the code

Before G3, three specialists question the specification: a Formal Methods Engineer, a Cryptographer and an Algebraist. Each question has an id, `CLG-FM-Q1` to `CLG-ALG-F4`, and `qa-3roles.md` records the answer that the code must follow. The answers fix six decisions.

**Transition order.** In `Ledger.hs` lines 383 to 457, a valid transaction drains withdrawals, runs `CERTS` and then `GOV`. The rule `GOV` sees the certificate state after certificates apply. The chain `UTXOW → UTXO → UTXOS` then receives the certificate state from before `CERTS`, so refunds read the deposit stored at registration. The withdrawal checks also read the state from before `CERTS`, so one transaction can deregister an account and withdraw all of its funds.

**Phase-2 validity.** On `Phase2Valid`, every effect commits together. On `Phase2Invalid`, only collateral settles: `U' = (U \ C) ∪ O_c`. Net Ada collateral goes to the fees, the return output lands at `TxIx = outputs.length()`, and certificates, votes, proposals, withdrawals and donations are dropped. A Phase-1 failure or a `ValidationTagMismatch` leaves the parent state root unchanged.

**CIP-49: error against false.** The script hook calls `verify_secp256k1_cip49` from Silverfire's `crypto_ecdsa`. Wrong lengths or an invalid, off-curve or hybrid key raise `MalformedInputError`, and the script aborts. A well-formed signature that is high-S, has `r` or `s` out of range or fails the equation returns false. A script can branch on false. It cannot branch on an error.

**Conservation.** Coin and token quantities are non-negative `UInt64`, summed in widened 128-bit arithmetic. The preservation equation is `consumed = inputs + stored refunds + withdrawals + minted = outputs + fee + deposits + donation + burned = produced`. Collateral may hold native tokens only when the return output restores every one, and the check `collateralBalance × 100 ≥ fee × collateralPercentage` runs in widened unsigned arithmetic.

**Ratification.** Priority runs `NoConfidence`, `UpdateCommittee`, `NewConstitution`, `HardForkInitiation`, `ParameterChange`, `TreasuryWithdrawals`, `InfoAction`. Equal-priority proposals keep `OMap` insertion order. The zero-denominator guard follows `Ratify.hs` lines 132, 177 and 235. An absent or zero threshold accepts, a positive threshold over a zero denominator rejects, and otherwise the comparison is `yes × den ≥ denom × num` in widened arithmetic. Lineage is per purpose, a delaying action halts the fold, and every pruned or expired proposal returns its deposit once.

**Provenance and parallel conflicts.** Every corpus scenario carries `hand_ported_from_haskell_imp`, traced to an `Imp` file and line, or `unsupported_oos_uplc`. Parallel read and write sets cover spend, collateral and reference inputs, collateral returns, reward accounts, governance keys, the dormant-epoch counter and the block caps.

### G3 Build: code against the decisions

The directory `libs/cardano_ledger` holds the MoonBit package `hoskinson/selune_cardano_conway@0.3.0`. It implements the Conway rules from `UTXO` to `BBODY` and builds on these parts of Silverfire:

- The CIP-49 verifier, from `crypto_ecdsa`.
- Canonical encodings and widened arithmetic, from `crypto_codec` and `crypto_core`.
- The `UtxoProfile` schedules, from `crypto_execution`.
- The sparse Merkle tree that commits each state root, from `crypto_store`.
- The metered script hook, from `crypto_vm`.

The prover `moon prove` checks the arithmetic kernels in `proofs/cardano/conway_kernels.mbt`: checked addition, value conservation, donation gating, minimum fee, widened collateral, the rational threshold and epoch reconciliation.

The block executor runs each block under five schedules: `Serial`, `ParallelPrecheck(2)`, `SpeculativeInOrder(2)`, `SpeculativeReverse(2)` and `SpeculativeWithFaults(2)`. The predicate `parity_root_equals_serial` is true only when every schedule reaches the serial state root and the faulted schedule also reaches the serial receipt root.

The canonical four-epoch trace enacts a `NewConstitution`, which delays its successor, then a `TreasuryWithdrawals`, and lets an `InfoAction` expire. Its final root is `4e774b04be41c5bc3e736a5d80648c8476e715af1858b2bddbc6e63bf2fce5a6` on `native`, `wasm`, `wasm-gc` and `js`.

### G4 Evidence: run every lane

Each lane has a command and a pass condition. All commands run from the repository root. The table below records the original release-baseline evidence runs (captured on MoonBit 1.0 RC1, Lean `4.35.0`, and Quint `0.35.0`).

| Lane | Command | Result |
|---|---|---|
| `moon prove` | `./bin/selune mars verify-proof-receipt --receipt <receipt> --policy <policy>` for `default` and `machine-int` | `ok:true`, 14 of 14 goals `proved` on each prelude. A receipt checked against the other prelude's policy is rejected. |
| Quint 0.35.0 | `quint test models/quint/cardano_conway.qnt --main cardano_conway`, then `quint run … --invariant invAll --max-steps 24 --max-samples 2000 --seed 67` | Eight runs pass, `invAll` holds, all three witnesses are reachable, and each mutant violates its invariant. |
| Lean 4.35.0 (baseline) | `lake build ProofAudit` in `spec/` | `PROOF_AUDIT_OK: 89/89`, axioms limited to `propext`, `Classical.choice` and `Quot.sound`, 0 sorry. |
| MARS 1.0 | `./bin/selune mars check openspec/changes/selune-cardano-ledger/obligations.mars --fresh` | 61 rows, 0 diagnostics, 0 stale sources. Coverage 24 of 24. |
| Imp replay | `sha256sum -c MANIFEST.sha256` in `examples/oracles/cardano-ledger/`, then `moon test --target <t> --frozen -p hoskinson/selune_cardano_conway` in `libs/cardano_ledger/` | 23 of 23 files match. 25 of 25 tests pass on each target. |

The receipt files are in `openspec/changes/selune-cardano-ledger/receipts/`. At the recorded RC1 baseline, `proofs-cardano.default.proof-receipt.json` had SHA-256 `719f53187a67d284299765ec2ec2350fa874a0b67e961bc97f8f076e98149ce9` and `proofs-cardano.machine-int.proof-receipt.json` had SHA-256 `b72d87b193a3639f393a812216088ff7ee17dc1fc02e97be19755f1543cc864d`.

**Live RC3 toolchain pins:** Current [`toolchain.lock`](../toolchain.lock) pins MoonBit `v1.0.0-rc3+59b6157b9` (`moon 0.1.20261218`), `lean 4.36.0` (matching `spec/lean-toolchain`), `quint 0.35.0`, `z3 5.5.0`, `cvc5 1.5.0`, `bitwuzla 0.11.1`, and `mars1 1.1.0` (the Conway MARS ledger under `openspec/changes/selune-cardano-ledger/` now declares `mars 1.1`). On Linux, [`scripts/install-locked-tools.sh`](../scripts/install-locked-tools.sh) installs the locked `moonbit`, `z3`, `cvc5`, and `clang` binaries into a private prefix. Re-running G4 on RC3 requires regenerating receipts against those pins; the recorded RC1 receipts remain historical baseline records.

### G5 Release: bind the evidence to the rows

Release binds each lane's evidence into the rows it backs. The command `./bin/selune mars status --fresh --json` reads every row status and reports `release_ready` for the module.

The lab at `site/cardano-lab/` shows the build in a browser. It runs the compiled ledger on the UTxO, collateral and CIP-49 scenarios, the conservation check, the three-body ratification tally and the four-epoch trace. It also renders the `conway-ledger-sts` and `conway-ratify-functor` diagrams through `silverfire_cat`, with the counterfactuals that the checker rejects.
