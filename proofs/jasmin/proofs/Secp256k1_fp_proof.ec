require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array8 Common Secp256k1_fp.

(* secp256k1 base field constants: p = 2^256 - K *)
abbrev K1_P_C  : int = 4294968273.
abbrev K1_P0   : int = 18446744069414583343.
abbrev K1_P123 : int = 18446744073709551615.
op P_K1        : int = W4 - K1_P_C.

lemma P_K1_pos : 0 < P_K1 by rewrite /P_K1 /W4 /W3 /W2 /W.
lemma P_K1_limbs :
  val4 (W64.of_int K1_P0) (W64.of_int K1_P123) (W64.of_int K1_P123) (W64.of_int K1_P123) = P_K1.
proof.
  by rewrite /val4 !W64.of_uintK /P_K1 /W4 /W3 /W2 W64_mod /W.
qed.

(* 1. mulx_u64 *)
lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ Secp256k1_fp.M.mulx_u64 :
    m_rdx = m0 /\ x = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  proc; wp; skip => />.
  exact mulx_eq.
qed.

(* 2. L3: fp_canon *)
lemma fp_canon_spec (a0 : W64.t Array4.t) :
  phoare [ Secp256k1_fp.M.fp_canon :
    a = a0 ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = val4_arr a0 %% P_K1
  ] = 1%r.
proof.
  proc; wp; skip => />.
  rewrite set0_64E /=.
  have hc := add4_chain a0.[0] a0.[1] a0.[2] a0.[3]
               (W64.of_int K1_P_C) W64.zero W64.zero W64.zero false.
  move: hc;
  case (ADCX_64 a0.[0] (W64.of_int K1_P_C) false) => cf0 t0 /=;
  case (ADCX_64 a0.[1] W64.zero cf0) => cf1 t1 /=;
  case (ADCX_64 a0.[2] W64.zero cf1) => cf2 t2 /=;
  case (ADCX_64 a0.[3] W64.zero cf2) => cf3 t3 /= heq.
  have hval_c : val4 (W64.of_int K1_P_C) W64.zero W64.zero W64.zero = K1_P_C.
  - by rewrite /val4 W64.of_uintK !W64.to_uint0 W64_mod /W.
  have ha_bnd := val4_arr_bounds a0.
  have ht_bnd := val4_bounds t0 t1 t2 t3.
  have heq' : val4 t0 t1 t2 t3 + W4 * b2i cf3 = val4_arr a0 + K1_P_C.
  - by rewrite heq hval_c /val4_arr b2i0 /=.
  rewrite /val4_arr !get_setE //=.
  case cf3 => hcf.
  - have hval : val4 t0 t1 t2 t3 = val4_arr a0 - P_K1.
    + rewrite /P_K1; move: heq'; rewrite hcf b2i1 /=; smt().
    have hbnd : 0 <= val4 t0 t1 t2 t3 < P_K1.
    + move: ha_bnd ht_bnd; rewrite hval /P_K1 /W4 /W3 /W2 /W; smt().
    split; first by smt().
    apply (mod_cong_shift _ _ (-1) P_K1 hbnd); rewrite /val4_arr in hval; smt().
  - have hbnd : 0 <= val4 a0.[0] a0.[1] a0.[2] a0.[3] < P_K1.
    + move: ha_bnd ht_bnd heq'; rewrite hcf b2i0 /= /P_K1 /val4_arr; smt().
    split; first by smt().
    by rewrite modz_small; smt().
qed.

(* 3. fp_add_inner & T1: sfj_k1_fp_add *)
lemma fp_add_inner_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_fp.M.fp_add_inner :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr a0 + val4_arr b0) %% P_K1
  ] = 1%r.
proof.
  proc.
  ecall (fp_canon_spec a).
  wp; skip => />.
  rewrite !set0_64E /=.
  have hc1 := add4_chain a0.[0] a0.[1] a0.[2] a0.[3] b0.[0] b0.[1] b0.[2] b0.[3] false.
  move: hc1;
  case (ADCX_64 a0.[0] b0.[0] false) => c1 s0 /=;
  case (ADCX_64 a0.[1] b0.[1] c1) => c2 s1 /=;
  case (ADCX_64 a0.[2] b0.[2] c2) => c3 s2 /=;
  case (ADCX_64 a0.[3] b0.[3] c3) => cf1 s3 /= heq1.
  have hc2 := add4_chain s0 s1 s2 s3
                (if cf1 then W64.of_int K1_P_C else W64.zero)
                W64.zero W64.zero W64.zero false.
  move: hc2;
  case (ADCX_64 s0 (if cf1 then W64.of_int K1_P_C else W64.zero) false) => d1 t0 /=;
  case (ADCX_64 s1 W64.zero d1) => d2 t1 /=;
  case (ADCX_64 s2 W64.zero d2) => d3 t2 /=;
  case (ADCX_64 s3 W64.zero d3) => cf2 t3 /= heq2.
  have ha_bnd := val4_arr_bounds a0; have hb_bnd := val4_arr_bounds b0.
  have hs_bnd := val4_bounds s0 s1 s2 s3; have ht_bnd := val4_bounds t0 t1 t2 t3.
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have hm1 : W64.to_uint (if cf1 then W64.of_int K1_P_C else W64.zero) = b2i cf1 * K1_P_C.
  - by case cf1; [rewrite b2i1 hKc | rewrite b2i0 W64.to_uint0].
  have heq1' : val4 s0 s1 s2 s3 + W4 * b2i cf1 = val4_arr a0 + val4_arr b0.
  - by move: heq1; rewrite b2i0 /= /val4_arr; smt().
  have heq2' : val4 t0 t1 t2 t3 + W4 * b2i cf2 = val4 s0 s1 s2 s3 + b2i cf1 * K1_P_C.
  - by move: heq2; rewrite /val4 !W64.to_uint0 b2i0 /= hm1; smt().
  have hcf2_imp : cf2 => cf1.
  - move=> h; move: heq2'; rewrite h b2i1 /=; case cf1 => //=; smt().
  have hadd0_no_ovf : cf2 => W64.to_uint t0 + K1_P_C < W.
  - move=> h; have h1 := hcf2_imp h.
    have ht_small : val4 t0 t1 t2 t3 < K1_P_C by move: heq2'; rewrite h h1 b2i1 /=; smt().
    have ? : W64.to_uint t0 <= val4 t0 t1 t2 t3.
    + have ? := to_uint_bound t1; have ? := to_uint_bound t2; have ? := to_uint_bound t3.
      rewrite /val4 /W3 /W2 /W; smt().
    rewrite /W; smt().
  have hfinal_val :
    val4 (t0 + (if cf2 then W64.of_int K1_P_C else W64.zero)) t1 t2 t3 =
    val4_arr a0 + val4_arr b0 - (b2i cf1 + b2i cf2) * P_K1.
  - case cf2 => hcf2.
    + have h0 : W64.to_uint (t0 + W64.of_int K1_P_C) = W64.to_uint t0 + K1_P_C.
      * rewrite add64_eq; [rewrite hKc; exact (hadd0_no_ovf hcf2) | rewrite hKc //].
      rewrite /val4 h0 /P_K1; move: heq1' heq2'; rewrite hcf2 (hcf2_imp hcf2) !b2i1 /=; smt().
    + rewrite W64.addr0_s /val4; move: heq1' heq2'; rewrite hcf2 b2i0 /= /P_K1; smt().
  move=> out _ _ ->; rewrite /val4_arr !get_setE //= hfinal_val.
  have -> : (val4_arr a0 + val4_arr b0 - (b2i cf1 + b2i cf2) * P_K1) =
            (val4_arr a0 + val4_arr b0) + (-(b2i cf1 + b2i cf2)) * P_K1 by smt().
  by rewrite modzMDr /val4_arr.
qed.

lemma sfj_k1_fp_add_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_add :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; proc.
  wp; ecall (fp_add_inner_spec a b); wp; skip => />.
  rewrite !protect_64E !ptr_add_small //=.
  move=> out hbnd_lo hbnd_hi hmod.
  have ha :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint ap0)].[1 <- loadW64 m0 (W64.to_uint ap0 + 8)].[2 <- loadW64 m0 (W64.to_uint ap0 + 16)].[3 <- loadW64 m0 (W64.to_uint ap0 + 24)]) =
    load4_val m0 ap0 by rewrite /val4_arr /load4_val /load4 //=.
  have hb :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint bp0)].[1 <- loadW64 m0 (W64.to_uint bp0 + 8)].[2 <- loadW64 m0 (W64.to_uint bp0 + 16)].[3 <- loadW64 m0 (W64.to_uint bp0 + 24)]) =
    load4_val m0 bp0 by rewrite /val4_arr /load4_val /load4 //=.
  have hmem :
    storeW64
      (storeW64
        (storeW64
          (storeW64 m0 (W64.to_uint rp0) out.[0])
          (W64.to_uint rp0 + 8) out.[1])
        (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] =
    store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out).
  split; first by smt().
  split; first by rewrite hmod ha hb.
  move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

(* 4. fp_sub_inner & T2: sfj_k1_fp_sub *)
lemma fp_sub_inner_spec (a0 b0 : W64.t Array4.t) :
  phoare [ Secp256k1_fp.M.fp_sub_inner :
    a = a0 /\ b = b0 ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr a0 - val4_arr b0) %% P_K1
  ] = 1%r.
proof.
  proc.
  ecall (fp_canon_spec a).
  wp; skip => />.
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have hc1 := sub4_chain a0.[0] a0.[1] a0.[2] a0.[3] b0.[0] b0.[1] b0.[2] b0.[3] false.
  move: hc1;
  case (sbb_64 a0.[0] b0.[0] false) => c1 d0 /=;
  case (sbb_64 a0.[1] b0.[1] c1) => c2 d1 /=;
  case (sbb_64 a0.[2] b0.[2] c2) => c3 d2 /=;
  case (sbb_64 a0.[3] b0.[3] c3) => bf1 d3 /= heq1.
  have hc2 := sub4_chain d0 d1 d2 d3
                (if bf1 then W64.of_int K1_P_C else W64.zero)
                W64.zero W64.zero W64.zero false.
  move: hc2;
  case (sbb_64 d0 (if bf1 then W64.of_int K1_P_C else W64.zero) false) => e1 u0 /=;
  case (sbb_64 d1 W64.zero e1) => e2 u1 /=;
  case (sbb_64 d2 W64.zero e2) => e3 u2 /=;
  case (sbb_64 d3 W64.zero e3) => bf2 u3 /= heq2.
  have hc3 := sub4_chain u0 u1 u2 u3
                (if bf2 then W64.of_int K1_P_C else W64.zero)
                W64.zero W64.zero W64.zero false.
  move: hc3;
  case (sbb_64 u0 (if bf2 then W64.of_int K1_P_C else W64.zero) false) => f1 v0 /=;
  case (sbb_64 u1 W64.zero f1) => f2 v1 /=;
  case (sbb_64 u2 W64.zero f2) => f3 v2 /=;
  case (sbb_64 u3 W64.zero f3) => bf3 v3 /= heq3.
  have ha_bnd := val4_arr_bounds a0; have hb_bnd := val4_arr_bounds b0.
  have hd_bnd := val4_bounds d0 d1 d2 d3.
  have hu_bnd := val4_bounds u0 u1 u2 u3; have hv_bnd := val4_bounds v0 v1 v2 v3.
  have hm1 : W64.to_uint (if bf1 then W64.of_int K1_P_C else W64.zero) = b2i bf1 * K1_P_C.
  - by case bf1; [rewrite b2i1 hKc | rewrite b2i0 W64.to_uint0].
  have hm2 : W64.to_uint (if bf2 then W64.of_int K1_P_C else W64.zero) = b2i bf2 * K1_P_C.
  - by case bf2; [rewrite b2i1 hKc | rewrite b2i0 W64.to_uint0].
  have heq1' : val4 d0 d1 d2 d3 - W4 * b2i bf1 = val4_arr a0 - val4_arr b0.
  - by move: heq1; rewrite b2i0 /= /val4_arr; smt().
  have heq2' : val4 u0 u1 u2 u3 - W4 * b2i bf2 = val4 d0 d1 d2 d3 - b2i bf1 * K1_P_C.
  - by move: heq2; rewrite /val4 !W64.to_uint0 b2i0 /= hm1; smt().
  have heq3' : val4 v0 v1 v2 v3 - W4 * b2i bf3 = val4 u0 u1 u2 u3 - b2i bf2 * K1_P_C.
  - by move: heq3; rewrite /val4 !W64.to_uint0 b2i0 /= hm2; smt().
  have hbf2_imp : bf2 => bf1.
  - move=> h; move: heq2'; rewrite h b2i1 /=; case bf1 => //=; smt().
  have hbf3_false : !bf3.
  - move: heq2' heq3' hu_bnd hv_bnd hd_bnd; case bf2 => h2.
    + by rewrite (hbf2_imp h2) !b2i1 /= /W4 /W3 /W2 /W; smt().
    + by rewrite b2i0 /=; smt().
  move=> out _ _ ->; rewrite /val4_arr !get_setE //=.
  have -> : val4 v0 v1 v2 v3 = val4_arr a0 - val4_arr b0 + (b2i bf1 + b2i bf2) * P_K1.
  - move: heq1' heq2' heq3'; rewrite hbf3_false b2i0 /= /P_K1; smt().
  by rewrite modzMDr /val4_arr.
qed.

lemma sfj_k1_fp_sub_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_sub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; proc.
  wp; ecall (fp_sub_inner_spec a b); wp; skip => />.
  rewrite !protect_64E !ptr_add_small //=.
  move=> out hbnd_lo hbnd_hi hmod.
  have ha :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint ap0)].[1 <- loadW64 m0 (W64.to_uint ap0 + 8)].[2 <- loadW64 m0 (W64.to_uint ap0 + 16)].[3 <- loadW64 m0 (W64.to_uint ap0 + 24)]) =
    load4_val m0 ap0 by rewrite /val4_arr /load4_val /load4 //=.
  have hb :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint bp0)].[1 <- loadW64 m0 (W64.to_uint bp0 + 8)].[2 <- loadW64 m0 (W64.to_uint bp0 + 16)].[3 <- loadW64 m0 (W64.to_uint bp0 + 24)]) =
    load4_val m0 bp0 by rewrite /val4_arr /load4_val /load4 //=.
  have hmem :
    storeW64
      (storeW64
        (storeW64
          (storeW64 m0 (W64.to_uint rp0) out.[0])
          (W64.to_uint rp0 + 8) out.[1])
        (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] =
    store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out).
  split; first by smt().
  split; first by rewrite hmod ha hb.
  move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

(* 5. T3: sfj_k1_fp_neg *)
lemma sfj_k1_fp_neg_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_neg :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (- load4_val m0 ap0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap; proc.
  wp; ecall (fp_canon_spec p); last first.
  - by wp; ecall (fp_canon_spec a); wp; skip => />.
  wp; ecall (fp_canon_spec a); wp; skip => />.
  rewrite !protect_64E !ptr_add_small //=.
  have ha :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint ap0)].[1 <- loadW64 m0 (W64.to_uint ap0 + 8)].[2 <- loadW64 m0 (W64.to_uint ap0 + 16)].[3 <- loadW64 m0 (W64.to_uint ap0 + 24)]) =
    load4_val m0 ap0 by rewrite /val4_arr /load4_val /load4 //=.
  rewrite ha.
  move=> a' ha_lo ha_hi ha_mod.
  have hp_sub := sub4_chain (W64.of_int K1_P0) (W64.of_int K1_P123) (W64.of_int K1_P123) (W64.of_int K1_P123)
                   a'.[0] a'.[1] a'.[2] a'.[3] false.
  move: hp_sub;
  case (sbb_64 (W64.of_int K1_P0) a'.[0] false) => c1 d0 /=;
  case (sbb_64 (W64.of_int K1_P123) a'.[1] c1) => c2 d1 /=;
  case (sbb_64 (W64.of_int K1_P123) a'.[2] c2) => c3 d2 /=;
  case (sbb_64 (W64.of_int K1_P123) a'.[3] c3) => bf d3 /= heq.
  have hd_bnd := val4_bounds d0 d1 d2 d3.
  have [hbf hval_d] : !bf /\ val4 d0 d1 d2 d3 = P_K1 - val4_arr a'.
  - have heq' : val4 d0 d1 d2 d3 - W4 * b2i bf = P_K1 - val4_arr a'.
    + rewrite heq P_K1_limbs /val4_arr b2i0 /=; smt().
    have hnb : !bf by move: heq' hd_bnd ha_lo ha_hi; rewrite /W4 /W3 /W2 /W; smt().
    split => //; move: heq'; rewrite hnb b2i0 /=; smt().
  move=> out hout_lo hout_hi hout_mod.
  have hmem :
    storeW64
      (storeW64
        (storeW64
          (storeW64 m0 (W64.to_uint rp0) out.[0])
          (W64.to_uint rp0 + 8) out.[1])
        (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] =
    store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out).
  split; first by smt().
  split.
  - rewrite hout_mod /val4_arr !get_setE //= hval_d ha_mod.
    have -> : P_K1 - load4_val m0 ap0 %% P_K1 = - (load4_val m0 ap0 %% P_K1) + 1 * P_K1 by smt().
    by rewrite modzMDr modzNm.
  - move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

(* 6. sfj_k1_fp_cselect *)
lemma sfj_k1_fp_cselect_spec (m0 : global_mem_t) (rp0 ap0 bp0 cond0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_cselect :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 /\ cond = cond0 ==>
    load4 Glob.mem rp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; proc; wp; skip => />.
  rewrite !protect_64E !ptr_add_small //= test_self_zf /=.
  case (cond0 = W64.zero) => hc /=.
  - have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint rp0) (loadW64 m0 (W64.to_uint ap0)))
        (W64.to_uint rp0 + 8) (loadW64 m0 (W64.to_uint ap0 + 8)))
        (W64.to_uint rp0 + 16) (loadW64 m0 (W64.to_uint ap0 + 16)))
        (W64.to_uint rp0 + 24) (loadW64 m0 (W64.to_uint ap0 + 24)) =
      store4 m0 rp0 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                    (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24)) by done.
    rewrite !hmem store4_load4 /load4 //=.
    move=> j hj; exact (store4_frame m0 rp0 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                                     (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24)) j hj).
  - have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint rp0) (loadW64 m0 (W64.to_uint bp0)))
        (W64.to_uint rp0 + 8) (loadW64 m0 (W64.to_uint bp0 + 8)))
        (W64.to_uint rp0 + 16) (loadW64 m0 (W64.to_uint bp0 + 16)))
        (W64.to_uint rp0 + 24) (loadW64 m0 (W64.to_uint bp0 + 24)) =
      store4 m0 rp0 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                    (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) by done.
    rewrite !hmem store4_load4 /load4 //=.
    move=> j hj; exact (store4_frame m0 rp0 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                                     (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) j hj).
qed.

(* 7. L1 + L2: fp_reduce512 (total correctness for ALL 512-bit inputs r0 in [0, 2^512)) *)
lemma fp_reduce512_spec (r_in : W64.t Array8.t) :
  phoare [ Secp256k1_fp.M.fp_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = val8_arr r_in %% P_K1
  ] = 1%r.
proof.
  proc; inline M.mulx_u64; wp; ecall (fp_canon_spec out); wp; skip => />.
  rewrite !set0_64E /=.
  have hKc : W64.to_uint (W64.of_int K1_P_C) = K1_P_C by rewrite W64.of_uintK W64_mod /W.
  have hm1 := row_madd_eq r_in.[0] r_in.[1] r_in.[2] r_in.[3]
                          (W64.of_int K1_P_C) r_in.[4] r_in.[5] r_in.[6] r_in.[7].
  move: hm1.
  case (MULX_64 (W64.of_int K1_P_C) r_in.[4]) => hi0 lo0 /=;
  case (ADCX_64 r_in.[0] lo0 false) => cf0 s0 /=;
  case (ADOX_64 r_in.[1] hi0 false) => of0 t1 /=;
  case (MULX_64 (W64.of_int K1_P_C) r_in.[5]) => hi1 lo1 /=;
  case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
  case (ADOX_64 r_in.[2] hi1 of0) => of1 t2 /=;
  case (MULX_64 (W64.of_int K1_P_C) r_in.[6]) => hi2 lo2 /=;
  case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
  case (ADOX_64 r_in.[3] hi2 of1) => of2 t3 /=;
  case (MULX_64 (W64.of_int K1_P_C) r_in.[7]) => hi3 lo3 /=;
  case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
  case (ADOX_64 W64.zero hi3 of2) => _3 t4 /=;
  case (ADCX_64 t4 W64.zero cf3) => _4 s4 /= [_ [_ heq1]].
  have hs4_bnd : 0 <= W64.to_uint s4 <= K1_P_C.
  - have hlo := val4_bounds r_in.[0] r_in.[1] r_in.[2] r_in.[3].
    have hhi := val4_bounds r_in.[4] r_in.[5] r_in.[6] r_in.[7].
    have hs := val4_bounds s0 s1 s2 s3; have ? := to_uint_bound s4.
    move: heq1 hlo hhi hs; rewrite /val5 /W4 /W3 /W2 /W; smt().
  have hm2 := mulx_eq (W64.of_int K1_P_C) s4; move: hm2.
  case (MULX_64 (W64.of_int K1_P_C) s4) => hi4 lo4 /= em2.
  have hadd := add4_chain s0 s1 s2 s3 lo4 hi4 W64.zero W64.zero false; move: hadd.
  case (ADCX_64 s0 lo4 false) => ca0 u0 /=;
  case (ADCX_64 s1 hi4 ca0) => ca1 u1 /=;
  case (ADCX_64 s2 W64.zero ca1) => ca2 u2 /=;
  case (ADCX_64 s3 W64.zero ca2) => c_hi u3 /= heq2.
  have had0 := addc_eq u0 (if c_hi then W64.of_int K1_P_C else W64.zero) false; move: had0.
  case (adc_64 u0 (if c_hi then W64.of_int K1_P_C else W64.zero) false) => cb0 v0 /= eq0.
  have had1 := addc_eq u1 W64.zero cb0; move: had1.
  case (adc_64 u1 W64.zero cb0) => cb1 v1 /= eq1.
  have hmask : W64.to_uint (if c_hi then W64.of_int K1_P_C else W64.zero) = b2i c_hi * K1_P_C.
  - by case c_hi; [rewrite b2i1 hKc | rewrite b2i0 W64.to_uint0].
  have heq2' : val4 u0 u1 u2 u3 + W4 * b2i c_hi = val4 s0 s1 s2 s3 + K1_P_C * W64.to_uint s4.
  - move: heq2 em2; rewrite /val4 !W64.to_uint0 b2i0 /W4 /W3 /W2 /W; smt().
  have hcb1 : !cb1.
  - have ? := to_uint_bound u0; have ? := to_uint_bound u1.
    have ? := to_uint_bound u2; have ? := to_uint_bound u3.
    have ? := to_uint_bound v0; have ? := to_uint_bound v1.
    have ? := val4_bounds u0 u1 u2 u3; have ? := val4_bounds s0 s1 s2 s3.
    move: eq0 eq1 heq2' hs4_bnd; rewrite hmask !b2i0 /val4 /W4 /W3 /W2 /W; case c_hi => [|] /=; rewrite /b2i; smt().
  have htot :
    val4 v0 v1 u2 u3 =
    val8_arr r_in - (val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] + W64.to_uint s4 + b2i c_hi) * P_K1.
  - have ? := to_uint_bound v0; have ? := to_uint_bound v1.
    have ? := to_uint_bound u2; have ? := to_uint_bound u3.
    have ? := to_uint_bound s4.
    move: heq1 heq2' eq0 eq1; rewrite hcb1 !b2i0 hmask /val8_arr /val8 /val5 /val4 /P_K1 /W4 /W3 /W2 /W /b2i; smt().
  move=> out _ _ ->; rewrite /val4_arr !Array4.get_setE //= htot.
  have -> :
    val8_arr r_in - (val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] + W64.to_uint s4 + b2i c_hi) * P_K1 =
    val8_arr r_in + (-(val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] + W64.to_uint s4 + b2i c_hi)) * P_K1 by smt().
  by rewrite modzMDr.
qed.

lemma fp_reduce512_hoare (r_in : W64.t Array8.t) :
  hoare [ Secp256k1_fp.M.fp_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = val8_arr r_in %% P_K1
  ].
proof.
  by conseq (fp_reduce512_spec r_in).
qed.

(* 8. L4: fp_mul_ptr & T4: sfj_k1_fp_mul *)
lemma fp_mul_ptr_hoare (m0 : global_mem_t) (aa : W64.t Array4.t) (bp0 : W64.t) :
  valid_ptr32 bp0 =>
  hoare [ Secp256k1_fp.M.fp_mul_ptr :
    Glob.mem = m0 /\ a = aa /\ bp = bp0 ==>
    Glob.mem = m0 /\
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr aa * load4_val m0 bp0) %% P_K1
  ].
proof.
  move=> hbp; proc.
  seq 36 : (Glob.mem = m0 /\ a = aa /\ bp = bp0 /\
            a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\
            val5 r.[0] r.[1] r.[2] r.[3] r.[4] = W64.to_uint aa.[0] * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => />.
    rewrite !set0_64E !ptr_add_small //=.
    have hm := row0_mul_eq aa.[0]
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 aa.[0] (loadW64 m0 (W64.to_uint bp0))) => hi0 r0 /=;
    case (MULX_64 aa.[0] (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 hi0 lo1 false) => cf1 r1 /=;
    case (MULX_64 aa.[0] (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 r2 /=;
    case (MULX_64 aa.[0] (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 r3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 r4 /= [_ heq].
    by rewrite /load4_val /load4 /=; move: heq; rewrite /val5 /val4; move=> ->.
  seq 38 : (Glob.mem = m0 /\ a = aa /\ bp = bp0 /\
            a2 = aa.[2] /\ a3 = aa.[3] /\
            W64.to_uint r.[0] + W * val5 r.[1] r.[2] r.[3] r.[4] r.[5] =
            (W64.to_uint aa.[0] + W * W64.to_uint aa.[1]) * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => /> &hr hrow0.
    rewrite !set0_64E !ptr_add_small //=.
    have hm := row_madd_eq r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] aa.[1]
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 aa.[1] (loadW64 m0 (W64.to_uint bp0))) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[1] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[2] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[1] (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[3] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[1] (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[4] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[1] (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _8 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _9 s4 /= [_ [_ heq]].
    move: heq hrow0; rewrite /val5 /val4 /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
  seq 38 : (Glob.mem = m0 /\ a = aa /\ bp = bp0 /\
            a3 = aa.[3] /\
            W64.to_uint r.[0] + W * W64.to_uint r.[1] + W2 * val5 r.[2] r.[3] r.[4] r.[5] r.[6] =
            (W64.to_uint aa.[0] + W * W64.to_uint aa.[1] + W2 * W64.to_uint aa.[2]) * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => /> &hr hrow1.
    rewrite !set0_64E !ptr_add_small //=.
    have hm := row_madd_eq r{hr}.[2] r{hr}.[3] r{hr}.[4] r{hr}.[5] aa.[2]
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 aa.[2] (loadW64 m0 (W64.to_uint bp0))) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[2] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[3] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[2] (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[4] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[2] (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[5] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[2] (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _13 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _14 s4 /= [_ [_ heq]].
    move: heq hrow1; rewrite /val5 /val4 /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
  seq 38 : (Glob.mem = m0 /\ a = aa /\ bp = bp0 /\
            val8_arr r = val4_arr aa * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => /> &hr hrow2.
    rewrite !set0_64E !ptr_add_small //= /val8_arr /val8 /val4 ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[3] r{hr}.[4] r{hr}.[5] r{hr}.[6] aa.[3]
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 aa.[3] (loadW64 m0 (W64.to_uint bp0))) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[3] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[4] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[3] (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[5] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[3] (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[6] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[3] (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _18 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _19 s4 /= [_ [_ heq]].
    move: heq hrow2; rewrite /val5 /val4 /val4_arr /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
  ecall (fp_reduce512_hoare r); skip => /> &hr hprod out _ _ ->.
  by rewrite hprod.
qed.

lemma fp_mul_ptr_spec (m0 : global_mem_t) (aa : W64.t Array4.t) (bp0 : W64.t) :
  valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp.M.fp_mul_ptr :
    Glob.mem = m0 /\ a = aa /\ bp = bp0 ==>
    Glob.mem = m0 /\
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr aa * load4_val m0 bp0) %% P_K1
  ] = 1%r.
proof.
  move=> hbp; conseq (: true ==> true) (fp_mul_ptr_hoare m0 aa bp0 hbp) => //.
  by proc; inline *; islossless.
qed.

lemma sfj_k1_fp_mul_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_mul :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; proc.
  wp; ecall (fp_mul_ptr_spec m0 a bp0 hbp); wp; skip => />.
  rewrite !protect_64E !ptr_add_small //=.
  move=> out hb_lo hb_hi hmod.
  have ha :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint ap0)].[1 <- loadW64 m0 (W64.to_uint ap0 + 8)].[2 <- loadW64 m0 (W64.to_uint ap0 + 16)].[3 <- loadW64 m0 (W64.to_uint ap0 + 24)]) =
    load4_val m0 ap0 by rewrite /val4_arr /load4_val /load4 //=.
  have hmem :
    storeW64
      (storeW64
        (storeW64
          (storeW64 m0 (W64.to_uint rp0) out.[0])
          (W64.to_uint rp0 + 8) out.[1])
        (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] =
    store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out) hmod ha.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

(* 9. T5: fp_sqr_inner & sfj_k1_fp_sqr + equivalence to mul(x, x) *)
lemma fp_sqr_inner_hoare (aa : W64.t Array4.t) :
  hoare [ Secp256k1_fp.M.fp_sqr_inner :
    a = aa ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr aa * val4_arr aa) %% P_K1
  ].
proof.
  proc.
  seq 26 : (a = aa /\ a0 = aa.[0] /\ a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\
            val4 r.[1] r.[2] r.[3] r.[4] =
            W64.to_uint aa.[0] * (W64.to_uint aa.[1] + W * W64.to_uint aa.[2] + W2 * W64.to_uint aa.[3])).
  - inline M.mulx_u64; wp; skip => />.
    rewrite !set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
    have hm1 := mulx_eq aa.[0] aa.[1]; have hm2 := mulx_eq aa.[0] aa.[2]; have hm3 := mulx_eq aa.[0] aa.[3].
    move: hm1 hm2 hm3.
    case (MULX_64 aa.[0] aa.[1]) => r2_0 r1 /= e1.
    case (MULX_64 aa.[0] aa.[2]) => r3_0 lo2 /= e2.
    case (MULX_64 aa.[0] aa.[3]) => r4_0 lo3 /= e3.
    have ha1 := addc_eq r2_0 lo2 false; move: ha1; case (W64.addc r2_0 lo2 false) => cf1 r2 /= c1.
    have ha2 := addc_eq r3_0 lo3 cf1; move: ha2; case (W64.addc r3_0 lo3 cf1) => cf2 r3 /= c2.
    have ha3 := addc_eq r4_0 W64.zero cf2; move: ha3; case (W64.addc r4_0 W64.zero cf2) => cf3 r4 /= c3.
    have hsum :
      val4 r1 r2 r3 r4 + W4 * b2i cf3 =
      W64.to_uint aa.[0] * (W64.to_uint aa.[1] + W * W64.to_uint aa.[2] + W2 * W64.to_uint aa.[3]).
    + move: e1 e2 e3 c1 c2 c3; rewrite /val4 ?b2i0 /= /W4 /W3 /W2 /W; smt().
    have hbnd_prod :
      0 <= W64.to_uint aa.[0] * (W64.to_uint aa.[1] + W * W64.to_uint aa.[2] + W2 * W64.to_uint aa.[3]) < W4.
    + have ? := to_uint_bound aa.[0]; have ? := to_uint_bound aa.[1].
      have ? := to_uint_bound aa.[2]; have ? := to_uint_bound aa.[3].
      rewrite /W4 /W3 /W2 /W; smt().
    have ? := val4_bounds r1 r2 r3 r4.
    have hcf : !cf3 by move: hsum hbnd_prod; rewrite /b2i /W4 /W3 /W2 /W; smt().
    by move: hsum; rewrite hcf b2i0 /=; smt().
  seq 20 : (a = aa /\ a0 = aa.[0] /\ a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\
            W64.to_uint r.[1] + W * W64.to_uint r.[2] + W2 * W64.to_uint r.[3] + W3 * W64.to_uint r.[4] + W4 * W64.to_uint r.[5] =
            W64.to_uint aa.[0] * (W64.to_uint aa.[1] + W * W64.to_uint aa.[2] + W2 * W64.to_uint aa.[3]) +
            W2 * W64.to_uint aa.[1] * (W64.to_uint aa.[2] + W * W64.to_uint aa.[3])).
  - inline M.mulx_u64; wp; skip => /> &hr hst1.
    rewrite !set0_64E /= /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
    have hm1 := mulx_eq aa.[1] aa.[2]; have hm2 := mulx_eq aa.[1] aa.[3].
    move: hm1 hm2.
    case (MULX_64 aa.[1] aa.[2]) => hi1 lo1 /= e1.
    case (MULX_64 aa.[1] aa.[3]) => hi2 lo2 /= e2.
    have ha1 := addc_eq r{hr}.[3] lo1 false; move: ha1; case (W64.addc r{hr}.[3] lo1 false) => cf1 s3 /= c1.
    have ho1 := addc_eq r{hr}.[4] hi1 false; move: ho1; case (W64.addc r{hr}.[4] hi1 false) => of1 t4 /= o1.
    have ha2 := addc_eq t4 lo2 cf1; move: ha2; case (W64.addc t4 lo2 cf1) => cf2 s4 /= c2.
    have ho2 := addc_eq W64.zero hi2 of1; move: ho2; case (W64.addc W64.zero hi2 of1) => of2 t5 /= o2.
    have ha3 := addc_eq t5 W64.zero cf2; move: ha3; case (W64.addc t5 W64.zero cf2) => cf3 s5 /= c3.
    have hsum :
      W64.to_uint s3 + W * W64.to_uint s4 + W2 * W64.to_uint s5 + W3 * (b2i of2 + b2i cf3) =
      W64.to_uint r{hr}.[3] + W * W64.to_uint r{hr}.[4] + W64.to_uint aa.[1] * (W64.to_uint aa.[2] + W * W64.to_uint aa.[3]).
    + move: e1 e2 c1 o1 c2 o2 c3; rewrite ?W64.to_uint0 ?b2i0 /= /W3 /W2 /W; smt().
    have hmax :
      W64.to_uint r{hr}.[3] + W * W64.to_uint r{hr}.[4] + W64.to_uint aa.[1] * (W64.to_uint aa.[2] + W * W64.to_uint aa.[3]) < W3.
    + have ? := to_uint_bound r{hr}.[3]; have ? := to_uint_bound r{hr}.[4].
      have ? := to_uint_bound aa.[1]; have ? := to_uint_bound aa.[2]; have ? := to_uint_bound aa.[3].
      rewrite /W3 /W2 /W; smt().
    have hpos : 0 <= W64.to_uint s3 + W * W64.to_uint s4 + W2 * W64.to_uint s5.
    + have ? := to_uint_bound s3; have ? := to_uint_bound s4; have ? := to_uint_bound s5.
      rewrite /W2 /W; smt().
    have [hof hcf] : !of2 /\ !cf3 by move: hsum hmax hpos; rewrite /b2i /W3 /W2 /W; smt().
    move: hsum hst1; rewrite hof hcf !b2i0 /= /val4 /W4 /W3 /W2 /W; smt().
  seq 10 : (a = aa /\ a0 = aa.[0] /\ a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\
            W64.to_uint r.[1] + W * W64.to_uint r.[2] + W2 * W64.to_uint r.[3] + W3 * W64.to_uint r.[4] + W4 * W64.to_uint r.[5] + W5 * W64.to_uint r.[6] =
            W64.to_uint aa.[0] * (W64.to_uint aa.[1] + W * W64.to_uint aa.[2] + W2 * W64.to_uint aa.[3]) +
            W2 * W64.to_uint aa.[1] * (W64.to_uint aa.[2] + W * W64.to_uint aa.[3]) +
            W4 * W64.to_uint aa.[2] * W64.to_uint aa.[3]).
  - inline M.mulx_u64; wp; skip => /> &hr hst2.
    rewrite !set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
    have hm := mulx_eq aa.[2] aa.[3]; move: hm; case (MULX_64 aa.[2] aa.[3]) => hi lo /= e1.
    have ha1 := addc_eq r{hr}.[5] lo false; move: ha1; case (W64.addc r{hr}.[5] lo false) => cf1 s5 /= c1.
    have ha2 := addc_eq W64.zero hi cf1; move: ha2; case (W64.addc W64.zero hi cf1) => cf2 s6 /= c2.
    have hsum :
      W64.to_uint s5 + W * W64.to_uint s6 + W2 * b2i cf2 =
      W64.to_uint r{hr}.[5] + W64.to_uint aa.[2] * W64.to_uint aa.[3].
    + move: e1 c1 c2; rewrite ?W64.to_uint0 ?b2i0 /= /W2 /W; smt().
    have hmax : W64.to_uint r{hr}.[5] + W64.to_uint aa.[2] * W64.to_uint aa.[3] < W2.
    + have ? := to_uint_bound r{hr}.[5]; have ? := to_uint_bound aa.[2]; have ? := to_uint_bound aa.[3].
      rewrite /W2 /W; smt().
    have hpos : 0 <= W64.to_uint s5 + W * W64.to_uint s6.
    + have ? := to_uint_bound s5; have ? := to_uint_bound s6; rewrite /W; smt().
    have hcf : !cf2 by move: hsum hmax hpos; rewrite /b2i /W2 /W; smt().
    move: hsum hst2; rewrite hcf b2i0 /= /W5 /W4 /W3 /W2 /W; smt().
  seq 23 : (a = aa /\ a0 = aa.[0] /\ a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\ !cf /\
            W * (W64.to_uint r.[1] + W * W64.to_uint r.[2] + W2 * W64.to_uint r.[3] + W3 * W64.to_uint r.[4] + W4 * W64.to_uint r.[5] + W5 * W64.to_uint r.[6] + W6 * W64.to_uint r.[7]) =
            2 * W * (W64.to_uint aa.[0] * (W64.to_uint aa.[1] + W * W64.to_uint aa.[2] + W2 * W64.to_uint aa.[3]) +
                     W2 * W64.to_uint aa.[1] * (W64.to_uint aa.[2] + W * W64.to_uint aa.[3]) +
                     W4 * W64.to_uint aa.[2] * W64.to_uint aa.[3])).
  - wp; skip => /> &hr hst3.
    rewrite !set0_64E /= /ADOX_64 /W64.ALU.ADOX_64 /=.
    have h1 := addc_eq r{hr}.[1] r{hr}.[1] false; move: h1; case (W64.addc r{hr}.[1] r{hr}.[1] false) => o1 d1 /= e1.
    have h2 := addc_eq r{hr}.[2] r{hr}.[2] o1; move: h2; case (W64.addc r{hr}.[2] r{hr}.[2] o1) => o2 d2 /= e2.
    have h3 := addc_eq r{hr}.[3] r{hr}.[3] o2; move: h3; case (W64.addc r{hr}.[3] r{hr}.[3] o2) => o3 d3 /= e3.
    have h4 := addc_eq r{hr}.[4] r{hr}.[4] o3; move: h4; case (W64.addc r{hr}.[4] r{hr}.[4] o3) => o4 d4 /= e4.
    have h5 := addc_eq r{hr}.[5] r{hr}.[5] o4; move: h5; case (W64.addc r{hr}.[5] r{hr}.[5] o4) => o5 d5 /= e5.
    have h6 := addc_eq r{hr}.[6] r{hr}.[6] o5; move: h6; case (W64.addc r{hr}.[6] r{hr}.[6] o5) => o6 d6 /= e6.
    have h7 := addc_eq W64.zero W64.zero o6; move: h7; case (W64.addc W64.zero W64.zero o6) => o7 d7 /= e7.
    have hd7 : W64.to_uint d7 + W * b2i o7 = b2i o6 by move: e7; rewrite ?W64.to_uint0 /=; smt().
    have ? := to_uint_bound d1; have ? := to_uint_bound d2; have ? := to_uint_bound d3.
    have ? := to_uint_bound d4; have ? := to_uint_bound d5; have ? := to_uint_bound d6; have ? := to_uint_bound d7.
    have ? := to_uint_bound r{hr}.[1]; have ? := to_uint_bound r{hr}.[2]; have ? := to_uint_bound r{hr}.[3].
    have ? := to_uint_bound r{hr}.[4]; have ? := to_uint_bound r{hr}.[5]; have ? := to_uint_bound r{hr}.[6].
    have ho7 : !o7 by move: hd7; rewrite /b2i /W; smt().
    move: hd7 ho7 hst3 e1 e2 e3 e4 e5 e6; rewrite ?b2i0 /W6 /W5 /W4 /W3 /W2 /W /b2i; smt().
  seq 31 : (val8_arr r = val4_arr aa * val4_arr aa).
  - inline M.mulx_u64; wp; skip => /> &hr hcf hdbl.
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /val8_arr /val8 /val4 ?Array8.get_setE //=.
    have hm0 := mulx_eq aa.[0] aa.[0]; move: hm0; case (MULX_64 aa.[0] aa.[0]) => hi0 s0 /= e0.
    have hm1 := mulx_eq aa.[1] aa.[1]; move: hm1; case (MULX_64 aa.[1] aa.[1]) => hi1 lo1 /= e1.
    have hm2 := mulx_eq aa.[2] aa.[2]; move: hm2; case (MULX_64 aa.[2] aa.[2]) => hi2 lo2 /= e2.
    have hm3 := mulx_eq aa.[3] aa.[3]; move: hm3; case (MULX_64 aa.[3] aa.[3]) => hi3 lo3 /= e3.
    have ha1 := addc_eq r{hr}.[1] hi0 false; move: ha1; case (W64.addc r{hr}.[1] hi0 false) => c1 s1 /= ac1.
    have ha2 := addc_eq r{hr}.[2] lo1 c1; move: ha2; case (W64.addc r{hr}.[2] lo1 c1) => c2 s2 /= ac2.
    have ha3 := addc_eq r{hr}.[3] hi1 c2; move: ha3; case (W64.addc r{hr}.[3] hi1 c2) => c3 s3 /= ac3.
    have ha4 := addc_eq r{hr}.[4] lo2 c3; move: ha4; case (W64.addc r{hr}.[4] lo2 c3) => c4 s4 /= ac4.
    have ha5 := addc_eq r{hr}.[5] hi2 c4; move: ha5; case (W64.addc r{hr}.[5] hi2 c4) => c5 s5 /= ac5.
    have ha6 := addc_eq r{hr}.[6] lo3 c5; move: ha6; case (W64.addc r{hr}.[6] lo3 c5) => c6 s6 /= ac6.
    have ha7 := addc_eq r{hr}.[7] hi3 c6; move: ha7; case (W64.addc r{hr}.[7] hi3 c6) => c7 s7 /= ac7.
    have hsum :
      val8 s0 s1 s2 s3 s4 s5 s6 s7 + W8 * b2i c7 = val4_arr aa * val4_arr aa.
    + move: hdbl e0 e1 e2 e3 ac1 ac2 ac3 ac4 ac5 ac6 ac7.
      rewrite /val8 /val4 /val4_arr ?b2i0 /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W; smt().
    have hbnd : 0 <= val4_arr aa * val4_arr aa < W8.
    + have ? := val4_arr_bounds aa; rewrite /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W; smt().
    have ? := val8_bounds s0 s1 s2 s3 s4 s5 s6 s7.
    have hc7 : !c7 by move: hsum hbnd; rewrite /b2i /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W; smt().
    move: hsum; rewrite hc7 b2i0 /=; smt().
  ecall (fp_reduce512_hoare r); skip => /> &hr hsq out _ _ ->.
  by rewrite hsq.
qed.

lemma fp_sqr_inner_spec (aa : W64.t Array4.t) :
  phoare [ Secp256k1_fp.M.fp_sqr_inner :
    a = aa ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr aa * val4_arr aa) %% P_K1
  ] = 1%r.
proof.
  conseq (: true ==> true) (fp_sqr_inner_hoare aa) => //.
  by proc; inline *; islossless.
qed.

lemma sfj_k1_fp_sqr_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_sqr :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 ap0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap; proc.
  wp; ecall (fp_sqr_inner_spec a); wp; skip => />.
  rewrite !protect_64E !ptr_add_small //=.
  move=> out hb_lo hb_hi hmod.
  have ha :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint ap0)].[1 <- loadW64 m0 (W64.to_uint ap0 + 8)].[2 <- loadW64 m0 (W64.to_uint ap0 + 16)].[3 <- loadW64 m0 (W64.to_uint ap0 + 24)]) =
    load4_val m0 ap0 by rewrite /val4_arr /load4_val /load4 //=.
  have hmem :
    storeW64
      (storeW64
        (storeW64
          (storeW64 m0 (W64.to_uint rp0) out.[0])
          (W64.to_uint rp0 + 8) out.[1])
        (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] =
    store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out) hmod ha.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

lemma sfj_k1_fp_sqr_eq_mul :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_sqr ~ Secp256k1_fp.M.sfj_k1_fp_mul :
    ={Glob.mem, rp, ap} /\ bp{2} = ap{2} /\ valid_ptr32 rp{1} /\ valid_ptr32 ap{1} ==>
    ={Glob.mem}
  ].
proof.
  proc*.
  exists* Glob.mem{1}, rp{1}, ap{1}; elim* => m0 rp0 ap0.
  have hsqr : phoare [ Secp256k1_fp.M.sfj_k1_fp_sqr :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ valid_ptr32 rp0 /\ valid_ptr32 ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 ap0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
  - by bypr => &m; split; [smt() | move=> [#] h1 h2 h3 hrp hap; byphoare (sfj_k1_fp_sqr_spec m0 rp0 ap0 hrp hap) => //].
  have hmul : phoare [ Secp256k1_fp.M.sfj_k1_fp_mul :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = ap0 /\ valid_ptr32 rp0 /\ valid_ptr32 ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 ap0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
  - by bypr => &m; split; [smt() | move=> [#] h1 h2 h3 h4 hrp hap; byphoare (sfj_k1_fp_mul_spec m0 rp0 ap0 ap0 hrp hap hap) => //].
  ecall {1} (hsqr); ecall {2} (hmul); skip => /> _ _ mem_R _ _ hval_R hfr_R mem_L _ _ hval_L hfr_L.
  by apply (mem_eq_of_val_and_frame mem_L mem_R rp0); [rewrite hval_L hval_R | smt()].
qed.
