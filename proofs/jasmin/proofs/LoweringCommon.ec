require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Common.

(* Direct reductions for lowered x86-64 instructions back to typing semantics *)
lemma MOV_64E (x : W64.t) : MOV_64 x = x by done.

lemma CMOVcc_64E (b : bool) (x y : W64.t) :
  CMOVcc_64 b x y = (if b then x else y) by done.

lemma NOT_64E (x : W64.t) : NOT_64 x = W64.invw x by done.

lemma NEG_64_val (x : W64.t) : (NEG_64 x).`6 = -x by done.

lemma AND_64_val (x y : W64.t) : (AND_64 x y).`6 = (x `&` y) by done.

lemma OR_64_val (x y : W64.t) : (OR_64 x y).`6 = (x `|` y) by done.

lemma XOR_64_val (x y : W64.t) : (XOR_64 x y).`6 = (x `^` y) by done.

lemma DEC_64_val (x : W64.t) : (DEC_64 x).`5 = x - W64.of_int 1 by done.

lemma IMULr_64_val (x y : W64.t) : (IMULr_64 x y).`6 = x * y by done.

lemma TEST_64_self_zf (x : W64.t) :
  (TEST_64 x x).`5 = (x = W64.zero) by exact (test_self_zf x).

lemma CMP_64_uGT (x y : W64.t) :
  _uGT (CMP_64 x y).`1 (CMP_64 x y).`2 (CMP_64 x y).`3 (CMP_64 x y).`5 = (y \ult x).
proof.
  rewrite /_uGT /_uLE /CMP_64 /W64.ALU.CMP_64 /W64.ALU.rflags_of_aluop /W64.ALU.ZF_of /=.
  rewrite W64.ultE W64.to_uint_eq W64.to_uint0 /=.
  have ? := to_uint_bound x; have ? := to_uint_bound y.
  case (y \ule x) => hyx.
  - rewrite W64.to_uintB //=; move: hyx; rewrite W64.uleE; smt().
  - have hlt : W64.to_uint x < W64.to_uint y by move: hyx; rewrite W64.uleE; smt().
    have hneq : W64.to_uint (x - y) <> W64.to_uint x - W64.to_uint y.
    + have ? := to_uint_bound (x - y); smt().
    have hnz : W64.to_uint (x - y) <> 0.
    + rewrite W64.to_uintD W64.to_uintN W64_mod; smt().
    by rewrite hneq hnz /=; smt().
qed.

lemma ADC_64_val (x y : W64.t) (c : bool) :
  (ADC_64 x y c).`6 = (W64.addc x y c).`2.
proof.
  rewrite /ADC_64 /W64.ALU.ADC_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /W64.ALU.add_carry /=.
  rewrite W64.addcE /=.
  apply W64.to_uint_eq.
  rewrite !W64.of_uintK !W64.to_uintD !W64.of_uintK.
  by rewrite modzDml modzDmr.
qed.

lemma w64_of_int0 : W64.of_int 0 = W64.zero.
proof. by apply W64.to_uint_eq; rewrite W64.of_uintK /=. qed.

lemma ADC_64_cf (x y : W64.t) (c : bool) :
  (ADC_64 x y c).`2 = (W64.addc x y c).`1.
proof.
  have hp := addc_eq x y c.
  have hv := ADC_64_val x y c.
  move: hp hv.
  rewrite /ADC_64 /W64.ALU.ADC_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /=.
  case (W64.addc x y c) => cout sum /= heq hval.
  have -> : W64.ALU.add_carry (W64.to_uint x) (W64.to_uint y) (b2i c) = sum by exact hval.
  rewrite /b2i; case cout => /=; smt().
qed.

lemma ADD_64_add (x y : W64.t) : (ADD_64 x y).`6 = x + y.
proof. by rewrite /ADD_64 /W64.ALU.ADD_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /=. qed.

lemma ADD_64_val (x y : W64.t) :
  (ADD_64 x y).`6 = (W64.addc x y false).`2.
proof.
  rewrite ADD_64_add W64.addcE /= b2i0.
  apply W64.to_uint_eq; rewrite !W64.to_uintD W64.of_uintK /=.
  by rewrite modz_mod.
qed.

lemma ADD_64_cf (x y : W64.t) :
  (ADD_64 x y).`2 = (W64.addc x y false).`1.
proof.
  have hp := addc_eq x y false.
  have hv := ADD_64_val x y.
  move: hp hv.
  rewrite /ADD_64 /W64.ALU.ADD_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /= b2i0 /=.
  case (W64.addc x y false) => cout sum /= heq hval.
  rewrite hval; case cout => /=; smt().
qed.

lemma SBB_64_val (x y : W64.t) (c : bool) :
  (SBB_64 x y c).`6 = (sbb_64 x y c).`2.
proof.
  rewrite /SBB_64 /W64.ALU.SBB_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /W64.ALU.sub_borrow /=.
  rewrite W64.subcE /=.
  apply W64.to_uint_eq.
  rewrite !W64.of_uintK !W64.to_uintD !W64.to_uintN !W64.to_uintD !W64.of_uintK.
  rewrite !W64_mod.
  smt().
qed.

lemma SBB_64_cf (x y : W64.t) (c : bool) :
  (SBB_64 x y c).`2 = (sbb_64 x y c).`1.
proof.
  have hp := subc_eq x y c.
  have hv := SBB_64_val x y c.
  move: hp hv.
  rewrite /SBB_64 /W64.ALU.SBB_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /=.
  case (sbb_64 x y c) => bout diff /= heq hval.
  have -> : W64.ALU.sub_borrow (W64.to_uint x) (W64.to_uint y) (b2i c) = diff by exact hval.
  rewrite /b2i; case bout => /=; smt().
qed.

lemma SUB_64_sub (x y : W64.t) : (SUB_64 x y).`6 = x - y.
proof. by rewrite /SUB_64 /W64.ALU.SUB_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /=. qed.

lemma SUB_64_val (x y : W64.t) :
  (SUB_64 x y).`6 = (sbb_64 x y false).`2.
proof.
  rewrite SUB_64_sub W64.subcE /= b2i0.
  apply W64.to_uint_eq; rewrite !W64.to_uintD !W64.to_uintN !W64.to_uintD W64.of_uintK /=.
  by smt(modz_mod).
qed.

lemma SUB_64_cf (x y : W64.t) :
  (SUB_64 x y).`2 = (sbb_64 x y false).`1.
proof.
  have hp := subc_eq x y false.
  have hv := SUB_64_val x y.
  move: hp hv.
  rewrite /SUB_64 /W64.ALU.SUB_64 /W64.ALU.rflags_of_aluop_w /W64.ALU.rflags_of_aluop /flags_w /= b2i0 /=.
  case (sbb_64 x y false) => bout diff /= heq hval.
  rewrite hval; case bout => /=; smt().
qed.

lemma SHL_64_val (x : W64.t) (k : int) :
  1 <= k < 64 =>
  (SHL_64 x (W8.of_int k)).`6 = (x `<<` W8.of_int k).
proof.
  move=> hk.
  have h1 : W8.to_uint (W8.of_int k) = k by rewrite W8.of_uintK modz_small // /#.
  rewrite /SHL_64 /W64.SHIFT.rflags_OF /W64.shift_mask h1 /= modz_small 1:/# /=.
  have -> : (k = 0) = false by smt().
  by rewrite /= /W64.(`<<`) h1.
qed.

lemma SHR_64_val (x : W64.t) (k : int) :
  1 <= k < 64 =>
  (SHR_64 x (W8.of_int k)).`6 = (x `>>` W8.of_int k).
proof.
  move=> hk.
  have h1 : W8.to_uint (W8.of_int k) = k by rewrite W8.of_uintK modz_small // /#.
  rewrite /SHR_64 /W64.SHIFT.rflags_OF /W64.shift_mask h1 /= modz_small 1:/# /=.
  have -> : (k = 0) = false by smt().
  by rewrite /= /W64.(`>>`) h1.
qed.

lemma SAR_64_val (x : W64.t) (k : int) :
  1 <= k < 64 =>
  (SAR_64 x (W8.of_int k)).`6 = (x `|>>` W8.of_int k).
proof.
  move=> hk.
  have h1 : W8.to_uint (W8.of_int k) = k by rewrite W8.of_uintK modz_small // /#.
  rewrite /SAR_64 /W64.SHIFT.rflags_OF /W64.shift_mask h1 /= modz_small 1:/# /=.
  have -> : (k = 0) = false by smt().
  by rewrite /= /W64.(`|>>`) h1.
qed.

lemma SHL_64_1  (x : W64.t) : (SHL_64 x (W8.of_int 1)).`6  = (x `<<` W8.of_int 1)  by exact (SHL_64_val x 1 _).
lemma SHL_64_2  (x : W64.t) : (SHL_64 x (W8.of_int 2)).`6  = (x `<<` W8.of_int 2)  by exact (SHL_64_val x 2 _).
lemma SHL_64_4  (x : W64.t) : (SHL_64 x (W8.of_int 4)).`6  = (x `<<` W8.of_int 4)  by exact (SHL_64_val x 4 _).
lemma SHL_64_6  (x : W64.t) : (SHL_64 x (W8.of_int 6)).`6  = (x `<<` W8.of_int 6)  by exact (SHL_64_val x 6 _).
lemma SHL_64_32 (x : W64.t) : (SHL_64 x (W8.of_int 32)).`6 = (x `<<` W8.of_int 32) by exact (SHL_64_val x 32 _).
lemma SHL_64_56 (x : W64.t) : (SHL_64 x (W8.of_int 56)).`6 = (x `<<` W8.of_int 56) by exact (SHL_64_val x 56 _).
lemma SHL_64_58 (x : W64.t) : (SHL_64 x (W8.of_int 58)).`6 = (x `<<` W8.of_int 58) by exact (SHL_64_val x 58 _).
lemma SHL_64_60 (x : W64.t) : (SHL_64 x (W8.of_int 60)).`6 = (x `<<` W8.of_int 60) by exact (SHL_64_val x 60 _).
lemma SHL_64_62 (x : W64.t) : (SHL_64 x (W8.of_int 62)).`6 = (x `<<` W8.of_int 62) by exact (SHL_64_val x 62 _).

lemma SHR_64_1  (x : W64.t) : (SHR_64 x (W8.of_int 1)).`6  = (x `>>` W8.of_int 1)  by exact (SHR_64_val x 1 _).
lemma SHR_64_2  (x : W64.t) : (SHR_64 x (W8.of_int 2)).`6  = (x `>>` W8.of_int 2)  by exact (SHR_64_val x 2 _).
lemma SHR_64_4  (x : W64.t) : (SHR_64 x (W8.of_int 4)).`6  = (x `>>` W8.of_int 4)  by exact (SHR_64_val x 4 _).
lemma SHR_64_6  (x : W64.t) : (SHR_64 x (W8.of_int 6)).`6  = (x `>>` W8.of_int 6)  by exact (SHR_64_val x 6 _).
lemma SHR_64_32 (x : W64.t) : (SHR_64 x (W8.of_int 32)).`6 = (x `>>` W8.of_int 32) by exact (SHR_64_val x 32 _).
lemma SHR_64_56 (x : W64.t) : (SHR_64 x (W8.of_int 56)).`6 = (x `>>` W8.of_int 56) by exact (SHR_64_val x 56 _).
lemma SHR_64_58 (x : W64.t) : (SHR_64 x (W8.of_int 58)).`6 = (x `>>` W8.of_int 58) by exact (SHR_64_val x 58 _).
lemma SHR_64_60 (x : W64.t) : (SHR_64 x (W8.of_int 60)).`6 = (x `>>` W8.of_int 60) by exact (SHR_64_val x 60 _).
lemma SHR_64_62 (x : W64.t) : (SHR_64 x (W8.of_int 62)).`6 = (x `>>` W8.of_int 62) by exact (SHR_64_val x 62 _).
lemma SHR_64_63 (x : W64.t) : (SHR_64 x (W8.of_int 63)).`6 = (x `>>` W8.of_int 63) by exact (SHR_64_val x 63 _).

lemma SAR_64_62 (x : W64.t) : (SAR_64 x (W8.of_int 62)).`6 = (x `|>>` W8.of_int 62) by exact (SAR_64_val x 62 _).
lemma SAR_64_63 (x : W64.t) : (SAR_64 x (W8.of_int 63)).`6 = (x `|>>` W8.of_int 63) by exact (SAR_64_val x 63 _).

lemma addr0_w64 (x : W64.t) : x + W64.of_int 0 = x.
proof.
  apply W64.to_uint_eq; rewrite W64.to_uintD W64.of_uintK /=.
  have := to_uint_bound x; rewrite /W; smt().
qed.

lemma sub0_w64 (x : W64.t) : W64.of_int 0 - x = -x.
proof.
  apply W64.to_uint_eq; rewrite W64.to_uintD W64.of_uintK /=.
  have := to_uint_bound (-x); rewrite /W; smt().
qed.

lemma ADCX_64_cf_eq (x y : W64.t) (c : bool) :
  (ADCX_64 x y c).`1 = (W64.addc x y c).`1 by done.
lemma ADCX_64_val_eq (x y : W64.t) (c : bool) :
  (ADCX_64 x y c).`2 = (W64.addc x y c).`2 by done.

lemma addc_false_val (x y : W64.t) :
  (W64.addc x y false).`2 = x + y.
proof. by rewrite -ADD_64_val ADD_64_add. qed.

lemma subc_false_val (x y : W64.t) :
  (W64.subc x y false).`2 = x - y.
proof. by rewrite -SUB_64_val SUB_64_sub. qed.

lemma ADD_64_cf_eq (x y : W64.t) :
  (ADD_64 x y).`2 = W64.addc_carry x y false by rewrite ADD_64_cf.

lemma ADC_64_cf_eq (x y : W64.t) (c : bool) :
  (ADC_64 x y c).`2 = W64.addc_carry x y c by rewrite ADC_64_cf.

lemma SUB_64_cf_eq (x y : W64.t) :
  (SUB_64 x y).`2 = W64.subc_borrow x y false by rewrite SUB_64_cf.

lemma SBB_64_cf_eq (x y : W64.t) (c : bool) :
  (SBB_64 x y c).`2 = W64.subc_borrow x y c by rewrite SBB_64_cf.

lemma w64_of_int_neg1 : W64.of_int 18446744073709551615 = W64.of_int (-1).
proof. by apply W64.to_uint_eq; rewrite !W64.of_uintK /=. qed.

lemma SHRD_64_62 (lo hi : W64.t) :
  (SHRD_64 lo hi (W8.of_int 62)).`6 = (lo `>>` W8.of_int 62) `|` (hi `<<` W8.of_int 2).
proof.
  have hdisj : (lo `>>>` 62) `&` (hi `<<<` 2) = W64.zero by apply W64.shrw_shlw_disjoint => //.
  have h62 : W8.to_uint (W8.of_int 62) = 62 by rewrite W8.of_uintK /=.
  have h1 : (SHRD_64 lo hi (W8.of_int 62)).`6 = (lo `>>>` 62) +^ (hi `<<<` 2).
  - by rewrite /SHRD_64 /W64.SHIFT.rflags_OF /W64.shift_mask h62 /=.
  rewrite h1 -(W64.shr_shrw 62 lo _) 1:// -(W64.shl_shlw 2 hi _) 1://.
  rewrite W64.orw_xorw.
  have hdisj' : (lo `>>` W8.of_int 62) `&` (hi `<<` W8.of_int 2) = W64.zero.
  - by rewrite (W64.shr_shrw 62 lo _) 1:// (W64.shl_shlw 2 hi _) 1:// hdisj.
  by rewrite hdisj' W64.xorw0.
qed.

hint simplify (
  MOV_64E, CMOVcc_64E, NOT_64E, NEG_64_val, AND_64_val, OR_64_val, XOR_64_val,
  DEC_64_val, IMULr_64_val, CMP_64_uGT,
  ADD_64_add, addc_false_val, ADD_64_cf_eq,
  ADC_64_val, ADC_64_cf_eq, ADCX_64_cf_eq, ADCX_64_val_eq,
  SUB_64_sub, subc_false_val, SUB_64_cf_eq,
  SBB_64_val, SBB_64_cf_eq,
  SHL_64_1, SHL_64_2, SHL_64_4, SHL_64_6, SHL_64_32, SHL_64_56, SHL_64_58, SHL_64_60, SHL_64_62,
  SHR_64_1, SHR_64_2, SHR_64_4, SHR_64_6, SHR_64_32, SHR_64_56, SHR_64_58, SHR_64_60, SHR_64_62, SHR_64_63,
  SAR_64_62, SAR_64_63,
  SHRD_64_62,
  set0_64E
).
