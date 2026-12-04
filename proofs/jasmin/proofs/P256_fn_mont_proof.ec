require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Common P256_fn_mont.

(* NIST P-256 curve group order n_256 *)
abbrev P256_N0 : int = 17562291160714782033.
abbrev P256_N1 : int = 13611842547513532036.
abbrev P256_N2 : int = 18446744073709551615.
abbrev P256_N3 : int = 18446744069414584320.
op N_256 : int = P256_N0 + W * P256_N1 + W2 * P256_N2 + W3 * P256_N3.

(* -n_256^{-1} mod 2^64 *)
abbrev P256_N0_PRIME : int = 14758798090332847183.

(* R^{-1} mod N_256 where R = 2^256 *)
op R_INV_N256 : int =
  43790243014242295660885426880012836369732278457577312309071968676491870960761.

(* R^2 mod N_256 in little-endian 64-bit limbs *)
abbrev R2_N256_0 : int = 9449762124159643298.
abbrev R2_N256_1 : int = 5087230966250696614.
abbrev R2_N256_2 : int = 2901921493521525849.
abbrev R2_N256_3 : int = 7413256579398063648.

lemma N_256_pos : 0 < N_256 by rewrite /N_256 /W3 /W2 /W.

lemma p256_n_n0_inv : (1 + P256_N0_PRIME * P256_N0) %% W = 0 by rewrite /W.

lemma p256_n_mont_inv : (W4 * R_INV_N256) %% N_256 = 1.
proof. by rewrite /N_256 /R_INV_N256 /W4 /W3 /W2 /W. qed.

lemma p256_n_r2_val :
  val4 (W64.of_int R2_N256_0) (W64.of_int R2_N256_1)
       (W64.of_int R2_N256_2) (W64.of_int R2_N256_3) = W8 %% N_256.
proof.
  by rewrite /val4 !W64.of_uintK /N_256 /W8 /W3 /W2 W64_mod /W.
qed.

(* 1. mulx_u64 *)
lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ P256_fn_mont.M.mulx_u64 :
    a = m0 /\ b = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  proc; wp; skip => />.
  exact mulx_eq.
qed.

(* 2. fn_sub_n_if_ge *)
lemma fn_sub_n_if_ge_spec (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  phoare [ P256_fn_mont.M.fn_sub_n_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256
  ] = 1%r.
proof.
  proc; wp; skip => /> hc4 hlt2n.
  have hsub := sub4_chain u0_in u1_in u2_in u3_in
                 (W64.of_int P256_N0) (W64.of_int P256_N1)
                 (W64.of_int P256_N2) (W64.of_int P256_N3) false.
  move: hsub;
  case (sbb_64 u0_in (W64.of_int P256_N0) false) => cf0 d0 /=;
  case (sbb_64 u1_in (W64.of_int P256_N1) cf0) => cf1 d1 /=;
  case (sbb_64 u2_in (W64.of_int P256_N2) cf1) => cf2 d2 /=;
  case (sbb_64 u3_in (W64.of_int P256_N3) cf2) => cf3 d3 /= hsub4.
  have hs5 := subc_eq c4_in W64.zero cf3.
  move: hs5; case (W64.subc c4_in W64.zero cf3) => bf5 d4 /= hsub5.
  have hN : val4 (W64.of_int P256_N0) (W64.of_int P256_N1) (W64.of_int P256_N2) (W64.of_int P256_N3) = N_256.
  - by rewrite /val4 !W64.of_uintK /N_256 W64_mod /W.
  have ? := val4_bounds u0_in u1_in u2_in u3_in.
  have ? := val4_bounds d0 d1 d2 d3.
  have ? := to_uint_bound d4; have ? := to_uint_bound c4_in.
  have heq :
    val4 d0 d1 d2 d3 + W4 * W64.to_uint d4 - W5 * b2i bf5 =
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in - N_256.
  - move: hsub4 hsub5; rewrite hN ?W64.to_uint0 ?b2i0 /W5 /W4 /W3 /W2 /W /b2i; smt().
  case bf5 => hbf /=.
  - have hsmall : val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < N_256.
    + move: heq; rewrite hbf b2i1 /W5 /W4 /W3 /W2 /W; smt().
    have hc4_0 : W64.to_uint c4_in = 0.
    + move: hsmall hc4; rewrite /N_256 /W4 /W3 /W2 /W; smt().
    split; first by smt().
    by rewrite hc4_0 /= modz_small; smt().
  - have hge : N_256 <= val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in.
    + have hd4_0 : W64.to_uint d4 = 0.
      * move: heq hlt2n; rewrite hbf b2i0 /N_256 /W5 /W4 /W3 /W2 /W; smt().
      move: heq; rewrite hbf hd4_0 b2i0 /=; smt().
    have hd4_0 : W64.to_uint d4 = 0.
    + move: heq hlt2n; rewrite hbf b2i0 /N_256 /W5 /W4 /W3 /W2 /W; smt().
    have hval_d : val4 d0 d1 d2 d3 = val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in - N_256.
    + move: heq; rewrite hbf hd4_0 b2i0 /=; smt().
    split; first by smt().
    apply (mod_cong_shift (val4 d0 d1 d2 d3)
            (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) (-1) N_256).
    + by smt().
    + by rewrite /N_256 /W4 /W3 /W2 /W; smt().
qed.

lemma fn_sub_n_if_ge_hoare (u0_in u1_in u2_in u3_in c4_in : W64.t) :
  hoare [ P256_fn_mont.M.fn_sub_n_if_ge :
    u0 = u0_in /\ u1 = u1_in /\ u2 = u2_in /\ u3 = u3_in /\ c4 = c4_in /\
    (c4_in = W64.zero \/ c4_in = W64.one) /\
    val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in < 2 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 u0_in u1_in u2_in u3_in + W4 * W64.to_uint c4_in) %% N_256
  ].
proof. by conseq (fn_sub_n_if_ge_spec u0_in u1_in u2_in u3_in c4_in). qed.

(* 3. fn_red_step *)
lemma fn_red_step_spec (a0 a1 a2 a3 : W64.t) :
  phoare [ P256_fn_mont.M.fn_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 =
      val4 a0 a1 a2 a3 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * N_256
  ] = 1%r.
proof.
  proc; inline M.mulx_u64; wp; skip => />.
  rewrite set0_64E /=.
  have hm := row_madd_eq a0 a1 a2 a3 (a0 * W64.of_int P256_N0_PRIME)
               (W64.of_int P256_N0) (W64.of_int P256_N1)
               (W64.of_int P256_N2) (W64.of_int P256_N3).
  move: hm;
  case (MULX_64 (a0 * W64.of_int P256_N0_PRIME) (W64.of_int P256_N0)) => hi0 lo0 /=;
  case (ADCX_64 a0 lo0 false) => cf1 s0 /=;
  case (ADOX_64 a1 hi0 false) => of1 t1 /=;
  case (MULX_64 (a0 * W64.of_int P256_N0_PRIME) (W64.of_int P256_N1)) => hi1 lo1 /=;
  case (ADCX_64 t1 lo1 cf1) => cf2 s1 /=;
  case (ADOX_64 a2 hi1 of1) => of2 t2 /=;
  case (MULX_64 (a0 * W64.of_int P256_N0_PRIME) (W64.of_int P256_N2)) => hi2 lo2 /=;
  case (ADCX_64 t2 lo2 cf2) => cf3 s2 /=;
  case (ADOX_64 a3 hi2 of2) => of3 t3 /=;
  case (MULX_64 (a0 * W64.of_int P256_N0_PRIME) (W64.of_int P256_N3)) => hi3 lo3 /=;
  case (ADCX_64 t3 lo3 cf3) => cf4 s3 /=;
  case (ADOX_64 W64.zero hi3 of3) => _4 t4 /=;
  case (ADCX_64 t4 W64.zero cf4) => _5 s4 /= [_ [_ hsum]].
  have hN : val4 (W64.of_int P256_N0) (W64.of_int P256_N1) (W64.of_int P256_N2) (W64.of_int P256_N3) = N_256.
  - by rewrite /val4 !W64.of_uintK /N_256 W64_mod /W.
  have {hsum} hsum :
    val5 s0 s1 s2 s3 s4 = val4 a0 a1 a2 a3 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * N_256
    by rewrite hsum hN.
  have hm_mod :
    (W64.to_uint a0 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * P256_N0) %% W = 0.
  - rewrite W64.to_uintM !W64.of_uintK W64_mod -modzDmr -modzMml modz_mod modzMml modzDmr.
    have -> : W64.to_uint a0 + W64.to_uint a0 * P256_N0_PRIME * P256_N0 =
              W64.to_uint a0 * (1 + P256_N0_PRIME * P256_N0) by smt().
    by rewrite -modzMmr p256_n_n0_inv /=.
  have hs0_0 : W64.to_uint s0 = 0.
  - have hs0_mod : W64.to_uint s0 %% W = 0.
    + have <- : (W64.to_uint s0 + W * val4 s1 s2 s3 s4) %% W = W64.to_uint s0 %% W.
      * by rewrite addzC mulzC modzMDl.
      have -> : W64.to_uint s0 + W * val4 s1 s2 s3 s4 = val5 s0 s1 s2 s3 s4
        by rewrite /val5 /val4 /W4 /W3 /W2 /W; smt().
      rewrite hsum /val4 /N_256 /W3 /W2 -/W.
      have -> :
        W64.to_uint a0 + W * W64.to_uint a1 + W * W * W64.to_uint a2 + W * (W * W) * W64.to_uint a3 +
        W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * (P256_N0 + W * P256_N1 + W * W * P256_N2 + W * (W * W) * P256_N3) =
        (W64.to_uint a0 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * P256_N0) +
        (W64.to_uint a1 + W * W64.to_uint a2 + W * W * W64.to_uint a3 +
         W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * (P256_N1 + W * P256_N2 + W * W * P256_N3)) * W by smt().
      by rewrite addzC modzMDl hm_mod.
    have ? := to_uint_bound s0.
    by rewrite -(modz_small (W64.to_uint s0) W _) 2:hs0_mod //; smt(W64.modulus_gt0).
  move: hsum; rewrite /val5 /val4 hs0_0 /= /W4 /W3 /W2 /W; smt().
qed.

lemma fn_red_step_hoare (a0 a1 a2 a3 : W64.t) :
  hoare [ P256_fn_mont.M.fn_red_step :
    r0 = a0 /\ r1 = a1 /\ r2 = a2 /\ r3 = a3 ==>
    W * val4 res.`1 res.`2 res.`3 res.`4 =
      val4 a0 a1 a2 a3 + W64.to_uint (a0 * W64.of_int P256_N0_PRIME) * N_256
  ].
proof. by conseq (fn_red_step_spec a0 a1 a2 a3). qed.

(* 4. mul_4x4_stack *)
lemma mul_4x4_stack_hoare (sa_in sb_in : W64.t Array4.t) :
  hoare [ P256_fn_mont.M.mul_4x4_stack :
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
  phoare [ P256_fn_mont.M.mul_4x4_stack :
    sa = sa_in /\ sb = sb_in ==>
    val8 res.`1 res.`2 res.`3 res.`4 res.`5 res.`6 res.`7 res.`8 =
      val4_arr sa_in * val4_arr sb_in
  ] = 1%r.
proof.
  conseq (: true ==> true) (mul_4x4_stack_hoare sa_in sb_in) => //.
  by proc; inline *; islossless.
qed.

(* 5. fn_mont_reduce512 *)
lemma fn_mont_reduce512_hoare (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  hoare [ P256_fn_mont.M.fn_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_N256) %% N_256
  ].
proof.
  proc.
  seq 9 : (exists k, 0 <= k < W4 /\
           W4 * val4 t0 t1 t2 t3 = val4 a0 a1 a2 a3 + k * N_256 /\
           val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256 /\
           thi.[0] = a4 /\ thi.[1] = a5 /\ thi.[2] = a6 /\ thi.[3] = a7).
  - ecall (fn_red_step_hoare t0 t1 t2 t3).
    ecall (fn_red_step_hoare t0 t1 t2 t3).
    ecall (fn_red_step_hoare t0 t1 t2 t3).
    ecall (fn_red_step_hoare t0 t1 t2 t3).
    wp; skip => /> hlt.
    rewrite ?Array4.get_setE //=.
    move=> r1 e1 r2 e2 r3 e3 r4 e4.
    have ? := to_uint_bound (a0 * W64.of_int P256_N0_PRIME).
    have ? := to_uint_bound (r1.`1 * W64.of_int P256_N0_PRIME).
    have ? := to_uint_bound (r2.`1 * W64.of_int P256_N0_PRIME).
    have ? := to_uint_bound (r3.`1 * W64.of_int P256_N0_PRIME).
    exists (W64.to_uint (a0 * W64.of_int P256_N0_PRIME) +
            W * W64.to_uint (r1.`1 * W64.of_int P256_N0_PRIME) +
            W2 * W64.to_uint (r2.`1 * W64.of_int P256_N0_PRIME) +
            W3 * W64.to_uint (r3.`1 * W64.of_int P256_N0_PRIME)).
    split; first by rewrite /W4 /W3 /W2 /W; smt().
    move: e1 e2 e3 e4 hlt; rewrite /W4 /W3 /W2 /W; smt().
  seq 11 : (exists k, 0 <= k < W4 /\
            (c4 = W64.zero \/ c4 = W64.one) /\
            W4 * (val4 t0 t1 t2 t3 + W4 * W64.to_uint c4) =
              val8 a0 a1 a2 a3 a4 a5 a6 a7 + k * N_256 /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint c4 < 2 * N_256).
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
      val8 a0 a1 a2 a3 thi{hr}.[0] thi{hr}.[1] thi{hr}.[2] thi{hr}.[3] + k * N_256.
    + move: heq4 hstep hc4_eq; rewrite /val8 ?b2i0 /W4 /W3 /W2 /W; smt().
    exists k; split; first by smt().
    split; first by exact hc4_bit.
    split; first by exact hsum.
    move: hsum hlt hk_hi; rewrite /N_256 /W4 /W3 /W2 /W; smt().
  ecall (fn_sub_n_if_ge_hoare t0 t1 t2 t3 c4); skip => /> &hr k hk_lo hk_hi hc4 hsum hlt2 res_fn hb_lo hb_hi hmod.
  apply (mont_unique (val4 res_fn.`1 res_fn.`2 res_fn.`3 res_fn.`4)
                     (val8 a0 a1 a2 a3 a4 a5 a6 a7) W4 R_INV_N256 N_256).
  - exact N_256_pos.
  - exact p256_n_mont_inv.
  - by smt().
  - rewrite hmod -modzDml -modzMml modz_mod modzMml modzDml.
    have -> : (val4 t0{hr} t1{hr} t2{hr} t3{hr} + W4 * W64.to_uint c4{hr}) * W4 - val8 a0 a1 a2 a3 a4 a5 a6 a7 =
              k * N_256 by smt().
    by rewrite modzMl.
qed.

lemma fn_mont_reduce512_spec (a0 a1 a2 a3 a4 a5 a6 a7 : W64.t) :
  phoare [ P256_fn_mont.M.fn_mont_reduce512 :
    t0 = a0 /\ t1 = a1 /\ t2 = a2 /\ t3 = a3 /\
    t4 = a4 /\ t5 = a5 /\ t6 = a6 /\ t7 = a7 /\
    val8 a0 a1 a2 a3 a4 a5 a6 a7 < W4 * N_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < N_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val8 a0 a1 a2 a3 a4 a5 a6 a7 * R_INV_N256) %% N_256
  ] = 1%r.
proof.
  conseq (: true ==> true) (fn_mont_reduce512_hoare a0 a1 a2 a3 a4 a5 a6 a7) => //.
  by proc; inline *; islossless.
qed.

(* 6. sfj_p256_fn_mul *)
lemma sfj_p256_fn_mul_hoare (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  hoare [ P256_fn_mont.M.sfj_p256_fn_mul :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_256 /\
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
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * N_256).
  - ecall (mul_4x4_stack_hoare sa sb); skip => /> &hr hsa hsb res_m ->.
    split; first by rewrite hsa hsb.
    have ? := load4_val_bounds m0 ap0; have ? := load4_val_bounds m0 bp0.
    have : N_256 * N_256 < W4 * N_256 by rewrite /N_256 /W4 /W3 /W2 /W; smt().
    rewrite hsa hsb; smt().
  seq 1 : (Glob.mem = m0 /\ outp = outp0 /\
           0 <= val4 t0 t1 t2 t3 < N_256 /\
           val4 t0 t1 t2 t3 = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_N256) %% N_256).
  - ecall (fn_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
    by rewrite hmod hprod.
  seq 12 : (Glob.mem = m0 /\ outp = outp0 /\
            val4_arr sa = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_N256) %% N_256 /\
            val4_arr sa < N_256 /\
            val4_arr sb = W8 %% N_256).
  - by wp; skip => />.
  seq 1 : (Glob.mem = m0 /\ outp = outp0 /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 =
             ((load4_val m0 ap0 * load4_val m0 bp0 * R_INV_N256) %% N_256) * (W8 %% N_256) /\
           val8 t0 t1 t2 t3 t4 t5 t6 t7 < W4 * N_256).
  - ecall (mul_4x4_stack_hoare sa sb); skip => /> &hr hsa hsa_lt hsb res_m ->.
    split; first by rewrite hsa hsb.
    have ? := val4_arr_bounds sa{hr}.
    have : W8 %% N_256 < N_256 by rewrite ltz_mod; exact N_256_pos.
    have : 0 <= W8 %% N_256 by rewrite modz_ge0; smt(N_256_pos).
    rewrite hsa hsb /W4 /W3 /W2 /W; smt().
  wp; ecall (fn_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr hprod hlt res_r hb_lo hb_hi hmod.
  rewrite !ptr_add_small //=.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_r.`1)
      (W64.to_uint outp0 + 8) res_r.`2) (W64.to_uint outp0 + 16) res_r.`3)
      (W64.to_uint outp0 + 24) res_r.`4 = store4 m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 by done.
  rewrite !hmem store4_val hmod hprod.
  split; first by smt().
  split.
  - have h1 :
      (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_N256) %% N_256 * (W8 %% N_256) %% N_256 =
      (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_N256 * W8) %% N_256
      by rewrite modzMml modzMmr.
    rewrite -modzMml h1 modzMml.
    have -> :
      load4_val m0 ap0 * load4_val m0 bp0 * R_INV_N256 * W8 * R_INV_N256 =
      load4_val m0 ap0 * load4_val m0 bp0 * (W4 * R_INV_N256) * (W4 * R_INV_N256)
      by rewrite /W8 /W4 /W3 /W2 /W; smt().
    by rewrite -modzMmr p256_n_mont_inv /= -modzMml -modzMmr p256_n_mont_inv /= modz_mod.
  - move=> j hj; exact (store4_frame m0 outp0 res_r.`1 res_r.`2 res_r.`3 res_r.`4 j hj).
qed.

lemma sfj_p256_fn_mul_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  phoare [ P256_fn_mont.M.sfj_p256_fn_mul :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha hb; conseq (: true ==> true) (sfj_p256_fn_mul_hoare m0 outp0 ap0 bp0 hout hap hbp ha hb) => //.
  by proc; inline *; islossless.
qed.

(* 7. sfj_p256_fn_add *)
lemma sfj_p256_fn_add_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  phoare [ P256_fn_mont.M.sfj_p256_fn_add :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; proc.
  wp; ecall (fn_sub_n_if_ge_spec a0 a1 a2 a3 c4); wp; skip => />.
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
  move=> _ _ res_fn hb_lo hb_hi hmod.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) res_fn.`1)
      (W64.to_uint outp0 + 8) res_fn.`2) (W64.to_uint outp0 + 16) res_fn.`3)
      (W64.to_uint outp0 + 24) res_fn.`4 = store4 m0 outp0 res_fn.`1 res_fn.`2 res_fn.`3 res_fn.`4 by done.
  rewrite !hmem store4_val hmod hsum.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 outp0 res_fn.`1 res_fn.`2 res_fn.`3 res_fn.`4 j hj).
qed.

(* 8. sfj_p256_fn_sub *)
lemma sfj_p256_fn_sub_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  phoare [ P256_fn_mont.M.sfj_p256_fn_sub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_256 /\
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
  have hmk0 : (W64.of_int P256_N0 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_N0 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk1 : (W64.of_int P256_N1 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_N1 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk2 : (W64.of_int P256_N2 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_N2 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  have hmk3 : (W64.of_int P256_N3 `&` (if cf then W64.onew else W64.zero)) =
              (if cf then W64.of_int P256_N3 else W64.zero).
  - by case: cf => /=; rewrite ?andw_onew_r ?andw_zero_r //=.
  rewrite hmk0 hmk1 hmk2 hmk3 /=.
  have ha := add4_chain d0 d1 d2 d3
               (if cf then W64.of_int P256_N0 else W64.zero)
               (if cf then W64.of_int P256_N1 else W64.zero)
               (if cf then W64.of_int P256_N2 else W64.zero)
               (if cf then W64.of_int P256_N3 else W64.zero) false.
  move: ha;
  case (ADCX_64 d0 (if cf then W64.of_int P256_N0 else W64.zero) false) => ac1 r0 /=;
  case (ADCX_64 d1 (if cf then W64.of_int P256_N1 else W64.zero) ac1) => ac2 r1 /=;
  case (ADCX_64 d2 (if cf then W64.of_int P256_N2 else W64.zero) ac2) => ac3 r2 /=;
  case (ADCX_64 d3 (if cf then W64.of_int P256_N3 else W64.zero) ac3) => ac4 r3 /= heq_add.
  have hN : val4 (W64.of_int P256_N0) (W64.of_int P256_N1) (W64.of_int P256_N2) (W64.of_int P256_N3) = N_256.
  - by rewrite /val4 !W64.of_uintK /N_256 W64_mod /W.
  have hm_val :
    val4 (if cf then W64.of_int P256_N0 else W64.zero)
         (if cf then W64.of_int P256_N1 else W64.zero)
         (if cf then W64.of_int P256_N2 else W64.zero)
         (if cf then W64.of_int P256_N3 else W64.zero) = b2i cf * N_256.
  - by case cf; [rewrite b2i1 hN | rewrite b2i0 /val4 ?W64.to_uint0].
  have ? := load4_val_bounds m0 ap0; have ? := load4_val_bounds m0 bp0.
  have ? := val4_bounds d0 d1 d2 d3; have ? := val4_bounds r0 r1 r2 r3.
  have hval : val4 r0 r1 r2 r3 + W4 * b2i ac4 =
              load4_val m0 ap0 - load4_val m0 bp0 + b2i cf * (N_256 + W4).
  - move: heq_sub heq_add hm_val; rewrite ?b2i0 /= /load4_val /load4 /= /W4 /b2i; smt().
  have hc_match : ac4 = cf.
  - case cf => hcf; move: hval; rewrite hcf ?b2i0 ?b2i1 /b2i; [rewrite /N_256 /W4 /W3 /W2 /W; smt() | smt()].
  have hfinal : val4 r0 r1 r2 r3 = load4_val m0 ap0 - load4_val m0 bp0 + b2i cf * N_256.
  - by move: hval; rewrite hc_match /b2i /W4; smt().
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) r0)
      (W64.to_uint outp0 + 8) r1) (W64.to_uint outp0 + 16) r2)
      (W64.to_uint outp0 + 24) r3 =
    store4 m0 outp0 r0 r1 r2 r3 by done.
  rewrite hmem store4_val.
  split; first by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
  split.
  - apply (mod_cong_shift (val4 r0 r1 r2 r3) (load4_val m0 ap0 - load4_val m0 bp0) (b2i cf) N_256).
    + by move: heq_sub hfinal; case: cf => /=; rewrite ?b2i1 ?b2i0 /W4; smt().
    + by exact hfinal.
  - move=> j hj; exact (store4_frame m0 outp0 r0 r1 r2 r3 j hj).
qed.
