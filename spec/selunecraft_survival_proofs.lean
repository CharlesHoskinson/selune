module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proofs for ALL 6 safety invariants plus
  their conjunction `inv_all` of `games/selunecraft/spec/survival_crafting.qnt`
  (`survival_crafting`):
    1. `inv_items_conserved`
    2. `inv_vitals_bounded`
    3. `inv_durability_monotone`
    4. `inv_chest_conserved`
    5. `inv_furnace_bounded`
    6. `inv_capacity`
    7. `inv_all`

  Proved directly on the actual game specification (zero wrapper/projection),
  zero `sorry`, zero SMT trust — standard axioms `[propext, Classical.choice, Quot.sound]` only.
-/

quint_module "../games/selunecraft/spec/survival_crafting.qnt" (main := survival_crafting) (invariants := [
  inv_items_conserved,
  inv_vitals_bounded,
  inv_durability_monotone,
  inv_chest_conserved,
  inv_furnace_bounded,
  inv_capacity,
  inv_all
])

#gen_steps

-- =========================================================================
-- Reusable helpers for Quint.Set.fold over finite maps
-- =========================================================================

private theorem toList_nodup {α : Type} [Ord α]
    [Std.TransCmp (compare : α → α → Ordering)]
    [Std.LawfulEqCmp (compare : α → α → Ordering)]
    (s : Quint.Set α) : (Quint.Set.toList s).Nodup := by
  have hp := Std.ExtTreeSet.distinct_toList (t := s)
  exact hp.imp fun h => by
    intro heq
    subst heq
    exact h (Std.LawfulEqCmp.compare_eq_iff_eq.mpr rfl)

private theorem foldl_add_shift {α : Type} (l : List α) (a b : Int) (f : α → Int) :
    l.foldl (fun acc x => acc + f x) (a + b) = a + l.foldl (fun acc x => acc + f x) b := by
  induction l generalizing b with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.foldl_cons]
    have h1 : a + b + f x = a + (b + f x) := by omega
    rw [h1, ih (b + f x)]

private theorem foldl_add_congr {α : Type} (l : List α) (init : Int) (f g : α → Int)
    (h : ∀ x ∈ l, f x = g x) :
    l.foldl (fun acc x => acc + f x) init = l.foldl (fun acc x => acc + g x) init := by
  induction l generalizing init with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.foldl_cons]
    rw [h x (List.mem_cons_self ..)]
    exact ih (init + g x) (fun y hy => h y (List.mem_cons_of_mem x hy))

private theorem foldl_add_zero {α : Type} (l : List α) (f : α → Int)
    (h : ∀ x ∈ l, f x = 0) :
    l.foldl (fun acc x => acc + f x) 0 = 0 := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.foldl_cons]
    rw [h x (List.mem_cons_self ..), Int.add_zero]
    exact ih (fun y hy => h y (List.mem_cons_of_mem x hy))

private theorem foldl_add_point_update {α : Type} [DecidableEq α]
    (l : List α) (hnd : l.Nodup) {k : α} (hk : k ∈ l) (d : Int) (g : α → Int) :
    l.foldl (fun acc x => acc + (if k = x then g x + d else g x)) 0 =
      l.foldl (fun acc x => acc + g x) 0 + d := by
  induction l with
  | nil => cases hk
  | cons x xs ih =>
    rw [List.nodup_cons] at hnd
    rcases hnd with ⟨hxnot, hndxs⟩
    simp only [List.foldl_cons]
    rcases List.mem_cons.mp hk with hkx | hkxs
    · subst hkx
      simp only [↓reduceIte]
      have hcongr : xs.foldl (fun acc y => acc + (if k = y then g y + d else g y)) (0 + (g k + d)) =
          xs.foldl (fun acc y => acc + g y) (0 + (g k + d)) := by
        apply foldl_add_congr
        intro y hy
        have hne : k ≠ y := fun heq => hxnot (heq ▸ hy)
        simp [hne]
      rw [hcongr]
      have h1 : 0 + (g k + d) = d + (0 + g k) := by omega
      rw [h1, foldl_add_shift]
      omega
    · have hne : k ≠ x := fun heq => hxnot (heq ▸ hkxs)
      simp only [hne, ↓reduceIte]
      have hL : 0 + g x = (0 + g x) + 0 := by omega
      rw [hL, foldl_add_shift, foldl_add_shift, ih hndxs hkxs]
      omega

private theorem set_fold_add_map {S : Quint.Set String} (m : Quint.Map String Int)
    {k : String} (hk : k ∈ S) (d : Int) :
    Quint.Set.fold S 0 (fun acc j => acc + Quint.Map.get (add m k d) j) =
      Quint.Set.fold S 0 (fun acc j => acc + Quint.Map.get m j) + d := by
  unfold Quint.Set.fold add
  have hmem : k ∈ Quint.Set.toList S := (Quint.Set.mem_toList k S).mpr hk
  have hcongr :
      (Quint.Set.toList S).foldl
        (fun acc j => acc + Quint.Map.get (Quint.Map.put m k (Quint.Map.get m k + d)) j) 0 =
      (Quint.Set.toList S).foldl
        (fun acc j => acc + (if k = j then Quint.Map.get m j + d else Quint.Map.get m j)) 0 := by
    apply foldl_add_congr
    intro j _
    by_cases hkj : k = j
    · subst hkj; simp
    · simp [hkj]
  rw [hcongr]
  exact foldl_add_point_update (Quint.Set.toList S) (toList_nodup S) hmem d (fun j => Quint.Map.get m j)

private theorem set_fold_zero_map (S : Quint.Set String) :
    Quint.Set.fold S 0 (fun acc j => acc + Quint.Map.get (Quint.Map.mapBy S fun _ => (0 : Int)) j) = 0 := by
  unfold Quint.Set.fold
  apply foldl_add_zero
  intro x hx
  have hxS : x ∈ S := (Quint.Set.mem_toList x S).mp hx
  simp [Quint.Map.get_mapBy, hxS]

private theorem toList_singleton {α : Type} [Ord α]
    [Std.TransCmp (compare : α → α → Ordering)]
    [Std.LawfulEqCmp (compare : α → α → Ordering)]
    (s : Quint.Set α) (k : α) (h : ∀ x, x ∈ s ↔ x = k) :
    Quint.Set.toList s = [k] := by
  have hnd := toList_nodup s
  have hmem : ∀ x, x ∈ Quint.Set.toList s ↔ x = k := fun x => (Quint.Set.mem_toList x s).trans (h x)
  cases hl : Quint.Set.toList s with
  | nil =>
    have := (hmem k).mpr rfl
    rw [hl] at this
    cases this
  | cons a t =>
    have ha : a = k := (hmem a).mp (hl ▸ List.mem_cons_self ..)
    subst ha
    cases t with
    | nil => rfl
    | cons b t' =>
      rw [hl, List.nodup_cons] at hnd
      have hb : b = a := (hmem b).mp (hl ▸ List.mem_cons_of_mem a (List.mem_cons_self ..))
      subst hb
      exact False.elim (hnd.1 (List.mem_cons_self ..))

private theorem singleton_map_fold {γ : Type} (k : String) (v : Int) (init : γ) (f : γ → String → γ) :
    Quint.Set.fold (Quint.Map.keys (Quint.Map.ofList [(k, v)])) init f = f init k := by
  unfold Quint.Set.fold
  have htl : Quint.Set.toList (Quint.Map.keys (Quint.Map.ofList [(k, v)])) = [k] := by
    apply toList_singleton
    intro x
    simp [Quint.Map.ofList, Quint.Map.mem_keys, Quint.Map.mem_put, Quint.Map.empty]
  rw [htl]
  rfl

private theorem singleton_map_mem (k : String) (v : Int) :
    k ∈ Quint.Map.keys (Quint.Map.ofList [(k, v)]) := by
  simp [Quint.Map.ofList, Quint.Map.mem_keys, Quint.Map.mem_put]

private theorem singleton_map_get (k : String) (v : Int) :
    Quint.Map.get (Quint.Map.ofList [(k, v)]) k = v := by
  simp [Quint.Map.ofList]

private theorem mem_kinds_of_literal (k : String)
    (hk : k = "log" ∨ k = "plank" ∨ k = "stick" ∨ k = "coal" ∨
          k = "raw_iron" ∨ k = "ingot" ∨ k = "pick" ∨ k = "berry") :
    k ∈ KINDS := by
  unfold KINDS
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false]
  rcases hk with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp

private theorem clampVital_bounds (v : Int) : 0 ≤ clampVital v ∧ clampVital v ≤ MAX_VITAL := by
  unfold clampVital MAX_VITAL
  grind

-- =========================================================================
-- Inductive invariant for `survival_crafting`
-- =========================================================================

structure SurvInv (st : State FieldAbstractType) : Prop where
  itemsConserved :
    ∀ k ∈ KINDS, total st.s k = Quint.Map.get st.s.minted k - Quint.Map.get st.s.burned k
  healthLo : 0 ≤ st.s.health
  healthHi : st.s.health ≤ MAX_VITAL
  hungerLo : 0 ≤ st.s.hunger
  hungerHi : st.s.hunger ≤ MAX_VITAL
  durMono : st.s.tool_serial = st.s.prev_serial → st.s.tool_dur ≤ st.s.prev_dur
  chestConserved :
    ∀ k ∈ KINDS, Quint.Map.get st.s.chest k =
      Quint.Map.get st.s.chest_in k - Quint.Map.get st.s.chest_out k
  fInNonneg : st.s.f_in ≥ 0
  fFuelNonneg : st.s.f_fuel ≥ 0
  fOutNonneg : st.s.f_out ≥ 0
  fOutHi : st.s.f_out ≤ STACK
  burnLo : st.s.burn_left ≥ 0
  burnHi : st.s.burn_left ≤ COAL_BURN
  progLo : st.s.progress ≥ 0
  progHi : st.s.progress < SMELT_TICKS
  slotNonneg :
    ∀ k ∈ KINDS, Quint.Map.get st.s.inv k ≥ 0 ∧ Quint.Map.get st.s.chest k ≥ 0 ∧
      Quint.Map.get st.s.world k ≥ 0
  invCap : invTotal st.s ≤ INV_CAP
  chestCap : chestTotal st.s ≤ CHEST_CAP
  durLo : st.s.tool_dur ≥ 0
  durHi : st.s.tool_dur ≤ PICK_DUR

private theorem add_get (m : Quint.Map String Int) (k j : String) (d : Int) :
    Quint.Map.get (add m k d) j = if k = j then Quint.Map.get m j + d else Quint.Map.get m j := by
  unfold add
  by_cases hkj : k = j
  · subst hkj; simp
  · simp [hkj]

theorem survInv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : SurvInv st := by
  cases h
  have hzero : ∀ k ∈ KINDS, Quint.Map.get ZERO k = 0 := fun k hk => by
    unfold ZERO; simp [Quint.Map.get_mapBy, hk]
  constructor
  · intro k hk
    dsimp only [total, furnaceHeld]
    rw [hzero k hk]
    grind
  · dsimp only [MAX_VITAL]; omega
  · dsimp only [MAX_VITAL]; omega
  · dsimp only [MAX_VITAL]; omega
  · dsimp only [MAX_VITAL]; omega
  · intro _; dsimp only; omega
  · intro k hk; dsimp only; rw [hzero k hk]; omega
  · dsimp only; omega
  · dsimp only; omega
  · dsimp only; omega
  · dsimp only [STACK]; omega
  · dsimp only; omega
  · dsimp only [COAL_BURN]; omega
  · dsimp only; omega
  · dsimp only [SMELT_TICKS]; omega
  · intro k hk; dsimp only; rw [hzero k hk]; omega
  · dsimp only [invTotal, ZERO]; rw [set_fold_zero_map KINDS]; unfold INV_CAP STACK; omega
  · dsimp only [chestTotal, ZERO]; rw [set_fold_zero_map KINDS]; unfold CHEST_CAP STACK; omega
  · dsimp only; omega
  · dsimp only [PICK_DUR]; omega

theorem survInv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : SurvInv st) (hs : Step th st st') : SurvInv st' := by
  have hk_log : "log" ∈ KINDS := mem_kinds_of_literal "log" (by simp)
  have hk_plank : "plank" ∈ KINDS := mem_kinds_of_literal "plank" (by simp)
  have hk_stick : "stick" ∈ KINDS := mem_kinds_of_literal "stick" (by simp)
  have hk_coal : "coal" ∈ KINDS := mem_kinds_of_literal "coal" (by simp)
  have hk_raw : "raw_iron" ∈ KINDS := mem_kinds_of_literal "raw_iron" (by simp)
  have hk_ingot : "ingot" ∈ KINDS := mem_kinds_of_literal "ingot" (by simp)
  have hk_pick : "pick" ∈ KINDS := mem_kinds_of_literal "pick" (by simp)
  have hk_berry : "berry" ∈ KINDS := mem_kinds_of_literal "berry" (by simp)
  cases hs with
  | mine_hand_commit k hk _ _ _ =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]; split <;> omega
    · exact h.invCap
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | mine_tool_commit k hk _ _ hk2 hpick hdur =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      by_cases hbr : st.s.tool_dur - 1 = 0
      · simp only [hbr, ↓reduceIte, add_get]; split <;> split <;> omega
      · simp only [hbr, ↓reduceIte, add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only
      by_cases hbr : st.s.tool_dur - 1 = 0
      · simp only [hbr, ↓reduceIte, add_get]
        refine ⟨?_, hsn.2.1, ?_⟩
        · by_cases hjp : "pick" = j
          · subst hjp; simp only [↓reduceIte]; omega
          · simp only [hjp, ↓reduceIte]; exact hsn.1
        · split <;> omega
      · simp only [hbr, ↓reduceIte, add_get]; split <;> omega
    · dsimp only [invTotal]
      by_cases hbr : st.s.tool_dur - 1 = 0
      · simp only [hbr, ↓reduceIte]
        rw [set_fold_add_map st.s.inv hk_pick (-1)]
        have := h.invCap; unfold invTotal at this; omega
      · simp only [hbr, ↓reduceIte]; exact h.invCap
    · exact h.chestCap
    · dsimp only; omega
    · dsimp only; have := h.durHi; omega
  | pickup_commit k hk _ _ hw hcap =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]
      by_cases hkj : k = j
      · subst hkj; simp only [↓reduceIte]; omega
      · simp only [hkj, ↓reduceIte]; exact hsn
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk 1]
      unfold invTotal at hcap; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | drop_commit k hk _ _ hinv =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]
      by_cases hkj : k = j
      · subst hkj; simp only [↓reduceIte]; omega
      · simp only [hkj, ↓reduceIte]; exact hsn
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk (-1)]
      have := h.invCap; unfold invTotal at this; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | to_chest_commit k hk n _ hn hinv hccap =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · intro j hj; have hcc := h.chestConserved j hj
      dsimp only; simp only [add_get]; split <;> omega
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]
      by_cases hkj : k = j
      · subst hkj; simp only [↓reduceIte]; omega
      · simp only [hkj, ↓reduceIte]; exact hsn
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk (-n)]
      have := h.invCap; unfold invTotal at this; omega
    · dsimp only [chestTotal]
      rw [set_fold_add_map st.s.chest hk n]
      unfold chestTotal at hccap; omega
    · exact h.durLo
    · exact h.durHi
  | from_chest_commit k hk n _ hn hch hicap =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · intro j hj; have hcc := h.chestConserved j hj
      dsimp only; simp only [add_get]; split <;> omega
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]
      by_cases hkj : k = j
      · subst hkj; simp only [↓reduceIte]; omega
      · simp only [hkj, ↓reduceIte]; exact hsn
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk n]
      unfold invTotal at hicap; omega
    · dsimp only [chestTotal]
      rw [set_fold_add_map st.s.chest hk (-n)]
      have := h.chestCap; unfold chestTotal at this; omega
    · exact h.durLo
    · exact h.durHi
  | craft_planks_craft_commit _ _ _ _ hreq hcap =>
    have hlog_ge : Quint.Map.get st.s.inv "log" ≥ 1 := by
      have := hreq "log" (singleton_map_mem "log" 1)
      rw [singleton_map_get] at this
      exact this
    rw [singleton_map_fold, singleton_map_get] at hcap
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      rw [singleton_map_fold, singleton_map_fold, singleton_map_get]
      simp only [add_get]
      grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only
      rw [singleton_map_fold, singleton_map_get]
      simp only [add_get]
      grind
    · dsimp only [invTotal]
      rw [singleton_map_fold, singleton_map_get]
      rw [set_fold_add_map (add st.s.inv "log" (-1)) hk_plank 4]
      rw [set_fold_add_map st.s.inv hk_log (-1)]
      unfold invTotal at hcap; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | craft_sticks_craft_commit _ _ _ _ hreq hcap =>
    have hpl_ge : Quint.Map.get st.s.inv "plank" ≥ 2 := by
      have := hreq "plank" (singleton_map_mem "plank" 2)
      rw [singleton_map_get] at this
      exact this
    rw [singleton_map_fold, singleton_map_get] at hcap
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      rw [singleton_map_fold, singleton_map_fold, singleton_map_get]
      simp only [add_get]
      grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only
      rw [singleton_map_fold, singleton_map_get]
      simp only [add_get]
      grind
    · dsimp only [invTotal]
      rw [singleton_map_fold, singleton_map_get]
      rw [set_fold_add_map (add st.s.inv "plank" (-2)) hk_stick 4]
      rw [set_fold_add_map st.s.inv hk_plank (-2)]
      unfold invTotal at hcap; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | craft_pick_commit _ _ _ _ _ hpl hst =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]
      grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro hser; dsimp only at hser; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]; grind
    · dsimp only [invTotal]
      rw [set_fold_add_map _ hk_pick 1, set_fold_add_map _ hk_stick (-2),
          set_fold_add_map st.s.inv hk_plank (-3)]
      have := h.invCap; unfold invTotal at this; omega
    · exact h.chestCap
    · dsimp only [PICK_DUR]; omega
    · dsimp only [PICK_DUR]; omega
  | load_input_commit _ _ _ _ hraw =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · dsimp only; have := h.fInNonneg; omega
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]; grind
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk_raw (-1)]
      have := h.invCap; unfold invTotal at this; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | load_fuel_commit _ _ _ _ hcoal =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · dsimp only; have := h.fFuelNonneg; omega
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]; grind
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk_coal (-1)]
      have := h.invCap; unfold invTotal at this; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | furnace_ignite_commit _ _ _ _ _ hff _ _ =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · dsimp only; omega
    · exact h.fOutNonneg
    · exact h.fOutHi
    · dsimp only [COAL_BURN]; omega
    · dsimp only [COAL_BURN]; omega
    · exact h.progLo
    · exact h.progHi
    · exact h.slotNonneg
    · exact h.invCap
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | furnace_tick_commit _ _ _ _ hburn =>
    have hfin := h.fInNonneg
    have hfout0 := h.fOutNonneg
    have hfoutH := h.fOutHi
    have hburnH := h.burnHi
    have hprog0 := h.progLo
    have hprogH := h.progHi
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      grind [add_get]
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · dsimp only; grind
    · exact h.fFuelNonneg
    · dsimp only; grind
    · dsimp only; grind
    · dsimp only; omega
    · dsimp only; omega
    · dsimp only; grind
    · dsimp only; unfold SMELT_TICKS at hprogH ⊢; grind
    · exact h.slotNonneg
    · exact h.invCap
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | take_output_commit _ _ _ _ hfout hcap =>
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; grind
    · exact h.healthLo
    · exact h.healthHi
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · dsimp only; omega
    · dsimp only; have := h.fOutHi; omega
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]; grind
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk_ingot 1]
      unfold invTotal at hcap; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | take_damage_commit _ _ n _ _ _ =>
    have hcl := clampVital_bounds (st.s.health - n)
    constructor
    · exact h.itemsConserved
    · exact hcl.1
    · exact hcl.2
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · exact h.slotNonneg
    · exact h.invCap
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | hunger_tick_commit _ _ _ _ _ =>
    have hcl := clampVital_bounds (st.s.health - 1)
    by_cases hhg : st.s.hunger > 0
    · constructor
      · simpa [total, furnaceHeld, hhg] using h.itemsConserved
      · simpa [hhg] using h.healthLo
      · simpa [hhg] using h.healthHi
      · simp only [hhg, ↓reduceIte]; omega
      · simp only [hhg, ↓reduceIte]; have := h.hungerHi; omega
      · intro _; simp only [hhg, ↓reduceIte]; omega
      · simpa [hhg] using h.chestConserved
      · simpa [hhg] using h.fInNonneg
      · simpa [hhg] using h.fFuelNonneg
      · simpa [hhg] using h.fOutNonneg
      · simpa [hhg] using h.fOutHi
      · simpa [hhg] using h.burnLo
      · simpa [hhg] using h.burnHi
      · simpa [hhg] using h.progLo
      · simpa [hhg] using h.progHi
      · simpa [hhg] using h.slotNonneg
      · simpa [invTotal, hhg] using h.invCap
      · simpa [chestTotal, hhg] using h.chestCap
      · simpa [hhg] using h.durLo
      · simpa [hhg] using h.durHi
    · constructor
      · simpa [total, furnaceHeld, hhg] using h.itemsConserved
      · simpa [hhg] using hcl.1
      · simpa [hhg] using hcl.2
      · simpa [hhg] using h.hungerLo
      · simpa [hhg] using h.hungerHi
      · intro _; simp only [hhg, ↓reduceIte]; omega
      · simpa [hhg] using h.chestConserved
      · simpa [hhg] using h.fInNonneg
      · simpa [hhg] using h.fFuelNonneg
      · simpa [hhg] using h.fOutNonneg
      · simpa [hhg] using h.fOutHi
      · simpa [hhg] using h.burnLo
      · simpa [hhg] using h.burnHi
      · simpa [hhg] using h.progLo
      · simpa [hhg] using h.progHi
      · simpa [hhg] using h.slotNonneg
      · simpa [invTotal, hhg] using h.invCap
      · simpa [chestTotal, hhg] using h.chestCap
      · simpa [hhg] using h.durLo
      · simpa [hhg] using h.durHi
  | regen_tick_commit _ _ _ _ _ _ _ =>
    have hcl := clampVital_bounds (st.s.health + 1)
    constructor
    · exact h.itemsConserved
    · exact hcl.1
    · exact hcl.2
    · exact h.hungerLo
    · exact h.hungerHi
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · exact h.slotNonneg
    · exact h.invCap
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | eat_commit _ _ _ _ _ hber =>
    have hcl := clampVital_bounds (st.s.hunger + 2)
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      simp only [add_get]; split <;> omega
    · exact h.healthLo
    · exact h.healthHi
    · exact hcl.1
    · exact hcl.2
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only; simp only [add_get]; grind
    · dsimp only [invTotal]
      rw [set_fold_add_map st.s.inv hk_berry (-1)]
      have := h.invCap; unfold invTotal at this; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi
  | respawn_commit _ _ _ _ _ =>
    have hzero : ∀ j ∈ KINDS, Quint.Map.get ZERO j = 0 := fun j hj => by
      unfold ZERO; simp [Quint.Map.get_mapBy, hj]
    constructor
    · intro j hj; have hcons := h.itemsConserved j hj
      dsimp only [total, furnaceHeld] at hcons ⊢
      rw [hzero j hj, Quint.Map.get_mapBy _ hj]; omega
    · dsimp only [MAX_VITAL]; omega
    · dsimp only [MAX_VITAL]; omega
    · dsimp only [MAX_VITAL]; omega
    · dsimp only [MAX_VITAL]; omega
    · intro _; dsimp only; omega
    · exact h.chestConserved
    · exact h.fInNonneg
    · exact h.fFuelNonneg
    · exact h.fOutNonneg
    · exact h.fOutHi
    · exact h.burnLo
    · exact h.burnHi
    · exact h.progLo
    · exact h.progHi
    · intro j hj; have hsn := h.slotNonneg j hj
      dsimp only
      rw [hzero j hj, Quint.Map.get_mapBy _ hj]; omega
    · dsimp only [invTotal]; unfold ZERO
      rw [set_fold_zero_map KINDS]; unfold INV_CAP STACK; omega
    · exact h.chestCap
    · exact h.durLo
    · exact h.durHi

private theorem survInv_reachable
    (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : SurvInv st :=
  reachable_induction
    (P := fun _ s => SurvInv s)
    (fun _ _ _ hi => survInv_init hi)
    (fun _ _ _ _ hP hst => survInv_step hP hst) th st hr

theorem inv_items_conserved_holds : holds% inv_items_conserved := by
  intro th st hr
  exact (survInv_reachable th st hr).itemsConserved

theorem inv_vitals_bounded_holds : holds% inv_vitals_bounded := by
  intro th st hr
  have h := survInv_reachable th st hr
  exact ⟨⟨⟨h.healthLo, h.healthHi⟩, h.hungerLo⟩, h.hungerHi⟩

theorem inv_durability_monotone_holds : holds% inv_durability_monotone := by
  intro th st hr
  exact (survInv_reachable th st hr).durMono

theorem inv_chest_conserved_holds : holds% inv_chest_conserved := by
  intro th st hr
  exact (survInv_reachable th st hr).chestConserved

theorem inv_furnace_bounded_holds : holds% inv_furnace_bounded := by
  intro th st hr
  have h := survInv_reachable th st hr
  exact ⟨⟨⟨⟨⟨⟨⟨h.fInNonneg, h.fFuelNonneg⟩, h.fOutNonneg⟩, h.fOutHi⟩, h.burnLo⟩, h.burnHi⟩,
    h.progLo⟩, h.progHi⟩

theorem inv_capacity_holds : holds% inv_capacity := by
  intro th st hr
  have h := survInv_reachable th st hr
  refine ⟨⟨⟨⟨?_, h.invCap⟩, h.chestCap⟩, h.durLo⟩, h.durHi⟩
  intro k hk
  have hsn := h.slotNonneg k hk
  exact ⟨⟨hsn.1, hsn.2.1⟩, hsn.2.2⟩

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨⟨⟨⟨⟨
    inv_items_conserved_holds th st hr,
    inv_vitals_bounded_holds th st hr⟩,
    inv_durability_monotone_holds th st hr⟩,
    inv_chest_conserved_holds th st hr⟩,
    inv_furnace_bounded_holds th st hr⟩,
    inv_capacity_holds th st hr⟩
