module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proofs for ALL 5 safety invariants plus
  their conjunction `inv_sanctuary_ost_all` of `games/selunecraft/spec/sanctuary_and_ost.qnt`
  (`sanctuary_and_ost`):
    1. `inv_daytime_spawn`
    2. `inv_starter_sword`
    3. `inv_shrine_sanctuary`
    4. `inv_ost_valid_track`
    5. `inv_ost_hysteresis`
    6. `inv_sanctuary_ost_all`

  Proved directly on the actual game specification (zero wrapper/projection),
  zero `sorry`, zero SMT trust — standard axioms `[propext, Classical.choice, Quot.sound]` only.
-/

quint_module "../games/selunecraft/spec/sanctuary_and_ost.qnt" (main := sanctuary_and_ost) (invariants := [
  inv_daytime_spawn,
  inv_starter_sword,
  inv_shrine_sanctuary,
  inv_ost_valid_track,
  inv_ost_hysteresis,
  inv_sanctuary_ost_all
])

#gen_steps

-- =========================================================================
-- Reusable helpers for finite sets, modular time, and 10-track membership
-- =========================================================================

private theorem size_union_singleton_le {α : Type} [Ord α]
    [Std.TransCmp (compare : α → α → Ordering)]
    [Std.LawfulEqCmp (compare : α → α → Ordering)]
    (s : Quint.Set α) (x : α) :
    Quint.Set.size (Quint.Set.union s (Quint.Set.ofList [x])) ≤ Quint.Set.size s + 1 := by
  by_cases hx : x ∈ s
  · have hu : Quint.Set.union s (Quint.Set.ofList [x]) = s := by
      apply Std.ExtTreeSet.ext_mem
      intro k
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList]
      simp only [List.mem_singleton]
      exact ⟨fun h => h.elim id (fun heq => heq ▸ hx), Or.inl⟩
    rw [hu]
    omega
  · have hd : ∀ k, k ∈ s → ¬ k ∈ Quint.Set.ofList [x] := by
      intro k hks hkx
      rw [Quint.Set.mem_ofList, List.mem_singleton] at hkx
      exact hx (hkx ▸ hks)
    have h1 := Std.ExtTreeSet.size_union_of_not_mem hd
    have h2 : Quint.Set.size (Quint.Set.ofList [x]) = 1 := by
      rw [Quint.Set.size_ofList (by simp)]
      rfl
    have h3 : Quint.Set.size (Quint.Set.union s (Quint.Set.ofList [x])) =
        Quint.Set.size s + Quint.Set.size (Quint.Set.ofList [x]) := by
      unfold Quint.Set.union
      rw [Std.ExtTreeSet.union_eq]
      simp only [Quint.Set.size_eq, h1]
      omega
    omega

private theorem tmod_bounds {a b : Int} (ha : 0 ≤ a) (hb : 0 < b) :
    0 ≤ Quint.Int.mod a b ∧ Quint.Int.mod a b < b := by
  unfold Quint.Int.mod
  exact ⟨Int.tmod_nonneg b ha, Int.tmod_lt_of_pos a hb⟩

private theorem mem_ost_tracks (tr : String)
    (h : tr = "ost_01_awakening_in_the_dream" ∨
         tr = "ost_02_sunlit_moonmeadow" ∨
         tr = "ost_03_silverpine_highlands" ∨
         tr = "ost_04_starlight_canyon" ∨
         tr = "ost_05_caverns_of_liquid_starlight" ∨
         tr = "ost_06_hands_of_silverfire" ∨
         tr = "ost_07_turning_of_the_eight_moons" ∨
         tr = "ost_08_astral_midnight" ∨
         tr = "ost_09_ripples_at_the_edge_of_sleep" ∨
         tr = "ost_10_silver_dawn") :
    tr ∈ OST_TRACKS := by
  unfold OST_TRACKS
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false]
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp

private theorem computeOstTrack_mem (st : State.Label.s.toCodomain) :
    computeOstTrack st ∈ OST_TRACKS := by
  unfold computeOstTrack
  repeat (first | split | exact mem_ost_tracks _ (by simp))

-- =========================================================================
-- Inductive invariant for `sanctuary_and_ost`
-- =========================================================================

structure SancInv (st : State FieldAbstractType) : Prop where
  initTodLo : 0 ≤ st.s.initial_tod
  initTodHi : st.s.initial_tod < NIGHT_TOD
  todLo : 0 ≤ st.s.tod
  todHi : st.s.tod < DAY_SCALE
  modeValid : st.s.mode ∈ MODES
  survivalSlot0 : st.s.mode = "Survival" →
    (st.s.slot0 = "MoonsteelSword" ∨ st.s.slot0 = "Empty")
  starterSword : (st.s.mode = "Survival" ∧ st.s.at_spawn = true) →
    st.s.slot0 = "MoonsteelSword"
  hostilesCap : Quint.Set.size st.s.hostiles ≤ MAX_HOSTILES
  hostilesOutside : ∀ m ∈ st.s.hostiles, dist2ToShrine m.x m.z ≥ SANCTUARY_R2
  ostCurrValid : st.s.ost_current ∈ OST_TRACKS
  ostPendValid : st.s.ost_pending = "" ∨
    (st.s.ost_pending ∈ OST_TRACKS ∧ st.s.ost_pending ≠ st.s.ost_current)
  ostPendMsLo : st.s.ost_pending_ms ≥ 0
  lastDtMsLo : st.s.last_dt_ms ≥ 0
  ostHyst :
    (¬st.s.last_switch_manual = true ∧ st.s.ost_current ≠ st.s.prev_ost_current) →
      st.s.prev_ost_pending = st.s.ost_current ∧
        (¬st.s.prev_ost_had_switched = true ∨
          st.s.prev_ost_pending_ms + st.s.last_dt_ms ≥ ostCooldownMs st.s.ost_current)

theorem sancInv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : SancInv st := by
  cases h
  constructor
  · dsimp only [DEFAULT_TOD]; omega
  · dsimp only [DEFAULT_TOD, NIGHT_TOD]; omega
  · dsimp only [DEFAULT_TOD]; omega
  · dsimp only [DEFAULT_TOD, DAY_SCALE]; omega
  · dsimp only [MODES]; simp [Quint.Set.mem_ofList]
  · intro _; exact Or.inl rfl
  · intro _; rfl
  · dsimp only [MAX_HOSTILES]; rw [Quint.Set.size_ofList (by simp)]; decide
  · intro m hm; dsimp only at hm; simp [Quint.Set.mem_ofList] at hm
  · exact mem_ost_tracks _ (by simp)
  · exact Or.inl rfl
  · dsimp only; omega
  · dsimp only; omega
  · intro hne; exact False.elim (hne.2 rfl)

theorem sancInv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : SancInv st) (hs : Step th st st') : SancInv st' := by
  cases hs with
  | new_world_commit m _ _ _ hm _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ =>
    constructor
    · dsimp only [DEFAULT_TOD]; omega
    · dsimp only [DEFAULT_TOD, NIGHT_TOD]; omega
    · dsimp only [DEFAULT_TOD]; omega
    · dsimp only [DEFAULT_TOD, DAY_SCALE]; omega
    · exact hm
    · intro hms; dsimp only at hms ⊢; simp [hms]
    · intro hms; dsimp only at hms ⊢; simp [hms.1]
    · dsimp only [MAX_HOSTILES]; rw [Quint.Set.size_ofList (by simp)]; decide
    · intro x hx; dsimp only at hx; simp [Quint.Set.mem_ofList] at hx
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | advance_tod_commit _ _ _ _ _ d _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hd =>
    have htb : 0 ≤ Quint.Int.mod (st.s.tod + d) DAY_SCALE ∧
        Quint.Int.mod (st.s.tod + d) DAY_SCALE < DAY_SCALE :=
      tmod_bounds (by have := h.todLo; omega) (by unfold DAY_SCALE; omega)
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact htb.1
    · exact htb.2
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | drop_slot0_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · intro _; exact Or.inr rfl
    · intro hsp; dsimp only at hsp; cases hsp.2
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | respawn_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hms =>
    have hsl : (if st.s.slot0 = "Empty" then "MoonsteelSword" else st.s.slot0) =
        "MoonsteelSword" := by
      rcases h.survivalSlot0 hms with h1 | h2
      · rw [h1]; decide
      · rw [h2]; simp
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · intro _; dsimp only; exact Or.inl hsl
    · intro _; dsimp only; exact hsl
    · dsimp only
      have hf := Quint.Set.size_filter_le st.s.hostiles (fun m => decide (dist2ToShrine m.x m.z > BANISH_R2))
      have hcap := h.hostilesCap
      omega
    · intro m hm; dsimp only at hm
      rw [Quint.Set.mem_filter] at hm
      exact h.hostilesOutside m hm.1
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | move_player_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · intro hsp; dsimp only at hsp; cases hsp.2
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | toggle_screen_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · intro hsp; dsimp only at hsp; cases hsp.2
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | spawn_hostile_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ sx _ sz _ _ _ _ _ hlt hdist =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · dsimp only
      have hu := size_union_singleton_le st.s.hostiles { x := sx, z := sz }
      omega
    · intro m hm; dsimp only at hm
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hm
      rcases hm with hm1 | rfl
      · exact h.hostilesOutside m hm1
      · exact hdist
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | sunrise_burn_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · dsimp only [MAX_HOSTILES]; rw [Quint.Set.size_ofList (by simp)]; decide
    · intro m hm; dsimp only at hm; simp [Quint.Set.mem_ofList] at hm
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | ost_tick_commit_8 _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ dt _ _ _ hdt _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact Or.inl rfl
    · dsimp only; omega
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | ost_tick_commit_9 _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ dt _ _ _ hdt hne_curr _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact Or.inr ⟨computeOstTrack_mem st.s, hne_curr⟩
    · dsimp only; omega
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | ost_tick_commit_10 _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ dt _ _ _ hdt _ heq_pend hready =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact computeOstTrack_mem st.s
    · exact Or.inl rfl
    · dsimp only; omega
    · dsimp only; omega
    · intro _
      dsimp only
      refine ⟨heq_pend.symm, ?_⟩
      simp only [Bool.or_eq_true, decide_eq_true_eq, Bool.not_eq_true'] at hready
      rcases hready with hge | hns
      · exact Or.inr hge
      · exact Or.inl (by simp [hns])
  | ost_tick_commit_11 _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ dt _ _ _ hdt _ _ _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · dsimp only; have := h.ostPendMsLo; omega
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)
  | ost_select_album_commit _ _ _ tr _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ htr _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact htr
    · exact Or.inl rfl
    · dsimp only; omega
    · dsimp only; omega
    · intro hne; exact False.elim (hne.1 rfl)
  | ost_set_adaptive_commit _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ =>
    constructor
    · exact h.initTodLo
    · exact h.initTodHi
    · exact h.todLo
    · exact h.todHi
    · exact h.modeValid
    · exact h.survivalSlot0
    · exact h.starterSword
    · exact h.hostilesCap
    · exact h.hostilesOutside
    · exact h.ostCurrValid
    · exact h.ostPendValid
    · exact h.ostPendMsLo
    · dsimp only; omega
    · intro hne; exact False.elim (hne.2 rfl)

private theorem sancInv_reachable
    (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : SancInv st :=
  reachable_induction
    (P := fun _ s => SancInv s)
    (fun _ _ _ hi => sancInv_init hi)
    (fun _ _ _ _ hP hst => sancInv_step hP hst) th st hr

theorem inv_daytime_spawn_holds : holds% inv_daytime_spawn := by
  intro th st hr
  have h := sancInv_reachable th st hr
  exact ⟨⟨⟨h.initTodLo, h.initTodHi⟩, h.todLo⟩, h.todHi⟩

theorem inv_starter_sword_holds : holds% inv_starter_sword := by
  intro th st hr
  have h := sancInv_reachable th st hr
  exact ⟨h.modeValid, h.starterSword⟩

theorem inv_shrine_sanctuary_holds : holds% inv_shrine_sanctuary := by
  intro th st hr
  have h := sancInv_reachable th st hr
  exact ⟨h.hostilesCap, h.hostilesOutside⟩

theorem inv_ost_valid_track_holds : holds% inv_ost_valid_track := by
  intro th st hr
  have h := sancInv_reachable th st hr
  exact ⟨⟨⟨h.ostCurrValid, h.ostPendValid⟩, h.ostPendMsLo⟩, h.lastDtMsLo⟩

theorem inv_ost_hysteresis_holds : holds% inv_ost_hysteresis := by
  intro th st hr
  exact (sancInv_reachable th st hr).ostHyst

theorem inv_sanctuary_ost_all_holds : holds% inv_sanctuary_ost_all := by
  intro th st hr
  exact ⟨⟨⟨⟨
    inv_daytime_spawn_holds th st hr,
    inv_starter_sword_holds th st hr⟩,
    inv_shrine_sanctuary_holds th st hr⟩,
    inv_ost_valid_track_holds th st hr⟩,
    inv_ost_hysteresis_holds th st hr⟩
