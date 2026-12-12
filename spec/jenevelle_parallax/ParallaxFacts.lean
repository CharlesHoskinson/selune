namespace ParallaxFacts

theorem euclidean_phase_bound (n period : Nat) (h_period : 0 < period) :
    n % period < period :=
  Nat.mod_lt n h_period

theorem euclidean_phase_witness : ∃ _n period : Nat, 0 < period :=
  ⟨1, 64, by decide⟩

theorem euclidean_phase_drop_period :
    ∃ n period : Nat, (¬ (0 < period)) ∧ (¬ (n % period < period)) :=
  ⟨1, 0, by decide, by decide⟩

theorem chunk_window_reconstruct (first last : Nat) (h_order : first ≤ last) :
    last - first + first = last :=
  Nat.sub_add_cancel h_order

theorem chunk_window_witness : ∃ first last : Nat, first ≤ last :=
  ⟨1, 2, by decide⟩

theorem chunk_window_drop_order :
    ∃ first last : Nat, (¬ (first ≤ last)) ∧ (¬ (last - first + first = last)) :=
  ⟨10, 2, by decide, by decide⟩

theorem strip_chunk_reconstruct (strip chunk : Nat)
    (h_div : chunk ∣ strip ∧ 0 < chunk) :
    chunk * (strip / chunk) = strip :=
  Nat.mul_div_cancel' h_div.1

theorem strip_chunk_witness :
    ∃ strip chunk : Nat, chunk ∣ strip ∧ 0 < chunk :=
  ⟨128, 64, by decide, by decide⟩

theorem strip_chunk_drop_div :
    ∃ strip chunk : Nat,
      (¬ (chunk ∣ strip ∧ 0 < chunk)) ∧ (¬ (chunk * (strip / chunk) = strip)) :=
  ⟨10, 0, by decide, by decide⟩

theorem window_capacity_reconstruct (span cap : Nat) (h_fit : span ≤ cap) :
    cap - span + span = cap :=
  Nat.sub_add_cancel h_fit

theorem window_capacity_witness : ∃ span cap : Nat, span ≤ cap :=
  ⟨2, 10, by decide⟩

theorem window_capacity_drop_fit :
    ∃ span cap : Nat, (¬ (span ≤ cap)) ∧ (¬ (cap - span + span = cap)) :=
  ⟨10, 2, by decide, by decide⟩

theorem foreground_margin_step (gameplay layer : Nat) (h_gt : gameplay < layer) :
    gameplay + 2 ≤ layer + 1 :=
  Nat.add_le_add_right h_gt 1

theorem foreground_margin_witness : ∃ gameplay layer : Nat, gameplay < layer :=
  ⟨1, 2, by decide⟩

theorem foreground_margin_drop_gt :
    ∃ gameplay layer : Nat, (¬ (gameplay < layer)) ∧ (¬ (gameplay + 2 ≤ layer + 1)) :=
  ⟨10, 2, by decide, by decide⟩

end ParallaxFacts
