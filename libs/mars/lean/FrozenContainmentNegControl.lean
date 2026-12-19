/-
  Standalone axiom-hygiene and negative-control counterexample check for
  `libs/mars/lean/FrozenContainmentProofs.lean` (`Q14-19`, `Q14-20`,
  `Q14-21`, `Q14-22`, `W2-11`, `W2-12`).
-/
import FrozenContainmentProofs

namespace FrozenContainmentNegControl

open FrozenContainmentProofs

/-- Negative control 1 (Q14-19 / W2-12): Silverfire obligation ledger omitting
    versioned TrustCatalog import is REJECTED by default (`explicitStrict = false`). -/
theorem neg_silverfire_missing_import_rejected_by_default :
    checkLedgerTrustCatalog true false false false false false 0 = false :=
  rfl

/-- Negative control 2 (Q14-19 / W2-12): Silverfire obligation ledger with wrong
    TrustCatalog sha256 digest is REJECTED by default (`explicitStrict = false`). -/
theorem neg_silverfire_wrong_digest_rejected_by_default :
    checkLedgerTrustCatalog true false false true true false 0 = false :=
  rfl

/-- Negative control 3 (Q14-19 / W2-12): `--legacy-trust-catalog` opt-out is
    strictly REFUSED on Silverfire obligation ledgers. -/
theorem neg_silverfire_legacy_opt_out_refused :
    checkLedgerTrustCatalog true false true true true true 0 = false :=
  rfl

/-- Negative control 4 (Q14-20 / W2-12): Silverfire obligation ledger pasting an
    inline `trust` block is REJECTED by default even WITH a valid external import. -/
theorem neg_silverfire_inline_trust_rejected_by_default :
    checkLedgerTrustCatalog true false false true true true 1 = false :=
  rfl

/-- Negative control 5 (Q14-21): A 3-case obligation row with verified proofs for
    2 cases (`named 1`, `named 2`) leaves `named 3` uncovered and marks the row incomplete. -/
theorem neg_three_cases_two_covered_incomplete :
    let cases := [CaseToken.named 1, CaseToken.named 2, CaseToken.named 3]
    let decls : List DeclaredCaseProof := [
      { rowId := 3, proofTarget := 10, namedCases := [CaseToken.named 1] },
      { rowId := 3, proofTarget := 20, namedCases := [CaseToken.named 2] }
    ]
    let evs : List VerifiedCaseEvidence := [
      { rowId := 3, proofTarget := 10, namedCases := [CaseToken.named 1], verdictProved := true },
      { rowId := 3, proofTarget := 20, namedCases := [CaseToken.named 2], verdictProved := true }
    ]
    listLen (coveredCasesOf cases evs decls 3) = 2 ∧
    uncoveredCasesOf cases evs decls 3 = [CaseToken.named 3] ∧
    rowCoverageComplete cases evs decls 3 = false :=
  ⟨rfl, rfl, rfl⟩

/-- Negative control 6 (Q14-21 / Q14-22 / W2-11): Audited proof `10` naming
    `named 1` on `row 1` MUST NOT credit unverified proof `20` naming `named 2`
    on the SAME row `1`; `named 2` MUST remain open! -/
theorem neg_w211_same_row_cross_proof_borrowing_refused :
    let cases := [CaseToken.named 1, CaseToken.named 2]
    let decls : List DeclaredCaseProof := [
      { rowId := 1, proofTarget := 10, namedCases := [CaseToken.named 1] },
      { rowId := 1, proofTarget := 20, namedCases := [CaseToken.named 2] }
    ]
    let evs : List VerifiedCaseEvidence := [
      { rowId := 1, proofTarget := 10, namedCases := [CaseToken.named 1], verdictProved := true }
    ]
    isCaseCovered evs decls 1 (CaseToken.named 1) = true ∧
    isCaseCovered evs decls 1 (CaseToken.named 2) = false ∧
    uncoveredCasesOf cases evs decls 1 = [CaseToken.named 2] ∧
    rowCoverageComplete cases evs decls 1 = false :=
  ⟨rfl, rfl, rfl, rfl⟩

/-- Negative control 7 (Q14-22 / W2-11): Proof `10` verified on `row 1` and
    reused by name on `row 2` without verified evidence bound to `row 2` MUST NOT
    credit any case on `row 2`! -/
theorem neg_w211_cross_row_proof_borrowing_refused :
    let decls : List DeclaredCaseProof := [
      { rowId := 1, proofTarget := 10, namedCases := [CaseToken.named 1] },
      { rowId := 2, proofTarget := 10, namedCases := [CaseToken.named 9] }
    ]
    let evs : List VerifiedCaseEvidence := [
      { rowId := 1, proofTarget := 10, namedCases := [CaseToken.named 1, CaseToken.named 9], verdictProved := true }
    ]
    isCaseCovered evs decls 1 (CaseToken.named 1) = true ∧
    isCaseCovered evs decls 2 (CaseToken.named 9) = false ∧
    rowCoverageComplete [CaseToken.named 9] evs decls 2 = false :=
  ⟨rfl, rfl, rfl⟩

/-- Negative control 8 (Q14-22 / W2-11): Wildcard tokens (`*`, `all`/`ALL`) NEVER
    receive coverage credit even when present in both declaration and evidence. -/
theorem neg_w211_wildcard_case_rejected :
    let decls : List DeclaredCaseProof := [
      { rowId := 5, proofTarget := 30, namedCases := [CaseToken.wildcardStar, CaseToken.wildcardAll] }
    ]
    let evs : List VerifiedCaseEvidence := [
      { rowId := 5, proofTarget := 30, namedCases := [CaseToken.wildcardStar, CaseToken.wildcardAll], verdictProved := true }
    ]
    isCaseCovered evs decls 5 CaseToken.wildcardStar = false ∧
    isCaseCovered evs decls 5 CaseToken.wildcardAll = false :=
  ⟨rfl, rfl⟩

#print axioms FrozenContainmentProofs.ledgerImportsVersionedTrustCatalog
#print axioms FrozenContainmentProofs.checkerRejectsInlineTrustCatalog
#print axioms FrozenContainmentProofs.checkerComputesPerCaseCoverage
#print axioms FrozenContainmentProofs.coveringProofNamedCasesOnly

end FrozenContainmentNegControl
