require import AllCore IntDiv Ring.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array8 Common Primes Secp256k1_fp Secp256k1_fp_proof.

(* ============================================================================ *)
(* Secp256k1 Fp Square Root (sfj_k1_fp_sqrt_pub)                                *)
(* ============================================================================ *)

section K1Sqrt.

import Primes Ring.IntID.

lemma fp_canon_hoare (a0 : W64.t Array4.t) :
  hoare [ Secp256k1_fp.M.fp_canon :
    a = a0 ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = val4_arr a0 %% P_K1
  ].
proof.
  bypr => &m ha.
  have h1 : Pr[Secp256k1_fp.M.fp_canon(a{m}) @ &m : 0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1] = 1%r.
  - by byphoare (fp_canon_spec a0).
  have h0 : 0%r <= Pr[Secp256k1_fp.M.fp_canon(a{m}) @ &m : !(0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1)] by rewrite Pr[mu_ge0].
  have hle : Pr[Secp256k1_fp.M.fp_canon(a{m}) @ &m : (0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1) \/ !(0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1)] <= 1%r by rewrite Pr[mu_le1].
  have hd : Pr[Secp256k1_fp.M.fp_canon(a{m}) @ &m : (0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1) \/ !(0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1)] = Pr[Secp256k1_fp.M.fp_canon(a{m}) @ &m : 0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1] + Pr[Secp256k1_fp.M.fp_canon(a{m}) @ &m : !(0 <= val4_arr res < P_K1 /\ val4_arr res = val4_arr a0 %% P_K1)] by rewrite Pr[mu_disjoint]; smt().
  smt().
qed.

lemma P_K1_eq_val : P_K1 = P_K1_val.
proof. by rewrite /P_K1 /W4 /W3 /W2 /W /P_K1_val. qed.

lemma prime_P_K1 : prime P_K1.
proof. by rewrite P_K1_eq_val; exact prime_P_K1_val. qed.

lemma P_K1_mod4 : P_K1 %% 4 = 3.
proof. by rewrite P_K1_eq_val; exact P_K1_val_mod4. qed.

lemma pow2_128 : exp 2 128 = W2.
proof. by rewrite (_ : 128 = 64 * 2) // exprM pow2_64 expr2 /W2 /W. qed.

lemma pow2_256 : exp 2 256 = W4.
proof. by rewrite (_ : 256 = 128 * 2) // exprM pow2_128 expr2 /W4 /W3 /W2 /W. qed.

lemma P_K1_sqrt_exp : (P_K1 + 1) %/ 4 = exp 2 254 - exp 2 30 - 244.
proof.
  have h256 : W4 = 4 * exp 2 254 by rewrite -pow2_256 (_ : 256 = 2 + 254) // exprD_nneg // pow2_2.
  have h32  : 4294967296 = 4 * exp 2 30 by rewrite -pow2_32 (_ : 32 = 2 + 30) // exprD_nneg // pow2_2.
  have -> : P_K1 + 1 = 4 * (exp 2 254 - exp 2 30 - 244).
  - by rewrite /P_K1 h256 (_ : K1_P_C = 4294967296 + 977) 1:// h32; ring.
  by rewrite mulrC mulzK.
qed.

lemma array4_copy_eq (a b : W64.t Array4.t) :
  a.[0 <- b.[0]].[1 <- b.[1]].[2 <- b.[2]].[3 <- b.[3]] = b.
proof. by apply Array4.ext_eq => i hi; rewrite !Array4.get_setE //; smt(). qed.

lemma array4_eq4 (a b : W64.t Array4.t) :
  a.[0] = b.[0] => a.[1] = b.[1] => a.[2] = b.[2] => a.[3] = b.[3] => a = b.
proof.
  move=> e0 e1 e2 e3; apply Array4.ext_eq => i hi.
  case (i = 0) => [-> | ?]; first by exact e0.
  case (i = 1) => [-> | ?]; first by exact e1.
  case (i = 2) => [-> | ?]; first by exact e2.
  have -> : i = 3 by move: hi; clear e0 e1 e2 e3 a b; smt().
  exact e3.
qed.

lemma pow2_sub1_ge0 (k : int) :
  0 <= k => 0 <= exp 2 k - 1.
proof. by move=> hk; have := pow2_ge0 k hk; smt(). qed.

lemma exp_mod_ones (x a b m : int) :
  0 < m => 0 <= a => 0 <= b =>
  (exp x (exp 2 a - 1) %% m) ^ (exp 2 b) %% m * (exp x (exp 2 b - 1) %% m) %% m =
  exp x (exp 2 (a + b) - 1) %% m.
proof.
  move=> hm ha hb.
  rewrite (exp_mod_pow2 x (exp 2 a - 1) b m hm (pow2_sub1_ge0 a ha) hb).
  have hmul : 0 <= (exp 2 a - 1) * exp 2 b.
  - by have := pow2_sub1_ge0 a ha; have := pow2_ge0 b hb; smt().
  rewrite (exp_mod_mul x _ (exp 2 b - 1) m hm hmul (pow2_sub1_ge0 b hb)).
  by rewrite pow2_chain_ones.
qed.

op [opaque] p2 (k : int) : int = exp 2 k.

lemma p2_def (k : int) : p2 k = exp 2 k by rewrite /p2.

lemma p2_ge0 (k : int) : 0 <= k => 0 < p2 k by rewrite /p2; exact pow2_ge0.

lemma p2_sub1_ge0 (k : int) : 0 <= k => 0 <= p2 k - 1 by rewrite /p2; exact pow2_sub1_ge0.

lemma p2_mul (a b : int) : 0 <= a => 0 <= b => p2 (a + b) = p2 a * p2 b by move=> ha hb; rewrite /p2 exprD_nneg.

op [opaque] mp (x e p : int) : int = exp x e %% p.

lemma mp_def (x e p : int) : mp x e p = exp x e %% p by rewrite /mp.

lemma mp_sqr (x e p : int) :
  0 < p => 0 <= e =>
  (mp x e p * mp x e p) %% p = mp x (2 * e) p.
proof. by move=> hp he; rewrite /mp (exp_mod_sqr x e p hp he). qed.

lemma mp_mul (x e1 e2 p : int) :
  0 < p => 0 <= e1 => 0 <= e2 =>
  (mp x e1 p * mp x e2 p) %% p = mp x (e1 + e2) p.
proof. by move=> hp h1 h2; rewrite /mp (exp_mod_mul x e1 e2 p hp h1 h2). qed.

lemma mp_pow2 (x e k p : int) :
  0 < p => 0 <= e => 0 <= k =>
  mp (mp x e p) (p2 k) p = mp x (e * p2 k) p.
proof. by move=> hp he hk; rewrite /mp /p2 (exp_mod_pow2 x e k p hp he hk). qed.

lemma mp_ones (x a b p : int) :
  0 < p => 0 <= a => 0 <= b =>
  (mp (mp x (p2 a - 1) p) (p2 b) p * mp x (p2 b - 1) p) %% p =
  mp x (p2 (a + b) - 1) p.
proof. by move=> hp ha hb; rewrite /mp /p2 (exp_mod_ones x a b p hp ha hb). qed.

lemma sqrt_mod_3mod4_mp (p a : int) :
  prime p => p %% 4 = 3 =>
  (exists y, (y * y) %% p = a %% p) =>
  (mp a ((p + 1) %/ 4) p * mp a ((p + 1) %/ 4) p) %% p = a %% p.
proof.
  move=> hp hp4 hex.
  by have := sqrt_mod_3mod4_complete p a hp hp4 hex; rewrite /= -mp_def.
qed.

lemma fp_mul_stack_hoare (aa bb : W64.t Array4.t) :
  hoare [ Secp256k1_fp.M.fp_mul_stack :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% P_K1
  ].
proof.
  proc.
  seq 36 : (a1 = aa.[1] /\ a2 = aa.[2] /\ a3 = aa.[3] /\ b = bb /\
            val5 r.[0] r.[1] r.[2] r.[3] r.[4] = W64.to_uint aa.[0] * val4_arr bb).
  - inline M.mulx_u64; wp; skip => />.
    rewrite !set0_64E /=.
    have hm := row0_mul_eq aa.[0] bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[0] bb.[0]) => hi0 r0 /=;
    case (MULX_64 aa.[0] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 hi0 lo1 false) => cf1 r1 /=;
    case (MULX_64 aa.[0] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 r2 /=;
    case (MULX_64 aa.[0] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 r3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 r4 /= [_ heq].
    by rewrite /val4_arr heq.
  seq 38 : (a2 = aa.[2] /\ a3 = aa.[3] /\ b = bb /\
            W64.to_uint r.[0] + W * val5 r.[1] r.[2] r.[3] r.[4] r.[5] =
            (W64.to_uint aa.[0] + W * W64.to_uint aa.[1]) * val4_arr bb).
  - inline M.mulx_u64; wp; skip => /> &hr hrow0.
    rewrite !set0_64E /=.
    have hm := row_madd_eq r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] aa.[1]
                 bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[1] bb.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[1] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[2] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[1] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[3] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[1] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[4] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[1] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _8 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _9 s4 /= [_ [_ heq]].
    move: heq hrow0; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 38 : (a3 = aa.[3] /\ b = bb /\
            W64.to_uint r.[0] + W * W64.to_uint r.[1] + W2 * val5 r.[2] r.[3] r.[4] r.[5] r.[6] =
            (W64.to_uint aa.[0] + W * W64.to_uint aa.[1] + W2 * W64.to_uint aa.[2]) * val4_arr bb).
  - inline M.mulx_u64; wp; skip => /> &hr hrow1.
    rewrite !set0_64E /=.
    have hm := row_madd_eq r{hr}.[2] r{hr}.[3] r{hr}.[4] r{hr}.[5] aa.[2]
                 bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[2] bb.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[2] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[3] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[2] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[4] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[2] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[5] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[2] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _13 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _14 s4 /= [_ [_ heq]].
    move: heq hrow1; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  seq 38 : (val8_arr r = val4_arr aa * val4_arr bb).
  - inline M.mulx_u64; wp; skip => /> &hr hrow2.
    rewrite !set0_64E /= /val8_arr /val8 /val4 ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[3] r{hr}.[4] r{hr}.[5] r{hr}.[6] aa.[3]
                 bb.[0] bb.[1] bb.[2] bb.[3].
    move: hm;
    case (MULX_64 aa.[3] bb.[0]) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[3] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[4] hi0 false) => of0 t1 /=;
    case (MULX_64 aa.[3] bb.[1]) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[5] hi1 of0) => of1 t2 /=;
    case (MULX_64 aa.[3] bb.[2]) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[6] hi2 of1) => of2 t3 /=;
    case (MULX_64 aa.[3] bb.[3]) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _18 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _19 s4 /= [_ [_ heq]].
    move: heq hrow2; rewrite /val5 /val4 /val4_arr /W4 /W3 /W2 /W; smt().
  ecall (fp_reduce512_hoare r); skip => /> &hr hprod out _ _ ->.
  by rewrite hprod.
qed.

lemma fp_mul_stack_spec (aa bb : W64.t Array4.t) :
  phoare [ Secp256k1_fp.M.fp_mul_stack :
    a = aa /\ b = bb ==>
    0 <= val4_arr res < P_K1 /\
    val4_arr res = (val4_arr aa * val4_arr bb) %% P_K1
  ] = 1%r.
proof.
  conseq (: true ==> true) (fp_mul_stack_hoare aa bb) => //.
  by proc; inline *; islossless.
qed.

lemma fp_sqr_inner_ll : islossless Secp256k1_fp.M.fp_sqr_inner.
proof. by proc; inline *; islossless. qed.

lemma fp_mul_stack_ll : islossless Secp256k1_fp.M.fp_mul_stack.
proof. by proc; inline *; islossless. qed.

lemma fp_canon_ll : islossless Secp256k1_fp.M.fp_canon.
proof. by proc; islossless. qed.

lemma fp_sqr_n_ll : islossless Secp256k1_fp.M.fp_sqr_n.
proof.
  proc; wp.
  while (n = s_n /\ cont = (W64.zero \ult n)) (W64.to_uint n).
  - move=> z; wp; call fp_sqr_inner_ll; wp; skip => /> &hr hc.
    rewrite !protect_64E; move: hc; rewrite W64.ultE W64.to_uint0 /= => hc.
    by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1; smt()].
  by wp; call fp_sqr_inner_ll; wp; skip => />; smt(W64.ultE W64.to_uint0 to_uint_bound).
qed.

lemma fp_sqr_n_hoare (a0 : W64.t Array4.t) (k : int) (msf0 : W64.t) :
  0 < k => k < W =>
  hoare [ Secp256k1_fp.M.fp_sqr_n :
    a = a0 /\ n = W64.of_int k /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < P_K1 /\
    val4_arr res.`1 = exp (val4_arr a0) (exp 2 k) %% P_K1
  ].
proof.
  move=> hk0 hkW; proc.
  seq 7 : (n = s_n /\ cont = (W64.zero \ult n) /\
           0 <= W64.to_uint n /\ W64.to_uint n <= k - 1 /\
           0 <= val4_arr a < P_K1 /\
           val4_arr a = exp (val4_arr a0) (exp 2 (k - W64.to_uint n)) %% P_K1).
  - wp; ecall (fp_sqr_inner_hoare a); wp; skip => /> a1 _ _ heq.
    have hk_eq : W64.to_uint (W64.of_int k) = k.
    + by rewrite W64.of_uintK modz_small; [smt(W64_mod) | done].
    have hsub : W64.to_uint (W64.of_int k - W64.one) = k - 1.
    + by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1 hk_eq; smt() | rewrite W64.to_uint1 hk_eq].
    rewrite !protect_64E hsub.
    have hpow : k - (k - 1) = 1 by ring.
    rewrite hpow expr1 expr2 heq //.
    smt().
  wp; while (n = s_n /\ cont = (W64.zero \ult n) /\
             0 <= W64.to_uint n /\ W64.to_uint n <= k - 1 /\
             0 <= val4_arr a < P_K1 /\
             val4_arr a = exp (val4_arr a0) (exp 2 (k - W64.to_uint n)) %% P_K1).
  - wp; ecall (fp_sqr_inner_hoare a); wp; skip => /> &hr h0 hhi ha0 ha1 haeq hc a1 hb0 hb1 heq.
    have hn_pos : 1 <= W64.to_uint s_n{hr} by move: hc; rewrite W64.ultE W64.to_uint0; smt().
    have hsub : W64.to_uint (s_n{hr} - W64.one) = W64.to_uint s_n{hr} - 1.
    + by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
    rewrite !protect_64E hsub.
    have hk_eq : k - (W64.to_uint s_n{hr} - 1) = (k - W64.to_uint s_n{hr}) + 1 by ring.
    have hexp_ge0 : 0 <= exp 2 (k - W64.to_uint s_n{hr}) by have := pow2_ge0 (k - W64.to_uint s_n{hr}) _; smt().
    have hsq : val4_arr a1 = exp (val4_arr a0) (exp 2 (k - (W64.to_uint s_n{hr} - 1))) %% P_K1.
    + rewrite heq haeq (exp_mod_sqr _ _ _ P_K1_pos hexp_ge0).
      by rewrite hk_eq exprS; [smt() | congr; ring].
    smt().
  skip => />.
  move=> &hr _ _ _ _ _ a1 cont0 s_n0 _ hc _ _ _ _ hval.
  have hsn0 : W64.to_uint s_n0 = 0 by move: hc; rewrite W64.ultE W64.to_uint0; smt(to_uint_bound).
  by rewrite hval hsn0.
qed.

lemma fp_sqr_n_spec (a0 : W64.t Array4.t) (k : int) (msf0 : W64.t) :
  0 < k => k < W =>
  phoare [ Secp256k1_fp.M.fp_sqr_n :
    a = a0 /\ n = W64.of_int k /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < P_K1 /\
    val4_arr res.`1 = exp (val4_arr a0) (exp 2 k) %% P_K1
  ] = 1%r.
proof.
  move=> hk0 hkW.
  conseq (: true ==> true) (fp_sqr_n_hoare a0 k msf0 hk0 hkW) => //.
  exact fp_sqr_n_ll.
qed.

lemma fp_sqr_n_hoare_pre (a0 : W64.t Array4.t) (k : int) (msf0 : W64.t) :
  hoare [ Secp256k1_fp.M.fp_sqr_n :
    0 < k /\ k < 1000 /\ a = a0 /\ n = W64.of_int k /\ msf = msf0 ==>
    0 <= val4_arr res.`1 < P_K1 /\
    val4_arr res.`1 = mp (val4_arr a0) (p2 k) P_K1
  ].
proof.
  case (0 < k /\ k < 1000) => [[hk0 hk1000] | hbad].
  - have hkW : k < W by rewrite /W; smt().
    by conseq (fp_sqr_n_hoare a0 k msf0 hk0 hkW) => />; rewrite /mp /p2.
  - by bypr => &m [#]; smt().
qed.

lemma sfj_k1_fp_sqrt_pub_ll : islossless Secp256k1_fp.M.sfj_k1_fp_sqrt_pub.
proof.
  proc.
  while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_sqr_inner_ll.
  while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  do 2! (wp; call fp_sqr_inner_ll).
  do 5! (wp; call fp_mul_stack_ll; wp; call fp_sqr_n_ll).
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_stack_ll; wp; call fp_sqr_n_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_stack_ll; wp; call fp_sqr_n_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_stack_ll; wp; call fp_sqr_n_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  do 3! (wp; call fp_mul_stack_ll; wp; call fp_sqr_n_ll).
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_stack_ll; wp; call fp_sqr_inner_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  wp; call fp_mul_stack_ll; wp; call fp_sqr_inner_ll.
  wp; while true (4 - j); 1: by move=> z; wp; skip => /> &hr *; smt().
  by wp; call fp_canon_ll; wp; skip => />; smt().
qed.

lemma nz_bit_shr63 (w : W64.t) :
  (((-w) `|` w) `>>` W8.of_int 63) =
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

lemma sfj_k1_fp_sqrt_pub_hoare (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  hoare [ Secp256k1_fp.M.sfj_k1_fp_sqrt_pub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    (res = W64.one \/ res = W64.zero) /\
    (res = W64.one <=> exists y, (y * y) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
    (res = W64.one => (load4_val Glob.mem rp0 * load4_val Glob.mem rp0) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
    (res = W64.zero => load4_val Glob.mem rp0 = 0) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hrp hap; proc.
  pose x := load4_val m0 ap0.
  have hx0 : 0 <= x by smt(load4_val_bounds).
  (* 1..11: load, fp_canon, s_a := x mod p *)
  seq 19 : (Glob.mem = m0 /\ s_rp = rp0 /\
            0 <= val4_arr s_a < P_K1 /\
            val4_arr s_a = x %% P_K1 /\
            t = s_a).
  - seq 18 : (Glob.mem = m0 /\ s_rp = rp0 /\ j = 0 /\
              0 <= val4_arr t < P_K1 /\ val4_arr t = x %% P_K1).
    + wp; ecall (fp_canon_hoare t); wp; skip => /> out ho1 ho2 ->.
      by rewrite !protect_64E !ptr_add_small //= /x /val4_arr /load4_val /load4 //=.
    rcondt 1; [by auto |]; rcondt 3; [by wp; skip => /> |]; rcondt 5; [by wp; skip => /> |]; rcondt 7; [by wp; skip => /> |]; rcondf 9; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 12..15: s_x2 = x^3 *)
  seq 4 : (Glob.mem = m0 /\ s_rp = rp0 /\
           0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
           val4_arr s_x2 = mp x 3 P_K1 /\ t = s_x2).
  - seq 2 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr t = mp x 3 P_K1).
    + ecall (fp_mul_stack_hoare t s_a); ecall (fp_sqr_inner_hoare t); skip => /> &hr _ _ -> t1 _ _ heq1 t2 _ _ heq2.
      have h1e : x %% P_K1 = mp x 1 P_K1 by rewrite /mp expr1.
      by rewrite heq2 heq1 h1e (mp_sqr x 1 P_K1 P_K1_pos _) 1:// (mp_mul x (2 * 1) 1 P_K1 P_K1_pos _ _) 1,2://.
    rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |]; rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |]; rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 16..19: s_x3 = x^7 *)
  seq 4 : (Glob.mem = m0 /\ s_rp = rp0 /\
           0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
           val4_arr s_x2 = mp x 3 P_K1 /\
           val4_arr s_x3 = mp x 7 P_K1 /\ t = s_x3).
  - seq 2 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\
             val4_arr t = mp x 7 P_K1).
    + ecall (fp_mul_stack_hoare t s_a); ecall (fp_sqr_inner_hoare t); skip => /> &hr _ _ hsa h3 t1 _ _ heq1 t2 _ _ heq2.
      have h1e : val4_arr s_a{hr} = mp x 1 P_K1 by rewrite hsa /mp expr1.
      by rewrite heq2 heq1 h3 h1e (mp_sqr x 3 P_K1 P_K1_pos _) 1:// (mp_mul x (2 * 3) 1 P_K1 P_K1_pos _ _) 1,2://.
    rcondt 2; [by wp; skip => /> |]; rcondt 4; [by wp; skip => /> |]; rcondt 6; [by wp; skip => /> |]; rcondt 8; [by wp; skip => /> |]; rcondf 10; [by wp; skip => /> |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 20..30: x6, x9, s_tmp = x^(2^11 - 1) *)
  seq 11 : (Glob.mem = m0 /\ s_rp = rp0 /\
            0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
            val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
            val4_arr s_tmp = mp x (p2 11 - 1) P_K1 /\ t = s_tmp).
  - seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr t = mp x (p2 6 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x3); wp; ecall (fp_sqr_n_hoare_pre t 3 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 ->]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | ]]]]]].
      have h7e : 7 = p2 3 - 1 by rewrite /p2 (_ : 3 = 1 + 2) // exprS // pow2_2.
      by rewrite heq2 heq1 h7 h7e (mp_ones x 3 3 P_K1 P_K1_pos _ _) 1,2://.
    seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr t = mp x (p2 9 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x3); wp; ecall (fp_sqr_n_hoare_pre t 3 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 h6]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | ]]]]]].
      have h7e : 7 = p2 3 - 1 by rewrite /p2 (_ : 3 = 1 + 2) // exprS // pow2_2.
      by rewrite heq2 heq1 h6 h7 h7e (mp_ones x 6 3 P_K1 P_K1_pos _ _) 1,2://.
    seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr t = mp x (p2 11 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x2); wp; ecall (fp_sqr_n_hoare_pre t 2 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 h9]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | ]]]]]].
      have h3e : 3 = p2 2 - 1 by rewrite /p2 pow2_2.
      by rewrite heq2 heq1 h9 h3 h3e (mp_ones x 9 2 P_K1 P_K1_pos _ _) 1,2://.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 31..35: s_x22 = x^(2^22 - 1) *)
  seq 5 : (Glob.mem = m0 /\ s_rp = rp0 /\
           0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
           val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
           val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\ t = s_x22).
  - seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr t = mp x (p2 22 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_tmp); wp; ecall (fp_sqr_n_hoare_pre t 11 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 [h11 ->]]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | ]]]]]].
      by rewrite heq2 heq1 h11 (mp_ones x 11 11 P_K1 P_K1_pos _ _) 1,2://.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 36..40: s_x44 = x^(2^44 - 1) *)
  seq 5 : (Glob.mem = m0 /\ s_rp = rp0 /\
           0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
           val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
           val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
           val4_arr s_x44 = mp x (p2 44 - 1) P_K1 /\ t = s_x44).
  - seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
             val4_arr t = mp x (p2 44 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x22); wp; ecall (fp_sqr_n_hoare_pre t 22 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 [h22 ->]]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | split; [exact h22 | ]]]]]]].
      by rewrite heq2 heq1 h22 (mp_ones x 22 22 P_K1 P_K1_pos _ _) 1,2://.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 41..45: s_tmp = x^(2^88 - 1) *)
  seq 5 : (Glob.mem = m0 /\ s_rp = rp0 /\
           0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
           val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
           val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
           val4_arr s_x44 = mp x (p2 44 - 1) P_K1 /\
           val4_arr s_tmp = mp x (p2 88 - 1) P_K1 /\ t = s_tmp).
  - seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
             val4_arr s_x44 = mp x (p2 44 - 1) P_K1 /\
             val4_arr t = mp x (p2 88 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x44); wp; ecall (fp_sqr_n_hoare_pre t 44 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 [h22 [h44 ->]]]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | split; [exact h22 | split; [exact h44 | ]]]]]]]].
      by rewrite heq2 heq1 h44 (mp_ones x 44 44 P_K1 P_K1_pos _ _) 1,2://.
    rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |].
    by wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 54..72: final sqrt exponent -> s_tmp = x^((P_K1+1)/4) *)
  seq 19 : (Glob.mem = m0 /\ s_rp = rp0 /\
            0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
            0 <= val4_arr s_tmp < P_K1 /\
            val4_arr s_tmp = mp x ((P_K1 + 1) %/ 4) P_K1 /\ t = s_tmp).
  - seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
             val4_arr s_x44 = mp x (p2 44 - 1) P_K1 /\
             val4_arr t = mp x (p2 176 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_tmp); wp; ecall (fp_sqr_n_hoare_pre t 88 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 [h22 [h44 [h88 ->]]]]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | split; [exact h22 | split; [exact h44 | ]]]]]]]].
      by rewrite heq2 heq1 h88 (mp_ones x 88 88 P_K1 P_K1_pos _ _) 1,2://.
    seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\ val4_arr s_x3 = mp x 7 P_K1 /\
             val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
             val4_arr t = mp x (p2 220 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x44); wp; ecall (fp_sqr_n_hoare_pre t 44 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 [h22 [h44 h176]]]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h7 | split; [exact h22 | ]]]]]]].
      by rewrite heq2 heq1 h176 h44 (mp_ones x 176 44 P_K1 P_K1_pos _ _) 1,2://.
    seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\
             val4_arr s_x22 = mp x (p2 22 - 1) P_K1 /\
             val4_arr t = mp x (p2 223 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x3); wp; ecall (fp_sqr_n_hoare_pre t 3 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h7 [h22 h220]]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | split; [exact h22 | ]]]]]].
      have h7e : 7 = p2 3 - 1 by rewrite /p2 (_ : 3 = 1 + 2) // exprS // pow2_2.
      by rewrite heq2 heq1 h220 h7 h7e (mp_ones x 220 3 P_K1 P_K1_pos _ _) 1,2://.
    seq 3 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             val4_arr s_x2 = mp x 3 P_K1 /\
             val4_arr t = mp x (p2 246 - p2 22 - 1) P_K1).
    + ecall (fp_mul_stack_hoare t s_x22); wp; ecall (fp_sqr_n_hoare_pre t 23 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 [h22 h223]]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact h3 | ]]]]].
      rewrite heq2 heq1 h223 h22 (mp_pow2 x (p2 223 - 1) 23 P_K1 P_K1_pos (p2_sub1_ge0 223 _) _) 1,2://.
      have hm1 : 0 <= (p2 223 - 1) * p2 23 by have := p2_sub1_ge0 223 _; have := p2_ge0 23 _; smt().
      rewrite (mp_mul x _ (p2 22 - 1) P_K1 P_K1_pos hm1 (p2_sub1_ge0 22 _)) 1://.
      congr.
      have h246 : p2 223 * p2 23 = p2 246 by rewrite -(p2_mul 223 23).
      have h23m : p2 23 = 2 * p2 22 by rewrite (_ : 23 = 1 + 22) // p2_mul // (_ : p2 1 = 2) // /p2 expr1.
      by smt().
    seq 5 : (Glob.mem = m0 /\ s_rp = rp0 /\
             0 <= val4_arr s_a < P_K1 /\ val4_arr s_a = x %% P_K1 /\
             0 <= val4_arr t < P_K1 /\
             val4_arr t = mp x ((P_K1 + 1) %/ 4) P_K1).
    + ecall (fp_sqr_inner_hoare t); ecall (fp_sqr_inner_hoare t); ecall (fp_mul_stack_hoare t s_x2); wp; ecall (fp_sqr_n_hoare_pre t 6 msf); wp; skip.
      move=> &hr [hm [hsrp [hsab [hsa [h3 h246]]]]] /= [t1 msf_t] [hb1 heq1] /= t2 [hb2 heq2] /= t3 [hb3 heq3] /= t4 [hb4 heq4].
      split; [exact hm | split; [exact hsrp | split; [exact hsab | split; [exact hsa | split; [exact hb4 | ]]]]].
      have hk246 : 0 <= p2 246 - p2 22 - 1.
      * have -> : p2 246 = p2 224 * p2 22 by rewrite -(p2_mul 224 22).
        have h224 : 2 <= p2 224.
        + have -> : p2 224 = p2 1 * p2 223 by rewrite -(p2_mul 1 223).
          have -> : p2 1 = 2 by rewrite /p2 expr1.
          have := p2_ge0 223 _; smt().
        have := p2_ge0 22 _; smt().
      have he5 : mp x (p2 252 - p2 28 - 61) P_K1 = val4_arr t2.
      * rewrite heq2 heq1 h246 h3.
        have hm1 : 0 <= (p2 246 - p2 22 - 1) * p2 6 by have := p2_ge0 6 _; smt().
        rewrite (mp_pow2 x (p2 246 - p2 22 - 1) 6 P_K1 P_K1_pos hk246 _) 1:// (mp_mul x _ 3 P_K1 P_K1_pos hm1 _) 1://.
        congr.
        have h252 : p2 246 * p2 6 = p2 252 by rewrite -(p2_mul 246 6).
        have h28 : p2 22 * p2 6 = p2 28 by rewrite -(p2_mul 22 6).
        have h2_6 : p2 6 = 64 by rewrite /p2 (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
        by smt().
      have hk252 : 0 <= p2 252 - p2 28 - 61.
      * have h252 : p2 252 = p2 224 * p2 28 by rewrite -(p2_mul 224 28).
        have h224 : 2 <= p2 224.
        + have -> : p2 224 = p2 1 * p2 223 by rewrite -(p2_mul 1 223).
          have -> : p2 1 = 2 by rewrite /p2 expr1.
          have := p2_ge0 223 _; smt().
        have h28 : 64 <= p2 28.
        + have -> : p2 28 = p2 6 * p2 22 by rewrite -(p2_mul 6 22).
          have -> : p2 6 = 64 by rewrite /p2 (_ : 6 = 4 + 2) // exprD_nneg // pow2_4 pow2_2.
          have := p2_ge0 22 _; smt().
        smt().
      have hk253 : 0 <= 2 * (p2 252 - p2 28 - 61) by smt().
      rewrite heq4 heq3 -he5 (mp_sqr x _ P_K1 P_K1_pos hk252) (mp_sqr x _ P_K1 P_K1_pos hk253).
      have hsqrt : (P_K1 + 1) %/ 4 = p2 254 - p2 30 - 244 by rewrite P_K1_sqrt_exp -!p2_def.
      rewrite hsqrt.
      have h254 : p2 254 = 4 * p2 252 by rewrite (_ : 254 = 2 + 252) // p2_mul // (_ : p2 2 = 4) // /p2 pow2_2.
      have h30  : p2 30  = 4 * p2 28  by rewrite (_ : 30  = 2 + 28)  // p2_mul // (_ : p2 2 = 4) // /p2 pow2_2.
      by congr; rewrite h254 h30; ring.
    by rcondt 2; [by wp; skip |]; rcondt 4; [by wp; skip |]; rcondt 6; [by wp; skip |]; rcondt 8; [by wp; skip |]; rcondf 10; [by wp; skip |]; wp; skip => /> &hr *; rewrite array4_copy_eq.
  (* 65..84: chk = s_tmp^2, CT equality check, mask & store *)
  seq 19 : (Glob.mem = m0 /\ rp = rp0 /\ j = 0 /\
            0 <= val4_arr s_tmp < P_K1 /\
            val4_arr s_tmp = mp x ((P_K1 + 1) %/ 4) P_K1 /\
            (is_eq = W64.one \/ is_eq = W64.zero) /\
            (is_eq = W64.one <=> exists y, (y * y) %% P_K1 = x %% P_K1) /\
            (is_eq = W64.one => (val4_arr s_tmp * val4_arr s_tmp) %% P_K1 = x %% P_K1) /\
            (is_eq = W64.one => mask = W64.onew) /\
            (is_eq = W64.zero => mask = W64.zero)).
  - wp; ecall (fp_sqr_inner_hoare t); skip => &hr [-> [-> [h1 [h2 [h3 [h4 ->]]]]]] /= chk [hc1 hchk].
    rewrite !protect_64E.
    pose diff := (chk.[0] `^` s_a{hr}.[0]) `|` (chk.[1] `^` s_a{hr}.[1]) `|`
                 (chk.[2] `^` s_a{hr}.[2]) `|` (chk.[3] `^` s_a{hr}.[3]).
    have hnz : (diff `|` -diff) `>>` W8.of_int 63 = (if diff = W64.zero then W64.zero else W64.one).
    + by rewrite W64.orwC; exact (nz_bit_shr63 diff).
    have hxor : (chk.[0] `^` s_a{hr}.[0] = W64.zero /\
                 chk.[1] `^` s_a{hr}.[1] = W64.zero /\
                 chk.[2] `^` s_a{hr}.[2] = W64.zero /\
                 chk.[3] `^` s_a{hr}.[3] = W64.zero) <=> chk = s_a{hr}.
    + split => [[e0 [e1 [e2 e3]]]|->]; 2: by rewrite !W64.xorwK.
      have h0 : chk.[0] = s_a{hr}.[0] by rewrite -(W64.xorw0 chk.[0]) -e0 W64.xorwA W64.xorwK W64.xor0w.
      have h1' : chk.[1] = s_a{hr}.[1] by rewrite -(W64.xorw0 chk.[1]) -e1 W64.xorwA W64.xorwK W64.xor0w.
      have h2' : chk.[2] = s_a{hr}.[2] by rewrite -(W64.xorw0 chk.[2]) -e2 W64.xorwA W64.xorwK W64.xor0w.
      have h3' : chk.[3] = s_a{hr}.[3] by rewrite -(W64.xorw0 chk.[3]) -e3 W64.xorwA W64.xorwK W64.xor0w.
      by exact (array4_eq4 chk s_a{hr} h0 h1' h2' h3').
    have hval_eq : (chk = s_a{hr}) <=> ((val4_arr s_tmp{hr} * val4_arr s_tmp{hr}) %% P_K1 = x %% P_K1).
    + split => [heq | heq].
      * by rewrite -h2 -hchk heq.
      * have hveq : val4 chk.[0] chk.[1] chk.[2] chk.[3] = val4 s_a{hr}.[0] s_a{hr}.[1] s_a{hr}.[2] s_a{hr}.[3].
        - by rewrite -!/(val4_arr _) hchk h2 -heq.
        have [e0 [e1 [e2 e3]]] := val4_inj _ _ _ _ _ _ _ _ hveq.
        by exact (array4_eq4 chk s_a{hr} e0 e1 e2 e3).
    have hqr_equiv : ((val4_arr s_tmp{hr} * val4_arr s_tmp{hr}) %% P_K1 = x %% P_K1) <=> (exists y, (y * y) %% P_K1 = x %% P_K1).
    + split => [h|[y hy]].
      * by exists (val4_arr s_tmp{hr}).
      * have hex0 : exists y0, (y0 * y0) %% P_K1 = x %% P_K1 by exists y.
        by have := sqrt_mod_3mod4_mp P_K1 x prime_P_K1 P_K1_mod4 hex0; rewrite -h4.
    have hdiff_nz : ((diff `|` (-diff)) `>>` (W8.of_int 63)) = (if diff = W64.zero then W64.zero else W64.one) by exact hnz.
    move: hdiff_nz; rewrite /diff.
    have heq_d : ((chk.[0] `^` s_a{hr}.[0] `|` (chk.[1] `^` s_a{hr}.[1]) `|` (chk.[2] `^` s_a{hr}.[2]) `|` (chk.[3] `^` s_a{hr}.[3])) = W64.zero) <=> (exists y, (y * y) %% P_K1 = x %% P_K1).
    + by rewrite or4_zero hxor hval_eq hqr_equiv.
    case ((chk.[0] `^` s_a{hr}.[0] `|` (chk.[1] `^` s_a{hr}.[1]) `|` (chk.[2] `^` s_a{hr}.[2]) `|` (chk.[3] `^` s_a{hr}.[3])) = W64.zero) => hd -> /=.
    + have hex : exists y, (y * y) %% P_K1 = x %% P_K1 by rewrite -heq_d.
      have hm1 : -W64.one = W64.onew by have := neg_bit_mask W64.one _; [right; done | rewrite W64_one_neq_zero /=].
      split; [exact h3 | split; [exact h4 | split; [exact hex | split; [rewrite hqr_equiv; exact hex | split; [exact hm1 | by rewrite W64_one_neq_zero]]]]].
    + have hnex : !(exists y, (y * y) %% P_K1 = x %% P_K1) by rewrite -heq_d.
      have hm0 : -W64.zero = W64.zero by have := neg_bit_mask W64.zero _; [left; done | done].
      split; [exact h3 | split; [exact h4 | split; [by rewrite W64_zero_neq_one /=; exact hnex | split; [by rewrite W64_zero_neq_one | split; [by rewrite W64_zero_neq_one | exact hm0]]]]].
  rcondt 1; [by auto |]; rcondt 5; [by wp; skip |]; rcondt 9; [by wp; skip |]; rcondt 13; [by wp; skip |]; rcondf 17; [by wp; skip |].
  wp; skip => /> &hr htmp_lo htmp_hi htmp_val hcases hiff hsq hmask1 hmask0.
  rewrite ?ptr_add_0 ?W64.addr0 !ptr_add_small //=.
  have hmem :
    storeW64
      (storeW64
        (storeW64
          (storeW64 m0 (W64.to_uint rp0) (s_tmp{hr}.[0] `&` mask{hr}))
          (W64.to_uint rp0 + 8) (s_tmp{hr}.[1] `&` mask{hr}))
        (W64.to_uint rp0 + 16) (s_tmp{hr}.[2] `&` mask{hr}))
      (W64.to_uint rp0 + 24) (s_tmp{hr}.[3] `&` mask{hr}) =
    store4 m0 rp0 (s_tmp{hr}.[0] `&` mask{hr}) (s_tmp{hr}.[1] `&` mask{hr})
                  (s_tmp{hr}.[2] `&` mask{hr}) (s_tmp{hr}.[3] `&` mask{hr})
    by rewrite /store4.
  rewrite hmem store4_val.
  case hcases => heq_res.
  - have hm1 : mask{hr} = W64.onew by apply hmask1.
    rewrite hm1 !andw_onew_r -/(val4_arr s_tmp{hr}).
    split; first by split; [exact htmp_lo | move=> _; exact htmp_hi].
    split; first by move=> y _; exact heq_res.
    split; first by exact hsq.
    split; first by move=> hc; move: hc; rewrite heq_res W64_one_neq_zero.
    move=> jj hjj; exact (store4_frame m0 rp0 s_tmp{hr}.[0] s_tmp{hr}.[1] s_tmp{hr}.[2] s_tmp{hr}.[3] jj hjj).
  - have hm0 : mask{hr} = W64.zero by apply hmask0.
    rewrite hm0 !andw_zero_r /val4 !W64.to_uint0 /=.
    split; first by exact P_K1_pos.
    split; first by move=> y hy; rewrite hiff; exists y.
    split; first by move=> hc; move: hc; rewrite heq_res W64_zero_neq_one.
    move=> jj hjj; exact (store4_frame m0 rp0 W64.zero W64.zero W64.zero W64.zero jj hjj).
qed.

lemma sfj_k1_fp_sqrt_pub_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fp.M.sfj_k1_fp_sqrt_pub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    (res = W64.one \/ res = W64.zero) /\
    (res = W64.one <=> exists y, (y * y) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
    (res = W64.one => (load4_val Glob.mem rp0 * load4_val Glob.mem rp0) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
    (res = W64.zero => load4_val Glob.mem rp0 = 0) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap.
  conseq (: true ==> true) (sfj_k1_fp_sqrt_pub_hoare m0 rp0 ap0 hrp hap) => //.
  exact sfj_k1_fp_sqrt_pub_ll.
qed.

end section K1Sqrt.

