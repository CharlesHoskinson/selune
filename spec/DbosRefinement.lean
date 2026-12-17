import dbos_delivery_proofs
import dbos_workflow_proofs
import DbosDecisions
import DbosImplementation

open DbosImpl

namespace dbos_delivery

-- A reservation survives restart. Before confirmation it corresponds to a
-- sending row, afterwards to sent. A fresh key has neither flag.
theorem dispatchBound (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) (expected : String) (lead : Option String) :
    s.sends + (if Effect.prompt ∈ deliver expected lead s.confirmed (s.reserved && !s.confirmed)
                then 1 else 0) ≤ 1 := by
  have bound := (safe th s hr).1.1
  have fresh := (safe th s hr).1.2.1
  cases hc : s.confirmed <;> cases h : s.reserved <;> simp [deliver] <;> grind

-- Map an acknowledged slot to the key-specific commit input. Advancing
-- before a confirmed delivery would persist a cursor over an unsent signal.
theorem committedCursor (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) (old : Cursors)
    (seen : List String) (offsets : List (String × Nat)) :
    s.cursor = true → persist old seen offsets [s.confirmed] = (seen ++ old.1, offsets) := by
  intro advanced
  have ack : s.confirmed = true := inv_cursor_holds th s hr advanced
  simp [persist,ack]

theorem retryAfterRefusal (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) (failed : s.failed = true) :
    s.reserved = false ∧ s.sends = 0 := by
  have h := (safe th s hr).1.2
  exact ⟨h.2.2.2 failed, h.1 (h.2.2.2 failed)⟩

theorem heldNoRetry (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) (expected : String) (lead : Option String)
    (held : s.held = true) :
    Effect.prompt ∉ deliver expected lead s.confirmed (s.reserved && !s.confirmed) := by
  obtain ⟨r,c⟩ := (safe th s hr).2.2.1 held
  simp [deliver,r,c]

end dbos_delivery

namespace dbos_workflow

-- Reconstruct the durable prefix from the state of a two-step check.
-- Failed tests have no proof call, even after a restart.
def checkTrace (s : State FieldAbstractType) :=
  if s.tests = 0 then DbosImpl.replay [] (steps .verify)
  else if s.proofs = 0 then DbosImpl.resume (if s.testOK then 0 else 1)
  else DbosImpl.replay [0,if s.proofOK then 0 else 1] (steps .verify)

theorem nextProof (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) :
    (checkTrace s).head? = some (.reuse 0) ∧ Effect.execute "prove" ∈ checkTrace s ↔
      s.testOK = true ∧ s.proofs = 0 := by
  have test : s.tests = 0 → s.testOK = false := by
    apply reachable_induction (P := fun _ t ↦ t.tests = 0 → t.testOK = false) _ _ th s hr
    · intro _ _ _ h
      cases h
      grind
    · intro _ _ _ _ prev h
      cases h <;> grind
  by_cases ht : s.tests = 0
  · simp [checkTrace,ht,test ht,steps,DbosImpl.replay]
  by_cases hp : s.proofs = 0 <;> cases hk : s.testOK <;>
    simp [checkTrace,ht,hp,hk,steps,DbosImpl.resume,DbosImpl.replay]

theorem evidenceSound (th : Theory) (s : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th s) :
    (verdict .success s.accepted).2 = 0 → s.testOK = true ∧ s.proofOK = true := by
  have safe := inv_evidence_holds th s hr
  cases ha : s.accepted <;> simp [verdict]
  exact safe ha

end dbos_workflow

namespace DbosImpl

theorem completeReceipt (id stored : String) (plan actual : List String) (prior : Bool)
    (ok : validate id stored plan actual prior true = true) : actual = plan := by
  obtain ⟨_,hn,eq,le,_,success⟩ := of_decide_eq_true ok
  have pos := List.length_pos_iff.mpr hn
  have len := Dbos.complete plan.length actual.length (by
    simp [Dbos.validPrefix,success]
    omega)
  simpa [len] using eq.symm

end DbosImpl
