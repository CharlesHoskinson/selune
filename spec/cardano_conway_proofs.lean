import Std

/-!
  Selûne Cardano Conway Ledger Formal Proofs (`spec/cardano_conway_proofs.lean`).

  Discharges the unbounded Lean 4.35.0 algebraic and transition-system theorems
  for Selûne Stage 3 (`CLG-002`, `CLG-003`, `CLG-005`, `CLG-015`, `CLG-016`,
  `CLG-018`, `CLG-024`) with ZERO `sorry` and ZERO custom axioms (only standard
  Lean axioms `[propext, Classical.choice, Quot.sound]`):

  - **C1 (`conway_global_ada_conserved_valid`, `conway_global_ada_conserved_collateral`,
    `conway_multiasset_conserved`, `conway_epoch_refund_conserved`):**
    Strict global Ada conservation across `Phase2Valid`, `Phase2Invalid` collateral,
    and `EPOCH` refund/donation transitions, deposit-obligation invariant preservation
    (`utxosDeposited == totalObligations`), net-zero non-Ada token collateral
    invariance, and exact multi-asset net-mint conservation.
  - **C2 (`ratify_threshold_exact_rat`, `ratify_zero_denom_rejected`,
    `ratify_zero_thresh_accepted`, `ratify_two_thirds_u64_overflow_witness`):**
    Exact equivalence of `ratifyThresholdPass` to rational inequality `tNum/tDen ≤ yes/denom`,
    zero-denominator rejection (with unguarded premise-drop refutation witness),
    zero-threshold acceptance, monotonicity in `yes`, and the exact `t = 2^61 - 1`
    signed-64-bit overflow witness proving why widened multiplication is mandatory.
  - **C3 (`delaying_action_isolation`, `forest_prune_single_refund`):**
    Conway `RATIFY` left-fold over an ordered proposal list proving at most one
    delaying action is enacted per epoch pass (with unguarded-fold counterexample)
    and exact single-refund deposit partition across `(enacted, pruned/expired, surviving)`.
  - **C4 (`utxo_frame_preserves_pure_refs_valid`, `utxo_frame_preserves_pure_refs_collateral`):**
    Frame preservation of pure reference inputs `r ∈ R \ S` (valid tx) and
    `r ∈ R \ C` (collateral tx) under disjoint fresh outputs `O` / `O_c`, plus
    non-disjoint reference-input refutation witness.
-/

namespace CardanoConway

/-! ==========================================================================
    Section 1: C1 — Global Ada, Collateral, Multi-Asset & Epoch Conservation
    ========================================================================== -/

/-- Exact non-negative lovelace accounting buckets of a Conway ledger state. -/
structure ConwayAdaState where
  utxo : Nat
  rewards : Nat
  fees : Nat
  deposits : Nat
  donations : Nat
  treasury : Nat
  reserves : Nat
  deriving DecidableEq, Repr

/-- Total Ada across all seven conservation buckets. -/
def ConwayAdaState.totalAda (s : ConwayAdaState) : Nat :=
  s.utxo + s.rewards + s.fees + s.deposits + s.donations + s.treasury + s.reserves

/-- Ada flows of a `Phase2Valid` Conway transaction. -/
structure ValidTxFlows where
  utxoIn : Nat
  utxoOut : Nat
  fee : Nat
  newDeposits : Nat
  refunds : Nat
  withdrawals : Nat
  donation : Nat
  deriving DecidableEq, Repr

/-- Atomic `Phase2Valid` Ada state update (`UTXO` + `CERTS` + `GOV` + `LEDGER`). -/
def stepValidAda (s : ConwayAdaState) (tx : ValidTxFlows) : ConwayAdaState :=
  {
    utxo := s.utxo - tx.utxoIn + tx.utxoOut
    rewards := s.rewards - tx.withdrawals
    fees := s.fees + tx.fee
    deposits := s.deposits + tx.newDeposits - tx.refunds
    donations := s.donations + tx.donation
    treasury := s.treasury
    reserves := s.reserves
  }

/-- **C1a (`conway_global_ada_conserved_valid`):**
    For any `Phase2Valid` transition satisfying
    `utxoIn + refunds + withdrawals = utxoOut + fee + newDeposits + donation`,
    global Ada is strictly invariant AND `deposits' = deposits + newDeposits - refunds`
    preserves `utxosDeposited == totalObligations`. -/
theorem conway_global_ada_conserved_valid
    (s : ConwayAdaState) (tx : ValidTxFlows) (totalObligations : Nat)
    (hUtxo : tx.utxoIn ≤ s.utxo)
    (hRew : tx.withdrawals ≤ s.rewards)
    (hDep : tx.refunds ≤ s.deposits + tx.newDeposits)
    (hCons : tx.utxoIn + tx.refunds + tx.withdrawals =
             tx.utxoOut + tx.fee + tx.newDeposits + tx.donation) :
    (stepValidAda s tx).totalAda = s.totalAda ∧
    (s.deposits = totalObligations →
      (stepValidAda s tx).deposits = totalObligations + tx.newDeposits - tx.refunds) := by
  unfold stepValidAda ConwayAdaState.totalAda
  dsimp only
  constructor
  · omega
  · intro hObl
    omega

/-- Premise-drop refutation witness for C1a: omitting `donation` from the conservation
    equation while crediting `utxosDonation` breaks global Ada conservation. -/
theorem conway_valid_drop_donation_breaks_conservation :
    ∃ (s : ConwayAdaState) (tx : ValidTxFlows),
      tx.utxoIn ≤ s.utxo ∧ tx.withdrawals ≤ s.rewards ∧ tx.refunds ≤ s.deposits + tx.newDeposits ∧
      tx.utxoIn + tx.refunds + tx.withdrawals = tx.utxoOut + tx.fee + tx.newDeposits ∧
      tx.donation > 0 ∧
      (stepValidAda s tx).totalAda ≠ s.totalAda := by
  refine ⟨⟨1000, 0, 0, 0, 0, 0, 0⟩, ⟨500, 400, 100, 0, 0, 0, 50⟩, ?_⟩
  unfold stepValidAda ConwayAdaState.totalAda
  decide

/-- Atomic `Phase2Invalid` collateral settlement Ada update (`UTXOS`). -/
def stepCollateralAda (s : ConwayAdaState)
    (collateralIn collateralReturn netCollateralFee : Nat) : ConwayAdaState :=
  {
    utxo := s.utxo - collateralIn + collateralReturn
    rewards := s.rewards
    fees := s.fees + netCollateralFee
    deposits := s.deposits
    donations := s.donations
    treasury := s.treasury
    reserves := s.reserves
  }

/-- **C1b (`conway_global_ada_conserved_collateral`):**
    For any `Phase2Invalid` collateral transition (`collateralIn = collateralReturn + netCollateralFee`)
    with net-zero non-Ada collateral (`colTokensIn tok = colTokensRet tok`), global Ada is
    strictly invariant, non-Ada token supplies are strictly unchanged, and rewards, deposits,
    donations, treasury, and reserves are untouched. -/
theorem conway_global_ada_conserved_collateral
    {AssetId : Type u}
    (s : ConwayAdaState)
    (collateralIn collateralReturn netCollateralFee : Nat)
    (tokenSupply colTokensIn colTokensRet : AssetId → Nat)
    (hColUtxo : collateralIn ≤ s.utxo)
    (hColBal : collateralIn = collateralReturn + netCollateralFee)
    (hTokBound : ∀ tok, colTokensIn tok ≤ tokenSupply tok)
    (hTokNetZero : ∀ tok, colTokensIn tok = colTokensRet tok) :
    (stepCollateralAda s collateralIn collateralReturn netCollateralFee).totalAda = s.totalAda ∧
    (∀ tok, tokenSupply tok - colTokensIn tok + colTokensRet tok = tokenSupply tok) ∧
    (stepCollateralAda s collateralIn collateralReturn netCollateralFee).rewards = s.rewards ∧
    (stepCollateralAda s collateralIn collateralReturn netCollateralFee).deposits = s.deposits ∧
    (stepCollateralAda s collateralIn collateralReturn netCollateralFee).donations = s.donations ∧
    (stepCollateralAda s collateralIn collateralReturn netCollateralFee).treasury = s.treasury ∧
    (stepCollateralAda s collateralIn collateralReturn netCollateralFee).reserves = s.reserves := by
  unfold stepCollateralAda ConwayAdaState.totalAda
  dsimp only
  refine ⟨by omega, ?_, rfl, rfl, rfl, rfl, rfl⟩
  intro tok
  have hb := hTokBound tok
  have hz := hTokNetZero tok
  omega

/-- **C1c (`conway_multiasset_conserved`):**
    Multi-asset conservation `in_q + mint_pos = out_q + mint_neg` implies the change
    in total token supply equals exact signed net mint (`mint_pos - mint_neg`),
    and when `mint_pos = 0 ∧ mint_neg = 0`, total supply is strictly invariant. -/
theorem conway_multiasset_conserved
    (supply in_q out_q mint_pos mint_neg : Nat)
    (hIn : in_q ≤ supply)
    (hBal : in_q + mint_pos = out_q + mint_neg) :
    ((supply - in_q + out_q : Nat) : Int) - (supply : Int) = (mint_pos : Int) - (mint_neg : Int) ∧
    (supply - in_q + out_q) + mint_neg = supply + mint_pos ∧
    (mint_pos = 0 ∧ mint_neg = 0 → supply - in_q + out_q = supply) := by
  refine ⟨by omega, by omega, ?_⟩
  rintro ⟨hp, hn⟩
  omega

/-- Atomic Conway `EPOCH` boundary Ada update (`CLG-018`):
    - enacted treasury withdrawals move from `treasury` to `rewards`,
    - claimed proposal deposit refunds move from `deposits` to `rewards`,
    - unclaimed proposal deposit refunds move from `deposits` to `treasury`,
    - accumulated `donations` move into `treasury` and reset to `0`. -/
def stepEpochAda (s : ConwayAdaState)
    (enactedWdrl claimedRefunds unclaimedRefunds : Nat) : ConwayAdaState :=
  {
    utxo := s.utxo
    rewards := s.rewards + enactedWdrl + claimedRefunds
    fees := s.fees
    deposits := s.deposits - (claimedRefunds + unclaimedRefunds)
    donations := 0
    treasury := s.treasury - enactedWdrl + unclaimedRefunds + s.donations
    reserves := s.reserves
  }

/-- **C1d (`conway_epoch_refund_conserved`):**
    At an `EPOCH` boundary, total Ada is strictly invariant across enacted withdrawals,
    claimed/unclaimed proposal deposit refunds, and donation transfer to treasury;
    `donations'` resets to `0`; and `deposits'` reconciles with `totalObligations - removed`. -/
theorem conway_epoch_refund_conserved
    (s : ConwayAdaState)
    (enactedWdrl claimedRefunds unclaimedRefunds totalObligations : Nat)
    (hWdrl : enactedWdrl ≤ s.treasury)
    (hDep : claimedRefunds + unclaimedRefunds ≤ s.deposits) :
    (stepEpochAda s enactedWdrl claimedRefunds unclaimedRefunds).totalAda = s.totalAda ∧
    (stepEpochAda s enactedWdrl claimedRefunds unclaimedRefunds).donations = 0 ∧
    (s.deposits = totalObligations →
      (stepEpochAda s enactedWdrl claimedRefunds unclaimedRefunds).deposits =
        totalObligations - (claimedRefunds + unclaimedRefunds)) := by
  unfold stepEpochAda ConwayAdaState.totalAda
  dsimp only
  refine ⟨by omega, rfl, ?_⟩
  intro hObl
  omega

/-! ==========================================================================
    Section 2: C2 — CIP-1694 Exact Rational Ratification Thresholds
    ========================================================================== -/

/-- Exact non-negative rational number `num / den` with positive denominator `0 < den`. -/
structure ExactRat where
  num : Nat
  den : Nat
  den_pos : 0 < den
  deriving DecidableEq

/-- Exact rational comparison `a ≤ b` defined without division (`a.num * b.den ≤ b.num * a.den`). -/
def ExactRat.le (a b : ExactRat) : Prop :=
  a.num * b.den ≤ b.num * a.den

/-- Exact Conway ratification threshold predicate (`Ratify.hs:132,177,235`, `CLG-015`). -/
def ratifyThresholdPass (yes denom tNum tDen : Nat) : Bool :=
  tNum == 0 || (denom > 0 && yes * tDen >= denom * tNum)

/-- **C2a (`ratify_threshold_exact_rat`):**
    Whenever `denom > 0` and `tDen > 0`, `ratifyThresholdPass yes denom tNum tDen = true`
    if and only if the exact rational inequality `tNum / tDen ≤ yes / denom`
    (`yes * tDen ≥ denom * tNum`) holds. -/
theorem ratify_threshold_exact_rat
    (yes denom tNum tDen : Nat) (hDen : 0 < denom) (hTDen : 0 < tDen) :
    (ratifyThresholdPass yes denom tNum tDen = true ↔ yes * tDen ≥ denom * tNum) ∧
    (ratifyThresholdPass yes denom tNum tDen = true ↔
      ExactRat.le ⟨tNum, tDen, hTDen⟩ ⟨yes, denom, hDen⟩) := by
  unfold ratifyThresholdPass ExactRat.le
  dsimp only
  have hiff : ((tNum == 0 || (decide (denom > 0) && decide (yes * tDen ≥ denom * tNum))) = true) ↔
      yes * tDen ≥ denom * tNum := by
    by_cases ht : tNum = 0
    · subst ht
      simp [Nat.mul_zero]
    · have hbeq : (tNum == 0) = false := beq_false_of_ne ht
      have hpos : decide (denom > 0) = true := decide_eq_true hDen
      simp [hbeq, hpos]
  refine ⟨hiff, ?_⟩
  rw [hiff, Nat.mul_comm denom tNum]

/-- **C2b (`ratify_zero_denom_rejected`):**
    For any positive threshold (`tNum > 0`), zero active stake/quorum (`denom = 0`)
    is strictly rejected (`false`). -/
theorem ratify_zero_denom_rejected
    (yes denom tNum tDen : Nat) (ht : tNum > 0) (hd : denom = 0) :
    ratifyThresholdPass yes denom tNum tDen = false := by
  unfold ratifyThresholdPass
  have hbeq : (tNum == 0) = false := beq_false_of_ne (by omega)
  subst hd
  simp [hbeq]

/-- Unguarded cross-multiplication without the `denom > 0` check (premise-drop control). -/
def unguardedRatifyPass (yes denom tNum tDen : Nat) : Bool :=
  decide (yes * tDen >= denom * tNum)

/-- Premise-drop refutation witness for C2b: dropping `denom > 0` makes unguarded
    `yes * tDen >= denom * tNum` wrongly return `true` when `denom = 0` and `tNum > 0`. -/
theorem ratify_unguarded_zero_denom_bug :
    ∃ yes tNum tDen : Nat,
      tNum > 0 ∧ tDen > 0 ∧
      unguardedRatifyPass yes 0 tNum tDen = true ∧
      ratifyThresholdPass yes 0 tNum tDen = false := by
  refine ⟨0, 2, 3, by omega, by omega, ?_, ?_⟩
  · decide
  · decide

/-- **C2c (`ratify_zero_thresh_accepted`):**
    A zero threshold (`tNum = 0`) is always accepted (`true`), even when `denom = 0`
    (`RatifySpec.hs`). -/
theorem ratify_zero_thresh_accepted
    (yes denom tNum tDen : Nat) (ht : tNum = 0) :
    ratifyThresholdPass yes denom tNum tDen = true := by
  unfold ratifyThresholdPass
  subst ht
  simp

/-- Quorum monotonicity: increasing `yes` votes never turns an accepted threshold into rejected. -/
theorem ratify_threshold_monotone_yes
    (yes1 yes2 denom tNum tDen : Nat) (hle : yes1 ≤ yes2)
    (hPass : ratifyThresholdPass yes1 denom tNum tDen = true) :
    ratifyThresholdPass yes2 denom tNum tDen = true := by
  unfold ratifyThresholdPass at *
  by_cases ht : tNum = 0
  · subst ht; simp
  · have hbeq : (tNum == 0) = false := beq_false_of_ne ht
    simp [hbeq] at hPass ⊢
    rcases hPass with ⟨hDen, hMul⟩
    refine ⟨hDen, ?_⟩
    have hMono : yes1 * tDen ≤ yes2 * tDen := Nat.mul_le_mul_right tDen hle
    omega

/-- **C2d (`ratify_two_thirds_u64_overflow_witness`):**
    Exact 64-bit overflow witness at `t = 2^61 - 1`, `yes = 2*t`, `denom = 3*t`, `tNum = 2`, `tDen = 3`:
    - `yes` and `denom` both fit inside signed `Int64` (`< 2^63`),
    - `ratifyThresholdPass yes denom 2 3 = true` and `ratifyThresholdPass (yes - 1) denom 2 3 = false`,
    - yet `yes * 3 > 2^63 - 1`, proving naive signed `Int64` cross-multiplication overflows. -/
theorem ratify_two_thirds_u64_overflow_witness :
    let t : Nat := 2 ^ 61 - 1
    let yes : Nat := 2 * t
    let denom : Nat := 3 * t
    ratifyThresholdPass yes denom 2 3 = true ∧
    ratifyThresholdPass (yes - 1) denom 2 3 = false ∧
    yes * 3 > 2 ^ 63 - 1 ∧
    yes < 2 ^ 63 ∧ denom < 2 ^ 63 := by
  dsimp only
  unfold ratifyThresholdPass
  decide

/-! ==========================================================================
    Section 3: C3 — Delaying-Action Isolation & Forest-Pruning Single Refund
    ========================================================================== -/

/-- All seven CIP-1694 governance action kinds (`CLG-016`, `CLG-017`). -/
inductive GovActionKind where
  | noConfidence
  | updateCommittee
  | newConstitution
  | hardForkInitiation
  | parameterChange
  | treasuryWithdrawals
  | infoAction
  deriving DecidableEq, Repr

/-- Delaying-action classification matching `Ratify.hs` (`delayingAction`). -/
def isDelaying : GovActionKind → Bool
  | .noConfidence => true
  | .updateCommittee => true
  | .newConstitution => true
  | .hardForkInitiation => true
  | .parameterChange => false
  | .treasuryWithdrawals => false
  | .infoAction => false

/-- Governance proposal entry carried in priority-ordered `OMap` fold order. -/
structure Proposal where
  id : Nat
  kind : GovActionKind
  deposit : Nat
  deriving DecidableEq, Repr

/-- State threaded through the Conway `RATIFY` left-fold. -/
structure RatifyFoldState where
  delayed : Bool
  enacted : List Proposal
  prunedOrExpired : List Proposal
  surviving : List Proposal
  deriving DecidableEq, Repr

def RatifyFoldState.empty : RatifyFoldState :=
  ⟨false, [], [], []⟩

/-- Count of delaying actions present in a list of proposals. -/
def countDelaying : List Proposal → Nat
  | [] => 0
  | p :: ps => (if isDelaying p.kind then 1 else 0) + countDelaying ps

theorem countDelaying_append (xs ys : List Proposal) :
    countDelaying (xs ++ ys) = countDelaying xs + countDelaying ys := by
  induction xs with
  | nil => simp [countDelaying]
  | cons x xs ih => simp [countDelaying, ih, Nat.add_assoc]

/-- Sum of proposal deposits over a proposal list. -/
def sumDeposits : List Proposal → Nat
  | [] => 0
  | p :: ps => p.deposit + sumDeposits ps

theorem sumDeposits_append (xs ys : List Proposal) :
    sumDeposits (xs ++ ys) = sumDeposits xs + sumDeposits ys := by
  induction xs with
  | nil => simp [sumDeposits]
  | cons x xs ih => simp [sumDeposits, ih, Nat.add_assoc]

/-- Multiplicity of proposal `q` in a list (for exact single-refund accounting). -/
def countProp (q : Proposal) : List Proposal → Nat
  | [] => 0
  | p :: ps => (if p == q then 1 else 0) + countProp q ps

theorem countProp_append (q : Proposal) (xs ys : List Proposal) :
    countProp q (xs ++ ys) = countProp q xs + countProp q ys := by
  induction xs with
  | nil => simp [countProp]
  | cons x xs ih => simp [countProp, ih, Nat.add_assoc]

/-- Single step of the Conway `RATIFY` left-fold with arbitrary state-dependent
    acceptance (`canEnact`) and pruning/expiration (`shouldPrune`) predicates. -/
def ratifyStep
    (canEnact : RatifyFoldState → Proposal → Bool)
    (shouldPrune : RatifyFoldState → Proposal → Bool)
    (st : RatifyFoldState) (p : Proposal) : RatifyFoldState :=
  if !st.delayed && canEnact st p then
    { st with
      delayed := st.delayed || isDelaying p.kind
      enacted := st.enacted ++ [p] }
  else if shouldPrune st p then
    { st with prunedOrExpired := st.prunedOrExpired ++ [p] }
  else
    { st with surviving := st.surviving ++ [p] }

/-- Full Conway `RATIFY` left-fold over an ordered candidate proposal list. -/
def ratifyFold
    (canEnact : RatifyFoldState → Proposal → Bool)
    (shouldPrune : RatifyFoldState → Proposal → Bool)
    (ps : List Proposal) : RatifyFoldState :=
  ps.foldl (ratifyStep canEnact shouldPrune) RatifyFoldState.empty

/-- Inductive invariant for delaying-action isolation across any fold prefix. -/
def DelayingInv (st : RatifyFoldState) : Prop :=
  (st.delayed = false → countDelaying st.enacted = 0) ∧
  (st.delayed = true → countDelaying st.enacted ≤ 1)

theorem ratifyStep_preserves_delayingInv
    (canEnact shouldPrune : RatifyFoldState → Proposal → Bool)
    (st : RatifyFoldState) (p : Proposal) (hInv : DelayingInv st) :
    DelayingInv (ratifyStep canEnact shouldPrune st p) := by
  unfold ratifyStep DelayingInv at *
  by_cases hEn : (!st.delayed && canEnact st p) = true
  · simp only [hEn, ite_true]
    have hdFalse : st.delayed = false := by
      cases h : st.delayed <;> simp [h] at hEn
      rfl
    have hZero : countDelaying st.enacted = 0 := hInv.1 hdFalse
    rw [hdFalse]
    simp only [Bool.false_or, countDelaying_append, countDelaying, hZero, Nat.zero_add, Nat.add_zero]
    cases hDel : isDelaying p.kind
    · constructor <;> intro _ <;> simp
    · constructor
      · intro h; cases h
      · intro _; decide
  · simp only [hEn]
    by_cases hPr : shouldPrune st p = true
    · simp only [hPr, ite_true]; exact hInv
    · simp only [hPr]; exact hInv

theorem foldl_ratifyStep_delayingInv
    (canEnact shouldPrune : RatifyFoldState → Proposal → Bool)
    (ps : List Proposal) (st : RatifyFoldState) (hInv : DelayingInv st) :
    DelayingInv (ps.foldl (ratifyStep canEnact shouldPrune) st) := by
  induction ps generalizing st with
  | nil => exact hInv
  | cons p ps ih =>
    exact ih (ratifyStep canEnact shouldPrune st p)
      (ratifyStep_preserves_delayingInv canEnact shouldPrune st p hInv)

/-- Once `st.delayed = true`, no further proposals can be enacted in that epoch pass. -/
theorem foldl_ratifyStep_delayed_halts_enactment
    (canEnact shouldPrune : RatifyFoldState → Proposal → Bool)
    (ps : List Proposal) (st : RatifyFoldState) (hDel : st.delayed = true) :
    (ps.foldl (ratifyStep canEnact shouldPrune) st).delayed = true ∧
    (ps.foldl (ratifyStep canEnact shouldPrune) st).enacted = st.enacted := by
  induction ps generalizing st with
  | nil => exact ⟨hDel, rfl⟩
  | cons p ps ih =>
    have hStep : (ratifyStep canEnact shouldPrune st p).delayed = true ∧
        (ratifyStep canEnact shouldPrune st p).enacted = st.enacted := by
      unfold ratifyStep
      rw [hDel]
      simp only [Bool.not_true, Bool.false_and, Bool.false_eq_true, ite_false]
      by_cases hPr : shouldPrune st p = true
      · simp [hPr]
      · simp [hPr]
    have hNext := ih (ratifyStep canEnact shouldPrune st p) hStep.1
    exact ⟨hNext.1, hNext.2.trans hStep.2⟩

/-- **C3a (`delaying_action_isolation`):**
    In any Conway `RATIFY` left-fold over any ordered proposal list and any
    acceptance/pruning predicates, at most ONE delaying action is enacted per epoch pass. -/
theorem delaying_action_isolation
    (canEnact shouldPrune : RatifyFoldState → Proposal → Bool)
    (ps : List Proposal) :
    countDelaying (ratifyFold canEnact shouldPrune ps).enacted ≤ 1 := by
  have hInit : DelayingInv RatifyFoldState.empty := by
    unfold DelayingInv RatifyFoldState.empty countDelaying
    exact ⟨fun _ => rfl, fun h => by cases h⟩
  have hEnd := foldl_ratifyStep_delayingInv canEnact shouldPrune ps RatifyFoldState.empty hInit
  unfold ratifyFold
  cases hD : (ps.foldl (ratifyStep canEnact shouldPrune) RatifyFoldState.empty).delayed
  · have h0 := hEnd.1 hD; omega
  · exact hEnd.2 hD

/-- Unguarded ratify step omitting `!st.delayed` (premise-drop control for C3a). -/
def unguardedRatifyStep
    (canEnact : RatifyFoldState → Proposal → Bool)
    (st : RatifyFoldState) (p : Proposal) : RatifyFoldState :=
  if canEnact st p then
    { st with delayed := st.delayed || isDelaying p.kind, enacted := st.enacted ++ [p] }
  else
    { st with surviving := st.surviving ++ [p] }

/-- Premise-drop refutation witness for C3a: omitting `!st.delayed` allows two delaying
    actions (`noConfidence` and `newConstitution`) to be enacted in the same epoch. -/
theorem delaying_action_drop_guard_bug :
    let ps : List Proposal := [⟨1, .noConfidence, 100⟩, ⟨2, .newConstitution, 100⟩]
    countDelaying (ps.foldl (unguardedRatifyStep (fun _ _ => true)) RatifyFoldState.empty).enacted = 2 ∧
    countDelaying (ratifyFold (fun _ _ => true) (fun _ _ => false) ps).enacted = 1 := by
  decide

theorem foldl_ratifyStep_partition
    (canEnact shouldPrune : RatifyFoldState → Proposal → Bool)
    (ps : List Proposal) (st : RatifyFoldState) :
    let res := ps.foldl (ratifyStep canEnact shouldPrune) st
    sumDeposits res.surviving + sumDeposits (res.enacted ++ res.prunedOrExpired) =
      sumDeposits st.surviving + sumDeposits (st.enacted ++ st.prunedOrExpired) + sumDeposits ps ∧
    (∀ q : Proposal,
      countProp q res.enacted + countProp q res.prunedOrExpired + countProp q res.surviving =
        countProp q st.enacted + countProp q st.prunedOrExpired + countProp q st.surviving + countProp q ps) := by
  induction ps generalizing st with
  | nil =>
    dsimp only [List.foldl, sumDeposits, countProp]
    exact ⟨by omega, fun _ => by omega⟩
  | cons p ps ih =>
    dsimp only [List.foldl, sumDeposits, countProp]
    have hNext := ih (ratifyStep canEnact shouldPrune st p)
    have hStepDep :
        sumDeposits (ratifyStep canEnact shouldPrune st p).surviving +
          sumDeposits ((ratifyStep canEnact shouldPrune st p).enacted ++
            (ratifyStep canEnact shouldPrune st p).prunedOrExpired) =
        sumDeposits st.surviving + sumDeposits (st.enacted ++ st.prunedOrExpired) + p.deposit := by
      unfold ratifyStep
      split
      · simp only [sumDeposits_append, sumDeposits]; omega
      · split
        · simp only [sumDeposits_append, sumDeposits]; omega
        · simp only [sumDeposits_append, sumDeposits]; omega
    have hStepCnt : ∀ q : Proposal,
        countProp q (ratifyStep canEnact shouldPrune st p).enacted +
          countProp q (ratifyStep canEnact shouldPrune st p).prunedOrExpired +
          countProp q (ratifyStep canEnact shouldPrune st p).surviving =
        countProp q st.enacted + countProp q st.prunedOrExpired + countProp q st.surviving +
          (if p == q then 1 else 0) := by
      intro q
      unfold ratifyStep
      split
      · simp only [countProp_append, countProp]; omega
      · split
        · simp only [countProp_append, countProp]; omega
        · simp only [countProp_append, countProp]; omega
    constructor
    · rw [hNext.1, hStepDep]; omega
    · intro q
      rw [hNext.2 q, hStepCnt q]; omega

/-- **C3b (`forest_prune_single_refund`):**
    Partitioning proposals into `(enacted, prunedOrExpired, surviving)` refunds every
    removed proposal's deposit **exact once** (never double-refunded and never leaked):
    `sumDeposits(all) = sumDeposits(surviving) + sumDeposits(enacted ++ prunedOrExpired)`
    and every proposal `q` appears in the three buckets with total multiplicity equal to `ps`. -/
theorem forest_prune_single_refund
    (canEnact shouldPrune : RatifyFoldState → Proposal → Bool)
    (ps : List Proposal) :
    let res := ratifyFold canEnact shouldPrune ps
    sumDeposits ps = sumDeposits res.surviving + sumDeposits (res.enacted ++ res.prunedOrExpired) ∧
    (∀ q : Proposal,
      countProp q res.enacted + countProp q res.prunedOrExpired + countProp q res.surviving =
        countProp q ps) := by
  have h := foldl_ratifyStep_partition canEnact shouldPrune ps RatifyFoldState.empty
  unfold ratifyFold
  have hDepEmpty :
      sumDeposits RatifyFoldState.empty.surviving +
        sumDeposits (RatifyFoldState.empty.enacted ++ RatifyFoldState.empty.prunedOrExpired) = 0 := rfl
  have hCntEmpty : ∀ q : Proposal,
      countProp q RatifyFoldState.empty.enacted +
        countProp q RatifyFoldState.empty.prunedOrExpired +
        countProp q RatifyFoldState.empty.surviving = 0 := fun _ => rfl
  constructor
  · have h1 := h.1
    rw [hDepEmpty, Nat.zero_add] at h1
    exact h1.symm
  · intro q
    have h2 := h.2 q
    rw [hCntEmpty q, Nat.zero_add] at h2
    exact h2

/-! ==========================================================================
    Section 4: C4 — UTxO Frame Preservation of Pure Reference Inputs
    ========================================================================== -/

/-- Remove all keys satisfying predicate `S` from a UTxO map `U`. -/
def utxoRemove {TxIn : Type u} {TxOut : Type v}
    (U : TxIn → Option TxOut) (S : TxIn → Prop) [DecidablePred S] : TxIn → Option TxOut :=
  fun k => if S k then none else U k

/-- Left-biased / fresh-override union `(U \ S) ∪ O`. -/
def utxoStep {TxIn : Type u} {TxOut : Type v}
    (U : TxIn → Option TxOut) (S : TxIn → Prop) [DecidablePred S]
    (O : TxIn → Option TxOut) : TxIn → Option TxOut :=
  fun k => match O k with
    | some v => some v
    | none => utxoRemove U S k

/-- **C4a (`utxo_frame_preserves_pure_refs_valid`):**
    For a `Phase2Valid` transition `U' = (U \ S) ∪ O` with fresh outputs `O` disjoint
    from existing `U` entries, every pure reference input `r ∈ R \ S` survives unchanged. -/
theorem utxo_frame_preserves_pure_refs_valid
    {TxIn : Type u} {TxOut : Type v}
    (U O : TxIn → Option TxOut)
    (S R : TxIn → Prop) [DecidablePred S]
    (r : TxIn) (out : TxOut)
    (_hRef : R r)
    (hPure : ¬ S r)
    (hInU : U r = some out)
    (hFresh : ∀ k, U k ≠ none → O k = none) :
    utxoStep U S O r = U r ∧ utxoStep U S O r = some out := by
  have hUne : U r ≠ none := by rw [hInU]; intro h; cases h
  have hOr : O r = none := hFresh r hUne
  unfold utxoStep utxoRemove
  simp [hOr, hPure, hInU]

/-- **C4b (`utxo_frame_preserves_pure_refs_collateral`):**
    For a `Phase2Invalid` collateral transition `U' = (U \ C) ∪ O_c` with fresh
    collateral-return output(s) `O_c` disjoint from `U`, every pure reference input
    `r ∈ R \ C` (and every regular non-collateral spend input `s ∈ S \ C`) survives unchanged. -/
theorem utxo_frame_preserves_pure_refs_collateral
    {TxIn : Type u} {TxOut : Type v}
    (U O_c : TxIn → Option TxOut)
    (C R : TxIn → Prop) [DecidablePred C]
    (r : TxIn) (out : TxOut)
    (_hRef : R r)
    (hPure : ¬ C r)
    (hInU : U r = some out)
    (hFresh : ∀ k, U k ≠ none → O_c k = none) :
    utxoStep U C O_c r = U r ∧ utxoStep U C O_c r = some out := by
  have hUne : U r ≠ none := by rw [hInU]; intro h; cases h
  have hOr : O_c r = none := hFresh r hUne
  unfold utxoStep utxoRemove
  simp [hOr, hPure, hInU]

/-- Premise-drop refutation witness for C4: when `r ∈ R ∩ S` (violating
    `BabbageNonDisjointRefInputs`), `r` is consumed and does NOT survive in `U'`. -/
theorem utxo_frame_drop_disjoint_bug :
    let U : Nat → Option Nat := fun k => if k == 7 then some 42 else none
    let O : Nat → Option Nat := fun _ => none
    let S : Nat → Prop := fun k => k = 7
    U 7 = some 42 ∧ utxoStep U S O 7 = none ∧ utxoStep U S O 7 ≠ U 7 := by
  dsimp only
  unfold utxoStep utxoRemove
  decide

end CardanoConway
