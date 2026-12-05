import Lean.Elab.Tactic.Omega

namespace JenevelleV3

-- Pure policy kernels. Browser effects, clients and refinement are open.
def nextRevision (durable ceiling : Nat) : Option Nat :=
  if durable < ceiling then some (durable + 1) else none

theorem nextRevisionBounded {durable ceiling next : Nat}
    (result : nextRevision durable ceiling = some next) :
    durable < next ∧ next ≤ ceiling := by
  unfold nextRevision at result
  split at result <;> simp_all <;> omega

theorem nextRevisionAtCeiling (ceiling : Nat) :
    nextRevision ceiling ceiling = none := by
  simp [nextRevision]

def remainingWriteCanClear (current completed durable : Nat) : Prop :=
  completed = current ∧ durable = current

theorem staleAckKeepsIntent {current completed durable : Nat}
    (older : completed < current) :
    ¬ remainingWriteCanClear current completed durable := by
  intro h
  exact (Nat.ne_of_lt older) h.1

def admitWorker (outstanding : Nat) : Nat :=
  if outstanding < 4 then outstanding + 1 else outstanding

theorem admitWorkerBounded {outstanding : Nat} (prior : outstanding ≤ 4) :
    admitWorker outstanding ≤ 4 := by
  unfold admitWorker
  split <;> omega

def timeOutWorker (outstanding streak : Nat) : Nat × Bool :=
  if 3 ≤ streak + 1 then (0, false) else (outstanding - 1, true)

theorem thirdTimeoutDrains (outstanding : Nat) :
    timeOutWorker outstanding 2 = (0, false) := by
  simp [timeOutWorker]

def admitVoice (cueActive cueLimit categoryActive categoryLimit priority : Nat) :
    Prop :=
  cueActive < cueLimit ∧ (10 ≤ priority ∨ categoryActive < categoryLimit)

theorem priorityRespectsHurtCap {cueActive categoryActive categoryLimit priority : Nat}
    (oneActive : 1 ≤ cueActive) :
    ¬ admitVoice cueActive 1 categoryActive categoryLimit priority := by
  intro admitted
  exact (Nat.not_lt_of_ge oneActive) admitted.1

theorem ordinaryRespectsCategoryCap
    {cueActive cueLimit categoryActive categoryLimit priority : Nat}
    (ordinary : priority < 10)
    (atCap : categoryLimit ≤ categoryActive) :
    ¬ admitVoice cueActive cueLimit categoryActive categoryLimit priority := by
  intro admitted
  rcases admitted.2 with high | underCap
  · exact (Nat.not_le_of_gt ordinary) high
  · exact (Nat.not_lt_of_ge atCap) underCap

def uploadFits (capacity offset count : Nat) : Prop :=
  offset ≤ capacity ∧ count ≤ capacity - offset

theorem uploadEndBound {capacity offset count : Nat}
    (accepted : uploadFits capacity offset count) :
    offset + count ≤ capacity := by
  unfold uploadFits at accepted
  omega

def acceptHandle (host generation incomingHost incomingGeneration : Nat) : Prop :=
  host = incomingHost ∧ generation = incomingGeneration

theorem staleHandleRefused {host generation incomingHost incomingGeneration : Nat}
    (stale : generation ≠ incomingGeneration) :
    ¬ acceptHandle host generation incomingHost incomingGeneration := by
  intro accepted
  exact stale accepted.2

end JenevelleV3

#print axioms JenevelleV3.nextRevisionBounded
#print axioms JenevelleV3.nextRevisionAtCeiling
#print axioms JenevelleV3.staleAckKeepsIntent
#print axioms JenevelleV3.admitWorkerBounded
#print axioms JenevelleV3.thirdTimeoutDrains
#print axioms JenevelleV3.priorityRespectsHurtCap
#print axioms JenevelleV3.ordinaryRespectsCategoryCap
#print axioms JenevelleV3.uploadEndBound
#print axioms JenevelleV3.staleHandleRefused
