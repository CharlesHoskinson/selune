///|
/// Audit Bugfix #1 — WhyML Printer / Precedence Parser & Production SARIF Severity Z3 Kernel.
/// Proves:
///   1. Production `sarif_severity_of_status` (`libs/toolchain/proofs/kernel.mbt:34`)
///      against isolated precedence-immune `.mbtp` predicates.
///   2. Live production hit witness at `(status_code=2, sev=4)`: intended contract
///      rejects `sev=4` (`false`), while RC1's unparenthesized WhyML outer disjunction
///      (`... \/ sev >= 2`) accepts `sev=4` (`true`)!
///   3. Fixed contract accepts valid `(status_code=2, sev=3)` and rejects `sev=4`.
///   4. Minimal 3-leaf witnesses for `A && (B || C)`, `A && (B -> C)`, and
///      right-associativity boundary `(A -> B) -> C`.

///|
/// Exact production `sarif_severity_of_status` from `libs/toolchain/proofs/kernel.mbt:34-50`,
/// verified against isolated atomic `.mbtp` predicates (`sarif_severity_post`).
pub fn sarif_severity_of_status_fixed(status_code : Int) -> Int where {
  proof_ensure: sev => sarif_severity_post(status_code, sev),
} {
  if status_code == 0 || status_code == 1 {
    1
  } else if status_code == 2 ||
    status_code == 3 ||
    status_code == 4 ||
    status_code == 9 {
    3
  } else {
    2
  }
}

///|
/// Live production witness (`libs/toolchain/proofs/kernel.mbt:34` vs
/// `pkg_9_hoskinson_18_agentic_utoolchain_6_proofs.mlw:30-60`):
/// At `status_code = 2, sev = 4`, the intended MoonBit contract is FALSE (`sev <= 3` fails),
/// yet the buggy emitted WhyML (`... /\ (sc==0 \/ sc==1) \/ sev >= 2`) evaluates to TRUE!
pub fn sarif_buggy_accepts_sev4_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let sc = 2
  let sev = 4
  let p0 = 0 <= sev
  let p1 = sev <= 3
  let p23 = sc != 0 && sc != 1
  let p4 = sev == 1
  let p56 = sc == 0 || sc == 1
  let p7 = sev >= 2
  let intended = p0 && p1 && (p23 || p4) && (p56 || p7)
  let buggy_whyml = (p0 && p1 && (p23 || p4) && p56) || p7
  !intended && buggy_whyml
}

///|
/// Proves fixed `sarif_severity_of_status` returns `3` for `status_code = 2`
/// (accepted by intended contract) and intended contract rejects `sev = 4`.
pub fn sarif_fixed_accepts_3_rejects_4() -> Bool where {
  proof_ensure: res => res == true,
} {
  let sc = 2
  let sev_ok = sarif_severity_of_status_fixed(sc)
  let sev_bad = 4
  let ok_holds = 0 <= sev_ok &&
    sev_ok <= 3 &&
    ((sc != 0 && sc != 1) || sev_ok == 1) &&
    ((sc == 0 || sc == 1) || sev_ok >= 2)
  let bad_holds = 0 <= sev_bad &&
    sev_bad <= 3 &&
    ((sc != 0 && sc != 1) || sev_bad == 1) &&
    ((sc == 0 || sc == 1) || sev_bad >= 2)
  sev_ok == 3 && ok_holds && !bad_holds
}

///|
/// Witness for `A && (B || C)` -> unparenthesized `A /\ B \/ C` = `(A /\ B) \/ C`.
pub fn whyml_and_or_bug_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let a = false
  let b = false
  let c = true
  let moon_val = a && (b || c)
  let buggy_why = (a && b) || c
  !moon_val && buggy_why
}

///|
/// Witness for `A && (B -> C)` -> unparenthesized `A /\ B -> C` = `(A /\ B) -> C`.
pub fn whyml_and_imp_bug_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let a = false
  let b = false
  let c = false
  let moon_val = a && (!b || c)
  let buggy_why = !(a && b) || c
  !moon_val && buggy_why
}

///|
/// Witness for right-associative implication boundary `(A -> B) -> C`
/// emitted without parens as `A -> B -> C` = `A -> (B -> C)`.
pub fn whyml_imp_assoc_bug_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let a = false
  let b = false
  let c = false
  let moon_left = !(!a || b) || c
  let buggy_right = !a || (!b || c)
  !moon_left && buggy_right
}
