require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Common P256_fp_mont.

(* NIST P-256 base prime p = 2^256 - 2^224 + 2^192 + 2^96 - 1 *)
abbrev P256_P0 : int = 18446744073709551615.
abbrev P256_P1 : int = 4294967295.
abbrev P256_P3 : int = 18446744069414584321.
op P_256 : int = P256_P0 + W * P256_P1 + W3 * P256_P3.

(* R^{-1} mod P_256 where R = 2^256 *)
op R_INV_P256 : int =
  115792089183396302114378112356516095823261736990586219612555396166510339686400.

(* R^2 mod P_256 in little-endian 64-bit limbs: (3, R2_P256_1, R2_P256_2, R2_P256_3) *)
abbrev R2_P256_1 : int = 18446744056529682431.
abbrev R2_P256_2 : int = 18446744073709551614.
abbrev R2_P256_3 : int = 21474836477.

lemma P_256_pos : 0 < P_256 by rewrite /P_256 /W3 /W2 /W.

lemma p256_mont_inv : (W4 * R_INV_P256) %% P_256 = 1.
proof. by rewrite /P_256 /R_INV_P256 /W4 /W3 /W2 /W. qed.

lemma p256_r2_val :
  val4 (W64.of_int 3) (W64.of_int R2_P256_1)
       (W64.of_int R2_P256_2) (W64.of_int R2_P256_3) = W8 %% P_256.
proof.
  by rewrite /val4 !W64.of_uintK /P_256 /W8 /W3 /W2 W64_mod /W.
qed.

(* Pure word lemmas *)
lemma p256_shift32_decomp (m : W64.t) :
  W64.to_uint (m `<<` W8.of_int 32) + W * W64.to_uint (m `>>` W8.of_int 32) =
  4294967296 * W64.to_uint m.
proof.
  have hshl : W64.to_uint (m `<<` W8.of_int 32) = (W64.to_uint m * 4294967296) %% W.
  - by rewrite W64.shl_shlw // W64.to_uint_shl // /W.
  have hshr : W64.to_uint (m `>>` W8.of_int 32) = W64.to_uint m %/ 4294967296.
  - by rewrite W64.shr_div_le //.
  rewrite hshl hshr.
  have hm := to_uint_bound m.
  rewrite /W; smt().
qed.

(* 1. mulx_u64 *)
lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ P256_fp_mont.M.mulx_u64 :
    a = m0 /\ b = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  proc; wp; skip => />.
  exact mulx_eq.
qed.

(* 2. fp_sub_p_if_ge *)
lemma fp_sub_p_if_ge_spec (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  phoare [ P256_fp_mont.M.fp_sub_p_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256
  ] = 1%r.
proof.
  proc; wp; skip => /> hc4 hlt2p.
  have hsub := sub4_chain u0_in u1_in u2_in u3_in
                 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) false.
  move: hsub;
  case (sbb_64 u0_in (W64.of_int P256_P0) false) => cf0 d0 /=;
  case (sbb_64 u1_in (W64.of_int P256_P1) cf0) => cf1 d1 /=;
  case (sbb_64 u2_in W64.zero cf1) => cf2 d2 /=;
  case (sbb_64 u3_in (W64.of_int P256_P3) cf2) => cf3 d3 /= hsub4.
  have hs5 := subc_eq c4_in W64.zero cf3.
  move: hs5; case (W64.subc c4_in W64.zero cf3) => bf5 d4 /= hsub5.
  have hP : val4 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) = P_256.
  - by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256 W64_mod /W.
  have ? := val4_bounds u0_in u1_in u2_in u3_in.
  have ? := val4_bounds d0 d1 d2 d3.
  have ? := to_uint_bound d4; have ? := to_uint_bound c4_in.
  have heq :
    val4 d0 d1 d2 d3 + W4 * W64.to_uint d4 - W5 * b2i bf5 =
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in - P_256.
  - move: hsub4 hsub5; rewrite hP ?W64.to_uint0 ?b2i0 /W5 /W4 /W3 /W2 /W /b2i; smt().
  case bf5 => hbf /=.
  - have hsmall : val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < P_256.
    + move: heq; rewrite hbf b2i1 /W5 /W4 /W3 /W2 /W; smt().
    have hc4_0 : W64.to_uint c4_in = 0.
    + move: hsmall hc4; rewrite /P_256 /W4 /W3 /W2 /W; smt().
    split; first by smt().
    by rewrite hc4_0 /= modz_small; smt().
  - have hge : P_256 <= val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in.
    + have hd4_0 : W64.to_uint d4 = 0.
      * move: heq hlt2p; rewrite hbf b2i0 /P_256 /W5 /W4 /W3 /W2 /W; smt().
      move: heq; rewrite hbf hd4_0 b2i0 /=; smt().
    have hd4_0 : W64.to_uint d4 = 0.
    + move: heq hlt2p; rewrite hbf b2i0 /P_256 /W5 /W4 /W3 /W2 /W; smt().
    have hval_d : val4 d0 d1 d2 d3 = val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in - P_256.
    + move: heq; rewrite hbf hd4_0 b2i0 /=; smt().
    split; first by smt().
    apply (mod_cong_shift (val4 d0 d1 d2 d3)
            (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) (-1) P_256).
    + by smt().
    + by rewrite /P_256 /W4 /W3 /W2 /W; smt().
qed.

lemma fp_sub_p_if_ge_hoare (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  hoare [ P256_fp_mont.M.fp_sub_p_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% P_256
  ].
proof. by conseq (fp_sub_p_if_ge_spec u0_in u1_in u2_in u3_in c4_in). qed.

(* 3. fp_red_step *)
lemma fp_red_step_spec (a0 a1 a2 a3 : W64.t) :
  phoare [ P256_fp_mont.M.fp_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 /\ p3 = W64.of_int P256_P3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256
  ] = 1%r.
proof.
  proc; inline M.mulx_u64; wp; skip => />.
  rewrite set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
  have hp3 : W64.to_uint (W64.of_int P256_P3) = P256_P3 by rewrite W64.of_uintK W64_mod /W.
  have hm := mulx_eq a0 (W64.of_int P256_P3); move: hm;
    case (MULX_64 a0 (W64.of_int P256_P3)) => p3_hi p3_lo /= emp3.
  have ha1 := addc_eq a1 (a0 `<<` W8.of_int 32) false; move: ha1;
    case (W64.addc a1 (a0 `<<` W8.of_int 32) false) => cf1 s1 /= eq1.
  have ha2 := addc_eq a2 (a0 `>>` W8.of_int 32) cf1; move: ha2;
    case (W64.addc a2 (a0 `>>` W8.of_int 32) cf1) => cf2 s2 /= eq2.
  have ha3 := addc_eq a3 p3_lo cf2; move: ha3;
    case (W64.addc a3 p3_lo cf2) => cf3 s3 /= eq3.
  have ha4 := addc_eq p3_hi W64.zero cf3; move: ha4;
    case (W64.addc p3_hi W64.zero cf3) => cf4 s4 /= eq4.
  have hdecomp := p256_shift32_decomp a0.
  have ? := val4_bounds a0 a1 a2 a3; have ? := val4_bounds s1 s2 s3 s4.
  have ? := to_uint_bound a0; have ? := to_uint_bound p3_hi.
  have hbig :
    W * (val4 s1 s2 s3 s4 + W4 * b2i cf4) =
    val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256.
  - have hP : P_256 = (W - 1) + W * (4294967295) + W3 * P256_P3.
    + by rewrite /P_256 /W3 /W2 /W.
    move: emp3 eq1 eq2 eq3 eq4 hdecomp.
    rewrite ?hp3 hP ?W64.to_uint0 ?b2i0 /val4 /W4 /W3 /W2 /W /b2i; smt().
  have hnc : !cf4.
  - move: hbig; rewrite /P_256 /W4 /W3 /W2 /W /b2i; smt().
  by move: hbig; rewrite hnc b2i0.
qed.

lemma fp_red_step_hoare (a0 a1 a2 a3 : W64.t) :
  hoare [ P256_fp_mont.M.fp_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 /\ p3 = W64.of_int P256_P3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 = val4 a0 a1 a2 a3 + W64.to_uint a0 * P_256
  ].
proof. by conseq (fp_red_step_spec a0 a1 a2 a3). qed.

(* 4. mul_4x4_stack *)
lemma mul_4x4_stack_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_fp_mont.M.mul_4x4_stack :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ].
proof.
  proc.
  seq 14 : (sa = sa_in /\ sb = sb_in /\
            val5 t0 t1 t2 t3 t4 = W64.to_uint sa_in.[0] * val4_arr sb_in).
  - inline M.mulx_u64; wp; skip => />.
    rewrite !set0_64E /=.
    have hm := row0_mul_eq sa_in.[0] sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3].
    move: hm;
    case (MULX_64 sa_in.[0] sb_in.[0]) => r1 r0 /=;
    case (MULX_64 sa_in.[0] sb_in.[1]) => hi1 lo1 /=;
    case (ADCX_64 r1 lo1 false) => cf1 s1 /=;
    case (MULX_64 sa_in.[0] sb_in.[2]) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 s2 /=;
    case (MULX_64 sa_in.[0] sb_in.[3]) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 s3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 s4 /= [_ heq].
    by rewrite /val4_arr heq.
  seq 19 : (sa = sa_in /\ sb = sb_in /\
            W64.to_uint t0 + W * val5 t1 t2 t3 t4 t5 =
              (W64.to_uint sa_in.[0] + W * W64.to_uint sa_in.[1]) * val4_arr sb_in).
  - inline M.mulx_u64; wp; skip => /> &hr hrow0.
    rewrite !set0_64E /=.
    have hm := row_madd_varB_eq t1{hr} t2{hr} t3{hr} t4{hr} sa_in.[1] sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3].
    move: hm;
    case (MULX_64 sa_in.[1] sb_in.[0]) => hi0 lo0 /=;
    case (ADCX_64 t1{hr} lo0 false) => cf0 s0 /=;
    case (ADOX_64 t2{hr} hi0 false) => of0 y1 /=;
    case (MULX_64 sa_in.[1] sb_in.[1]) => hi1 lo1 /=;
    case (ADCX_64 y1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 t3{hr} hi1 of0) => of1 y2 /=;
    case (MULX_64 sa_in.[1] sb_in.[2]) => hi2 lo2 /=;
    case (ADCX_64 y2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 t4{hr} hi2 of1) => of2 y3 /=;
    case (MULX_64 sa_in.[1] sb_in.[3]) => s4_hi lo3 /=;
    case (ADCX_64 y3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 s4_hi W64.zero of2) => _8 y4 /=;
    case (ADCX_64 y4 W64.zero cf3) => _9 s4 /= [_ [_ heq]].
    move: heq hrow0; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 19 : (sa = sa_in /\ sb = sb_in /\
            W64.to_uint t0 + W * W64.to_uint t1 + W2 * val5 t2 t3 t4 t5 t6 =
              (W64.to_uint sa_in.[0] + W * W64.to_uint sa_in.[1] + W2 * W64.to_uint sa_in.[2]) * val4_arr sb_in).
  - inline M.mulx_u64; wp; skip => /> &hr hrow1.
    rewrite !set0_64E /=.
    have hm := row_madd_varB_eq t2{hr} t3{hr} t4{hr} t5{hr} sa_in.[2] sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3].
    move: hm;
    case (MULX_64 sa_in.[2] sb_in.[0]) => hi0 lo0 /=;
    case (ADCX_64 t2{hr} lo0 false) => cf0 s0 /=;
    case (ADOX_64 t3{hr} hi0 false) => of0 y1 /=;
    case (MULX_64 sa_in.[2] sb_in.[1]) => hi1 lo1 /=;
    case (ADCX_64 y1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 t4{hr} hi1 of0) => of1 y2 /=;
    case (MULX_64 sa_in.[2] sb_in.[2]) => hi2 lo2 /=;
    case (ADCX_64 y2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 t5{hr} hi2 of1) => of2 y3 /=;
    case (MULX_64 sa_in.[2] sb_in.[3]) => s4_hi lo3 /=;
    case (ADCX_64 y3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 s4_hi W64.zero of2) => _13 y4 /=;
    case (ADCX_64 y4 W64.zero cf3) => _14 s4 /= [_ [_ heq]].
    move: heq hrow1; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  inline M.mulx_u64; wp; skip => /> &hr hrow2.
  rewrite !set0_64E /=.
  have hm := row_madd_varB_eq t3{hr} t4{hr} t5{hr} t6{hr} sa_in.[3] sb_in.[0] sb_in.[1] sb_in.[2] sb_in.[3].
  move: hm;
  case (MULX_64 sa_in.[3] sb_in.[0]) => hi0 lo0 /=;
  case (ADCX_64 t3{hr} lo0 false) => cf0 s0 /=;
  case (ADOX_64 t4{hr} hi0 false) => of0 y1 /=;
  case (MULX_64 sa_in.[3] sb_in.[1]) => hi1 lo1 /=;
  case (ADCX_64 y1 lo1 cf0) => cf1 s1 /=;
  case (ADOX_64 t5{hr} hi1 of0) => of1 y2 /=;
  case (MULX_64 sa_in.[3] sb_in.[2]) => hi2 lo2 /=;
  case (ADCX_64 y2 lo2 cf1) => cf2 s2 /=;
  case (ADOX_64 t6{hr} hi2 of1) => of2 y3 /=;
  case (MULX_64 sa_in.[3] sb_in.[3]) => s4_hi lo3 /=;
  case (ADCX_64 y3 lo3 cf2) => cf3 s3 /=;
  case (ADOX_64 s4_hi W64.zero of2) => _18 y4 /=;
  case (ADCX_64 y4 W64.zero cf3) => _19 s4 /= [_ [_ heq]].
  move: heq hrow2; rewrite /val8 /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
qed.

lemma mul_4x4_stack_spec (sa_in sb_in : W64.t Array4.t) :
  phoare [ P256_fp_mont.M.mul_4x4_stack :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ] = 1%r.
proof.
  conseq (: true ==> true) (mul_4x4_stack_hoare sa_in sb_in) => //.
  by proc; inline *; islossless.
qed.

(* 5. sqr_4x4_stack *)
lemma sqr_4x4_stack_hoare (sa_in : W64.t Array4.t) :
  hoare [ P256_fp_mont.M.sqr_4x4_stack :
    sa = sa_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sa_in
  ].
proof.
  proc.
  seq 11 : (sa = sa_in /\
            W64.to_uint t1 + W * W64.to_uint t2 + W2 * W64.to_uint t3 + W3 * W64.to_uint t4 =
              W64.to_uint sa_in.[0] *
              (W64.to_uint sa_in.[1] + W * W64.to_uint sa_in.[2] + W2 * W64.to_uint sa_in.[3])).
  - inline M.mulx_u64; wp; skip => />.
    rewrite set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
    have hm1 := mulx_eq sa_in.[0] sa_in.[1]; move: hm1; case (MULX_64 sa_in.[0] sa_in.[1]) => t2_0 t1_0 /= e1.
    have hm2 := mulx_eq sa_in.[0] sa_in.[2]; move: hm2; case (MULX_64 sa_in.[0] sa_in.[2]) => t3_0 lo2 /= e2.
    have ha1 := addc_eq t2_0 lo2 false; move: ha1; case (W64.addc t2_0 lo2 false) => cf1 t2_1 /= c1.
    have hm3 := mulx_eq sa_in.[0] sa_in.[3]; move: hm3; case (MULX_64 sa_in.[0] sa_in.[3]) => t4_0 lo3 /= e3.
    have ha2 := addc_eq t3_0 lo3 cf1; move: ha2; case (W64.addc t3_0 lo3 cf1) => cf2 t3_1 /= c2.
    have ha3 := addc_eq t4_0 W64.zero cf2; move: ha3; case (W64.addc t4_0 W64.zero cf2) => cf3 t4_1 /= c3.
    have ? := to_uint_bound sa_in.[0]; have ? := to_uint_bound sa_in.[1];
    have ? := to_uint_bound sa_in.[2]; have ? := to_uint_bound sa_in.[3];
    have ? := val4_bounds t1_0 t2_1 t3_1 t4_1.
    have hbig :
      val4 t1_0 t2_1 t3_1 t4_1 + W4 * b2i cf3 =
      W64.to_uint sa_in.[0] * (W64.to_uint sa_in.[1] + W * W64.to_uint sa_in.[2] + W2 * W64.to_uint sa_in.[3]).
    + move: e1 e2 e3 c1 c2 c3; rewrite ?W64.to_uint0 ?b2i0 /val4 /W4 /W3 /W2 /W /b2i; smt().
    have hnc : !cf3 by move: hbig; rewrite /W4 /W3 /W2 /W /b2i; smt().
    by move: hbig; rewrite hnc b2i0 /val4 /W3 /W2 /W; smt().
  seq 11 : (sa = sa_in /\
            val5 t1 t2 t3 t4 t5 =
              W64.to_uint sa_in.[0] * (W64.to_uint sa_in.[1] + W * W64.to_uint sa_in.[2] + W2 * W64.to_uint sa_in.[3]) +
              W2 * W64.to_uint sa_in.[1] * (W64.to_uint sa_in.[2] + W * W64.to_uint sa_in.[3])).
  - inline M.mulx_u64; wp; skip => /> &hr h1a.
    rewrite set0_64E /= /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
    have hm1 := mulx_eq sa_in.[1] sa_in.[2]; move: hm1; case (MULX_64 sa_in.[1] sa_in.[2]) => hi1 lo1 /= e1.
    have ha1 := addc_eq t3{hr} lo1 false; move: ha1; case (W64.addc t3{hr} lo1 false) => cf1 s3 /= c1.
    have ho1 := addc_eq t4{hr} hi1 false; move: ho1; case (W64.addc t4{hr} hi1 false) => of1 y4 /= o1.
    have hm2 := mulx_eq sa_in.[1] sa_in.[3]; move: hm2; case (MULX_64 sa_in.[1] sa_in.[3]) => hi2 lo2 /= e2.
    have ha2 := addc_eq y4 lo2 cf1; move: ha2; case (W64.addc y4 lo2 cf1) => cf2 s4 /= c2.
    have ho2 := addc_eq hi2 W64.zero of1; move: ho2; case (W64.addc hi2 W64.zero of1) => of2 y5 /= o2.
    have ha3 := addc_eq y5 W64.zero cf2; move: ha3; case (W64.addc y5 W64.zero cf2) => cf3 s5 /= c3.
    have ? := to_uint_bound sa_in.[0]; have ? := to_uint_bound sa_in.[1];
    have ? := to_uint_bound sa_in.[2]; have ? := to_uint_bound sa_in.[3];
    have ? := val4_bounds t1{hr} t2{hr} s3 s4; have ? := to_uint_bound s5; have ? := to_uint_bound y4; have ? := to_uint_bound y5.
    have hbig :
      val5 t1{hr} t2{hr} s3 s4 s5 + W5 * (b2i of2 + b2i cf3) =
      W64.to_uint t1{hr} + W * W64.to_uint t2{hr} + W2 * W64.to_uint t3{hr} + W3 * W64.to_uint t4{hr} +
      W2 * W64.to_uint sa_in.[1] * (W64.to_uint sa_in.[2] + W * W64.to_uint sa_in.[3]).
    + move: e1 e2 c1 o1 c2 o2 c3; rewrite ?W64.to_uint0 ?b2i0 /val5 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hnc : b2i of2 + b2i cf3 = 0 by move: hbig h1a; rewrite /W5 /W4 /W3 /W2 /W /b2i; smt().
    by move: hbig h1a hnc; rewrite /val5 /W5 /W4 /W3 /W2 /W; smt().
  seq 6 : (sa = sa_in /\
           W64.to_uint t1 + W * W64.to_uint t2 + W2 * W64.to_uint t3 +
           W3 * W64.to_uint t4 + W4 * W64.to_uint t5 + W5 * W64.to_uint t6 =
             W64.to_uint sa_in.[0] * (W64.to_uint sa_in.[1] + W * W64.to_uint sa_in.[2] + W2 * W64.to_uint sa_in.[3]) +
             W2 * W64.to_uint sa_in.[1] * (W64.to_uint sa_in.[2] + W * W64.to_uint sa_in.[3]) +
             W4 * W64.to_uint sa_in.[2] * W64.to_uint sa_in.[3]).
  - inline M.mulx_u64; wp; skip => /> &hr h1b.
    rewrite set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
    have hm1 := mulx_eq sa_in.[2] sa_in.[3]; move: hm1; case (MULX_64 sa_in.[2] sa_in.[3]) => hi1 lo1 /= e1.
    have ha1 := addc_eq t5{hr} lo1 false; move: ha1; case (W64.addc t5{hr} lo1 false) => cf1 s5 /= c1.
    have ha2 := addc_eq hi1 W64.zero cf1; move: ha2; case (W64.addc hi1 W64.zero cf1) => cf2 s6 /= c2.
    have ? := to_uint_bound sa_in.[0]; have ? := to_uint_bound sa_in.[1];
    have ? := to_uint_bound sa_in.[2]; have ? := to_uint_bound sa_in.[3];
    have ? := val4_bounds t1{hr} t2{hr} t3{hr} t4{hr}; have ? := to_uint_bound s5; have ? := to_uint_bound s6.
    have hbig :
      W64.to_uint t1{hr} + W * W64.to_uint t2{hr} + W2 * W64.to_uint t3{hr} +
      W3 * W64.to_uint t4{hr} + W4 * W64.to_uint s5 + W5 * (W64.to_uint s6 + W * b2i cf2) =
      val5 t1{hr} t2{hr} t3{hr} t4{hr} t5{hr} + W4 * (W64.to_uint sa_in.[2] * W64.to_uint sa_in.[3]).
    + move: e1 c1 c2; rewrite ?W64.to_uint0 ?b2i0 /val5 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hnc : !cf2 by move: hbig h1b; rewrite /W5 /W4 /W3 /W2 /W /b2i; smt().
    by move: hbig h1b; rewrite hnc b2i0 /=; smt().
  seq 9 : (sa = sa_in /\
           W64.to_uint t1 + W * W64.to_uint t2 + W2 * W64.to_uint t3 +
           W3 * W64.to_uint t4 + W4 * W64.to_uint t5 + W5 * W64.to_uint t6 + W6 * W64.to_uint t7 =
             2 * (W64.to_uint sa_in.[0] * (W64.to_uint sa_in.[1] + W * W64.to_uint sa_in.[2] + W2 * W64.to_uint sa_in.[3]) +
                  W2 * W64.to_uint sa_in.[1] * (W64.to_uint sa_in.[2] + W * W64.to_uint sa_in.[3]) +
                  W4 * W64.to_uint sa_in.[2] * W64.to_uint sa_in.[3])).
  - wp; skip => /> &hr h1c.
    rewrite set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
    have ha1 := addc_eq t1{hr} t1{hr} false; move: ha1; case (W64.addc t1{hr} t1{hr} false) => cf1 s1 /= c1.
    have ha2 := addc_eq t2{hr} t2{hr} cf1; move: ha2; case (W64.addc t2{hr} t2{hr} cf1) => cf2 s2 /= c2.
    have ha3 := addc_eq t3{hr} t3{hr} cf2; move: ha3; case (W64.addc t3{hr} t3{hr} cf2) => cf3 s3 /= c3.
    have ha4 := addc_eq t4{hr} t4{hr} cf3; move: ha4; case (W64.addc t4{hr} t4{hr} cf3) => cf4 s4 /= c4.
    have ha5 := addc_eq t5{hr} t5{hr} cf4; move: ha5; case (W64.addc t5{hr} t5{hr} cf4) => cf5 s5 /= c5.
    have ha6 := addc_eq t6{hr} t6{hr} cf5; move: ha6; case (W64.addc t6{hr} t6{hr} cf5) => cf6 s6 /= c6.
    have ha7 := addc_eq W64.zero W64.zero cf6; move: ha7; case (W64.addc W64.zero W64.zero cf6) => cf7 s7 /= c7.
    have ? := to_uint_bound s1; have ? := to_uint_bound s2; have ? := to_uint_bound s3;
    have ? := to_uint_bound s4; have ? := to_uint_bound s5; have ? := to_uint_bound s6;
    have ? := to_uint_bound s7.
    have hbig :
      W64.to_uint s1 + W * W64.to_uint s2 + W2 * W64.to_uint s3 +
      W3 * W64.to_uint s4 + W4 * W64.to_uint s5 + W5 * W64.to_uint s6 + W6 * (W64.to_uint s7 + W * b2i cf7) =
      2 * (W64.to_uint t1{hr} + W * W64.to_uint t2{hr} + W2 * W64.to_uint t3{hr} +
           W3 * W64.to_uint t4{hr} + W4 * W64.to_uint t5{hr} + W5 * W64.to_uint t6{hr}).
    + move: c1 c2 c3 c4 c5 c6 c7; rewrite ?W64.to_uint0 ?b2i0 /W6 /W5 /W4 /W3 /W2 /W /b2i; smt().
    have hnc : !cf7 by move: c7; rewrite /W /b2i; smt().
    by move: hbig h1c; rewrite hnc b2i0 /= /W6 /W5 /W4 /W3 /W2 /W; smt().
  inline M.mulx_u64; wp; skip => /> &hr h2.
  rewrite set0_64E /= /ADCX_64 /W64.ALU.ADCX_64 /=.
  have hm0 := mulx_eq sa_in.[0] sa_in.[0]; move: hm0; case (MULX_64 sa_in.[0] sa_in.[0]) => hi0 s0 /= e0.
  have ha1 := addc_eq t1{hr} hi0 false; move: ha1; case (W64.addc t1{hr} hi0 false) => cf1 s1 /= c1.
  have hm1 := mulx_eq sa_in.[1] sa_in.[1]; move: hm1; case (MULX_64 sa_in.[1] sa_in.[1]) => hi1 lo1 /= e1.
  have ha2 := addc_eq t2{hr} lo1 cf1; move: ha2; case (W64.addc t2{hr} lo1 cf1) => cf2 s2 /= c2.
  have ha3 := addc_eq t3{hr} hi1 cf2; move: ha3; case (W64.addc t3{hr} hi1 cf2) => cf3 s3 /= c3.
  have hm2 := mulx_eq sa_in.[2] sa_in.[2]; move: hm2; case (MULX_64 sa_in.[2] sa_in.[2]) => hi2 lo2 /= e2.
  have ha4 := addc_eq t4{hr} lo2 cf3; move: ha4; case (W64.addc t4{hr} lo2 cf3) => cf4 s4 /= c4.
  have ha5 := addc_eq t5{hr} hi2 cf4; move: ha5; case (W64.addc t5{hr} hi2 cf4) => cf5 s5 /= c5.
  have hm3 := mulx_eq sa_in.[3] sa_in.[3]; move: hm3; case (MULX_64 sa_in.[3] sa_in.[3]) => hi3 lo3 /= e3.
  have ha6 := addc_eq t6{hr} lo3 cf5; move: ha6; case (W64.addc t6{hr} lo3 cf5) => cf6 s6 /= c6.
  have ha7 := addc_eq t7{hr} hi3 cf6; move: ha7; case (W64.addc t7{hr} hi3 cf6) => cf7 s7 /= c7.
  have ? := to_uint_bound sa_in.[0]; have ? := to_uint_bound sa_in.[1];
  have ? := to_uint_bound sa_in.[2]; have ? := to_uint_bound sa_in.[3];
  have ? := val8_bounds s0 s1 s2 s3 s4 s5 s6 s7.
  have hbig :
    val8 s0 s1 s2 s3 s4 s5 s6 s7 + W8 * b2i cf7 =
    val4_arr sa_in * val4_arr sa_in.
  - move: e0 e1 e2 e3 c1 c2 c3 c4 c5 c6 c7 h2.
    rewrite /val8 /val4_arr /val4 ?b2i0 /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W /b2i; smt().
  have hnc : !cf7 by move: hbig; rewrite /val4_arr /val4 /W8 /W7 /W6 /W5 /W4 /W3 /W2 /W /b2i; smt().
  by move: hbig; rewrite hnc b2i0.
qed.

lemma sqr_4x4_stack_spec (sa_in : W64.t Array4.t) :
  phoare [ P256_fp_mont.M.sqr_4x4_stack :
    sa = sa_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sa_in
  ] = 1%r.
proof.
  conseq (: true ==> true) (sqr_4x4_stack_hoare sa_in) => //.
  by proc; inline *; islossless.
qed.

(* 6. fp_mont_reduce512 *)
lemma fp_mont_reduce512_hoare (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  hoare [ P256_fp_mont.M.fp_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256) %% P_256
  ].
proof.
  proc.
  seq 10 : (exists k, 0 <= k < W4 /\
            W4 * val4 t0 t1 t2 t3 = val4 a0 a1 a2 a3 + k * P_256 /\
            val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256 /\
            p3 = W64.of_int P256_P3 /\
            thi.[0] = a4 /\ thi.[1] = a5 /\ thi.[2] = a6 /\ thi.[3] = a7).
  - ecall (fp_red_step_hoare t0 t1 t2 t3).
    ecall (fp_red_step_hoare t0 t1 t2 t3).
    ecall (fp_red_step_hoare t0 t1 t2 t3).
    ecall (fp_red_step_hoare t0 t1 t2 t3).
    wp; skip => /> hlt.
    rewrite ?Array4.get_setE //=.
    move=> r1 e1 r2 e2 r3 e3 r4 e4.
    have ? := to_uint_bound a0; have ? := to_uint_bound r1.`1;
    have ? := to_uint_bound r2.`1; have ? := to_uint_bound r3.`1.
    exists (W64.to_uint a0 + W * W64.to_uint r1.`1 + W2 * W64.to_uint r2.`1 + W3 * W64.to_uint r3.`1).
    split; first by rewrite /W4 /W3 /W2 /W; smt().
    move: e1 e2 e3 e4 hlt; rewrite /W4 /W3 /W2 /W; smt().
  seq 11 : (exists k, 0 <= k < W4 /\
            (c4 = W64.zero \/ c4 = W64.one) /\
            W4 * (val4 t0 t1 t2 t3 + W4 * W64.to_uint c4) =
              val8 a0 a1 a2 a3 a4 a5 a6 a7 + k * P_256 /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint c4 < 2 * P_256).
  - wp; skip => /> &hr k hk_lo hk_hi hstep hlt.
    rewrite set0_64E /=.
    have hc := add4_chain t0{hr} t1{hr} t2{hr} t3{hr} thi{hr}.[0] thi{hr}.[1] thi{hr}.[2] thi{hr}.[3] false.
    move: hc;
    case (ADCX_64 t0{hr} thi{hr}.[0] false) => cf1 s0 /=;
    case (ADCX_64 t1{hr} thi{hr}.[1] cf1) => cf2 s1 /=;
    case (ADCX_64 t2{hr} thi{hr}.[2] cf2) => cf3 s2 /=;
    case (ADCX_64 t3{hr} thi{hr}.[3] cf3) => cf4 s3 /= heq4.
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
      case (W64.addc W64.zero W64.zero cf4) => cf5 c4_out /= heq5.
    have [hc4_eq _] : W64.to_uint c4_out = b2i cf4 /\ !cf5.
    + have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
    have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
    + by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
    have ? := val4_bounds t0{hr} t1{hr} t2{hr} t3{hr}.
    have ? := val4_bounds s0 s1 s2 s3; have ? := val4_bounds thi{hr}.[0] thi{hr}.[1] thi{hr}.[2] thi{hr}.[3].
    have hsum :
      W4 * (val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out) =
      val8 a0 a1 a2 a3 thi{hr}.[0] thi{hr}.[1] thi{hr}.[2] thi{hr}.[3] + k * P_256.
    + move: heq4 hstep hc4_eq; rewrite /val8 ?b2i0 /W4 /W3 /W2 /W; smt().
    exists k; split; first by smt().
    split; first by exact hc4_bit.
    split; first by exact hsum.
    move: hsum hlt hk_hi; rewrite /P_256 /W4 /W3 /W2 /W; smt().
  ecall (fp_sub_p_if_ge_hoare t0 t1 t2 t3 c4); skip => /> &hr k hk_lo hk_hi hc4 hsum hlt2 res_fp hb_lo hb_hi hmod.
  apply (mont_unique (val4 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4)
                     (val8 a0 a1 a2 a3 a4 a5 a6 a7) W4 R_INV_P256 P_256).
  - exact P_256_pos.
  - exact p256_mont_inv.
  - by smt().
  - rewrite hmod -modzDml -modzMml modz_mod modzMml modzDml.
    have -> : (val4 t0{hr} t1{hr} t2{hr} t3{hr} + W4 * W64.to_uint c4{hr}) * W4 - val8 a0 a1 a2 a3 a4 a5 a6 a7 =
              k * P_256 by smt().
    by rewrite modzMl.
qed.

lemma fp_mont_reduce512_spec (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  phoare [ P256_fp_mont.M.fp_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_P256) %% P_256
  ] = 1%r.
proof.
  conseq (: true ==> true) (fp_mont_reduce512_hoare a0 a1 a2 a3 a4 a5 a6 a7) => //.
  by proc; inline *; islossless.
qed.

(* 7. sfj_p256_fp_to_mont *)
lemma sfj_p256_fp_to_mont_hoare (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  hoare [ P256_fp_mont.M.sfj_p256_fp_to_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * W4) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hout hap; proc.
  seq 21 : (Glob.mem = m0 /\ outp = outp0 /\
            val4_arr sa = load4_val m0 ap0 /\
            val4_arr sb = W8 %% P_256).
  - wp; skip => />.
    by rewrite !protect_64E ?ptr_add_small //= /val4_arr !Array4.get_setE //= /load4_val /load4 /=.
  seq 1 : (Glob.mem = m0 /\ outp = outp0 /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 = load4_val m0 ap0 * (W8 %% P_256) /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * P_256).
  - ecall (mul_4x4_stack_hoare sa sb); skip => /> &hr hsa hsb res_m ->.
    split; first by rewrite hsa hsb.
    have ha_bnd := load4_val_bounds m0 ap0.
    have : W8 %% P_256 < P_256 by rewrite ltz_mod; exact P_256_pos.
    rewrite hsa hsb /W4 /W3 /W2 /W; smt().
  wp; ecall (fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
  rewrite !ptr_add_small //=.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_r.`1)
      (W64.to_uint outp0 + 8) res_r.`2) (W64.to_uint outp0 + 16) res_r.`3)
      (W64.to_uint outp0 + 24) res_r.`4 = store4 m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 by done.
  rewrite !hmem store4_val hmod hprod.
  split; first by smt().
  split.
  - rewrite -modzMml modzMmr modzMml.
    have -> : load4_val m0 ap0 * W8 * R_INV_P256 =
              load4_val m0 ap0 * W4 * (W4 * R_INV_P256) by rewrite /W8 /W4 /W3 /W2 /W; smt().
    by rewrite -modzMmr p256_mont_inv /=.
  - move=> j hj; exact (store4_frame m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 j hj).
qed.

lemma sfj_p256_fp_to_mont_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_to_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * W4) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap; conseq (: true ==> true) (sfj_p256_fp_to_mont_hoare m0 outp0 ap0 hout hap) => //.
  by proc; inline *; islossless.
qed.

(* 8. sfj_p256_fp_from_mont *)
lemma sfj_p256_fp_from_mont_hoare (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  hoare [ P256_fp_mont.M.sfj_p256_fp_from_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hout hap; proc.
  seq 13 : (Glob.mem = m0 /\ outp = outp0 /\
            exists k, 0 <= k < W4 /\
            W4 * val4 r0 r1 r2 r3 = load4_val m0 ap0 + k * P_256 /\
            val4 r0 r1 r2 r3 < 2 * P_256 /\
            z = W64.zero).
  - wp; ecall (fp_red_step_hoare r0 r1 r2 r3).
    ecall (fp_red_step_hoare r0 r1 r2 r3).
    ecall (fp_red_step_hoare r0 r1 r2 r3).
    ecall (fp_red_step_hoare r0 r1 r2 r3).
    wp; skip => />.
    rewrite !protect_64E !ptr_add_small //=.
    move=> r1 e1 r2 e2 r3 e3 r4 e4.
    have ? := load4_val_bounds m0 ap0.
    have ? := to_uint_bound (loadW64 m0 (W64.to_uint ap0));
    have ? := to_uint_bound r1.`1; have ? := to_uint_bound r2.`1; have ? := to_uint_bound r3.`1.
    exists (W64.to_uint (loadW64 m0 (W64.to_uint ap0)) + W * W64.to_uint r1.`1 + W2 * W64.to_uint r2.`1 + W3 * W64.to_uint r3.`1).
    split; first by rewrite /W4 /W3 /W2 /W; smt().
    have hstep : W4 * val4 r4.`1 r4.`2 r4.`3 r4.`4 =
                 load4_val m0 ap0 +
                 (W64.to_uint (loadW64 m0 (W64.to_uint ap0)) + W * W64.to_uint r1.`1 + W2 * W64.to_uint r2.`1 + W3 * W64.to_uint r3.`1) * P_256.
    + move: e1 e2 e3 e4; rewrite /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
    split; first by exact hstep.
    move: hstep; rewrite /P_256 /W4 /W3 /W2 /W; smt().
  wp; ecall (fp_sub_p_if_ge_hoare r0 r1 r2 r3 z); skip => /> &hr k hk_lo hk_hi hstep hlt2 _ res_fp hb_lo hb_hi hmod.
  rewrite !ptr_add_small //=.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_fp.`1)
      (W64.to_uint outp0 + 8) res_fp.`2) (W64.to_uint outp0 + 16) res_fp.`3)
      (W64.to_uint outp0 + 24) res_fp.`4 = store4 m0 outp0 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4 by done.
  rewrite !hmem store4_val.
  split; first by smt().
  split.
  - apply (mont_unique (val4 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4)
                       (load4_val m0 ap0) W4 R_INV_P256 P_256).
    + exact P_256_pos.
    + exact p256_mont_inv.
    + by smt().
    + rewrite hmod ?W64.to_uint0 /= -modzDml -modzMml modz_mod modzMml modzDml.
      have -> : val4 r0{hr} r1{hr} r2{hr} r3{hr} * W4 - load4_val m0 ap0 = k * P_256 by smt().
      by rewrite modzMl.
  - move=> j hj; exact (store4_frame m0 outp0 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4 j hj).
qed.

lemma sfj_p256_fp_from_mont_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_from_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap; conseq (: true ==> true) (sfj_p256_fp_from_mont_hoare m0 outp0 ap0 hout hap) => //.
  by proc; inline *; islossless.
qed.

(* 9. sfj_p256_fp_mul_mont *)
lemma sfj_p256_fp_mul_mont_hoare (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  hoare [ P256_fp_mont.M.sfj_p256_fp_mul_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hout hap hbp ha_lt hb_lt; proc.
  seq 22 : (Glob.mem = m0 /\ outp = outp0 /\
            val4_arr sa = load4_val m0 ap0 /\
            val4_arr sb = load4_val m0 bp0).
  - wp; skip => />.
    by rewrite !protect_64E !ptr_add_small //= /val4_arr !Array4.get_setE //= /load4_val /load4 /=.
  seq 1 : (Glob.mem = m0 /\ outp = outp0 /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 = load4_val m0 ap0 * load4_val m0 bp0 /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * P_256).
  - ecall (mul_4x4_stack_hoare sa sb); skip => /> &hr hsa hsb res_m ->.
    split; first by rewrite hsa hsb.
    have ? := load4_val_bounds m0 ap0; have ? := load4_val_bounds m0 bp0.
    have : P_256 * P_256 < W4 * P_256 by rewrite /P_256 /W4 /W3 /W2 /W; smt().
    rewrite hsa hsb; smt().
  wp; ecall (fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
  rewrite !ptr_add_small //=.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_r.`1)
      (W64.to_uint outp0 + 8) res_r.`2) (W64.to_uint outp0 + 16) res_r.`3)
      (W64.to_uint outp0 + 24) res_r.`4 = store4 m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 by done.
  rewrite !hmem store4_val hmod hprod.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 j hj).
qed.

lemma sfj_p256_fp_mul_mont_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_mul_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha hb; conseq (: true ==> true) (sfj_p256_fp_mul_mont_hoare m0 outp0 ap0 bp0 hout hap hbp ha hb) => //.
  by proc; inline *; islossless.
qed.

(* 10. sfj_p256_fp_sqr_mont *)
lemma sfj_p256_fp_sqr_mont_hoare (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  hoare [ P256_fp_mont.M.sfj_p256_fp_sqr_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 ap0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hout hap ha_lt; proc.
  seq 12 : (Glob.mem = m0 /\ outp = outp0 /\
            val4_arr sa = load4_val m0 ap0).
  - wp; skip => />.
    by rewrite !protect_64E !ptr_add_small //= /val4_arr ?Array4.get_setE //= /load4_val /load4 /=.
  seq 1 : (Glob.mem = m0 /\ outp = outp0 /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 = load4_val m0 ap0 * load4_val m0 ap0 /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * P_256).
  - ecall (sqr_4x4_stack_hoare sa); skip => /> &hr hsa res_m ->.
    split; first by rewrite hsa.
    have ? := load4_val_bounds m0 ap0.
    have : P_256 * P_256 < W4 * P_256 by rewrite /P_256 /W4 /W3 /W2 /W; smt().
    rewrite hsa; smt().
  wp; ecall (fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
  rewrite !ptr_add_small //=.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_r.`1)
      (W64.to_uint outp0 + 8) res_r.`2) (W64.to_uint outp0 + 16) res_r.`3)
      (W64.to_uint outp0 + 24) res_r.`4 = store4 m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 by done.
  rewrite !hmem store4_val hmod hprod.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 j hj).
qed.

lemma sfj_p256_fp_sqr_mont_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_sqr_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 ap0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap ha; conseq (: true ==> true) (sfj_p256_fp_sqr_mont_hoare m0 outp0 ap0 hout hap ha) => //.
  by proc; inline *; islossless.
qed.

(* 11. sfj_p256_fp_add *)
lemma sfj_p256_fp_add_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_add :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; proc.
  wp; ecall (fp_sub_p_if_ge_spec a0 a1 a2 a3 c4); wp; skip => />.
  rewrite !protect_64E !set0_64E !ptr_add_small //=.
  have hc := add4_chain (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                        (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24))
                        (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                        (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) false.
  move: hc;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0)) false) => c1 s0 /=;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 8)) c1) => c2 s1 /=;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 16)) c2) => c3 s2 /=;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 24)) c3) => cf4 s3 /= heq4.
  rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
  have ha5 := addc_eq W64.zero W64.zero cf4; move: ha5;
    case (W64.addc W64.zero W64.zero cf4) => _cf5 c4_out /= heq5.
  have hc4_eq : W64.to_uint c4_out = b2i cf4.
  - have ? := to_uint_bound c4_out; move: heq5; rewrite ?W64.to_uint0 /W /b2i; smt().
  have hc4_bit : c4_out = W64.zero \/ c4_out = W64.one.
  - by case cf4 => hc; [right; rewrite W64.to_uint_eq W64.to_uint1 hc4_eq hc b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hc4_eq hc b2i0].
  have ? := load4_val_bounds m0 ap0; have ? := load4_val_bounds m0 bp0.
  have hsum : val4 s0 s1 s2 s3 + W4 * W64.to_uint c4_out = load4_val m0 ap0 + load4_val m0 bp0.
  - move: heq4 hc4_eq; rewrite /load4_val /load4 /= ?b2i0 /W4; smt().
  split; first by split; [exact hc4_bit | smt()].
  move=> _ _ res_fp hb_lo hb_hi hmod.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_fp.`1)
      (W64.to_uint outp0 + 8) res_fp.`2) (W64.to_uint outp0 + 16) res_fp.`3)
      (W64.to_uint outp0 + 24) res_fp.`4 = store4 m0 outp0 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4 by done.
  rewrite !hmem store4_val hmod hsum.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 outp0 res_fp.`1 res_fp.`2 res_fp.`3 res_fp.`4 j hj).
qed.

(* 12. sfj_p256_fp_sub *)
lemma sfj_p256_fp_sub_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_sub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; proc; wp; skip => />.
  rewrite !protect_64E !set0_64E !ptr_add_small //=.
  have hsub := sub4_chain (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                          (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24))
                          (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                          (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) false.
  move: hsub;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0)) false) => c1 d0 /=;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 8)) c1) => c2 d1 /=;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 16)) c2) => c3 d2 /=;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 24)) c3) => cf d3 /= heq_sub.
  have hm : (W64.subc W64.zero W64.zero cf).`2 = (if cf then W64.onew else W64.zero).
  - rewrite W64.subcE /=; case cf => /=;
      by rewrite W64.to_uint_eq ?W64.to_uint0 ?W64.to_uint_onew ?b2i1 ?b2i0 ?W64.of_uintK W64_mod /W //=.
  rewrite !hm /=.
  have hmk0 : (W64.of_int P256_P0 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_P0 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk1 : (W64.of_int P256_P1 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_P1 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk2 : (W64.zero `&` (if cf then W64.onew else W64.zero)) = W64.zero by rewrite W64.and0w.
  have hmk3 : (W64.of_int P256_P3 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_P3 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  rewrite hmk0 hmk1 ?hmk2 hmk3 /=.
  have ha := add4_chain d0 d1 d2 d3
               (if cf then W64.of_int P256_P0 else W64.zero)
               (if cf then W64.of_int P256_P1 else W64.zero)
               W64.zero
               (if cf then W64.of_int P256_P3 else W64.zero) false.
  move: ha;
  case (ADCX_64 d0 (if cf then W64.of_int P256_P0 else W64.zero) false) => ac1 r0 /=;
  case (ADCX_64 d1 (if cf then W64.of_int P256_P1 else W64.zero) ac1) => ac2 r1 /=;
  case (ADCX_64 d2 W64.zero ac2) => ac3 r2 /=;
  case (ADCX_64 d3 (if cf then W64.of_int P256_P3 else W64.zero) ac3) => ac4 r3 /= heq_add.
  have hP : val4 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) = P_256.
  - by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256 W64_mod /W.
  have hm_val :
    val4 (if cf then W64.of_int P256_P0 else W64.zero)
         (if cf then W64.of_int P256_P1 else W64.zero) W64.zero
         (if cf then W64.of_int P256_P3 else W64.zero) = b2i cf * P_256.
  - by case cf; [rewrite b2i1 hP | rewrite b2i0 /val4 ?W64.to_uint0].
  have ? := load4_val_bounds m0 ap0; have ? := load4_val_bounds m0 bp0.
  have ? := val4_bounds d0 d1 d2 d3; have ? := val4_bounds r0 r1 r2 r3.
  have hval : val4 r0 r1 r2 r3 + W4 * b2i ac4 =
              load4_val m0 ap0 - load4_val m0 bp0 + b2i cf * (P_256 + W4).
  - move: heq_sub heq_add hm_val; rewrite ?b2i0 /= /load4_val /load4 /= /W4 /b2i; smt().
  have hc_match : ac4 = cf.
  - case cf => hcf; move: hval; rewrite hcf ?b2i0 ?b2i1 /b2i; [rewrite /P_256 /W4 /W3 /W2 /W; smt() | smt()].
  have hfinal : val4 r0 r1 r2 r3 = load4_val m0 ap0 - load4_val m0 bp0 + b2i cf * P_256.
  - by move: hval; rewrite hc_match /b2i /W4; smt().
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) r0)
      (W64.to_uint outp0 + 8) r1) (W64.to_uint outp0 + 16) r2)
      (W64.to_uint outp0 + 24) r3 =
    store4 m0 outp0 r0 r1 r2 r3 by done.
  rewrite hmem store4_val.
  split; first by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
  split.
  - apply (mod_cong_shift (val4 r0 r1 r2 r3) (load4_val m0 ap0 - load4_val m0 bp0) (b2i cf) P_256).
    + by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
    + by exact hfinal.
  - move=> j hj; exact (store4_frame m0 outp0 r0 r1 r2 r3 j hj).
qed.

lemma nz_mask_neg (w : W64.t) :
  (((-w) `|` w) `|>>` W8.of_int 63) =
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

(* 13. sfj_p256_fp_neg *)
lemma sfj_p256_fp_neg_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_neg :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (- load4_val m0 ap0) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap ha_lt; proc; wp; skip => />.
  rewrite !protect_64E !ptr_add_small // nz_mask_neg /= or4_zero.
  have hsub := sub4_chain (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3)
                          (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                          (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24)) false.
  move: hsub;
  case (sbb_64 (W64.of_int P256_P0) (loadW64 m0 (W64.to_uint ap0)) false) => c1 d0 /=;
  case (sbb_64 (W64.of_int P256_P1) (loadW64 m0 (W64.to_uint ap0 + 8)) c1) => c2 d1 /=;
  case (sbb_64 W64.zero (loadW64 m0 (W64.to_uint ap0 + 16)) c2) => c3 d2 /=;
  case (sbb_64 (W64.of_int P256_P3) (loadW64 m0 (W64.to_uint ap0 + 24)) c3) => cf d3 /= heq.
  have hP : val4 (W64.of_int P256_P0) (W64.of_int P256_P1) W64.zero (W64.of_int P256_P3) = P_256.
  - by rewrite /val4 ?W64.of_uintK ?W64.to_uint0 /P_256 W64_mod /W.
  have ? := load4_val_bounds m0 ap0; have ? := val4_bounds d0 d1 d2 d3.
  have hbf : !cf by move: heq; rewrite hP b2i0 /= /P_256 /W4 /W3 /W2 /W /b2i; smt().
  have hd_val : val4 d0 d1 d2 d3 = P_256 - load4_val m0 ap0.
  - by move: heq; rewrite hP hbf b2i0 /= /load4_val /load4 /=; smt().
  case (loadW64 m0 (W64.to_uint ap0) = W64.zero /\
        loadW64 m0 (W64.to_uint ap0 + 8) = W64.zero /\
        loadW64 m0 (W64.to_uint ap0 + 16) = W64.zero /\
        loadW64 m0 (W64.to_uint ap0 + 24) = W64.zero) => [[ha0_0 [ha0_1 [ha0_2 ha0_3]]] | hanz].
  - rewrite /= ?andw_zero_r.
    have hzero : load4_val m0 ap0 = 0 by rewrite /load4_val /load4 ha0_0 ha0_1 ha0_2 ha0_3 /= /val4 ?W64.to_uint0.
    have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) W64.zero)
        (W64.to_uint outp0 + 8) W64.zero) (W64.to_uint outp0 + 16) W64.zero)
        (W64.to_uint outp0 + 24) W64.zero =
      store4 m0 outp0 W64.zero W64.zero W64.zero W64.zero by done.
    rewrite hmem store4_val hzero /= /val4 ?W64.to_uint0 /= ?mod0z.
    split; first by smt(P_256_pos).
    move=> j hj; exact (store4_frame m0 outp0 W64.zero W64.zero W64.zero W64.zero j hj).
  - rewrite /= ?andw_onew_r.
    have hnz : 0 < load4_val m0 ap0 by move: hanz; rewrite -val4_eq0 /load4_val /load4 /=; smt().
    have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) d0)
        (W64.to_uint outp0 + 8) d1) (W64.to_uint outp0 + 16) d2)
        (W64.to_uint outp0 + 24) d3 =
      store4 m0 outp0 d0 d1 d2 d3 by done.
    rewrite hmem store4_val.
    split; first by smt().
    split.
    + apply (mod_cong_shift (val4 d0 d1 d2 d3) (- load4_val m0 ap0) 1 P_256).
      * by smt().
      * by rewrite hd_val; smt().
    + move=> j hj; exact (store4_frame m0 outp0 d0 d1 d2 d3 j hj).
qed.

(* 14. sfj_p256_fp_cselect *)
lemma sfj_p256_fp_cselect_spec (m0 : global_mem_t) (outp0 ap0 bp0 cond0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_cselect :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 /\ cond = cond0 ==>
    load4_val Glob.mem outp0 = (if cond0 = W64.zero then load4_val m0 ap0 else load4_val m0 bp0) /\
    load4 Glob.mem outp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp; proc; wp; skip => />.
  rewrite !protect_64E !ptr_add_small // nz_mask_neg /=.
  case (cond0 = W64.zero) => hc.
  - rewrite /= invw_zero ?andw_onew_r ?andw_zero_r ?W64.orw0.
    have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0)
        (loadW64 m0 (W64.to_uint ap0)))
        (W64.to_uint outp0 + 8) (loadW64 m0 (W64.to_uint ap0 + 8)))
        (W64.to_uint outp0 + 16) (loadW64 m0 (W64.to_uint ap0 + 16)))
        (W64.to_uint outp0 + 24) (loadW64 m0 (W64.to_uint ap0 + 24)) =
      store4 m0 outp0 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                      (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24)) by done.
    rewrite hmem store4_val store4_load4 /=.
    split; first by rewrite /load4_val /load4.
    split; first by rewrite /load4.
    move=> j hj; exact (store4_frame m0 outp0 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24)) j hj).
  - rewrite /= invw_onew ?andw_zero_r ?andw_onew_r ?W64.or0w.
    have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0)
        (loadW64 m0 (W64.to_uint bp0)))
        (W64.to_uint outp0 + 8) (loadW64 m0 (W64.to_uint bp0 + 8)))
        (W64.to_uint outp0 + 16) (loadW64 m0 (W64.to_uint bp0 + 16)))
        (W64.to_uint outp0 + 24) (loadW64 m0 (W64.to_uint bp0 + 24)) =
      store4 m0 outp0 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                      (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) by done.
    rewrite hmem store4_val store4_load4 /=.
    split; first by rewrite /load4_val /load4.
    split; first by rewrite /load4.
    move=> j hj; exact (store4_frame m0 outp0 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) j hj).
qed.

(* 15. Montgomery round-trip: from_mont(to_mont(a)) = a *)
module P256RoundTrip = {
  proc roundtrip (outp:W64.t, ap:W64.t) : unit = {
    P256_fp_mont.M.sfj_p256_fp_to_mont (outp, ap);
    P256_fp_mont.M.sfj_p256_fp_from_mont (outp, outp);
  }
}.

lemma p256_fp_mont_roundtrip_hoare (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  hoare [ P256RoundTrip.roundtrip :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    load4_val Glob.mem outp0 = load4_val m0 ap0 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hout hap ha_lt; proc.
  seq 1 : (outp = outp0 /\
           0 <= load4_val Glob.mem outp0 < P_256 /\
           load4_val Glob.mem outp0 = (load4_val m0 ap0 * W4) %% P_256 /\
           (forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j])).
  - call (sfj_p256_fp_to_mont_hoare m0 outp0 ap0 hout hap); skip => />.
  - ecall (sfj_p256_fp_from_mont_hoare Glob.mem outp0 outp0 hout hout);
      skip => /> &hr hb_lo hb_hi hto hfr1 m1 hb2_lo hb2_hi hfrom hfr2.
    split.
    + rewrite hfrom hto modzMml.
      have -> : load4_val m0 ap0 * W4 * R_INV_P256 = load4_val m0 ap0 * (W4 * R_INV_P256) by smt().
      rewrite -modzMmr p256_mont_inv /= modz_small; first by smt(load4_val_bounds).
      by done.
    + by move=> j hj; rewrite hfr2 1:// hfr1 1://.
qed.

lemma p256_fp_mont_roundtrip (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  phoare [ P256RoundTrip.roundtrip :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    load4_val Glob.mem outp0 = load4_val m0 ap0 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap ha_lt; conseq (: true ==> true) (p256_fp_mont_roundtrip_hoare m0 outp0 ap0 hout hap ha_lt) => //.
  by proc; inline *; islossless.
qed.
