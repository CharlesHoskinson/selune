///|
/// Self-contained domain-neutral native constant-time audit target exercising
/// branchless `CtWord4` and `CtChoice` operations from `hoskinson/silverfire_ct`
/// (`Q10-07`).

///|
fn run_ct_word4_hotpaths(selector : Int, k_in : UInt64) -> UInt64 {
  let a = @sfct.CtWord4::from_limbs(
    0x1234_5678_9ABC_DEF1UL ^ k_in,
    0xFEDC_BA98_7654_3210UL,
    0x0F1E_2D3C_4B5A_6978UL,
    0x8796_A5B4_C3D2_E1F0UL ^ (k_in << 3),
  )
  let b = @sfct.CtWord4::from_limbs(
    0xA5A5_5A5A_1111_2222UL ^ (k_in >> 1),
    0x3333_4444_5555_6666UL,
    0x7777_8888_9999_AAAAUL,
    0xBBBB_CCCC_DDDD_EEEEUL ^ k_in,
  )
  // Dispatch table prevents trivial dead-code elimination so compiled ELF symbols
  // for `ct_select_word4`, `ct_eq_word4`, `ct_swap_word4`, and `ct_lookup_word4`
  // remain observable to `objdump -d`.
  let selectors : Array[(@sfct.CtChoice, @sfct.CtWord4, @sfct.CtWord4) -> @sfct.CtWord4] = [
    @sfct.ct_select_word4,
    fn(ch, x, y) { @sfct.ct_select_word4(ch.bit_not(), y, x) },
  ]
  let ch = @sfct.CtChoice::from_bit(k_in & 1UL)
  let s1 = selectors[selector & 1](ch, a, b)
  let s2 = selectors[(selector + 1) & 1](ch, s1, a)
  let eq_hit = @sfct.ct_eq_word4(s1, s2)
  let (sw_a, sw_b) = @sfct.ct_swap_word4(eq_hit, s1, s2)
  let table : FixedArray[@sfct.CtWord4] = [
    a,
    b,
    s1,
    s2,
    sw_a,
    sw_b,
    @sfct.CtWord4::from_u64(k_in),
    @sfct.CtWord4::from_u64(k_in ^ 0x55AAUL),
  ]
  let picked = @sfct.ct_lookup_word4(table, (k_in & 7UL).to_uint())
  picked.l0 ^ picked.l1 ^ picked.l2 ^ picked.l3 ^ eq_hit.to_u64()
}

///|
fn main {
  let args = @env.args()
  let sel = args.length()
  let k_in = (sel.to_uint64() & 31UL) | 3UL
  let acc = run_ct_word4_hotpaths(sel, k_in)
  println("silverfire_ct_target_ok=" + acc.to_string())
}
