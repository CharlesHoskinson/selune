// Formal Quint + Veil 2.0 specification of the MoonBit 1.0 RC1 `moonc-prove`
// WhyML operator-precedence soundness bug discovered live by FFI-10 and FFI-11:
//
// In `moonc v1.0.0-rc1+3c0520448`, lowering right-hand `\/` or `->` inside `/\`
// omits parentheses in generated WhyML:
// 1. `A && (B || C)` -> `A /\ B \/ C`, parsed by Why3 as `(A /\ B) \/ C`.
//    Counterexample: `A = false, B = false, C = true` (MoonBit: false, WhyML: true).
// 2. `A && (B -> C)` -> `A /\ B -> C`, parsed by Why3 as `(A /\ B) -> C`
//    (observed live in `pkg_6_selune_27_formal_ubug_umodels_uproofs.mlw:20-35`).
//    Counterexample: `A = false, B = false, C = false` (MoonBit: false, WhyML: true!).
//
// Both silently WEAKEN postconditions (`proof_ensure`), allowing Why3/Z3 to accept
// invalid implementations or drop postcondition conjuncts for callers (causing
// false timeouts). Fixing `moonc-prove` to always parenthesize `\/` and `->`
// operands inside `/\` restores exact Boolean equivalence across all 16 cases.

module whyml_precedence_base {
  // Fix switch: false = moonc v1.0.0-rc1 unparenthesized WhyML emission
  //             true  = parenthesized `A /\ (B \/ C)` and `A /\ (B -> C)`
  const PARENTHESIZE_RHS: bool

  type FormulaKind =
    | KindUnset
    | KindAndOr      // A && (B || C)  vs  (A /\ B) \/ C
    | KindAndImp     // A && (B -> C)  vs  (A /\ B) -> C

  pure val BOOLS: Set[bool] = Set(false, true)
  pure val KINDS: Set[FormulaKind] = Set(KindAndOr, KindAndImp)

  pure def mbtContract(k: FormulaKind, a: bool, b: bool, c: bool): bool =
    if (k == KindAndOr) {
      a and (b or c)
    } else {
      a and (not(b) or c)
    }

  // WhyML parse semantics: `/\` binds tighter than both `\/` and `->`
  pure def whymlEmitted(k: FormulaKind, a: bool, b: bool, c: bool): bool =
    if (PARENTHESIZE_RHS) {
      mbtContract(k, a, b, c)
    } else if (k == KindAndOr) {
      // Unparenthesized `A /\ B \/ C` parses as `(A /\ B) \/ C`
      (a and b) or c
    } else {
      // Unparenthesized `A /\ B -> C` parses as `(A /\ B) -> C`
      not(a and b) or c
    }

  var kind: FormulaKind
  var valA: bool
  var valB: bool
  var valC: bool
  var checked: bool
  var mbtHolds: bool
  var whymlHolds: bool
  var unsoundAcceptanceCount: int

  action init: bool = all {
    kind' = KindUnset,
    valA' = false,
    valB' = false,
    valC' = false,
    checked' = false,
    mbtHolds' = false,
    whymlHolds' = false,
    unsoundAcceptanceCount' = 0,
  }

  action evaluateContract(k: FormulaKind, a: bool, b: bool, c: bool): bool = {
    val mbtOk = mbtContract(k, a, b, c)
    val whyOk = whymlEmitted(k, a, b, c)
    val unsound = whyOk and not(mbtOk)
    all {
      kind' = k,
      valA' = a,
      valB' = b,
      valC' = c,
      checked' = true,
      mbtHolds' = mbtOk,
      whymlHolds' = whyOk,
      unsoundAcceptanceCount' =
        if (unsound) unsoundAcceptanceCount + 1 else unsoundAcceptanceCount,
    }
  }

  action step: bool = {
    nondet k = KINDS.oneOf()
    nondet a = BOOLS.oneOf()
    nondet b = BOOLS.oneOf()
    nondet c = BOOLS.oneOf()
    evaluateContract(k, a, b, c)
  }

  // Lowering soundness across both `&&`/`||` and `&&`/`->`
  val inv_whyml_sound: bool =
    unsoundAcceptanceCount == 0 and (checked implies (whymlHolds == mbtHolds))

  // Targeted per-kind invariants for capturing minimal counterexamples
  val inv_and_or_sound: bool =
    (checked and kind == KindAndOr) implies (whymlHolds == mbtHolds)

  val inv_and_imp_sound: bool =
    (checked and kind == KindAndImp) implies (whymlHolds == mbtHolds)
}

module buggy_whyml_codegen {
  import whyml_precedence_base(PARENTHESIZE_RHS = false).*
}

module fixed_whyml_codegen {
  import whyml_precedence_base(PARENTHESIZE_RHS = true).*
}
