require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array8 Common Secp256k1_fn.

(* secp256k1 scalar field constants: n = 2^256 - C_N_K1 *)
abbrev K1_N_C0 : int = 4624529908474429119.
abbrev K1_N_C1 : int = 4994812053365940164.
op C_N_K1      : int = K1_N_C0 + W * K1_N_C1 + W2.
op N_K1        : int = W4 - C_N_K1.

lemma N_K1_pos : 0 < N_K1 by rewrite /N_K1 /C_N_K1 /W4 /W3 /W2 /W.

(* 1. mulx_u64 *)
lemma mulx_u64_spec (m0 x0 : W64.t) :
  phoare [ Secp256k1_fn.M.mulx_u64 :
    m_rdx = m0 /\ x = x0 ==>
    W64.to_uint res.`2 + W * W64.to_uint res.`1 = W64.to_uint m0 * W64.to_uint x0
  ] = 1%r.
proof.
  proc; wp; skip => />.
  exact mulx_eq.
qed.

(* 2. fn_canon *)
lemma fn_canon_spec (aa : W64.t Array4.t) :
  phoare [ Secp256k1_fn.M.fn_canon :
    a = aa ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = val4_arr aa %% N_K1
  ] = 1%r.
proof.
  proc; wp; skip => />.
  rewrite set0_64E /=.
  have hc := add4_chain aa.[0] aa.[1] aa.[2] aa.[3]
               (W64.of_int K1_N_C0) (W64.of_int K1_N_C1) W64.one W64.zero false.
  move: hc;
  case (ADCX_64 aa.[0] (W64.of_int K1_N_C0) false) => cf0 t0 /=;
  case (ADCX_64 aa.[1] (W64.of_int K1_N_C1) cf0) => cf1 t1 /=;
  case (ADCX_64 aa.[2] W64.one cf1) => cf2 t2 /=;
  case (ADCX_64 aa.[3] W64.zero cf2) => cf3 t3 /= heq.
  have hKc : val4 (W64.of_int K1_N_C0) (W64.of_int K1_N_C1) W64.one W64.zero = C_N_K1.
  - by rewrite /val4 ?W64.of_uintK ?W64.to_uint1 ?W64.to_uint0 /C_N_K1 W64_mod /W.
  have ha_bnd := val4_arr_bounds aa.
  have ht_bnd := val4_bounds t0 t1 t2 t3.
  have heq' : val4 t0 t1 t2 t3 + W4 * b2i cf3 = val4_arr aa + C_N_K1.
  - by move: heq; rewrite hKc b2i0 /= /val4_arr.
  case cf3 => hcf /=.
  - have -> : val4_arr aa.[0 <- t0].[1 <- t1].[2 <- t2].[3 <- t3] = val4 t0 t1 t2 t3.
    + by rewrite /val4_arr !Array4.get_setE //=.
    have hval : val4 t0 t1 t2 t3 = val4_arr aa - N_K1.
    + by move: heq'; rewrite hcf b2i1 /N_K1 /=; smt().
    split; first by move: hval ha_bnd ht_bnd; rewrite /N_K1 /C_N_K1 /W4 /W3 /W2 /W; smt().
    apply (mod_cong_shift (val4 t0 t1 t2 t3) (val4_arr aa) (-1) N_K1).
    + by move: hval ha_bnd ht_bnd; rewrite /N_K1 /C_N_K1 /W4 /W3 /W2 /W; smt().
    + by smt().
  - have -> : val4_arr aa.[0 <- aa.[0]].[1 <- aa.[1]].[2 <- aa.[2]].[3 <- aa.[3]] = val4_arr aa.
    + by rewrite /val4_arr !Array4.get_setE //=.
    have hlt : val4_arr aa < N_K1.
    + by move: heq' ht_bnd; rewrite hcf b2i0 /= /N_K1; smt().
    split; first by smt().
    by rewrite modz_small; smt().
qed.

lemma fn_canon_hoare (aa : W64.t Array4.t) :
  hoare [ Secp256k1_fn.M.fn_canon :
    a = aa ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = val4_arr aa %% N_K1
  ].
proof.
  by conseq (fn_canon_spec aa).
qed.

(* 3. fn_reduce512 (total correctness for ALL 512-bit r_in in [0, 2^512)) *)
lemma fn_reduce512_hoare (r_in : W64.t Array8.t) :
  hoare [ Secp256k1_fn.M.fn_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = val8_arr r_in %% N_K1
  ].
proof.
  proc.
  (* Fold 1a: t[0..4] = r[0..3] + K1_N_C0 * r[4..7] *)
  seq 30 : (s_hi.[0] = r_in.[4] /\ s_hi.[1] = r_in.[5] /\ s_hi.[2] = r_in.[6] /\ s_hi.[3] = r_in.[7] /\
            val5 t0 t1 t2 t3 t4 =
            val4 r_in.[0] r_in.[1] r_in.[2] r_in.[3] + K1_N_C0 * val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7]).
  - inline M.mulx_u64; wp; skip => />.
    rewrite !set0_64E /= ?Array4.get_setE //=.
    have hc : W64.to_uint (W64.of_int K1_N_C0) = K1_N_C0 by rewrite W64.of_uintK W64_mod /W.
    have hm := row_madd_eq r_in.[0] r_in.[1] r_in.[2] r_in.[3]
                           (W64.of_int K1_N_C0) r_in.[4] r_in.[5] r_in.[6] r_in.[7].
    move: hm;
    case (MULX_64 (W64.of_int K1_N_C0) r_in.[4]) => hi0 lo0 /=;
    case (ADCX_64 r_in.[0] lo0 false) => cf0 u0 /=;
    case (ADOX_64 r_in.[1] hi0 false) => of0 z1 /=;
    case (MULX_64 (W64.of_int K1_N_C0) r_in.[5]) => hi1 lo1 /=;
    case (ADCX_64 z1 lo1 cf0) => cf1 u1 /=;
    case (ADOX_64 r_in.[2] hi1 of0) => of1 z2 /=;
    case (MULX_64 (W64.of_int K1_N_C0) r_in.[6]) => hi2 lo2 /=;
    case (ADCX_64 z2 lo2 cf1) => cf2 u2 /=;
    case (ADOX_64 r_in.[3] hi2 of1) => of2 z3 /=;
    case (MULX_64 (W64.of_int K1_N_C0) r_in.[7]) => hi3 lo3 /=;
    case (ADCX_64 z3 lo3 cf2) => cf3 u3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _3 z4 /=;
    case (ADCX_64 z4 W64.zero cf3) => _4 u4 /= [_ [_ heq]].
    by exact heq.
  (* Fold 1b: add W * K1_N_C1 * r[4..7] at limbs 1..5 *)
  seq 20 : (s_hi.[0] = r_in.[4] /\ s_hi.[1] = r_in.[5] /\ s_hi.[2] = r_in.[6] /\ s_hi.[3] = r_in.[7] /\
            W64.to_uint t0 + W * val5 t1 t2 t3 t4 t5 =
            val4 r_in.[0] r_in.[1] r_in.[2] r_in.[3] +
            (K1_N_C0 + W * K1_N_C1) * val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7]).
  - inline M.mulx_u64; wp; skip => /> &hr -> -> -> -> h1a.
    rewrite !set0_64E /=.
    have hc : W64.to_uint (W64.of_int K1_N_C1) = K1_N_C1 by rewrite W64.of_uintK W64_mod /W.
    have hm := row_madd_eq t1{hr} t2{hr} t3{hr} t4{hr}
                           (W64.of_int K1_N_C1) r_in.[4] r_in.[5] r_in.[6] r_in.[7].
    move: hm;
    case (MULX_64 (W64.of_int K1_N_C1) r_in.[4]) => hi0 lo0 /=;
    case (ADCX_64 t1{hr} lo0 false) => cf0 u1 /=;
    case (ADOX_64 t2{hr} hi0 false) => of0 z2 /=;
    case (MULX_64 (W64.of_int K1_N_C1) r_in.[5]) => hi1 lo1 /=;
    case (ADCX_64 z2 lo1 cf0) => cf1 u2 /=;
    case (ADOX_64 t3{hr} hi1 of0) => of1 z3 /=;
    case (MULX_64 (W64.of_int K1_N_C1) r_in.[6]) => hi2 lo2 /=;
    case (ADCX_64 z3 lo2 cf1) => cf2 u3 /=;
    case (ADOX_64 t4{hr} hi2 of1) => of2 z4 /=;
    case (MULX_64 (W64.of_int K1_N_C1) r_in.[7]) => hi3 lo3 /=;
    case (ADCX_64 z4 lo3 cf2) => cf3 u4 /=;
    case (ADOX_64 W64.zero hi3 of2) => _8 z5 /=;
    case (ADCX_64 z5 W64.zero cf3) => _9 u5 /= [_ [_ heq]].
    move: heq h1a; rewrite ?hc /val5 /val4 /W4 /W3 /W2 /W; smt().
  (* Fold 1c: add W2 * r[4..7] at limbs 2..6 -> (t0..t3, h0, h1, h2) *)
  seq 14 : (val4 t0 t1 t2 t3 + W4 * (W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2) =
            val4 r_in.[0] r_in.[1] r_in.[2] r_in.[3] +
            C_N_K1 * val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] /\
            (h2 = W64.zero \/ h2 = W64.one) /\
            W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2 <= C_N_K1).
  - wp; skip => /> &hr -> -> -> -> h1b.
    rewrite !set0_64E /=.
    have had4 := add4_chain t2{hr} t3{hr} t4{hr} t5{hr} r_in.[4] r_in.[5] r_in.[6] r_in.[7] false.
    move: had4;
    case (ADCX_64 t2{hr} r_in.[4] false) => cf0 u2 /=;
    case (ADCX_64 t3{hr} r_in.[5] cf0) => cf1 u3 /=;
    case (ADCX_64 t4{hr} r_in.[6] cf1) => cf2 h0 /=;
    case (ADCX_64 t5{hr} r_in.[7] cf2) => cf3 h1 /= heq4.
    rewrite /ADCX_64 /W64.ALU.ADCX_64 /=.
    have had5 := addc_eq W64.zero W64.zero cf3; move: had5.
    case (W64.addc W64.zero W64.zero cf3) => cf4 h2 /= heq5.
    have hh2_eq : W64.to_uint h2 = b2i cf3.
    + have ? := to_uint_bound h2; move: heq5; rewrite /W /b2i; smt().
    have hsum :
      val4 t0{hr} t1{hr} u2 u3 + W4 * (W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2) =
      val4 r_in.[0] r_in.[1] r_in.[2] r_in.[3] + C_N_K1 * val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7].
    + move: heq4 hh2_eq h1b.
      rewrite ?b2i0 /C_N_K1 /val5 /val4 /W4 /W3 /W2 /W; smt().
    have hhi_bnd :
      W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2 <= C_N_K1.
    + have ? := val4_bounds t0{hr} t1{hr} u2 u3.
      have ? := val4_bounds r_in.[0] r_in.[1] r_in.[2] r_in.[3].
      have ? := val4_bounds r_in.[4] r_in.[5] r_in.[6] r_in.[7].
      move: hsum; rewrite /C_N_K1 /W4 /W3 /W2 /W; smt().
    split; first by exact hsum.
    split; last by exact hhi_bnd.
    by case cf3 => hc3; [right; rewrite W64.to_uint_eq W64.to_uint1 hh2_eq hc3 b2i1 | left; rewrite W64.to_uint_eq W64.to_uint0 hh2_eq hc3 b2i0].
  (* Fold 2a: u4 <- 0; multiply (h0, h1) by K1_N_C0 and W * K1_N_C1 *)
  seq 25 : ((h2 = W64.zero \/ h2 = W64.one) /\
            W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2 <= C_N_K1 /\
            W64.to_uint u4 <= 1 /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint u4 + W2 * (W64.to_uint h0 + W * W64.to_uint h1) + W2 * W64.to_uint h2 * C_N_K1 < 3 * W4 /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint u4 + W2 * (W64.to_uint h0 + W * W64.to_uint h1) + W2 * W64.to_uint h2 * C_N_K1 =
            val8_arr r_in - (val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] + W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2) * N_K1).
  - inline M.mulx_u64; wp; skip => /> &hr hfold1 hh2 hH_bnd.
    rewrite !set0_64E /= /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
    have hc0 : W64.to_uint (W64.of_int K1_N_C0) = K1_N_C0 by rewrite W64.of_uintK W64_mod /W.
    have hc1 : W64.to_uint (W64.of_int K1_N_C1) = K1_N_C1 by rewrite W64.of_uintK W64_mod /W.
    have hm1 := mulx_eq (W64.of_int K1_N_C0) h0{hr}; have hm2 := mulx_eq (W64.of_int K1_N_C0) h1{hr}.
    have hm3 := mulx_eq (W64.of_int K1_N_C1) h0{hr}; have hm4 := mulx_eq (W64.of_int K1_N_C1) h1{hr}.
    move: hm1 hm2 hm3 hm4.
    case (MULX_64 (W64.of_int K1_N_C0) h0{hr}) => hi00 lo00 /= em00.
    case (MULX_64 (W64.of_int K1_N_C0) h1{hr}) => hi01 lo01 /= em01.
    case (MULX_64 (W64.of_int K1_N_C1) h0{hr}) => hi10 lo10 /= em10.
    case (MULX_64 (W64.of_int K1_N_C1) h1{hr}) => hi11 lo11 /= em11.
    have ha1 := addc_eq t0{hr} lo00 false; move: ha1; case (W64.addc t0{hr} lo00 false) => ca1 s0 /= ac1.
    have ho1 := addc_eq t1{hr} hi00 false; move: ho1; case (W64.addc t1{hr} hi00 false) => oa1 z1 /= ao1.
    have ha2 := addc_eq z1 lo01 ca1; move: ha2; case (W64.addc z1 lo01 ca1) => ca2 y1 /= ac2.
    have ho2 := addc_eq t2{hr} hi01 oa1; move: ho2; case (W64.addc t2{hr} hi01 oa1) => oa2 z2 /= ao2.
    have ha3 := addc_eq z2 W64.zero ca2; move: ha3; case (W64.addc z2 W64.zero ca2) => ca3 y2 /= ac3.
    have ho3 := addc_eq t3{hr} W64.zero oa2; move: ho3; case (W64.addc t3{hr} W64.zero oa2) => oa3 z3 /= ao3.
    have ha4 := addc_eq z3 W64.zero ca3; move: ha4; case (W64.addc z3 W64.zero ca3) => ca4 y3 /= ac4.
    have ho4 := addc_eq W64.zero W64.zero oa3; move: ho4; case (W64.addc W64.zero W64.zero oa3) => oa4 z4 /= ao4.
    have ha5 := addc_eq z4 W64.zero ca4; move: ha5; case (W64.addc z4 W64.zero ca4) => ca5 u4_1 /= ac5.
    have hb1 := addc_eq y1 lo10 false; move: hb1; case (W64.addc y1 lo10 false) => cb1 s1 /= bc1.
    have hp1 := addc_eq y2 hi10 false; move: hp1; case (W64.addc y2 hi10 false) => ob1 w2 /= bo1.
    have hb2 := addc_eq w2 lo11 cb1; move: hb2; case (W64.addc w2 lo11 cb1) => cb2 s2 /= bc2.
    have hp2 := addc_eq y3 hi11 ob1; move: hp2; case (W64.addc y3 hi11 ob1) => ob2 w3 /= bo2.
    have hb3 := addc_eq w3 W64.zero cb2; move: hb3; case (W64.addc w3 W64.zero cb2) => cb3 s3 /= bc3.
    have hp3 := addc_eq u4_1 W64.zero ob2; move: hp3; case (W64.addc u4_1 W64.zero ob2) => ob3 w4 /= bo3.
    have hb4 := addc_eq w4 W64.zero cb3; move: hb4; case (W64.addc w4 W64.zero cb3) => cb4 u4_2 /= bc4.
    have ? := to_uint_bound h0{hr}; have ? := to_uint_bound h1{hr}; have ? := to_uint_bound h2{hr}.
    have ? := val4_bounds t0{hr} t1{hr} t2{hr} t3{hr}.
    have ? := val4_bounds s0 s1 s2 s3.
    have ? := to_uint_bound u4_2; have ? := to_uint_bound u4_1; have ? := to_uint_bound z4; have ? := to_uint_bound w4.
    have hbig :
      val4 s0 s1 s2 s3 + W4 * (W64.to_uint u4_2 + W * (b2i oa4 + b2i ca5 + b2i ob3 + b2i cb4)) =
      val4 t0{hr} t1{hr} t2{hr} t3{hr} + (K1_N_C0 + W * K1_N_C1) * (W64.to_uint h0{hr} + W * W64.to_uint h1{hr}).
    + move: em00 em01 em10 em11 ac1 ao1 ac2 ao2 ac3 ao3 ac4 ao4 ac5 bc1 bo1 bc2 bo2 bc3 bo3 bc4.
      rewrite ?hc0 ?hc1 ?W64.to_uint0 ?b2i0 /val4 /W4 /W3 /W2 /W /b2i; smt().
    have hmax : val4 t0{hr} t1{hr} t2{hr} t3{hr} + (K1_N_C0 + W * K1_N_C1) * (W64.to_uint h0{hr} + W * W64.to_uint h1{hr}) < 2 * W4.
    + rewrite /W4 /W3 /W2 /W; smt().
    have [hu4 hcar] : W64.to_uint u4_2 <= 1 /\ (b2i oa4 + b2i ca5 + b2i ob3 + b2i cb4 = 0).
    + move: hbig hmax; rewrite /W4 /W3 /W2 /W /b2i; smt().
    have h2a_bnd :
      val4 s0 s1 s2 s3 + W4 * W64.to_uint u4_2 + W2 * (W64.to_uint h0{hr} + W * W64.to_uint h1{hr}) + W2 * W64.to_uint h2{hr} * C_N_K1 < 3 * W4.
    + have hH_nonneg : 0 <= W64.to_uint h0{hr} + W * W64.to_uint h1{hr} + W2 * W64.to_uint h2{hr}.
      * rewrite /W2 /W; smt().
      move: hbig hcar hH_bnd hH_nonneg.
      rewrite /C_N_K1 /W4 /W3 /W2 /W; smt().
    split; first by exact hu4.
    split; first by exact h2a_bnd.
    move: hbig hcar hfold1.
    rewrite /val8_arr /val8 /C_N_K1 /N_K1 /W4 /W3 /W2 /W; smt().
  (* Fold 2b: add W2 * (h0 + W * h1) and masked h2 * C_N_K1 -> u4 <= 2 *)
  seq 14 : (W64.to_uint u4 <= 2 /\
            val4 t0 t1 t2 t3 + W4 * W64.to_uint u4 =
            val8_arr r_in - (val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] +
                             W64.to_uint h0 + W * W64.to_uint h1 + W2 * W64.to_uint h2) * N_K1).
  - wp; skip => /> &hr hh2 hH_bnd hu4_bnd h2a_bnd h2a.
    rewrite !set0_64E /= neg_bit_mask //.
    have hmk_lo : (W64.of_int K1_N_C0 `&` (if h2{hr} = W64.zero then W64.zero else W64.onew)) =
                  (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C0).
    + by case hh2 => ->; smt(W64.andw0 W64.andw1 W64.to_uint_eq W64.to_uint0 W64.to_uint1).
    have hmk_hi : (W64.of_int K1_N_C1 `&` (if h2{hr} = W64.zero then W64.zero else W64.onew)) =
                  (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C1).
    + by case hh2 => ->; smt(W64.andw0 W64.andw1 W64.to_uint_eq W64.to_uint0 W64.to_uint1).
    rewrite hmk_lo hmk_hi /ADCX_64 /W64.ALU.ADCX_64 /=.
    have ha1 := addc_eq t2{hr} h0{hr} false; move: ha1; case (W64.addc t2{hr} h0{hr} false) => cf1 x2 /= e1.
    have ha2 := addc_eq t3{hr} h1{hr} cf1; move: ha2; case (W64.addc t3{hr} h1{hr} cf1) => cf2 x3 /= e2.
    have ha3 := addc_eq u4{hr} W64.zero cf2; move: ha3; case (W64.addc u4{hr} W64.zero cf2) => cf3 z4 /= e3.
    have hb1 := addc_eq x2 (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C0) false;
    move: hb1; case (W64.addc x2 (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C0) false) => d1 y2 /= f1.
    have hb2 := addc_eq x3 (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C1) d1;
    move: hb2; case (W64.addc x3 (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C1) d1) => d2 y3 /= f2.
    have hb3 := addc_eq z4 h2{hr} d2;
    move: hb3; case (W64.addc z4 h2{hr} d2) => d3 y4 /= f3.
    have hKc0 : W64.to_uint (W64.of_int K1_N_C0) = K1_N_C0 by rewrite W64.of_uintK W64_mod /W.
    have hKc1 : W64.to_uint (W64.of_int K1_N_C1) = K1_N_C1 by rewrite W64.of_uintK W64_mod /W.
    have hsum_h2 :
      W64.to_uint (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C0) +
      W * W64.to_uint (if h2{hr} = W64.zero then W64.zero else W64.of_int K1_N_C1) +
      W2 * W64.to_uint h2{hr} = W64.to_uint h2{hr} * C_N_K1.
    + by case hh2 => ->; rewrite ?W64.to_uint0 ?W64.to_uint1 ?hKc0 ?hKc1 /C_N_K1; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
    have ? := val4_bounds t0{hr} t1{hr} y2 y3; have ? := to_uint_bound y4; have ? := to_uint_bound z4.
    have ? := to_uint_bound x2; have ? := to_uint_bound x3.
    have hcomb :
      val4 t0{hr} t1{hr} y2 y3 + W4 * (W64.to_uint y4 + W * (b2i cf3 + b2i d3)) =
      val4 t0{hr} t1{hr} t2{hr} t3{hr} + W4 * W64.to_uint u4{hr} +
      W2 * (W64.to_uint h0{hr} + W * W64.to_uint h1{hr}) +
      W2 * W64.to_uint h2{hr} * C_N_K1.
    + move: hsum_h2 e1 e2 e3 f1 f2 f3.
      rewrite ?W64.to_uint0 ?b2i0 /val4 /W4 /W3 /W2 /W /b2i; smt().
    have [hy4 hnc] : W64.to_uint y4 <= 2 /\ b2i cf3 + b2i d3 = 0.
    + move: hcomb h2a_bnd; rewrite /W4 /W /b2i; smt().
    split; first by exact hy4.
    move: hcomb h2a hnc; rewrite /b2i /W4; smt().
  (* Fold 3: reduce u4 <= 2 * C_N_K1 and mask carry c3 <= 1 *)
  seq 26 : (exists k, val4 t0 t1 t2 t3 = val8_arr r_in + k * N_K1).
  - inline M.mulx_u64; wp; skip => /> &hr hu4_bnd h2_eq.
    rewrite !set0_64E /= /ADCX_64 /ADOX_64 /W64.ALU.ADCX_64 /W64.ALU.ADOX_64 /=.
    have hKc0 : W64.to_uint (W64.of_int K1_N_C0) = K1_N_C0 by rewrite W64.of_uintK W64_mod /W.
    have hKc1 : W64.to_uint (W64.of_int K1_N_C1) = K1_N_C1 by rewrite W64.of_uintK W64_mod /W.
    have hm1 := mulx_eq u4{hr} (W64.of_int K1_N_C0); have hm2 := mulx_eq u4{hr} (W64.of_int K1_N_C1).
    move: hm1 hm2.
    case (MULX_64 u4{hr} (W64.of_int K1_N_C0)) => hi0 lo0 /= em0.
    case (MULX_64 u4{hr} (W64.of_int K1_N_C1)) => hi1 lo1 /= em1.
    have ha1 := addc_eq t0{hr} lo0 false; move: ha1; case (W64.addc t0{hr} lo0 false) => ca1 s0 /= e1.
    have ho1 := addc_eq t1{hr} hi0 false; move: ho1; case (W64.addc t1{hr} hi0 false) => oa1 z1 /= o1.
    have ha2 := addc_eq z1 lo1 ca1; move: ha2; case (W64.addc z1 lo1 ca1) => ca2 s1 /= e2.
    have ho2 := addc_eq t2{hr} hi1 oa1; move: ho2; case (W64.addc t2{hr} hi1 oa1) => oa2 z2 /= o2.
    have ha3 := addc_eq z2 u4{hr} ca2; move: ha3; case (W64.addc z2 u4{hr} ca2) => ca3 s2 /= e3.
    have ho3 := addc_eq t3{hr} W64.zero oa2; move: ho3; case (W64.addc t3{hr} W64.zero oa2) => oa3 z3 /= o3.
    have ha4 := addc_eq z3 W64.zero ca3; move: ha4; case (W64.addc z3 W64.zero ca3) => ca4 s3 /= e4.
    have ho4 := addc_eq W64.zero W64.zero oa3; move: ho4; case (W64.addc W64.zero W64.zero oa3) => oa4 z4 /= o4.
    have ha5 := addc_eq z4 W64.zero ca4; move: ha5; case (W64.addc z4 W64.zero ca4) => ca5 c3 /= e5.
    have ? := val4_bounds t0{hr} t1{hr} t2{hr} t3{hr}.
    have ? := val4_bounds s0 s1 s2 s3; have ? := to_uint_bound c3; have ? := to_uint_bound z4.
    have hf3a :
      val4 s0 s1 s2 s3 + W4 * (W64.to_uint c3 + W * (b2i oa4 + b2i ca5)) =
      val4 t0{hr} t1{hr} t2{hr} t3{hr} + W64.to_uint u4{hr} * C_N_K1.
    + move: em0 em1 e1 o1 e2 o2 e3 o3 e4 o4 e5.
      rewrite ?hKc0 ?hKc1 ?W64.to_uint0 ?b2i0 /val4 /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
    have hc3_bnd : W64.to_uint c3 <= 1 /\ b2i oa4 + b2i ca5 = 0.
    + move: hf3a hu4_bnd; rewrite /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
    have hc3_bit : c3 = W64.zero \/ c3 = W64.one.
    + by case (W64.to_uint c3 = 0) => [h | h]; [left; rewrite W64.to_uint_eq W64.to_uint0 | right; rewrite W64.to_uint_eq W64.to_uint1; smt()].
    rewrite neg_bit_mask //.
    have hmk0 : (W64.of_int K1_N_C0 `&` (if c3 = W64.zero then W64.zero else W64.onew)) =
                (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C0).
    + by case hc3_bit => ->; smt(W64.andw0 W64.andw1 W64.to_uint_eq W64.to_uint0 W64.to_uint1).
    have hmk1 : (W64.of_int K1_N_C1 `&` (if c3 = W64.zero then W64.zero else W64.onew)) =
                (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C1).
    + by case hc3_bit => ->; smt(W64.andw0 W64.andw1 W64.to_uint_eq W64.to_uint0 W64.to_uint1).
    rewrite hmk0 hmk1.
    have hb1 := addc_eq s0 (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C0) false;
    move: hb1; case (W64.addc s0 (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C0) false) => db1 v0 /= f1.
    have hb2 := addc_eq s1 (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C1) db1;
    move: hb2; case (W64.addc s1 (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C1) db1) => db2 v1 /= f2.
    have hb3 := addc_eq s2 c3 db2; move: hb3; case (W64.addc s2 c3 db2) => db3 v2 /= f3.
    have hb4 := addc_eq s3 W64.zero db3; move: hb4; case (W64.addc s3 W64.zero db3) => db4 v3 /= f4.
    have hmk_sum :
      W64.to_uint (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C0) +
      W * W64.to_uint (if c3 = W64.zero then W64.zero else W64.of_int K1_N_C1) +
      W2 * W64.to_uint c3 = W64.to_uint c3 * C_N_K1.
    + by case hc3_bit => ->; rewrite ?W64.to_uint0 ?W64.to_uint1 ?hKc0 ?hKc1 /C_N_K1; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
    have ? := val4_bounds v0 v1 v2 v3.
    have hf3b : val4 v0 v1 v2 v3 + W4 * b2i db4 = val4 s0 s1 s2 s3 + W64.to_uint c3 * C_N_K1.
    + move: hmk_sum f1 f2 f3 f4.
      rewrite ?W64.to_uint0 ?b2i0 /val4 /W4 /W3 /W2 /W /b2i; smt().
    have hdb4 : !db4.
    + case (W64.to_uint c3 = 1) => [hc1 | hc0]; move: hf3b hf3a hc3_bnd hu4_bnd.
      * rewrite hc1 /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
      * have hc0' : W64.to_uint c3 = 0 by smt().
        rewrite hc0' /= /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
    exists (-(val4 r_in.[4] r_in.[5] r_in.[6] r_in.[7] +
              W64.to_uint h0{hr} + W * W64.to_uint h1{hr} + W2 * W64.to_uint h2{hr} +
              W64.to_uint u4{hr} + W64.to_uint c3)).
    move: hf3b hdb4 hf3a hc3_bnd h2_eq.
    rewrite /N_K1 /C_N_K1 /b2i /W4 /W3 /W2 /W; smt().
  ecall (fn_canon_hoare out); wp; skip => /> &hr k hk out1 hb_lo hb_hi hmod.
  have hval : val4_arr out{hr}.[0 <- t0{hr}].[1 <- t1{hr}].[2 <- t2{hr}].[3 <- t3{hr}] = val4 t0{hr} t1{hr} t2{hr} t3{hr}.
  - by rewrite /val4_arr !Array4.get_setE //=.
  by rewrite hmod hval hk modzMDr.
qed.

lemma fn_reduce512_spec (r_in : W64.t Array8.t) :
  phoare [ Secp256k1_fn.M.fn_reduce512 :
    r = r_in ==>
    0 <= val4_arr res < N_K1 /\
    val4_arr res = val8_arr r_in %% N_K1
  ] = 1%r.
proof.
  conseq (: true ==> true) (fn_reduce512_hoare r_in) => //.
  by proc; inline *; islossless.
qed.

(* 4. sfj_k1_fn_add *)
lemma sfj_k1_fn_add_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fn.M.sfj_k1_fn_add :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; proc.
  wp; ecall (fn_canon_spec a); wp; skip => />.
  rewrite !protect_64E !set0_64E !ptr_add_small //=.
  have ha :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint ap0)].[1 <- loadW64 m0 (W64.to_uint ap0 + 8)].[2 <- loadW64 m0 (W64.to_uint ap0 + 16)].[3 <- loadW64 m0 (W64.to_uint ap0 + 24)]) =
    load4_val m0 ap0 by rewrite /val4_arr /load4_val /load4 //=.
  have hb :
    val4_arr
      (witness<:W64.t Array4.t>.[0 <- loadW64 m0 (W64.to_uint bp0)].[1 <- loadW64 m0 (W64.to_uint bp0 + 8)].[2 <- loadW64 m0 (W64.to_uint bp0 + 16)].[3 <- loadW64 m0 (W64.to_uint bp0 + 24)]) =
    load4_val m0 bp0 by rewrite /val4_arr /load4_val /load4 //=.
  have hKc : val4 (W64.of_int K1_N_C0) (W64.of_int K1_N_C1) W64.one W64.zero = C_N_K1.
  - by rewrite /val4 ?W64.of_uintK ?W64.to_uint1 ?W64.to_uint0 /C_N_K1 W64_mod /W.
  have hc1 := add4_chain (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                         (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24))
                         (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                         (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) false.
  move: hc1;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0)) false) => a1 s0 /=;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 8)) a1) => a2 s1 /=;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 16)) a2) => a3 s2 /=;
  case (ADCX_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 24)) a3) => cf1 s3 /= heq1.
  have hc2 := add4_chain s0 s1 s2 s3
                (if cf1 then W64.of_int K1_N_C0 else W64.zero)
                (if cf1 then W64.of_int K1_N_C1 else W64.zero)
                (if cf1 then W64.one else W64.zero)
                W64.zero false.
  move: hc2;
  case (ADCX_64 s0 (if cf1 then W64.of_int K1_N_C0 else W64.zero) false) => b1 t0 /=;
  case (ADCX_64 s1 (if cf1 then W64.of_int K1_N_C1 else W64.zero) b1) => b2 t1 /=;
  case (ADCX_64 s2 (if cf1 then W64.one else W64.zero) b2) => b3 t2 /=;
  case (ADCX_64 s3 W64.zero b3) => cf2 t3 /= heq2.
  have hc3 := add4_chain t0 t1 t2 t3
                (if cf2 then W64.of_int K1_N_C0 else W64.zero)
                (if cf2 then W64.of_int K1_N_C1 else W64.zero)
                (if cf2 then W64.one else W64.zero)
                W64.zero false.
  move: hc3;
  case (ADCX_64 t0 (if cf2 then W64.of_int K1_N_C0 else W64.zero) false) => c1 u0 /=;
  case (ADCX_64 t1 (if cf2 then W64.of_int K1_N_C1 else W64.zero) c1) => c2 u1 /=;
  case (ADCX_64 t2 (if cf2 then W64.one else W64.zero) c2) => c3 u2 /=;
  case (ADCX_64 t3 W64.zero c3) => cf3 u3 /= heq3.
  have hm1 :
    val4 (if cf1 then W64.of_int K1_N_C0 else W64.zero)
         (if cf1 then W64.of_int K1_N_C1 else W64.zero)
         (if cf1 then W64.one else W64.zero) W64.zero = b2i cf1 * C_N_K1.
  - by case cf1; [rewrite b2i1 hKc | rewrite b2i0 /val4 ?W64.to_uint0].
  have hm2 :
    val4 (if cf2 then W64.of_int K1_N_C0 else W64.zero)
         (if cf2 then W64.of_int K1_N_C1 else W64.zero)
         (if cf2 then W64.one else W64.zero) W64.zero = b2i cf2 * C_N_K1.
  - by case cf2; [rewrite b2i1 hKc | rewrite b2i0 /val4 ?W64.to_uint0].
  have ha_bnd := load4_val_bounds m0 ap0; have hb_bnd := load4_val_bounds m0 bp0.
  have hs_bnd := val4_bounds s0 s1 s2 s3; have ht_bnd := val4_bounds t0 t1 t2 t3; have hu_bnd := val4_bounds u0 u1 u2 u3.
  have hcf2_imp : cf2 => cf1 by move: heq2 hm1; case cf1 => //=; rewrite !b2i0 /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
  have hcf3 : !cf3.
  - move: heq2 heq3 hm1 hm2 ht_bnd hu_bnd; case cf2 => h2.
    + rewrite (hcf2_imp h2) /C_N_K1 /W4 /W3 /W2 /W !b2i1 /b2i; smt().
    + rewrite /C_N_K1 /W4 /W3 /W2 /W b2i0 /b2i; smt().
  have hval_u : val4 u0 u1 u2 u3 = load4_val m0 ap0 + load4_val m0 bp0 - (b2i cf1 + b2i cf2) * N_K1.
  - move: heq1 heq2 heq3; rewrite hm1 hm2 hcf3 ?b2i0 /= /load4_val /load4 /= /N_K1 /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
  move=> out hb_lo hb_hi hmod.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint rp0) out.[0])
      (W64.to_uint rp0 + 8) out.[1]) (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] = store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out) hmod /val4_arr !Array4.get_setE //= hval_u.
  split; first by smt().
  split.
  - have -> : load4_val m0 ap0 + load4_val m0 bp0 - (b2i cf1 + b2i cf2) * N_K1 =
              (load4_val m0 ap0 + load4_val m0 bp0) + (-(b2i cf1 + b2i cf2)) * N_K1 by smt().
    by rewrite modzMDr.
  - move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

(* 5. sfj_k1_fn_sub *)
lemma sfj_k1_fn_sub_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fn.M.sfj_k1_fn_sub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; proc.
  wp; ecall (fn_canon_spec a); wp; skip => />.
  rewrite !protect_64E !ptr_add_small //=.
  have hKc : val4 (W64.of_int K1_N_C0) (W64.of_int K1_N_C1) W64.one W64.zero = C_N_K1.
  - by rewrite /val4 ?W64.of_uintK ?W64.to_uint1 ?W64.to_uint0 /C_N_K1 W64_mod /W.
  have hc1 := sub4_chain (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint ap0 + 8))
                         (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint ap0 + 24))
                         (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                         (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)) false.
  move: hc1;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0)) false) => a1 d0 /=;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 8)) a1) => a2 d1 /=;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 16)) a2) => a3 d2 /=;
  case (sbb_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 24)) a3) => bf1 d3 /= heq1.
  have hc2 := sub4_chain d0 d1 d2 d3
                (if bf1 then W64.of_int K1_N_C0 else W64.zero)
                (if bf1 then W64.of_int K1_N_C1 else W64.zero)
                (if bf1 then W64.one else W64.zero)
                W64.zero false.
  move: hc2;
  case (sbb_64 d0 (if bf1 then W64.of_int K1_N_C0 else W64.zero) false) => b1 u0 /=;
  case (sbb_64 d1 (if bf1 then W64.of_int K1_N_C1 else W64.zero) b1) => b2 u1 /=;
  case (sbb_64 d2 (if bf1 then W64.one else W64.zero) b2) => b3 u2 /=;
  case (sbb_64 d3 W64.zero b3) => bf2 u3 /= heq2.
  have hc3 := sub4_chain u0 u1 u2 u3
                (if bf2 then W64.of_int K1_N_C0 else W64.zero)
                (if bf2 then W64.of_int K1_N_C1 else W64.zero)
                (if bf2 then W64.one else W64.zero)
                W64.zero false.
  move: hc3;
  case (sbb_64 u0 (if bf2 then W64.of_int K1_N_C0 else W64.zero) false) => c1 v0 /=;
  case (sbb_64 u1 (if bf2 then W64.of_int K1_N_C1 else W64.zero) c1) => c2 v1 /=;
  case (sbb_64 u2 (if bf2 then W64.one else W64.zero) c2) => c3 v2 /=;
  case (sbb_64 u3 W64.zero c3) => bf3 v3 /= heq3.
  have hm1 :
    val4 (if bf1 then W64.of_int K1_N_C0 else W64.zero)
         (if bf1 then W64.of_int K1_N_C1 else W64.zero)
         (if bf1 then W64.one else W64.zero) W64.zero = b2i bf1 * C_N_K1.
  - by case bf1; [rewrite b2i1 hKc | rewrite b2i0 /val4 ?W64.to_uint0].
  have hm2 :
    val4 (if bf2 then W64.of_int K1_N_C0 else W64.zero)
         (if bf2 then W64.of_int K1_N_C1 else W64.zero)
         (if bf2 then W64.one else W64.zero) W64.zero = b2i bf2 * C_N_K1.
  - by case bf2; [rewrite b2i1 hKc | rewrite b2i0 /val4 ?W64.to_uint0].
  have ha_bnd := load4_val_bounds m0 ap0; have hb_bnd := load4_val_bounds m0 bp0.
  have hd_bnd := val4_bounds d0 d1 d2 d3; have hu_bnd := val4_bounds u0 u1 u2 u3; have hv_bnd := val4_bounds v0 v1 v2 v3.
  have hbf2_imp : bf2 => bf1 by move: heq2 hm1; case bf1 => //=; rewrite !b2i0 /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
  have hbf3 : !bf3.
  - move: heq2 heq3 hm1 hm2 hd_bnd hu_bnd hv_bnd; case bf2 => h2.
    + rewrite (hbf2_imp h2) /C_N_K1 /W4 /W3 /W2 /W !b2i1 /b2i; smt().
    + rewrite /C_N_K1 /W4 /W3 /W2 /W b2i0 /b2i; smt().
  have hval_v : val4 v0 v1 v2 v3 = load4_val m0 ap0 - load4_val m0 bp0 + (b2i bf1 + b2i bf2) * N_K1.
  - move: heq1 heq2 heq3; rewrite hm1 hm2 hbf3 ?b2i0 /= /load4_val /load4 /= /N_K1 /C_N_K1 /W4 /W3 /W2 /W /b2i; smt().
  move=> out hb_lo hb_hi hmod.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint rp0) out.[0])
      (W64.to_uint rp0 + 8) out.[1]) (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] = store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out) hmod /val4_arr !Array4.get_setE //= hval_v modzMDr.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

(* 6. sfj_k1_fn_mul *)
lemma sfj_k1_fn_mul_hoare (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  hoare [ Secp256k1_fn.M.sfj_k1_fn_mul :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ].
proof.
  move=> hrp hap hbp; proc.
  seq 40 : (Glob.mem = m0 /\ rp = rp0 /\ bp = bp0 /\
            a0 = loadW64 m0 (W64.to_uint ap0) /\ a1 = loadW64 m0 (W64.to_uint ap0 + 8) /\
            a2 = loadW64 m0 (W64.to_uint ap0 + 16) /\ a3 = loadW64 m0 (W64.to_uint ap0 + 24) /\
            val5 r.[0] r.[1] r.[2] r.[3] r.[4] = W64.to_uint a0 * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => />.
    rewrite !protect_64E !set0_64E !ptr_add_small //=.
    have hm := row0_mul_eq (loadW64 m0 (W64.to_uint ap0))
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0))) => hi0 r0 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 hi0 lo1 false) => cf1 r1 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 hi1 lo2 cf1) => cf2 r2 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0)) (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 hi2 lo3 cf2) => cf3 r3 /=;
    case (ADCX_64 hi3 W64.zero cf3) => _cf4 r4 /= [_ heq].
    by rewrite /load4_val /load4 /=; move: heq; rewrite /val5 /val4; move=> ->.
  seq 38 : (Glob.mem = m0 /\ rp = rp0 /\ bp = bp0 /\
            a0 = loadW64 m0 (W64.to_uint ap0) /\ a1 = loadW64 m0 (W64.to_uint ap0 + 8) /\
            a2 = loadW64 m0 (W64.to_uint ap0 + 16) /\ a3 = loadW64 m0 (W64.to_uint ap0 + 24) /\
            W64.to_uint r.[0] + W * val5 r.[1] r.[2] r.[3] r.[4] r.[5] =
            (W64.to_uint a0 + W * W64.to_uint a1) * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => /> &hr hrow0.
    rewrite !set0_64E !ptr_add_small //= ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[1] r{hr}.[2] r{hr}.[3] r{hr}.[4] (loadW64 m0 (W64.to_uint ap0 + 8))
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0))) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[1] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[2] hi0 false) => of0 t1 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[3] hi1 of0) => of1 t2 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[4] hi2 of1) => of2 t3 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 8)) (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _8 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _9 s4 /= [_ [_ heq]].
    move: heq hrow0; rewrite /val5 /val4 /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
  seq 38 : (Glob.mem = m0 /\ rp = rp0 /\ bp = bp0 /\
            a0 = loadW64 m0 (W64.to_uint ap0) /\ a1 = loadW64 m0 (W64.to_uint ap0 + 8) /\
            a2 = loadW64 m0 (W64.to_uint ap0 + 16) /\ a3 = loadW64 m0 (W64.to_uint ap0 + 24) /\
            W64.to_uint r.[0] + W * W64.to_uint r.[1] + W2 * val5 r.[2] r.[3] r.[4] r.[5] r.[6] =
            (W64.to_uint a0 + W * W64.to_uint a1 + W2 * W64.to_uint a2) * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => /> &hr hrow1.
    rewrite !set0_64E !ptr_add_small //= ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[2] r{hr}.[3] r{hr}.[4] r{hr}.[5] (loadW64 m0 (W64.to_uint ap0 + 16))
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0))) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[2] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[3] hi0 false) => of0 t1 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[4] hi1 of0) => of1 t2 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[5] hi2 of1) => of2 t3 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _13 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _14 s4 /= [_ [_ heq]].
    move: heq hrow1; rewrite /val5 /val4 /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
  seq 38 : (Glob.mem = m0 /\ rp = rp0 /\
            val8_arr r = load4_val m0 ap0 * load4_val m0 bp0).
  - inline M.mulx_u64; wp; skip => /> &hr hrow2.
    rewrite !set0_64E !ptr_add_small //= /val8_arr /val8 /val4 ?Array8.get_setE //=.
    have hm := row_madd_eq r{hr}.[3] r{hr}.[4] r{hr}.[5] r{hr}.[6] (loadW64 m0 (W64.to_uint ap0 + 24))
                 (loadW64 m0 (W64.to_uint bp0)) (loadW64 m0 (W64.to_uint bp0 + 8))
                 (loadW64 m0 (W64.to_uint bp0 + 16)) (loadW64 m0 (W64.to_uint bp0 + 24)).
    move: hm;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0))) => hi0 lo0 /=;
    case (ADCX_64 r{hr}.[3] lo0 false) => cf0 s0 /=;
    case (ADOX_64 r{hr}.[4] hi0 false) => of0 t1 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 8))) => hi1 lo1 /=;
    case (ADCX_64 t1 lo1 cf0) => cf1 s1 /=;
    case (ADOX_64 r{hr}.[5] hi1 of0) => of1 t2 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 16))) => hi2 lo2 /=;
    case (ADCX_64 t2 lo2 cf1) => cf2 s2 /=;
    case (ADOX_64 r{hr}.[6] hi2 of1) => of2 t3 /=;
    case (MULX_64 (loadW64 m0 (W64.to_uint ap0 + 24)) (loadW64 m0 (W64.to_uint bp0 + 24))) => hi3 lo3 /=;
    case (ADCX_64 t3 lo3 cf2) => cf3 s3 /=;
    case (ADOX_64 W64.zero hi3 of2) => _18 t4 /=;
    case (ADCX_64 t4 W64.zero cf3) => _19 s4 /= [_ [_ heq]].
    move: heq hrow2; rewrite /val5 /val4 /load4_val /load4 /= /W4 /W3 /W2 /W; smt().
  wp; ecall (fn_reduce512_hoare r); skip => /> &hr hprod out hb_lo hb_hi hmod.
  rewrite !ptr_add_small //=.
  have hmem :
    storeW64 (storeW64 (storeW64 (storeW64 m0 (W64.to_uint rp0) out.[0])
      (W64.to_uint rp0 + 8) out.[1]) (W64.to_uint rp0 + 16) out.[2])
      (W64.to_uint rp0 + 24) out.[3] = store4 m0 rp0 out.[0] out.[1] out.[2] out.[3] by done.
  rewrite !hmem store4_val -/(val4_arr out) hmod hprod.
  split; first by smt().
  split; first by done.
  move=> j hj; exact (store4_frame m0 rp0 out.[0] out.[1] out.[2] out.[3] j hj).
qed.

lemma sfj_k1_fn_mul_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fn.M.sfj_k1_fn_mul :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; conseq (: true ==> true) (sfj_k1_fn_mul_hoare m0 rp0 ap0 bp0 hrp hap hbp) => //.
  by proc; inline *; islossless.
qed.
