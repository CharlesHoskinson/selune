/-
  Standalone axiom-hygiene and negative-control counterexample check for
  `libs/mars/lean/DomainPacksProofs.lean` (`Q10-02`, `Q10-03`, `Q10-04`,
  `Q10-05`, `Q10-10`, `W2-15`).
-/
import DomainPacksProofs

namespace DomainPacksNegControl

open DomainPacksProofs

private def coreBackends : List RegisteredBackend :=
  [ { backendId := 1, coreCap := .l3 }  -- Lean
  , { backendId := 2, coreCap := .l2 }  -- MoonProve / exhaustive SMT
  , { backendId := 3, coreCap := .l1 }  -- Quint / bounded SMT
  , { backendId := 4, coreCap := .l0 }  -- UnitTest / Dudect
  ]

/-- Negative control 1 (Q10-02): evidence kind targeting an unregistered core Backend (`99`)
    is strictly REJECTED by the pack loader. -/
theorem neg_q10_02_unregistered_backend_rejected :
    let pack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := [{ kindId := 100, backendId := 99, declaredLevel := .l1 }]
      , gates := []
      , extFields := []
      }
    validateDomainPack coreBackends pack = false :=
  rfl

/-- Negative control 2 (Q10-03): domain pack declaring an `L3` evidence kind is strictly
    REJECTED even when referencing the `L3`-capped core `Lean` Backend (`backendId := 1`). -/
theorem neg_q10_03_pack_l3_evidence_kind_rejected_even_on_l3_backend :
    let pack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := [{ kindId := 101, backendId := 1, declaredLevel := .l3 }]
      , gates := []
      , extFields := []
      }
    validateDomainPack coreBackends pack = false :=
  rfl

/-- Positive companion control (Q10-03): domain pack declaring an `L2` evidence kind on an
    `L2` core Backend is ACCEPTED without raising an L3 violation. -/
theorem neg_q10_03_pack_l2_evidence_kind_accepted :
    let pack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := [{ kindId := 102, backendId := 2, declaredLevel := .l2 }]
      , gates := []
      , extFields := []
      }
    validateDomainPack coreBackends pack = true :=
  rfl

/-- Negative control 3 (Q10-04): domain pack attempting to raise an `L1` core Backend cap
    (`backendId := 3`) to `L2` is strictly REJECTED. -/
theorem neg_q10_04_backend_cap_raise_rejected :
    let pack : DomainPack :=
      { capOverrides := [{ backendId := 3, requestedCap := .l2 }]
      , evidenceKinds := []
      , gates := []
      , extFields := []
      }
    validateDomainPack coreBackends pack = false :=
  rfl

/-- Positive companion control (Q10-04): domain pack lowering an `L2` core Backend cap
    (`backendId := 2`) to `L1` is ACCEPTED. -/
theorem neg_q10_04_backend_cap_lower_accepted :
    let pack : DomainPack :=
      { capOverrides := [{ backendId := 2, requestedCap := .l1 }]
      , evidenceKinds := []
      , gates := []
      , extFields := []
      }
    validateDomainPack coreBackends pack = true :=
  rfl

/-- Negative control 4 (Q10-05): gate setting `latticeFloor = L2` on an `L1` core Backend
    (`backendId := 3`) is strictly REJECTED. -/
theorem neg_q10_05_floor_above_core_cap_rejected :
    let pack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := []
      , gates := [{ gateId := 1, backendId := 3, latticeFloor := .l2 }]
      , extFields := []
      }
    validateDomainPack coreBackends pack = false :=
  rfl

/-- Negative control 5 (Q10-05): gate setting `latticeFloor = L2` on an `L2` Backend whose
    pack cap override lowered effective cap to `L1` is strictly REJECTED. -/
theorem neg_q10_05_floor_above_lowered_override_cap_rejected :
    let pack : DomainPack :=
      { capOverrides := [{ backendId := 2, requestedCap := .l1 }]
      , evidenceKinds := []
      , gates := [{ gateId := 2, backendId := 2, latticeFloor := .l2 }]
      , extFields := []
      }
    validateDomainPack coreBackends pack = false :=
  rfl

/-- Positive companion control (Q10-05): gate setting `latticeFloor = L1` on an `L2` core
    Backend is ACCEPTED. -/
theorem neg_q10_05_floor_within_cap_accepted :
    let pack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := []
      , gates := [{ gateId := 3, backendId := 2, latticeFloor := .l1 }]
      , extFields := []
      }
    validateDomainPack coreBackends pack = true :=
  rfl

/-- Negative control 6 (Q10-10): unregistered `x-custom.flag` (`fid := 999`) absent from
    core grammar and loaded packs is strictly REJECTED. -/
theorem neg_q10_10_unregistered_ext_field_rejected :
    let coreFields := [1, 2, 3]
    let cryptoPack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := []
      , gates := []
      , extFields := [{ fieldId := 11, hasValidType := true, hasValidEffect := true }]
      }
    checkExtFieldAdmissible coreFields [cryptoPack] 999 = false :=
  rfl

/-- Negative control 7 (Q10-09 / Q10-10): pack extension field missing valid `type` or
    `checking_effect` is strictly REJECTED. -/
theorem neg_q10_10_incomplete_pack_ext_field_rejected :
    let coreFields := [1, 2, 3]
    let brokenPack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := []
      , gates := []
      , extFields :=
          [ { fieldId := 42, hasValidType := true, hasValidEffect := false }
          , { fieldId := 43, hasValidType := false, hasValidEffect := true }
          ]
      }
    checkExtFieldAdmissible coreFields [brokenPack] 42 = false ∧
    checkExtFieldAdmissible coreFields [brokenPack] 43 = false :=
  ⟨rfl, rfl⟩

/-- Positive companion control (Q10-10 / Q10-11): core field (`1`) and registered crypto pack
    field (`11`, `x-ecdsa.assumption`) are ACCEPTED. -/
theorem neg_q10_10_core_and_pack_registered_fields_accepted :
    let coreFields := [1, 2, 3]
    let cryptoPack : DomainPack :=
      { capOverrides := []
      , evidenceKinds := []
      , gates := []
      , extFields := [{ fieldId := 11, hasValidType := true, hasValidEffect := true }]
      }
    checkExtFieldAdmissible coreFields [cryptoPack] 1 = true ∧
    checkExtFieldAdmissible coreFields [cryptoPack] 11 = true :=
  ⟨rfl, rfl⟩

#print axioms DomainPacksProofs.packLoaderMapEvidenceKind
#print axioms DomainPacksProofs.packLoaderRejectL3EvidenceKind
#print axioms DomainPacksProofs.packLoaderRejectBackendCapRaise
#print axioms DomainPacksProofs.packLoaderRejectFloorAboveCap
#print axioms DomainPacksProofs.marsCheckerRejectUnregisteredExtField

end DomainPacksNegControl
