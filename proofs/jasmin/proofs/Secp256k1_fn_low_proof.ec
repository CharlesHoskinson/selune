require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array8 BArray32 Common LoweringCommon Secp256k1_fn Secp256k1_fn_low Secp256k1_fn_proof.

(* 1. sfj_k1_fn_add *)
lemma sfj_k1_fn_add_low_equiv :
  equiv [ Secp256k1_fn.M.sfj_k1_fn_add ~ Secp256k1_fn_low.M.sfj_k1_fn_add :
    ={Glob.mem, rp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_k1_fn_add_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fn_low.M.sfj_k1_fn_add :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb.
  have <- :
    Pr[Secp256k1_fn.M.sfj_k1_fn_add(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fn_low.M.sfj_k1_fn_add(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fn_add_low_equiv => //=.
  - by byphoare (sfj_k1_fn_add_spec m0 rp0 ap0 bp0 hrp hap hbp) => //=.
qed.

(* 2. sfj_k1_fn_sub *)
lemma sfj_k1_fn_sub_low_equiv :
  equiv [ Secp256k1_fn.M.sfj_k1_fn_sub ~ Secp256k1_fn_low.M.sfj_k1_fn_sub :
    ={Glob.mem, rp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_k1_fn_sub_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fn_low.M.sfj_k1_fn_sub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb.
  have <- :
    Pr[Secp256k1_fn.M.sfj_k1_fn_sub(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fn_low.M.sfj_k1_fn_sub(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fn_sub_low_equiv => //=.
  - by byphoare (sfj_k1_fn_sub_spec m0 rp0 ap0 bp0 hrp hap hbp) => //=.
qed.

(* 3. sfj_k1_fn_mul *)
lemma sfj_k1_fn_mul_low_equiv :
  equiv [ Secp256k1_fn.M.sfj_k1_fn_mul ~ Secp256k1_fn_low.M.sfj_k1_fn_mul :
    ={Glob.mem, rp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 56 30 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ bp{1} = bp_1{2} /\
    a1{1} = a1{2} /\ a2{1} = a2{2} /\ a3{1} = a3{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_0{2} /\ r{1}.[2] = r_2_0{2} /\
    r{1}.[3] = r_3_0{2} /\ r{1}.[4] = r_4_0{2}
  ); first by wp; skip => />.
  seq 54 24 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ bp{1} = bp_1{2} /\
    a2{1} = a2{2} /\ a3{1} = a3{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_1{2} /\ r{1}.[2] = r_2_2{2} /\
    r{1}.[3] = r_3_2{2} /\ r{1}.[4] = r_4_2{2} /\ r{1}.[5] = r_5_1{2}
  ); first by wp; skip => />.
  seq 54 24 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\ bp{1} = bp_1{2} /\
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
  seq 11 9 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    t0{1} = t0{2} /\ t1{1} = t1{2} /\ t2{1} = t2{2} /\ t3{1} = t3{2} /\
    BArray32.get64d s_hi{2} 0 = s_hi{1}.[0] /\
    BArray32.get64d s_hi{2} 8 = s_hi{1}.[1] /\
    BArray32.get64d s_hi{2} 16 = s_hi{1}.[2] /\
    BArray32.get64d s_hi{2} 24 = s_hi{1}.[3]
  ); first by wp; skip => />.
  seq 36 25 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    t0{1} = t0_0{2} /\ t1{1} = t1_1{2} /\ t2{1} = t2_1{2} /\
    t3{1} = t3_1{2} /\ t4{1} = t4_1{2} /\
    BArray32.get64d s_hi{2} 0 = s_hi{1}.[0] /\
    BArray32.get64d s_hi{2} 8 = s_hi{1}.[1] /\
    BArray32.get64d s_hi{2} 16 = s_hi{1}.[2] /\
    BArray32.get64d s_hi{2} 24 = s_hi{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3; rewrite /= hs0 hs1 hs2 hs3 //=.
  seq 50 39 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    t0{1} = t0_0{2} /\ t1{1} = t1_2{2} /\ t2{1} = t2_4{2} /\
    t3{1} = t3_4{2} /\ h0{1} = x_22{2} /\ h1{1} = x_23{2} /\ h2{1} = h2{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> hs0 hs1 hs2 hs3; rewrite /= hs0 hs1 hs2 hs3 //=.
  seq 45 35 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    t0{1} = t0_1{2} /\ t1{1} = t1_5{2} /\ t2{1} = t2_9{2} /\
    t3{1} = t3_9{2} /\ u4{1} = u4_4{2} /\
    h0{1} = x_22{2} /\ h1{1} = x_23{2} /\ h2{1} = h2{2}
  ); first by wp; skip => />.
  seq 10 12 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    t0{1} = t0_1{2} /\ t1{1} = t1_5{2} /\ t2{1} = t2_10{2} /\
    t3{1} = t3_10{2} /\ u4{1} = m_rdx_7{2}
  ); first by wp; skip => />.
  seq 34 32 : (
    ={Glob.mem} /\ rp{1} = rp_1{2} /\
    t0{1} = t0_3{2} /\ t1{1} = t1_8{2} /\ t2{1} = t2_13{2} /\ t3{1} = t3_13{2}
  ); first by wp; skip => />.
  by wp; skip => />.
qed.

lemma sfj_k1_fn_mul_low_spec (m0 : global_mem_t) (rp0 ap0 bp0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ Secp256k1_fn_low.M.sfj_k1_fn_mul :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_K1 /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap hbp; bypr => &m; split; first by done.
  move=> [#] hm hr ha hb.
  have <- :
    Pr[Secp256k1_fn.M.sfj_k1_fn_mul(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fn_low.M.sfj_k1_fn_mul(rp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       load4_val Glob.mem rp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_K1 /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fn_mul_low_equiv => //=.
  - by byphoare (sfj_k1_fn_mul_spec m0 rp0 ap0 bp0 hrp hap hbp) => //=.
qed.
