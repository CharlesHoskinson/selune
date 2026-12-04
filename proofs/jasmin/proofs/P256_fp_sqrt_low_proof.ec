require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 BArray32.
require import Common LoweringCommon P256_fp_mont P256_fp_mont_low P256_fp_mont_proof P256_fp_sqrt_proof.

pred eq4_b32 (a : W64.t Array4.t) (b : BArray32.t) =
  BArray32.get64d b 0 = a.[0] /\
  BArray32.get64d b 8 = a.[1] /\
  BArray32.get64d b 16 = a.[2] /\
  BArray32.get64d b 24 = a.[3].

(* 1. Register-interface Montgomery multiplication lowering equivalence *)
lemma fp_mul_mont_reg_low_equiv :
  equiv [ P256_fp_mont.M.fp_mul_mont_reg ~ P256_fp_mont_low.M.fp_mul_mont_reg :
    ={a0, a1, a2, a3, b0, b1, b2, b3} ==> ={res}
  ].
proof.
  proc; inline *.
  seq 12 17 : (eq4_b32 sa0{1} sa_0{2} /\ eq4_b32 sb0{1} sb_0{2}); first by wp; skip => />.
  seq 30 18 : (
    eq4_b32 sa0{1} sa_0{2} /\ eq4_b32 sb0{1} sb_0{2} /\
    t00{1} = t0{2} /\ t10{1} = t1_0{2} /\ t20{1} = t2_0{2} /\
    t30{1} = t3_0{2} /\ t40{1} = t4_0{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 35 23 : (
    eq4_b32 sa0{1} sa_0{2} /\ eq4_b32 sb0{1} sb_0{2} /\
    t00{1} = t0{2} /\ t10{1} = t1_1{2} /\ t20{1} = t2_2{2} /\
    t30{1} = t3_2{2} /\ t40{1} = t4_2{2} /\ t50{1} = t5_1{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 35 23 : (
    eq4_b32 sa0{1} sa_0{2} /\ eq4_b32 sb0{1} sb_0{2} /\
    t00{1} = t0{2} /\ t10{1} = t1_1{2} /\ t20{1} = t2_3{2} /\
    t30{1} = t3_4{2} /\ t40{1} = t4_4{2} /\ t50{1} = t5_3{2} /\ t60{1} = t6_1{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 35 23 : (
    t00{1} = t0{2} /\ t10{1} = t1_1{2} /\ t20{1} = t2_3{2} /\ t30{1} = t3_5{2} /\
    t40{1} = t4_6{2} /\ t50{1} = t5_5{2} /\ t60{1} = t6_3{2} /\ t70{1} = t7_1{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 14 5 : (
    t01{1} = t0{2} /\ t11{1} = t1_1{2} /\ t21{1} = t2_3{2} /\ t31{1} = t3_5{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 22 14 : (
    p3{1} = b_15{2} /\
    t01{1} = r0{2} /\ t11{1} = r1{2} /\ t21{1} = r2{2} /\ t31{1} = r3{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    p3{1} = b_15{2} /\
    t01{1} = r0_0{2} /\ t11{1} = r1_0{2} /\ t21{1} = r2_0{2} /\ t31{1} = r3_0{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    p3{1} = b_15{2} /\
    t01{1} = r0_1{2} /\ t11{1} = r1_1{2} /\ t21{1} = r2_1{2} /\ t31{1} = r3_1{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    t01{1} = t0_0{2} /\ t11{1} = t1_2{2} /\ t21{1} = t2_4{2} /\ t31{1} = t3_6{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 16 : (
    d0{1} = d0{2} /\ d1{1} = d1{2} /\ d2{1} = d2{2} /\ d3{1} = d3{2} /\ d4{1} = d4{2} /\
    u0{1} = u0{2} /\ u1{1} = u1{2} /\ u2{1} = u2{2} /\ u3{1} = u3{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  by wp; skip => />.
qed.

(* 2. Register-interface Montgomery squaring lowering equivalence *)
lemma fp_sqr_mont_reg_low_equiv :
  equiv [ P256_fp_mont.M.fp_sqr_mont_reg ~ P256_fp_mont_low.M.fp_sqr_mont_reg :
    ={a0, a1, a2, a3} ==> ={res}
  ].
proof.
  proc; inline *.
  seq 6 9 : (eq4_b32 sa0{1} sa_0{2}); first by wp; skip => />.
  seq 23 14 : (
    eq4_b32 sa0{1} sa_0{2} /\
    t10{1} = t1{2} /\ t20{1} = t2_0{2} /\ t30{1} = t3_0{2} /\ t40{1} = t4_0{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 19 13 : (
    eq4_b32 sa0{1} sa_0{2} /\
    t10{1} = t1{2} /\ t20{1} = t2_0{2} /\ t30{1} = t3_1{2} /\ t40{1} = t4_2{2} /\ t50{1} = t5_1{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 19 16 : (
    eq4_b32 sa0{1} sa_0{2} /\
    t10{1} = t1_0{2} /\ t20{1} = t2_1{2} /\ t30{1} = t3_2{2} /\ t40{1} = t4_3{2} /\
    t50{1} = t5_3{2} /\ t60{1} = t6_1{2} /\ t70{1} = t7_0{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 32 20 : (
    t00{1} = r0{2} /\ t10{1} = r1{2} /\ t20{1} = r2{2} /\ t30{1} = r3{2} /\
    t40{1} = t4_4{2} /\ t50{1} = t5_4{2} /\ t60{1} = t6_2{2} /\ t70{1} = t7_1{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 14 5 : (
    t01{1} = r0{2} /\ t11{1} = r1{2} /\ t21{1} = r2{2} /\ t31{1} = r3{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 22 14 : (
    p3{1} = b_9{2} /\
    t01{1} = r0_0{2} /\ t11{1} = r1_0{2} /\ t21{1} = r2_0{2} /\ t31{1} = r3_0{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    p3{1} = b_9{2} /\
    t01{1} = r0_1{2} /\ t11{1} = r1_1{2} /\ t21{1} = r2_1{2} /\ t31{1} = r3_1{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    p3{1} = b_9{2} /\
    t01{1} = r0_2{2} /\ t11{1} = r1_2{2} /\ t21{1} = r2_2{2} /\ t31{1} = r3_2{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    t01{1} = t0{2} /\ t11{1} = t1_1{2} /\ t21{1} = t2_2{2} /\ t31{1} = t3_3{2} /\
    eq4_b32 thi{1} thi{2}
  ); first by wp; skip => />.
  seq 21 16 : (
    d0{1} = d0{2} /\ d1{1} = d1{2} /\ d2{1} = d2{2} /\ d3{1} = d3{2} /\ d4{1} = d4{2} /\
    u0{1} = t0_0{2} /\ u1{1} = t1_2{2} /\ u2{1} = t2_3{2} /\ u3{1} = t3_4{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  by wp; skip => />.
qed.

(* 3. Main P-256 Fp sqrt lowering equivalence *)
lemma sfj_p256_fp_sqrt_pub_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_sqrt_pub ~ P256_fp_mont_low.M.sfj_p256_fp_sqrt_pub :
    ={Glob.mem, outp, ap} ==> ={Glob.mem, res}
  ].
proof.
  proc.
  inline P256_fp_mont.M.fp_sqr_n_loop.
  inline P256_fp_mont.M.fp_red_step.
  inline P256_fp_mont.M.mulx_u64.
  inline P256_fp_mont.M.fp_sub_p_if_ge.
  seq 18 22 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf{2} /\ a0{1} = a0{2} /\ a1{1} = a1{2} /\ a2{1} = a2{2} /\ a3{1} = a3{2} /\ b0{1} = b0{2} /\ b1{1} = b1{2} /\ b2{1} = b2{2} /\ b3{1} = b3{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf{2} /\ a0{1} = a0_0{2} /\ a1{1} = a1_0{2} /\ a2{1} = a2_0{2} /\ a3{1} = a3_0{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 4 5 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf{2} /\ a0{1} = a0_0{2} /\ a1{1} = a1_0{2} /\ a2{1} = a2_0{2} /\ a3{1} = a3_0{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf{2} /\ a0{1} = a0_1{2} /\ a1{1} = a1_1{2} /\ a2{1} = a2_1{2} /\ a3{1} = a3_1{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf{2} /\ a0{1} = a0_1{2} /\ a1{1} = a1_1{2} /\ a2{1} = a2_1{2} /\ a3{1} = a3_1{2} /\ b0{1} = b0_0{2} /\ b1{1} = b1_0{2} /\ b2{1} = b2_0{2} /\ b3{1} = b3_0{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf{2} /\ a0{1} = a0_2{2} /\ a1{1} = a1_2{2} /\ a2{1} = a2_2{2} /\ a3{1} = a3_2{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 13 9 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx2{1} sx2{2} /\ msf0{1} = msf{2} /\ s_n{1} = s_n{2} /\ loop_c{1} = loop_c{2} /\ a00{1} = a0_2{2} /\ a10{1} = a1_2{2} /\ a20{1} = a2_2{2} /\ a30{1} = a3_2{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx2{1} sx2{2} /\ msf0{1} = msf{2} /\ s_n{1} = s_n{2} /\ loop_c{1} = loop_c{2} /\ a00{1} = a0_2{2} /\ a10{1} = a1_2{2} /\ a20{1} = a2_2{2} /\ a30{1} = a3_2{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx2{1} sx2{2} /\ msf0{1} = msf{2} /\ s_n{1} = s_n{2} /\ loop_c{1} = loop_c{2} /\ a00{1} = a0_2{2} /\ a10{1} = a1_2{2} /\ a20{1} = a2_2{2} /\ a30{1} = a3_2{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx2{1} sx2{2} /\ msf0{1} = msf{2} /\ s_n{1} = s_n{2} /\ a00{1} = a0_2{2} /\ a10{1} = a1_2{2} /\ a20{1} = a2_2{2} /\ a30{1} = a3_2{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx2{1} sx2{2} /\ msf0{1} = msf{2} /\ s_n{1} = s_n{2} /\ a00{1} = a0_2{2} /\ a10{1} = a1_2{2} /\ a20{1} = a2_2{2} /\ a30{1} = a3_2{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx2{1} sx2{2} /\ msf{1} = msf_0{2} /\ a0{1} = a0_2{2} /\ a1{1} = a1_2{2} /\ a2{1} = a2_2{2} /\ a3{1} = a3_2{2}); first by wp; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_0{2} /\ a0{1} = a0_2{2} /\ a1{1} = a1_2{2} /\ a2{1} = a2_2{2} /\ a3{1} = a3_2{2} /\ b0{1} = b0_1{2} /\ b1{1} = b1_1{2} /\ b2{1} = b2_1{2} /\ b3{1} = b3_1{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_0{2} /\ a0{1} = a0_3{2} /\ a1{1} = a1_3{2} /\ a2{1} = a2_3{2} /\ a3{1} = a3_3{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 13 9 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx4{1} sx4{2} /\ msf1{1} = msf_0{2} /\ s_n0{1} = s_n_0{2} /\ loop_c0{1} = loop_c_0{2} /\ a01{1} = a0_3{2} /\ a11{1} = a1_3{2} /\ a21{1} = a2_3{2} /\ a31{1} = a3_3{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx4{1} sx4{2} /\ msf1{1} = msf_0{2} /\ s_n0{1} = s_n_0{2} /\ loop_c0{1} = loop_c_0{2} /\ a01{1} = a0_3{2} /\ a11{1} = a1_3{2} /\ a21{1} = a2_3{2} /\ a31{1} = a3_3{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx4{1} sx4{2} /\ msf1{1} = msf_0{2} /\ s_n0{1} = s_n_0{2} /\ loop_c0{1} = loop_c_0{2} /\ a01{1} = a0_3{2} /\ a11{1} = a1_3{2} /\ a21{1} = a2_3{2} /\ a31{1} = a3_3{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx4{1} sx4{2} /\ msf1{1} = msf_0{2} /\ s_n0{1} = s_n_0{2} /\ a01{1} = a0_3{2} /\ a11{1} = a1_3{2} /\ a21{1} = a2_3{2} /\ a31{1} = a3_3{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx4{1} sx4{2} /\ msf1{1} = msf_0{2} /\ s_n0{1} = s_n_0{2} /\ a01{1} = a0_3{2} /\ a11{1} = a1_3{2} /\ a21{1} = a2_3{2} /\ a31{1} = a3_3{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx4{1} sx4{2} /\ msf{1} = msf_1{2} /\ a0{1} = a0_3{2} /\ a1{1} = a1_3{2} /\ a2{1} = a2_3{2} /\ a3{1} = a3_3{2}); first by wp; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_1{2} /\ a0{1} = a0_3{2} /\ a1{1} = a1_3{2} /\ a2{1} = a2_3{2} /\ a3{1} = a3_3{2} /\ b0{1} = b0_2{2} /\ b1{1} = b1_2{2} /\ b2{1} = b2_2{2} /\ b3{1} = b3_2{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_1{2} /\ a0{1} = a0_4{2} /\ a1{1} = a1_4{2} /\ a2{1} = a2_4{2} /\ a3{1} = a3_4{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 13 9 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx8{1} sx8{2} /\ msf2{1} = msf_1{2} /\ s_n1{1} = s_n_1{2} /\ loop_c1{1} = loop_c_1{2} /\ a02{1} = a0_4{2} /\ a12{1} = a1_4{2} /\ a22{1} = a2_4{2} /\ a32{1} = a3_4{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx8{1} sx8{2} /\ msf2{1} = msf_1{2} /\ s_n1{1} = s_n_1{2} /\ loop_c1{1} = loop_c_1{2} /\ a02{1} = a0_4{2} /\ a12{1} = a1_4{2} /\ a22{1} = a2_4{2} /\ a32{1} = a3_4{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx8{1} sx8{2} /\ msf2{1} = msf_1{2} /\ s_n1{1} = s_n_1{2} /\ loop_c1{1} = loop_c_1{2} /\ a02{1} = a0_4{2} /\ a12{1} = a1_4{2} /\ a22{1} = a2_4{2} /\ a32{1} = a3_4{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx8{1} sx8{2} /\ msf2{1} = msf_1{2} /\ s_n1{1} = s_n_1{2} /\ a02{1} = a0_4{2} /\ a12{1} = a1_4{2} /\ a22{1} = a2_4{2} /\ a32{1} = a3_4{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx8{1} sx8{2} /\ msf2{1} = msf_1{2} /\ s_n1{1} = s_n_1{2} /\ a02{1} = a0_4{2} /\ a12{1} = a1_4{2} /\ a22{1} = a2_4{2} /\ a32{1} = a3_4{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx8{1} sx8{2} /\ msf{1} = msf_2{2} /\ a0{1} = a0_4{2} /\ a1{1} = a1_4{2} /\ a2{1} = a2_4{2} /\ a3{1} = a3_4{2}); first by wp; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_2{2} /\ a0{1} = a0_4{2} /\ a1{1} = a1_4{2} /\ a2{1} = a2_4{2} /\ a3{1} = a3_4{2} /\ b0{1} = b0_3{2} /\ b1{1} = b1_3{2} /\ b2{1} = b2_3{2} /\ b3{1} = b3_3{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_2{2} /\ a0{1} = a0_5{2} /\ a1{1} = a1_5{2} /\ a2{1} = a2_5{2} /\ a3{1} = a3_5{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 13 9 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx16{1} sx16{2} /\ msf3{1} = msf_2{2} /\ s_n2{1} = s_n_2{2} /\ loop_c2{1} = loop_c_2{2} /\ a03{1} = a0_5{2} /\ a13{1} = a1_5{2} /\ a23{1} = a2_5{2} /\ a33{1} = a3_5{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx16{1} sx16{2} /\ msf3{1} = msf_2{2} /\ s_n2{1} = s_n_2{2} /\ loop_c2{1} = loop_c_2{2} /\ a03{1} = a0_5{2} /\ a13{1} = a1_5{2} /\ a23{1} = a2_5{2} /\ a33{1} = a3_5{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx16{1} sx16{2} /\ msf3{1} = msf_2{2} /\ s_n2{1} = s_n_2{2} /\ loop_c2{1} = loop_c_2{2} /\ a03{1} = a0_5{2} /\ a13{1} = a1_5{2} /\ a23{1} = a2_5{2} /\ a33{1} = a3_5{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx16{1} sx16{2} /\ msf3{1} = msf_2{2} /\ s_n2{1} = s_n_2{2} /\ a03{1} = a0_5{2} /\ a13{1} = a1_5{2} /\ a23{1} = a2_5{2} /\ a33{1} = a3_5{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx16{1} sx16{2} /\ msf3{1} = msf_2{2} /\ s_n2{1} = s_n_2{2} /\ a03{1} = a0_5{2} /\ a13{1} = a1_5{2} /\ a23{1} = a2_5{2} /\ a33{1} = a3_5{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sx16{1} sx16{2} /\ msf{1} = msf_3{2} /\ a0{1} = a0_5{2} /\ a1{1} = a1_5{2} /\ a2{1} = a2_5{2} /\ a3{1} = a3_5{2}); first by wp; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_3{2} /\ a0{1} = a0_5{2} /\ a1{1} = a1_5{2} /\ a2{1} = a2_5{2} /\ a3{1} = a3_5{2} /\ b0{1} = b0_4{2} /\ b1{1} = b1_4{2} /\ b2{1} = b2_4{2} /\ b3{1} = b3_4{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_3{2} /\ a0{1} = a0_6{2} /\ a1{1} = a1_6{2} /\ a2{1} = a2_6{2} /\ a3{1} = a3_6{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 9 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf4{1} = msf_3{2} /\ s_n3{1} = s_n_3{2} /\ loop_c3{1} = loop_c_3{2} /\ a04{1} = a0_6{2} /\ a14{1} = a1_6{2} /\ a24{1} = a2_6{2} /\ a34{1} = a3_6{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf4{1} = msf_3{2} /\ s_n3{1} = s_n_3{2} /\ loop_c3{1} = loop_c_3{2} /\ a04{1} = a0_6{2} /\ a14{1} = a1_6{2} /\ a24{1} = a2_6{2} /\ a34{1} = a3_6{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf4{1} = msf_3{2} /\ s_n3{1} = s_n_3{2} /\ loop_c3{1} = loop_c_3{2} /\ a04{1} = a0_6{2} /\ a14{1} = a1_6{2} /\ a24{1} = a2_6{2} /\ a34{1} = a3_6{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf4{1} = msf_3{2} /\ s_n3{1} = s_n_3{2} /\ a04{1} = a0_6{2} /\ a14{1} = a1_6{2} /\ a24{1} = a2_6{2} /\ a34{1} = a3_6{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf4{1} = msf_3{2} /\ s_n3{1} = s_n_3{2} /\ a04{1} = a0_6{2} /\ a14{1} = a1_6{2} /\ a24{1} = a2_6{2} /\ a34{1} = a3_6{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_4{2} /\ a0{1} = a0_6{2} /\ a1{1} = a1_6{2} /\ a2{1} = a2_6{2} /\ a3{1} = a3_6{2}); first by wp; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_4{2} /\ a0{1} = a0_6{2} /\ a1{1} = a1_6{2} /\ a2{1} = a2_6{2} /\ a3{1} = a3_6{2} /\ b0{1} = b0_5{2} /\ b1{1} = b1_5{2} /\ b2{1} = b2_5{2} /\ b3{1} = b3_5{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_4{2} /\ a0{1} = a0_7{2} /\ a1{1} = a1_7{2} /\ a2{1} = a2_7{2} /\ a3{1} = a3_7{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 9 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf5{1} = msf_4{2} /\ s_n4{1} = s_n_4{2} /\ loop_c4{1} = loop_c_4{2} /\ a05{1} = a0_7{2} /\ a15{1} = a1_7{2} /\ a25{1} = a2_7{2} /\ a35{1} = a3_7{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf5{1} = msf_4{2} /\ s_n4{1} = s_n_4{2} /\ loop_c4{1} = loop_c_4{2} /\ a05{1} = a0_7{2} /\ a15{1} = a1_7{2} /\ a25{1} = a2_7{2} /\ a35{1} = a3_7{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf5{1} = msf_4{2} /\ s_n4{1} = s_n_4{2} /\ loop_c4{1} = loop_c_4{2} /\ a05{1} = a0_7{2} /\ a15{1} = a1_7{2} /\ a25{1} = a2_7{2} /\ a35{1} = a3_7{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf5{1} = msf_4{2} /\ s_n4{1} = s_n_4{2} /\ a05{1} = a0_7{2} /\ a15{1} = a1_7{2} /\ a25{1} = a2_7{2} /\ a35{1} = a3_7{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf5{1} = msf_4{2} /\ s_n4{1} = s_n_4{2} /\ a05{1} = a0_7{2} /\ a15{1} = a1_7{2} /\ a25{1} = a2_7{2} /\ a35{1} = a3_7{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_5{2} /\ a0{1} = a0_7{2} /\ a1{1} = a1_7{2} /\ a2{1} = a2_7{2} /\ a3{1} = a3_7{2}); first by wp; skip => />.
  seq 4 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_5{2} /\ a0{1} = a0_7{2} /\ a1{1} = a1_7{2} /\ a2{1} = a2_7{2} /\ a3{1} = a3_7{2} /\ b0{1} = b0_6{2} /\ b1{1} = b1_6{2} /\ b2{1} = b2_6{2} /\ b3{1} = b3_6{2}).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 //=.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_5{2} /\ a0{1} = a0_8{2} /\ a1{1} = a1_8{2} /\ a2{1} = a2_8{2} /\ a3{1} = a3_8{2}); first by call fp_mul_mont_reg_low_equiv; skip => />.
  seq 9 4 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf6{1} = msf_5{2} /\ s_n5{1} = s_n_5{2} /\ loop_c5{1} = loop_c_5{2} /\ a06{1} = a0_8{2} /\ a16{1} = a1_8{2} /\ a26{1} = a2_8{2} /\ a36{1} = a3_8{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf6{1} = msf_5{2} /\ s_n5{1} = s_n_5{2} /\ loop_c5{1} = loop_c_5{2} /\ a06{1} = a0_8{2} /\ a16{1} = a1_8{2} /\ a26{1} = a2_8{2} /\ a36{1} = a3_8{2}).
    while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf6{1} = msf_5{2} /\ s_n5{1} = s_n_5{2} /\ loop_c5{1} = loop_c_5{2} /\ a06{1} = a0_8{2} /\ a16{1} = a1_8{2} /\ a26{1} = a2_8{2} /\ a36{1} = a3_8{2}).
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf6{1} = msf_5{2} /\ s_n5{1} = s_n_5{2} /\ a06{1} = a0_8{2} /\ a16{1} = a1_8{2} /\ a26{1} = a2_8{2} /\ a36{1} = a3_8{2}); first by wp; skip => />.
      seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf6{1} = msf_5{2} /\ s_n5{1} = s_n_5{2} /\ a06{1} = a0_8{2} /\ a16{1} = a1_8{2} /\ a26{1} = a2_8{2} /\ a36{1} = a3_8{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
      by wp; skip => />.
    by skip => />.
  seq 2 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ msf{1} = msf_6{2} /\ a0{1} = a0_8{2} /\ a1{1} = a1_8{2} /\ a2{1} = a2_8{2} /\ a3{1} = a3_8{2}); first by wp; skip => />.
  seq 4 5 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sy{1} sy{2} /\ msf{1} = msf_6{2} /\ a0{1} = a0_8{2} /\ a1{1} = a1_8{2} /\ a2{1} = a2_8{2} /\ a3{1} = a3_8{2}); first by wp; skip => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ eq4_b32 sam{1} sam{2} /\ eq4_b32 sy{1} sy{2} /\ msf{1} = msf_6{2} /\ a0{1} = a0_9{2} /\ a1{1} = a1_9{2} /\ a2{1} = a2_9{2} /\ a3{1} = a3_9{2}); first by call fp_sqr_mont_reg_low_equiv; skip => />.
  seq 25 26 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_6{2} /\
    ok{1} = ok_0{2} /\ mask{1} = mask_0{2} /\ p3{1} = b{2} /\
    a0{1} = r0{2} /\ a1{1} = r1{2} /\ a2{1} = r2{2} /\ a3{1} = r3{2}
  ).
    by wp; skip => &1 &2; rewrite /= /eq4_b32 => /> h0_0 h0_1 h0_2 h0_3 h1_0 h1_1 h1_2 h1_3; rewrite ?h0_0 ?h0_1 ?h0_2 ?h0_3 ?h1_0 ?h1_1 ?h1_2 ?h1_3 //=.
  seq 21 12 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_6{2} /\
    ok{1} = ok_0{2} /\ mask{1} = mask_0{2} /\ p3{1} = b{2} /\
    a0{1} = r0_0{2} /\ a1{1} = r1_0{2} /\ a2{1} = a2_11{2} /\ a3{1} = a3_11{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_6{2} /\
    ok{1} = ok_0{2} /\ mask{1} = mask_0{2} /\ p3{1} = b{2} /\
    a0{1} = r0_1{2} /\ a1{1} = r1_1{2} /\ a2{1} = r2_0{2} /\ a3{1} = r3_0{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_6{2} /\
    ok{1} = ok_0{2} /\ mask{1} = mask_0{2} /\ p3{1} = b{2} /\
    a0{1} = r0_2{2} /\ a1{1} = r1_2{2} /\ a2{1} = r2_1{2} /\ a3{1} = r3_1{2}
  ); first by wp; skip => />.
  seq 21 12 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_6{2} /\
    ok{1} = ok_0{2} /\ mask{1} = mask_0{2} /\
    a0{1} = u0{2} /\ a1{1} = u1{2} /\ a2{1} = u2{2} /\ a3{1} = u3{2}
  ); first by wp; skip => />.
  seq 26 22 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_6{2} /\
    ok{1} = ok_0{2} /\ mask{1} = mask_0{2} /\
    a0{1} = a0_11{2} /\ a1{1} = a1_11{2} /\ a2{1} = a2_12{2} /\ a3{1} = a3_12{2}
  ); first by wp; skip => />.
  by wp; skip => />.
qed.

(* 4. Lowered P-256 Fp square-root specification via lowering equivalence *)
lemma sfj_p256_fp_sqrt_pub_low_spec (m0 : global_mem_t) (outp0 ap0 : W64.t) :
  valid_ptr32 outp0 =>
  valid_ptr32 ap0 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_sqrt_pub :
    Glob.mem = m0 /\ outp = outp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem outp0 < P_256 /\
    (res = W64.one \/ res = W64.zero) /\
    (res = W64.one <=> exists y, (y * y) %% P_256 = load4_val m0 ap0 %% P_256) /\
    (res = W64.one => (load4_val Glob.mem outp0 * load4_val Glob.mem outp0) %% P_256 = load4_val m0 ap0 %% P_256) /\
    (res = W64.zero => load4_val Glob.mem outp0 = 0) /\
    forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hout hap; bypr => &m; split; first by done.
  move=> [#] hm ho ha.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_sqrt_pub(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       (res = W64.one \/ res = W64.zero) /\
       (res = W64.one <=> exists y, (y * y) %% P_256 = load4_val m0 ap0 %% P_256) /\
       (res = W64.one => (load4_val Glob.mem outp0 * load4_val Glob.mem outp0) %% P_256 = load4_val m0 ap0 %% P_256) /\
       (res = W64.zero => load4_val Glob.mem outp0 = 0) /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_sqrt_pub(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem outp0 < P_256 /\
       (res = W64.one \/ res = W64.zero) /\
       (res = W64.one <=> exists y, (y * y) %% P_256 = load4_val m0 ap0 %% P_256) /\
       (res = W64.one => (load4_val Glob.mem outp0 * load4_val Glob.mem outp0) %% P_256 = load4_val m0 ap0 %% P_256) /\
       (res = W64.zero => load4_val Glob.mem outp0 = 0) /\
       forall j, !(W64.to_uint outp0 <= j < W64.to_uint outp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_sqrt_pub_low_equiv => //=.
  - by byphoare (sfj_p256_fp_sqrt_pub_spec m0 outp0 ap0 hout hap) => //=.
qed.
