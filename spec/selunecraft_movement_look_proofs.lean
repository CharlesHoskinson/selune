module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proofs for ALL 5 safety invariants plus
  their conjunction `inv_movement_and_look_all` of
  `games/selunecraft/spec/movement_and_look.qnt` (`movement_and_look`):
    1. `inv_zero_look_lag_while_moving`
    2. `inv_look_survives_sky_toggle`
    3. `inv_btn_time_no_focus_trap`
    4. `inv_pitch_clamped`
    5. `inv_audible_after_gesture`
    6. `inv_movement_and_look_all`

  Proved directly on the actual game specification (zero wrapper/projection),
  zero `sorry`, zero SMT trust — standard axioms `[propext, Classical.choice, Quot.sound]` only.
-/

set_option maxRecDepth 4096

quint_module "../games/selunecraft/spec/movement_and_look.qnt" (main := movement_and_look) (invariants := [
  inv_zero_look_lag_while_moving,
  inv_look_survives_sky_toggle,
  inv_btn_time_no_focus_trap,
  inv_pitch_clamped,
  inv_audible_after_gesture,
  inv_movement_and_look_all
])

#gen_steps

-- =========================================================================
-- Reusable helpers for pitch clamping and finite control / audio domains
-- =========================================================================

private theorem clampPitch_bounds (p : Int) :
    MIN_PITCH ≤ clampPitch p ∧ clampPitch p ≤ MAX_PITCH := by
  unfold clampPitch MIN_PITCH MAX_PITCH
  split
  · omega
  · split
    · omega
    · simp_all

private theorem mem_controls (c : String)
    (h : c = "canvas" ∨ c = "btn_time" ∨ c = "btn_mute" ∨ c = "modal") :
    c ∈ CONTROLS := by
  unfold CONTROLS
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false]
  rcases h with rfl | rfl | rfl | rfl <;> simp

private theorem mem_audio_states (a : String)
    (h : a = "uninitialized" ∨ a = "suspended" ∨ a = "running") :
    a ∈ AUDIO_STATES := by
  unfold AUDIO_STATES
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false]
  rcases h with rfl | rfl | rfl <;> simp

-- =========================================================================
-- Inductive invariant for `movement_and_look`
-- =========================================================================

structure MoveLookInv (st : State FieldAbstractType) : Prop where
  yawEq : st.s.yaw = st.s.targetYaw
  pitchEq : st.s.pitch = st.s.targetPitch
  rawApplied : st.s.rawDeltaApplied = true
  pitchLo : MIN_PITCH ≤ st.s.pitch
  pitchHi : st.s.pitch ≤ MAX_PITCH
  lookNotBlocked : st.s.lookBlockedAfterSkyToggle = false
  keyTPreserves :
    (st.s.playing = true ∧ ¬st.s.modalOpen = true ∧ st.s.lastAction = "toggle_sky_key_t") →
      (st.s.prevPointerLocked = true → st.s.pointerLocked = true) ∧
      st.s.focusedControl = "canvas" ∧
      (st.s.prevKeyW = true → st.s.keyW = true) ∧
      ¬st.s.dropNextLockedMove = true
  btnTimePreserves :
    (st.s.playing = true ∧ ¬st.s.modalOpen = true ∧ st.s.lastAction = "toggle_sky_btn") →
      (st.s.prevKeyW = true → st.s.keyW = true) ∧
      (st.s.pointerLocked = true ∨ st.s.dragging = true ∨ st.s.hoverLookActive = true)
  controlValid : st.s.focusedControl ∈ CONTROLS
  canvasFocus :
    (st.s.playing = true ∧ ¬st.s.modalOpen = true) →
      st.s.focusedControl = "canvas" ∧
      st.s.focusedControl ≠ "btn_time" ∧
      st.s.focusedControl ≠ "btn_mute" ∧
      ¬st.s.spaceTrappedByButton = true
  audioValid : st.s.audioCtxState ∈ AUDIO_STATES
  audioAudible :
    (st.s.playing = true ∧ st.s.userGestureSeen = true ∧ ¬st.s.muted = true) →
      st.s.audioCtxState = "running" ∧ st.s.ostPlaying = true ∧ st.s.audible = true

theorem moveLookInv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : MoveLookInv st := by
  cases h
  refine ⟨rfl, rfl, rfl, ?_, ?_, rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · dsimp only [MIN_PITCH, DEFAULT_PITCH]; omega
  · dsimp only [MAX_PITCH, DEFAULT_PITCH]; omega
  · intro hact; cases hact.1
  · intro hact; cases hact.1
  · exact mem_controls _ (Or.inl rfl)
  · intro hact; cases hact.1
  · exact mem_audio_states _ (Or.inl rfl)
  · intro hact; cases hact.1

theorem moveLookInv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : MoveLookInv st) (hs : Step th st st') : MoveLookInv st' := by
  cases hs with
  | enter_world_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro _; dsimp only; exact ⟨rfl, by decide, by decide, by decide⟩
    · intro ⟨_, _, hnm⟩; dsimp only at hnm ⊢; cases hm : st.s.muted <;> simp_all
  | pause_game_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, ?_, h.audioValid, ?_⟩
    · intro hact; cases hact.1
    · intro hact; cases hact.1
    · intro hact; cases hact.1
    · intro hact; cases hact.1
  | open_modal_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inr (Or.inr (Or.inr rfl))), ?_, h.audioValid, h.audioAudible⟩
    · intro hact; exact False.elim (hact.2.1 rfl)
    · intro hact; exact False.elim (hact.2.1 rfl)
    · intro hact; exact False.elim (hact.2 rfl)
  | close_modal_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro _; dsimp only; exact ⟨rfl, by decide, by decide, by decide⟩
  | user_gesture_unlock_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro ⟨hp, _, hnm⟩; dsimp only at hp hnm ⊢; cases hm : st.s.muted <;> simp_all
  | acquire_pointer_lock_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro hpm
      have hcf := h.canvasFocus hpm
      dsimp only
      exact ⟨rfl, by decide, by decide, hcf.2.2.2⟩
  | release_pointer_lock_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | expire_lock_grace_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | drag_start_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro hpm
      have hcf := h.canvasFocus hpm
      dsimp only
      exact ⟨rfl, by decide, by decide, hcf.2.2.2⟩
    · intro ⟨_, _, hnm⟩; dsimp only at hnm ⊢; cases hm : st.s.muted <;> simp_all
  | drag_end_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | key_down_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro _; dsimp only; exact ⟨rfl, by decide, by decide, by decide⟩
    · intro ⟨_, _, hnm⟩; dsimp only at hnm ⊢; cases hm : st.s.muted <;> simp_all
  | key_up_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | toggle_fly_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | set_water_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | step_physics_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | mouse_look_delta_commit _ _ _ _ dy _ =>
    have hpb := clampPitch_bounds (st.s.pitch - dy)
    refine ⟨rfl, rfl, rfl, hpb.1, hpb.2, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | move_and_look_commit _ _ _ _ dy _ =>
    have hpb := clampPitch_bounds (st.s.pitch - dy)
    refine ⟨rfl, rfl, rfl, hpb.1, hpb.2, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | os_warp_spike_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, h.controlValid, h.canvasFocus, h.audioValid, h.audioAudible⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
  | toggle_sky_key_t_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro _; dsimp only; exact ⟨id, rfl, id, by decide⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro _; dsimp only; exact ⟨rfl, by decide, by decide, by decide⟩
    · intro ⟨_, _, hnm⟩; dsimp only at hnm ⊢; cases hm : st.s.muted <;> simp_all
  | toggle_sky_button_click_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro _; dsimp only; exact ⟨id, Or.inr (Or.inr rfl)⟩
    · intro _; dsimp only; exact ⟨rfl, by decide, by decide, by decide⟩
    · intro ⟨_, _, hnm⟩; dsimp only at hnm ⊢; cases hm : st.s.muted <;> simp_all
  | toggle_mute_button_click_commit =>
    refine ⟨h.yawEq, h.pitchEq, h.rawApplied, h.pitchLo, h.pitchHi, h.lookNotBlocked,
      ?_, ?_, mem_controls _ (Or.inl rfl), ?_, mem_audio_states _ (Or.inr (Or.inr rfl)), ?_⟩
    · intro hact; dsimp only at hact; simp at hact
    · intro hact; dsimp only at hact; simp at hact
    · intro _; dsimp only; exact ⟨rfl, by decide, by decide, by decide⟩
    · intro ⟨_, _, hnm⟩; dsimp only at hnm ⊢; cases hm : st.s.muted <;> simp_all

private theorem moveLookInv_reachable
    (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : MoveLookInv st :=
  reachable_induction
    (P := fun _ s => MoveLookInv s)
    (fun _ _ _ hi => moveLookInv_init hi)
    (fun _ _ _ _ hP hst => moveLookInv_step hP hst) th st hr

theorem inv_zero_look_lag_while_moving_holds : holds% inv_zero_look_lag_while_moving := by
  intro th st hr _
  have h := moveLookInv_reachable th st hr
  exact ⟨⟨h.yawEq, h.pitchEq⟩, h.rawApplied⟩

theorem inv_look_survives_sky_toggle_holds : holds% inv_look_survives_sky_toggle := by
  intro th st hr
  have h := moveLookInv_reachable th st hr
  refine ⟨⟨?_, ?_⟩, ?_⟩
  · change ¬st.s.lookBlockedAfterSkyToggle = true; rw [h.lookNotBlocked]; decide
  · intro hact
    have hk := h.keyTPreserves ⟨hact.1.1, hact.1.2, hact.2⟩
    exact ⟨⟨⟨hk.1, hk.2.1⟩, hk.2.2.1⟩, hk.2.2.2⟩
  · intro hact
    have hb := h.btnTimePreserves ⟨hact.1.1, hact.1.2, hact.2⟩
    rcases hb.2 with h1 | h2 | h3
    · exact ⟨hb.1, Or.inl (Or.inl h1)⟩
    · exact ⟨hb.1, Or.inl (Or.inr h2)⟩
    · exact ⟨hb.1, Or.inr h3⟩

theorem inv_btn_time_no_focus_trap_holds : holds% inv_btn_time_no_focus_trap := by
  intro th st hr
  have h := moveLookInv_reachable th st hr
  refine ⟨h.controlValid, fun hpm => ?_⟩
  have hcf := h.canvasFocus hpm
  exact ⟨⟨⟨hcf.1, hcf.2.1⟩, hcf.2.2.1⟩, hcf.2.2.2⟩

theorem inv_pitch_clamped_holds : holds% inv_pitch_clamped := by
  intro th st hr
  have h := moveLookInv_reachable th st hr
  have hpeq := h.pitchEq
  refine ⟨⟨⟨h.pitchLo, h.pitchHi⟩, ?_⟩, ?_⟩
  · change MIN_PITCH ≤ st.s.targetPitch; rw [← hpeq]; exact h.pitchLo
  · change st.s.targetPitch ≤ MAX_PITCH; rw [← hpeq]; exact h.pitchHi

theorem inv_audible_after_gesture_holds : holds% inv_audible_after_gesture := by
  intro th st hr
  have h := moveLookInv_reachable th st hr
  refine ⟨h.audioValid, fun hag => ?_⟩
  have ha := h.audioAudible ⟨hag.1.1, hag.1.2, hag.2⟩
  exact ⟨⟨ha.1, ha.2.1⟩, ha.2.2⟩

theorem inv_movement_and_look_all_holds : holds% inv_movement_and_look_all := by
  intro th st hr
  exact ⟨⟨⟨⟨
    inv_zero_look_lag_while_moving_holds th st hr,
    inv_look_survives_sky_toggle_holds th st hr⟩,
    inv_btn_time_no_focus_trap_holds th st hr⟩,
    inv_pitch_clamped_holds th st hr⟩,
    inv_audible_after_gesture_holds th st hr⟩
