module

public import Quint

/-!
  Machine-checked Lean 4.35.0 + Veil 2.0 proofs for ALL 7 safety invariants plus
  their conjunction `inv_all` of `spec/sqlite_graph_adapter.qnt` (`sqlite_graph_adapter`):
    1. `inv_atomic_ogs_projection` (D5: atomic publish_manifest + OGS materialization & single-rev edges)
    2. `inv_op_log_append_only` (D1 + D2: monotonic length, immutable committed prefix, rename_map)
    3. `inv_evidence_events_append_only` (D4: append-only HMAC evidence stream + non-cacheability)
    4. `inv_candidate_lifecycle_no_resurrection` (D3: active -> terminal with zero resurrection)
    5. `inv_no_unqualified_proves` (PROVES/VERIFIES forbidden in edges, ogs_edges, kg_edges)
    6. `inv_provenance_isolation` (Graphify KG never merges into authoritative compiler facts)
    7. `inv_stale_kg_fail_open` (stale KG degrades fail-open to compiler facts when manifest advances)
    8. `inv_all`

  Zero `sorry`, zero SMT trust — standard axioms `[propext, Classical.choice, Quot.sound]` only.
-/

quint_module "sqlite_graph_adapter.qnt" (main := sqlite_graph_adapter) (invariants := [
  inv_atomic_ogs_projection,
  inv_op_log_append_only,
  inv_evidence_events_append_only,
  inv_candidate_lifecycle_no_resurrection,
  inv_no_unqualified_proves,
  inv_provenance_isolation,
  inv_stale_kg_fail_open,
  inv_all
])

#gen_steps

-- =========================================================================
-- Small Reusable Helpers on Quint Lists, Sets, and Vocabularies
-- =========================================================================

private theorem slice_self {α : Type} (l : List α) :
    Quint.List.slice l 0 (Quint.List.length l) = l := by
  rw [Quint.List.slice_zero, Quint.List.length_eq]
  simp

private theorem slice_append_one {α : Type} (l : List α) (x : α) :
    Quint.List.slice (l ++ [x]) 0 (Quint.List.length l) = l := by
  rw [Quint.List.slice_zero, Quint.List.length_eq]
  simp

private theorem length_le_append_one {α : Type} (l : List α) (x : α) :
    Quint.List.length l ≤ Quint.List.length (l ++ [x]) := by
  simp only [Quint.List.length_eq, List.length_append, List.length_singleton]
  omega

private theorem nth_append_lt {α : Type} [Inhabited α] (l : List α) (x : α)
    {i : Int} (h0 : 0 ≤ i) (hlt : i < l.length) :
    Quint.List.nth (l ++ [x]) i = Quint.List.nth l i := by
  unfold Quint.List.nth
  have hnot : ¬ i < 0 := by omega
  simp only [hnot, ↓reduceIte]
  have hn : i.toNat < l.length := by omega
  simp [List.getD_eq_getElem?_getD, List.getElem?_append_left hn]

private theorem nth_append_eq {α : Type} [Inhabited α] (l : List α) (x : α)
    {i : Int} (heq : i = l.length) :
    Quint.List.nth (l ++ [x]) i = x := by
  unfold Quint.List.nth
  subst heq
  have hnot : ¬ (l.length : Int) < 0 := by omega
  simp only [hnot, ↓reduceIte, Int.toNat_natCast]
  simp [List.getD_eq_getElem?_getD]

private theorem mem_indices_append_one {α : Type} (l : List α) (x : α) {i : Int}
    (hi : i ∈ Quint.List.indices (l ++ [x])) :
    0 ≤ i ∧ i ≤ l.length := by
  rw [Quint.List.mem_indices, Quint.List.length_eq, List.length_append, List.length_singleton] at hi
  omega

private theorem not_mem_kg_of_mem_entity {x : String} (hx : x ∈ ENTITY_IDS) :
    x ∉ KG_NODE_IDS := by
  unfold ENTITY_IDS KG_NODE_IDS at *
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false] at *
  rcases hx with rfl | rfl | rfl | rfl <;> decide

private theorem not_compiler_of_mem_kg_prov {p : String} (hp : p ∈ KG_PROVENANCES) :
    p ≠ "compiler_resolved" := by
  unfold KG_PROVENANCES at hp
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false] at hp
  rcases hp with rfl | rfl | rfl <;> decide

private theorem compiler_mem_prov : "compiler_resolved" ∈ PROVENANCE_CLASSES := by
  unfold PROVENANCE_CLASSES
  simp [Quint.Set.mem_ofList]

private theorem mem_cand_statuses (s : String)
    (hs : s = "active" ∨ s = "committed" ∨ s = "cancelled" ∨ s = "abandoned" ∨ s = "expired") :
    s ∈ CAND_STATUSES := by
  unfold CAND_STATUSES
  simp only [Quint.Set.mem_ofList, List.mem_cons, List.not_mem_nil, or_false]
  rcases hs with rfl | rfl | rfl | rfl | rfl <;> simp

-- =========================================================================
-- Inductive Invariant for `sqlite_graph_adapter`
-- =========================================================================

structure AdapterInv (st : State FieldAbstractType) : Prop where
  -- D5: atomic publish_manifest + OGS materialization
  revNonneg : (st.current_rev : Int) ≥ 0
  manEqRev : (st.current_manifest : Int) = (st.current_rev : Int)
  entitiesOk : ∀ e ∈ st.entities,
    1 ≤ e.rev ∧ e.rev ≤ st.current_rev ∧
    e.rev ∈ Quint.Map.keys st.published_manifests ∧
    { eid := e.eid, label := e.etype, prov := e.prov, rev := e.rev } ∈ st.ogs_nodes
  ogsNodesOk : ∀ n ∈ st.ogs_nodes,
    1 ≤ n.rev ∧ n.rev ≤ st.current_rev ∧
    { eid := n.eid, etype := n.label, prov := n.prov, rev := n.rev } ∈ st.entities
  edgesOk : ∀ e ∈ st.edges,
    1 ≤ e.rev ∧ e.rev ≤ st.current_rev ∧
    e.from_rev = e.rev ∧ e.to_rev = e.rev ∧
    (∃ n ∈ st.entities, n.rev = e.rev ∧ n.eid = e.from_id) ∧
    (∃ n ∈ st.entities, n.rev = e.rev ∧ n.eid = e.to_id) ∧
    { from_id := e.from_id, prov := e.prov, rel := e.rel, rev := e.rev, to_id := e.to_id } ∈ st.ogs_edges
  ogsEdgesOk : ∀ oe ∈ st.ogs_edges,
    1 ≤ oe.rev ∧ oe.rev ≤ st.current_rev ∧
    { from_id := oe.from_id, from_rev := oe.rev, prov := oe.prov, rel := oe.rel,
      rev := oe.rev, to_id := oe.to_id, to_rev := oe.rev } ∈ st.edges
  -- D1 + D2: append-only op_log & rename_map
  opLogLenLe : Quint.List.length st.prev_op_log ≤ Quint.List.length st.op_log
  opLogPrefix : Quint.List.slice st.op_log 0 (Quint.List.length st.prev_op_log) = st.prev_op_log
  opLogEntries : ∀ i ∈ Quint.List.indices st.op_log,
    (Quint.List.nth st.op_log i).seq = i + 1 ∧
    1 ≤ (Quint.List.nth st.op_log i).rev ∧
    (Quint.List.nth st.op_log i).rev ≤ st.current_rev
  renLenLe : Quint.List.length st.prev_rename_map ≤ Quint.List.length st.rename_map
  renPrefix : Quint.List.slice st.rename_map 0 (Quint.List.length st.prev_rename_map) = st.prev_rename_map
  renEntries : ∀ i ∈ Quint.List.indices st.rename_map,
    (Quint.List.nth st.rename_map i).seq = i + 1 ∧
    (Quint.List.nth st.rename_map i).logical_id ∈ LOGICAL_IDS
  -- D4: append-only HMAC-authenticated evidence_events + non-cacheability
  evLenLe : Quint.List.length st.prev_evidence_events ≤ Quint.List.length st.evidence_events
  evPrefix : Quint.List.slice st.evidence_events 0 (Quint.List.length st.prev_evidence_events) =
    st.prev_evidence_events
  evEntries : ∀ i ∈ Quint.List.indices st.evidence_events,
    (Quint.List.nth st.evidence_events i).seq = i + 1 ∧
    (Quint.List.nth st.evidence_events i).result ∈ EVIDENCE_RESULTS ∧
    (Quint.List.nth st.evidence_events i).hmac_valid = true ∧
    ¬((Quint.List.nth st.evidence_events i).result ∈ NON_CACHEABLE_RESULTS ∧
      (Quint.List.nth st.evidence_events i).cacheable = true)
  -- D3: candidate lifecycle finality (no resurrection)
  candOk : ∀ cid ∈ CAND_IDS,
    ((Quint.Map.get st.candidates cid).status = "none" ∨
      (Quint.Map.get st.candidates cid).status ∈ CAND_STATUSES) ∧
    ((Quint.Map.get st.candidates cid).ever_terminal = true →
      (Quint.Map.get st.candidates cid).status = (Quint.Map.get st.candidates cid).terminal_status ∧
      (Quint.Map.get st.candidates cid).status ≠ "active") ∧
    ((Quint.Map.get st.candidates cid).ever_cancelled = true →
      (Quint.Map.get st.candidates cid).status = "cancelled" ∧
      (Quint.Map.get st.candidates cid).ever_committed ≠ true) ∧
    ((Quint.Map.get st.candidates cid).ever_committed = true →
      (Quint.Map.get st.candidates cid).status = "committed" ∧
      (Quint.Map.get st.candidates cid).ever_cancelled ≠ true) ∧
    ((Quint.Map.get st.candidates cid).status ≠ "none" →
      (Quint.Map.get st.candidates cid).has_plan = true ∧
      (Quint.Map.get st.candidates cid).has_read_set = true ∧
      1 ≤ (Quint.Map.get st.candidates cid).base_manifest ∧
      (Quint.Map.get st.candidates cid).base_manifest ≤ st.current_manifest)
  -- Ontology discipline: no unqualified PROVES/VERIFIES anywhere
  edgesRelValid : ∀ e ∈ st.edges, e.rel ∈ VALID_REL_TYPES ∧ e.rel ∉ FORBIDDEN_REL_TYPES
  ogsEdgesRelValid : ∀ oe ∈ st.ogs_edges, oe.rel ∈ VALID_REL_TYPES ∧ oe.rel ∉ FORBIDDEN_REL_TYPES
  kgEdgesRelValid : ∀ ke ∈ st.kg_edges, ke.rel ∈ VALID_REL_TYPES ∧ ke.rel ∉ FORBIDDEN_REL_TYPES
  -- Provenance isolation
  entitiesIso : ∀ e ∈ st.entities,
    e.prov ∈ PROVENANCE_CLASSES ∧ e.eid ∈ ENTITY_IDS ∧ e.eid ∉ KG_NODE_IDS
  ogsNodesIso : ∀ n ∈ st.ogs_nodes,
    n.prov ∈ PROVENANCE_CLASSES ∧ n.eid ∈ ENTITY_IDS ∧ n.eid ∉ KG_NODE_IDS
  edgesIso : ∀ e ∈ st.edges,
    e.prov ∈ PROVENANCE_CLASSES ∧ e.from_id ∈ ENTITY_IDS ∧ e.to_id ∈ ENTITY_IDS
  ogsEdgesIso : ∀ oe ∈ st.ogs_edges,
    oe.prov ∈ PROVENANCE_CLASSES ∧ oe.from_id ∈ ENTITY_IDS ∧ oe.to_id ∈ ENTITY_IDS
  kgNodesIso : ∀ kn ∈ st.kg_nodes,
    kn.prov ∈ KG_PROVENANCES ∧ kn.prov ≠ "compiler_resolved" ∧ kn.node_id ∈ KG_NODE_IDS
  kgEdgesIso : ∀ ke ∈ st.kg_edges,
    ke.prov ∈ KG_PROVENANCES ∧ ke.prov ≠ "compiler_resolved" ∧ ke.src_id ∈ KG_NODE_IDS
  -- Stale KG fail-open degradation
  kgSnapsOk : ∀ sid ∈ KG_SNAPSHOT_IDS,
    (Quint.Map.get st.kg_snapshots sid).active = true →
      1 ≤ (Quint.Map.get st.kg_snapshots sid).manifest_id ∧
      (Quint.Map.get st.kg_snapshots sid).manifest_id ≤ st.current_manifest
  lqManLo : st.last_query.query_manifest_id ≥ 0
  lqManHi : st.last_query.query_manifest_id ≤ st.current_manifest
  lqServed : st.last_query.query_manifest_id > 0 → st.last_query.served_compiler_facts = true
  lqUsedKg : st.last_query.used_kg = true →
    st.last_query.query_manifest_id > 0 ∧
    st.last_query.kg_was_active = true ∧
    st.last_query.kg_manifest_id = st.last_query.query_manifest_id ∧
    st.last_query.degraded_fail_open ≠ true
  lqDegraded : st.last_query.degraded_fail_open = true →
    st.last_query.used_kg ≠ true ∧
    st.last_query.served_compiler_facts = true ∧
    (st.last_query.kg_was_active ≠ true ∨
      st.last_query.kg_manifest_id ≠ st.last_query.query_manifest_id)

theorem adapterInv_init {th : Theory} {st : State FieldAbstractType}
    (h : Initial th st) : AdapterInv st := by
  cases h
  constructor
  · exact Int.le_refl 0
  · rfl
  · intro e he; dsimp only at he; simp [Quint.Set.mem_ofList] at he
  · intro n hn; dsimp only at hn; simp [Quint.Set.mem_ofList] at hn
  · intro e he; dsimp only at he; simp [Quint.Set.mem_ofList] at he
  · intro oe hoe; dsimp only at hoe; simp [Quint.Set.mem_ofList] at hoe
  · exact Int.le_refl _
  · exact slice_self []
  · intro i hi; dsimp only at hi; rw [Quint.List.mem_indices] at hi; simp at hi; omega
  · exact Int.le_refl _
  · exact slice_self []
  · intro i hi; dsimp only at hi; rw [Quint.List.mem_indices] at hi; simp at hi; omega
  · exact Int.le_refl _
  · exact slice_self []
  · intro i hi; dsimp only at hi; rw [Quint.List.mem_indices] at hi; simp at hi; omega
  · intro cid hcid
    dsimp only
    rw [Quint.Map.get_mapBy _ hcid]
    dsimp only [EMPTY_CAND]
    exact ⟨Or.inl rfl, (fun ht => nomatch ht), (fun hc => nomatch hc), (fun hc => nomatch hc),
      (fun hne => False.elim (hne rfl))⟩
  · intro e he; dsimp only at he; simp [Quint.Set.mem_ofList] at he
  · intro oe hoe; dsimp only at hoe; simp [Quint.Set.mem_ofList] at hoe
  · intro ke hke; dsimp only at hke; simp [Quint.Set.mem_ofList] at hke
  · intro e he; dsimp only at he; simp [Quint.Set.mem_ofList] at he
  · intro n hn; dsimp only at hn; simp [Quint.Set.mem_ofList] at hn
  · intro e he; dsimp only at he; simp [Quint.Set.mem_ofList] at he
  · intro oe hoe; dsimp only at hoe; simp [Quint.Set.mem_ofList] at hoe
  · intro kn hkn; dsimp only at hkn; simp [Quint.Set.mem_ofList] at hkn
  · intro ke hke; dsimp only at hke; simp [Quint.Set.mem_ofList] at hke
  · intro sid hsid; dsimp only
    rw [Quint.Map.get_mapBy _ hsid]; intro hact; cases hact
  · dsimp only [EMPTY_QUERY]; omega
  · dsimp only [EMPTY_QUERY]; omega
  · intro hgt; dsimp only [EMPTY_QUERY] at hgt; omega
  · intro hu; dsimp only [EMPTY_QUERY] at hu; cases hu
  · intro hd; dsimp only [EMPTY_QUERY] at hd; cases hd

theorem adapterInv_step {th : Theory} {st st' : State FieldAbstractType}
    (h : AdapterInv st) (hs : Step th st st') : AdapterInv st' := by
  have hrev0 : st.current_rev ≥ 0 := h.revNonneg
  have hmeq : st.current_manifest = st.current_rev := h.manEqRev
  dsimp only [FieldAbstractType, State.Label.toCodomain] at hrev0 hmeq
  cases hs with
  | publish_manifest_keep_kg_unchanged_keep_logs_unchanged
      ent tgt rel _ prov _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _
      hent htgt _ hrel hnotf hprov =>
    constructor
    · dsimp only [FieldAbstractType, State.Label.toCodomain]; omega
    · dsimp only [FieldAbstractType, State.Label.toCodomain]; omega
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at he
      simp only [List.mem_cons, List.not_mem_nil, or_false] at he
      rcases he with he0 | rfl | rfl
      · have h0 := h.entitiesOk e he0
        refine ⟨h0.1, by omega, ?_, ?_⟩
        · simp [Quint.Map.mem_keys, Quint.Map.mem_put]
          exact Or.inr ((Quint.Map.mem_keys ..).mp h0.2.2.1)
        · rw [Quint.Set.mem_union]; exact Or.inl h0.2.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_, ?_⟩
        · simp [Quint.Map.mem_keys, Quint.Map.mem_put]
        · rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_, ?_⟩
        · simp [Quint.Map.mem_keys, Quint.Map.mem_put]
        · rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · intro n hn; dsimp only at hn ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at hn
      simp only [List.mem_cons, List.not_mem_nil, or_false] at hn
      rcases hn with hn0 | rfl | rfl
      · have h0 := h.ogsNodesOk n hn0
        refine ⟨h0.1, by omega, ?_⟩
        rw [Quint.Set.mem_union]; exact Or.inl h0.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_⟩
        rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_⟩
        rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at he
      rcases he with he0 | rfl
      · have h0 := h.edgesOk e he0
        rcases h0.2.2.2.2.1 with ⟨n1, hn1, hr1, hi1⟩
        rcases h0.2.2.2.2.2.1 with ⟨n2, hn2, hr2, hi2⟩
        refine ⟨h0.1, by omega, h0.2.2.1, h0.2.2.2.1, ?_, ?_, ?_⟩
        · exact ⟨n1, (Quint.Set.mem_union ..).mpr (Or.inl hn1), hr1, hi1⟩
        · exact ⟨n2, (Quint.Set.mem_union ..).mpr (Or.inl hn2), hr2, hi2⟩
        · rw [Quint.Set.mem_union]; exact Or.inl h0.2.2.2.2.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, rfl, rfl, ?_, ?_, ?_⟩
        · exact ⟨{ eid := ent, etype := "DefinitionVersion", prov := prov, rev := st.current_rev + 1 },
            by rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp, rfl, rfl⟩
        · exact ⟨{ eid := tgt, etype := "Specification", prov := "compiler_resolved", rev := st.current_rev + 1 },
            by rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp, rfl, rfl⟩
        · rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · intro oe hoe; dsimp only at hoe ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hoe
      rcases hoe with hoe0 | rfl
      · have h0 := h.ogsEdgesOk oe hoe0
        refine ⟨h0.1, by omega, ?_⟩
        rw [Quint.Set.mem_union]; exact Or.inl h0.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_⟩
        rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · exact Int.le_refl _
    · exact slice_self st.op_log
    · intro i hi; dsimp only at hi ⊢; have h0 := h.opLogEntries i hi; exact ⟨h0.1, h0.2.1, by omega⟩
    · exact Int.le_refl _
    · exact slice_self st.rename_map
    · exact h.renEntries
    · exact Int.le_refl _
    · exact slice_self st.evidence_events
    · exact h.evEntries
    · intro cid hcid; dsimp only
      have h0 := h.candOk cid hcid
      refine ⟨h0.1, h0.2.1, h0.2.2.1, h0.2.2.2.1, ?_⟩
      intro hne; have hc := h0.2.2.2.2 hne
      exact ⟨hc.1, hc.2.1, hc.2.2.1, by omega⟩
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at he
      rcases he with he0 | rfl
      · exact h.edgesRelValid e he0
      · exact ⟨hrel, hnotf⟩
    · intro oe hoe; dsimp only at hoe ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hoe
      rcases hoe with hoe0 | rfl
      · exact h.ogsEdgesRelValid oe hoe0
      · exact ⟨hrel, hnotf⟩
    · exact h.kgEdgesRelValid
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at he
      simp only [List.mem_cons, List.not_mem_nil, or_false] at he
      rcases he with he0 | rfl | rfl
      · exact h.entitiesIso e he0
      · exact ⟨hprov, hent, not_mem_kg_of_mem_entity hent⟩
      · exact ⟨compiler_mem_prov, htgt, not_mem_kg_of_mem_entity htgt⟩
    · intro n hn; dsimp only at hn ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at hn
      simp only [List.mem_cons, List.not_mem_nil, or_false] at hn
      rcases hn with hn0 | rfl | rfl
      · exact h.ogsNodesIso n hn0
      · exact ⟨hprov, hent, not_mem_kg_of_mem_entity hent⟩
      · exact ⟨compiler_mem_prov, htgt, not_mem_kg_of_mem_entity htgt⟩
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at he
      rcases he with he0 | rfl
      · exact h.edgesIso e he0
      · exact ⟨hprov, hent, htgt⟩
    · intro oe hoe; dsimp only at hoe ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hoe
      rcases hoe with hoe0 | rfl
      · exact h.ogsEdgesIso oe hoe0
      · exact ⟨hprov, hent, htgt⟩
    · exact h.kgNodesIso
    · exact h.kgEdgesIso
    · intro sid hsid hact; dsimp only at hact ⊢
      have h0 := h.kgSnapsOk sid hsid hact
      exact ⟨h0.1, by omega⟩
    · exact h.lqManLo
    · dsimp only; have := h.lqManHi; omega
    · exact h.lqServed
    · exact h.lqUsedKg
    · exact h.lqDegraded
  | reject_forbidden_edge_keep_facts_unchanged_keep_kg_unchanged_keep_logs_unchanged =>
    exact ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      h.candOk, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
  | propose_candidate_keep_facts_unchanged_keep_kg_unchanged_keep_logs_unchanged
      _ _ _ _ _ _ cid _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hman _ _ =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      ?_, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
    intro c hc; dsimp only
    by_cases hcc : cid = c
    · subst hcc; rw [Quint.Map.get_put_self]; dsimp only
      exact ⟨Or.inr (mem_cand_statuses "active" (by simp)),
        (fun ht => nomatch ht), (fun hc0 => nomatch hc0), (fun hc0 => nomatch hc0),
        (fun _ => ⟨rfl, rfl, by omega, by omega⟩)⟩
    · rw [Quint.Map.get_put_of_ne _ hcc]; exact h.candOk c hc
  | record_evidence_keep_facts_unchanged_keep_kg_unchanged
      _ _ _ _ _ _ _ _ ev_res _ _ _ _ _ _ _ _ _ _ _ _ req_cache _ _ _ _ _ _ _ _ hevres _ =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      ?_, ?_, ?_,
      h.candOk, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
    · exact length_le_append_one st.evidence_events _
    · exact slice_append_one st.evidence_events _
    · intro i hi; dsimp only at hi ⊢
      have hbd := mem_indices_append_one st.evidence_events _ hi
      by_cases hlt : i < st.evidence_events.length
      · have hi0 : i ∈ Quint.List.indices st.evidence_events := by
          rw [Quint.List.mem_indices, Quint.List.length_eq]; omega
        rw [nth_append_lt _ _ hbd.1 hlt]
        exact h.evEntries i hi0
      · have heq : i = st.evidence_events.length := by omega
        rw [nth_append_eq _ _ heq]
        dsimp only
        refine ⟨by rw [Quint.List.length_eq]; omega, hevres, rfl, ?_⟩
        rintro ⟨hnc, hca⟩
        simp only [Bool.and_eq_true, Bool.not_eq_true', Quint.Set.mem_eq_decide] at hca
        have : decide (ev_res ∈ NON_CACHEABLE_RESULTS) = true := decide_eq_true hnc
        rw [this] at hca
        cases hca.2
  | commit_candidate_keep_kg_unchanged
      ent tgt rel _ _ _ cid _ _ lid _ _ _ _ _ _ _ _ _ _ _ _ _ is_ren _ _ _ _
      _ hent htgt _ hrel hnotf hlid hact hnotterm =>
    constructor
    · dsimp only [FieldAbstractType, State.Label.toCodomain]; omega
    · dsimp only [FieldAbstractType, State.Label.toCodomain]; omega
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at he
      simp only [List.mem_cons, List.not_mem_nil, or_false] at he
      rcases he with he0 | rfl | rfl
      · have h0 := h.entitiesOk e he0
        refine ⟨h0.1, by omega, ?_, ?_⟩
        · simp [Quint.Map.mem_keys, Quint.Map.mem_put]
          exact Or.inr ((Quint.Map.mem_keys ..).mp h0.2.2.1)
        · rw [Quint.Set.mem_union]; exact Or.inl h0.2.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_, ?_⟩
        · simp [Quint.Map.mem_keys, Quint.Map.mem_put]
        · rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_, ?_⟩
        · simp [Quint.Map.mem_keys, Quint.Map.mem_put]
        · rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · intro n hn; dsimp only at hn ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at hn
      simp only [List.mem_cons, List.not_mem_nil, or_false] at hn
      rcases hn with hn0 | rfl | rfl
      · have h0 := h.ogsNodesOk n hn0
        refine ⟨h0.1, by omega, ?_⟩
        rw [Quint.Set.mem_union]; exact Or.inl h0.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_⟩
        rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_⟩
        rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at he
      rcases he with he0 | rfl
      · have h0 := h.edgesOk e he0
        rcases h0.2.2.2.2.1 with ⟨n1, hn1, hr1, hi1⟩
        rcases h0.2.2.2.2.2.1 with ⟨n2, hn2, hr2, hi2⟩
        refine ⟨h0.1, by omega, h0.2.2.1, h0.2.2.2.1, ?_, ?_, ?_⟩
        · exact ⟨n1, (Quint.Set.mem_union ..).mpr (Or.inl hn1), hr1, hi1⟩
        · exact ⟨n2, (Quint.Set.mem_union ..).mpr (Or.inl hn2), hr2, hi2⟩
        · rw [Quint.Set.mem_union]; exact Or.inl h0.2.2.2.2.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, rfl, rfl, ?_, ?_, ?_⟩
        · exact ⟨{ eid := ent, etype := "DefinitionVersion", prov := "compiler_resolved", rev := st.current_rev + 1 },
            by rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp, rfl, rfl⟩
        · exact ⟨{ eid := tgt, etype := "Specification", prov := "compiler_resolved", rev := st.current_rev + 1 },
            by rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp, rfl, rfl⟩
        · rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · intro oe hoe; dsimp only at hoe ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hoe
      rcases hoe with hoe0 | rfl
      · have h0 := h.ogsEdgesOk oe hoe0
        refine ⟨h0.1, by omega, ?_⟩
        rw [Quint.Set.mem_union]; exact Or.inl h0.2.2
      · refine ⟨by dsimp only; omega, by dsimp only; omega, ?_⟩
        rw [Quint.Set.mem_union, Quint.Set.mem_ofList]; right; simp
    · exact length_le_append_one st.op_log _
    · exact slice_append_one st.op_log _
    · intro i hi; dsimp only at hi ⊢
      have hbd := mem_indices_append_one st.op_log _ hi
      by_cases hlt : i < st.op_log.length
      · have hi0 : i ∈ Quint.List.indices st.op_log := by
          rw [Quint.List.mem_indices, Quint.List.length_eq]; omega
        rw [nth_append_lt _ _ hbd.1 hlt]
        have h0 := h.opLogEntries i hi0
        exact ⟨h0.1, h0.2.1, by omega⟩
      · have heq : i = st.op_log.length := by omega
        rw [nth_append_eq _ _ heq]
        dsimp only
        exact ⟨by rw [Quint.List.length_eq]; omega, by omega, by omega⟩
    · dsimp only
      cases is_ren
      · exact Int.le_refl _
      · exact length_le_append_one st.rename_map _
    · dsimp only
      cases is_ren
      · exact slice_self st.rename_map
      · exact slice_append_one st.rename_map _
    · intro i hi; dsimp only at hi ⊢
      cases is_ren
      · simp only [Bool.false_eq_true, ↓reduceIte] at hi ⊢
        exact h.renEntries i hi
      · simp only [↓reduceIte] at hi ⊢
        have hbd := mem_indices_append_one st.rename_map _ hi
        by_cases hlt : i < st.rename_map.length
        · have hi0 : i ∈ Quint.List.indices st.rename_map := by
            rw [Quint.List.mem_indices, Quint.List.length_eq]; omega
          rw [nth_append_lt _ _ hbd.1 hlt]
          exact h.renEntries i hi0
        · have heq : i = st.rename_map.length := by omega
          rw [nth_append_eq _ _ heq]
          dsimp only
          exact ⟨by rw [Quint.List.length_eq]; omega, hlid⟩
    · exact Int.le_refl _
    · exact slice_self st.evidence_events
    · exact h.evEntries
    · intro c hc; dsimp only
      by_cases hcc : cid = c
      · subst hcc
        have h0 := h.candOk cid hc
        have hne : (Quint.Map.get st.candidates cid).status ≠ "none" := by
          rw [hact]; decide
        have hbase := h0.2.2.2.2 hne
        have hnotcan : (Quint.Map.get st.candidates cid).ever_cancelled ≠ true := by
          intro hcan
          have hst := (h0.2.2.1 hcan).1
          rw [hact] at hst
          exact (by decide : "active" ≠ "cancelled") hst
        rw [Quint.Map.get_put_self]; dsimp only
        exact ⟨Or.inr (mem_cand_statuses "committed" (by simp)),
          (fun _ => ⟨rfl, by decide⟩),
          (fun hcan => False.elim (hnotcan hcan)),
          (fun _ => ⟨rfl, hnotcan⟩),
          (fun _ => ⟨hbase.1, hbase.2.1, hbase.2.2.1, by omega⟩)⟩
      · rw [Quint.Map.get_put_of_ne _ hcc]
        have h0 := h.candOk c hc
        refine ⟨h0.1, h0.2.1, h0.2.2.1, h0.2.2.2.1, ?_⟩
        intro hne; have hc0 := h0.2.2.2.2 hne
        exact ⟨hc0.1, hc0.2.1, hc0.2.2.1, by omega⟩
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at he
      rcases he with he0 | rfl
      · exact h.edgesRelValid e he0
      · exact ⟨hrel, hnotf⟩
    · intro oe hoe; dsimp only at hoe ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hoe
      rcases hoe with hoe0 | rfl
      · exact h.ogsEdgesRelValid oe hoe0
      · exact ⟨hrel, hnotf⟩
    · exact h.kgEdgesRelValid
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at he
      simp only [List.mem_cons, List.not_mem_nil, or_false] at he
      rcases he with he0 | rfl | rfl
      · exact h.entitiesIso e he0
      · exact ⟨compiler_mem_prov, hent, not_mem_kg_of_mem_entity hent⟩
      · exact ⟨compiler_mem_prov, htgt, not_mem_kg_of_mem_entity htgt⟩
    · intro n hn; dsimp only at hn ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList] at hn
      simp only [List.mem_cons, List.not_mem_nil, or_false] at hn
      rcases hn with hn0 | rfl | rfl
      · exact h.ogsNodesIso n hn0
      · exact ⟨compiler_mem_prov, hent, not_mem_kg_of_mem_entity hent⟩
      · exact ⟨compiler_mem_prov, htgt, not_mem_kg_of_mem_entity htgt⟩
    · intro e he; dsimp only at he ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at he
      rcases he with he0 | rfl
      · exact h.edgesIso e he0
      · exact ⟨compiler_mem_prov, hent, htgt⟩
    · intro oe hoe; dsimp only at hoe ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hoe
      rcases hoe with hoe0 | rfl
      · exact h.ogsEdgesIso oe hoe0
      · exact ⟨compiler_mem_prov, hent, htgt⟩
    · exact h.kgNodesIso
    · exact h.kgEdgesIso
    · intro sid hsid hact0; dsimp only at hact0 ⊢
      have h0 := h.kgSnapsOk sid hsid hact0
      exact ⟨h0.1, by omega⟩
    · exact h.lqManLo
    · dsimp only; have := h.lqManHi; omega
    · exact h.lqServed
    · exact h.lqUsedKg
    · exact h.lqDegraded
  | cancel_candidate_keep_facts_unchanged_keep_kg_unchanged_keep_logs_unchanged
      _ _ _ _ _ _ cid _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hact _ =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      ?_, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
    intro c hc; dsimp only
    by_cases hcc : cid = c
    · subst hcc
      have h0 := h.candOk cid hc
      have hne : (Quint.Map.get st.candidates cid).status ≠ "none" := by rw [hact]; decide
      have hbase := h0.2.2.2.2 hne
      have hnotcom : (Quint.Map.get st.candidates cid).ever_committed ≠ true := by
        intro hcom; have hst := (h0.2.2.2.1 hcom).1; rw [hact] at hst
        exact (by decide : "active" ≠ "committed") hst
      rw [Quint.Map.get_put_self]; dsimp only
      exact ⟨Or.inr (mem_cand_statuses "cancelled" (by simp)),
        (fun _ => ⟨rfl, by decide⟩),
        (fun _ => ⟨rfl, hnotcom⟩),
        (fun hcom => False.elim (hnotcom hcom)),
        (fun _ => hbase)⟩
    · rw [Quint.Map.get_put_of_ne _ hcc]; exact h.candOk c hc
  | abandon_candidate_keep_facts_unchanged_keep_kg_unchanged_keep_logs_unchanged
      _ _ _ _ _ _ cid _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hact _ =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      ?_, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
    intro c hc; dsimp only
    by_cases hcc : cid = c
    · subst hcc
      have h0 := h.candOk cid hc
      have hne : (Quint.Map.get st.candidates cid).status ≠ "none" := by rw [hact]; decide
      have hbase := h0.2.2.2.2 hne
      have hnotcan : (Quint.Map.get st.candidates cid).ever_cancelled ≠ true := by
        intro hcan; have hst := (h0.2.2.1 hcan).1; rw [hact] at hst
        exact (by decide : "active" ≠ "cancelled") hst
      have hnotcom : (Quint.Map.get st.candidates cid).ever_committed ≠ true := by
        intro hcom; have hst := (h0.2.2.2.1 hcom).1; rw [hact] at hst
        exact (by decide : "active" ≠ "committed") hst
      rw [Quint.Map.get_put_self]; dsimp only
      exact ⟨Or.inr (mem_cand_statuses "abandoned" (by simp)),
        (fun _ => ⟨rfl, by decide⟩),
        (fun hcan => False.elim (hnotcan hcan)),
        (fun hcom => False.elim (hnotcom hcom)),
        (fun _ => hbase)⟩
    · rw [Quint.Map.get_put_of_ne _ hcc]; exact h.candOk c hc
  | expire_candidate_keep_facts_unchanged_keep_kg_unchanged_keep_logs_unchanged
      _ _ _ _ _ _ cid _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hact _ =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      ?_, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
    intro c hc; dsimp only
    by_cases hcc : cid = c
    · subst hcc
      have h0 := h.candOk cid hc
      have hne : (Quint.Map.get st.candidates cid).status ≠ "none" := by rw [hact]; decide
      have hbase := h0.2.2.2.2 hne
      have hnotcan : (Quint.Map.get st.candidates cid).ever_cancelled ≠ true := by
        intro hcan; have hst := (h0.2.2.1 hcan).1; rw [hact] at hst
        exact (by decide : "active" ≠ "cancelled") hst
      have hnotcom : (Quint.Map.get st.candidates cid).ever_committed ≠ true := by
        intro hcom; have hst := (h0.2.2.2.1 hcom).1; rw [hact] at hst
        exact (by decide : "active" ≠ "committed") hst
      rw [Quint.Map.get_put_self]; dsimp only
      exact ⟨Or.inr (mem_cand_statuses "expired" (by simp)),
        (fun _ => ⟨rfl, by decide⟩),
        (fun hcan => False.elim (hnotcan hcan)),
        (fun hcom => False.elim (hnotcom hcom)),
        (fun _ => hbase)⟩
    · rw [Quint.Map.get_put_of_ne _ hcc]; exact h.candOk c hc
  | store_kg_snapshot_keep_facts_unchanged_keep_logs_unchanged
      _ _ rel _ _ kg_prov _ _ _ _ sid kg_node _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _
      _ hman hkn _ hrel hnotf hkp =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      h.candOk, h.edgesRelValid, h.ogsEdgesRelValid, ?_,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, ?_, ?_,
      ?_, h.lqManLo, h.lqManHi, h.lqServed, h.lqUsedKg, h.lqDegraded⟩
    · intro ke hke; dsimp only at hke ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hke
      rcases hke with hke0 | rfl
      · exact h.kgEdgesRelValid ke hke0
      · exact ⟨hrel, hnotf⟩
    · intro kn hkn0; dsimp only at hkn0 ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hkn0
      rcases hkn0 with h0 | rfl
      · exact h.kgNodesIso kn h0
      · exact ⟨hkp, not_compiler_of_mem_kg_prov hkp, hkn⟩
    · intro ke hke0; dsimp only at hke0 ⊢
      rw [Quint.Set.mem_union, Quint.Set.mem_ofList, List.mem_singleton] at hke0
      rcases hke0 with h0 | rfl
      · exact h.kgEdgesIso ke h0
      · exact ⟨hkp, not_compiler_of_mem_kg_prov hkp, hkn⟩
    · intro s' hs' hact; dsimp only at hact ⊢
      by_cases hss : sid = s'
      · subst hss; rw [Quint.Map.get_put_self]; dsimp only; omega
      · rw [Quint.Map.get_put_of_ne _ hss] at hact ⊢
        exact h.kgSnapsOk s' hs' hact
  | query_with_kg_keep_facts_unchanged_keep_kg_unchanged_keep_logs_unchanged
      _ _ _ _ _ _ _ _ _ _ sid _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hman =>
    refine ⟨h.revNonneg, h.manEqRev, h.entitiesOk, h.ogsNodesOk, h.edgesOk, h.ogsEdgesOk,
      Int.le_refl _, slice_self st.op_log, h.opLogEntries,
      Int.le_refl _, slice_self st.rename_map, h.renEntries,
      Int.le_refl _, slice_self st.evidence_events, h.evEntries,
      h.candOk, h.edgesRelValid, h.ogsEdgesRelValid, h.kgEdgesRelValid,
      h.entitiesIso, h.ogsNodesIso, h.edgesIso, h.ogsEdgesIso, h.kgNodesIso, h.kgEdgesIso,
      h.kgSnapsOk, ?_, ?_, ?_, ?_, ?_⟩
    · dsimp only; omega
    · dsimp only; omega
    · intro _; rfl
    · intro hu; dsimp only at hu ⊢; grind
    · intro hd; dsimp only at hd ⊢; grind

private theorem adapterInv_reachable
    (th : Theory) (st : State FieldAbstractType)
    (hr : relationalTransitionSystem.reachable th st) : AdapterInv st :=
  reachable_induction
    (P := fun _ s => AdapterInv s)
    (fun _ _ _ hi => adapterInv_init hi)
    (fun _ _ _ _ hP hst => adapterInv_step hP hst) th st hr

theorem inv_atomic_ogs_projection_holds : holds% inv_atomic_ogs_projection := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  refine ⟨⟨⟨⟨⟨h.revNonneg, h.manEqRev⟩, ?_⟩, ?_⟩, ?_⟩, ?_⟩
  · intro e he; have h0 := h.entitiesOk e he
    exact ⟨⟨⟨h0.1, h0.2.1⟩, h0.2.2.1⟩, h0.2.2.2⟩
  · intro n hn; have h0 := h.ogsNodesOk n hn
    exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · intro e he; have h0 := h.edgesOk e he
    exact ⟨⟨⟨⟨⟨⟨h0.1, h0.2.1⟩, h0.2.2.1⟩, h0.2.2.2.1⟩, h0.2.2.2.2.1⟩, h0.2.2.2.2.2.1⟩,
      h0.2.2.2.2.2.2⟩
  · intro oe hoe; have h0 := h.ogsEdgesOk oe hoe
    exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩

theorem inv_op_log_append_only_holds : holds% inv_op_log_append_only := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  refine ⟨⟨⟨⟨⟨h.opLogLenLe, h.opLogPrefix⟩, ?_⟩, h.renLenLe⟩, h.renPrefix⟩, ?_⟩
  · intro i hi; have h0 := h.opLogEntries i hi
    exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · exact h.renEntries

theorem inv_evidence_events_append_only_holds : holds% inv_evidence_events_append_only := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  refine ⟨⟨h.evLenLe, h.evPrefix⟩, ?_⟩
  intro i hi; have h0 := h.evEntries i hi
  exact ⟨⟨⟨h0.1, h0.2.1⟩, h0.2.2.1⟩, h0.2.2.2⟩

theorem inv_candidate_lifecycle_no_resurrection_holds :
    holds% inv_candidate_lifecycle_no_resurrection := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  intro cid hcid
  have h0 := h.candOk cid hcid
  refine ⟨⟨⟨⟨h0.1, h0.2.1⟩, h0.2.2.1⟩, h0.2.2.2.1⟩, ?_⟩
  intro hne; have hc := h0.2.2.2.2 hne
  exact ⟨⟨⟨hc.1, hc.2.1⟩, hc.2.2.1⟩, hc.2.2.2⟩

theorem inv_no_unqualified_proves_holds : holds% inv_no_unqualified_proves := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  exact ⟨⟨h.edgesRelValid, h.ogsEdgesRelValid⟩, h.kgEdgesRelValid⟩

theorem inv_provenance_isolation_holds : holds% inv_provenance_isolation := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  refine ⟨⟨⟨⟨⟨?_, ?_⟩, ?_⟩, ?_⟩, ?_⟩, ?_⟩
  · intro e he; have h0 := h.entitiesIso e he; exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · intro n hn; have h0 := h.ogsNodesIso n hn; exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · intro e he; have h0 := h.edgesIso e he; exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · intro oe hoe; have h0 := h.ogsEdgesIso oe hoe; exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · intro kn hkn; have h0 := h.kgNodesIso kn hkn; exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩
  · intro ke hke; have h0 := h.kgEdgesIso ke hke; exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩

theorem inv_stale_kg_fail_open_holds : holds% inv_stale_kg_fail_open := by
  intro th st hr
  have h := adapterInv_reachable th st hr
  refine ⟨⟨⟨⟨⟨h.kgSnapsOk, h.lqManLo⟩, h.lqManHi⟩, h.lqServed⟩, ?_⟩, ?_⟩
  · intro hu; have h0 := h.lqUsedKg hu
    exact ⟨⟨⟨h0.1, h0.2.1⟩, h0.2.2.1⟩, h0.2.2.2⟩
  · intro hd; have h0 := h.lqDegraded hd
    exact ⟨⟨h0.1, h0.2.1⟩, h0.2.2⟩

theorem inv_all_holds : holds% inv_all := by
  intro th st hr
  exact ⟨⟨⟨⟨⟨⟨
    inv_atomic_ogs_projection_holds th st hr,
    inv_op_log_append_only_holds th st hr⟩,
    inv_evidence_events_append_only_holds th st hr⟩,
    inv_candidate_lifecycle_no_resurrection_holds th st hr⟩,
    inv_no_unqualified_proves_holds th st hr⟩,
    inv_provenance_isolation_holds th st hr⟩,
    inv_stale_kg_fail_open_holds th st hr⟩
