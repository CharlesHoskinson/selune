import Lean

/-!
  Standalone Lean 4.35.0 Model-Scope Proofs & Axiom Audit for Selûne Cardano Ledger v0.4.0
  (`spec/CardanoLedgerV040Proofs.lean`, `openspec/changes/selune-cardano-ledger-v040/`).

  Imports ONLY `Lean` core (ZERO `Quint`, ZERO `Veil`, ZERO `sorry`, ZERO custom axioms,
  ZERO `native_decide`). Every theorem depends ONLY on Lean's standard logical axioms
  (`[propext, Classical.choice, Quot.sound]`).

  Scope & Honesty Boundary:
  - These theorems establish **model-scope** seven-pot lovelace conservation across
    `utxo + rewards + treasury + reserves + fees + deposits + donations` under balanced
    transfers (`CL-REQ-024`), together with non-vacuity witnesses and premise-drop
    negative controls.
  - They do **NOT** promote any `status open` or `status blocked` implementation row
    in `openspec/changes/selune-cardano-ledger-v040/obligations.mars`.
-/

namespace CardanoLedgerV040Proofs

/-! ==========================================================================
    Section 1: Seven-Pot Lovelace Accounting Model (`CL-REQ-024`)
    ========================================================================== -/

/-- Exact non-negative lovelace accounting pots for an active-era ledger state. -/
structure PotState where
  utxo : Nat
  rewards : Nat
  treasury : Nat
  reserves : Nat
  fees : Nat
  deposits : Nat
  donations : Nat
  deriving DecidableEq, Repr

/-- Total lovelace across all seven active-era pots:
    `utxo + rewards + treasury + reserves + fees + deposits + donations`. -/
def PotState.totalLovelace (s : PotState) : Nat :=
  s.utxo + s.rewards + s.treasury + s.reserves + s.fees + s.deposits + s.donations

/-- Multi-pot lovelace transfer flows touching all seven pots. -/
structure PotTransfer where
  utxoIn : Nat
  utxoOut : Nat
  rewardWithdraw : Nat
  rewardCredit : Nat
  treasuryOut : Nat
  treasuryIn : Nat
  reservesOut : Nat
  fee : Nat
  depositLock : Nat
  depositRefund : Nat
  donation : Nat
  deriving DecidableEq, Repr

/-- Atomic seven-pot state update induced by `tx`. -/
def applyPotTransfer (s : PotState) (tx : PotTransfer) : PotState :=
  {
    utxo := s.utxo - tx.utxoIn + tx.utxoOut
    rewards := s.rewards - tx.rewardWithdraw + tx.rewardCredit
    treasury := s.treasury - tx.treasuryOut + tx.treasuryIn
    reserves := s.reserves - tx.reservesOut
    fees := s.fees + tx.fee
    deposits := s.deposits + tx.depositLock - tx.depositRefund
    donations := s.donations + tx.donation
  }

/-- Total lovelace debited from existing pots by `tx`. -/
def PotTransfer.totalOutflow (tx : PotTransfer) : Nat :=
  tx.utxoIn + tx.rewardWithdraw + tx.treasuryOut + tx.reservesOut + tx.depositRefund

/-- Total lovelace credited to pots by `tx`. -/
def PotTransfer.totalInflow (tx : PotTransfer) : Nat :=
  tx.utxoOut + tx.rewardCredit + tx.treasuryIn + tx.fee + tx.depositLock + tx.donation

/-- Non-underflow sufficiency guard ensuring every debited pot covers its outflow. -/
def potsSufficient (s : PotState) (tx : PotTransfer) : Prop :=
  tx.utxoIn ≤ s.utxo ∧
  tx.rewardWithdraw ≤ s.rewards ∧
  tx.treasuryOut ≤ s.treasury ∧
  tx.reservesOut ≤ s.reserves ∧
  tx.depositRefund ≤ s.deposits + tx.depositLock

/-- Balanced-transfer conservation equation: total outflows equal total inflows. -/
def transferBalanced (tx : PotTransfer) : Prop :=
  tx.totalOutflow = tx.totalInflow

/-! ==========================================================================
    Section 2: Seven-Pot Lovelace Conservation Theorem & Controls
    ========================================================================== -/

/-- Helper cancellation identity: adding back the five debited flows restores the seven
    original pot balances plus all six credited inflows. -/
private theorem applyPotTransfer_total_add_outflow (s : PotState) (tx : PotTransfer)
    (hSuff : potsSufficient s tx) :
    (applyPotTransfer s tx).totalLovelace + tx.totalOutflow =
    s.totalLovelace + tx.totalInflow := by
  rcases hSuff with ⟨hU, hRw, hT, hRs, hD⟩
  unfold applyPotTransfer PotState.totalLovelace PotTransfer.totalOutflow PotTransfer.totalInflow
  dsimp only
  have h1 : s.utxo - tx.utxoIn + tx.utxoIn = s.utxo := Nat.sub_add_cancel hU
  have h2 : s.rewards - tx.rewardWithdraw + tx.rewardWithdraw = s.rewards := Nat.sub_add_cancel hRw
  have h3 : s.treasury - tx.treasuryOut + tx.treasuryOut = s.treasury := Nat.sub_add_cancel hT
  have h4 : s.reserves - tx.reservesOut + tx.reservesOut = s.reserves := Nat.sub_add_cancel hRs
  have h5 : s.deposits + tx.depositLock - tx.depositRefund + tx.depositRefund =
      s.deposits + tx.depositLock := Nat.sub_add_cancel hD
  have hLHS :
      (s.utxo - tx.utxoIn + tx.utxoOut) +
      (s.rewards - tx.rewardWithdraw + tx.rewardCredit) +
      (s.treasury - tx.treasuryOut + tx.treasuryIn) +
      (s.reserves - tx.reservesOut) +
      (s.fees + tx.fee) +
      (s.deposits + tx.depositLock - tx.depositRefund) +
      (s.donations + tx.donation) +
      (tx.utxoIn + tx.rewardWithdraw + tx.treasuryOut + tx.reservesOut + tx.depositRefund) =
      ((s.utxo - tx.utxoIn + tx.utxoIn) +
       (s.rewards - tx.rewardWithdraw + tx.rewardWithdraw) +
       (s.treasury - tx.treasuryOut + tx.treasuryOut) +
       (s.reserves - tx.reservesOut + tx.reservesOut) +
       s.fees +
       (s.deposits + tx.depositLock - tx.depositRefund + tx.depositRefund) +
       s.donations) +
      (tx.utxoOut + tx.rewardCredit + tx.treasuryIn + tx.fee + tx.donation) := by
    simp only [Nat.add_assoc, Nat.add_left_comm, Nat.add_comm]
  rw [hLHS, h1, h2, h3, h4, h5]
  simp only [Nat.add_left_comm, Nat.add_comm]

/-- Model-scope `CL-REQ-024` seven-pot lovelace conservation theorem:
    whenever every debited pot covers its outflow (`potsSufficient s tx`) and total
    outflows equal total inflows (`transferBalanced tx`), total lovelace across
    `utxo + rewards + treasury + reserves + fees + deposits + donations` is strictly
    conserved. -/
theorem mars_multipots_lovelace_conserved (s : PotState) (tx : PotTransfer)
    (hSuff : potsSufficient s tx)
    (hBal : transferBalanced tx) :
    (applyPotTransfer s tx).totalLovelace = s.totalLovelace := by
  have hSum := applyPotTransfer_total_add_outflow s tx hSuff
  rw [hBal] at hSum
  exact Nat.add_right_cancel hSum

/-- Sample realistic Conway/Dijkstra seven-pot state for non-vacuity and drop controls. -/
def samplePotState : PotState :=
  {
    utxo := 10000
    rewards := 500
    treasury := 2000
    reserves := 50000
    fees := 300
    deposits := 400
    donations := 100
  }

/-- Sample balanced multi-pot transfer exercising all seven pots (`outflow = inflow = 1400`). -/
def sampleBalancedTransfer : PotTransfer :=
  {
    utxoIn := 1000
    utxoOut := 700
    rewardWithdraw := 200
    rewardCredit := 100
    treasuryOut := 50
    treasuryIn := 250
    reservesOut := 100
    fee := 150
    depositLock := 100
    depositRefund := 50
    donation := 100
  }

/-- Sample unbalanced transfer (double-counted donation: `outflow = 1400`, `inflow = 1500`). -/
def sampleUnbalancedTransfer : PotTransfer :=
  { sampleBalancedTransfer with donation := 200 }

/-- Positive non-vacuity witness for `mars_multipots_lovelace_conserved` exercising all
    seven pots simultaneously (`totalLovelace = 63300` before and after). -/
theorem mars_multipots_lovelace_conserved_witness :
    ∃ (s : PotState) (tx : PotTransfer),
      potsSufficient s tx ∧ transferBalanced tx := by
  refine ⟨samplePotState, sampleBalancedTransfer, ?_, ?_⟩
  · unfold potsSufficient samplePotState sampleBalancedTransfer
    decide
  · unfold transferBalanced PotTransfer.totalOutflow PotTransfer.totalInflow sampleBalancedTransfer
    decide

/-- Premise-drop negative control (`pots_sufficient`): when a balanced transfer debits
    `100` lovelace from an empty `utxo = 0` pot, truncating natural subtraction inflates
    total lovelace from `0` to `100`, falsifying conservation. -/
theorem mars_multipots_drop_pots_sufficient :
    ∃ (s : PotState) (tx : PotTransfer),
      transferBalanced tx ∧
      ¬ potsSufficient s tx ∧
      ¬ ((applyPotTransfer s tx).totalLovelace = s.totalLovelace) := by
  let s0 : PotState :=
    { utxo := 0, rewards := 0, treasury := 0, reserves := 0, fees := 0, deposits := 0, donations := 0 }
  let tx0 : PotTransfer :=
    { utxoIn := 100, utxoOut := 100, rewardWithdraw := 0, rewardCredit := 0,
      treasuryOut := 0, treasuryIn := 0, reservesOut := 0, fee := 0,
      depositLock := 0, depositRefund := 0, donation := 0 }
  refine ⟨s0, tx0, ?_, ?_, ?_⟩
  · unfold transferBalanced PotTransfer.totalOutflow PotTransfer.totalInflow
    decide
  · unfold potsSufficient
    decide
  · unfold applyPotTransfer PotState.totalLovelace
    decide

/-- Premise-drop negative control (`transfer_balanced`): dropping the balanced-transfer
    equation (double-counting a `100`-lovelace donation so `inflow = 1500 ≠ 1400 = outflow`)
    raises total lovelace from `63300` to `63400`, falsifying conservation. -/
theorem mars_multipots_drop_transfer_balanced :
    ∃ (s : PotState) (tx : PotTransfer),
      potsSufficient s tx ∧
      ¬ transferBalanced tx ∧
      ¬ ((applyPotTransfer s tx).totalLovelace = s.totalLovelace) := by
  refine ⟨samplePotState, sampleUnbalancedTransfer, ?_, ?_, ?_⟩
  · unfold potsSufficient samplePotState sampleUnbalancedTransfer sampleBalancedTransfer
    decide
  · unfold transferBalanced PotTransfer.totalOutflow PotTransfer.totalInflow
      sampleUnbalancedTransfer sampleBalancedTransfer
    decide
  · unfold applyPotTransfer PotState.totalLovelace samplePotState
      sampleUnbalancedTransfer sampleBalancedTransfer
    decide

/-- Exact single-counting treasury donation corollary: transferring `d ≤ s.utxo` from
    `utxo` to `donations` preserves total lovelace across all seven pots. -/
theorem treasury_donation_counted_once (s : PotState) (d : Nat) (hLe : d ≤ s.utxo) :
    (applyPotTransfer s
      { utxoIn := d, utxoOut := 0, rewardWithdraw := 0, rewardCredit := 0,
        treasuryOut := 0, treasuryIn := 0, reservesOut := 0, fee := 0,
        depositLock := 0, depositRefund := 0, donation := d }).totalLovelace =
    s.totalLovelace := by
  apply mars_multipots_lovelace_conserved
  · unfold potsSufficient
    exact ⟨hLe, Nat.zero_le _, Nat.zero_le _, Nat.zero_le _, Nat.zero_le _⟩
  · unfold transferBalanced PotTransfer.totalOutflow PotTransfer.totalInflow
    simp only [Nat.add_zero, Nat.zero_add]

/-! ==========================================================================
    Section 3: Elaboration-Time Lean 4.35.0 Kernel Axiom & Completeness Audit
    ========================================================================== -/

open Lean in
def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

open Lean in
def auditedTheorems : List Name := [
  `CardanoLedgerV040Proofs.mars_multipots_lovelace_conserved,
  `CardanoLedgerV040Proofs.mars_multipots_lovelace_conserved_witness,
  `CardanoLedgerV040Proofs.mars_multipots_drop_pots_sufficient,
  `CardanoLedgerV040Proofs.mars_multipots_drop_transfer_balanced,
  `CardanoLedgerV040Proofs.treasury_donation_counted_once
]

open Lean in
#eval show MetaM Unit from do
  let env ← getEnv
  for decl in auditedTheorems do
    if !env.contains decl then
      throwError "CardanoLedgerV040Proofs: missing expected theorem {decl}"
    let axioms ← Lean.collectAxioms decl
    for ax in axioms do
      if ax == ``sorryAx then
        throwError "CardanoLedgerV040Proofs: forbidden sorryAx found in {decl}"
      if !allowedAxioms.contains ax then
        throwError "CardanoLedgerV040Proofs: non-standard axiom {ax} found in {decl}"
  IO.println s!"CARDANO_LEDGER_V040_PROOF_AUDIT_OK: {auditedTheorems.length}/{auditedTheorems.length} theorems verified; axioms subset [propext, Classical.choice, Quot.sound]; 0 sorry"

end CardanoLedgerV040Proofs
