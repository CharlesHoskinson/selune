/-
  Standalone axiom-hygiene and negative-control counterexample check for
  `libs/formal_bridge/lean/FormalBridgeProofs.lean` (`Q04-02`, `Q04-03`,
  `Q04-06`, `Q04-07`, `Q04-08`).
-/
import FormalBridgeProofs

namespace FormalBridgeNegControl

/-- Negative control 1 (Q04-02): a broken unclamped manifest rule (`max` instead of `min`)
    allows a claimed level above `pluginMax`. -/
theorem neg_unclamped_plugin_manifest_counterexample :
    ∃ pluginMax coreCap : Nat,
      pluginMax ≤ 3 ∧ coreCap ≤ 3 ∧ max pluginMax coreCap > pluginMax :=
  ⟨1, 3, by omega, by omega, by omega⟩

/-- Negative control 2a (Q04-03 / W2-01): a CBMC plugin supporting exhaustive mode
    that runs in bounded mode (`planMode = 2`, `hasExhFields = false`) is capped at L1 (1),
    NOT L2 (2); substituting static capability bit fails to cap L2. -/
theorem neg_bounded_cbmc_capped_at_l1 :
    FormalBridgeProofs.effectiveRunCap 2 2 2 false false false false 2 2 = 1 ∧
    ¬ (2 ≤ FormalBridgeProofs.effectiveRunCap 2 2 2 false false false false 2 2) := by
  decide

/-- Negative control 2b (Q04-03 / W2-01): a Lean plugin submitting L3 without
    strict axiom audit OR with empty audited goals is capped at L0 (0), NOT L3 (3). -/
theorem neg_unaudited_lean_capped_at_l0 :
    FormalBridgeProofs.effectiveRunCap 5 3 3 false false true false 3 3 = 0 ∧
    FormalBridgeProofs.effectiveRunCap 5 3 3 false true false false 3 3 = 0 := by
  decide

/-- Negative control 3 (Q04-06): a Gate with `isNeedsRun = true` rejects even when
    every other field looks clean and passing. -/
theorem neg_needs_run_rejected_by_gate :
    FormalBridgeProofs.gateCheckPasses true true 0 0 0 true true true 0 0 0 0 = false := by
  decide

/-- Negative control 4 (Q04-07): a backend-role invocation emitting a `gate` (1)
    or `run-open` (2) receipt is strictly refused. -/
theorem neg_backend_gate_receipt_refused :
    FormalBridgeProofs.backendReceiptKindAllowed 1 0 = false ∧
    FormalBridgeProofs.backendReceiptKindAllowed 2 0 = false ∧
    FormalBridgeProofs.gateCheckPasses true false 1 0 0 true true true 0 0 0 0 = false := by
  decide

/-- Negative control 5 (Q04-08 / W2-02): a dirty request (`reqDirtyCount = 1`)
    paired with clean receipt metadata (`recDirtyCount = 0`, `recDirtyPaths = 0`)
    is strictly refused by the release Gate. -/
theorem neg_dirty_request_with_clean_receipt_refused :
    FormalBridgeProofs.releaseGateCleanTree 1 0 0 0 = false ∧
    FormalBridgeProofs.gateCheckPasses true false 0 0 0 true true true 1 0 0 0 = false := by
  decide

#print axioms FormalBridgeProofs.pluginManifestMaxLevel
#print axioms FormalBridgeProofs.coreClampPluginMaxLevel
#print axioms FormalBridgeProofs.gateRejectNeedsRun
#print axioms FormalBridgeProofs.backendNoGateReceipt
#print axioms FormalBridgeProofs.releaseGateRejectDirtyTree

end FormalBridgeNegControl
