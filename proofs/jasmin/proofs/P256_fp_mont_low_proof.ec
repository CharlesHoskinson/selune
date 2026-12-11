require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 BArray32 Common LoweringCommon P256_fp_mont P256_fp_mont_low P256_fp_mont_proof.

(* 1. sfj_p256_fp_add *)
lemma sfj_p256_fp_add_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_add ~ P256_fp_mont_low.M.sfj_p256_fp_add :
    ={Glob.mem, outp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_p256_fp_add_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_add :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha hb.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_add(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_add(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_add_low_equiv => //=.
  - by byphoare (sfj_p256_fp_add_spec m0 outp0 ap0 bp0 hout hap hbp ha_lt hb_lt) => //=.
qed.

(* 2. sfj_p256_fp_sub *)
lemma sfj_p256_fp_sub_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_sub ~ P256_fp_mont_low.M.sfj_p256_fp_sub :
    ={Glob.mem, outp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_p256_fp_sub_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_sub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha hb.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_sub(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_sub(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_sub_low_equiv => //=.
  - by byphoare (sfj_p256_fp_sub_spec m0 outp0 ap0 bp0 hout hap hbp ha_lt hb_lt) => //=.
qed.

(* 3. sfj_p256_fp_neg *)
lemma sfj_p256_fp_neg_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_neg ~ P256_fp_mont_low.M.sfj_p256_fp_neg :
    ={Glob.mem, outp, ap} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_p256_fp_neg_low_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_neg :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (- load4_val m0 ap0) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap ha_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_neg(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (- load4_val m0 ap0) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_neg(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (- load4_val m0 ap0) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_neg_low_equiv => //=.
  - by byphoare (sfj_p256_fp_neg_spec m0 outp0 ap0 hout hap ha_lt) => //=.
qed.

(* 4. sfj_p256_fp_cselect *)
lemma sfj_p256_fp_cselect_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_cselect ~ P256_fp_mont_low.M.sfj_p256_fp_cselect :
    ={Glob.mem, outp, ap, bp, cond} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_p256_fp_cselect_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 cond0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_cselect :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 /\ cond = cond0 ==>
    load4_val Glob.mem outp0 = (if cond0 = W64.zero then load4_val m0 ap0 else load4_val m0 bp0) /\
    load4 Glob.mem outp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp; bypr => &m; split; first by done.
  move=> [#] hm ho ha hb hc.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_cselect(outp{m}, ap{m}, bp{m}, cond{m}) @ &m :
       load4_val Glob.mem outp0 = (if cond0 = W64.zero then load4_val m0 ap0 else load4_val m0 bp0) /\
       load4 Glob.mem outp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_cselect(outp{m}, ap{m}, bp{m}, cond{m}) @ &m :
       load4_val Glob.mem outp0 = (if cond0 = W64.zero then load4_val m0 ap0 else load4_val m0 bp0) /\
       load4 Glob.mem outp0 = (if cond0 = W64.zero then load4 m0 ap0 else load4 m0 bp0) /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_cselect_low_equiv => //=.
  - by byphoare (sfj_p256_fp_cselect_spec m0 outp0 ap0 bp0 cond0 hout hap hbp) => //=.
qed.

(* 5. sfj_p256_fp_from_mont *)
lemma sfj_p256_fp_from_mont_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_from_mont ~ P256_fp_mont_low.M.sfj_p256_fp_from_mont :
    ={Glob.mem, outp, ap} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 29 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b{2} /\
    r0{1} = r0_0{2} /\ r1{1} = r1_0{2} /\ r2{1} = r2_0{2} /\ r3{1} = r3_0{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b{2} /\
    r0{1} = r0_1{2} /\ r1{1} = r1_1{2} /\ r2{1} = r2_1{2} /\ r3{1} = r3_1{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b{2} /\
    r0{1} = r0_2{2} /\ r1{1} = r1_2{2} /\ r2{1} = r2_2{2} /\ r3{1} = r3_2{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    r0{1} = u0{2} /\ r1{1} = u1{2} /\ r2{1} = u2{2} /\ r3{1} = u3{2}
  ); first by wp; skip => />.
  by wp; skip => />.
qed.

lemma sfj_p256_fp_from_mont_low_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_from_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap; bypr => &m; split; first by done.
  move=> [#] hm ho ha.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_from_mont(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * R_INV_P256) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_from_mont(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * R_INV_P256) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_from_mont_low_equiv => //=.
  - by byphoare (sfj_p256_fp_from_mont_spec m0 outp0 ap0 hout hap) => //=.
qed.

(* 6. sfj_p256_fp_to_mont *)
lemma sfj_p256_fp_to_mont_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_to_mont ~ P256_fp_mont_low.M.sfj_p256_fp_to_mont :
    ={Glob.mem, outp, ap} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 23 32 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => />.
  seq 30 18 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_2{2} /\ t20{1} = t2_2{2} /\
    t30{1} = t3_2{2} /\ t40{1} = t4_0{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_3{2} /\ t20{1} = t2_4{2} /\
    t30{1} = t3_4{2} /\ t40{1} = t4_2{2} /\ t50{1} = t5_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_3{2} /\ t20{1} = t2_5{2} /\
    t30{1} = t3_6{2} /\ t40{1} = t4_4{2} /\ t50{1} = t5_3{2} /\ t60{1} = t6_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_3{2} /\ t20{1} = t2_5{2} /\ t30{1} = t3_7{2} /\
    t40{1} = t4_6{2} /\ t50{1} = t5_5{2} /\ t60{1} = t6_3{2} /\ t70{1} = t7_1{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 14 5 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = t0_1{2} /\ t11{1} = t1_3{2} /\ t21{1} = t2_5{2} /\ t31{1} = t3_7{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 22 14 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_15{2} /\
    t01{1} = r0{2} /\ t11{1} = r1{2} /\ t21{1} = r2{2} /\ t31{1} = r3{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_15{2} /\
    t01{1} = r0_0{2} /\ t11{1} = r1_0{2} /\ t21{1} = r2_0{2} /\ t31{1} = r3_0{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_15{2} /\
    t01{1} = r0_1{2} /\ t11{1} = r1_1{2} /\ t21{1} = r2_1{2} /\ t31{1} = r3_1{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = t0_2{2} /\ t11{1} = t1_4{2} /\ t21{1} = t2_6{2} /\ t31{1} = t3_8{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  by wp; skip => &1 &2 [#] -> -> -> -> -> -> ht0 ht1 ht2 ht3; rewrite /= ?ht0 ?ht1 ?ht2 ?ht3 //=.
qed.

lemma sfj_p256_fp_to_mont_low_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_to_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * W4) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap; bypr => &m; split; first by done.
  move=> [#] hm ho ha.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_to_mont(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * W4) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_to_mont(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * W4) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_to_mont_low_equiv => //=.
  - by byphoare (sfj_p256_fp_to_mont_spec m0 outp0 ap0 hout hap) => //=.
qed.

(* 7. sfj_p256_fp_mul_mont *)
lemma sfj_p256_fp_mul_mont_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_mul_mont ~ P256_fp_mont_low.M.sfj_p256_fp_mul_mont :
    ={Glob.mem, outp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 24 32 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => />.
  seq 30 18 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_2{2} /\ t20{1} = t2_2{2} /\
    t30{1} = t3_2{2} /\ t40{1} = t4_0{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_3{2} /\ t20{1} = t2_4{2} /\
    t30{1} = t3_4{2} /\ t40{1} = t4_2{2} /\ t50{1} = t5_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_3{2} /\ t20{1} = t2_5{2} /\
    t30{1} = t3_6{2} /\ t40{1} = t4_4{2} /\ t50{1} = t5_3{2} /\ t60{1} = t6_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3] /\
    BArray32.get64d sb_0{2} 0 = sb0{1}.[0] /\
    BArray32.get64d sb_0{2} 8 = sb0{1}.[1] /\
    BArray32.get64d sb_0{2} 16 = sb0{1}.[2] /\
    BArray32.get64d sb_0{2} 24 = sb0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = t0_1{2} /\ t10{1} = t1_3{2} /\ t20{1} = t2_5{2} /\ t30{1} = r3{2} /\
    t40{1} = t4_6{2} /\ t50{1} = t5_5{2} /\ t60{1} = t6_3{2} /\ t70{1} = t7_1{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 14 5 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = t0_1{2} /\ t11{1} = t1_3{2} /\ t21{1} = t2_5{2} /\ t31{1} = r3{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 22 14 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_15{2} /\
    t01{1} = r0{2} /\ t11{1} = r1{2} /\ t21{1} = r2{2} /\ t31{1} = r3_0{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_15{2} /\
    t01{1} = r0_0{2} /\ t11{1} = r1_0{2} /\ t21{1} = r2_0{2} /\ t31{1} = r3_1{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_15{2} /\
    t01{1} = r0_1{2} /\ t11{1} = r1_1{2} /\ t21{1} = r2_1{2} /\ t31{1} = r3_2{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = t0_2{2} /\ t11{1} = t1_4{2} /\ t21{1} = t2_6{2} /\ t31{1} = t3_7{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  by wp; skip => &1 &2 [#] -> -> -> -> -> -> ht0 ht1 ht2 ht3; rewrite /= ?ht0 ?ht1 ?ht2 ?ht3 //=.
qed.

lemma sfj_p256_fp_mul_mont_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < P_256 => load4_val m0 bp0 < P_256 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_mul_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha hb; bypr => &m; split; first by done.
  move=> [#] hm ho ha_eq hb_eq.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_mul_mont(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_P256) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_mul_mont(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0 * R_INV_P256) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_mul_mont_low_equiv => //=.
  - by byphoare (sfj_p256_fp_mul_mont_spec m0 outp0 ap0 bp0 hout hap hbp ha hb) => //=.
qed.

(* 8. sfj_p256_fp_sqr_mont *)
lemma sfj_p256_fp_sqr_mont_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_sqr_mont ~ P256_fp_mont_low.M.sfj_p256_fp_sqr_mont :
    ={Glob.mem, outp, ap} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  seq 13 18 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3]
  ); first by wp; skip => />.
  seq 23 14 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t10{1} = t1_0{2} /\ t20{1} = t2_1{2} /\ t30{1} = t3_1{2} /\ t40{1} = t4_0{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> ha0 ha1 ha2 ha3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 //=.
  seq 19 13 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t10{1} = t1_0{2} /\ t20{1} = t2_1{2} /\ t30{1} = t3_2{2} /\
    t40{1} = t4_2{2} /\ t50{1} = t5_1{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> ha0 ha1 ha2 ha3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 //=.
  seq 10 7 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t10{1} = t1_0{2} /\ t20{1} = t2_1{2} /\ t30{1} = t3_2{2} /\
    t40{1} = t4_2{2} /\ t50{1} = t5_2{2} /\ t60{1} = t6_0{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> ha0 ha1 ha2 ha3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 //=.
  seq 9 9 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t10{1} = t1_1{2} /\ t20{1} = t2_2{2} /\ t30{1} = t3_3{2} /\
    t40{1} = t4_3{2} /\ t50{1} = t5_3{2} /\ t60{1} = t6_1{2} /\ t70{1} = t7_0{2} /\
    BArray32.get64d sa_0{2} 0 = sa0{1}.[0] /\
    BArray32.get64d sa_0{2} 8 = sa0{1}.[1] /\
    BArray32.get64d sa_0{2} 16 = sa0{1}.[2] /\
    BArray32.get64d sa_0{2} 24 = sa0{1}.[3]
  ); first by wp; skip => />.
  seq 32 20 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t00{1} = r0{2} /\ t10{1} = r1{2} /\ t20{1} = r2{2} /\ t30{1} = r3{2} /\
    t40{1} = t4_4{2} /\ t50{1} = t5_4{2} /\ t60{1} = t6_2{2} /\ t70{1} = t7_1{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 //=.
  seq 14 5 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = r0{2} /\ t11{1} = r1{2} /\ t21{1} = r2{2} /\ t31{1} = r3{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 22 14 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_9{2} /\
    t01{1} = r0_0{2} /\ t11{1} = r1_0{2} /\ t21{1} = r2_0{2} /\ t31{1} = r3_0{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_9{2} /\
    t01{1} = r0_1{2} /\ t11{1} = r1_1{2} /\ t21{1} = r2_1{2} /\ t31{1} = r3_1{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ p3{1} = b_9{2} /\
    t01{1} = r0_2{2} /\ t11{1} = r1_2{2} /\ t21{1} = r2_2{2} /\ t31{1} = r3_2{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = t0_0{2} /\ t11{1} = t1_2{2} /\ t21{1} = t2_3{2} /\ t31{1} = t3_4{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  by wp; skip => &1 &2 [#] -> -> -> -> -> -> ht0 ht1 ht2 ht3; rewrite /= ?ht0 ?ht1 ?ht2 ?ht3 //=.
qed.

lemma sfj_p256_fp_sqr_mont_low_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_sqr_mont :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 ap0 * R_INV_P256) %% P_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap ha; bypr => &m; split; first by done.
  move=> [#] hm ho ha_eq.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_sqr_mont(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 ap0 * R_INV_P256) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_sqr_mont(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 ap0 * R_INV_P256) %% P_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_sqr_mont_low_equiv => //=.
  - by byphoare (sfj_p256_fp_sqr_mont_spec m0 outp0 ap0 hout hap ha) => //=.
qed.

(* 9. Montgomery round-trip at lowering level *)
module P256RoundTripLow = {
  proc roundtrip (outp:W64.t, ap:W64.t) : unit = {
    P256_fp_mont_low.M.sfj_p256_fp_to_mont (outp, ap);
    P256_fp_mont_low.M.sfj_p256_fp_from_mont (outp, outp);
  }
}.

lemma p256_fp_mont_roundtrip_low_equiv :
  equiv [ P256RoundTrip.roundtrip ~ P256RoundTripLow.roundtrip :
    ={Glob.mem, outp, ap} ==> ={Glob.mem}
  ].
proof.
  proc.
  call sfj_p256_fp_from_mont_low_equiv.
  call sfj_p256_fp_to_mont_low_equiv.
  by skip => />.
qed.

lemma p256_fp_mont_roundtrip_low (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 =>
  load4_val m0 ap0 < P_256 =>
  phoare [ P256RoundTripLow.roundtrip :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    load4_val Glob.mem outp0 = load4_val m0 ap0 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap ha_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha.
  have <- :
    Pr[P256RoundTrip.roundtrip(outp{m}, ap{m}) @ &m :
       load4_val Glob.mem outp0 = load4_val m0 ap0 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256RoundTripLow.roundtrip(outp{m}, ap{m}) @ &m :
       load4_val Glob.mem outp0 = load4_val m0 ap0 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv p256_fp_mont_roundtrip_low_equiv => //=.
  - by byphoare (p256_fp_mont_roundtrip m0 outp0 ap0 hout hap ha_lt) => //=.
qed.
