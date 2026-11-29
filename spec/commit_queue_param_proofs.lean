/-
  Machine-checked Lean 4.35.0 + Veil 2.0 Proofs for ALL 5 Global Safety Invariants
  + Conjunction (`all_invariants` / `inv_all`) of `spec/commit_queue_param.qnt`
  (`commit_queue_param`), universally quantified over EVERY value of the 4 protocol
  domain constants (`MAX_SPEC_DEPTH`, `CANDS`, `DEFS`, `HOTSPOTS`).

  Resolves Honest Gap #4 ("The queue model proofs cover one small instance"):
  unlike `spec/commit_queue.qnt` (fixed 3 candidates, 2 defs, 1 hotspot, depth 3),
  every theorem below holds for arbitrary finite `CANDS`, `DEFS`, `HOTSPOTS`, and
  arbitrary `MAX_SPEC_DEPTH : Int`.

  Verified via:
    quint verify spec/commit_queue_param.qnt --backend veil --main commit_queue_param \
      --proofs spec/commit_queue_param_proofs.lean \
      --invariants inv_all all_invariants inv_no_bad_accepted_revision inv_read_set_matched_at_commit inv_evidence_matches_closure inv_no_accepted_commit_lost inv_cancelled_never_publishes

  TRUSTED SURFACE (Architecture Sec 15 & Sec 22):
  - Trusted for model proof validity: Quint parser/typechecker, `lean/Quint`
    builtin embedding, Veil 2.0 transition semantics, `Quint/ProofAudit.lean`,
    and the Lean 4.35.0 kernel (standard axioms `[propext, Classical.choice, Quot.sound]` only;
    ZERO `sorry`, ZERO SMT solver trust).
  - NOT established by this file: implementation correctness of `libs/queue`
    (covered separately by M4 1,000,000-schedule DST and Quint ITF trace conformance).
-/

module
public import Quint

quint_module "commit_queue_param.qnt"
  (main := commit_queue_param)
  (invariants := [
    inv_no_bad_accepted_revision,
    inv_read_set_matched_at_commit,
    inv_evidence_matches_closure,
    inv_no_accepted_commit_lost,
    inv_cancelled_never_publishes,
    all_invariants,
    inv_all
  ])

#gen_steps

-- =========================================================================
-- Small Reusable Helper Lemmas on Quint List / Set / Map Operations
-- =========================================================================

private theorem foldl_and_aux {α : Type} (l : List α) (b : Bool) (p : α → Bool) :
    l.foldl (fun acc x => acc && p x) b = true ↔ b = true ∧ ∀ x ∈ l, p x = true := by
  induction l generalizing b with
  | nil => simp
  | cons a t ih =>
    simp only [List.foldl_cons, ih, Bool.and_eq_true, List.mem_cons]
    constructor
    · rintro ⟨⟨hb, ha⟩, ht⟩
      refine ⟨hb, ?_⟩
      intro x hx
      rcases hx with rfl | hx
      · exact ha
      · exact ht x hx
    · rintro ⟨hb, h⟩
      refine ⟨⟨hb, h a (Or.inl rfl)⟩, ?_⟩
      intro x hx
      exact h x (Or.inr hx)

private theorem foldl_and_true {α : Type} (l : List α) (p : α → Bool) :
    Quint.List.foldl l true (fun acc x => acc && p x) = true ↔ ∀ x ∈ l, p x = true := by
  simp [Quint.List.foldl, foldl_and_aux]

private theorem foldl_or_aux {α : Type} (l : List α) (b : Bool) (p : α → Bool) :
    l.foldl (fun acc x => acc || p x) b = true ↔ b = true ∨ ∃ x ∈ l, p x = true := by
  induction l generalizing b with
  | nil => simp
  | cons a t ih =>
    simp only [List.foldl_cons, ih, Bool.or_eq_true, List.mem_cons]
    constructor
    · rintro ((hb | ha) | ⟨x, hx, hpx⟩)
      · exact Or.inl hb
      · exact Or.inr ⟨a, Or.inl rfl, ha⟩
      · exact Or.inr ⟨x, Or.inr hx, hpx⟩
    · rintro (hb | ⟨x, rfl | hx, hpx⟩)
      · exact Or.inl (Or.inl hb)
      · exact Or.inl (Or.inr hpx)
      · exact Or.inr ⟨x, hx, hpx⟩

private theorem foldl_or_false {α : Type} (l : List α) (p : α → Bool) :
    Quint.List.foldl l false (fun acc x => acc || p x) = true ↔ ∃ x ∈ l, p x = true := by
  simp [Quint.List.foldl, foldl_or_aux]

private theorem listContains_eq_true (l : List Int) (x : Int) :
    listContains l x = true ↔ x ∈ l := by
  simp [listContains, Quint.List.foldl, foldl_or_aux]

private theorem mem_listRemove {l : List Int} {x y : Int} :
    y ∈ listRemove l x ↔ y ∈ l ∧ y ≠ x := by
  simp [listRemove, Quint.List.select]

private theorem mem_of_mem_slice {α : Type} {l : List α} {i j : Int} {x : α}
    (h : x ∈ Quint.List.slice l i j) : x ∈ l := by
  unfold Quint.List.slice at h
  exact List.mem_of_mem_drop (List.mem_of_mem_take h)

private theorem nodup_slice {α : Type} {l : List α} {i j : Int} (h : l.Nodup) :
    (Quint.List.slice l i j).Nodup := by
  unfold Quint.List.slice
  exact h.drop.take

private theorem slice_disjoint_take_drop {α : Type} {l : List α} {k : Int} (hnd : l.Nodup)
    (_hk0 : 0 ≤ k) {x : α}
    (h1 : x ∈ Quint.List.slice l 0 k)
    (h2 : x ∈ Quint.List.slice l k (Quint.List.length l)) : False := by
  unfold Quint.List.slice at h1 h2
  simp only [Int.toNat_zero, List.drop_zero, Int.sub_zero] at h1
  have hTake : x ∈ l.take k.toNat := h1
  have hDrop : x ∈ l.drop k.toNat := List.mem_of_mem_take h2
  have hEq : l = l.take k.toNat ++ l.drop k.toNat := (List.take_append_drop k.toNat l).symm
  rw [hEq, List.nodup_append] at hnd
  exact hnd.2.2 x hTake x hDrop rfl

private theorem nodup_bisect_concat {α : Type} {l : List α} {mid k : Int} (hnd : l.Nodup)
    (_h0 : 0 ≤ mid) (hmk : mid ≤ k) :
    (Quint.List.slice l 0 mid ++ Quint.List.slice l k (Quint.List.length l)).Nodup := by
  rw [List.nodup_append]
  refine ⟨nodup_slice hnd, nodup_slice hnd, ?_⟩
  intro a ha b hb hab
  subst hab
  unfold Quint.List.slice at ha hb
  simp only [Int.toNat_zero, List.drop_zero, Int.sub_zero] at ha
  have hInTakeK : a ∈ l.take k.toNat := by
    have hle : mid.toNat ≤ k.toNat := by omega
    have hsub : l.take mid.toNat = (l.take k.toNat).take mid.toNat := by
      rw [List.take_take, Nat.min_eq_left hle]
    rw [hsub] at ha
    exact List.mem_of_mem_take ha
  have hInDropK : a ∈ l.drop k.toNat := List.mem_of_mem_take hb
  have hEq : l = l.take k.toNat ++ l.drop k.toNat := (List.take_append_drop k.toNat l).symm
  rw [hEq, List.nodup_append] at hnd
  exact hnd.2.2 a hInTakeK a hInDropK rfl

private theorem mem_listToSet_aux (l : List Int) (acc : Quint.Set Int) (x : Int) :
    x ∈ l.foldl (fun s e => Quint.Set.union s (Quint.Set.ofList [e])) acc ↔ x ∈ acc ∨ x ∈ l := by
  induction l generalizing acc with
  | nil => simp
  | cons a t ih =>
    simp only [List.foldl_cons, ih, Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_cons]
    grind

private theorem mem_listToSet (l : List Int) (x : Int) :
    x ∈ listToSet l ↔ x ∈ l := by
  unfold listToSet Quint.List.foldl
  rw [mem_listToSet_aux]
  simp

private theorem set_intersect_empty_of_disjoint (a b : Quint.Set Int)
    (h : ∀ x, ¬(x ∈ a ∧ x ∈ b)) :
    Quint.Set.intersect a b = Quint.Set.ofList [] := by
  apply Std.ExtTreeSet.ext_mem
  intro x
  simp only [Quint.Set.mem_intersect, Quint.Set.mem_ofList, List.not_mem_nil, iff_false]
  exact h x

private theorem nth_append_singleton_last (l : List Int) (x : Int) :
    Quint.List.nth (l ++ [x]) (Quint.List.length (l ++ [x]) - 1) = x := by
  have hLen : Quint.List.length (l ++ [x]) = Quint.List.length l + 1 := by
    simp [Quint.List.length_append, Quint.List.length_cons, Quint.List.length_nil]
  rw [hLen]
  have hIdx : Quint.List.length l + 1 - 1 = Quint.List.length l := by omega
  rw [hIdx, Quint.List.nth_append_right [x] (Int.le_refl _)]
  have hZero : Quint.List.length l - Quint.List.length l = 0 := by omega
  rw [hZero]
  rfl

-- Helper step functions matching `prefixAdmissible` and `applyBatchPublish` body exactly
-- for arbitrary `(MAX_SPEC_DEPTH, CANDS, DEFS, HOTSPOTS)`.
private def admStep {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    (th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)
    (cands : Quint.Map Int Candidate) (leaseMap : Quint.Map Int Int)
    (cancelled : Quint.Set Int) (acc : Rec_curVersions_ok) (cid : Int) : Rec_curVersions_ok :=
  let c := Quint.Map.get cands cid
  let stepOk :=
    ((((((acc.ok && decide (c.status = CandStatus.Queued)) &&
      !Quint.Set.mem cid cancelled) && c.aloneValid) && hasValidEvidence c) &&
      readSetMatches c acc.curVersions th) && holdsRequiredLeases cid c leaseMap)
  { curVersions := if stepOk = true then applyWrites acc.curVersions c.writeDefs th else acc.curVersions,
    ok := stepOk }

private def pubStep {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    (th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)
    (cands : Quint.Map Int Candidate) (tipRev : Int)
    (specRes : Quint.Map Int SpecOutcome)
    (acc : Rec_addedRecords_committedIds_newVersions_newlySuperseded_prefixIdx)
    (cid : Int) : Rec_addedRecords_committedIds_newVersions_newlySuperseded_prefixIdx :=
  let c := Quint.Map.get cands cid
  let pos := acc.prefixIdx + 1
  let pOut := Quint.Map.get specRes pos
  let recItem : CommitRecord := {
    aloneValid := c.aloneValid,
    batchTipPassed := true,
    candId := cid,
    closureDigest := c.closureDigest,
    evidenceClosure := c.evidenceClosure,
    evidenceValid := c.evidenceValid,
    headVersionsAtCommit := acc.newVersions,
    prefixSpecOutcome := pOut,
    readSet := c.readSet,
    rev := tipRev,
    wholeProgramPassed := decide (pOut = SpecOutcome.SpecPass),
  }
  let sup := if (c.isRevert && decide (c.revertTargetRev > 0)) = true then Quint.Set.ofList [c.revertTargetRev] else Quint.Set.ofList []
  { addedRecords := acc.addedRecords ++ [recItem],
    committedIds := Quint.Set.union acc.committedIds (Quint.Set.ofList [cid]),
    newVersions := applyWrites acc.newVersions c.writeDefs th,
    newlySuperseded := Quint.Set.union acc.newlySuperseded sup,
    prefixIdx := pos }

private theorem admStep_false_absorb {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    (th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)
    (cands : Quint.Map Int Candidate) (leaseMap : Quint.Map Int Int)
    (cancelled : Quint.Set Int) (l : List Int) (v : Quint.Map Int Int) :
    (l.foldl (admStep th cands leaseMap cancelled) { curVersions := v, ok := false }).ok = false := by
  induction l generalizing v with
  | nil => rfl
  | cons y ys ih =>
    simp only [List.foldl_cons, admStep, Bool.false_and, Bool.false_eq_true, ↓reduceIte]
    exact ih v

-- Joint induction connecting `prefixAdmissible`'s fold and `applyBatchPublish`'s fold
-- over the exact same prefix list `pref = Quint.List.slice q 0 k`, parameterized over
-- arbitrary `(MAX_SPEC_DEPTH, CANDS, DEFS, HOTSPOTS)`.
private theorem prefix_fold_sound
    {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    (th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)
    (pref : List Int)
    (cands : Quint.Map Int Candidate)
    (leaseMap : Quint.Map Int Int)
    (cancelled : Quint.Set Int)
    (commSet : Quint.Set Int)
    (tipRev : Int)
    (specRes : Quint.Map Int SpecOutcome)
    (acc : Rec_addedRecords_committedIds_newVersions_newlySuperseded_prefixIdx)
    (hPrefInCands : ∀ cid ∈ pref, cid ∈ CANDS)
    (hRevTarget : ∀ cid ∈ CANDS,
      (Quint.Map.get cands cid).isRevert = true →
      (Quint.Map.get cands cid).revertTargetRev > 0 →
      (Quint.Map.get cands cid).revertTargetRev ∈ commSet)
    (hAdm : (pref.foldl (admStep th cands leaseMap cancelled) { curVersions := acc.newVersions, ok := true }).ok = true)
    (hRecsOld : ∀ r ∈ acc.addedRecords,
      r.rev = tipRev ∧
      r.aloneValid = true ∧
      r.batchTipPassed = true ∧
      r.wholeProgramPassed = decide (r.prefixSpecOutcome = SpecOutcome.SpecPass) ∧
      r.evidenceValid = true ∧
      r.closureDigest > 0 ∧
      r.evidenceClosure = r.closureDigest ∧
      (∀ d ∈ DEFS, Quint.Map.get r.readSet d = 0 ∨ Quint.Map.get r.headVersionsAtCommit d = Quint.Map.get r.readSet d) ∧
      r.candId ∉ cancelled ∧
      r.candId ∈ acc.committedIds)
    (hCidsOld : ∀ cid, cid ∈ acc.committedIds →
      cid ∉ cancelled ∧ cid ∈ CANDS ∧ ∃ r ∈ acc.addedRecords, r.candId = cid)
    (hCidsSub : ∀ cid, cid ∈ acc.committedIds → cid ∈ acc.committedIds ∨ cid ∈ pref)
    (hSupOld : ∀ r, r ∈ acc.newlySuperseded → r ∈ commSet) :
    let res := pref.foldl (pubStep th cands tipRev specRes) acc
    (∀ r ∈ res.addedRecords,
      r.rev = tipRev ∧
      r.aloneValid = true ∧
      r.batchTipPassed = true ∧
      r.wholeProgramPassed = decide (r.prefixSpecOutcome = SpecOutcome.SpecPass) ∧
      r.evidenceValid = true ∧
      r.closureDigest > 0 ∧
      r.evidenceClosure = r.closureDigest ∧
      (∀ d ∈ DEFS, Quint.Map.get r.readSet d = 0 ∨ Quint.Map.get r.headVersionsAtCommit d = Quint.Map.get r.readSet d) ∧
      r.candId ∉ cancelled ∧
      r.candId ∈ res.committedIds) ∧
    (∀ cid, cid ∈ res.committedIds →
      cid ∉ cancelled ∧ cid ∈ CANDS ∧ ∃ r ∈ res.addedRecords, r.candId = cid) ∧
    (∀ cid, cid ∈ res.committedIds → cid ∈ acc.committedIds ∨ cid ∈ pref) ∧
    (∀ r, r ∈ res.newlySuperseded → r ∈ commSet) := by
  induction pref generalizing acc with
  | nil =>
    exact ⟨hRecsOld, hCidsOld, hCidsSub, hSupOld⟩
  | cons cid tail ih =>
    simp only [List.foldl_cons] at hAdm ⊢
    have hCidInCands : cid ∈ CANDS := hPrefInCands cid (List.mem_cons_self ..)
    have hTailInCands : ∀ x ∈ tail, x ∈ CANDS := fun x hx => hPrefInCands x (List.mem_cons_of_mem _ hx)
    have hStepTrue : (admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid).ok = true := by
      by_contra hF
      have hEqF : (admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid).ok = false := by
        cases h : (admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid).ok <;> simp_all
      have hStepEq : admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid =
          { curVersions := (admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid).curVersions, ok := false } := by
        cases h0 : admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid
        simp_all
      rw [hStepEq, admStep_false_absorb] at hAdm
      cases hAdm
    have hStepCur : (admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid).curVersions =
        applyWrites acc.newVersions (Quint.Map.get cands cid).writeDefs th := by
      simp only [admStep] at hStepTrue ⊢
      simp only [hStepTrue, ↓reduceIte]
    have hAdmTail : (tail.foldl (admStep th cands leaseMap cancelled)
        { curVersions := (pubStep th cands tipRev specRes acc cid).newVersions, ok := true }).ok = true := by
      have hRec : admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid =
          { curVersions := (pubStep th cands tipRev specRes acc cid).newVersions, ok := true } := by
        cases h0 : admStep th cands leaseMap cancelled { curVersions := acc.newVersions, ok := true } cid with
        | mk cv ok =>
          simp only [h0] at hStepTrue hStepCur
          subst hStepTrue
          simp only [pubStep] at hStepCur ⊢
          subst hStepCur
          rfl
      rwa [hRec] at hAdm
    have hGuards := hStepTrue
    simp only [admStep, Bool.true_and, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true'] at hGuards
    rcases hGuards with ⟨⟨⟨⟨⟨_hQueued, hNotCancBool⟩, hAlone⟩, hEv⟩, hRead⟩, _hLease⟩
    have hNotCanc : cid ∉ cancelled := by
      rw [Quint.Set.mem_eq_decide, decide_eq_false_iff_not] at hNotCancBool
      exact hNotCancBool
    have hEvParts : (Quint.Map.get cands cid).evidenceValid = true ∧
        (Quint.Map.get cands cid).closureDigest > 0 ∧
        (Quint.Map.get cands cid).evidenceClosure = (Quint.Map.get cands cid).closureDigest := by
      simp only [hasValidEvidence, Bool.and_eq_true, decide_eq_true_eq] at hEv
      exact ⟨hEv.1.1, hEv.1.2, hEv.2⟩
    have hReadParts : ∀ d ∈ DEFS,
        Quint.Map.get (Quint.Map.get cands cid).readSet d = 0 ∨
        Quint.Map.get acc.newVersions d = Quint.Map.get (Quint.Map.get cands cid).readSet d := by
      unfold readSetMatches at hRead
      simp only [Quint.Set.forall_eq_true, Bool.or_eq_true, decide_eq_true_eq] at hRead
      exact hRead
    have hIH := ih (pubStep th cands tipRev specRes acc cid) hTailInCands hAdmTail
      (by
        intro r hr
        simp only [pubStep] at hr ⊢
        rcases List.mem_append.mp hr with hold | hnew
        · have h := hRecsOld r hold
          refine ⟨h.1, h.2.1, h.2.2.1, h.2.2.2.1, h.2.2.2.2.1, h.2.2.2.2.2.1, h.2.2.2.2.2.2.1,
            h.2.2.2.2.2.2.2.1, h.2.2.2.2.2.2.2.2.1, ?_⟩
          rw [Quint.Set.mem_union]; exact Or.inl h.2.2.2.2.2.2.2.2.2
        · simp only [List.mem_singleton] at hnew
          subst hnew
          refine ⟨rfl, hAlone, rfl, rfl, hEvParts.1, hEvParts.2.1, hEvParts.2.2, hReadParts, hNotCanc, ?_⟩
          rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton]
          exact Or.inr rfl)
      (by
        intro x hx
        simp only [pubStep] at hx ⊢
        by_cases hxc : x = cid
        · subst hxc
          refine ⟨hNotCanc, hCidInCands, ?_⟩
          refine ⟨_, List.mem_append.mpr (Or.inr (List.mem_singleton_self _)), rfl⟩
        · have hold := hCidsOld x (Quint.Set.mem_of_mem_union_ofList hx hxc)
          rcases hold.2.2 with ⟨r, hr, hrc⟩
          exact ⟨hold.1, hold.2.1, r, List.mem_append.mpr (Or.inl hr), hrc⟩)
      (fun x hx => Or.inl hx)
      (by
        intro r hr
        simp only [pubStep, Quint.Set.mem_union] at hr
        rcases hr with hold | hnew
        · exact hSupOld r hold
        · split at hnew
          · rename_i hCond
            simp only [Bool.and_eq_true, decide_eq_true_eq] at hCond
            simp only [Quint.Set.mem_ofList, List.mem_singleton] at hnew
            subst hnew
            exact hRevTarget cid hCidInCands hCond.1 hCond.2
          · simp at hnew)
    refine ⟨hIH.1, hIH.2.1, ?_, hIH.2.2.2⟩
    intro x hx
    rcases hIH.2.2.1 x hx with hInAcc' | hInTail
    · simp only [pubStep, Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hInAcc'
      rcases hInAcc' with hOld | rfl
      · exact Or.inl hOld
      · exact Or.inr (List.mem_cons_self ..)
    · exact Or.inr (List.mem_cons_of_mem _ hInTail)

-- =========================================================================
-- Parametric Inductive Invariant Covering ALL 5 Global Safety Invariants
-- =========================================================================

structure Inv
    (MAX_SPEC_DEPTH : Int)
    (CANDS DEFS HOTSPOTS : Quint.Set Int)
    (s : State (FieldAbstractType MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)) : Prop where
  histOk : ∀ r ∈ s.history, Quint.Map.get s.revWholeProgramOk r = true
  commitsWpOk : ∀ r ∈ s.acceptedCommits,
    r.aloneValid = true ∧
    r.batchTipPassed = true ∧
    r.rev ∈ s.committedSet ∧
    r.wholeProgramPassed = decide (r.prefixSpecOutcome = SpecOutcome.SpecPass)
  commitsReadOk : ∀ r ∈ s.acceptedCommits, ∀ d ∈ DEFS,
    Quint.Map.get r.readSet d = 0 ∨ Quint.Map.get r.headVersionsAtCommit d = Quint.Map.get r.readSet d
  commitsEvOk : ∀ r ∈ s.acceptedCommits,
    r.evidenceValid = true ∧ r.closureDigest > 0 ∧ r.evidenceClosure = r.closureDigest
  queuedEvOk : ∀ cid ∈ CANDS,
    (Quint.Map.get s.candidates cid).status = CandStatus.Queued →
    hasValidEvidence (Quint.Map.get s.candidates cid) = true
  cancelDisjointCommitted : ∀ cid, ¬(cid ∈ s.cancelledCands ∧ cid ∈ s.committedCandIds)
  cancelNotInCommits : ∀ r ∈ s.acceptedCommits, r.candId ∉ s.cancelledCands
  cancelState : ∀ cid ∈ s.cancelledCands,
    (Quint.Map.get s.candidates cid).status = CandStatus.Cancelled ∧ cid ∉ s.queue
  committedStatus : ∀ cid ∈ s.committedCandIds,
    (Quint.Map.get s.candidates cid).status = CandStatus.Committed ∧
    cid ∈ CANDS ∧
    cid ∉ s.queue ∧
    ∃ r ∈ s.acceptedCommits, r.candId = cid
  commitsInCommittedIds : ∀ r ∈ s.acceptedCommits, r.candId ∈ s.committedCandIds
  cancelledInCands : ∀ cid ∈ s.cancelledCands, cid ∈ CANDS
  queueInCands : ∀ cid ∈ s.queue, cid ∈ CANDS
  queueNodup : s.queue.Nodup
  histLenGe1 : 1 ≤ Quint.List.length s.history
  histMono : s.prevHistoryLen ≤ Quint.List.length s.history
  histFirst : Quint.List.nth s.history 0 = 0
  histLast : Quint.List.nth s.history (Quint.List.length s.history - 1) = s.headRev
  committedInHist : ∀ r ∈ s.committedSet, r ∈ s.history
  supersededInCommitted : ∀ r ∈ s.supersededRevs, r ∈ s.committedSet
  revertTargetOk : ∀ cid ∈ CANDS,
    (Quint.Map.get s.candidates cid).isRevert = true →
    (Quint.Map.get s.candidates cid).revertTargetRev > 0 →
    (Quint.Map.get s.candidates cid).revertTargetRev ∈ s.committedSet

theorem inv_init
    {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    {th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    {s : State (FieldAbstractType MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)}
    (h : Initial th s) : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS s := by
  cases h
  constructor
  · intro r hr; dsimp only at hr ⊢; simp only [List.mem_singleton] at hr; subst hr; decide
  · intro r hr; cases hr
  · intro r hr; cases hr
  · intro r hr; cases hr
  · intro cid hcid hq
    rw [Quint.Map.get_mapBy _ hcid] at hq
    simp [emptyCandidate] at hq
  · intro cid ⟨hc, _⟩; simp at hc
  · intro r hr; cases hr
  · intro cid hc; simp at hc
  · intro cid hc; simp at hc
  · intro r hr; cases hr
  · intro cid hc; simp at hc
  · intro cid hq; cases hq
  · exact List.nodup_nil
  · dsimp only [Quint.List.length]; exact Int.le_refl 1
  · dsimp only [Quint.List.length]; exact Int.le_refl 1
  · rfl
  · rfl
  · intro r hr; simp at hr; subst hr; exact List.mem_singleton_self 0
  · intro r hr; simp at hr
  · intro cid hcid hrev
    rw [Quint.Map.get_mapBy _ hcid] at hrev
    simp [emptyCandidate] at hrev

theorem inv_step
    {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    {th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    {s s' : State (FieldAbstractType MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)}
    (h : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS s) (hs : Step th s s') :
    Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS s' := by
  rcases h with ⟨hHist, hWp, hRead, hEv, hQEv, hDisj, hCancRec, hCancSt, hCommSt, hRecComm, hCancDom, hQDom, hQNd,
    hLen1, hMono, hFirst, hLast, hCommHist, hSupComm, hRevTgt⟩
  cases hs with
  | propose _ _ _ x _ _ _ _ _ _ _ _ _ _ hIdle hNotCanc hNotComm =>
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      by_cases hcx : cid = x
      · subst hcx; simp [Quint.Map.get_put_self] at hq
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hq ⊢
        exact hQEv cid hcid hq
    · exact hDisj
    · exact hCancRec
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotCanc (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCancSt cid hcid
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotComm (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCommSt cid hcid
    · exact hRecComm
    · exact hCancDom
    · exact hQDom
    · exact hQNd
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      by_cases hcx : cid = x
      · subst hcx; simp [Quint.Map.get_put_self] at hrev
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
  | proposeRevert _ _ x _ _ _ _ _ _ _ _ _ hTgtComm hIdle hNotCanc hNotComm =>
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      by_cases hcx : cid = x
      · subst hcx; simp [Quint.Map.get_put_self] at hq
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hq ⊢
        exact hQEv cid hcid hq
    · exact hDisj
    · exact hCancRec
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotCanc (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCancSt cid hcid
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotComm (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCommSt cid hcid
    · exact hRecComm
    · exact hCancDom
    · exact hQDom
    · exact hQNd
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      by_cases hcx : cid = x
      · subst hcx; rw [Quint.Map.get_put_self]; exact hTgtComm
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
  | acquireLease =>
    exact ⟨hHist, hWp, hRead, hEv, hQEv, hDisj, hCancRec, hCancSt, hCommSt, hRecComm, hCancDom, hQDom, hQNd,
      hLen1, Int.le_refl _, hFirst, hLast, hCommHist, hSupComm, hRevTgt⟩
  | releaseLease =>
    exact ⟨hHist, hWp, hRead, hEv, hQEv, hDisj, hCancRec, hCancSt, hCommSt, hRecComm, hCancDom, hQDom, hQNd,
      hLen1, Int.le_refl _, hFirst, hLast, hCommHist, hSupComm, hRevTgt⟩
  | validateCandidate x hx _ hProp hNotCanc =>
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self] at hq
        split at hq <;> simp at hq
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hq ⊢
        exact hQEv cid hcid hq
    · exact hDisj
    · exact hCancRec
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotCanc (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCancSt cid hcid
    · intro cid hcid
      have hne : x ≠ cid := by
        intro heq
        have h1 := (hCommSt cid hcid).1
        rw [← heq, hProp] at h1; cases h1
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCommSt cid hcid
    · exact hRecComm
    · exact hCancDom
    · exact hQDom
    · exact hQNd
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self] at hrev hpos ⊢
        simp only [apply_ite Candidate.isRevert, apply_ite Candidate.revertTargetRev, ite_self] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
  | enqueueCandidate x hx _ hVal hNotCanc hNotInQ _ hHasEv _ =>
    have hNotInQMem : x ∉ s.queue := by
      intro hm; exact hNotInQ ((listContains_eq_true s.queue x).mpr hm)
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self]
        simpa [hasValidEvidence] using hHasEv
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hq ⊢
        exact hQEv cid hcid hq
    · exact hDisj
    · exact hCancRec
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotCanc (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      refine ⟨(hCancSt cid hcid).1, ?_⟩
      simp only [List.mem_append, List.mem_singleton, not_or]
      exact ⟨(hCancSt cid hcid).2, Ne.symm hne⟩
    · intro cid hcid
      have hne : x ≠ cid := by
        intro heq
        have h1 := (hCommSt cid hcid).1
        rw [← heq, hVal] at h1; cases h1
      rw [Quint.Map.get_put_of_ne _ hne]
      refine ⟨(hCommSt cid hcid).1, (hCommSt cid hcid).2.1, ?_, (hCommSt cid hcid).2.2.2⟩
      simp only [List.mem_append, List.mem_singleton, not_or]
      exact ⟨(hCommSt cid hcid).2.2.1, Ne.symm hne⟩
    · exact hRecComm
    · exact hCancDom
    · intro cid hq
      rcases List.mem_append.mp hq with hold | hnew
      · exact hQDom cid hold
      · simp only [List.mem_singleton] at hnew; subst hnew; exact hx
    · rw [List.nodup_append]
      refine ⟨hQNd, by simp, ?_⟩
      intro a ha b hb hab
      simp only [List.mem_singleton] at hb
      subst hb; subst hab
      exact hNotInQMem ha
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
  | replayCandidate x hx _ _ _ hStatus hNotCanc _ =>
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self] at hq
        split at hq <;> simp at hq
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hq ⊢
        exact hQEv cid hcid hq
    · exact hDisj
    · exact hCancRec
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotCanc (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCancSt cid hcid
    · intro cid hcid
      have hne : x ≠ cid := by
        intro heq
        have h1 := (hCommSt cid hcid).1
        rw [← heq] at h1
        rw [h1] at hStatus
        simp at hStatus
      rw [Quint.Map.get_put_of_ne _ hne]
      exact hCommSt cid hcid
    · exact hRecComm
    · exact hCancDom
    · exact hQDom
    · exact hQNd
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self] at hrev hpos ⊢
        simp only [apply_ite Candidate.isRevert, apply_ite Candidate.revertTargetRev, ite_self] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
  | evalSpecBatch =>
    exact ⟨hHist, hWp, hRead, hEv, hQEv, hDisj, hCancRec, hCancSt, hCommSt, hRecComm, hCancDom, hQDom, hQNd,
      hLen1, Int.le_refl _, hFirst, hLast, hCommHist, hSupComm, hRevTgt⟩
  | publishBatch k hk _ hkLen _ hAdm =>
    have hKge1 : 1 ≤ k := by
      simp [SPEC_DEPTHS] at hk
      omega
    let initAcc : Rec_addedRecords_committedIds_newVersions_newlySuperseded_prefixIdx :=
      { addedRecords := [], committedIds := Quint.Set.ofList [],
        newVersions := s.headVersions, newlySuperseded := Quint.Set.ofList [], prefixIdx := 0 }
    have hAdmFold :
        ((Quint.List.slice s.queue 0 k).foldl (admStep th s.candidates s.leases s.cancelledCands)
          { curVersions := initAcc.newVersions, ok := true }).ok = true := by
      unfold prefixAdmissible at hAdm
      have hNotCond : ¬((decide (k < 1) || decide (k > Quint.List.length s.queue)) = true) := by
        simp only [Bool.or_eq_true, decide_eq_true_eq]
        omega
      simp only [hNotCond] at hAdm
      exact hAdm
    have hPrefDom : ∀ cid ∈ Quint.List.slice s.queue 0 k, cid ∈ CANDS :=
      fun cid hc => hQDom cid (mem_of_mem_slice hc)
    have hPub := prefix_fold_sound th
      (Quint.List.slice s.queue 0 k) s.candidates s.leases s.cancelledCands
      s.committedSet (s.headRev + 1) s.specResults initAcc
      hPrefDom hRevTgt hAdmFold
      (fun _ hr => by cases hr)
      (fun _ hc => by simp [initAcc] at hc)
      (fun _ hc => by simp [initAcc] at hc)
      (fun _ hs => by simp [initAcc] at hs)
    let foldRes := (Quint.List.slice s.queue 0 k).foldl (pubStep th s.candidates (s.headRev + 1) s.specResults) initAcc
    have hPubDef : applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th =
        { addedRecords := foldRes.addedRecords,
          committedIds := foldRes.committedIds,
          newHead := s.headRev + 1,
          newVersions := foldRes.newVersions,
          newlySuperseded := foldRes.newlySuperseded } := rfl
    rcases hPub with ⟨hNewRecs, hNewCids, hNewSub, hNewSup⟩
    have hNewHead : (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).newHead = s.headRev + 1 := by
      rw [hPubDef]
    have hAddedEq : (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).addedRecords = foldRes.addedRecords := by
      rw [hPubDef]
    have hCidsEq : (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).committedIds = foldRes.committedIds := by
      rw [hPubDef]
    have hSupEq : (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).newlySuperseded = foldRes.newlySuperseded := by
      rw [hPubDef]
    constructor <;> dsimp only
    · intro r hr
      rw [hNewHead] at hr ⊢
      rcases List.mem_append.mp hr with hold | hnew
      · rw [Quint.Map.get_put]
        split <;> simp [hHist r hold]
      · simp only [List.mem_singleton] at hnew
        subst hnew
        exact Quint.Map.get_put_self _ _ _
    · intro r hr
      rw [hAddedEq] at hr
      rw [hNewHead]
      rcases List.mem_append.mp hr with hold | hnew
      · have h := hWp r hold
        exact ⟨h.1, h.2.1, by rw [Quint.Set.mem_union]; exact Or.inl h.2.2.1, h.2.2.2⟩
      · have hr' := hNewRecs r hnew
        refine ⟨hr'.2.1, hr'.2.2.1, ?_, hr'.2.2.2.1⟩
        rw [hr'.1, Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton]
        exact Or.inr rfl
    · intro r hr
      rw [hAddedEq] at hr
      rcases List.mem_append.mp hr with hold | hnew
      · exact hRead r hold
      · exact (hNewRecs r hnew).2.2.2.2.2.2.2.1
    · intro r hr
      rw [hAddedEq] at hr
      rcases List.mem_append.mp hr with hold | hnew
      · exact hEv r hold
      · have hr' := hNewRecs r hnew
        exact ⟨hr'.2.2.2.2.1, hr'.2.2.2.2.2.1, hr'.2.2.2.2.2.2.1⟩
    · intro cid hcid hq
      rw [Quint.Map.get_mapBy _ hcid] at hq ⊢
      by_cases hIn : Quint.Set.mem cid (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).committedIds = true
      · simp only [hIn, ↓reduceIte] at hq; cases hq
      · simp only [hIn] at hq ⊢
        exact hQEv cid hcid hq
    · intro cid ⟨hc, hcm⟩
      rw [hCidsEq, Quint.Set.mem_union] at hcm
      rcases hcm with hold | hnew
      · exact hDisj cid ⟨hc, hold⟩
      · exact (hNewCids cid hnew).1 hc
    · intro r hr
      rw [hAddedEq] at hr
      rcases List.mem_append.mp hr with hold | hnew
      · exact hCancRec r hold
      · exact (hNewRecs r hnew).2.2.2.2.2.2.2.2.1
    · intro cid hcid
      have hInCands : cid ∈ CANDS := hCancDom cid hcid
      have hNotInNew : cid ∉ (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).committedIds := by
        rw [hCidsEq]
        exact fun hm => (hNewCids cid hm).1 hcid
      have hNotMemBool : Quint.Set.mem cid (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).committedIds ≠ true :=
        fun hMem => hNotInNew ((Quint.Set.mem_eq_true _ _).mp hMem)
      refine ⟨?_, ?_⟩
      · rw [Quint.Map.get_mapBy _ hInCands]
        simp only [hNotMemBool]
        exact (hCancSt cid hcid).1
      · intro hInSlice
        exact (hCancSt cid hcid).2 (mem_of_mem_slice hInSlice)
    · intro cid hcid
      rw [hCidsEq, Quint.Set.mem_union] at hcid
      rcases hcid with hold | hnew
      · have hInCands : cid ∈ CANDS := (hCommSt cid hold).2.1
        rcases (hCommSt cid hold).2.2.2 with ⟨r, hr, hrc⟩
        refine ⟨?_, hInCands, fun hInSlice => (hCommSt cid hold).2.2.1 (mem_of_mem_slice hInSlice),
          r, List.mem_append.mpr (Or.inl hr), hrc⟩
        rw [Quint.Map.get_mapBy _ hInCands]
        split
        · rfl
        · exact (hCommSt cid hold).1
      · have hInCands : cid ∈ CANDS := (hNewCids cid hnew).2.1
        rcases (hNewCids cid hnew).2.2 with ⟨r, hr, hrc⟩
        have hMemBool : Quint.Set.mem cid (applyBatchPublish s.queue k s.candidates s.headRev s.headVersions s.specResults true th).committedIds = true := by
          rw [hCidsEq]
          exact (Quint.Set.mem_eq_true _ _).mpr hnew
        have hInPref : cid ∈ Quint.List.slice s.queue 0 k := by
          rcases hNewSub cid hnew with hEmpty | hPref
          · simp [initAcc] at hEmpty
          · exact hPref
        refine ⟨?_, hInCands, fun hInRest => slice_disjoint_take_drop hQNd (by omega) hInPref hInRest,
          r, ?_, hrc⟩
        · rw [Quint.Map.get_mapBy _ hInCands]
          simp only [hMemBool, ↓reduceIte]
        · rw [hAddedEq]
          exact List.mem_append.mpr (Or.inr hr)
    · intro r hr
      rw [hAddedEq] at hr
      rw [hCidsEq, Quint.Set.mem_union]
      rcases List.mem_append.mp hr with hold | hnew
      · exact Or.inl (hRecComm r hold)
      · exact Or.inr (hNewRecs r hnew).2.2.2.2.2.2.2.2.2
    · exact hCancDom
    · intro cid hq
      exact hQDom cid (mem_of_mem_slice hq)
    · exact nodup_slice hQNd
    · rw [Quint.List.length_append]
      exact Int.le_trans hLen1 (Int.le_add_of_nonneg_right (Quint.List.length_nonneg _))
    · rw [Quint.List.length_append]
      exact Int.le_add_of_nonneg_right (Quint.List.length_nonneg _)
    · rw [Quint.List.nth_append_left _ (by omega)]
      exact hFirst
    · exact nth_append_singleton_last s.history _
    · intro r hr
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hr
      rw [List.mem_append, List.mem_singleton]
      rcases hr with hold | hnew
      · exact Or.inl (hCommHist r hold)
      · exact Or.inr hnew
    · intro r hr
      rw [hSupEq] at hr
      rw [Quint.Set.mem_union] at hr ⊢
      rcases hr with hold | hnew
      · exact Or.inl (hSupComm r hold)
      · exact Or.inl (hNewSup r hnew)
    · intro cid hcid hrev hpos
      rw [Quint.Set.mem_union]
      rw [Quint.Map.get_mapBy _ hcid] at hrev hpos ⊢
      simp only [apply_ite Candidate.isRevert, apply_ite Candidate.revertTargetRev, ite_self] at hrev hpos ⊢
      exact Or.inl (hRevTgt cid hcid hrev hpos)
  | bisectBatch k hk _ hkLen _ =>
    have hKge1 : 1 ≤ k := by
      simp [SPEC_DEPTHS] at hk
      omega
    set mid : Int := if k = 1 then 0 else Quint.Int.div k 2
    have hMidBounds : 0 ≤ mid ∧ mid ≤ k := by
      simp only [mid]
      split
      · omega
      · unfold Quint.Int.div
        rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]
        omega
    have hEjectedSub : ∀ cid, cid ∈ listToSet (Quint.List.slice s.queue mid k) → cid ∈ s.queue := by
      intro cid hc
      rw [mem_listToSet] at hc
      exact mem_of_mem_slice hc
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      rw [Quint.Map.get_mapBy _ hcid] at hq ⊢
      by_cases hEj : Quint.Set.mem cid (listToSet (Quint.List.slice s.queue mid k)) = true
      · simp only [hEj, ↓reduceIte] at hq
        split at hq <;> cases hq
      · simp only [hEj] at hq ⊢
        exact hQEv cid hcid hq
    · exact hDisj
    · exact hCancRec
    · intro cid hcid
      have hInCands : cid ∈ CANDS := hCancDom cid hcid
      have hNotInQ : cid ∉ s.queue := (hCancSt cid hcid).2
      have hNotEj : cid ∉ listToSet (Quint.List.slice s.queue mid k) :=
        fun hm => hNotInQ (hEjectedSub cid hm)
      have hNotEjBool : Quint.Set.mem cid (listToSet (Quint.List.slice s.queue mid k)) ≠ true :=
        fun hMem => hNotEj ((Quint.Set.mem_eq_true _ _).mp hMem)
      refine ⟨?_, ?_⟩
      · rw [Quint.Map.get_mapBy _ hInCands]
        simp only [hNotEjBool]
        exact (hCancSt cid hcid).1
      · simp only [List.mem_append, not_or]
        exact ⟨fun h1 => hNotInQ (mem_of_mem_slice h1), fun h2 => hNotInQ (mem_of_mem_slice h2)⟩
    · intro cid hcid
      have hInCands : cid ∈ CANDS := (hCommSt cid hcid).2.1
      have hNotInQ : cid ∉ s.queue := (hCommSt cid hcid).2.2.1
      have hNotEj : cid ∉ listToSet (Quint.List.slice s.queue mid k) :=
        fun hm => hNotInQ (hEjectedSub cid hm)
      have hNotEjBool : Quint.Set.mem cid (listToSet (Quint.List.slice s.queue mid k)) ≠ true :=
        fun hMem => hNotEj ((Quint.Set.mem_eq_true _ _).mp hMem)
      refine ⟨?_, hInCands, ?_, (hCommSt cid hcid).2.2.2⟩
      · rw [Quint.Map.get_mapBy _ hInCands]
        simp only [hNotEjBool]
        exact (hCommSt cid hcid).1
      · simp only [List.mem_append, not_or]
        exact ⟨fun h1 => hNotInQ (mem_of_mem_slice h1), fun h2 => hNotInQ (mem_of_mem_slice h2)⟩
    · exact hRecComm
    · exact hCancDom
    · intro cid hq
      rcases List.mem_append.mp hq with h1 | h2
      · exact hQDom cid (mem_of_mem_slice h1)
      · exact hQDom cid (mem_of_mem_slice h2)
    · exact nodup_bisect_concat hQNd hMidBounds.1 hMidBounds.2
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      rw [Quint.Map.get_mapBy _ hcid] at hrev hpos ⊢
      simp only [apply_ite Candidate.isRevert, apply_ite Candidate.revertTargetRev, ite_self] at hrev hpos ⊢
      exact hRevTgt cid hcid hrev hpos
  | cancelCandidate x hx _ hSt hNotCanc =>
    have hNotCommX : x ∉ s.committedCandIds := by
      intro hCommX
      have h1 := (hCommSt x hCommX).1
      rw [h1] at hSt
      simp at hSt
    constructor <;> dsimp only
    · exact hHist
    · exact hWp
    · exact hRead
    · exact hEv
    · intro cid hcid hq
      by_cases hcx : cid = x
      · subst hcx; simp [Quint.Map.get_put_self] at hq
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hq ⊢
        exact hQEv cid hcid hq
    · intro cid ⟨hc, hcm⟩
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hc
      rcases hc with hold | rfl
      · exact hDisj cid ⟨hold, hcm⟩
      · exact hNotCommX hcm
    · intro r hr hIn
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hIn
      rcases hIn with hold | hEq
      · exact hCancRec r hr hold
      · exact hNotCommX (hEq ▸ hRecComm r hr)
    · intro cid hcid
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hcid
      rcases hcid with hold | rfl
      · have hne : x ≠ cid := fun heq => hNotCanc (heq ▸ hold)
        rw [Quint.Map.get_put_of_ne _ hne]
        refine ⟨(hCancSt cid hold).1, ?_⟩
        split
        · intro hm; exact (hCancSt cid hold).2 (mem_listRemove.mp hm).1
        · exact (hCancSt cid hold).2
      · rw [Quint.Map.get_put_self]
        refine ⟨rfl, ?_⟩
        split
        · intro hm; exact (mem_listRemove.mp hm).2 rfl
        · rename_i hNotCont
          intro hm
          exact hNotCont ((listContains_eq_true s.queue cid).mpr hm)
    · intro cid hcid
      have hne : x ≠ cid := fun heq => hNotCommX (heq ▸ hcid)
      rw [Quint.Map.get_put_of_ne _ hne]
      refine ⟨(hCommSt cid hcid).1, (hCommSt cid hcid).2.1, ?_, (hCommSt cid hcid).2.2.2⟩
      split
      · intro hm; exact (hCommSt cid hcid).2.2.1 (mem_listRemove.mp hm).1
      · exact (hCommSt cid hcid).2.2.1
    · exact hRecComm
    · intro cid hcid
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hcid
      rcases hcid with hold | rfl
      · exact hCancDom cid hold
      · exact hx
    · intro cid hq
      split at hq
      · exact hQDom cid (mem_listRemove.mp hq).1
      · exact hQDom cid hq
    · split
      · exact hQNd.filter _
      · exact hQNd
    · exact hLen1
    · exact Int.le_refl _
    · exact hFirst
    · exact hLast
    · exact hCommHist
    · exact hSupComm
    · intro cid hcid hrev hpos
      by_cases hcx : cid = x
      · subst hcx
        rw [Quint.Map.get_put_self] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos
      · have hne : x ≠ cid := Ne.symm hcx
        rw [Quint.Map.get_put_of_ne _ hne] at hrev hpos ⊢
        exact hRevTgt cid hcid hrev hpos

private theorem inv_reachable
    {MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS}
    (th : Theory MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS)
    (st : State (FieldAbstractType MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS))
    (hr : (relationalTransitionSystem MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS).reachable th st) :
    Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS st :=
  reachable_induction
    (P := fun _ s => Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS s)
    (fun _ _ _ hi => inv_init hi)
    (fun _ _ _ _ hP hst => inv_step hP hst) th st hr

-- =========================================================================
-- ALL SEVEN Top-Level Audited Parametric Safety Theorems (`holds%`)
-- Quantified over EVERY `(MAX_SPEC_DEPTH, CANDS, DEFS, HOTSPOTS)`!
-- =========================================================================

theorem inv_no_bad_accepted_revision_holds : holds% inv_no_bad_accepted_revision := by
  intro MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr
  have hInv : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS st := inv_reachable th st hr
  change (Quint.List.foldl st.history true fun ok r => ok && Quint.Map.get st.revWholeProgramOk r) = true ∧
    (Quint.List.foldl st.acceptedCommits true fun ok rec =>
      ((((ok && rec.aloneValid) && rec.batchTipPassed) &&
        Quint.Set.mem rec.rev st.committedSet) &&
        Quint.Map.get st.revWholeProgramOk rec.rev) &&
        decide (rec.wholeProgramPassed = decide (rec.prefixSpecOutcome = SpecOutcome.SpecPass))) = true
  constructor
  · exact (foldl_and_true st.history (fun r => Quint.Map.get st.revWholeProgramOk r)).mpr hInv.histOk
  · rw [show (fun ok (rec : CommitRecord) =>
            ((((ok && rec.aloneValid) && rec.batchTipPassed) &&
              Quint.Set.mem rec.rev st.committedSet) &&
              Quint.Map.get st.revWholeProgramOk rec.rev) &&
              decide (rec.wholeProgramPassed = decide (rec.prefixSpecOutcome = SpecOutcome.SpecPass))) =
            (fun ok (rec : CommitRecord) =>
              ok && ((((rec.aloneValid && rec.batchTipPassed) &&
                Quint.Set.mem rec.rev st.committedSet) &&
                Quint.Map.get st.revWholeProgramOk rec.rev) &&
                decide (rec.wholeProgramPassed = decide (rec.prefixSpecOutcome = SpecOutcome.SpecPass)))) by
          funext ok rec; cases ok <;> simp]
    rw [foldl_and_true]
    intro r hr
    have h := hInv.commitsWpOk r hr
    have hRevHist : r.rev ∈ st.history := hInv.committedInHist r.rev h.2.2.1
    have hRevOk : Quint.Map.get st.revWholeProgramOk r.rev = true := hInv.histOk r.rev hRevHist
    have hRevMem : Quint.Set.mem r.rev st.committedSet = true := (Quint.Set.mem_eq_true _ _).mpr h.2.2.1
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨⟨⟨⟨h.1, h.2.1⟩, hRevMem⟩, hRevOk⟩, h.2.2.2⟩

theorem inv_read_set_matched_at_commit_holds : holds% inv_read_set_matched_at_commit := by
  intro MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr
  have hInv : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS st := inv_reachable th st hr
  change (Quint.List.foldl st.acceptedCommits true fun ok rec =>
    ok && Quint.Set.«forall» DEFS fun d =>
      decide (Quint.Map.get rec.readSet d = 0) ||
        decide (Quint.Map.get rec.headVersionsAtCommit d = Quint.Map.get rec.readSet d)) = true
  rw [foldl_and_true]
  intro r hr
  rw [Quint.Set.forall_eq_true]
  intro d hd
  simp only [Bool.or_eq_true, decide_eq_true_eq]
  exact hInv.commitsReadOk r hr d hd

theorem inv_evidence_matches_closure_holds : holds% inv_evidence_matches_closure := by
  intro MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr
  have hInv : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS st := inv_reachable th st hr
  change (Quint.List.foldl st.acceptedCommits true fun ok rec =>
      ((ok && rec.evidenceValid) && decide (rec.closureDigest > 0)) &&
        decide (rec.evidenceClosure = rec.closureDigest)) = true ∧
    ∀ (cid : Int), cid ∈ CANDS →
      (Quint.Map.get st.candidates cid).status = CandStatus.Queued →
      hasValidEvidence (Quint.Map.get st.candidates cid) = true
  constructor
  · rw [show (fun ok (rec : CommitRecord) =>
            ((ok && rec.evidenceValid) && decide (rec.closureDigest > 0)) &&
              decide (rec.evidenceClosure = rec.closureDigest)) =
            (fun ok (rec : CommitRecord) =>
            ok && ((rec.evidenceValid && decide (rec.closureDigest > 0)) &&
              decide (rec.evidenceClosure = rec.closureDigest))) by
          funext ok rec; cases ok <;> simp]
    rw [foldl_and_true]
    intro r hr
    have h := hInv.commitsEvOk r hr
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩
  · exact hInv.queuedEvOk

theorem inv_no_accepted_commit_lost_holds : holds% inv_no_accepted_commit_lost := by
  intro MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr
  have hInv : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS st := inv_reachable th st hr
  change ((((((Quint.List.length st.history ≥ 1 ∧ Quint.List.length st.history ≥ st.prevHistoryLen) ∧
      Quint.List.nth st.history 0 = 0) ∧
      Quint.List.nth st.history (Quint.List.length st.history - 1) = st.headRev) ∧
      ∀ (r : Int), r ∈ st.committedSet → listContains st.history r = true) ∧
      ∀ (r : Int), r ∈ st.supersededRevs → r ∈ st.committedSet ∧ listContains st.history r = true) ∧
      ∀ (cid : Int), cid ∈ st.committedCandIds →
        (Quint.Map.get st.candidates cid).status = CandStatus.Committed ∧
        (Quint.List.foldl st.acceptedCommits false fun found rec => found || decide (rec.candId = cid)) = true)
  refine ⟨⟨⟨⟨⟨⟨hInv.histLenGe1, hInv.histMono⟩, hInv.histFirst⟩, hInv.histLast⟩, ?_⟩, ?_⟩, ?_⟩
  · intro r hrc
    exact (listContains_eq_true st.history r).mpr (hInv.committedInHist r hrc)
  · intro r hrs
    have hrc := hInv.supersededInCommitted r hrs
    exact ⟨hrc, (listContains_eq_true st.history r).mpr (hInv.committedInHist r hrc)⟩
  · intro cid hcid
    refine ⟨(hInv.committedStatus cid hcid).1, ?_⟩
    rw [foldl_or_false]
    rcases (hInv.committedStatus cid hcid).2.2.2 with ⟨r, hr, hrc⟩
    exact ⟨r, hr, decide_eq_true hrc⟩

theorem inv_cancelled_never_publishes_holds : holds% inv_cancelled_never_publishes := by
  intro MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr
  have hInv : Inv MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS st := inv_reachable th st hr
  change (Quint.Set.intersect st.cancelledCands st.committedCandIds = Quint.Set.ofList [] ∧
      (Quint.List.foldl st.acceptedCommits true fun ok rec => ok && !Quint.Set.mem rec.candId st.cancelledCands) = true) ∧
    ∀ (cid : Int), cid ∈ st.cancelledCands →
      (Quint.Map.get st.candidates cid).status = CandStatus.Cancelled ∧ ¬listContains st.queue cid = true
  refine ⟨⟨set_intersect_empty_of_disjoint _ _ hInv.cancelDisjointCommitted, ?_⟩, ?_⟩
  · rw [foldl_and_true]
    intro r hr
    simp only [Bool.not_eq_true', Quint.Set.mem_eq_decide, decide_eq_false_iff_not]
    exact hInv.cancelNotInCommits r hr
  · intro cid hcid
    refine ⟨(hInv.cancelState cid hcid).1, ?_⟩
    rw [listContains_eq_true]
    exact (hInv.cancelState cid hcid).2

theorem all_invariants_holds : holds% all_invariants := by
  intro MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr
  exact ⟨⟨⟨⟨inv_no_bad_accepted_revision_holds MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr,
            inv_read_set_matched_at_commit_holds MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr⟩,
          inv_evidence_matches_closure_holds MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr⟩,
        inv_no_accepted_commit_lost_holds MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr⟩,
        inv_cancelled_never_publishes_holds MAX_SPEC_DEPTH CANDS DEFS HOTSPOTS th st hr⟩

theorem inv_all_holds : holds% inv_all :=
  all_invariants_holds

end commit_queue_param
