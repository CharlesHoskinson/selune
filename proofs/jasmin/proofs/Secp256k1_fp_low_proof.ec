require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array8 Common LoweringCommon Secp256k1_fp Secp256k1_fp_low Secp256k1_fp_proof.

(* 1. sfj_k1_fp_cselect *)
lemma sfj_k1_fp_cselect_low_equiv :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_cselect ~ Secp256k1_fp_low.M.sfj_k1_fp_cselect :
    ={Glob.mem, rp, ap, bp, cond} ==> ={Glob.mem}
  ].
proof. by proc; inline *; wp; skip => />. qed.

lemma sfj_k1_fp_cselect_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 cond0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_cselect :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 /\ cond = cond0 ==>
    load4 Glob.mem rp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb hc.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_cselect(rp{m}, ap{m}, bp{m}, cond{m}) @ &m :
       load4 Glob.mem rp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_cselect(rp{m}, ap{m}, bp{m}, cond{m}) @ &m :
       load4 Glob.mem rp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_cselect_low_equiv => //=.
  - by byphoare (sfj_k1_fp_cselect_spec m0 rp0 ap0 bp0 cond0 hrp hap hbp) => //=.
qed.

(* 2. sfj_k1_fp_add *)
lemma sfj_k1_fp_add_low_equiv :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_add ~ Secp256k1_fp_low.M.sfj_k1_fp_add :
    ={Glob.mem, rp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_k1_fp_add_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_add :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_add(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_add(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_add_low_equiv => //=.
  - by byphoare (sfj_k1_fp_add_spec m0 rp0 ap0 bp0 hrp hap hbp) => //=.
qed.

(* 3. sfj_k1_fp_sub *)
lemma sfj_k1_fp_sub_low_equiv :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_sub ~ Secp256k1_fp_low.M.sfj_k1_fp_sub :
    ={Glob.mem, rp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_k1_fp_sub_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_sub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_sub(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_sub(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_sub_low_equiv => //=.
  - by byphoare (sfj_k1_fp_sub_spec m0 rp0 ap0 bp0 hrp hap hbp) => //=.
qed.

(* 4. sfj_k1_fp_neg *)
lemma sfj_k1_fp_neg_low_equiv :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_neg ~ Secp256k1_fp_low.M.sfj_k1_fp_neg :
    ={Glob.mem, rp, ap} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_k1_fp_neg_low_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_neg :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (- load4_val m0 ap0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap; bypr => &m; split; first by done.
  move=> [#] hm hr ha.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_neg(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (- load4_val m0 ap0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_neg(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (- load4_val m0 ap0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_neg_low_equiv => //=.
  - by byphoare (sfj_k1_fp_neg_spec m0 rp0 ap0 hrp hap) => //=.
qed.

(* 5. sfj_k1_fp_mul *)
lemma sfj_k1_fp_mul_low_equiv :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_mul ~ Secp256k1_fp_low.M.sfj_k1_fp_mul :
    ={Glob.mem, rp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 64 33 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ bp0{1} = bp_1{2} /\
    a1{1} = a1{2} /\ a2{1} = a2{2} /\ a3{1} = a3{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_0{2} /\ r{1}.[2] = r_2_0{2} /\
    r{1}.[3] = r_3_0{2} /\ r{1}.[4] = r_4_0{2}
  ); first by wp; skip => />.
  seq 54 24 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ bp0{1} = bp_1{2} /\
    a2{1} = a2{2} /\ a3{1} = a3{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_1{2} /\ r{1}.[2] = r_2_2{2} /\
    r{1}.[3] = r_3_2{2} /\ r{1}.[4] = r_4_2{2} /\ r{1}.[5] = r_5_1{2}
  ); first by wp; skip => />.
  seq 54 24 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ bp0{1} = bp_1{2} /\
    a3{1} = a3{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_1{2} /\ r{1}.[2] = r_2_3{2} /\
    r{1}.[3] = r_3_4{2} /\ r{1}.[4] = r_4_4{2} /\ r{1}.[5] = r_5_3{2} /\
    r{1}.[6] = r_6_1{2}
  ); first by wp; skip => />.
  seq 54 24 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_1{2} /\ r{1}.[2] = r_2_3{2} /\
    r{1}.[3] = r_3_5{2} /\ r{1}.[4] = r_4_6{2} /\ r{1}.[5] = r_5_5{2} /\
    r{1}.[6] = r_6_3{2} /\ r{1}.[7] = r_7_1{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ m0{1} = m_rdx_3{2} /\
    r00{1} = r0_0{2} /\ r1{1} = r1_1{2} /\ r2{1} = r2_1{2} /\
    r3{1} = r3_1{2} /\ r4{1} = x_19{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    a4{1}.[0] = a_0_0{2} /\ a4{1}.[1] = a_1_0{2} /\
    a4{1}.[2] = a_2_0{2} /\ a4{1}.[3] = a_3_0{2}
  ); first by wp; skip => />.
  by wp; skip => />.
qed.

lemma sfj_k1_fp_mul_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_mul :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_mul(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_mul(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_mul_low_equiv => //=.
  - by byphoare (sfj_k1_fp_mul_spec m0 rp0 ap0 bp0 hrp hap hbp) => //=.
qed.

(* 6. sfj_k1_fp_sqr & sqr = mul *)
lemma sfj_k1_fp_sqr_low_equiv :
  equiv [ Secp256k1_fp.M.sfj_k1_fp_sqr ~ Secp256k1_fp_low.M.sfj_k1_fp_sqr :
    ={Glob.mem, rp, ap} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 48 24 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    a00{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\
    r{1}.[1] = r_1{2} /\ r{1}.[2] = r_2_0{2} /\ r{1}.[3] = r_3_0{2} /\ r{1}.[4] = r_4_0{2}
  ); first by wp; skip => />.
  seq 28 12 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    a00{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\
    r{1}.[1] = r_1{2} /\ r{1}.[2] = r_2_0{2} /\ r{1}.[3] = r_3_1{2} /\
    r{1}.[4] = r_4_2{2} /\ r{1}.[5] = r_5_1{2}
  ); first by wp; skip => />.
  seq 14 7 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    a00{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\
    r{1}.[1] = r_1{2} /\ r{1}.[2] = r_2_0{2} /\ r{1}.[3] = r_3_1{2} /\
    r{1}.[4] = r_4_2{2} /\ r{1}.[5] = r_5_2{2} /\ r{1}.[6] = r_6_0{2}
  ); first by wp; skip => />.
  seq 23 9 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ cf{1} = cf_7{2} /\
    a00{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\
    r{1}.[1] = r_1_0{2} /\ r{1}.[2] = r_2_1{2} /\ r{1}.[3] = r_3_2{2} /\
    r{1}.[4] = r_4_3{2} /\ r{1}.[5] = r_5_3{2} /\ r{1}.[6] = r_6_1{2} /\ r{1}.[7] = r_7_0{2}
  ); first by wp; skip => />.
  seq 47 19 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_1{2} /\ r{1}.[2] = r_2_2{2} /\
    r{1}.[3] = r_3_3{2} /\ r{1}.[4] = r_4_4{2} /\ r{1}.[5] = r_5_4{2} /\
    r{1}.[6] = r_6_2{2} /\ r{1}.[7] = r_7_1{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ m0{1} = m_rdx_6{2} /\
    r00{1} = r0_0{2} /\ r1{1} = r1_1{2} /\ r2{1} = r2_1{2} /\
    r3{1} = r3_1{2} /\ r4{1} = x_7{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    a4{1}.[0] = out_0{2} /\ a4{1}.[1] = out_1{2} /\
    a4{1}.[2] = out_2{2} /\ a4{1}.[3] = out_3{2}
  ); first by wp; skip => />.
  by wp; skip => />.
qed.

lemma sfj_k1_fp_sqr_low_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_sqr :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 ap0) %% P_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap; bypr => &m; split; first by done.
  move=> [#] hm hr ha.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_sqr(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 ap0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_sqr(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 ap0) %% P_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_sqr_low_equiv => //=.
  - by byphoare (sfj_k1_fp_sqr_spec m0 rp0 ap0 hrp hap) => //=.
qed.

lemma sfj_k1_fp_sqr_eq_mul_low :
  equiv [ Secp256k1_fp_low.M.sfj_k1_fp_sqr ~ Secp256k1_fp_low.M.sfj_k1_fp_mul :
    ={Glob.mem, rp, ap} /\ bp{2} = ap{2} /\ valid_ptr32 rp{1} /\ valid_ptr32 ap{1} ==>
    ={Glob.mem}
  ].
proof.
  transitivity Secp256k1_fp.M.sfj_k1_fp_sqr
    (={Glob.mem, rp, ap} ==> ={Glob.mem})
    (={Glob.mem, rp, ap} /\ bp{2} = ap{2} /\ valid_ptr32 rp{1} /\ valid_ptr32 ap{1} ==> ={Glob.mem}) => //.
  - by move=> &1 &2 [#] -> -> -> hb hrp hap; exists Glob.mem{2} (rp{2}, ap{2}) => //.
  - symmetry; proc*; call sfj_k1_fp_sqr_low_equiv; skip => //.
  - transitivity Secp256k1_fp.M.sfj_k1_fp_mul
      (={Glob.mem, rp, ap} /\ bp{2} = ap{2} /\ valid_ptr32 rp{1} /\ valid_ptr32 ap{1} ==> ={Glob.mem})
      (={Glob.mem, rp, ap, bp} ==> ={Glob.mem}) => //.
    + by move=> &1 &2 [#] -> -> -> hb hrp hap; exists Glob.mem{2} (rp{2}, ap{2}, bp{2}) => //.
    + by proc*; call sfj_k1_fp_sqr_eq_mul; skip => //.
    + by proc*; call sfj_k1_fp_mul_low_equiv; skip => //.
qed.
