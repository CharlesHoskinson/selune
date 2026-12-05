# Capability Specification: Cardano Conway Ledger (`cardano-conway`)

## Purpose

Defines the normative Conway-era Cardano ledger transition requirements (`CLG-001`..`CLG-024`) for Selûne Stage 3, bound directly to the pinned upstream Haskell `IntersectMBO/cardano-ledger` oracle snapshot at commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0` (`examples/oracles/cardano-ledger/MANIFEST.sha256`).

## ADDED Requirements

<!-- 1. Encoding, UTxO, Fee, Collateral & Script Verification -->

### Requirement: CLG-001 Canonical CBOR Framing and Domain-Separated Digests
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxo.hs`, `Bbody.hs`
- **Selûne Bindings:** `libs/crypto_codec`, `libs/crypto_core`
- **EARS:** WHEN encoding or decoding a Conway transaction, witness set, certificate, governance procedure, or block body, THE ledger codec SHALL enforce canonical CBOR serialization via `libs/crypto_codec` and compute transaction IDs, script-integrity hashes, and era-independent block-body hashes via `libs/crypto_core` without trailing bytes or non-minimal integer lengths.

#### Scenario: Non-canonical transaction framing rejected
- **WHEN** a decoder receives a transaction body with non-minimal CBOR length encoding or trailing garbage bytes
- **THEN** decoding fails deterministically before `UTXO` transition entry with a canonical codec error.

### Requirement: CLG-002 UTXO Input, Validity Interval, Network, Min-UTxO, and Disjoint Reference Inputs
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxo.hs` (`conwayUtxoTransition`, `ConwayUtxoPredFailure`), `examples/oracles/cardano-ledger/conway/imp/UtxoSpec.hs`
- **EARS:** WHEN `UTXO` validates a Conway transaction against `UtxoEnv` and `UTxOState`, THE ledger SHALL reject empty input sets (`InputSetEmptyUTxO`), missing UTxO inputs (`BadInputsUTxO`), slots outside the transaction validity interval (`OutsideValidityIntervalUTxO`, `OutsideForecast`), oversized transactions or outputs (`MaxTxSizeUTxO`, `OutputTooBigUTxO`, `OutputBootAddrAttrsTooBig`), network mismatches (`WrongNetwork`, `WrongNetworkWithdrawal`, `WrongNetworkInTxBody`), under-funded outputs (`BabbageOutputTooSmallUTxO`), and inputs appearing in both spend inputs and reference inputs (`BabbageNonDisjointRefInputs`).

#### Scenario: Reference input overlaps spend input
- **WHEN** a transaction lists the same `TxIn` in both `inputs` and `referenceInputs`
- **THEN** `UTXO` rejects the transaction with `BabbageNonDisjointRefInputs` and leaves `UTxOState` unchanged.

### Requirement: CLG-003 Checked Ada Value Preservation and Treasury Donation Accounting
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxo.hs` (`ValueNotConservedUTxO`, `updateTreasuryDonation`), `examples/oracles/cardano-ledger/conway/imp/UtxoSpec.hs`
- **EARS:** WHEN `UTXO` evaluates a `Phase2Valid` Conway transaction, THE ledger SHALL verify using checked non-wrapping integer arithmetic that consumed value equals produced value (`sum(in) + refund + withdraw == sum(out) + fee + deposit + donation`, where `donation == 0` yields `sum(in) + refund + withdraw == sum(out) + fee + deposit`), rejecting any mismatch with `ValueNotConservedUTxO` and rejecting negative output values, negative fees, or negative donations; upon valid transition `UTXO` SHALL accumulate `treasuryDonation` into `utxosDonation` only when `isPhase2Valid == Phase2Valid`.

#### Scenario: Value wraparound and treasury donation conservation
- **WHEN** a transaction attempts either `Int64` output wraparound or omits its `treasuryDonation` from input funding
- **THEN** checked arithmetic rejects the transaction with `ValueNotConservedUTxO` (or overflow error) and `utxosDonation` is unchanged; on `Phase2Invalid`, `utxosDonation` SHALL NOT be credited.

### Requirement: CLG-004 Deterministic Min-Fee, ExUnits Cap, and Reference-Script Size Tiering
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxo.hs` (`FeeTooSmallUTxO`, `ExUnitsTooBigUTxO`), `examples/oracles/cardano-ledger/conway/rules/Ledger.hs` (`validateRefScriptSize`, `ConwayTxRefScriptsSizeTooBig`), `examples/oracles/cardano-ledger/conway/imp/UtxoSpec.hs`
- **EARS:** WHEN validating transaction fees and resource budgets, THE ledger SHALL compute deterministic Conway minimum fees (base linear fee + script ExUnits fee + tiered reference-script byte fee) using checked arithmetic, rejecting insufficient fees with `FeeTooSmallUTxO`, transaction ExUnits exceeding `ppMaxTxExUnits` with `ExUnitsTooBigUTxO`, and cumulative reference-script bytes exceeding `ppMaxRefScriptSizePerTx` with `ConwayTxRefScriptsSizeTooBig`.

#### Scenario: Transaction reference-script size exceeds per-tx protocol parameter
- **WHEN** the total serialized size of reference scripts resolved from inputs and reference inputs exceeds `ppMaxRefScriptSizePerTx`
- **THEN** `LEDGER` fails with `ConwayTxRefScriptsSizeTooBig` reporting actual and maximum byte counts.

### Requirement: CLG-005 UTXOS Phase-2 Validity Tag and Deterministic Collateral Settlement
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxos.hs` (`utxosTransition`, `ConwayUtxosPredFailure`), `examples/oracles/cardano-ledger/conway/rules/Utxo.hs` (`InsufficientCollateral`, `CollateralContainsNonADA`, `TooManyCollateralInputs`, `NoCollateralInputs`, `IncorrectTotalCollateralField`, `ScriptsNotPaidUTxO`), `examples/oracles/cardano-ledger/conway/imp/UtxoSpec.hs`
- **EARS:** WHEN `UTXOS` evaluates phase-2 scripts on a transaction carrying `isPhase2Valid`, THE ledger SHALL reject tag disagreements with `ValidationTagMismatch` and script-collection errors with `CollectErrors`; IF `isPhase2Valid == Phase2Invalid` and script evaluation fails as declared, THE ledger SHALL consume only the validated ADA-only collateral inputs (crediting optional collateral return output and adding net collateral to `utxosFees`), SHALL enforce collateral count/balance/total-collateral bounds (`NoCollateralInputs`, `TooManyCollateralInputs`, `InsufficientCollateral`, `CollateralContainsNonADA`, `IncorrectTotalCollateralField`), and SHALL leave normal spend UTxOs, certificates, governance state, and `utxosDonation` unmodified.

#### Scenario: Declared Phase2Invalid script failure settles collateral only
- **WHEN** a script fails evaluation on a transaction flagged `Phase2Invalid` with valid collateral inputs and collateral return
- **THEN** `UTXOS` emits `FailedPlutusScriptsEvent`, removes collateral inputs from `UTxO`, inserts any collateral return output, adds net collateral to `utxosFees`, and preserves all regular outputs and governance state unchanged.

### Requirement: CLG-006 UTXOW Witness, Metadata, Script-Integrity Hash, Datum, and Redeemer Checks
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxow.hs` (`ConwayUtxowPredFailure`), `examples/oracles/cardano-ledger/conway/imp/UtxowSpec.hs`
- **EARS:** WHEN `UTXOW` validates transaction witnesses prior to delegating to `UTXO`, THE ledger SHALL verify all required VKey and native/Plutus script witnesses (`InvalidWitnessesUTXOW`, `MissingVKeyWitnessesUTXOW`, `MissingScriptWitnessesUTXOW`, `ScriptWitnessNotValidatingUTXOW`, `ExtraneousScriptWitnessesUTXOW`, `MalformedScriptWitnesses`, `MalformedReferenceScripts`), auxiliary metadata hash consistency (`MissingTxBodyMetadataHash`, `MissingTxMetadata`, `ConflictingMetadataHash`, `InvalidMetadata`), required and supplemental datums (`MissingRequiredDatums`, `NotAllowedSupplementalDatums`, `UnspendableUTxONoDatumHash`), exact redeemers (`MissingRedeemers`, `ExtraRedeemers`), and script integrity / protocol-parameter view hashes (`PPViewHashesDontMatch`, `ScriptIntegrityHashMismatch`).

#### Scenario: Script integrity hash mismatch rejected before UTXO update
- **WHEN** a transaction's supplied `scriptIntegrityHash` differs from the hash of its redeemers, datums, and active cost-model language views
- **THEN** `UTXOW` rejects the transaction with `PPViewHashesDontMatch` or `ScriptIntegrityHashMismatch`.

### Requirement: CLG-007 Metered Plutus Script-Hook Boundary and CIP-49 ECDSA Verification
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxos.hs` (`conwayEvalScriptsTxValid`), CIP-49 (`verifyEcdsaSecp256k1Signature`)
- **Selûne Bindings:** `libs/crypto_vm`, `libs/crypto_ecdsa` (`Secp256k1Cip49`)
- **EARS:** WHEN `UTXOS` invokes a Plutus phase-2 validator through the metered `libs/crypto_vm` script-hook boundary, THE runtime SHALL enforce deterministic step/memory ExUnits metering and SHALL execute `verifyEcdsaSecp256k1Signature` exclusively via `libs/crypto_ecdsa` under the `Secp256k1Cip49` profile (33-byte compressed `secp256k1` public key, 32-byte `Prehashed32` digest, 64-byte raw `r || s`, strict low-$S$ $1 \le s \le \lfloor n/2 \rfloor$), rejecting malformed inputs or high-$S$ signatures deterministically across all targets.

#### Scenario: High-S or malformed CIP-49 signature fails script hook
- **WHEN** a Plutus script hook invokes `verifyEcdsaSecp256k1Signature` with a valid `secp256k1` signature whose scalar $s > \lfloor n/2 \rfloor$ or with a 65-byte uncompressed key
- **THEN** `Secp256k1Cip49` returns `false`/error deterministically, triggering `ValidationTagMismatch` (if flagged `Phase2Valid`) or collateral settlement (if flagged `Phase2Invalid`).

<!-- 2. Certificates, Delegation, Pools & Governance Certificates -->

### Requirement: CLG-008 CERTS and CERT Ordered Left-to-Right Certificate Fold
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Certs.hs` (`conwayCertsTransition`, `ConwayCertsPredFailure`), `examples/oracles/cardano-ledger/conway/rules/Cert.hs` (`ConwayCertPredFailure`), `examples/oracles/cardano-ledger/conway/imp/CertsSpec.hs`
- **EARS:** WHEN `CERTS` processes a transaction's certificate sequence, THE ledger SHALL fold certificates strictly left-to-right through `CERT`, dispatching each certificate to `DELEG` (`DelegFailure`), `POOL` (`PoolFailure`), or `GOVCERT` (`GovCertFailure`) so earlier certificates in the same transaction are visible to later certificates and rollback atomically on any predicate failure.

#### Scenario: Register-then-delegate in a single transaction succeeds; reverse order fails
- **WHEN** a transaction contains `[RegStakeKey c, DelegateStake c p]`
- **THEN** `CERTS` succeeds via left-to-right state threading, whereas `[DelegateStake c p, RegStakeKey c]` fails with `DelegFailure (StakeKeyNotRegisteredDELEG c)`.

### Requirement: CLG-009 DELEG and POOL Stake Lifecycle and Pool/DRep Delegation
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Deleg.hs` (`conwayDelegTransition`, `ConwayDelegPredFailure`), `examples/oracles/cardano-ledger/conway/rules/Pool.hs` (`ShelleyPoolPredFailure`), `examples/oracles/cardano-ledger/conway/imp/CertsSpec.hs`
- **EARS:** WHEN `DELEG` or `POOL` processes stake and stake-pool certificates, THE ledger SHALL enforce exact key-deposit and refund matching (`IncorrectDepositDELEG`, `DepositIncorrectDELEG`, `RefundIncorrectDELEG`), reject duplicate registration (`DelegAccountAlreadyRegistered`), reject unregistered credentials (`StakeKeyNotRegisteredDELEG`), reject deregistration with non-zero reward balance (`StakeKeyHasNonZeroAccountBalanceDELEG`), and validate target pool/DRep existence (`DelegateeStakePoolNotRegisteredDELEG`, `DelegateeDRepNotRegisteredDELEG`, `POOL` failures).

#### Scenario: Deregistering stake credential with non-zero reward balance fails
- **WHEN** a `UnRegCert` targets a registered stake credential whose reward account balance is greater than zero
- **THEN** `DELEG` rejects the certificate with `StakeKeyHasNonZeroAccountBalanceDELEG`.

### Requirement: CLG-010 GOVCERT DRep Registration, Update, and Deregistration Lifecycle
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/GovCert.hs` (`conwayGovCertTransition`, `ConwayGovCertPredFailure`), `examples/oracles/cardano-ledger/conway/imp/CertsSpec.hs`
- **EARS:** WHEN `GOVCERT` processes DRep certificates, THE ledger SHALL require exact `ppDRepDeposit` on `ConwayRegDRep` (`ConwayDRepIncorrectDeposit`, rejecting duplicates with `ConwayDRepAlreadyRegistered`), compute initial `drepExpiry` via `computeDRepExpiryVersioned`, require registered status on `ConwayUpdateDRep` and `ConwayUnRegDRep` (`ConwayDRepNotRegistered`), require exact refund matching the originally paid `drepDeposit` on `ConwayUnRegDRep` (`ConwayDRepIncorrectRefund`), and remove the deregistered DRep's entry and delegations on deregistration.

#### Scenario: DRep deregistration refund mismatch rejected
- **WHEN** a `ConwayUnRegDRep` certificate specifies a refund coin amount that differs from the DRep's stored `drepDeposit`
- **THEN** `GOVCERT` rejects the transaction with `ConwayDRepIncorrectRefund`.

### Requirement: CLG-011 GOVCERT Constitutional Committee Authorization and Irreversible Resignation
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/GovCert.hs` (`checkAndOverwriteCommitteeMemberState`, `ConwayCommitteeHasPreviouslyResigned`, `ConwayCommitteeIsUnknown`), `examples/oracles/cardano-ledger/conway/imp/GovSpec.hs`
- **EARS:** WHEN `GOVCERT` processes a Constitutional Committee `ConwayAuthCommitteeHotKey` or `ConwayResignCommitteeColdKey` certificate, THE ledger SHALL verify the cold credential belongs to either the current enacted committee or an active `UpdateCommittee` proposal (`ConwayCommitteeIsUnknown`), SHALL reject any certificate for a cold credential that has already resigned (`ConwayCommitteeHasPreviouslyResigned`), and SHALL record hot-key authorization or irreversible resignation in committee state.

#### Scenario: Resigned CC cold key cannot re-authorize a hot credential
- **WHEN** a committee cold key that previously submitted `ConwayResignCommitteeColdKey` submits `ConwayAuthCommitteeHotKey`
- **THEN** `GOVCERT` rejects the certificate with `ConwayCommitteeHasPreviouslyResigned`.

### Requirement: CLG-012 DRep Activity Expiry Extension and Dormant-Epoch Compensation
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Certs.hs` (`updateDormantDRepExpiries`, `updateVotingDRepExpiries`), `examples/oracles/cardano-ledger/conway/rules/Ledger.hs`, `examples/oracles/cardano-ledger/conway/rules/Epoch.hs` (`updateNumDormantEpochs`), `examples/oracles/cardano-ledger/conway/imp/GovSpec.hs`
- **EARS:** WHEN a `Phase2Valid` transaction submits new governance proposals while dormant epochs have accumulated, THE ledger SHALL bump every active DRep's `drepExpiry` by `vsNumDormantEpochs` and reset `vsNumDormantEpochs` to `0`; WHEN a registered DRep casts a vote in `LEDGER`, THE ledger SHALL extend that DRep's `drepExpiry` to `currentEpoch + ppDRepActivity`.

#### Scenario: Dormant epochs preserve DRep active status until proposal arrival
- **WHEN** two epochs pass with zero active governance proposals and a third epoch receives a new proposal
- **THEN** `updateDormantDRepExpiries` adds `2` epochs to every active DRep's `drepExpiry` and resets `vsNumDormantEpochs` to `0`.

<!-- 3. CIP-1694 Governance: GOV, RATIFY, ENACT & EPOCH -->

### Requirement: CLG-013 GOV Proposal Validation, Deposits, Lineage, and Bootstrap Restrictions
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Gov.hs` (`conwayGovTransition`, `ConwayGovPredFailure`), `examples/oracles/cardano-ledger/conway/imp/GovSpec.hs`
- **EARS:** WHEN `GOV` processes proposal procedures, THE ledger SHALL enforce exact `ppGovActionDeposit` (`ProposalDepositIncorrect`), network ID consistency (`ProposalProcedureNetworkIdMismatch`, `TreasuryWithdrawalsNetworkIdMismatch`), non-zero treasury withdrawals (`ZeroTreasuryWithdrawals`), registered return and withdrawal reward accounts (`ProposalReturnAccountDoesNotExist`, `TreasuryWithdrawalReturnAccountsDoNotExist`), well-formed proposals (`MalformedProposal`), non-conflicting and future-expiring committee updates (`ConflictingCommitteeUpdate`, `ExpirationEpochTooSmall`), valid parent `PrevGovActionId` lineage and monotonic hard-fork protocol versions (`InvalidPrevGovActionId`, `ProposalCantFollow`), and Conway bootstrap-phase restrictions (`DisallowedProposalDuringBootstrap`).

#### Scenario: Proposal with wrong deposit or non-existent return account rejected
- **WHEN** a proposal supplies a deposit other than `ppGovActionDeposit` or names an unregistered reward account as its deposit return address
- **THEN** `GOV` fails with `ProposalDepositIncorrect` or `ProposalReturnAccountDoesNotExist`.

### Requirement: CLG-014 GOV Constitution Guardrails Binding and Voter Eligibility
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Gov.hs` (`InvalidGuardrailsScriptHash`, `GovActionsDoNotExist`, `DisallowedVoters`, `VotingOnExpiredGovAction`, `DisallowedVotesDuringBootstrap`, `VotersDoNotExist`, `UnelectedCommitteeVoters`), `examples/oracles/cardano-ledger/conway/imp/GovSpec.hs`
- **EARS:** WHEN `GOV` processes guarded proposals (`ParameterChange`, `TreasuryWithdrawals`) or voting procedures, THE ledger SHALL require the proposal's guardrails script hash to match `geGuardrailsScriptHash` of the enacted constitution (`InvalidGuardrailsScriptHash`) and SHALL verify every vote targets an existing unexpired governance action (`GovActionsDoNotExist`, `VotingOnExpiredGovAction`) from a registered, elected, role-permitted voter allowed in the current bootstrap/post-bootstrap phase (`VotersDoNotExist`, `UnelectedCommitteeVoters`, `DisallowedVoters`, `DisallowedVotesDuringBootstrap`).

#### Scenario: ParameterChange with stale guardrails script hash rejected
- **WHEN** a `ParameterChange` proposal carries a `StrictMaybe ScriptHash` that differs from the current constitution's `constitutionGuardrailsScriptHash`
- **THEN** `GOV` rejects the proposal with `InvalidGuardrailsScriptHash`.

### Requirement: CLG-015 RATIFY Multi-Body Rational Ratification Thresholds
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Ratify.hs` (`committeeAccepted`, `spoAcceptedRatio`, `dRepAcceptedRatio`), `examples/oracles/cardano-ledger/conway/imp/RatifySpec.hs`
- **EARS:** WHEN `RATIFY` tests `acceptedByEveryone` for a governance action using exact rational arithmetic, THE ledger SHALL evaluate all three governing bodies according to action type and protocol phase: (a) Constitutional Committee acceptance discounting expired and resigned members from quorum and enforcing `ppCommitteeMinSize` (with `0` threshold handling matching `RatifySpec.hs`), (b) SPO acceptance `yes / (total - abstain)` applying bootstrap default abstention (except `HardForkInitiation` defaulting `No`) and post-bootstrap default votes via pool reward-account DRep delegation (`AlwaysNoConfidence` voting `Yes` on `NoConfidence`; `AlwaysAbstain` abstaining; otherwise `No`), and (c) DRep acceptance `yes / (yes + no)` including proposal deposits in active stake while excluding `Abstain`, `DRepAlwaysAbstain`, unregistered, and expired (`reCurrentEpoch > drepExpiry`) DReps (`DRepAlwaysNoConfidence` voting `Yes` on `NoConfidence`, `No` otherwise).

#### Scenario: Expired DRep and resigned CC member discounted from quorum
- **WHEN** a DRep's `drepExpiry < reCurrentEpoch` or a CC member has resigned or expired
- **THEN** `RATIFY` excludes that DRep's stake from `dRepAcceptedRatio` and excludes that CC member from both numerator and quorum denominator.

### Requirement: CLG-016 RATIFY Delaying Actions, Ordering, Treasury Solvency, and Expiration
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Ratify.hs` (`ratifyTransition`, `delayingAction`, `prevActionAsExpected`, `validCommitteeTerm`, `withdrawalCanWithdraw`), `examples/oracles/cardano-ledger/conway/imp/RatifySpec.hs`
- **EARS:** WHEN `RATIFY` traverses candidate governance actions in priority order, THE ledger SHALL check `prevActionAsExpected`, `validCommitteeTerm`, `not rsDelayed`, and `withdrawalCanWithdraw` (`sum(withdrawals) <= ensTreasury`); IF a ratified action is a delaying action (`NoConfidence`, `HardForkInitiation`, `UpdateCommittee`, `NewConstitution`), `RATIFY` SHALL set `rsDelayed = True` halting further ratifications in that epoch, and SHALL record any unratified action with `gasExpiresAfter < reCurrentEpoch` in `rsExpired` (including actions delayed past expiration).

#### Scenario: Delaying action blocks same-epoch successor and allows expiration
- **WHEN** a `NewConstitution` proposal is ratified ahead of a subsequent proposal whose `gasExpiresAfter == reCurrentEpoch`
- **THEN** `RATIFY` sets `rsDelayed = True`, skips ratification of the subsequent proposal in that epoch, and expires it once `gasExpiresAfter < reCurrentEpoch`.

### Requirement: CLG-017 ENACT Deterministic Enactment of All Seven CIP-1694 Actions
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Enact.hs` (`enactmentTransition`), `examples/oracles/cardano-ledger/conway/imp/EnactSpec.hs`
- **EARS:** WHEN `ENACT` applies a ratified `GovAction`, THE ledger SHALL transition `EnactState` totally (`PredicateFailure (ENACT) = Void`) across all seven action variants — `ParameterChange` (updating `ensCurPParams` and `ensPrevPParamUpdate`), `HardForkInitiation` (updating `ppProtocolVersion` and `ensPrevHardFork`), `TreasuryWithdrawals` (crediting withdrawal map and deducting exact sum from `ensTreasury`), `NoConfidence` (clearing `ensCommittee` to `SNothing` and updating `ensPrevCommittee`), `UpdateCommittee` (removing members, inserting/updating new members and threshold, updating `ensPrevCommittee`), `NewConstitution` (updating `ensConstitution` and `ensPrevConstitution`), and `InfoAction` (no state mutation).

#### Scenario: Competing UpdateCommittee proposals invalidate sibling lineage
- **WHEN** one of two competing `UpdateCommittee` proposals referencing the same `PrevGovActionId` is enacted
- **THEN** `ENACT` updates `ensPrevCommittee` to the enacted action's ID, and subsequent pruning removes the competing sibling subtree.

### Requirement: CLG-018 EPOCH Boundary Transition Order and Obligation Reconciliation
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Epoch.hs` (`epochTransition`), `examples/oracles/cardano-ledger/conway/imp/RatifySpec.hs`, `EnactSpec.hs`
- **EARS:** WHEN an epoch boundary tick executes `EPOCH`, THE ledger SHALL run sub-transitions in exact upstream order: `SNAP` -> `POOLREAP` -> `extractDRepPulsingState` -> `applyEnactedWithdrawals` -> `proposalsApplyEnactment` (removing enacted, competing sibling subtrees, and expired actions) -> `returnProposalDeposits` (refunding registered return accounts and routing unclaimed deposits to treasury) -> `updateNumDormantEpochs` and `updateCommitteeState` -> transferring `utxosDonation + unclaimed` into `casTreasury` -> recomputing `utxosDeposited = totalObligation certState govState` -> zeroing `utxosDonation` -> `HARDFORK`.

#### Scenario: Unclaimed expired proposal deposit and treasury donations flow to treasury
- **WHEN** an expired proposal's return account was deregistered before epoch boundary and `utxosDonation > 0`
- **THEN** `EPOCH` transfers both the unclaimed deposit and `utxosDonation` into `casTreasury`, resets `utxosDonation` to `0`, and reconciles `utxosDeposited == totalObligation certState govState`.

<!-- 4. Ledger Composition, Block Body, Execution Parity & Formal Assurance -->

### Requirement: CLG-019 LEDGER Phase-2 Gated Composition and Withdrawal Invariants
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Ledger.hs` (`conwayLedgerTransitionTRC`, `ConwayLedgerPredFailure`), `examples/oracles/cardano-ledger/conway/imp/LedgerSpec.hs`, `CertsSpec.hs`
- **EARS:** WHEN `LEDGER` processes a transaction, THE ledger SHALL validate `validateTreasuryValue` (`ConwayTreasuryValueMismatch`), `validateRefScriptSize` (`ConwayTxRefScriptsSizeTooBig`), reward withdrawals (`ConwayWithdrawalsMissingAccounts`, `ConwayIncompleteWithdrawals`, and post-bootstrap `ConwayWdrlNotDelegatedToDRep`), SHALL execute `updateDormantDRepExpiries`, `updateVotingDRepExpiries`, `drainAccounts`, `CERTS`, and `GOV` strictly when `isPhase2Valid == Phase2Valid` (skipping them on `Phase2Invalid`), and SHALL invoke `UTXOW` passing the pre-`CERTS` `certState` in `UtxoEnv` so deregistration deposit refunds are visible to `UTXO` value conservation.

#### Scenario: Post-bootstrap withdrawal from reward account without DRep delegation fails
- **WHEN** a post-bootstrap transaction withdraws non-zero rewards from a stake credential that has no DRep delegation
- **THEN** `LEDGER` rejects the transaction with `ConwayWdrlNotDelegatedToDRep`.

### Requirement: CLG-020 BBODY Block Body Integrity, Resource Caps, and Protocol Version Guard
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Bbody.hs` (`ConwayBbodyPredFailure`)
- **EARS:** WHEN `BBODY` validates a block body before committing `LEDGERS` transitions, THE ledger SHALL enforce exact block body byte size (`WrongBlockBodySizeBBODY`), exact era-independent block body hash (`InvalidBodyHashBBODY`), cumulative block ExUnits `<= ppMaxBBExUnits` (`TooManyExUnits`), cumulative block reference-script bytes `<= ppMaxRefScriptSizePerBlock` (`BodyRefScriptsSizeTooBig`), and block header protocol version compatibility (`HeaderProtVerTooHigh`), propagating any transaction failure via `LedgersFailure`.

#### Scenario: Block cumulative ExUnits exceeds ppMaxBBExUnits
- **WHEN** individually valid transactions in a block collectively exceed `ppMaxBBExUnits`
- **THEN** `BBODY` rejects the block with `TooManyExUnits` and leaves ledger state unchanged.

### Requirement: CLG-021 Parallel Execution Parity and Authenticated Ledger State Commitments
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Ledger.hs`, `Bbody.hs`
- **Selûne Bindings:** `libs/crypto_execution` (`UtxoProfile`), `libs/crypto_store`, `libs/sim`
- **EARS:** WHEN a Conway block is executed through `libs/crypto_execution` (`UtxoProfile`) in `Serial`, `ParallelPrecheck`, or `SpeculativeParallel` mode and committed to `libs/crypto_store`, THE execution engine SHALL guarantee bit-for-bit identical final `UTxOState`, `CertState`, `GovState`, `PredicateFailure` outcomes, and authenticated sparse Merkle tree state root to serial `BBODY`/`LEDGER` order across deterministic `libs/sim` fault-injection schedules.

#### Scenario: Speculative parallel conflict falls back to serial state root
- **WHEN** two transactions in a block contend on the same UTxO input or DRep delegation key under `SpeculativeParallel` execution
- **THEN** `libs/crypto_execution` fences the conflict, replays deterministically, and produces the exact same `libs/crypto_store` state root as `Serial` mode (`root_equals_serial == true`).

### Requirement: CLG-022 Four-Target Determinism (`SCR-008`) and Imp Oracle Differential Parity
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/imp/` (`UtxoSpec.hs`, `UtxowSpec.hs`, `GovSpec.hs`, `RatifySpec.hs`, `EnactSpec.hs`, `CertsSpec.hs`, `LedgerSpec.hs`)
- **Selûne Bindings:** `SCR-008`, `examples/oracles/cardano-ledger/MANIFEST.sha256`
- **EARS:** WHEN the Conway conformance and differential test suite executes on `native`, `wasm`, `wasm-gc`, and `js`, THE ledger SHALL produce bit-for-bit identical serialized outputs, predicate failures, events, and state roots across all four targets (`SCR-008`) and match every pinned upstream Conway Imp specification vector ported from `examples/oracles/cardano-ledger/conway/imp/`.

#### Scenario: Cross-target digest equality across all four MoonBit backends
- **WHEN** the deterministic Conway multi-epoch conformance trace runs under `--target native`, `--target wasm`, `--target wasm-gc`, and `--target js`
- **THEN** all four targets exit `0` and emit identical SHA-256 ledger state-root digests at every block and epoch boundary.

### Requirement: CLG-023 Bounded Quint Governance/Epoch Model, Adversarial Mutants, and MARS Bindings
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Gov.hs`, `Ratify.hs`, `Enact.hs`, `Epoch.hs`
- **Selûne Bindings:** `libs/protocol_vocab`, `libs/mars`
- **EARS:** BEFORE Gate G3 implementation merges, THE specification suite SHALL provide a bounded Quint state-machine model covering `GOV`, `RATIFY`, `ENACT`, `EPOCH`, DRep expiry/dormancy, delaying actions, and `totalObligation` accounting, SHALL verify that adversarial negative mutants (e.g., skipping `rsDelayed`, counting expired DReps, leaking unclaimed deposits, permitting resigned CC re-auth) are killed by Quint invariants, and SHALL bind every clause `CLG-001`..`CLG-024` in `libs/protocol_vocab` and `obligations.mars` (`libs/mars`).

#### Scenario: Negative mutant omitting delaying-action guard is falsified
- **WHEN** a mutant omits `not rsDelayed` in `ratifyTransition`
- **THEN** the Quint model checker produces a finite counterexample trace violating the delaying-action invariant.

### Requirement: CLG-024 Machine-Checked Proofs (`moon prove` Kernels and Lean 4 Theorems)
- **Oracle Reference:** `examples/oracles/cardano-ledger/conway/rules/Utxo.hs`, `Ratify.hs`, `Epoch.hs`
- **Selûne Bindings:** `moon prove`, Lean 4, `libs/mars`
- **EARS:** BEFORE Gate G4 evidence closure, THE verification suite SHALL discharge (a) `moon prove` proofs (both `default` and `--machine-int` preludes) on the pure checked arithmetic kernels in `proofs/cardano` (`proofs/cardano/conway_kernels.mbt`)—mirroring the shipped constant-time bitwise/widened arithmetic implementations in `libs/cardano_ledger` (`value.mbt`, `utxo.mbt`) and bridged to them by 4-target differential tests, pending upstream `moonbitlang/moonbit-docs#1384` for unsigned bitwise operators in `moonc prove`—covering Ada value preservation (`CLG-003`), deterministic min-fee & collateral bounds (`CLG-004`, `CLG-005`), and overflow-free rational ratification threshold comparison (`CLG-015`), and (b) unbounded Lean 4 machine-checked theorems (`spec/cardano_conway_proofs.lean`, audited by `spec/ProofAudit.lean`) establishing total Ada conservation across `UTXO`/`EPOCH` transitions and CIP-1694 ratification soundness (quorum monotonicity, delaying-action isolation, and deposit-obligation conservation) with zero `sorry` or unpinned axioms.

#### Scenario: Pure rational threshold mirror kernel proven overflow-free and differentially bridged
- **WHEN** `moon prove` checks `conway_meets_threshold` in `proofs/cardano/conway_kernels.mbt` under both `default` and `--machine-int` preludes and 4-target differential tests bridge it to `meets_rational_threshold` in `libs/cardano_ledger/value.mbt` across full 64-bit lovelace stake sums
- **THEN** all verification conditions discharge without overflow or division-by-zero counterexamples, and Lean 4 (`CardanoConway.ratify_threshold_exact_rat`) proves equivalence with exact $\mathbb{Q}$ inequality `yes / denom >= thresh_num / thresh_den`.
