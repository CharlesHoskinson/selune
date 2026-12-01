///|
/// Live Engine 1: General-Purpose Lean 4 Kernel & `bv_decide` Bitvector Framework
/// with mandatory `#print axioms` audit (`SOL-09`).
///
/// - Positive `L3` obligations use pure Lean 4 kernel proofs (`rcases`/`simp`/`omega`)
///   audited via `#print axioms` to depend ONLY on `{propext, Classical.choice, Quot.sound}`.
/// - Proofs relying on `bv_decide` (`_native.bv_decide.ax_*` / `Lean.ofReduceBool`)
///   are automatically capped at `L2` (never upgraded to `L3`).
/// - Proofs containing `sorryAx`, missing `#print axioms`, or untrusted custom
///   axioms fail closed as `Refuted`.

///|
#derive(Eq, Debug)
pub(all) struct BvParam {
  name : String
  width : Int
}

///|
#derive(Eq, Debug)
pub(all) struct BvLetBinding {
  name : String
  width : Int
  expr : String
}

///|
#derive(Eq, Debug)
pub(all) struct BvObligation {
  obligation_id : String
  theorem_name : String
  property_kind : String
  target_path : String
  params : Array[BvParam]
  hypotheses : Array[(String, String)]
  bindings : Array[BvLetBinding]
  goal : String
  preamble : String
  proof_script : String
  uses_bv_decide : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct LeanAxiomAudit {
  theorem_name : String
  found : Bool
  axioms : Array[String]
  has_sorry : Bool
  has_native_bv_axiom : Bool
  has_untrusted_custom_axiom : Bool
  summary : String
}

///|
pub fn LeanAxiomAudit::is_kernel_only_l3(self : LeanAxiomAudit) -> Bool {
  self.found &&
  !self.has_sorry &&
  !self.has_native_bv_axiom &&
  !self.has_untrusted_custom_axiom
}

///|
fn is_standard_lean_axiom(ax : String) -> Bool {
  ax == "propext" || ax == "Classical.choice" || ax == "Quot.sound"
}

///|
fn is_native_bv_axiom(ax : String) -> Bool {
  str_contains(ax, "._native.bv_decide.ax_") ||
  ax == "Lean.ofReduceBool" ||
  ax == "Lean.trustCompiler"
}

///|
fn normalize_axiom_list_whitespace(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  let mut prev_space = false
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 10 || cu == 13 || cu == 9 || cu == 32 {
      if !prev_space {
        sb.write_char(' ')
        prev_space = true
      }
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
      prev_space = false
    }
  }
  trim_ascii(sb.to_string())
}

///|
/// Parse Lean 4 `#print axioms <theorem_name>` stdout output (supporting both
/// single-line and 80-column wrapped `[...]` lists) and classify axioms.
/// Strictly fail-closed when `#print axioms` output is missing, contains `sorryAx`,
/// or introduces untrusted custom axioms.
pub fn parse_lean_axioms(stdout : String, theorem_name : String) -> LeanAxiomAudit {
  let no_ax_marker = "'\{theorem_name}' does not depend on any axioms"
  if str_contains(stdout, no_ax_marker) {
    return {
      theorem_name,
      found: true,
      axioms: [],
      has_sorry: false,
      has_native_bv_axiom: false,
      has_untrusted_custom_axiom: false,
      summary: "kernel-only: []",
    }
  }
  let dep_marker = "'\{theorem_name}' depends on axioms: ["
  let pos = find_substring_from(stdout, dep_marker, 0)
  if pos >= 0 {
    let list_start = pos + dep_marker.length()
    let list_end = find_substring_from(stdout, "]", list_start)
    if list_end >= list_start {
      let raw_list = normalize_axiom_list_whitespace(
        substr_range(stdout, list_start, list_end),
      )
      let parts = split_top_level_commas(raw_list)
      let axioms : Array[String] = []
      let mut has_sorry = false
      let mut has_native = false
      let mut has_custom = false
      for j = 0; j < parts.length(); j = j + 1 {
        let ax = trim_ascii(parts[j])
        if ax.length() == 0 {
          continue
        }
        axioms.push(ax)
        if ax == "sorryAx" {
          has_sorry = true
        } else if is_standard_lean_axiom(ax) {
          ()
        } else if is_native_bv_axiom(ax) {
          has_native = true
        } else {
          has_custom = true
        }
      }
      let tag = if has_sorry {
        "rejected(sorryAx)"
      } else if has_custom {
        "rejected(custom-axiom)"
      } else if has_native {
        "native-bv-L2"
      } else {
        "kernel-only"
      }
      let summary = "\{tag}: [\{raw_list}]"
      return {
        theorem_name,
        found: true,
        axioms,
        has_sorry,
        has_native_bv_axiom: has_native,
        has_untrusted_custom_axiom: has_custom,
        summary,
      }
    }
  }
  {
    theorem_name,
    found: false,
    axioms: [],
    has_sorry: false,
    has_native_bv_axiom: false,
    has_untrusted_custom_axiom: false,
    summary: "missing #print axioms output for \{theorem_name}",
  }
}

///|
fn emit_lean_theorem_into(sb : StringBuilder, ob : BvObligation) -> Unit {
  if ob.preamble.length() > 0 {
    sb.write_string(ob.preamble)
    sb.write_string("\n\n")
  }
  sb.write_string("theorem ")
  sb.write_string(ob.theorem_name)
  for i = 0; i < ob.params.length(); i = i + 1 {
    let p = ob.params[i]
    sb.write_string("\n    (")
    sb.write_string(p.name)
    sb.write_string(" : BitVec ")
    sb.write_string(p.width.to_string())
    sb.write_string(")")
  }
  for i = 0; i < ob.hypotheses.length(); i = i + 1 {
    let (hname, hexpr) = ob.hypotheses[i]
    sb.write_string("\n    (")
    sb.write_string(hname)
    sb.write_string(" : ")
    sb.write_string(hexpr)
    sb.write_string(")")
  }
  sb.write_string(" :\n")
  for i = 0; i < ob.bindings.length(); i = i + 1 {
    let b = ob.bindings[i]
    sb.write_string("    let ")
    sb.write_string(b.name)
    sb.write_string(" : BitVec ")
    sb.write_string(b.width.to_string())
    sb.write_string(" := ")
    sb.write_string(b.expr)
    sb.write_string("\n")
  }
  sb.write_string("    ")
  sb.write_string(ob.goal)
  sb.write_string(" := by\n")
  let tactic = if ob.proof_script.length() > 0 {
    ob.proof_script
  } else {
    "  bv_decide"
  }
  sb.write_string(tactic)
  sb.write_string("\n\n#print axioms ")
  sb.write_string(ob.theorem_name)
  sb.write_string("\n")
}

///|
/// Emit a self-contained Lean 4 source file with `#print axioms <decl>` appended.
pub fn emit_lean_bv_file(ob : BvObligation) -> String {
  let sb = StringBuilder(capacity=1024)
  if ob.uses_bv_decide {
    sb.write_string("import Std.Tactic.BVDecide\n\n")
  }
  emit_lean_theorem_into(sb, ob)
  sb.to_string()
}

///|
/// Emit a multi-theorem Lean 4 verification suite file with `#print axioms` per theorem.
pub fn emit_lean_bv_suite(obligations : Array[BvObligation]) -> String {
  let sb = StringBuilder(capacity=2048)
  let mut need_bv = false
  for i = 0; i < obligations.length(); i = i + 1 {
    if obligations[i].uses_bv_decide {
      need_bv = true
      break
    }
  }
  if need_bv {
    sb.write_string("import Std.Tactic.BVDecide\n")
  }
  for i = 0; i < obligations.length(); i = i + 1 {
    sb.write_string("\n")
    emit_lean_theorem_into(sb, obligations[i])
  }
  sb.to_string()
}

///|
fn kernel_ct_select_proof(ws : String) -> String {
  "  rcases hc with rfl | rfl\n" +
  "  · simp\n" +
  "  · change if_false ^^^ ((0#\{ws} - 1#\{ws}) &&& (if_true ^^^ if_false)) =\n" +
  "      (if 1#\{ws} = 1#\{ws} then if_true else if_false)\n" +
  "    have hmask : (0#\{ws} - 1#\{ws}) = BitVec.allOnes \{ws} := by decide\n" +
  "    rw [hmask, BitVec.allOnes_and, BitVec.xor_comm if_true if_false, ← BitVec.xor_assoc,\n" +
  "      BitVec.xor_self, BitVec.zero_xor]\n" +
  "    simp"
}

///|
/// General-purpose branchless constant-time select obligation generator for any
/// unsigned bit width `W` (32, 64, 128, 256) using a pure kernel proof (zero
/// native axioms -> eligible for L3).
pub fn make_ct_select_bv_obligation(
  width : Int,
  obligation_id : String,
  target_path : String,
) -> BvObligation {
  let w = if width > 0 { width } else { 64 }
  let ws = w.to_string()
  {
    obligation_id,
    theorem_name: "ct_select_bv\{ws}_sound",
    property_kind: "bv_functional_soundness",
    target_path,
    params: [
      { name: "c", width: w },
      { name: "if_true", width: w },
      { name: "if_false", width: w },
    ],
    hypotheses: [("hc", "c = 0#\{ws} ∨ c = 1#\{ws}")],
    bindings: [
      { name: "mask", width: w, expr: "0#\{ws} - c" },
      { name: "res", width: w, expr: "if_false ^^^ (mask &&& (if_true ^^^ if_false))" },
    ],
    goal: "res = (if c = 1#\{ws} then if_true else if_false)",
    preamble: "",
    proof_script: kernel_ct_select_proof(ws),
    uses_bv_decide: false,
  }
}

///|
/// General-purpose unsigned addition with 1-bit carry-in / carry-out exactness
/// obligation for any bit width `W` (uses `bv_decide` -> capped at L2 when
/// `_native.bv_decide.ax_*` appears).
pub fn make_add_carry_bv_obligation(
  width : Int,
  obligation_id : String,
  target_path : String,
) -> BvObligation {
  let w = if width > 0 { width } else { 64 }
  let ws = w.to_string()
  let ext = w + 2
  let exts = ext.to_string()
  {
    obligation_id,
    theorem_name: "add_carry_bv\{ws}_exact",
    property_kind: "bv_carry_bound",
    target_path,
    params: [
      { name: "a", width: w },
      { name: "b", width: w },
      { name: "cin", width: w },
    ],
    hypotheses: [("hcin", "cin = 0#\{ws} ∨ cin = 1#\{ws}")],
    bindings: [
      { name: "wide_sum", width: ext, expr: "(0#2 ++ a) + (0#2 ++ b) + (0#2 ++ cin)" },
      { name: "val", width: w, expr: "wide_sum.extractLsb' 0 \{ws}" },
      { name: "carry", width: 2, expr: "wide_sum.extractLsb' \{ws} 2" },
    ],
    goal: "(wide_sum = (0#2 ++ val) + ((0#\{ws} ++ carry) <<< \{ws})) ∧ (wide_sum < (2#\{exts} <<< \{ws}))",
    preamble: "",
    proof_script: "  bv_decide",
    uses_bv_decide: true,
  }
}

///|
/// Silverfire dogfood obligation 1: pure-kernel `ct_select_u64` theorem checked
/// on disk at `libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean`.
pub fn silverfire_ct_select_u64_obligation() -> BvObligation {
  {
    obligation_id: "SF-BV-CT-SELECT-U64",
    theorem_name: "silverfire_ct_select_u64_sound",
    property_kind: "bv_functional_soundness",
    target_path: "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean",
    params: [
      { name: "c", width: 64 },
      { name: "if_true", width: 64 },
      { name: "if_false", width: 64 },
    ],
    hypotheses: [("hc", "c = 0#64 ∨ c = 1#64")],
    bindings: [
      { name: "mask", width: 64, expr: "0#64 - c" },
      { name: "res", width: 64, expr: "if_false ^^^ (mask &&& (if_true ^^^ if_false))" },
    ],
    goal: "res = (if c = 1#64 then if_true else if_false)",
    preamble: "",
    proof_script: kernel_ct_select_proof("64"),
    uses_bv_decide: false,
  }
}

///|
/// Silverfire dogfood obligation 2: pure-kernel `adc_u64` split-limb carry
/// exactness theorem at `libs/formal_bridge/fixtures/lean/silverfire_adc_u64.lean`.
pub fn silverfire_adc_u64_obligation() -> BvObligation {
  let preamble =
    #|private theorem nat_shl_or_eq_add (x y k : Nat) (hy : y < 2 ^ k) :
    #|    (x <<< k) ||| y = (x <<< k) + y := by
    #|  induction k generalizing y with
    #|  | zero =>
    #|    have hy0 : y = 0 := by omega
    #|    simp [hy0]
    #|  | succ k ih =>
    #|    have hy' : y / 2 < 2 ^ k := by omega
    #|    have hstep := ih (y / 2) hy'
    #|    have hdiv : ((x <<< (k + 1)) ||| y) / 2 = (x <<< k) ||| (y / 2) := by
    #|      apply Nat.eq_of_testBit_eq
    #|      intro i
    #|      simp only [Nat.testBit_div_two, Nat.testBit_or, Nat.testBit_shiftLeft]
    #|      by_cases h : k ≤ i
    #|      · have h1 : k + 1 ≤ i + 1 := by omega
    #|        have h2 : i + 1 - (k + 1) = i - k := by omega
    #|        simp [h, h1, h2]
    #|      · have h1 : ¬ (k + 1 ≤ i + 1) := by omega
    #|        simp [h, h1]
    #|    have hmod : ((x <<< (k + 1)) ||| y) % 2 = y % 2 := by
    #|      have h0 : ((x <<< (k + 1)) ||| y).testBit 0 = y.testBit 0 := by simp
    #|      simp only [Nat.testBit_zero, decide_eq_decide] at h0
    #|      omega
    #|    have hsh : x <<< (k + 1) = 2 * (x <<< k) := by
    #|      rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq, Nat.pow_succ]
    #|      rw [Nat.mul_comm (2 ^ k) 2, ← Nat.mul_assoc, Nat.mul_comm x 2, Nat.mul_assoc]
    #|    omega
  let proof =
    #|  intro cin mask32 lo_sum hi_sum value carry
    #|  have ha := a.isLt
    #|  have hb := b.isLt
    #|  have hc := carry_in.isLt
    #|  have hcin : cin.toNat = carry_in.toNat % 2 := by
    #|    simp [cin, BitVec.toNat_and]
    #|  have ham : (a &&& mask32).toNat = a.toNat % 2^32 := by
    #|    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod a.toNat 32
    #|  have hbm : (b &&& mask32).toNat = b.toNat % 2^32 := by
    #|    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod b.toNat 32
    #|  have hlo : lo_sum.toNat = a.toNat % 2^32 + b.toNat % 2^32 + carry_in.toNat % 2 := by
    #|    have h1 : lo_sum.toNat = ((a &&& mask32).toNat + (b &&& mask32).toNat + cin.toNat) % 2^64 := by
    #|      simp [lo_sum, BitVec.toNat_add]
    #|    rw [h1, ham, hbm, hcin]; omega
    #|  have hlom : (lo_sum &&& mask32).toNat = lo_sum.toNat % 2^32 := by
    #|    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod lo_sum.toNat 32
    #|  have hhi : hi_sum.toNat = a.toNat / 2^32 + b.toNat / 2^32 + lo_sum.toNat / 2^32 := by
    #|    have h1 : hi_sum.toNat = ((a >>> 32).toNat + (b >>> 32).toNat + (lo_sum >>> 32).toNat) % 2^64 := by
    #|      simp [hi_sum, BitVec.toNat_add]
    #|    simp only [BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow] at h1
    #|    rw [h1]; omega
    #|  have hhim : (hi_sum &&& mask32).toNat = hi_sum.toNat % 2^32 := by
    #|    simpa [mask32, BitVec.toNat_and] using Nat.and_two_pow_sub_one_eq_mod hi_sum.toNat 32
    #|  have hval : value.toNat = (hi_sum.toNat % 2^32) * 2^32 + lo_sum.toNat % 2^32 := by
    #|    have hsh : ((hi_sum &&& mask32) <<< 32).toNat = (hi_sum.toNat % 2^32) <<< 32 := by
    #|      rw [BitVec.toNat_shiftLeft, hhim, Nat.shiftLeft_eq]
    #|      have : (hi_sum.toNat % 2^32) * 2^32 < 2^64 := by omega
    #|      exact Nat.mod_eq_of_lt this
    #|    have hor : value.toNat = ((hi_sum &&& mask32) <<< 32).toNat ||| (lo_sum &&& mask32).toNat :=
    #|      BitVec.toNat_or _ _
    #|    rw [hor, hsh, hlom, nat_shl_or_eq_add _ _ 32 (Nat.mod_lt _ (by decide)), Nat.shiftLeft_eq]
    #|  have hcar : carry.toNat = hi_sum.toNat / 2^32 := by
    #|    simp [carry, BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow]
    #|  have hz : ∀ x : BitVec 64, (0#64 ++ x).toNat = x.toNat := by
    #|    intro x
    #|    rw [BitVec.toNat_append]
    #|    simp
    #|  constructor
    #|  · apply BitVec.eq_of_toNat_eq
    #|    simp only [BitVec.toNat_add, BitVec.toNat_shiftLeft, hz, Nat.shiftLeft_eq]
    #|    rw [hcin, hval, hcar]
    #|    omega
    #|  · by_cases h : carry.toNat = 0
    #|    · left; exact BitVec.eq_of_toNat_eq (by simpa using h)
    #|    · right; exact BitVec.eq_of_toNat_eq (by simp; omega)
  {
    obligation_id: "SF-BV-ADC-U64",
    theorem_name: "silverfire_adc_u64_exact",
    property_kind: "bv_carry_exactness",
    target_path: "libs/formal_bridge/fixtures/lean/silverfire_adc_u64.lean",
    params: [
      { name: "a", width: 64 },
      { name: "b", width: 64 },
      { name: "carry_in", width: 64 },
    ],
    hypotheses: [],
    bindings: [
      { name: "cin", width: 64, expr: "carry_in &&& 1#64" },
      { name: "mask32", width: 64, expr: "0xFFFFFFFF#64" },
      { name: "lo_sum", width: 64, expr: "(a &&& mask32) + (b &&& mask32) + cin" },
      { name: "hi_sum", width: 64, expr: "(a >>> 32) + (b >>> 32) + (lo_sum >>> 32)" },
      { name: "value", width: 64, expr: "((hi_sum &&& mask32) <<< 32) ||| (lo_sum &&& mask32)" },
      { name: "carry", width: 64, expr: "hi_sum >>> 32" },
    ],
    goal: "((0#64 ++ a) + (0#64 ++ b) + (0#64 ++ cin) = (0#64 ++ value) + ((0#64 ++ carry) <<< 64)) ∧ (carry = 0#64 ∨ carry = 1#64)",
    preamble,
    proof_script: proof,
    uses_bv_decide: false,
  }
}

///|
/// Silverfire dogfood obligation 3: pure-kernel `fe9` 29-bit limb product &
/// 9-term sum no-overflow theorem at `libs/formal_bridge/fixtures/lean/silverfire_fe9_limb29.lean`.
pub fn silverfire_fe9_limb_bound_obligation() -> BvObligation {
  let proof =
    #|  intro prod sum9
    #|  have ha' : a.toNat < 2^29 := by simpa [BitVec.lt_def] using ha
    #|  have hb' : b.toNat < 2^29 := by simpa [BitVec.lt_def] using hb
    #|  have hmul : a.toNat * b.toNat < 2^58 := by
    #|    have h1 := Nat.mul_lt_mul_of_lt_of_lt ha' hb'
    #|    simpa using h1
    #|  have hprod : prod.toNat = a.toNat * b.toNat := by
    #|    rw [show prod = a * b from rfl, BitVec.toNat_mul]
    #|    exact Nat.mod_eq_of_lt (by omega)
    #|  have hz : (0#2 ++ prod).toNat = a.toNat * b.toNat := by
    #|    rw [BitVec.toNat_append]
    #|    simp [hprod]
    #|  have hsum9 : sum9.toNat = 9 * (a.toNat * b.toNat) := by
    #|    rw [show sum9 = 9#66 * (0#2 ++ prod) from rfl, BitVec.toNat_mul, hz]
    #|    have hlt : 9 * (a.toNat * b.toNat) < 2^66 := by omega
    #|    simpa using Nat.mod_eq_of_lt hlt
    #|  refine ⟨hprod, ?_, ?_⟩
    #|  · rw [BitVec.lt_def, hprod]; simp; omega
    #|  · rw [BitVec.lt_def, hsum9]; simp; omega
  {
    obligation_id: "SF-BV-FE9-LIMB29-BOUND",
    theorem_name: "silverfire_fe9_limb29_no_overflow",
    property_kind: "bv_limb_overflow_freedom",
    target_path: "libs/formal_bridge/fixtures/lean/silverfire_fe9_limb29.lean",
    params: [
      { name: "a", width: 64 },
      { name: "b", width: 64 },
    ],
    hypotheses: [
      ("ha", "a < (1#64 <<< 29)"),
      ("hb", "b < (1#64 <<< 29)"),
    ],
    bindings: [
      { name: "prod", width: 64, expr: "a * b" },
      { name: "sum9", width: 66, expr: "9#66 * (0#2 ++ prod)" },
    ],
    goal: "(prod.toNat = a.toNat * b.toNat) ∧ (prod < (1#64 <<< 58)) ∧ (sum9 < (1#66 <<< 64))",
    preamble: "",
    proof_script: proof,
    uses_bv_decide: false,
  }
}

///|
/// Deliberate negative control 1: broken `ct_select_u64` mask (`mask = c`).
/// Real on-disk mutant: `libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean`.
pub fn silverfire_ct_select_broken_negative_control() -> BvObligation {
  {
    obligation_id: "SF-BV-NEG-CT-SELECT-BROKEN-MASK",
    theorem_name: "silverfire_ct_select_broken_mask_neg",
    property_kind: "bv_negative_control",
    target_path: "libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean",
    params: [
      { name: "c", width: 64 },
      { name: "if_true", width: 64 },
      { name: "if_false", width: 64 },
    ],
    hypotheses: [("hc", "c = 0#64 ∨ c = 1#64")],
    bindings: [
      { name: "mask", width: 64, expr: "c" },
      { name: "res", width: 64, expr: "if_false ^^^ (mask &&& (if_true ^^^ if_false))" },
    ],
    goal: "res = (if c = 1#64 then if_true else if_false)",
    preamble: "",
    proof_script: "  bv_decide",
    uses_bv_decide: true,
  }
}

///|
/// Deliberate negative control 2: overflowing 31-bit limb sum (`9 * a * b < 2^64`).
/// Real on-disk mutant: `libs/formal_bridge/fixtures/negative_controls/fe9_limb31_overflow.lean`.
pub fn silverfire_fe9_limb_overflow_negative_control() -> BvObligation {
  {
    obligation_id: "SF-BV-NEG-FE9-LIMB31-OVERFLOW",
    theorem_name: "silverfire_fe9_limb31_overflow_neg",
    property_kind: "bv_negative_control",
    target_path: "libs/formal_bridge/fixtures/negative_controls/fe9_limb31_overflow.lean",
    params: [
      { name: "a", width: 31 },
      { name: "b", width: 31 },
    ],
    hypotheses: [],
    bindings: [
      { name: "prod", width: 64, expr: "(0#33 ++ a) * (0#33 ++ b)" },
      { name: "sum9", width: 66, expr: "9#66 * (0#2 ++ prod)" },
    ],
    goal: "sum9 < (1#66 <<< 64)",
    preamble: "",
    proof_script: "  bv_decide",
    uses_bv_decide: true,
  }
}

///|
fn str_contains(haystack : String, needle : String) -> Bool {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return true
  }
  if nlen > hlen {
    return false
  }
  let limit = hlen - nlen
  for i = 0; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=128)
  let len = text.length()
  for i = 0; i < len; i = i + 1 {
    let cu = text.code_unit_at(i).to_int()
    if cu == 10 {
      out.push(sb.to_string())
      sb.reset()
    } else if cu != 13 {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn trim_ascii(s : String) -> String {
  let len = s.length()
  let mut start = 0
  while start < len {
    let cu = s.code_unit_at(start).to_int()
    if cu == 32 || cu == 9 || cu == 10 || cu == 13 {
      start = start + 1
    } else {
      break
    }
  }
  let mut stop = len
  while stop > start {
    let cu = s.code_unit_at(stop - 1).to_int()
    if cu == 32 || cu == 9 || cu == 10 || cu == 13 {
      stop = stop - 1
    } else {
      break
    }
  }
  let sb = StringBuilder(capacity=stop - start)
  for i = start; i < stop; i = i + 1 {
    sb.write_char(Int::unsafe_to_char(s.code_unit_at(i).to_int()))
  }
  sb.to_string()
}

///|
fn extract_lean_counterexample(combined : String) -> String {
  let lines = split_lines(combined)
  let picked : Array[String] = []
  let mut capturing = false
  for i = 0; i < lines.length(); i = i + 1 {
    let line = trim_ascii(lines[i])
    if line.length() == 0 {
      continue
    }
    if str_contains(line, "counterexample") ||
      str_contains(line, "consider the following assignment") ||
      str_contains(line, "Consider the following assignment") {
      capturing = true
      picked.push(line)
    } else if capturing {
      if picked.length() < 8 {
        picked.push(line)
      }
    }
  }
  if picked.length() > 0 {
    let sb = StringBuilder(capacity=256)
    for i = 0; i < picked.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(" | ")
      }
      sb.write_string(picked[i])
    }
    return sb.to_string()
  }
  for i = 0; i < lines.length(); i = i + 1 {
    let line = trim_ascii(lines[i])
    if line.length() > 0 {
      return line
    }
  }
  "lean verification failed without diagnostics"
}

///|
/// Parse Lean 4 output together with `#print axioms <theorem_name>` audit.
/// Returns `(status, counterexample_summary, evidence_level, axiom_audit)`.
/// - Kernel-only (`axioms ⊆ {propext, Classical.choice, Quot.sound}`) => `(Proved, "", L3, audit)`
/// - Uses `_native.bv_decide.ax_*` / `ofReduceBool` => `(Proved, "", L2, audit)` (capped at L2!)
/// - Missing `#print axioms`, `sorryAx`, or custom axiom => `(Refuted(...), ..., L2, audit)`
pub fn parse_lean_output_with_axioms(
  exit_code : Int,
  timed_out : Bool,
  stdout : String,
  stderr : String,
  theorem_name : String,
) -> (ImplProofStatus, String, EvidenceLevel, LeanAxiomAudit) {
  let combined = if stdout.length() > 0 && stderr.length() > 0 {
    stdout + "\n" + stderr
  } else if stderr.length() > 0 {
    stderr
  } else {
    stdout
  }
  let audit = parse_lean_axioms(combined, theorem_name)
  if timed_out {
    return (BudgetExceeded("lean timed out"), "", L2, audit)
  }
  if str_contains(combined, "deterministic timeout") ||
    str_contains(combined, "maxHeartbeats") ||
    str_contains(combined, "maximum recursion depth") {
    return (BudgetExceeded("lean hit heartbeat/recursion budget"), "", L2, audit)
  }
  if str_contains(combined, "declaration uses 'sorry'") || audit.has_sorry {
    return (
      Refuted("proof incomplete: Lean theorem depends on sorryAx"),
      "sorryAx",
      L2,
      audit,
    )
  }
  if str_contains(combined, "found a counterexample") ||
    str_contains(combined, "potentially spurious counterexample") {
    let ce = extract_lean_counterexample(combined)
    return (Refuted(ce), ce, L2, audit)
  }
  if exit_code == 0 && !str_contains(combined, "error:") {
    if !audit.found {
      let msg = "missing #print axioms output for `\{theorem_name}` (fail-closed)"
      return (Refuted(msg), msg, L2, audit)
    }
    if audit.has_untrusted_custom_axiom {
      let msg = "untrusted custom Lean axiom in `\{theorem_name}`: \{audit.summary}"
      return (Refuted(msg), msg, L2, audit)
    }
    if audit.has_native_bv_axiom {
      return (Proved, "", L2, audit)
    }
    return (Proved, "", L3, audit)
  }
  let diag = extract_lean_counterexample(combined)
  (Refuted("lean exited with code \{exit_code}: \{diag}"), diag, L2, audit)
}

///|
/// Parse Lean 4 output without a named theorem axiom check (used for generic
/// raw-output parsing). Still rejects `sorryAx`, errors, counterexamples, and timeouts.
pub fn parse_lean_bv_output(
  exit_code : Int,
  timed_out : Bool,
  stdout : String,
  stderr : String,
) -> (ImplProofStatus, String) {
  let combined = if stdout.length() > 0 && stderr.length() > 0 {
    stdout + "\n" + stderr
  } else if stderr.length() > 0 {
    stderr
  } else {
    stdout
  }
  if timed_out {
    return (BudgetExceeded("lean timed out"), "")
  }
  if str_contains(combined, "deterministic timeout") ||
    str_contains(combined, "maxHeartbeats") ||
    str_contains(combined, "maximum recursion depth") {
    return (BudgetExceeded("lean hit heartbeat/recursion budget"), "")
  }
  if str_contains(combined, "declaration uses 'sorry'") ||
    str_contains(combined, "sorryAx") {
    return (
      Refuted("proof incomplete: Lean emitted sorry/sorryAx"),
      "sorryAx",
    )
  }
  if str_contains(combined, "found a counterexample") ||
    str_contains(combined, "potentially spurious counterexample") {
    let ce = extract_lean_counterexample(combined)
    return (Refuted(ce), ce)
  }
  if exit_code == 0 && !str_contains(combined, "error:") {
    return (Proved, "")
  }
  let diag = extract_lean_counterexample(combined)
  (Refuted("lean exited with code \{exit_code}: \{diag}"), diag)
}
