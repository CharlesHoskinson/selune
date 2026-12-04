require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array8.

(* Concrete 64-bit word radix and multi-limb powers *)
op W  : int = 18446744073709551616.
op W2 : int = W * W.
op W3 : int = W2 * W.
op W4 : int = W3 * W.
op W5 : int = W4 * W.
op W6 : int = W5 * W.
op W7 : int = W6 * W.
op W8 : int = W7 * W.

lemma W64_mod : W64.modulus = W by done.

lemma to_uint_bound (x : W64.t) : 0 <= W64.to_uint x < W.
proof. by rewrite -W64_mod; exact W64.to_uint_cmp. qed.

(* Little-endian 4-limb, 5-limb, and 8-limb unsigned valuations *)
op val4 (a0 a1 a2 a3 : W64.t) : int =
  W64.to_uint a0 + W * W64.to_uint a1 + W2 * W64.to_uint a2 + W3 * W64.to_uint a3.

op val5 (a0 a1 a2 a3 a4 : W64.t) : int =
  val4 a0 a1 a2 a3 + W4 * W64.to_uint a4.

op val8 (r0 r1 r2 r3 r4 r5 r6 r7 : W64.t) : int =
  val4 r0 r1 r2 r3 + W4 * val4 r4 r5 r6 r7.

lemma val4_bounds a0 a1 a2 a3 : 0 <= val4 a0 a1 a2 a3 < W4.
proof.
  have := to_uint_bound a0; have := to_uint_bound a1.
  have := to_uint_bound a2; have := to_uint_bound a3.
  rewrite /val4 /W4 /W3 /W2 /W; smt().
qed.

lemma val8_bounds r0 r1 r2 r3 r4 r5 r6 r7 : 0 <= val8 r0 r1 r2 r3 r4 r5 r6 r7 < W8.
proof.
  have := val4_bounds r0 r1 r2 r3; have := val4_bounds r4 r5 r6 r7.
  rewrite /val8 /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W; smt().
qed.

op val4_arr (a : W64.t Array4.t) : int =
  val4 a.[0] a.[1] a.[2] a.[3].

op val8_arr (r : W64.t Array8.t) : int =
  val8 r.[0] r.[1] r.[2] r.[3] r.[4] r.[5] r.[6] r.[7].

lemma val4_arr_bounds a : 0 <= val4_arr a < W4 by exact val4_bounds.
lemma val8_arr_bounds r : 0 <= val8_arr r < W8 by exact val8_bounds.

(* Memory helpers for 4-limb 256-bit buffers *)
op valid_ptr32 (p : W64.t) : bool = W64.to_uint p + 32 <= W.

op load4 (m : global_mem_t) (p : W64.t) : W64.t * W64.t * W64.t * W64.t =
  (loadW64 m (W64.to_uint p),
   loadW64 m (W64.to_uint p + 8),
   loadW64 m (W64.to_uint p + 16),
   loadW64 m (W64.to_uint p + 24)).

op load4_val (m : global_mem_t) (p : W64.t) : int =
  let (a0, a1, a2, a3) = load4 m p in val4 a0 a1 a2 a3.

op store4 (m : global_mem_t) (p : W64.t) (w0 w1 w2 w3 : W64.t) : global_mem_t =
  storeW64
    (storeW64
      (storeW64
        (storeW64 m (W64.to_uint p) w0)
        (W64.to_uint p + 8) w1)
      (W64.to_uint p + 16) w2)
    (W64.to_uint p + 24) w3.

lemma ptr_add_0 (p : W64.t) :
  W64.to_uint (p + W64.of_int 0) = W64.to_uint p.
proof.
  by rewrite W64.addr0_s.
qed.

lemma ptr_add_small (p : W64.t) (k : int) :
  valid_ptr32 p => 0 <= k < 32 =>
  W64.to_uint (p + W64.of_int k) = W64.to_uint p + k.
proof.
  move=> hp hk; rewrite /valid_ptr32 in hp.
  have hk' : W64.to_uint (W64.of_int k) = k.
  - rewrite W64.to_uintK_small // W64_mod /W; smt().
  rewrite W64.to_uintD_small; first by rewrite hk' W64_mod; smt().
  by rewrite hk'.
qed.

lemma store4_load4 (m : global_mem_t) (p : W64.t) (w0 w1 w2 w3 : W64.t) :
  load4 (store4 m p w0 w1 w2 w3) p = (w0, w1, w2, w3).
proof.
  rewrite /load4 /store4.
  have h0 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) w0)
      (W64.to_uint p + 8) w1) (W64.to_uint p + 16) w2) (W64.to_uint p + 24) w3)
      (W64.to_uint p) = w0.
  - by rewrite store_load64_neq 1:/# store_load64_neq 1:/# store_load64_neq 1:/# store_load64_eq.
  have h1 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) w0)
      (W64.to_uint p + 8) w1) (W64.to_uint p + 16) w2) (W64.to_uint p + 24) w3)
      (W64.to_uint p + 8) = w1.
  - by rewrite store_load64_neq 1:/# store_load64_neq 1:/# store_load64_eq.
  have h2 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) w0)
      (W64.to_uint p + 8) w1) (W64.to_uint p + 16) w2) (W64.to_uint p + 24) w3)
      (W64.to_uint p + 16) = w2.
  - by rewrite store_load64_neq 1:/# store_load64_eq.
  have h3 : loadW64 (storeW64 (storeW64 (storeW64 (storeW64 m (W64.to_uint p) w0)
      (W64.to_uint p + 8) w1) (W64.to_uint p + 16) w2) (W64.to_uint p + 24) w3)
      (W64.to_uint p + 24) = w3.
  - by rewrite store_load64_eq.
  by rewrite h0 h1 h2 h3.
qed.

lemma store4_val (m : global_mem_t) (p : W64.t) (w0 w1 w2 w3 : W64.t) :
  load4_val (store4 m p w0 w1 w2 w3) p = val4 w0 w1 w2 w3.
proof.
  by rewrite /load4_val store4_load4 /=.
qed.

lemma store4_frame (m : global_mem_t) (p : W64.t) (w0 w1 w2 w3 : W64.t) (j : int) :
  !(W64.to_uint p <= j < W64.to_uint p + 32) =>
  (store4 m p w0 w1 w2 w3).[j] = m.[j].
proof.
  move=> hj; rewrite /store4 !storeW64E !get_storesE /=; smt().
qed.

lemma load4_val_bounds (m : global_mem_t) (p : W64.t) :
  0 <= load4_val m p < W4.
proof.
  rewrite /load4_val /load4 /=; exact val4_bounds.
qed.

(* Primitive x86 instruction and SLH lemmas *)
lemma set0_64E : set0_64 = (false, false, false, false, false, W64.zero).
proof.
  rewrite /W64.ALU.set0_64_ /W64.zero; done.
qed.

lemma protect_64E (x msf : W64.t) : protect_64 x msf = x.
proof.
  by rewrite /protect_64.
qed.

lemma addc_eq (x y : W64.t) (c : bool) :
  W64.to_uint (W64.addc x y c).`2 + W * b2i (W64.addc x y c).`1 =
  W64.to_uint x + W64.to_uint y + b2i c.
proof.
  have := W64.addcP x y c; rewrite W64_mod; by case (W64.addc x y c).
qed.

lemma subc_eq (x y : W64.t) (c : bool) :
  W64.to_uint (W64.subc x y c).`2 - W * b2i (W64.subc x y c).`1 =
  W64.to_uint x - (W64.to_uint y + b2i c).
proof.
  have := W64.subcP x y c; rewrite W64_mod; by case (W64.subc x y c).
qed.

lemma mulx_eq (x y : W64.t) :
  W64.to_uint (MULX_64 x y).`2 + W * W64.to_uint (MULX_64 x y).`1 =
  W64.to_uint x * W64.to_uint y.
proof.
  rewrite /MULX_64 /W64.ALU.MULX_64 W64.muluE /= -W64_mod; exact W64.mulhiP.
qed.

lemma add64_eq (x y : W64.t) :
  W64.to_uint x + W64.to_uint y < W =>
  W64.to_uint (x + y) = W64.to_uint x + W64.to_uint y.
proof.
  move=> h; rewrite W64.to_uintD_small // W64_mod //.
qed.

lemma shl32_shr32 (m : W64.t) :
  W64.to_uint (m `<<` W8.of_int 32) + W * W64.to_uint (m `>>` W8.of_int 32) =
  W64.to_uint m * 4294967296.
proof.
  rewrite /(`<<`) W64.to_uint_shl // W64.shr_div /= /W.
  have ? := to_uint_bound m.
  have ? := divz_eq (W64.to_uint m) 4294967296.
  smt().
qed.

lemma sbb_mask (cf : bool) :
  (W64.subc (W64.of_int 0) (W64.of_int 0) cf).`2 =
  (if cf then W64.onew else W64.zero).
proof.
  rewrite W64.subcE /=.
  case cf => /=; rewrite W64.to_uint_eq /=.
  - by rewrite b2i1 W64.of_uintK W64.to_uint_onew.
  - by rewrite b2i0 W64.of_uintK.
qed.

lemma nz_mask (w : W64.t) :
  (((W64.of_int 0 - w) `|` w) `|>>` W8.of_int 63) =
  (if w = W64.zero then W64.zero else W64.onew).
proof.
  apply W64.wordP => i hi.
  rewrite /W64.(`|>>`) W64.sarE W64.initiE //=.
  have -> : min 63 (i + 63) = 63 by smt().
  case (w = W64.zero) => [-> /= | hw /=].
  - by rewrite W64.get_to_uint //= W64.to_uintN /=.
  - rewrite hi /= !W64.get_to_uint /= W64.to_uintN.
    have ? := to_uint_bound w.
    have ? : W64.to_uint w <> 0 by smt(W64.to_uint_eq W64.to_uint0).
    rewrite W64_mod /W /=; smt().
qed.

lemma or4_zero (a0 a1 a2 a3 : W64.t) :
  (a0 `|` a1 `|` a2 `|` a3 = W64.zero) <=>
  (a0 = W64.zero /\ a1 = W64.zero /\ a2 = W64.zero /\ a3 = W64.zero).
proof.
  split.
  - move=> h; rewrite W64.wordP in h.
    have hw : forall i, 0 <= i < 64 => !a0.[i] /\ !a1.[i] /\ !a2.[i] /\ !a3.[i].
    + move=> i hi; have := h i hi; rewrite !W64.orwE /=; smt().
    split; [apply W64.wordP => i hi; rewrite /=; smt() |].
    split; [apply W64.wordP => i hi; rewrite /=; smt() |].
    split; apply W64.wordP => i hi; rewrite /=; smt().
  - by move=> [-> [-> [-> ->]]]; rewrite !W64.orw0.
qed.

lemma val4_eq0 (a0 a1 a2 a3 : W64.t) :
  val4 a0 a1 a2 a3 = 0 <=>
  (a0 = W64.zero /\ a1 = W64.zero /\ a2 = W64.zero /\ a3 = W64.zero).
proof.
  have ? := to_uint_bound a0; have ? := to_uint_bound a1.
  have ? := to_uint_bound a2; have ? := to_uint_bound a3.
  rewrite /val4 /W3 /W2 /W !W64.to_uint_eq !W64.to_uint0; smt().
qed.

lemma andw_zero_r (x : W64.t) : x `&` W64.zero = W64.zero by exact W64.andw0.
lemma andw_onew_r (x : W64.t) : x `&` W64.onew = x by exact W64.andw1.
lemma invw_zero : W64.invw W64.zero = W64.onew by apply W64.wordP => i hi; rewrite W64.invwE //=.
lemma invw_onew : W64.invw W64.onew = W64.zero by apply W64.wordP => i hi; rewrite W64.invwE //= hi.

lemma neg_bit_mask (h : W64.t) :
  (h = W64.zero \/ h = W64.one) =>
  (-h) = (if h = W64.zero then W64.zero else W64.onew).
proof.
  case => ->.
  - by rewrite W64.to_uint_eq W64.to_uintN W64.to_uint0.
  - have -> : (W64.one = W64.zero) = false by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0.
    by rewrite /= W64.to_uint_eq W64.to_uintN W64.to_uint1 W64.to_uint_onew W64_mod /W.
qed.

lemma test_self_zf (c : W64.t) :
  (TEST_64 c c).`5 = (c = W64.zero).
proof.
  have hc : c `&` c = c by apply W64.wordP => i hi; rewrite W64.andwE /#.
  by rewrite /TEST_64 /W64.ALU.TEST_64 /W64.ALU.rflags_of_bwop hc /=.
qed.

lemma adox_zero_comm (x : W64.t) (c : bool) :
  ADOX_64 x W64.zero c = ADOX_64 W64.zero x c.
proof.
  rewrite /ADOX_64 /W64.ALU.ADOX_64 !W64.addcE W64.carry_addC /=.
  by smt(W64.to_uint_eq W64.to_uintD W64.to_uint0).
qed.

(* Multi-limb arithmetic chains *)
lemma add4_chain (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) (cf0 : bool) :
  let (cf1, s0) = ADCX_64 a0 b0 cf0 in
  let (cf2, s1) = ADCX_64 a1 b1 cf1 in
  let (cf3, s2) = ADCX_64 a2 b2 cf2 in
  let (cf4, s3) = ADCX_64 a3 b3 cf3 in
  val4 s0 s1 s2 s3 + W4 * b2i cf4 = val4 a0 a1 a2 a3 + val4 b0 b1 b2 b3 + b2i cf0.
proof.
  have h0 := addc_eq a0 b0 cf0.
  have h1 := addc_eq a1 b1 (W64.addc a0 b0 cf0).`1.
  have h2 := addc_eq a2 b2 (W64.addc a1 b1 (W64.addc a0 b0 cf0).`1).`1.
  have h3 := addc_eq a3 b3 (W64.addc a2 b2 (W64.addc a1 b1 (W64.addc a0 b0 cf0).`1).`1).`1.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  move: h0 h1 h2 h3;
  case (W64.addc a0 b0 cf0) => c1 s0 /=;
  case (W64.addc a1 b1 c1) => c2 s1 /=;
  case (W64.addc a2 b2 c2) => c3 s2 /=;
  case (W64.addc a3 b3 c3) => c4 s3 /=.
  rewrite /val4 /W4 /W3 /W2; smt().
qed.

lemma sub4_chain (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) (bf0 : bool) :
  let (bf1, d0) = sbb_64 a0 b0 bf0 in
  let (bf2, d1) = sbb_64 a1 b1 bf1 in
  let (bf3, d2) = sbb_64 a2 b2 bf2 in
  let (bf4, d3) = sbb_64 a3 b3 bf3 in
  val4 d0 d1 d2 d3 - W4 * b2i bf4 = val4 a0 a1 a2 a3 - val4 b0 b1 b2 b3 - b2i bf0.
proof.
  have h0 := subc_eq a0 b0 bf0.
  have h1 := subc_eq a1 b1 (W64.subc a0 b0 bf0).`1.
  have h2 := subc_eq a2 b2 (W64.subc a1 b1 (W64.subc a0 b0 bf0).`1).`1.
  have h3 := subc_eq a3 b3 (W64.subc a2 b2 (W64.subc a1 b1 (W64.subc a0 b0 bf0).`1).`1).`1.
  move: h0 h1 h2 h3;
  case (W64.subc a0 b0 bf0) => c1 d0 /=;
  case (W64.subc a1 b1 c1) => c2 d1 /=;
  case (W64.subc a2 b2 c2) => c3 d2 /=;
  case (W64.subc a3 b3 c3) => c4 d3 /=.
  rewrite /val4 /W4 /W3 /W2; smt().
qed.

(* Schoolbook Row 0: m * (b0..b3) -> (r0..r4) with zero carry out *)
lemma row0_mul_eq (m b0 b1 b2 b3 : W64.t) :
  let (hi0, r0)  = MULX_64 m b0 in
  let (hi1, lo1) = MULX_64 m b1 in
  let (cf1, r1)  = ADCX_64 hi0 lo1 false in
  let (hi2, lo2) = MULX_64 m b2 in
  let (cf2, r2)  = ADCX_64 hi1 lo2 cf1 in
  let (hi3, lo3) = MULX_64 m b3 in
  let (cf3, r3)  = ADCX_64 hi2 lo3 cf2 in
  let (cf4, r4)  = ADCX_64 hi3 W64.zero cf3 in
  !cf4 /\ val5 r0 r1 r2 r3 r4 = W64.to_uint m * val4 b0 b1 b2 b3.
proof.
  have hm0 := mulx_eq m b0; have hm1 := mulx_eq m b1.
  have hm2 := mulx_eq m b2; have hm3 := mulx_eq m b3.
  move: hm0 hm1 hm2 hm3.
  case (MULX_64 m b0) => hi0 r0 /= em0.
  case (MULX_64 m b1) => hi1 lo1 /= em1.
  case (MULX_64 m b2) => hi2 lo2 /= em2.
  case (MULX_64 m b3) => hi3 lo3 /= em3.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha1 := addc_eq hi0 lo1 false; move: ha1; case (W64.addc hi0 lo1 false) => cf1 r1 /= ea1.
  have ha2 := addc_eq hi1 lo2 cf1; move: ha2; case (W64.addc hi1 lo2 cf1) => cf2 r2 /= ea2.
  have ha3 := addc_eq hi2 lo3 cf2; move: ha3; case (W64.addc hi2 lo3 cf2) => cf3 r3 /= ea3.
  have ha4 := addc_eq hi3 W64.zero cf3; move: ha4; case (W64.addc hi3 W64.zero cf3) => cf4 r4 /= ea4.
  have hsum :
    val5 r0 r1 r2 r3 r4 + W5 * b2i cf4 = W64.to_uint m * val4 b0 b1 b2 b3.
  - rewrite /val5 /val4 /W5 /W4 /W3 /W2; smt(W64.to_uint0).
  have hprod : 0 <= W64.to_uint m * val4 b0 b1 b2 b3 < W5.
  - have hm := to_uint_bound m; have hb := val4_bounds b0 b1 b2 b3.
    rewrite /W in hm; rewrite /W4 /W3 /W2 /W in hb;
    rewrite /W5 /W4 /W3 /W2 /W; smt().
  have hpos : 0 <= val5 r0 r1 r2 r3 r4.
  - have ? := to_uint_bound r4; have ? := val4_bounds r0 r1 r2 r3.
    rewrite /val5 /W4 /W3 /W2 /W; smt().
  have hcf : !cf4 by move: hsum hprod hpos; rewrite /b2i /W5 /W4 /W3 /W2 /W; smt().
  split => //; move: hsum; rewrite hcf /= /b2i /=; smt().
qed.

(* Schoolbook 1x4 multiply-add row with dual ADCX/ADOX carry chains:
   acc[0..3] + m * b[0..3] -> out[0..4] (zero overflow out of out[4]) *)
lemma row_madd_eq (acc0 acc1 acc2 acc3 m b0 b1 b2 b3 : W64.t) :
  let (hi0, lo0) = MULX_64 m b0 in
  let (cf1, s0)  = ADCX_64 acc0 lo0 false in
  let (of1, t1)  = ADOX_64 acc1 hi0 false in
  let (hi1, lo1) = MULX_64 m b1 in
  let (cf2, s1)  = ADCX_64 t1 lo1 cf1 in
  let (of2, t2)  = ADOX_64 acc2 hi1 of1 in
  let (hi2, lo2) = MULX_64 m b2 in
  let (cf3, s2)  = ADCX_64 t2 lo2 cf2 in
  let (of3, t3)  = ADOX_64 acc3 hi2 of2 in
  let (hi3, lo3) = MULX_64 m b3 in
  let (cf4, s3)  = ADCX_64 t3 lo3 cf3 in
  let (of4, t4)  = ADOX_64 W64.zero hi3 of3 in
  let (cf5, s4)  = ADCX_64 t4 W64.zero cf4 in
  !of4 /\ !cf5 /\
  val5 s0 s1 s2 s3 s4 = val4 acc0 acc1 acc2 acc3 + W64.to_uint m * val4 b0 b1 b2 b3.
proof.
  have hm0 := mulx_eq m b0; have hm1 := mulx_eq m b1.
  have hm2 := mulx_eq m b2; have hm3 := mulx_eq m b3.
  move: hm0 hm1 hm2 hm3.
  case (MULX_64 m b0) => hi0 lo0 /= em0.
  case (MULX_64 m b1) => hi1 lo1 /= em1.
  case (MULX_64 m b2) => hi2 lo2 /= em2.
  case (MULX_64 m b3) => hi3 lo3 /= em3.
  rewrite /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
  have ha1 := addc_eq acc0 lo0 false; move: ha1; case (W64.addc acc0 lo0 false) => cf1 s0 /= ec1.
  have ho1 := addc_eq acc1 hi0 false; move: ho1; case (W64.addc acc1 hi0 false) => of1 t1 /= eo1.
  have ha2 := addc_eq t1 lo1 cf1; move: ha2; case (W64.addc t1 lo1 cf1) => cf2 s1 /= ec2.
  have ho2 := addc_eq acc2 hi1 of1; move: ho2; case (W64.addc acc2 hi1 of1) => of2 t2 /= eo2.
  have ha3 := addc_eq t2 lo2 cf2; move: ha3; case (W64.addc t2 lo2 cf2) => cf3 s2 /= ec3.
  have ho3 := addc_eq acc3 hi2 of2; move: ho3; case (W64.addc acc3 hi2 of2) => of3 t3 /= eo3.
  have ha4 := addc_eq t3 lo3 cf3; move: ha4; case (W64.addc t3 lo3 cf3) => cf4 s3 /= ec4.
  have ho4 := addc_eq W64.zero hi3 of3; move: ho4; case (W64.addc W64.zero hi3 of3) => of4 t4 /= eo4.
  have ha5 := addc_eq t4 W64.zero cf4; move: ha5; case (W64.addc t4 W64.zero cf4) => cf5 s4 /= ec5.
  have hsum :
    val5 s0 s1 s2 s3 s4 + W5 * (b2i of4 + b2i cf5) =
    val4 acc0 acc1 acc2 acc3 + W64.to_uint m * val4 b0 b1 b2 b3.
  - rewrite /val5 /val4 /W5 /W4 /W3 /W2; smt(W64.to_uint0).
  have hmax : val4 acc0 acc1 acc2 acc3 + W64.to_uint m * val4 b0 b1 b2 b3 < W5.
  - have hm := to_uint_bound m; have hb := val4_bounds b0 b1 b2 b3.
    have ha := val4_bounds acc0 acc1 acc2 acc3.
    rewrite /W in hm; rewrite /W4 /W3 /W2 /W in hb;
    rewrite /W4 /W3 /W2 /W in ha; rewrite /W5 /W4 /W3 /W2 /W; smt().
  have hpos : 0 <= val5 s0 s1 s2 s3 s4.
  - have ? := to_uint_bound s4; have ? := val4_bounds s0 s1 s2 s3.
    rewrite /val5 /W4 /W3 /W2 /W; smt().
  have [hof hcf] : !of4 /\ !cf5 by move: hsum hmax hpos; rewrite /b2i /W5 /W4 /W3 /W2 /W; smt().
  split => //; split => //; move: hsum; rewrite hof hcf /= /b2i /=; smt().
qed.

(* Variant B of row_madd_eq used in p256_fp_mont / p256_fn_mont: ADOX(hi3, zero, of3) *)
lemma row_madd_varB_eq (acc0 acc1 acc2 acc3 m b0 b1 b2 b3 : W64.t) :
  let (hi0, lo0) = MULX_64 m b0 in
  let (cf1, s0)  = ADCX_64 acc0 lo0 false in
  let (of1, t1)  = ADOX_64 acc1 hi0 false in
  let (hi1, lo1) = MULX_64 m b1 in
  let (cf2, s1)  = ADCX_64 t1 lo1 cf1 in
  let (of2, t2)  = ADOX_64 acc2 hi1 of1 in
  let (hi2, lo2) = MULX_64 m b2 in
  let (cf3, s2)  = ADCX_64 t2 lo2 cf2 in
  let (of3, t3)  = ADOX_64 acc3 hi2 of2 in
  let (hi3, lo3) = MULX_64 m b3 in
  let (cf4, s3)  = ADCX_64 t3 lo3 cf3 in
  let (of4, t4)  = ADOX_64 hi3 W64.zero of3 in
  let (cf5, s4)  = ADCX_64 t4 W64.zero cf4 in
  !of4 /\ !cf5 /\
  val5 s0 s1 s2 s3 s4 = val4 acc0 acc1 acc2 acc3 + W64.to_uint m * val4 b0 b1 b2 b3.
proof.
  have hm := row_madd_eq acc0 acc1 acc2 acc3 m b0 b1 b2 b3.
  move: hm.
  case (MULX_64 m b0) => hi0 lo0 /=.
  case (ADCX_64 acc0 lo0 false) => cf1 s0 /=.
  case (ADOX_64 acc1 hi0 false) => of1 t1 /=.
  case (MULX_64 m b1) => hi1 lo1 /=.
  case (ADCX_64 t1 lo1 cf1) => cf2 s1 /=.
  case (ADOX_64 acc2 hi1 of1) => of2 t2 /=.
  case (MULX_64 m b2) => hi2 lo2 /=.
  case (ADCX_64 t2 lo2 cf2) => cf3 s2 /=.
  case (ADOX_64 acc3 hi2 of2) => of3 t3 /=.
  case (MULX_64 m b3) => hi3 lo3 /=.
  case (ADCX_64 t3 lo3 cf3) => cf4 s3 /=.
  by rewrite adox_zero_comm.
qed.

(* Modular arithmetic uniqueness helpers *)
lemma mod_canon_unique (r x m : int) :
  0 <= r < m => (r - x) %% m = 0 => r = x %% m.
proof.
  move=> hr hm.
  have h1 : r = r %% m by rewrite modz_small; smt().
  have h2 : r %% m = ((r - x) + x) %% m by smt().
  by rewrite h1 h2 -modzDml hm /=.
qed.

lemma mod_cong_shift (r x k m : int) :
  0 <= r < m => r = x + k * m => r = x %% m.
proof.
  move=> hr heq; apply (mod_canon_unique r x m hr).
  have -> : r - x = k * m by smt().
  by rewrite modzMl.
qed.

lemma mont_unique (r x R R_inv m : int) :
  0 < m =>
  (R * R_inv) %% m = 1 =>
  0 <= r < m =>
  (r * R - x) %% m = 0 =>
  r = (x * R_inv) %% m.
proof.
  move=> hm hinv hr hcong.
  have hmul : ((r * R - x) * R_inv) %% m = 0 by rewrite -modzMml hcong /=.
  have hid : (r * R - x) * R_inv = r * (R * R_inv) - x * R_inv by smt().
  have h1 : (r * (R * R_inv) - x * R_inv) %% m = (r - x * R_inv) %% m.
  - by rewrite -modzDml -modzMmr hinv /= modzDml.
  apply (mod_canon_unique r (x * R_inv) m hr).
  by rewrite -h1 -hid hmul.
qed.

(* Injectivity of 4-limb encoding and full memory equality from value + frame *)
lemma val4_inj (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  val4 a0 a1 a2 a3 = val4 b0 b1 b2 b3 =>
  a0 = b0 /\ a1 = b1 /\ a2 = b2 /\ a3 = b3.
proof.
  have ? := to_uint_bound a0; have ? := to_uint_bound a1.
  have ? := to_uint_bound a2; have ? := to_uint_bound a3.
  have ? := to_uint_bound b0; have ? := to_uint_bound b1.
  have ? := to_uint_bound b2; have ? := to_uint_bound b3.
  rewrite /val4 /W3 /W2 /W !W64.to_uint_eq; smt().
qed.

lemma mem_eq_of_val_and_frame (m1 m2 : global_mem_t) (rp : W64.t) :
  load4_val m1 rp = load4_val m2 rp =>
  (forall j, !(W64.to_uint rp <= j < W64.to_uint rp + 32) => m1.[j] = m2.[j]) =>
  m1 = m2.
proof.
  rewrite /load4_val /load4 /= => /val4_inj [h0 [h1 [h2 h3]]] hfr.
  apply mem_eq_ext => j.
  case (W64.to_uint rp <= j < W64.to_uint rp + 32) => hj; last by exact (hfr j hj).
  have hk : (j - W64.to_uint rp) %/ 8 = 0 \/ (j - W64.to_uint rp) %/ 8 = 1 \/
            (j - W64.to_uint rp) %/ 8 = 2 \/ (j - W64.to_uint rp) %/ 8 = 3 by smt().
  have hi : 0 <= (j - W64.to_uint rp) %% 8 < 8 by smt().
  have hre : W64.to_uint rp + 8 * ((j - W64.to_uint rp) %/ 8) + ((j - W64.to_uint rp) %% 8) = j by smt().
  have hstep : forall off w,
    loadW64 m1 (W64.to_uint rp + off) = loadW64 m2 (W64.to_uint rp + off) =>
    0 <= w < 8 =>
    m1.[W64.to_uint rp + off + w] = m2.[W64.to_uint rp + off + w].
  - move=> off w hld hw.
    have : loadW64 m1 (W64.to_uint rp + off) \bits8 w =
           loadW64 m2 (W64.to_uint rp + off) \bits8 w by rewrite hld.
    by rewrite !loadW64_bits8 // /loadW8.
  case hk => [hk' | [hk' | [hk' | hk']]].
  - have -> : j = W64.to_uint rp + 0 + (j - W64.to_uint rp) %% 8 by smt().
    by apply hstep; [rewrite /= h0 | exact hi].
  - have -> : j = W64.to_uint rp + 8 + (j - W64.to_uint rp) %% 8 by smt().
    by apply hstep; [exact h1 | exact hi].
  - have -> : j = W64.to_uint rp + 16 + (j - W64.to_uint rp) %% 8 by smt().
    by apply hstep; [exact h2 | exact hi].
  - have -> : j = W64.to_uint rp + 24 + (j - W64.to_uint rp) %% 8 by smt().
    by apply hstep; [exact h3 | exact hi].
qed.

(* Shared 4x4 schoolbook multiplication combiner + Variant A / Variant B lemmas *)
lemma mul4x4_combine
  (a0 a1 a2 a3 b0 b1 b2 b3
   r0 r1 r2 r3 r4
   s1 s2 s3 s4 s5
   t2 t3 t4 t5 t6
   u3 u4 u5 u6 u7 : W64.t) :
  val5 r0 r1 r2 r3 r4 = W64.to_uint a0 * val4 b0 b1 b2 b3 =>
  val5 s1 s2 s3 s4 s5 = val4 r1 r2 r3 r4 + W64.to_uint a1 * val4 b0 b1 b2 b3 =>
  val5 t2 t3 t4 t5 t6 = val4 s2 s3 s4 s5 + W64.to_uint a2 * val4 b0 b1 b2 b3 =>
  val5 u3 u4 u5 u6 u7 = val4 t3 t4 t5 t6 + W64.to_uint a3 * val4 b0 b1 b2 b3 =>
  val8 r0 s1 t2 u3 u4 u5 u6 u7 = val4 a0 a1 a2 a3 * val4 b0 b1 b2 b3.
proof.
  rewrite /val8 /val5 /val4 /W4 /W3 /W2 /W; smt().
qed.

lemma mul4x4_varA_eq (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  let (r1_0, r0) = MULX_64 a0 b0 in
  let (r2_0, lo01) = MULX_64 a0 b1 in
  let (cf01, r1) = ADCX_64 r1_0 lo01 false in
  let (r3_0, lo02) = MULX_64 a0 b2 in
  let (cf02, r2) = ADCX_64 r2_0 lo02 cf01 in
  let (r4_0, lo03) = MULX_64 a0 b3 in
  let (cf03, r3) = ADCX_64 r3_0 lo03 cf02 in
  let (_cf04, r4) = ADCX_64 r4_0 W64.zero cf03 in
  let (hi10, lo10) = MULX_64 a1 b0 in
  let (cf11, s1) = ADCX_64 r1 lo10 false in
  let (of11, t12) = ADOX_64 r2 hi10 false in
  let (hi11, lo11) = MULX_64 a1 b1 in
  let (cf12, s2) = ADCX_64 t12 lo11 cf11 in
  let (of12, t13) = ADOX_64 r3 hi11 of11 in
  let (hi12, lo12) = MULX_64 a1 b2 in
  let (cf13, s3) = ADCX_64 t13 lo12 cf12 in
  let (of13, t14) = ADOX_64 r4 hi12 of12 in
  let (hi13, lo13) = MULX_64 a1 b3 in
  let (cf14, s4) = ADCX_64 t14 lo13 cf13 in
  let (_of14, u15) = ADOX_64 W64.zero hi13 of13 in
  let (_cf15, s5) = ADCX_64 u15 W64.zero cf14 in
  let (hi20, lo20) = MULX_64 a2 b0 in
  let (cf21, p2) = ADCX_64 s2 lo20 false in
  let (of21, t23) = ADOX_64 s3 hi20 false in
  let (hi21, lo21) = MULX_64 a2 b1 in
  let (cf22, p3) = ADCX_64 t23 lo21 cf21 in
  let (of22, t24) = ADOX_64 s4 hi21 of21 in
  let (hi22, lo22) = MULX_64 a2 b2 in
  let (cf23, p4) = ADCX_64 t24 lo22 cf22 in
  let (of23, t25) = ADOX_64 s5 hi22 of22 in
  let (hi23, lo23) = MULX_64 a2 b3 in
  let (cf24, p5) = ADCX_64 t25 lo23 cf23 in
  let (_of24, u26) = ADOX_64 W64.zero hi23 of23 in
  let (_cf25, p6) = ADCX_64 u26 W64.zero cf24 in
  let (hi30, lo30) = MULX_64 a3 b0 in
  let (cf31, q3) = ADCX_64 p3 lo30 false in
  let (of31, t34) = ADOX_64 p4 hi30 false in
  let (hi31, lo31) = MULX_64 a3 b1 in
  let (cf32, q4) = ADCX_64 t34 lo31 cf31 in
  let (of32, t35) = ADOX_64 p5 hi31 of31 in
  let (hi32, lo32) = MULX_64 a3 b2 in
  let (cf33, q5) = ADCX_64 t35 lo32 cf32 in
  let (of33, t36) = ADOX_64 p6 hi32 of32 in
  let (hi33, lo33) = MULX_64 a3 b3 in
  let (cf34, q6) = ADCX_64 t36 lo33 cf33 in
  let (_of34, u37) = ADOX_64 W64.zero hi33 of33 in
  let (_cf35, q7) = ADCX_64 u37 W64.zero cf34 in
  val8 r0 s1 p2 q3 q4 q5 q6 q7 = val4 a0 a1 a2 a3 * val4 b0 b1 b2 b3.
proof.
  have hrow0 := row0_mul_eq a0 b0 b1 b2 b3; move: hrow0.
  case (MULX_64 a0 b0) => r1_0 r0 /=; case (MULX_64 a0 b1) => r2_0 lo01 /=; case (ADCX_64 r1_0 lo01 false) => cf01 r1 /=.
  case (MULX_64 a0 b2) => r3_0 lo02 /=; case (ADCX_64 r2_0 lo02 cf01) => cf02 r2 /=.
  case (MULX_64 a0 b3) => r4_0 lo03 /=; case (ADCX_64 r3_0 lo03 cf02) => cf03 r3 /=; case (ADCX_64 r4_0 W64.zero cf03) => _cf04 r4 /= [_ hr0].
  have hrow1 := row_madd_eq r1 r2 r3 r4 a1 b0 b1 b2 b3; move: hrow1.
  case (MULX_64 a1 b0) => hi10 lo10 /=; case (ADCX_64 r1 lo10 false) => cf11 s1 /=; case (ADOX_64 r2 hi10 false) => of11 t12 /=.
  case (MULX_64 a1 b1) => hi11 lo11 /=; case (ADCX_64 t12 lo11 cf11) => cf12 s2 /=; case (ADOX_64 r3 hi11 of11) => of12 t13 /=.
  case (MULX_64 a1 b2) => hi12 lo12 /=; case (ADCX_64 t13 lo12 cf12) => cf13 s3 /=; case (ADOX_64 r4 hi12 of12) => of13 t14 /=.
  case (MULX_64 a1 b3) => hi13 lo13 /=; case (ADCX_64 t14 lo13 cf13) => cf14 s4 /=; case (ADOX_64 W64.zero hi13 of13) => _of14 u15 /=; case (ADCX_64 u15 W64.zero cf14) => _cf15 s5 /= [_ [_ hs1]].
  have hrow2 := row_madd_eq s2 s3 s4 s5 a2 b0 b1 b2 b3; move: hrow2.
  case (MULX_64 a2 b0) => hi20 lo20 /=; case (ADCX_64 s2 lo20 false) => cf21 p2 /=; case (ADOX_64 s3 hi20 false) => of21 t23 /=.
  case (MULX_64 a2 b1) => hi21 lo21 /=; case (ADCX_64 t23 lo21 cf21) => cf22 p3 /=; case (ADOX_64 s4 hi21 of21) => of22 t24 /=.
  case (MULX_64 a2 b2) => hi22 lo22 /=; case (ADCX_64 t24 lo22 cf22) => cf23 p4 /=; case (ADOX_64 s5 hi22 of22) => of23 t25 /=.
  case (MULX_64 a2 b3) => hi23 lo23 /=; case (ADCX_64 t25 lo23 cf23) => cf24 p5 /=; case (ADOX_64 W64.zero hi23 of23) => _of24 u26 /=; case (ADCX_64 u26 W64.zero cf24) => _cf25 p6 /= [_ [_ hp2]].
  have hrow3 := row_madd_eq p3 p4 p5 p6 a3 b0 b1 b2 b3; move: hrow3.
  case (MULX_64 a3 b0) => hi30 lo30 /=; case (ADCX_64 p3 lo30 false) => cf31 q3 /=; case (ADOX_64 p4 hi30 false) => of31 t34 /=.
  case (MULX_64 a3 b1) => hi31 lo31 /=; case (ADCX_64 t34 lo31 cf31) => cf32 q4 /=; case (ADOX_64 p5 hi31 of31) => of32 t35 /=.
  case (MULX_64 a3 b2) => hi32 lo32 /=; case (ADCX_64 t35 lo32 cf32) => cf33 q5 /=; case (ADOX_64 p6 hi32 of32) => of33 t36 /=.
  case (MULX_64 a3 b3) => hi33 lo33 /=; case (ADCX_64 t36 lo33 cf33) => cf34 q6 /=; case (ADOX_64 W64.zero hi33 of33) => _of34 u37 /=; case (ADCX_64 u37 W64.zero cf34) => _cf35 q7 /= [_ [_ hq3]].
  exact (mul4x4_combine a0 a1 a2 a3 b0 b1 b2 b3 r0 r1 r2 r3 r4 s1 s2 s3 s4 s5 p2 p3 p4 p5 p6 q3 q4 q5 q6 q7 hr0 hs1 hp2 hq3).
qed.

lemma mul4x4_varB_eq (a0 a1 a2 a3 b0 b1 b2 b3 : W64.t) :
  let (r1_0, r0) = MULX_64 a0 b0 in
  let (r2_0, lo01) = MULX_64 a0 b1 in
  let (cf01, r1) = ADCX_64 r1_0 lo01 false in
  let (r3_0, lo02) = MULX_64 a0 b2 in
  let (cf02, r2) = ADCX_64 r2_0 lo02 cf01 in
  let (r4_0, lo03) = MULX_64 a0 b3 in
  let (cf03, r3) = ADCX_64 r3_0 lo03 cf02 in
  let (_cf04, r4) = ADCX_64 r4_0 W64.zero cf03 in
  let (hi10, lo10) = MULX_64 a1 b0 in
  let (cf11, s1) = ADCX_64 r1 lo10 false in
  let (of11, t12) = ADOX_64 r2 hi10 false in
  let (hi11, lo11) = MULX_64 a1 b1 in
  let (cf12, s2) = ADCX_64 t12 lo11 cf11 in
  let (of12, t13) = ADOX_64 r3 hi11 of11 in
  let (hi12, lo12) = MULX_64 a1 b2 in
  let (cf13, s3) = ADCX_64 t13 lo12 cf12 in
  let (of13, t14) = ADOX_64 r4 hi12 of12 in
  let (hi13, lo13) = MULX_64 a1 b3 in
  let (cf14, s4) = ADCX_64 t14 lo13 cf13 in
  let (_of14, u15) = ADOX_64 hi13 W64.zero of13 in
  let (_cf15, s5) = ADCX_64 u15 W64.zero cf14 in
  let (hi20, lo20) = MULX_64 a2 b0 in
  let (cf21, p2) = ADCX_64 s2 lo20 false in
  let (of21, t23) = ADOX_64 s3 hi20 false in
  let (hi21, lo21) = MULX_64 a2 b1 in
  let (cf22, p3) = ADCX_64 t23 lo21 cf21 in
  let (of22, t24) = ADOX_64 s4 hi21 of21 in
  let (hi22, lo22) = MULX_64 a2 b2 in
  let (cf23, p4) = ADCX_64 t24 lo22 cf22 in
  let (of23, t25) = ADOX_64 s5 hi22 of22 in
  let (hi23, lo23) = MULX_64 a2 b3 in
  let (cf24, p5) = ADCX_64 t25 lo23 cf23 in
  let (_of24, u26) = ADOX_64 hi23 W64.zero of23 in
  let (_cf25, p6) = ADCX_64 u26 W64.zero cf24 in
  let (hi30, lo30) = MULX_64 a3 b0 in
  let (cf31, q3) = ADCX_64 p3 lo30 false in
  let (of31, t34) = ADOX_64 p4 hi30 false in
  let (hi31, lo31) = MULX_64 a3 b1 in
  let (cf32, q4) = ADCX_64 t34 lo31 cf31 in
  let (of32, t35) = ADOX_64 p5 hi31 of31 in
  let (hi32, lo32) = MULX_64 a3 b2 in
  let (cf33, q5) = ADCX_64 t35 lo32 cf32 in
  let (of33, t36) = ADOX_64 p6 hi32 of32 in
  let (hi33, lo33) = MULX_64 a3 b3 in
  let (cf34, q6) = ADCX_64 t36 lo33 cf33 in
  let (_of34, u37) = ADOX_64 hi33 W64.zero of33 in
  let (_cf35, q7) = ADCX_64 u37 W64.zero cf34 in
  val8 r0 s1 p2 q3 q4 q5 q6 q7 = val4 a0 a1 a2 a3 * val4 b0 b1 b2 b3.
proof.
  have hm := mul4x4_varA_eq a0 a1 a2 a3 b0 b1 b2 b3.
  move: hm.
  case (MULX_64 a0 b0) => r1_0 r0 /=; case (MULX_64 a0 b1) => r2_0 lo01 /=; case (ADCX_64 r1_0 lo01 false) => cf01 r1 /=.
  case (MULX_64 a0 b2) => r3_0 lo02 /=; case (ADCX_64 r2_0 lo02 cf01) => cf02 r2 /=.
  case (MULX_64 a0 b3) => r4_0 lo03 /=; case (ADCX_64 r3_0 lo03 cf02) => cf03 r3 /=; case (ADCX_64 r4_0 W64.zero cf03) => _cf04 r4 /=.
  case (MULX_64 a1 b0) => hi10 lo10 /=; case (ADCX_64 r1 lo10 false) => cf11 s1 /=; case (ADOX_64 r2 hi10 false) => of11 t12 /=.
  case (MULX_64 a1 b1) => hi11 lo11 /=; case (ADCX_64 t12 lo11 cf11) => cf12 s2 /=; case (ADOX_64 r3 hi11 of11) => of12 t13 /=.
  case (MULX_64 a1 b2) => hi12 lo12 /=; case (ADCX_64 t13 lo12 cf12) => cf13 s3 /=; case (ADOX_64 r4 hi12 of12) => of13 t14 /=.
  case (MULX_64 a1 b3) => hi13 lo13 /=; case (ADCX_64 t14 lo13 cf13) => cf14 s4 /=.
  rewrite -(adox_zero_comm hi13 of13).
  case (ADOX_64 hi13 W64.zero of13) => _of14 u15 /=; case (ADCX_64 u15 W64.zero cf14) => _cf15 s5 /=.
  case (MULX_64 a2 b0) => hi20 lo20 /=; case (ADCX_64 s2 lo20 false) => cf21 p2 /=; case (ADOX_64 s3 hi20 false) => of21 t23 /=.
  case (MULX_64 a2 b1) => hi21 lo21 /=; case (ADCX_64 t23 lo21 cf21) => cf22 p3 /=; case (ADOX_64 s4 hi21 of21) => of22 t24 /=.
  case (MULX_64 a2 b2) => hi22 lo22 /=; case (ADCX_64 t24 lo22 cf22) => cf23 p4 /=; case (ADOX_64 s5 hi22 of22) => of23 t25 /=.
  case (MULX_64 a2 b3) => hi23 lo23 /=; case (ADCX_64 t25 lo23 cf23) => cf24 p5 /=.
  rewrite -(adox_zero_comm hi23 of23).
  case (ADOX_64 hi23 W64.zero of23) => _of24 u26 /=; case (ADCX_64 u26 W64.zero cf24) => _cf25 p6 /=.
  case (MULX_64 a3 b0) => hi30 lo30 /=; case (ADCX_64 p3 lo30 false) => cf31 q3 /=; case (ADOX_64 p4 hi30 false) => of31 t34 /=.
  case (MULX_64 a3 b1) => hi31 lo31 /=; case (ADCX_64 t34 lo31 cf31) => cf32 q4 /=; case (ADOX_64 p5 hi31 of31) => of32 t35 /=.
  case (MULX_64 a3 b2) => hi32 lo32 /=; case (ADCX_64 t35 lo32 cf32) => cf33 q5 /=; case (ADOX_64 p6 hi32 of32) => of33 t36 /=.
  case (MULX_64 a3 b3) => hi33 lo33 /=; case (ADCX_64 t36 lo33 cf33) => cf34 q6 /=.
  by rewrite -(adox_zero_comm hi33 of33).
qed.
