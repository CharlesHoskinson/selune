require import AllCore IntDiv CoreMap List Distr.
from Jasmin require import JModel_x86.
require import Array4 Common P256_fp_mont P256_fp_mont_proof Primes.

section P256Sqrt.

lemma P_256_eq_val : P_256 = P_256_val.
proof. by rewrite /P_256 /P_256_val /W3 /W2 /W. qed.

lemma prime_P_256 : prime P_256.
proof. by rewrite P_256_eq_val; exact prime_P_256_val. qed.

lemma P_256_mod4 : P_256 %% 4 = 3.
proof. by rewrite P_256_eq_val; exact P_256_val_mod4. qed.

lemma pow2_128 : exp 2 128 = W2.
proof. by rewrite (_ : 128 = 64 * 2) // exprM pow2_64 expr2 /W2 /W. qed.

lemma pow2_256 : exp 2 256 = W4.
proof. by rewrite (_ : 256 = 128 * 2) // exprM pow2_128 expr2 /W4 /W2 /W. qed.

lemma P_256_lt_W4 : P_256 < W4.
proof. by rewrite /P_256 /W4 /W3 /W2 /W. qed.

op [opaque] p2 (k : int) : int = exp 2 k.

lemma p2_def (k : int) : p2 k = exp 2 k by rewrite /p2.

lemma p2_ge0 (k : int) : 0 <= k => 0 < p2 k by rewrite /p2; exact pow2_ge0.

lemma p2_sub1_ge0 (k : int) : 0 <= k => 0 <= p2 k - 1.
proof. move=> hk; have := p2_ge0 k hk; smt(). qed.

lemma p2_mul (a b : int) : 0 <= a => 0 <= b => p2 (a + b) = p2 a * p2 b.
proof. by move=> ha hb; rewrite /p2 exprD_nneg. qed.

lemma P_256_sqrt_exp :
  (P_256 + 1) %/ 4 = ((p2 64 - p2 32 + 1) * p2 96 + 1) * p2 94.
proof.
  rewrite /p2.
  have h30 : exp 2 30 = 1073741824 by rewrite (_ : 30 = 16 + 8 + 4 + 2) // !exprD_nneg // pow2_16 pow2_8 pow2_4 pow2_2.
  have h64 : exp 2 64 = exp 2 32 * exp 2 32 by rewrite (_ : 64 = 32 + 32) // exprD_nneg.
  have h94 : exp 2 94 = exp 2 32 * exp 2 32 * exp 2 30 by rewrite (_ : 94 = 32 + 32 + 30) // !exprD_nneg.
  have h96 : exp 2 96 = exp 2 32 * exp 2 32 * exp 2 32 by rewrite (_ : 96 = 32 + 32 + 32) // !exprD_nneg.
  by rewrite h96 h94 h64 h30 pow2_32 /P_256 /W3 /W2 /W.
qed.

op [opaque] mp (x e p : int) : int = exp x e %% p.

lemma mp_def (x e p : int) : mp x e p = exp x e %% p by rewrite /mp.

op [opaque] mpm (x e p : int) : int = (exp x e * W4) %% p.

lemma mpm_def (x e p : int) : mpm x e p = (exp x e * W4) %% p by rewrite /mpm.

lemma mpm1 (x : int) : (x * W4) %% P_256 = mpm x 1 P_256.
proof. by rewrite /mpm expr1. qed.

lemma mpm_bounds (x e : int) : 0 <= mpm x e P_256 < P_256.
proof. by rewrite /mpm modz_cmp; smt(P_256_pos). qed.

lemma mpm_mul (x e1 e2 : int) :
  0 <= e1 => 0 <= e2 =>
  (mpm x e1 P_256 * mpm x e2 P_256 * R_INV_P256) %% P_256 = mpm x (e1 + e2) P_256.
proof.
  move=> he1 he2; rewrite /mpm.
  have -> :
    ((exp x e1 * W4) %% P_256 * ((exp x e2 * W4) %% P_256) * R_INV_P256) %% P_256 =
    (((exp x e1 * W4) * (exp x e2 * W4)) * R_INV_P256) %% P_256.
  - by smt(modzMml modzMmr).
  have -> : (exp x e1 * W4) * (exp x e2 * W4) * R_INV_P256 =
            (exp x e1 * exp x e2 * W4) * (W4 * R_INV_P256) by ring.
  by rewrite -modzMmr p256_mont_inv /= -exprD_nneg.
qed.

lemma mpm_sqr (x e : int) :
  0 <= e =>
  (mpm x e P_256 * mpm x e P_256 * R_INV_P256) %% P_256 = mpm x (e * 2) P_256.
proof.
  move=> he.
  by rewrite (_ : e * 2 = e + e) 1:/#; exact (mpm_mul x e e he he).
qed.

lemma mpm_ones (a b : int) :
  0 <= a => 0 <= b =>
  0 <= a + b /\
  (p2 a - 1) * p2 b + (p2 b - 1) = p2 (a + b) - 1.
proof.
  move=> ha hb; split; first smt().
  by rewrite p2_mul //; ring.
qed.

lemma mpm_from_mont (x e : int) :
  (mpm x e P_256 * R_INV_P256) %% P_256 = mp x e P_256.
proof.
  by rewrite /mpm /mp; smt(modzMml modzMmr p256_mont_inv).
qed.

lemma mpm_sqr_eq_iff (x e : int) :
  0 <= e =>
  ((mpm x e P_256 * mpm x e P_256 * R_INV_P256) %% P_256 = mpm x 1 P_256 <=>
   (mp x e P_256 * mp x e P_256) %% P_256 = x %% P_256).
proof.
  move=> he.
  have hL :
    (mpm x e P_256 * mpm x e P_256 * R_INV_P256) %% P_256 =
    ((mp x e P_256 * mp x e P_256) * W4) %% P_256.
  - by rewrite /mpm /mp; smt(modzMml modzMmr p256_mont_inv).
  rewrite hL /mpm expr1; split => h.
  - have h2 : (((mp x e P_256 * mp x e P_256) * W4) %% P_256 * R_INV_P256) %% P_256 =
              ((x * W4) %% P_256 * R_INV_P256) %% P_256 by rewrite h.
    by move: h2; rewrite /mp; smt(modzMml modzMmr p256_mont_inv).
  - have -> : (mp x e P_256 * mp x e P_256 * W4) %% P_256 =
              ((mp x e P_256 * mp x e P_256) %% P_256 * W4) %% P_256 by rewrite modzMml.
    by rewrite h modzMml.
qed.

lemma sqrt_mod_3mod4_mp (p a : int) :
  prime p => p %% 4 = 3 =>
  (exists y, (y * y) %% p = a %% p) =>
  (mp a ((p + 1) %/ 4) p * mp a ((p + 1) %/ 4) p) %% p = a %% p.
proof.
  move=> hp hp4 hy; rewrite /mp.
  exact (sqrt_mod_3mod4_complete p a hp hp4 hy).
qed.

lemma mul_4x4_stack_ll : islossless P256_fp_mont.M.mul_4x4_stack.
proof. by proc; islossless. qed.

lemma sqr_4x4_stack_ll : islossless P256_fp_mont.M.sqr_4x4_stack.
proof. by proc; islossless. qed.

lemma fp_mont_reduce512_ll : islossless P256_fp_mont.M.fp_mont_reduce512.
proof. by proc; islossless. qed.

lemma fp_red_step_ll : islossless P256_fp_mont.M.fp_red_step.
proof. by proc; islossless. qed.

lemma fp_sub_p_if_ge_ll : islossless P256_fp_mont.M.fp_sub_p_if_ge.
proof. by proc; islossless. qed.

lemma fp_mul_mont_reg_ll : islossless P256_fp_mont.M.fp_mul_mont_reg.
proof. by proc; call fp_mont_reduce512_ll; call mul_4x4_stack_ll; auto. qed.

lemma fp_sqr_mont_reg_ll : islossless P256_fp_mont.M.fp_sqr_mont_reg.
proof. by proc; call fp_mont_reduce512_ll; call sqr_4x4_stack_ll; auto. qed.

lemma fp_mul_mont_reg_hoare (a0_in a1_in a2_in a3_in b0_in b1_in b2_in b3_in : W64.t) :
  hoare [ P256_fp_mont.M.fp_mul_mont_reg :
    a0 = a0_in /\ a1 = a1_in /\ a2 = a2_in /\ a3 = a3_in /\
    b0 = b0_in /\ b1 = b1_in /\ b2 = b2_in /\ b3 = b3_in /\
    val4 a0_in a1_in a2_in a3_in * val4 b0_in b1_in b2_in b3_in < W4 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 a0_in a1_in a2_in a3_in * val4 b0_in b1_in b2_in b3_in * R_INV_P256) %% P_256
  ].
proof.
  proc.
  seq 11 : (val8 t0 t1 t2 t3 t4 t5 t6 t7 = val4 a0_in a1_in a2_in a3_in * val4 b0_in b1_in b2_in b3_in /\
            val4 a0_in a1_in a2_in a3_in * val4 b0_in b1_in b2_in b3_in < W4 * P_256).
  - by ecall (mul_4x4_stack_hoare sa sb); wp; skip => /> hab res_m ->.
  ecall (fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr -> hab.
  by split; [exact hab | move=> _ r hrlo hrp ->].
qed.

lemma fp_sqr_mont_reg_hoare (a0_in a1_in a2_in a3_in : W64.t) :
  hoare [ P256_fp_mont.M.fp_sqr_mont_reg :
    a0 = a0_in /\ a1 = a1_in /\ a2 = a2_in /\ a3 = a3_in /\
    val4 a0_in a1_in a2_in a3_in * val4 a0_in a1_in a2_in a3_in < W4 * P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 =
      (val4 a0_in a1_in a2_in a3_in * val4 a0_in a1_in a2_in a3_in * R_INV_P256) %% P_256
  ].
proof.
  proc.
  seq 6 : (val8 t0 t1 t2 t3 t4 t5 t6 t7 = val4 a0_in a1_in a2_in a3_in * val4 a0_in a1_in a2_in a3_in /\
           val4 a0_in a1_in a2_in a3_in * val4 a0_in a1_in a2_in a3_in < W4 * P_256).
  - by ecall (sqr_4x4_stack_hoare sa); wp; skip => /> haa res_m ->.
  ecall (fp_mont_reduce512_hoare t0 t1 t2 t3 t4 t5 t6 t7); skip => /> &hr -> haa.
  by split; [exact haa | move=> _ r hrlo hrp ->].
qed.

lemma fp_sqr_n_loop_ll : islossless P256_fp_mont.M.fp_sqr_n_loop.
proof.
  proc; wp.
  while (loop_c = (W64.zero \ult s_n)) (W64.to_uint s_n).
  - move=> z; wp; call fp_sqr_mont_reg_ll; wp; skip => /> &hr hlt.
    have hgt : 0 < W64.to_uint s_n{hr} by move: hlt; rewrite W64.ultE W64.to_uint0.
    have hsub : W64.to_uint (s_n{hr} - W64.of_int 1) = W64.to_uint s_n{hr} - 1.
    - rewrite W64.to_uintB ?W64.uleE ?W64.of_uintK //; smt().
    by rewrite hsub; smt(W64.to_uint0).
  by wp; skip => /> *; rewrite W64.ultE W64.to_uint0; smt(W64.to_uint_cmp).
qed.

lemma fp_sqr_n_loop_hoare (a0_in a1_in a2_in a3_in : W64.t) (x e k : int) (msf_in : W64.t) :
  hoare [ P256_fp_mont.M.fp_sqr_n_loop :
    a0 = a0_in /\ a1 = a1_in /\ a2 = a2_in /\ a3 = a3_in /\
    n = W64.of_int k /\ msf = msf_in /\
    0 <= e /\ 0 <= k < W /\ val4 a0_in a1_in a2_in a3_in = mpm x e P_256 ==>
    0 <= val4 res.`1 res.`2 res.`3 res.`4 < P_256 /\
    val4 res.`1 res.`2 res.`3 res.`4 = mpm x (e * p2 k) P_256
  ].
proof.
  proc; wp.
  while (
    loop_c = (W64.zero \ult s_n) /\
    0 <= e /\ 0 <= k < W /\
    0 <= W64.to_uint s_n <= k /\
    val4 a0 a1 a2 a3 = mpm x (e * p2 (k - W64.to_uint s_n)) P_256
  ).
  - wp; ecall (fp_sqr_mont_reg_hoare a0 a1 a2 a3); wp; skip => /> &hr he hk0 hkw hs0 hsk hva2 hc.
    have hpos : 0 < W64.to_uint s_n{hr} by move: hc; rewrite W64.ultE W64.to_uint0.
    have [hm0 hmp] := mpm_bounds x (e * p2 (k - W64.to_uint s_n{hr})).
    split.
    + rewrite hva2; have := P_256_lt_W4; smt(P_256_pos).
    + move=> _ r hrlo hrlt hreq.
      have hsub : W64.to_uint (s_n{hr} - W64.of_int 1) = W64.to_uint s_n{hr} - 1.
      - rewrite W64.to_uintB ?W64.uleE ?W64.of_uintK //; smt().
      rewrite hsub; split; first smt().
      have he_nn : 0 <= e * p2 (k - W64.to_uint s_n{hr}).
      - have := p2_ge0 (k - W64.to_uint s_n{hr}) _; smt().
      rewrite hreq hva2 mpm_sqr // (_ : k - (W64.to_uint s_n{hr} - 1) = (k - W64.to_uint s_n{hr}) + 1) 1:/#.
      have hp21 : p2 1 = 2 by rewrite /p2 expr1.
      rewrite (p2_mul (k - W64.to_uint s_n{hr}) 1) // 1:/# hp21.
      by congr; ring.
  wp; skip => /> he hk0 hkw hva.
  have hnk : W64.to_uint (W64.of_int k) = k by rewrite W64.of_uintK pmod_small // /W; smt().
  rewrite hnk hva /= /p2 expr0 /=; split; first smt().
  move=> a0_f a1_f a2_f a3_f loop_c_f s_n_f hnl hc_f hs0 hsk heq_f.
  have hsn0 : W64.to_uint s_n_f = 0 by move: hc_f; rewrite W64.ultE W64.to_uint0; smt(W64.to_uint_cmp).
  by move: heq_f; rewrite hsn0 /= => ->; smt(mpm_bounds).
qed.

lemma nz_bit_shr63 (w : W64.t) :
  (((- w) `|` w) `>>` W8.of_int 63) =
  (if w = W64.zero then W64.zero else W64.one).
proof.
  rewrite W64.to_uint_eq W64.shr_div_le //.
  case (w = W64.zero) => [-> /= | hw /=].
  - by rewrite W64.to_uintN W64.to_uint0 /=.
  - have hbit : (((-w) `|` w)).[63].
    + rewrite W64.orwE !W64.get_to_uint //= W64.to_uintN.
      have ? := to_uint_bound w; have ? : W64.to_uint w <> 0 by smt(W64.to_uint_eq W64.to_uint0).
      by rewrite W64_mod /W /=; smt().
    have hb : 0 <= W64.to_uint ((-w) `|` w) < W by exact to_uint_bound.
    by move: hbit hb; rewrite W64.get_to_uint //= /W; smt().
qed.

lemma W64_one_neq_zero : (W64.one = W64.zero) = false.
proof. by rewrite W64.to_uint_eq W64.to_uint1 W64.to_uint0. qed.

lemma W64_zero_neq_one : (W64.zero = W64.one) = false.
proof. by rewrite W64.to_uint_eq W64.to_uint0 W64.to_uint1. qed.

lemma sfj_p256_fp_sqrt_pub_ll : islossless P256_fp_mont.M.sfj_p256_fp_sqrt_pub.
proof.
  proc; wp.
  wp; call fp_sub_p_if_ge_ll.
  wp; do 4! call fp_red_step_ll.
  wp; call fp_sqr_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_n_loop_ll.
  wp; call fp_mul_mont_reg_ll.
  wp; call fp_sqr_mont_reg_ll.
  wp; call fp_mul_mont_reg_ll.
  by auto.
qed.

lemma sfj_p256_fp_sqrt_pub_hoare (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  hoare [ P256_fp_mont.M.sfj_p256_fp_sqrt_pub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    (res = W64.one \/ res = W64.zero) /\
    (res = W64.one <=> exists y, (y * y) %% P_256 = load4_val m0 ap0 %% P_256) /\
    (res = W64.one => (load4_val Glob.mem outp0 * load4_val Glob.mem outp0) %% P_256 = load4_val m0 ap0 %% P_256) /\
    (res = W64.zero => load4_val Glob.mem outp0 = 0) /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> houtp hap; proc.
  pose a := load4_val m0 ap0.
  have ha_bnd : 0 <= a < W4 by rewrite /a; exact (load4_val_bounds m0 ap0).
  (* 1. Load a and compute sam = mpm a 1 *)
  seq 23 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 a0 a1 a2 a3 = mpm a 1 P_256 /\
    sam.[0] = a0 /\ sam.[1] = a1 /\ sam.[2] = a2 /\ sam.[3] = a3
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3); wp; skip => />.
    rewrite ?protect_64E ?ptr_add_small //=.
    have heqa : val4 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                     (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24)) = a
      by rewrite /a /load4_val /load4.
    have hbval : val4 (W64.of_int 3) (W64.of_int R2_P256_1)
                      (W64.of_int R2_P256_2) (W64.of_int R2_P256_3) = W8 %% P_256
      by exact p256_r2_val.
    rewrite heqa hbval.
    have hb_lt : 0 <= W8 %% P_256 < P_256 by rewrite modz_cmp; smt(P_256_pos).
    split; first by have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r hrlo hrp ->.
    have -> : (a * (W8 %% P_256) * R_INV_P256) %% P_256 = (a * W4) %% P_256.
    - by rewrite (_ : W8 = W4 * W4) 1:/W8; smt(modzMml modzMmr p256_mont_inv).
    by rewrite mpm1.

  (* 2. x2 = a^(p2 2 - 1) *)
  seq 10 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 sx2.[0] sx2.[1] sx2.[2] sx2.[3] = mpm a (p2 2 - 1) P_256 /\
    val4 a0 a1 a2 a3 = mpm a (p2 2 - 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_mont_reg_hoare a0 a1 a2 a3); skip => /> &hr hsam.
    have [hm10 hm1p] := mpm_bounds a 1.
    split; first by rewrite hsam; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r1 hr1lo hr1p hr1eq.
    have [hm20 hm2p] := mpm_bounds a 2.
    split; first by rewrite hr1eq hsam mpm_sqr // (_ : 1 * 2 = 2) //; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    by rewrite hr1eq hsam mpm_sqr // mpm_mul // /p2 pow2_2.

  (* 3. x4 = a^(p2 4 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 sx4.[0] sx4.[1] sx4.[2] sx4.[3] = mpm a (p2 4 - 1) P_256 /\
    val4 a0 a1 a2 a3 = mpm a (p2 4 - 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a (p2 2 - 1) 2 msf); wp; skip => /> &hr hsam hsx2 haa.
    have hge1 : 0 <= p2 2 - 1 by apply p2_sub1_ge0.
    have hp2_2 : 0 < p2 2 by apply p2_ge0.
    have hge2 : 0 <= (p2 2 - 1) * p2 2 by smt().
    split; first by rewrite hge1 /W haa.
    move=> _ _ r1 hr1lo hr1p hr1eq.
    have [hm10 hm1p] := mpm_bounds a ((p2 2 - 1) * p2 2).
    have [hm20 hm2p] := mpm_bounds a (p2 2 - 1).
    split; first by rewrite hr1eq hsx2; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    rewrite ?Array4.get_setE //= hr1eq hsx2 mpm_mul //.
    by have [_ ->] := mpm_ones 2 2 _ _.

  (* 4. x8 = a^(p2 8 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 sx8.[0] sx8.[1] sx8.[2] sx8.[3] = mpm a (p2 8 - 1) P_256 /\
    val4 a0 a1 a2 a3 = mpm a (p2 8 - 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a (p2 4 - 1) 4 msf); wp; skip => /> &hr hsam hsx4 haa.
    have hge1 : 0 <= p2 4 - 1 by apply p2_sub1_ge0.
    have hp2_4 : 0 < p2 4 by apply p2_ge0.
    have hge2 : 0 <= (p2 4 - 1) * p2 4 by smt().
    split; first by rewrite hge1 /W haa.
    move=> _ _ r1 hr1lo hr1p hr1eq.
    have [hm10 hm1p] := mpm_bounds a ((p2 4 - 1) * p2 4).
    have [hm20 hm2p] := mpm_bounds a (p2 4 - 1).
    split; first by rewrite hr1eq hsx4; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    rewrite ?Array4.get_setE //= hr1eq hsx4 mpm_mul //.
    by have [_ ->] := mpm_ones 4 4 _ _.

  (* 5. x16 = a^(p2 16 - 1) *)
  seq 11 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 sx16.[0] sx16.[1] sx16.[2] sx16.[3] = mpm a (p2 16 - 1) P_256 /\
    val4 a0 a1 a2 a3 = mpm a (p2 16 - 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a (p2 8 - 1) 8 msf); wp; skip => /> &hr hsam hsx8 haa.
    have hge1 : 0 <= p2 8 - 1 by apply p2_sub1_ge0.
    have hp2_8 : 0 < p2 8 by apply p2_ge0.
    have hge2 : 0 <= (p2 8 - 1) * p2 8 by smt().
    split; first by rewrite hge1 /W haa.
    move=> _ _ r1 hr1lo hr1p hr1eq.
    have [hm10 hm1p] := mpm_bounds a ((p2 8 - 1) * p2 8).
    have [hm20 hm2p] := mpm_bounds a (p2 8 - 1).
    split; first by rewrite hr1eq hsx8; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    rewrite ?Array4.get_setE //= hr1eq hsx8 mpm_mul //.
    by have [_ ->] := mpm_ones 8 8 _ _.

  (* 6. x32 = a^(p2 32 - 1) *)
  seq 7 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 a0 a1 a2 a3 = mpm a (p2 32 - 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a (p2 16 - 1) 16 msf); wp; skip => /> &hr hsam hsx16 haa.
    have hge1 : 0 <= p2 16 - 1 by apply p2_sub1_ge0.
    have hp2_16 : 0 < p2 16 by apply p2_ge0.
    have hge2 : 0 <= (p2 16 - 1) * p2 16 by smt().
    split; first by rewrite hge1 /W haa.
    move=> _ _ r1 hr1lo hr1p hr1eq.
    have [hm10 hm1p] := mpm_bounds a ((p2 16 - 1) * p2 16).
    have [hm20 hm2p] := mpm_bounds a (p2 16 - 1).
    split; first by rewrite hr1eq hsx16; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    rewrite hr1eq hsx16 mpm_mul //.
    by have [_ ->] := mpm_ones 16 16 _ _.

  (* 7. n = 32; mul sam -> p2 64 - p2 32 + 1 *)
  seq 7 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 a0 a1 a2 a3 = mpm a (p2 64 - p2 32 + 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a (p2 32 - 1) 32 msf); wp; skip => /> &hr hsam haa.
    have hge1 : 0 <= p2 32 - 1 by apply p2_sub1_ge0.
    have hp2_32 : 0 < p2 32 by apply p2_ge0.
    have hge2 : 0 <= (p2 32 - 1) * p2 32 by smt().
    split; first by rewrite hge1 /W haa.
    move=> _ _ r1 hr1lo hr1p hr1eq.
    have [hm10 hm1p] := mpm_bounds a ((p2 32 - 1) * p2 32).
    have [hm20 hm2p] := mpm_bounds a 1.
    split; first by rewrite hr1eq hsam; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    rewrite hr1eq hsam mpm_mul //.
    by rewrite (_ : 64 = 32 + 32) // p2_mul //; congr; ring.

  (* 8. n = 96; mul sam -> (p2 64 - p2 32 + 1) * p2 96 + 1 *)
  have hge_64 : 0 <= p2 64 - p2 32 + 1.
  - have h32 : 0 < p2 32 by apply p2_ge0.
    by rewrite (_ : 64 = 32 + 32) // p2_mul //; smt().
  seq 7 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 a0 a1 a2 a3 = mpm a ((p2 64 - p2 32 + 1) * p2 96 + 1) P_256
  ).
  - wp; ecall (fp_mul_mont_reg_hoare a0 a1 a2 a3 b0 b1 b2 b3).
    wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a (p2 64 - p2 32 + 1) 96 msf); wp; skip => /> &hr hsam haa.
    have hp2_96 : 0 < p2 96 by apply p2_ge0.
    have hge2 : 0 <= (p2 64 - p2 32 + 1) * p2 96 by smt().
    move=> _ _ r1 hr1lo hr1p hr1eq.
    have [hm10 hm1p] := mpm_bounds a ((p2 64 - p2 32 + 1) * p2 96).
    have [hm20 hm2p] := mpm_bounds a 1.
    split; first by rewrite hr1eq hsam; have := P_256_lt_W4; smt(P_256_pos).
    move=> _ r2 hr2lo hr2p ->.
    by rewrite hr1eq hsam mpm_mul.

  (* 9. n = 94; save sy = mpm a ((P_256 + 1) %/ 4) P_256 *)
  have hp2_96' : 0 < p2 96 by apply p2_ge0.
  have hge_96 : 0 <= (p2 64 - p2 32 + 1) * p2 96 + 1 by smt().
  seq 6 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 sy.[0] sy.[1] sy.[2] sy.[3] = mpm a ((P_256 + 1) %/ 4) P_256 /\
    a0 = sy.[0] /\ a1 = sy.[1] /\ a2 = sy.[2] /\ a3 = sy.[3]
  ).
  - wp; ecall (fp_sqr_n_loop_hoare a0 a1 a2 a3 a ((p2 64 - p2 32 + 1) * p2 96 + 1) 94 msf); wp; skip => /> &hr hsam haa.
    move=> _ _ r1 hr1lo hr1p ->.
    by rewrite P_256_sqrt_exp ?Array4.get_setE.

  (* 10. Check y^2 == sam and decode ok / mask *)
  seq 1 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sam.[0] sam.[1] sam.[2] sam.[3] = mpm a 1 P_256 /\
    val4 sy.[0] sy.[1] sy.[2] sy.[3] = mpm a ((P_256 + 1) %/ 4) P_256 /\
    0 <= val4 a0 a1 a2 a3 < P_256 /\
    val4 a0 a1 a2 a3 = (mpm a ((P_256 + 1) %/ 4) P_256 * mpm a ((P_256 + 1) %/ 4) P_256 * R_INV_P256) %% P_256
  ).
  - ecall (fp_sqr_mont_reg_hoare a0 a1 a2 a3); skip => /> &hr hsam hsy.
    have [hm0 hmp] := mpm_bounds a ((P_256 + 1) %/ 4).
    split; first by rewrite hsy; have := P_256_lt_W4; smt(P_256_pos).
    by move=> _ r hrlo hrp ->; rewrite hsy.

  seq 25 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    val4 sy.[0] sy.[1] sy.[2] sy.[3] = mpm a ((P_256 + 1) %/ 4) P_256 /\
    a0 = sy.[0] /\ a1 = sy.[1] /\ a2 = sy.[2] /\ a3 = sy.[3] /\
    p3 = W64.of_int P256_P3 /\
    (ok = W64.one \/ ok = W64.zero) /\
    (ok = W64.one <=> exists y, (y * y) %% P_256 = a %% P_256) /\
    mask = if ok = W64.one then W64.onew else W64.zero
  ).
  - wp; skip => /> &hr hsam hsy hchk_lo hchk_lt hchk_val.
    have he_ge0 : 0 <= (P_256 + 1) %/ 4 by have := P_256_pos; smt().
    have hdiff0 :
      ((a0{hr} `^` sam{hr}.[0]) `|` (a1{hr} `^` sam{hr}.[1]) `|`
       (a2{hr} `^` sam{hr}.[2]) `|` (a3{hr} `^` sam{hr}.[3]) = W64.zero) <=>
      (mp a ((P_256 + 1) %/ 4) P_256 * mp a ((P_256 + 1) %/ 4) P_256) %% P_256 = a %% P_256.
    - rewrite or4_zero.
      have hl :
        (a0{hr} = sam{hr}.[0] /\ a1{hr} = sam{hr}.[1] /\ a2{hr} = sam{hr}.[2] /\ a3{hr} = sam{hr}.[3]) <=>
        val4 a0{hr} a1{hr} a2{hr} a3{hr} = val4 sam{hr}.[0] sam{hr}.[1] sam{hr}.[2] sam{hr}.[3].
      - by split => [[-> [-> [-> ->]]] // | hinj]; exact (val4_inj _ _ _ _ _ _ _ _ hinj).
      have hx : forall (x y : W64.t), (x +^ y = W64.zero) <=> (x = y).
      - by move=> x y; rewrite W64.WRing.addr_eq0; split => [-> | ->]; smt(W64.xorwK).
      rewrite !hx hl hchk_val hsam.
      exact (mpm_sqr_eq_iff a ((P_256 + 1) %/ 4) he_ge0).
    rewrite nz_bit_shr63.
    case (
      (a0{hr} `^` sam{hr}.[0]) `|` (a1{hr} `^` sam{hr}.[1]) `|`
      (a2{hr} `^` sam{hr}.[2]) `|` (a3{hr} `^` sam{hr}.[3]) = W64.zero
    ) => [hd | hnd] /=.
    + have hm1 : - W64.one = W64.onew.
      - by have := neg_bit_mask W64.one _; [right; done |]; rewrite W64_one_neq_zero.
      have hsq : (mp a ((P_256 + 1) %/ 4) P_256 * mp a ((P_256 + 1) %/ 4) P_256) %% P_256 = a %% P_256.
      - by rewrite -hdiff0.
      by split; [exists (mp a ((P_256 + 1) %/ 4) P_256) | exact hm1].
    + have hz0 : - W64.zero = W64.zero by have := neg_bit_mask W64.zero _; [left; done |].
      rewrite hz0 W64_zero_neq_one /=.
      move=> y; case (y * y %% P_256 = a %% P_256) => [hy | //].
      have hex : exists y0, (y0 * y0) %% P_256 = a %% P_256 by exists y.
      have hsq := sqrt_mod_3mod4_mp P_256 a prime_P_256 P_256_mod4 hex.
      by move: hnd; rewrite hdiff0 hsq.

  (* 11. Un-Montgomery sy via 4 * fp_red_step + fp_sub_p_if_ge + mask + store *)
  seq 4 : (
    Glob.mem = m0 /\ s_outp = outp0 /\
    (ok = W64.one \/ ok = W64.zero) /\
    (ok = W64.one <=> exists y, (y * y) %% P_256 = a %% P_256) /\
    (mask = if ok = W64.one then W64.onew else W64.zero) /\
    0 <= val4 a0 a1 a2 a3 < P_256 /\
    val4 a0 a1 a2 a3 = mp a ((P_256 + 1) %/ 4) P_256
  ).
  - ecall (fp_red_step_hoare a0 a1 a2 a3).
    ecall (fp_red_step_hoare a0 a1 a2 a3).
    ecall (fp_red_step_hoare a0 a1 a2 a3).
    ecall (fp_red_step_hoare a0 a1 a2 a3).
    skip => /> &hr hsy hok hiff r1 hr1 r2 hr2 r3 hr3 r4 hr4.
    pose K := W64.to_uint sy{hr}.[0] + W * W64.to_uint r1.`1 +
              W2 * W64.to_uint r2.`1 + W3 * W64.to_uint r3.`1.
    have hb0 : 0 <= W64.to_uint sy{hr}.[0] < W by exact to_uint_bound.
    have hb1 : 0 <= W64.to_uint r1.`1 < W by exact to_uint_bound.
    have hb2 : 0 <= W64.to_uint r2.`1 < W by exact to_uint_bound.
    have hb3 : 0 <= W64.to_uint r3.`1 < W by exact to_uint_bound.
    have hK_bnd : 0 <= K < W4 by rewrite /K /W4 /W3 /W2; smt().
    have hW4 : W4 * val4 r4.`1 r4.`2 r4.`3 r4.`4 = mpm a ((P_256 + 1) %/ 4) P_256 + K * P_256.
    - rewrite /K /W4 /W3 /W2 /=.
      move: hr1 hr2 hr3 hr4; rewrite hsy; smt().
    have [hm0 hmp] := mpm_bounds a ((P_256 + 1) %/ 4).
    have hrb := val4_bounds r4.`1 r4.`2 r4.`3 r4.`4.
    have hval_bnd : 0 <= val4 r4.`1 r4.`2 r4.`3 r4.`4 < P_256.
    - have hW4pos : 0 < W4 by rewrite /W4 /W.
      smt(P_256_pos).
    split; first by smt().
    have hmod : (W4 * val4 r4.`1 r4.`2 r4.`3 r4.`4) %% P_256 = mpm a ((P_256 + 1) %/ 4) P_256 %% P_256.
    - by rewrite hW4 modzMDr.
    have hm_self : mpm a ((P_256 + 1) %/ 4) P_256 %% P_256 = mpm a ((P_256 + 1) %/ 4) P_256.
    - by rewrite pmod_small //; smt().
    have <- : (W4 * val4 r4.`1 r4.`2 r4.`3 r4.`4 * R_INV_P256) %% P_256 = val4 r4.`1 r4.`2 r4.`3 r4.`4.
    - have -> : W4 * val4 r4.`1 r4.`2 r4.`3 r4.`4 * R_INV_P256 =
                val4 r4.`1 r4.`2 r4.`3 r4.`4 * (W4 * R_INV_P256) by ring.
      by rewrite -modzMmr p256_mont_inv /= pmod_small //; smt().
    by rewrite -modzMml hmod hm_self mpm_from_mont.

  wp; ecall (fp_sub_p_if_ge_hoare a0 a1 a2 a3 z); wp; skip => /> &hr hok hiff hu0 hup heq_u.
  split; first by rewrite ?W64.to_uint0 /=; smt(P_256_pos).
  move=> _ r hr0 hrp hrmod.
  move: hrmod; rewrite ?W64.to_uint0 /= pmod_small 1:/# => hrmod.
  have heq_r : val4 r.`1 r.`2 r.`3 r.`4 = mp a ((P_256 + 1) %/ 4) P_256 by rewrite hrmod heq_u.
  rewrite ?protect_64E ?ptr_add_small //=.
  case hok => heq_res; rewrite heq_res /= ?W64_zero_neq_one /= ?andw_onew_r ?andw_zero_r; move: hiff; rewrite heq_res /= ?W64_zero_neq_one /= => hiff.
  - have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) r.`1)
        (W64.to_uint outp0 + 8) r.`2)
        (W64.to_uint outp0 + 16) r.`3)
        (W64.to_uint outp0 + 24) r.`4 =
      store4 m0 outp0 r.`1 r.`2 r.`3 r.`4 by rewrite /store4.
    rewrite hmem store4_val -/a.
    split; first by smt().
    split.
    + rewrite heq_r; exact (sqrt_mod_3mod4_mp P_256 a prime_P_256 P_256_mod4 hiff).
    split; first by rewrite W64_one_neq_zero.
    move=> j hj; exact (store4_frame m0 outp0 r.`1 r.`2 r.`3 r.`4 j hj).
  - have hmem :
      storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint outp0) W64.zero)
        (W64.to_uint outp0 + 8) W64.zero)
        (W64.to_uint outp0 + 16) W64.zero)
        (W64.to_uint outp0 + 24) W64.zero =
      store4 m0 outp0 W64.zero W64.zero W64.zero W64.zero by rewrite /store4.
    rewrite hmem store4_val -/a.
    have hz0 : val4 W64.zero W64.zero W64.zero W64.zero = 0 by rewrite /val4 !W64.to_uint0.
    rewrite hz0; split; first by smt(P_256_pos).
    split; first by smt().
    split; first by done.
    move=> j hj; exact (store4_frame m0 outp0 W64.zero W64.zero W64.zero W64.zero j hj).
qed.

lemma sfj_p256_fp_sqrt_pub_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  phoare [ P256_fp_mont.M.sfj_p256_fp_sqrt_pub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    (res = W64.one \/ res = W64.zero) /\
    (res = W64.one <=> exists y, (y * y) %% P_256 = load4_val m0 ap0 %% P_256) /\
    (res = W64.one => (load4_val Glob.mem outp0 * load4_val Glob.mem outp0) %% P_256 = load4_val m0 ap0 %% P_256) /\
    (res = W64.zero => load4_val Glob.mem outp0 = 0) /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> houtp hap.
  conseq (: true ==> true) (sfj_p256_fp_sqrt_pub_hoare m0 outp0 ap0 houtp hap) => //.
  exact sfj_p256_fp_sqrt_pub_ll.
qed.

end section P256Sqrt.
