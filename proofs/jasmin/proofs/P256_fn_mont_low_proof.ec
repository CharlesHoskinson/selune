require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 BArray32 Common LoweringCommon P256_fn_mont P256_fn_mont_low P256_fn_mont_proof.

(* 1. sfj_p256_fn_add *)
lemma sfj_p256_fn_add_low_equiv :
  equiv [ P256_fn_mont.M.sfj_p256_fn_add ~ P256_fn_mont_low.M.sfj_p256_fn_add :
    ={Glob.mem, outp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_p256_fn_add_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  phoare [ P256_fn_mont_low.M.sfj_p256_fn_add :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha hb.
  have <- :
    Pr[P256_fn_mont.M.sfj_p256_fn_add(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < N_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fn_mont_low.M.sfj_p256_fn_add(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < N_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 + load4_val m0 bp0) %% N_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fn_add_low_equiv => //=.
  - by byphoare (sfj_p256_fn_add_spec m0 outp0 ap0 bp0 hout hap hbp ha_lt hb_lt) => //=.
qed.

(* 2. sfj_p256_fn_sub *)
lemma sfj_p256_fn_sub_low_equiv :
  equiv [ P256_fn_mont.M.sfj_p256_fn_sub ~ P256_fn_mont_low.M.sfj_p256_fn_sub :
    ={Glob.mem, outp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  by proc; inline *; wp; skip => />.
qed.

lemma sfj_p256_fn_sub_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  phoare [ P256_fn_mont_low.M.sfj_p256_fn_sub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha_lt hb_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha hb.
  have <- :
    Pr[P256_fn_mont.M.sfj_p256_fn_sub(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < N_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fn_mont_low.M.sfj_p256_fn_sub(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < N_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 - load4_val m0 bp0) %% N_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fn_sub_low_equiv => //=.
  - by byphoare (sfj_p256_fn_sub_spec m0 outp0 ap0 bp0 hout hap hbp ha_lt hb_lt) => //=.
qed.

(* 3. sfj_p256_fn_mul *)
lemma sfj_p256_fn_mul_low_equiv :
  equiv [ P256_fn_mont.M.sfj_p256_fn_mul ~ P256_fn_mont_low.M.sfj_p256_fn_mul :
    ={Glob.mem, outp, ap, bp} ==> ={Glob.mem}
  ].
proof.
  proc; inline *.
  (* Pass 1: a * b mod N_256 (Montgomery reduction) *)
  seq 24 35 : (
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
    t00{1} = r0{2} /\ t10{1} = t1_2{2} /\ t20{1} = t2_2{2} /\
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
    t00{1} = r0{2} /\ t10{1} = r1{2} /\ t20{1} = t2_4{2} /\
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
    t00{1} = r0{2} /\ t10{1} = r1{2} /\ t20{1} = r2{2} /\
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
    t00{1} = r0{2} /\ t10{1} = r1{2} /\ t20{1} = r2{2} /\ t30{1} = r3{2} /\
    t40{1} = t4_6{2} /\ t50{1} = t5_5{2} /\ t60{1} = t6_3{2} /\ t70{1} = t7_1{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 14 5 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = r0{2} /\ t11{1} = r1{2} /\ t21{1} = r2{2} /\ t31{1} = r3{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = r0_0{2} /\ t11{1} = r1_1{2} /\ t21{1} = r2_1{2} /\ t31{1} = r3_1{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = r0_1{2} /\ t11{1} = r1_3{2} /\ t21{1} = r2_3{2} /\ t31{1} = r3_3{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = r0_2{2} /\ t11{1} = r1_5{2} /\ t21{1} = r2_5{2} /\ t31{1} = r3_5{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t01{1} = t0_1{2} /\ t11{1} = t1_3{2} /\ t21{1} = t2_5{2} /\ t31{1} = t3_7{2} /\
    BArray32.get64d thi{2} 0 = thi{1}.[0] /\
    BArray32.get64d thi{2} 8 = thi{1}.[1] /\
    BArray32.get64d thi{2} 16 = thi{1}.[2] /\
    BArray32.get64d thi{2} 24 = thi{1}.[3]
  ); first by wp; skip => />.
  seq 51 51 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    BArray32.get64d sa_1{2} 0 = sa1{1}.[0] /\
    BArray32.get64d sa_1{2} 8 = sa1{1}.[1] /\
    BArray32.get64d sa_1{2} 16 = sa1{1}.[2] /\
    BArray32.get64d sa_1{2} 24 = sa1{1}.[3] /\
    BArray32.get64d sb_1{2} 0 = sb1{1}.[0] /\
    BArray32.get64d sb_1{2} 8 = sb1{1}.[1] /\
    BArray32.get64d sb_1{2} 16 = sb1{1}.[2] /\
    BArray32.get64d sb_1{2} 24 = sb1{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> ht0 ht1 ht2 ht3; rewrite /= ?ht0 ?ht1 ?ht2 ?ht3 //=.
  (* Pass 2: * R^2_N256 mod N_256 *)
  seq 30 18 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t02{1} = r0_3{2} /\ t12{1} = t1_7{2} /\ t22{1} = t2_9{2} /\
    t32{1} = t3_11{2} /\ t42{1} = t4_9{2} /\
    BArray32.get64d sa_1{2} 0 = sa1{1}.[0] /\
    BArray32.get64d sa_1{2} 8 = sa1{1}.[1] /\
    BArray32.get64d sa_1{2} 16 = sa1{1}.[2] /\
    BArray32.get64d sa_1{2} 24 = sa1{1}.[3] /\
    BArray32.get64d sb_1{2} 0 = sb1{1}.[0] /\
    BArray32.get64d sb_1{2} 8 = sb1{1}.[1] /\
    BArray32.get64d sb_1{2} 16 = sb1{1}.[2] /\
    BArray32.get64d sb_1{2} 24 = sb1{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t02{1} = r0_3{2} /\ t12{1} = r1_7{2} /\ t22{1} = t2_11{2} /\
    t32{1} = t3_13{2} /\ t42{1} = t4_11{2} /\ t52{1} = t5_9{2} /\
    BArray32.get64d sa_1{2} 0 = sa1{1}.[0] /\
    BArray32.get64d sa_1{2} 8 = sa1{1}.[1] /\
    BArray32.get64d sa_1{2} 16 = sa1{1}.[2] /\
    BArray32.get64d sa_1{2} 24 = sa1{1}.[3] /\
    BArray32.get64d sb_1{2} 0 = sb1{1}.[0] /\
    BArray32.get64d sb_1{2} 8 = sb1{1}.[1] /\
    BArray32.get64d sb_1{2} 16 = sb1{1}.[2] /\
    BArray32.get64d sb_1{2} 24 = sb1{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t02{1} = r0_3{2} /\ t12{1} = r1_7{2} /\ t22{1} = r2_7{2} /\
    t32{1} = t3_15{2} /\ t42{1} = t4_13{2} /\ t52{1} = t5_11{2} /\ t62{1} = t6_7{2} /\
    BArray32.get64d sa_1{2} 0 = sa1{1}.[0] /\
    BArray32.get64d sa_1{2} 8 = sa1{1}.[1] /\
    BArray32.get64d sa_1{2} 16 = sa1{1}.[2] /\
    BArray32.get64d sa_1{2} 24 = sa1{1}.[3] /\
    BArray32.get64d sb_1{2} 0 = sb1{1}.[0] /\
    BArray32.get64d sb_1{2} 8 = sb1{1}.[1] /\
    BArray32.get64d sb_1{2} 16 = sb1{1}.[2] /\
    BArray32.get64d sb_1{2} 24 = sb1{1}.[3]
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 35 23 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t02{1} = r0_3{2} /\ t12{1} = r1_7{2} /\ t22{1} = r2_7{2} /\ t32{1} = r3_7{2} /\
    t42{1} = t4_15{2} /\ t52{1} = t5_13{2} /\ t62{1} = t6_9{2} /\ t72{1} = t7_5{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3; rewrite /= ?ha0 ?ha1 ?ha2 ?ha3 ?hb0 ?hb1 ?hb2 ?hb3 //=.
  seq 14 5 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t03{1} = r0_3{2} /\ t13{1} = r1_7{2} /\ t23{1} = r2_7{2} /\ t33{1} = r3_7{2} /\
    BArray32.get64d thi_0{2} 0 = thi0{1}.[0] /\
    BArray32.get64d thi_0{2} 8 = thi0{1}.[1] /\
    BArray32.get64d thi_0{2} 16 = thi0{1}.[2] /\
    BArray32.get64d thi_0{2} 24 = thi0{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t03{1} = r0_4{2} /\ t13{1} = r1_9{2} /\ t23{1} = r2_9{2} /\ t33{1} = r3_9{2} /\
    BArray32.get64d thi_0{2} 0 = thi0{1}.[0] /\
    BArray32.get64d thi_0{2} 8 = thi0{1}.[1] /\
    BArray32.get64d thi_0{2} 16 = thi0{1}.[2] /\
    BArray32.get64d thi_0{2} 24 = thi0{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t03{1} = r0_5{2} /\ t13{1} = r1_11{2} /\ t23{1} = r2_11{2} /\ t33{1} = r3_11{2} /\
    BArray32.get64d thi_0{2} 0 = thi0{1}.[0] /\
    BArray32.get64d thi_0{2} 8 = thi0{1}.[1] /\
    BArray32.get64d thi_0{2} 16 = thi0{1}.[2] /\
    BArray32.get64d thi_0{2} 24 = thi0{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t03{1} = r0_6{2} /\ t13{1} = r1_13{2} /\ t23{1} = r2_13{2} /\ t33{1} = r3_13{2} /\
    BArray32.get64d thi_0{2} 0 = thi0{1}.[0] /\
    BArray32.get64d thi_0{2} 8 = thi0{1}.[1] /\
    BArray32.get64d thi_0{2} 16 = thi0{1}.[2] /\
    BArray32.get64d thi_0{2} 24 = thi0{1}.[3]
  ); first by wp; skip => />.
  seq 43 30 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\
    t03{1} = r1_15{2} /\ t13{1} = r2_15{2} /\ t23{1} = t2_12{2} /\ t33{1} = t3_16{2} /\
    BArray32.get64d thi_0{2} 0 = thi0{1}.[0] /\
    BArray32.get64d thi_0{2} 8 = thi0{1}.[1] /\
    BArray32.get64d thi_0{2} 16 = thi0{1}.[2] /\
    BArray32.get64d thi_0{2} 24 = thi0{1}.[3]
  ); first by wp; skip => />.
  by wp; skip => &1 &2 [#] -> -> -> -> -> -> ht0 ht1 ht2 ht3; rewrite /= ?ht0 ?ht1 ?ht2 ?ht3 //=.
qed.

lemma sfj_p256_fn_mul_low_spec (m0 : global_mem_t) (outp0 ap0 bp0 : W64.t) :
  valid_ptr32 outp0 => valid_ptr32 ap0 => valid_ptr32 bp0 =>
  load4_val m0 ap0 < N_256 => load4_val m0 bp0 < N_256 =>
  phoare [ P256_fn_mont_low.M.sfj_p256_fn_mul :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 /\ bp = bp0 ==>
    0 <= load4_val Glob.mem outp0 < N_256 /\
    load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_256 /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap hbp ha hb; bypr => &m; split; first by done.
  move=> [#] hm ho ha_eq hb_eq.
  have <- :
    Pr[P256_fn_mont.M.sfj_p256_fn_mul(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < N_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fn_mont_low.M.sfj_p256_fn_mul(outp{m}, ap{m}, bp{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < N_256 /\
       load4_val Glob.mem outp0 = (load4_val m0 ap0 * load4_val m0 bp0) %% N_256 /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fn_mul_low_equiv => //=.
  - by byphoare (sfj_p256_fn_mul_spec m0 outp0 ap0 bp0 hout hap hbp ha hb) => //=.
qed.
