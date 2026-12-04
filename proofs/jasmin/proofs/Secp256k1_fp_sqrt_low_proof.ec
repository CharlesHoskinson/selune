require import AllCore IntDiv.
from Jasmin require import JModel_x86.
require import Array4 Array8 BArray32 Common LoweringCommon Secp256k1_fp Secp256k1_fp_low.
require import Secp256k1_fp_proof Secp256k1_fp_sqrt_proof.

pred eq4_b32 (a : W64.t Array4.t) (b : BArray32.t) =
  BArray32.get64 b 0 = a.[0] /\
  BArray32.get64 b 1 = a.[1] /\
  BArray32.get64 b 2 = a.[2] /\
  BArray32.get64 b 3 = a.[3].

lemma sfj_k1_fp_sqrt_pub_low_equiv :
  equiv [
    Secp256k1_fp.M.sfj_k1_fp_sqrt_pub ~ Secp256k1_fp_low.M.sfj_k1_fp_sqrt_pub :
    ={Glob.mem, rp, ap} ==> ={Glob.mem, res}
  ].
proof.
proc.
(* Block 0: INIT *)
seq 17 44 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    t{1}.[0] = a_0_0{2} /\
    t{1}.[1] = a_1_0{2} /\
    t{1}.[2] = a_2_0{2} /\
    t{1}.[3] = a_3_0{2}
); first by inline *; auto => /> *.

(* Block 1: COPY s_a *)
seq 2 5 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    t{1}.[0] = a_0_0{2} /\
    t{1}.[1] = a_1_0{2} /\
    t{1}.[2] = a_2_0{2} /\
    t{1}.[3] = a_3_0{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 2: SQR *)
seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    t{1}.[0] = a_0_2{2} /\
    t{1}.[1] = a_1_2{2} /\
    t{1}.[2] = a_2_2{2} /\
    t{1}.[3] = a_3_2{2}
).
  inline *.
  seq 39 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a0{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\ zero{1} = zero_0{2} /\ r{1}.[1] = r_1{2} /\ r{1}.[2] = r_2_0{2} /\ r{1}.[3] = r_3_0{2} /\ r{1}.[4] = r_4_0{2}
  ); first by wp; skip => />.
  seq 28 12 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a0{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\ r{1}.[1] = r_1{2} /\ r{1}.[2] = r_2_0{2} /\ r{1}.[3] = r_3_1{2} /\ r{1}.[4] = r_4_2{2} /\ r{1}.[5] = r_5_1{2}
  ); first by wp; skip => />.
  seq 14 7 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a0{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\ r{1}.[1] = r_1{2} /\ r{1}.[2] = r_2_0{2} /\ r{1}.[3] = r_3_1{2} /\ r{1}.[4] = r_4_2{2} /\ r{1}.[5] = r_5_2{2} /\ r{1}.[6] = r_6_0{2}
  ); first by wp; skip => />.
  seq 23 9 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a0{1} = x{2} /\ a1{1} = x_0{2} /\ a2{1} = x_1{2} /\ a3{1} = x_2{2} /\ cf{1} = cf_12{2} /\ zero{1} = zero_2{2} /\ r{1}.[1] = r_1_0{2} /\ r{1}.[2] = r_2_1{2} /\ r{1}.[3] = r_3_2{2} /\ r{1}.[4] = r_4_3{2} /\ r{1}.[5] = r_5_3{2} /\ r{1}.[6] = r_6_1{2} /\ r{1}.[7] = r_7_0{2}
  ); first by wp; skip => />.
  seq 47 19 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    r{1}.[0] = r_0{2} /\ r{1}.[1] = r_1_1{2} /\ r{1}.[2] = r_2_2{2} /\ r{1}.[3] = r_3_3{2} /\ r{1}.[4] = r_4_4{2} /\ r{1}.[5] = r_5_4{2} /\ r{1}.[6] = r_6_2{2} /\ r{1}.[7] = r_7_1{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    m0{1} = m_rdx_6{2} /\ zero0{1} = zero_3{2} /\ r00{1} = r0_0{2} /\ r1{1} = r1_1{2} /\ r2{1} = r2_1{2} /\ r3{1} = r3_1{2} /\ r4{1} = x_7{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a4{1}.[0] = a_0_1{2} /\ a4{1}.[1] = a_1_1{2} /\ a4{1}.[2] = a_2_1{2} /\ a4{1}.[3] = a_3_1{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 3: MUL s_a *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    t{1}.[0] = a_0_4{2} /\
    t{1}.[1] = a_1_4{2} /\
    t{1}.[2] = a_2_4{2} /\
    t{1}.[3] = a_3_4{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a1{1} = a1{2} /\ a2{1} = a2{2} /\ a3{1} = a3{2} /\ b{1} = s_a{1} /\ b{2} = s_a{2} /\ r{1}.[0] = r_0_0{2} /\ r{1}.[1] = r_1_3{2} /\ r{1}.[2] = r_2_4{2} /\ r{1}.[3] = r_3_5{2} /\ r{1}.[4] = r_4_6{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a2{1} = a2{2} /\ a3{1} = a3{2} /\ b{1} = s_a{1} /\ b{2} = s_a{2} /\ r{1}.[0] = r_0_0{2} /\ r{1}.[1] = r_1_4{2} /\ r{1}.[2] = r_2_6{2} /\ r{1}.[3] = r_3_7{2} /\ r{1}.[4] = r_4_8{2} /\ r{1}.[5] = r_5_7{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a3{1} = a3{2} /\ b{1} = s_a{1} /\ b{2} = s_a{2} /\ r{1}.[0] = r_0_0{2} /\ r{1}.[1] = r_1_4{2} /\ r{1}.[2] = r_2_7{2} /\ r{1}.[3] = r_3_9{2} /\ r{1}.[4] = r_4_10{2} /\ r{1}.[5] = r_5_9{2} /\ r{1}.[6] = r_6_5{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    r{1}.[0] = r_0_0{2} /\ r{1}.[1] = r_1_4{2} /\ r{1}.[2] = r_2_7{2} /\ r{1}.[3] = r_3_10{2} /\ r{1}.[4] = r_4_12{2} /\ r{1}.[5] = r_5_11{2} /\ r{1}.[6] = r_6_7{2} /\ r{1}.[7] = r_7_4{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    m0{1} = m_rdx_11{2} /\ zero0{1} = zero_10{2} /\
    r00{1} = r0_4{2} /\ r1{1} = r1_6{2} /\ r2{1} = r2_5{2} /\
    r3{1} = r3_5{2} /\ r4{1} = x_28{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\
    a4{1}.[0] = a_0_3{2} /\ a4{1}.[1] = a_1_3{2} /\
    a4{1}.[2] = a_2_3{2} /\ a4{1}.[3] = a_3_3{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 4: COPY s_x2 *)
seq 2 5 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    t{1}.[0] = a_0_4{2} /\
    t{1}.[1] = a_1_4{2} /\
    t{1}.[2] = a_2_4{2} /\
    t{1}.[3] = a_3_4{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 5: SQR *)
seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    t{1}.[0] = a_0_6{2} /\
    t{1}.[1] = a_1_6{2} /\
    t{1}.[2] = a_2_6{2} /\
    t{1}.[3] = a_3_6{2}
).
  inline *.
  seq 39 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a0{1} = a0_0{2} /\ a1{1} = x_29{2} /\ a2{1} = x_30{2} /\ a3{1} = x_31{2} /\ zero{1} = zero_13{2} /\ r{1}.[1] = r_1_5{2} /\ r{1}.[2] = r_2_9{2} /\ r{1}.[3] = r_3_12{2} /\ r{1}.[4] = r_4_14{2}
  ); first by wp; skip => />.
  seq 28 12 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a0{1} = a0_0{2} /\ a1{1} = x_29{2} /\ a2{1} = x_30{2} /\ a3{1} = x_31{2} /\ r{1}.[1] = r_1_5{2} /\ r{1}.[2] = r_2_9{2} /\ r{1}.[3] = r_3_13{2} /\ r{1}.[4] = r_4_16{2} /\ r{1}.[5] = r_5_14{2}
  ); first by wp; skip => />.
  seq 14 7 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a0{1} = a0_0{2} /\ a1{1} = x_29{2} /\ a2{1} = x_30{2} /\ a3{1} = x_31{2} /\ r{1}.[1] = r_1_5{2} /\ r{1}.[2] = r_2_9{2} /\ r{1}.[3] = r_3_13{2} /\ r{1}.[4] = r_4_16{2} /\ r{1}.[5] = r_5_15{2} /\ r{1}.[6] = r_6_9{2}
  ); first by wp; skip => />.
  seq 23 9 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a0{1} = a0_0{2} /\ a1{1} = x_29{2} /\ a2{1} = x_30{2} /\ a3{1} = x_31{2} /\ cf{1} = cf_78{2} /\ zero{1} = zero_15{2} /\ r{1}.[1] = r_1_6{2} /\ r{1}.[2] = r_2_10{2} /\ r{1}.[3] = r_3_14{2} /\ r{1}.[4] = r_4_17{2} /\ r{1}.[5] = r_5_16{2} /\ r{1}.[6] = r_6_10{2} /\ r{1}.[7] = r_7_6{2}
  ); first by wp; skip => />.
  seq 47 19 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    r{1}.[0] = r_0_1{2} /\ r{1}.[1] = r_1_7{2} /\ r{1}.[2] = r_2_11{2} /\ r{1}.[3] = r_3_15{2} /\ r{1}.[4] = r_4_18{2} /\ r{1}.[5] = r_5_17{2} /\ r{1}.[6] = r_6_11{2} /\ r{1}.[7] = r_7_7{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    m0{1} = m_rdx_19{2} /\ zero0{1} = zero_16{2} /\ r00{1} = r0_8{2} /\ r1{1} = r1_11{2} /\ r2{1} = r2_9{2} /\ r3{1} = r3_9{2} /\ r4{1} = x_36{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a4{1}.[0] = a_0_5{2} /\ a4{1}.[1] = a_1_5{2} /\ a4{1}.[2] = a_2_5{2} /\ a4{1}.[3] = a_3_5{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 6: MUL s_a *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    t{1}.[0] = a_0_9{2} /\
    t{1}.[1] = a_1_9{2} /\
    t{1}.[2] = a_2_9{2} /\
    t{1}.[3] = a_3_9{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a1{1} = a1_0{2} /\ a2{1} = a2_0{2} /\ a3{1} = a3_0{2} /\ b{1} = s_a{1} /\ b_0{2} = s_a{2} /\ r{1}.[0] = r_0_2{2} /\ r{1}.[1] = r_1_9{2} /\ r{1}.[2] = r_2_13{2} /\ r{1}.[3] = r_3_17{2} /\ r{1}.[4] = r_4_20{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a h_s_x2 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a2{1} = a2_0{2} /\ a3{1} = a3_0{2} /\ b{1} = s_a{1} /\ b_0{2} = s_a{2} /\ r{1}.[0] = r_0_2{2} /\ r{1}.[1] = r_1_10{2} /\ r{1}.[2] = r_2_15{2} /\ r{1}.[3] = r_3_19{2} /\ r{1}.[4] = r_4_22{2} /\ r{1}.[5] = r_5_20{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a h_s_x2 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a3{1} = a3_0{2} /\ b{1} = s_a{1} /\ b_0{2} = s_a{2} /\ r{1}.[0] = r_0_2{2} /\ r{1}.[1] = r_1_10{2} /\ r{1}.[2] = r_2_16{2} /\ r{1}.[3] = r_3_21{2} /\ r{1}.[4] = r_4_24{2} /\ r{1}.[5] = r_5_22{2} /\ r{1}.[6] = r_6_14{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a h_s_x2 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    r{1}.[0] = r_0_2{2} /\ r{1}.[1] = r_1_10{2} /\ r{1}.[2] = r_2_16{2} /\ r{1}.[3] = r_3_22{2} /\ r{1}.[4] = r_4_26{2} /\ r{1}.[5] = r_5_24{2} /\ r{1}.[6] = r_6_16{2} /\ r{1}.[7] = r_7_10{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_a.
    by move: hm hrp hmsf h_s_a h_s_x2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    m0{1} = m_rdx_24{2} /\ zero0{1} = zero_23{2} /\
    r00{1} = r0_12{2} /\ r1{1} = r1_16{2} /\ r2{1} = r2_13{2} /\
    r3{1} = r3_13{2} /\ r4{1} = x_57{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\
    a4{1}.[0] = a_0_7{2} /\ a4{1}.[1] = a_1_7{2} /\
    a4{1}.[2] = a_2_7{2} /\ a4{1}.[3] = a_3_7{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 7: COPY s_x3 *)
seq 2 5 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_9{2} /\
    t{1}.[1] = a_1_9{2} /\
    t{1}.[2] = a_2_9{2} /\
    t{1}.[3] = a_3_9{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 8: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_9{2} /\
    t{1}.[1] = a_1_9{2} /\
    t{1}.[2] = a_2_9{2} /\
    t{1}.[3] = a_3_9{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ zero{1} = zero_26{2} /\ r{1}.[1] = r_1_11{2} /\ r{1}.[2] = r_2_18{2} /\ r{1}.[3] = r_3_24{2} /\ r{1}.[4] = r_4_28{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ r{1}.[1] = r_1_11{2} /\ r{1}.[2] = r_2_18{2} /\ r{1}.[3] = r_3_25{2} /\ r{1}.[4] = r_4_30{2} /\ r{1}.[5] = r_5_27{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ r{1}.[1] = r_1_11{2} /\ r{1}.[2] = r_2_18{2} /\ r{1}.[3] = r_3_25{2} /\ r{1}.[4] = r_4_30{2} /\ r{1}.[5] = r_5_28{2} /\ r{1}.[6] = r_6_18{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ cf{1} = cf_144{2} /\ zero{1} = zero_28{2} /\ r{1}.[1] = r_1_12{2} /\ r{1}.[2] = r_2_19{2} /\ r{1}.[3] = r_3_26{2} /\ r{1}.[4] = r_4_31{2} /\ r{1}.[5] = r_5_29{2} /\ r{1}.[6] = r_6_19{2} /\ r{1}.[7] = r_7_12{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      r{1}.[0] = r_0_3{2} /\ r{1}.[1] = r_1_13{2} /\ r{1}.[2] = r_2_20{2} /\ r{1}.[3] = r_3_27{2} /\ r{1}.[4] = r_4_32{2} /\ r{1}.[5] = r_5_30{2} /\ r{1}.[6] = r_6_20{2} /\ r{1}.[7] = r_7_13{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      m0{1} = m_rdx_32{2} /\ zero0{1} = zero_29{2} /\ r00{1} = r0_16{2} /\ r1{1} = r1_21{2} /\ r2{1} = r2_17{2} /\ r3{1} = r3_17{2} /\ r4{1} = x_66{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
      a4{1}.[0] = a_0_8{2} /\ a4{1}.[1] = a_1_8{2} /\ a4{1}.[2] = a_2_8{2} /\ a4{1}.[3] = a_3_8{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2} /\
    cont{1} = cont{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2} /\
    cont{1} = cont{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2} /\
    cont{1} = cont{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2} /\
    cont{1} = cont{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_9{2} /\
    a{1}.[1] = a_1_9{2} /\
    a{1}.[2] = a_2_9{2} /\
    a{1}.[3] = a_3_9{2} /\
    s_n{1} = s_n{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ zero{1} = zero_26{2} /\ r{1}.[1] = r_1_11{2} /\ r{1}.[2] = r_2_18{2} /\ r{1}.[3] = r_3_24{2} /\ r{1}.[4] = r_4_28{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ r{1}.[1] = r_1_11{2} /\ r{1}.[2] = r_2_18{2} /\ r{1}.[3] = r_3_25{2} /\ r{1}.[4] = r_4_30{2} /\ r{1}.[5] = r_5_27{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ r{1}.[1] = r_1_11{2} /\ r{1}.[2] = r_2_18{2} /\ r{1}.[3] = r_3_25{2} /\ r{1}.[4] = r_4_30{2} /\ r{1}.[5] = r_5_28{2} /\ r{1}.[6] = r_6_18{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          a00{1} = x_58{2} /\ a1{1} = x_59{2} /\ a2{1} = x_60{2} /\ a3{1} = x_61{2} /\ cf{1} = cf_144{2} /\ zero{1} = zero_28{2} /\ r{1}.[1] = r_1_12{2} /\ r{1}.[2] = r_2_19{2} /\ r{1}.[3] = r_3_26{2} /\ r{1}.[4] = r_4_31{2} /\ r{1}.[5] = r_5_29{2} /\ r{1}.[6] = r_6_19{2} /\ r{1}.[7] = r_7_12{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          r{1}.[0] = r_0_3{2} /\ r{1}.[1] = r_1_13{2} /\ r{1}.[2] = r_2_20{2} /\ r{1}.[3] = r_3_27{2} /\ r{1}.[4] = r_4_32{2} /\ r{1}.[5] = r_5_30{2} /\ r{1}.[6] = r_6_20{2} /\ r{1}.[7] = r_7_13{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          m0{1} = m_rdx_32{2} /\ zero0{1} = zero_29{2} /\ r00{1} = r0_16{2} /\ r1{1} = r1_21{2} /\ r2{1} = r2_17{2} /\ r3{1} = r3_17{2} /\ r4{1} = x_66{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n{2} /\
          a4{1}.[0] = a_0_8{2} /\ a4{1}.[1] = a_1_8{2} /\ a4{1}.[2] = a_2_8{2} /\ a4{1}.[3] = a_3_8{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 9: MUL s_x3 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_12{2} /\
    t{1}.[1] = a_1_12{2} /\
    t{1}.[2] = a_2_12{2} /\
    t{1}.[3] = a_3_12{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a1{1} = a1_1{2} /\ a2{1} = a2_1{2} /\ a3{1} = a3_1{2} /\ b{1} = s_x3{1} /\ b_1{2} = s_x3{2} /\ r{1}.[0] = r_0_4{2} /\ r{1}.[1] = r_1_15{2} /\ r{1}.[2] = r_2_22{2} /\ r{1}.[3] = r_3_29{2} /\ r{1}.[4] = r_4_34{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a2{1} = a2_1{2} /\ a3{1} = a3_1{2} /\ b{1} = s_x3{1} /\ b_1{2} = s_x3{2} /\ r{1}.[0] = r_0_4{2} /\ r{1}.[1] = r_1_16{2} /\ r{1}.[2] = r_2_24{2} /\ r{1}.[3] = r_3_31{2} /\ r{1}.[4] = r_4_36{2} /\ r{1}.[5] = r_5_33{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a3{1} = a3_1{2} /\ b{1} = s_x3{1} /\ b_1{2} = s_x3{2} /\ r{1}.[0] = r_0_4{2} /\ r{1}.[1] = r_1_16{2} /\ r{1}.[2] = r_2_25{2} /\ r{1}.[3] = r_3_33{2} /\ r{1}.[4] = r_4_38{2} /\ r{1}.[5] = r_5_35{2} /\ r{1}.[6] = r_6_23{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    r{1}.[0] = r_0_4{2} /\ r{1}.[1] = r_1_16{2} /\ r{1}.[2] = r_2_25{2} /\ r{1}.[3] = r_3_34{2} /\ r{1}.[4] = r_4_40{2} /\ r{1}.[5] = r_5_37{2} /\ r{1}.[6] = r_6_25{2} /\ r{1}.[7] = r_7_16{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    m0{1} = m_rdx_37{2} /\ zero0{1} = zero_36{2} /\
    r00{1} = r0_20{2} /\ r1{1} = r1_26{2} /\ r2{1} = r2_21{2} /\
    r3{1} = r3_21{2} /\ r4{1} = x_87{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a4{1}.[0] = a_0_10{2} /\ a4{1}.[1] = a_1_10{2} /\
    a4{1}.[2] = a_2_10{2} /\ a4{1}.[3] = a_3_10{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 10: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_12{2} /\
    t{1}.[1] = a_1_12{2} /\
    t{1}.[2] = a_2_12{2} /\
    t{1}.[3] = a_3_12{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ zero{1} = zero_39{2} /\ r{1}.[1] = r_1_17{2} /\ r{1}.[2] = r_2_27{2} /\ r{1}.[3] = r_3_36{2} /\ r{1}.[4] = r_4_42{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ r{1}.[1] = r_1_17{2} /\ r{1}.[2] = r_2_27{2} /\ r{1}.[3] = r_3_37{2} /\ r{1}.[4] = r_4_44{2} /\ r{1}.[5] = r_5_40{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ r{1}.[1] = r_1_17{2} /\ r{1}.[2] = r_2_27{2} /\ r{1}.[3] = r_3_37{2} /\ r{1}.[4] = r_4_44{2} /\ r{1}.[5] = r_5_41{2} /\ r{1}.[6] = r_6_27{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ cf{1} = cf_210{2} /\ zero{1} = zero_41{2} /\ r{1}.[1] = r_1_18{2} /\ r{1}.[2] = r_2_28{2} /\ r{1}.[3] = r_3_38{2} /\ r{1}.[4] = r_4_45{2} /\ r{1}.[5] = r_5_42{2} /\ r{1}.[6] = r_6_28{2} /\ r{1}.[7] = r_7_18{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      r{1}.[0] = r_0_5{2} /\ r{1}.[1] = r_1_19{2} /\ r{1}.[2] = r_2_29{2} /\ r{1}.[3] = r_3_39{2} /\ r{1}.[4] = r_4_46{2} /\ r{1}.[5] = r_5_43{2} /\ r{1}.[6] = r_6_29{2} /\ r{1}.[7] = r_7_19{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      m0{1} = m_rdx_45{2} /\ zero0{1} = zero_42{2} /\ r00{1} = r0_24{2} /\ r1{1} = r1_31{2} /\ r2{1} = r2_25{2} /\ r3{1} = r3_25{2} /\ r4{1} = x_96{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
      a4{1}.[0] = a_0_11{2} /\ a4{1}.[1] = a_1_11{2} /\ a4{1}.[2] = a_2_11{2} /\ a4{1}.[3] = a_3_11{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2} /\
    cont{1} = cont_0{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2} /\
    cont{1} = cont_0{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2} /\
    cont{1} = cont_0{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2} /\
    cont{1} = cont_0{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_12{2} /\
    a{1}.[1] = a_1_12{2} /\
    a{1}.[2] = a_2_12{2} /\
    a{1}.[3] = a_3_12{2} /\
    s_n{1} = s_n_0{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ zero{1} = zero_39{2} /\ r{1}.[1] = r_1_17{2} /\ r{1}.[2] = r_2_27{2} /\ r{1}.[3] = r_3_36{2} /\ r{1}.[4] = r_4_42{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ r{1}.[1] = r_1_17{2} /\ r{1}.[2] = r_2_27{2} /\ r{1}.[3] = r_3_37{2} /\ r{1}.[4] = r_4_44{2} /\ r{1}.[5] = r_5_40{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ r{1}.[1] = r_1_17{2} /\ r{1}.[2] = r_2_27{2} /\ r{1}.[3] = r_3_37{2} /\ r{1}.[4] = r_4_44{2} /\ r{1}.[5] = r_5_41{2} /\ r{1}.[6] = r_6_27{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          a00{1} = x_88{2} /\ a1{1} = x_89{2} /\ a2{1} = x_90{2} /\ a3{1} = x_91{2} /\ cf{1} = cf_210{2} /\ zero{1} = zero_41{2} /\ r{1}.[1] = r_1_18{2} /\ r{1}.[2] = r_2_28{2} /\ r{1}.[3] = r_3_38{2} /\ r{1}.[4] = r_4_45{2} /\ r{1}.[5] = r_5_42{2} /\ r{1}.[6] = r_6_28{2} /\ r{1}.[7] = r_7_18{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          r{1}.[0] = r_0_5{2} /\ r{1}.[1] = r_1_19{2} /\ r{1}.[2] = r_2_29{2} /\ r{1}.[3] = r_3_39{2} /\ r{1}.[4] = r_4_46{2} /\ r{1}.[5] = r_5_43{2} /\ r{1}.[6] = r_6_29{2} /\ r{1}.[7] = r_7_19{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          m0{1} = m_rdx_45{2} /\ zero0{1} = zero_42{2} /\ r00{1} = r0_24{2} /\ r1{1} = r1_31{2} /\ r2{1} = r2_25{2} /\ r3{1} = r3_25{2} /\ r4{1} = x_96{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_0{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_0{2} /\
          a4{1}.[0] = a_0_11{2} /\ a4{1}.[1] = a_1_11{2} /\ a4{1}.[2] = a_2_11{2} /\ a4{1}.[3] = a_3_11{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 11: MUL s_x3 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_15{2} /\
    t{1}.[1] = a_1_15{2} /\
    t{1}.[2] = a_2_15{2} /\
    t{1}.[3] = a_3_15{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a1{1} = a1_2{2} /\ a2{1} = a2_2{2} /\ a3{1} = a3_2{2} /\ b{1} = s_x3{1} /\ b_2{2} = s_x3{2} /\ r{1}.[0] = r_0_6{2} /\ r{1}.[1] = r_1_21{2} /\ r{1}.[2] = r_2_31{2} /\ r{1}.[3] = r_3_41{2} /\ r{1}.[4] = r_4_48{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a2{1} = a2_2{2} /\ a3{1} = a3_2{2} /\ b{1} = s_x3{1} /\ b_2{2} = s_x3{2} /\ r{1}.[0] = r_0_6{2} /\ r{1}.[1] = r_1_22{2} /\ r{1}.[2] = r_2_33{2} /\ r{1}.[3] = r_3_43{2} /\ r{1}.[4] = r_4_50{2} /\ r{1}.[5] = r_5_46{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a3{1} = a3_2{2} /\ b{1} = s_x3{1} /\ b_2{2} = s_x3{2} /\ r{1}.[0] = r_0_6{2} /\ r{1}.[1] = r_1_22{2} /\ r{1}.[2] = r_2_34{2} /\ r{1}.[3] = r_3_45{2} /\ r{1}.[4] = r_4_52{2} /\ r{1}.[5] = r_5_48{2} /\ r{1}.[6] = r_6_32{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    r{1}.[0] = r_0_6{2} /\ r{1}.[1] = r_1_22{2} /\ r{1}.[2] = r_2_34{2} /\ r{1}.[3] = r_3_46{2} /\ r{1}.[4] = r_4_54{2} /\ r{1}.[5] = r_5_50{2} /\ r{1}.[6] = r_6_34{2} /\ r{1}.[7] = r_7_22{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    m0{1} = m_rdx_50{2} /\ zero0{1} = zero_49{2} /\
    r00{1} = r0_28{2} /\ r1{1} = r1_36{2} /\ r2{1} = r2_29{2} /\
    r3{1} = r3_29{2} /\ r4{1} = x_117{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a4{1}.[0] = a_0_13{2} /\ a4{1}.[1] = a_1_13{2} /\
    a4{1}.[2] = a_2_13{2} /\ a4{1}.[3] = a_3_13{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 12: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_15{2} /\
    t{1}.[1] = a_1_15{2} /\
    t{1}.[2] = a_2_15{2} /\
    t{1}.[3] = a_3_15{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ zero{1} = zero_52{2} /\ r{1}.[1] = r_1_23{2} /\ r{1}.[2] = r_2_36{2} /\ r{1}.[3] = r_3_48{2} /\ r{1}.[4] = r_4_56{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ r{1}.[1] = r_1_23{2} /\ r{1}.[2] = r_2_36{2} /\ r{1}.[3] = r_3_49{2} /\ r{1}.[4] = r_4_58{2} /\ r{1}.[5] = r_5_53{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ r{1}.[1] = r_1_23{2} /\ r{1}.[2] = r_2_36{2} /\ r{1}.[3] = r_3_49{2} /\ r{1}.[4] = r_4_58{2} /\ r{1}.[5] = r_5_54{2} /\ r{1}.[6] = r_6_36{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ cf{1} = cf_276{2} /\ zero{1} = zero_54{2} /\ r{1}.[1] = r_1_24{2} /\ r{1}.[2] = r_2_37{2} /\ r{1}.[3] = r_3_50{2} /\ r{1}.[4] = r_4_59{2} /\ r{1}.[5] = r_5_55{2} /\ r{1}.[6] = r_6_37{2} /\ r{1}.[7] = r_7_24{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      r{1}.[0] = r_0_7{2} /\ r{1}.[1] = r_1_25{2} /\ r{1}.[2] = r_2_38{2} /\ r{1}.[3] = r_3_51{2} /\ r{1}.[4] = r_4_60{2} /\ r{1}.[5] = r_5_56{2} /\ r{1}.[6] = r_6_38{2} /\ r{1}.[7] = r_7_25{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      m0{1} = m_rdx_58{2} /\ zero0{1} = zero_55{2} /\ r00{1} = r0_32{2} /\ r1{1} = r1_41{2} /\ r2{1} = r2_33{2} /\ r3{1} = r3_33{2} /\ r4{1} = x_126{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
      a4{1}.[0] = a_0_14{2} /\ a4{1}.[1] = a_1_14{2} /\ a4{1}.[2] = a_2_14{2} /\ a4{1}.[3] = a_3_14{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2} /\
    cont{1} = cont_1{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2} /\
    cont{1} = cont_1{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2} /\
    cont{1} = cont_1{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2} /\
    cont{1} = cont_1{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    a{1}.[0] = a_0_15{2} /\
    a{1}.[1] = a_1_15{2} /\
    a{1}.[2] = a_2_15{2} /\
    a{1}.[3] = a_3_15{2} /\
    s_n{1} = s_n_1{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ zero{1} = zero_52{2} /\ r{1}.[1] = r_1_23{2} /\ r{1}.[2] = r_2_36{2} /\ r{1}.[3] = r_3_48{2} /\ r{1}.[4] = r_4_56{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ r{1}.[1] = r_1_23{2} /\ r{1}.[2] = r_2_36{2} /\ r{1}.[3] = r_3_49{2} /\ r{1}.[4] = r_4_58{2} /\ r{1}.[5] = r_5_53{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ r{1}.[1] = r_1_23{2} /\ r{1}.[2] = r_2_36{2} /\ r{1}.[3] = r_3_49{2} /\ r{1}.[4] = r_4_58{2} /\ r{1}.[5] = r_5_54{2} /\ r{1}.[6] = r_6_36{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          a00{1} = x_118{2} /\ a1{1} = x_119{2} /\ a2{1} = x_120{2} /\ a3{1} = x_121{2} /\ cf{1} = cf_276{2} /\ zero{1} = zero_54{2} /\ r{1}.[1] = r_1_24{2} /\ r{1}.[2] = r_2_37{2} /\ r{1}.[3] = r_3_50{2} /\ r{1}.[4] = r_4_59{2} /\ r{1}.[5] = r_5_55{2} /\ r{1}.[6] = r_6_37{2} /\ r{1}.[7] = r_7_24{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          r{1}.[0] = r_0_7{2} /\ r{1}.[1] = r_1_25{2} /\ r{1}.[2] = r_2_38{2} /\ r{1}.[3] = r_3_51{2} /\ r{1}.[4] = r_4_60{2} /\ r{1}.[5] = r_5_56{2} /\ r{1}.[6] = r_6_38{2} /\ r{1}.[7] = r_7_25{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          m0{1} = m_rdx_58{2} /\ zero0{1} = zero_55{2} /\ r00{1} = r0_32{2} /\ r1{1} = r1_41{2} /\ r2{1} = r2_33{2} /\ r3{1} = r3_33{2} /\ r4{1} = x_126{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_1{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ s_n{1} = s_n_1{2} /\
          a4{1}.[0] = a_0_14{2} /\ a4{1}.[1] = a_1_14{2} /\ a4{1}.[2] = a_2_14{2} /\ a4{1}.[3] = a_3_14{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 13: MUL s_x2 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    t{1}.[0] = a_0_18{2} /\
    t{1}.[1] = a_1_18{2} /\
    t{1}.[2] = a_2_18{2} /\
    t{1}.[3] = a_3_18{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a1{1} = a1_3{2} /\ a2{1} = a2_3{2} /\ a3{1} = a3_3{2} /\ b{1} = s_x2{1} /\ b_3{2} = s_x2{2} /\ r{1}.[0] = r_0_8{2} /\ r{1}.[1] = r_1_27{2} /\ r{1}.[2] = r_2_40{2} /\ r{1}.[3] = r_3_53{2} /\ r{1}.[4] = r_4_62{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a2{1} = a2_3{2} /\ a3{1} = a3_3{2} /\ b{1} = s_x2{1} /\ b_3{2} = s_x2{2} /\ r{1}.[0] = r_0_8{2} /\ r{1}.[1] = r_1_28{2} /\ r{1}.[2] = r_2_42{2} /\ r{1}.[3] = r_3_55{2} /\ r{1}.[4] = r_4_64{2} /\ r{1}.[5] = r_5_59{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a3{1} = a3_3{2} /\ b{1} = s_x2{1} /\ b_3{2} = s_x2{2} /\ r{1}.[0] = r_0_8{2} /\ r{1}.[1] = r_1_28{2} /\ r{1}.[2] = r_2_43{2} /\ r{1}.[3] = r_3_57{2} /\ r{1}.[4] = r_4_66{2} /\ r{1}.[5] = r_5_61{2} /\ r{1}.[6] = r_6_41{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    r{1}.[0] = r_0_8{2} /\ r{1}.[1] = r_1_28{2} /\ r{1}.[2] = r_2_43{2} /\ r{1}.[3] = r_3_58{2} /\ r{1}.[4] = r_4_68{2} /\ r{1}.[5] = r_5_63{2} /\ r{1}.[6] = r_6_43{2} /\ r{1}.[7] = r_7_28{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    m0{1} = m_rdx_63{2} /\ zero0{1} = zero_62{2} /\
    r00{1} = r0_36{2} /\ r1{1} = r1_46{2} /\ r2{1} = r2_37{2} /\
    r3{1} = r3_37{2} /\ r4{1} = x_147{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\
    a4{1}.[0] = a_0_16{2} /\ a4{1}.[1] = a_1_16{2} /\
    a4{1}.[2] = a_2_16{2} /\ a4{1}.[3] = a_3_16{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 14: COPY s_tmp *)
seq 2 5 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_18{2} /\
    t{1}.[1] = a_1_18{2} /\
    t{1}.[2] = a_2_18{2} /\
    t{1}.[3] = a_3_18{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 15: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_18{2} /\
    t{1}.[1] = a_1_18{2} /\
    t{1}.[2] = a_2_18{2} /\
    t{1}.[3] = a_3_18{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ zero{1} = zero_65{2} /\ r{1}.[1] = r_1_29{2} /\ r{1}.[2] = r_2_45{2} /\ r{1}.[3] = r_3_60{2} /\ r{1}.[4] = r_4_70{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ r{1}.[1] = r_1_29{2} /\ r{1}.[2] = r_2_45{2} /\ r{1}.[3] = r_3_61{2} /\ r{1}.[4] = r_4_72{2} /\ r{1}.[5] = r_5_66{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ r{1}.[1] = r_1_29{2} /\ r{1}.[2] = r_2_45{2} /\ r{1}.[3] = r_3_61{2} /\ r{1}.[4] = r_4_72{2} /\ r{1}.[5] = r_5_67{2} /\ r{1}.[6] = r_6_45{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ cf{1} = cf_342{2} /\ zero{1} = zero_67{2} /\ r{1}.[1] = r_1_30{2} /\ r{1}.[2] = r_2_46{2} /\ r{1}.[3] = r_3_62{2} /\ r{1}.[4] = r_4_73{2} /\ r{1}.[5] = r_5_68{2} /\ r{1}.[6] = r_6_46{2} /\ r{1}.[7] = r_7_30{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      r{1}.[0] = r_0_9{2} /\ r{1}.[1] = r_1_31{2} /\ r{1}.[2] = r_2_47{2} /\ r{1}.[3] = r_3_63{2} /\ r{1}.[4] = r_4_74{2} /\ r{1}.[5] = r_5_69{2} /\ r{1}.[6] = r_6_47{2} /\ r{1}.[7] = r_7_31{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      m0{1} = m_rdx_71{2} /\ zero0{1} = zero_68{2} /\ r00{1} = r0_40{2} /\ r1{1} = r1_51{2} /\ r2{1} = r2_41{2} /\ r3{1} = r3_41{2} /\ r4{1} = x_156{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
      a4{1}.[0] = a_0_17{2} /\ a4{1}.[1] = a_1_17{2} /\ a4{1}.[2] = a_2_17{2} /\ a4{1}.[3] = a_3_17{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2} /\
    cont{1} = cont_2{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2} /\
    cont{1} = cont_2{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2} /\
    cont{1} = cont_2{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2} /\
    cont{1} = cont_2{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_18{2} /\
    a{1}.[1] = a_1_18{2} /\
    a{1}.[2] = a_2_18{2} /\
    a{1}.[3] = a_3_18{2} /\
    s_n{1} = s_n_2{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ zero{1} = zero_65{2} /\ r{1}.[1] = r_1_29{2} /\ r{1}.[2] = r_2_45{2} /\ r{1}.[3] = r_3_60{2} /\ r{1}.[4] = r_4_70{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ r{1}.[1] = r_1_29{2} /\ r{1}.[2] = r_2_45{2} /\ r{1}.[3] = r_3_61{2} /\ r{1}.[4] = r_4_72{2} /\ r{1}.[5] = r_5_66{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ r{1}.[1] = r_1_29{2} /\ r{1}.[2] = r_2_45{2} /\ r{1}.[3] = r_3_61{2} /\ r{1}.[4] = r_4_72{2} /\ r{1}.[5] = r_5_67{2} /\ r{1}.[6] = r_6_45{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          a00{1} = x_148{2} /\ a1{1} = x_149{2} /\ a2{1} = x_150{2} /\ a3{1} = x_151{2} /\ cf{1} = cf_342{2} /\ zero{1} = zero_67{2} /\ r{1}.[1] = r_1_30{2} /\ r{1}.[2] = r_2_46{2} /\ r{1}.[3] = r_3_62{2} /\ r{1}.[4] = r_4_73{2} /\ r{1}.[5] = r_5_68{2} /\ r{1}.[6] = r_6_46{2} /\ r{1}.[7] = r_7_30{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          r{1}.[0] = r_0_9{2} /\ r{1}.[1] = r_1_31{2} /\ r{1}.[2] = r_2_47{2} /\ r{1}.[3] = r_3_63{2} /\ r{1}.[4] = r_4_74{2} /\ r{1}.[5] = r_5_69{2} /\ r{1}.[6] = r_6_47{2} /\ r{1}.[7] = r_7_31{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          m0{1} = m_rdx_71{2} /\ zero0{1} = zero_68{2} /\ r00{1} = r0_40{2} /\ r1{1} = r1_51{2} /\ r2{1} = r2_41{2} /\ r3{1} = r3_41{2} /\ r4{1} = x_156{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_2{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_2{2} /\
          a4{1}.[0] = a_0_17{2} /\ a4{1}.[1] = a_1_17{2} /\ a4{1}.[2] = a_2_17{2} /\ a4{1}.[3] = a_3_17{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 16: MUL s_tmp *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_21{2} /\
    t{1}.[1] = a_1_21{2} /\
    t{1}.[2] = a_2_21{2} /\
    t{1}.[3] = a_3_21{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a1{1} = a1_4{2} /\ a2{1} = a2_4{2} /\ a3{1} = a3_4{2} /\ b{1} = s_tmp{1} /\ b_4{2} = s_tmp{2} /\ r{1}.[0] = r_0_10{2} /\ r{1}.[1] = r_1_33{2} /\ r{1}.[2] = r_2_49{2} /\ r{1}.[3] = r_3_65{2} /\ r{1}.[4] = r_4_76{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a2{1} = a2_4{2} /\ a3{1} = a3_4{2} /\ b{1} = s_tmp{1} /\ b_4{2} = s_tmp{2} /\ r{1}.[0] = r_0_10{2} /\ r{1}.[1] = r_1_34{2} /\ r{1}.[2] = r_2_51{2} /\ r{1}.[3] = r_3_67{2} /\ r{1}.[4] = r_4_78{2} /\ r{1}.[5] = r_5_72{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a3{1} = a3_4{2} /\ b{1} = s_tmp{1} /\ b_4{2} = s_tmp{2} /\ r{1}.[0] = r_0_10{2} /\ r{1}.[1] = r_1_34{2} /\ r{1}.[2] = r_2_52{2} /\ r{1}.[3] = r_3_69{2} /\ r{1}.[4] = r_4_80{2} /\ r{1}.[5] = r_5_74{2} /\ r{1}.[6] = r_6_50{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    r{1}.[0] = r_0_10{2} /\ r{1}.[1] = r_1_34{2} /\ r{1}.[2] = r_2_52{2} /\ r{1}.[3] = r_3_70{2} /\ r{1}.[4] = r_4_82{2} /\ r{1}.[5] = r_5_76{2} /\ r{1}.[6] = r_6_52{2} /\ r{1}.[7] = r_7_34{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    m0{1} = m_rdx_76{2} /\ zero0{1} = zero_75{2} /\
    r00{1} = r0_44{2} /\ r1{1} = r1_56{2} /\ r2{1} = r2_45{2} /\
    r3{1} = r3_45{2} /\ r4{1} = x_177{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a4{1}.[0] = a_0_19{2} /\ a4{1}.[1] = a_1_19{2} /\
    a4{1}.[2] = a_2_19{2} /\ a4{1}.[3] = a_3_19{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 17: COPY s_x22 *)
seq 2 5 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_21{2} /\
    t{1}.[1] = a_1_21{2} /\
    t{1}.[2] = a_2_21{2} /\
    t{1}.[3] = a_3_21{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 18: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_21{2} /\
    t{1}.[1] = a_1_21{2} /\
    t{1}.[2] = a_2_21{2} /\
    t{1}.[3] = a_3_21{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ zero{1} = zero_78{2} /\ r{1}.[1] = r_1_35{2} /\ r{1}.[2] = r_2_54{2} /\ r{1}.[3] = r_3_72{2} /\ r{1}.[4] = r_4_84{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ r{1}.[1] = r_1_35{2} /\ r{1}.[2] = r_2_54{2} /\ r{1}.[3] = r_3_73{2} /\ r{1}.[4] = r_4_86{2} /\ r{1}.[5] = r_5_79{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ r{1}.[1] = r_1_35{2} /\ r{1}.[2] = r_2_54{2} /\ r{1}.[3] = r_3_73{2} /\ r{1}.[4] = r_4_86{2} /\ r{1}.[5] = r_5_80{2} /\ r{1}.[6] = r_6_54{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ cf{1} = cf_408{2} /\ zero{1} = zero_80{2} /\ r{1}.[1] = r_1_36{2} /\ r{1}.[2] = r_2_55{2} /\ r{1}.[3] = r_3_74{2} /\ r{1}.[4] = r_4_87{2} /\ r{1}.[5] = r_5_81{2} /\ r{1}.[6] = r_6_55{2} /\ r{1}.[7] = r_7_36{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      r{1}.[0] = r_0_11{2} /\ r{1}.[1] = r_1_37{2} /\ r{1}.[2] = r_2_56{2} /\ r{1}.[3] = r_3_75{2} /\ r{1}.[4] = r_4_88{2} /\ r{1}.[5] = r_5_82{2} /\ r{1}.[6] = r_6_56{2} /\ r{1}.[7] = r_7_37{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      m0{1} = m_rdx_84{2} /\ zero0{1} = zero_81{2} /\ r00{1} = r0_48{2} /\ r1{1} = r1_61{2} /\ r2{1} = r2_49{2} /\ r3{1} = r3_49{2} /\ r4{1} = x_186{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
      a4{1}.[0] = a_0_20{2} /\ a4{1}.[1] = a_1_20{2} /\ a4{1}.[2] = a_2_20{2} /\ a4{1}.[3] = a_3_20{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2} /\
    cont{1} = cont_3{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2} /\
    cont{1} = cont_3{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2} /\
    cont{1} = cont_3{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2} /\
    cont{1} = cont_3{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_21{2} /\
    a{1}.[1] = a_1_21{2} /\
    a{1}.[2] = a_2_21{2} /\
    a{1}.[3] = a_3_21{2} /\
    s_n{1} = s_n_3{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ zero{1} = zero_78{2} /\ r{1}.[1] = r_1_35{2} /\ r{1}.[2] = r_2_54{2} /\ r{1}.[3] = r_3_72{2} /\ r{1}.[4] = r_4_84{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ r{1}.[1] = r_1_35{2} /\ r{1}.[2] = r_2_54{2} /\ r{1}.[3] = r_3_73{2} /\ r{1}.[4] = r_4_86{2} /\ r{1}.[5] = r_5_79{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ r{1}.[1] = r_1_35{2} /\ r{1}.[2] = r_2_54{2} /\ r{1}.[3] = r_3_73{2} /\ r{1}.[4] = r_4_86{2} /\ r{1}.[5] = r_5_80{2} /\ r{1}.[6] = r_6_54{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          a00{1} = x_178{2} /\ a1{1} = x_179{2} /\ a2{1} = x_180{2} /\ a3{1} = x_181{2} /\ cf{1} = cf_408{2} /\ zero{1} = zero_80{2} /\ r{1}.[1] = r_1_36{2} /\ r{1}.[2] = r_2_55{2} /\ r{1}.[3] = r_3_74{2} /\ r{1}.[4] = r_4_87{2} /\ r{1}.[5] = r_5_81{2} /\ r{1}.[6] = r_6_55{2} /\ r{1}.[7] = r_7_36{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          r{1}.[0] = r_0_11{2} /\ r{1}.[1] = r_1_37{2} /\ r{1}.[2] = r_2_56{2} /\ r{1}.[3] = r_3_75{2} /\ r{1}.[4] = r_4_88{2} /\ r{1}.[5] = r_5_82{2} /\ r{1}.[6] = r_6_56{2} /\ r{1}.[7] = r_7_37{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          m0{1} = m_rdx_84{2} /\ zero0{1} = zero_81{2} /\ r00{1} = r0_48{2} /\ r1{1} = r1_61{2} /\ r2{1} = r2_49{2} /\ r3{1} = r3_49{2} /\ r4{1} = x_186{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_3{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_3{2} /\
          a4{1}.[0] = a_0_20{2} /\ a4{1}.[1] = a_1_20{2} /\ a4{1}.[2] = a_2_20{2} /\ a4{1}.[3] = a_3_20{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 19: MUL s_x22 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_24{2} /\
    t{1}.[1] = a_1_24{2} /\
    t{1}.[2] = a_2_24{2} /\
    t{1}.[3] = a_3_24{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a1{1} = a1_5{2} /\ a2{1} = a2_5{2} /\ a3{1} = a3_5{2} /\ b{1} = s_x22{1} /\ b_5{2} = s_x22{2} /\ r{1}.[0] = r_0_12{2} /\ r{1}.[1] = r_1_39{2} /\ r{1}.[2] = r_2_58{2} /\ r{1}.[3] = r_3_77{2} /\ r{1}.[4] = r_4_90{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a2{1} = a2_5{2} /\ a3{1} = a3_5{2} /\ b{1} = s_x22{1} /\ b_5{2} = s_x22{2} /\ r{1}.[0] = r_0_12{2} /\ r{1}.[1] = r_1_40{2} /\ r{1}.[2] = r_2_60{2} /\ r{1}.[3] = r_3_79{2} /\ r{1}.[4] = r_4_92{2} /\ r{1}.[5] = r_5_85{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a3{1} = a3_5{2} /\ b{1} = s_x22{1} /\ b_5{2} = s_x22{2} /\ r{1}.[0] = r_0_12{2} /\ r{1}.[1] = r_1_40{2} /\ r{1}.[2] = r_2_61{2} /\ r{1}.[3] = r_3_81{2} /\ r{1}.[4] = r_4_94{2} /\ r{1}.[5] = r_5_87{2} /\ r{1}.[6] = r_6_59{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    r{1}.[0] = r_0_12{2} /\ r{1}.[1] = r_1_40{2} /\ r{1}.[2] = r_2_61{2} /\ r{1}.[3] = r_3_82{2} /\ r{1}.[4] = r_4_96{2} /\ r{1}.[5] = r_5_89{2} /\ r{1}.[6] = r_6_61{2} /\ r{1}.[7] = r_7_40{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    m0{1} = m_rdx_89{2} /\ zero0{1} = zero_88{2} /\
    r00{1} = r0_52{2} /\ r1{1} = r1_66{2} /\ r2{1} = r2_53{2} /\
    r3{1} = r3_53{2} /\ r4{1} = x_207{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a4{1}.[0] = a_0_22{2} /\ a4{1}.[1] = a_1_22{2} /\
    a4{1}.[2] = a_2_22{2} /\ a4{1}.[3] = a_3_22{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 20: COPY s_x44 *)
seq 2 5 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_24{2} /\
    t{1}.[1] = a_1_24{2} /\
    t{1}.[2] = a_2_24{2} /\
    t{1}.[3] = a_3_24{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 21: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_24{2} /\
    t{1}.[1] = a_1_24{2} /\
    t{1}.[2] = a_2_24{2} /\
    t{1}.[3] = a_3_24{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ zero{1} = zero_91{2} /\ r{1}.[1] = r_1_41{2} /\ r{1}.[2] = r_2_63{2} /\ r{1}.[3] = r_3_84{2} /\ r{1}.[4] = r_4_98{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ r{1}.[1] = r_1_41{2} /\ r{1}.[2] = r_2_63{2} /\ r{1}.[3] = r_3_85{2} /\ r{1}.[4] = r_4_100{2} /\ r{1}.[5] = r_5_92{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ r{1}.[1] = r_1_41{2} /\ r{1}.[2] = r_2_63{2} /\ r{1}.[3] = r_3_85{2} /\ r{1}.[4] = r_4_100{2} /\ r{1}.[5] = r_5_93{2} /\ r{1}.[6] = r_6_63{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ cf{1} = cf_474{2} /\ zero{1} = zero_93{2} /\ r{1}.[1] = r_1_42{2} /\ r{1}.[2] = r_2_64{2} /\ r{1}.[3] = r_3_86{2} /\ r{1}.[4] = r_4_101{2} /\ r{1}.[5] = r_5_94{2} /\ r{1}.[6] = r_6_64{2} /\ r{1}.[7] = r_7_42{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      r{1}.[0] = r_0_13{2} /\ r{1}.[1] = r_1_43{2} /\ r{1}.[2] = r_2_65{2} /\ r{1}.[3] = r_3_87{2} /\ r{1}.[4] = r_4_102{2} /\ r{1}.[5] = r_5_95{2} /\ r{1}.[6] = r_6_65{2} /\ r{1}.[7] = r_7_43{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      m0{1} = m_rdx_97{2} /\ zero0{1} = zero_94{2} /\ r00{1} = r0_56{2} /\ r1{1} = r1_71{2} /\ r2{1} = r2_57{2} /\ r3{1} = r3_57{2} /\ r4{1} = x_216{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
      a4{1}.[0] = a_0_23{2} /\ a4{1}.[1] = a_1_23{2} /\ a4{1}.[2] = a_2_23{2} /\ a4{1}.[3] = a_3_23{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2} /\
    cont{1} = cont_4{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2} /\
    cont{1} = cont_4{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2} /\
    cont{1} = cont_4{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2} /\
    cont{1} = cont_4{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_24{2} /\
    a{1}.[1] = a_1_24{2} /\
    a{1}.[2] = a_2_24{2} /\
    a{1}.[3] = a_3_24{2} /\
    s_n{1} = s_n_4{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ zero{1} = zero_91{2} /\ r{1}.[1] = r_1_41{2} /\ r{1}.[2] = r_2_63{2} /\ r{1}.[3] = r_3_84{2} /\ r{1}.[4] = r_4_98{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ r{1}.[1] = r_1_41{2} /\ r{1}.[2] = r_2_63{2} /\ r{1}.[3] = r_3_85{2} /\ r{1}.[4] = r_4_100{2} /\ r{1}.[5] = r_5_92{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ r{1}.[1] = r_1_41{2} /\ r{1}.[2] = r_2_63{2} /\ r{1}.[3] = r_3_85{2} /\ r{1}.[4] = r_4_100{2} /\ r{1}.[5] = r_5_93{2} /\ r{1}.[6] = r_6_63{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          a00{1} = x_208{2} /\ a1{1} = x_209{2} /\ a2{1} = x_210{2} /\ a3{1} = x_211{2} /\ cf{1} = cf_474{2} /\ zero{1} = zero_93{2} /\ r{1}.[1] = r_1_42{2} /\ r{1}.[2] = r_2_64{2} /\ r{1}.[3] = r_3_86{2} /\ r{1}.[4] = r_4_101{2} /\ r{1}.[5] = r_5_94{2} /\ r{1}.[6] = r_6_64{2} /\ r{1}.[7] = r_7_42{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          r{1}.[0] = r_0_13{2} /\ r{1}.[1] = r_1_43{2} /\ r{1}.[2] = r_2_65{2} /\ r{1}.[3] = r_3_87{2} /\ r{1}.[4] = r_4_102{2} /\ r{1}.[5] = r_5_95{2} /\ r{1}.[6] = r_6_65{2} /\ r{1}.[7] = r_7_43{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          m0{1} = m_rdx_97{2} /\ zero0{1} = zero_94{2} /\ r00{1} = r0_56{2} /\ r1{1} = r1_71{2} /\ r2{1} = r2_57{2} /\ r3{1} = r3_57{2} /\ r4{1} = x_216{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_4{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_4{2} /\
          a4{1}.[0] = a_0_23{2} /\ a4{1}.[1] = a_1_23{2} /\ a4{1}.[2] = a_2_23{2} /\ a4{1}.[3] = a_3_23{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 22: MUL s_x44 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_27{2} /\
    t{1}.[1] = a_1_27{2} /\
    t{1}.[2] = a_2_27{2} /\
    t{1}.[3] = a_3_27{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a1{1} = a1_6{2} /\ a2{1} = a2_6{2} /\ a3{1} = a3_6{2} /\ b{1} = s_x44{1} /\ b_6{2} = s_x44{2} /\ r{1}.[0] = r_0_14{2} /\ r{1}.[1] = r_1_45{2} /\ r{1}.[2] = r_2_67{2} /\ r{1}.[3] = r_3_89{2} /\ r{1}.[4] = r_4_104{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a2{1} = a2_6{2} /\ a3{1} = a3_6{2} /\ b{1} = s_x44{1} /\ b_6{2} = s_x44{2} /\ r{1}.[0] = r_0_14{2} /\ r{1}.[1] = r_1_46{2} /\ r{1}.[2] = r_2_69{2} /\ r{1}.[3] = r_3_91{2} /\ r{1}.[4] = r_4_106{2} /\ r{1}.[5] = r_5_98{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a3{1} = a3_6{2} /\ b{1} = s_x44{1} /\ b_6{2} = s_x44{2} /\ r{1}.[0] = r_0_14{2} /\ r{1}.[1] = r_1_46{2} /\ r{1}.[2] = r_2_70{2} /\ r{1}.[3] = r_3_93{2} /\ r{1}.[4] = r_4_108{2} /\ r{1}.[5] = r_5_100{2} /\ r{1}.[6] = r_6_68{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    r{1}.[0] = r_0_14{2} /\ r{1}.[1] = r_1_46{2} /\ r{1}.[2] = r_2_70{2} /\ r{1}.[3] = r_3_94{2} /\ r{1}.[4] = r_4_110{2} /\ r{1}.[5] = r_5_102{2} /\ r{1}.[6] = r_6_70{2} /\ r{1}.[7] = r_7_46{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    m0{1} = m_rdx_102{2} /\ zero0{1} = zero_101{2} /\
    r00{1} = r0_60{2} /\ r1{1} = r1_76{2} /\ r2{1} = r2_61{2} /\
    r3{1} = r3_61{2} /\ r4{1} = x_237{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a4{1}.[0] = a_0_25{2} /\ a4{1}.[1] = a_1_25{2} /\
    a4{1}.[2] = a_2_25{2} /\ a4{1}.[3] = a_3_25{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 23: COPY s_tmp *)
seq 2 4 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_27{2} /\
    t{1}.[1] = a_1_27{2} /\
    t{1}.[2] = a_2_27{2} /\
    t{1}.[3] = a_3_27{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 24: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_27{2} /\
    t{1}.[1] = a_1_27{2} /\
    t{1}.[2] = a_2_27{2} /\
    t{1}.[3] = a_3_27{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ zero{1} = zero_104{2} /\ r{1}.[1] = r_1_47{2} /\ r{1}.[2] = r_2_72{2} /\ r{1}.[3] = r_3_96{2} /\ r{1}.[4] = r_4_112{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ r{1}.[1] = r_1_47{2} /\ r{1}.[2] = r_2_72{2} /\ r{1}.[3] = r_3_97{2} /\ r{1}.[4] = r_4_114{2} /\ r{1}.[5] = r_5_105{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ r{1}.[1] = r_1_47{2} /\ r{1}.[2] = r_2_72{2} /\ r{1}.[3] = r_3_97{2} /\ r{1}.[4] = r_4_114{2} /\ r{1}.[5] = r_5_106{2} /\ r{1}.[6] = r_6_72{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ cf{1} = cf_540{2} /\ zero{1} = zero_106{2} /\ r{1}.[1] = r_1_48{2} /\ r{1}.[2] = r_2_73{2} /\ r{1}.[3] = r_3_98{2} /\ r{1}.[4] = r_4_115{2} /\ r{1}.[5] = r_5_107{2} /\ r{1}.[6] = r_6_73{2} /\ r{1}.[7] = r_7_48{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      r{1}.[0] = r_0_15{2} /\ r{1}.[1] = r_1_49{2} /\ r{1}.[2] = r_2_74{2} /\ r{1}.[3] = r_3_99{2} /\ r{1}.[4] = r_4_116{2} /\ r{1}.[5] = r_5_108{2} /\ r{1}.[6] = r_6_74{2} /\ r{1}.[7] = r_7_49{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      m0{1} = m_rdx_110{2} /\ zero0{1} = zero_107{2} /\ r00{1} = r0_64{2} /\ r1{1} = r1_81{2} /\ r2{1} = r2_65{2} /\ r3{1} = r3_65{2} /\ r4{1} = x_246{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
      a4{1}.[0] = a_0_26{2} /\ a4{1}.[1] = a_1_26{2} /\ a4{1}.[2] = a_2_26{2} /\ a4{1}.[3] = a_3_26{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2} /\
    cont{1} = cont_5{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2} /\
    cont{1} = cont_5{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2} /\
    cont{1} = cont_5{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2} /\
    cont{1} = cont_5{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_27{2} /\
    a{1}.[1] = a_1_27{2} /\
    a{1}.[2] = a_2_27{2} /\
    a{1}.[3] = a_3_27{2} /\
    s_n{1} = s_n_5{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ zero{1} = zero_104{2} /\ r{1}.[1] = r_1_47{2} /\ r{1}.[2] = r_2_72{2} /\ r{1}.[3] = r_3_96{2} /\ r{1}.[4] = r_4_112{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ r{1}.[1] = r_1_47{2} /\ r{1}.[2] = r_2_72{2} /\ r{1}.[3] = r_3_97{2} /\ r{1}.[4] = r_4_114{2} /\ r{1}.[5] = r_5_105{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ r{1}.[1] = r_1_47{2} /\ r{1}.[2] = r_2_72{2} /\ r{1}.[3] = r_3_97{2} /\ r{1}.[4] = r_4_114{2} /\ r{1}.[5] = r_5_106{2} /\ r{1}.[6] = r_6_72{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          a00{1} = x_238{2} /\ a1{1} = x_239{2} /\ a2{1} = x_240{2} /\ a3{1} = x_241{2} /\ cf{1} = cf_540{2} /\ zero{1} = zero_106{2} /\ r{1}.[1] = r_1_48{2} /\ r{1}.[2] = r_2_73{2} /\ r{1}.[3] = r_3_98{2} /\ r{1}.[4] = r_4_115{2} /\ r{1}.[5] = r_5_107{2} /\ r{1}.[6] = r_6_73{2} /\ r{1}.[7] = r_7_48{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          r{1}.[0] = r_0_15{2} /\ r{1}.[1] = r_1_49{2} /\ r{1}.[2] = r_2_74{2} /\ r{1}.[3] = r_3_99{2} /\ r{1}.[4] = r_4_116{2} /\ r{1}.[5] = r_5_108{2} /\ r{1}.[6] = r_6_74{2} /\ r{1}.[7] = r_7_49{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          m0{1} = m_rdx_110{2} /\ zero0{1} = zero_107{2} /\ r00{1} = r0_64{2} /\ r1{1} = r1_81{2} /\ r2{1} = r2_65{2} /\ r3{1} = r3_65{2} /\ r4{1} = x_246{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_5{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_5{2} /\
          a4{1}.[0] = a_0_26{2} /\ a4{1}.[1] = a_1_26{2} /\ a4{1}.[2] = a_2_26{2} /\ a4{1}.[3] = a_3_26{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 25: MUL s_tmp *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_30{2} /\
    t{1}.[1] = a_1_30{2} /\
    t{1}.[2] = a_2_30{2} /\
    t{1}.[3] = a_3_30{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a1{1} = a1_7{2} /\ a2{1} = a2_7{2} /\ a3{1} = a3_7{2} /\ b{1} = s_tmp{1} /\ b_7{2} = s_tmp{2} /\ r{1}.[0] = r_0_16{2} /\ r{1}.[1] = r_1_51{2} /\ r{1}.[2] = r_2_76{2} /\ r{1}.[3] = r_3_101{2} /\ r{1}.[4] = r_4_118{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a2{1} = a2_7{2} /\ a3{1} = a3_7{2} /\ b{1} = s_tmp{1} /\ b_7{2} = s_tmp{2} /\ r{1}.[0] = r_0_16{2} /\ r{1}.[1] = r_1_52{2} /\ r{1}.[2] = r_2_78{2} /\ r{1}.[3] = r_3_103{2} /\ r{1}.[4] = r_4_120{2} /\ r{1}.[5] = r_5_111{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a3{1} = a3_7{2} /\ b{1} = s_tmp{1} /\ b_7{2} = s_tmp{2} /\ r{1}.[0] = r_0_16{2} /\ r{1}.[1] = r_1_52{2} /\ r{1}.[2] = r_2_79{2} /\ r{1}.[3] = r_3_105{2} /\ r{1}.[4] = r_4_122{2} /\ r{1}.[5] = r_5_113{2} /\ r{1}.[6] = r_6_77{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    r{1}.[0] = r_0_16{2} /\ r{1}.[1] = r_1_52{2} /\ r{1}.[2] = r_2_79{2} /\ r{1}.[3] = r_3_106{2} /\ r{1}.[4] = r_4_124{2} /\ r{1}.[5] = r_5_115{2} /\ r{1}.[6] = r_6_79{2} /\ r{1}.[7] = r_7_52{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_tmp.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    m0{1} = m_rdx_115{2} /\ zero0{1} = zero_114{2} /\
    r00{1} = r0_68{2} /\ r1{1} = r1_86{2} /\ r2{1} = r2_69{2} /\
    r3{1} = r3_69{2} /\ r4{1} = x_267{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a4{1}.[0] = a_0_28{2} /\ a4{1}.[1] = a_1_28{2} /\
    a4{1}.[2] = a_2_28{2} /\ a4{1}.[3] = a_3_28{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 26: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    t{1}.[0] = a_0_30{2} /\
    t{1}.[1] = a_1_30{2} /\
    t{1}.[2] = a_2_30{2} /\
    t{1}.[3] = a_3_30{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ zero{1} = zero_117{2} /\ r{1}.[1] = r_1_53{2} /\ r{1}.[2] = r_2_81{2} /\ r{1}.[3] = r_3_108{2} /\ r{1}.[4] = r_4_126{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ r{1}.[1] = r_1_53{2} /\ r{1}.[2] = r_2_81{2} /\ r{1}.[3] = r_3_109{2} /\ r{1}.[4] = r_4_128{2} /\ r{1}.[5] = r_5_118{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ r{1}.[1] = r_1_53{2} /\ r{1}.[2] = r_2_81{2} /\ r{1}.[3] = r_3_109{2} /\ r{1}.[4] = r_4_128{2} /\ r{1}.[5] = r_5_119{2} /\ r{1}.[6] = r_6_81{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ cf{1} = cf_606{2} /\ zero{1} = zero_119{2} /\ r{1}.[1] = r_1_54{2} /\ r{1}.[2] = r_2_82{2} /\ r{1}.[3] = r_3_110{2} /\ r{1}.[4] = r_4_129{2} /\ r{1}.[5] = r_5_120{2} /\ r{1}.[6] = r_6_82{2} /\ r{1}.[7] = r_7_54{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      r{1}.[0] = r_0_17{2} /\ r{1}.[1] = r_1_55{2} /\ r{1}.[2] = r_2_83{2} /\ r{1}.[3] = r_3_111{2} /\ r{1}.[4] = r_4_130{2} /\ r{1}.[5] = r_5_121{2} /\ r{1}.[6] = r_6_83{2} /\ r{1}.[7] = r_7_55{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      m0{1} = m_rdx_123{2} /\ zero0{1} = zero_120{2} /\ r00{1} = r0_72{2} /\ r1{1} = r1_91{2} /\ r2{1} = r2_73{2} /\ r3{1} = r3_73{2} /\ r4{1} = x_276{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
      a4{1}.[0] = a_0_29{2} /\ a4{1}.[1] = a_1_29{2} /\ a4{1}.[2] = a_2_29{2} /\ a4{1}.[3] = a_3_29{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2} /\
    cont{1} = cont_6{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2} /\
    cont{1} = cont_6{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2} /\
    cont{1} = cont_6{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2} /\
    cont{1} = cont_6{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    eq4_b32 s_x44{1} s_x44{2} /\
    a{1}.[0] = a_0_30{2} /\
    a{1}.[1] = a_1_30{2} /\
    a{1}.[2] = a_2_30{2} /\
    a{1}.[3] = a_3_30{2} /\
    s_n{1} = s_n_6{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ zero{1} = zero_117{2} /\ r{1}.[1] = r_1_53{2} /\ r{1}.[2] = r_2_81{2} /\ r{1}.[3] = r_3_108{2} /\ r{1}.[4] = r_4_126{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ r{1}.[1] = r_1_53{2} /\ r{1}.[2] = r_2_81{2} /\ r{1}.[3] = r_3_109{2} /\ r{1}.[4] = r_4_128{2} /\ r{1}.[5] = r_5_118{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ r{1}.[1] = r_1_53{2} /\ r{1}.[2] = r_2_81{2} /\ r{1}.[3] = r_3_109{2} /\ r{1}.[4] = r_4_128{2} /\ r{1}.[5] = r_5_119{2} /\ r{1}.[6] = r_6_81{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          a00{1} = x_268{2} /\ a1{1} = x_269{2} /\ a2{1} = x_270{2} /\ a3{1} = x_271{2} /\ cf{1} = cf_606{2} /\ zero{1} = zero_119{2} /\ r{1}.[1] = r_1_54{2} /\ r{1}.[2] = r_2_82{2} /\ r{1}.[3] = r_3_110{2} /\ r{1}.[4] = r_4_129{2} /\ r{1}.[5] = r_5_120{2} /\ r{1}.[6] = r_6_82{2} /\ r{1}.[7] = r_7_54{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          r{1}.[0] = r_0_17{2} /\ r{1}.[1] = r_1_55{2} /\ r{1}.[2] = r_2_83{2} /\ r{1}.[3] = r_3_111{2} /\ r{1}.[4] = r_4_130{2} /\ r{1}.[5] = r_5_121{2} /\ r{1}.[6] = r_6_83{2} /\ r{1}.[7] = r_7_55{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          m0{1} = m_rdx_123{2} /\ zero0{1} = zero_120{2} /\ r00{1} = r0_72{2} /\ r1{1} = r1_91{2} /\ r2{1} = r2_73{2} /\ r3{1} = r3_73{2} /\ r4{1} = x_276{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_6{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\ s_n{1} = s_n_6{2} /\
          a4{1}.[0] = a_0_29{2} /\ a4{1}.[1] = a_1_29{2} /\ a4{1}.[2] = a_2_29{2} /\ a4{1}.[3] = a_3_29{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 27: MUL s_x44 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_33{2} /\
    t{1}.[1] = a_1_33{2} /\
    t{1}.[2] = a_2_33{2} /\
    t{1}.[3] = a_3_33{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a1{1} = a1_8{2} /\ a2{1} = a2_8{2} /\ a3{1} = a3_8{2} /\ b{1} = s_x44{1} /\ b_8{2} = s_x44{2} /\ r{1}.[0] = r_0_18{2} /\ r{1}.[1] = r_1_57{2} /\ r{1}.[2] = r_2_85{2} /\ r{1}.[3] = r_3_113{2} /\ r{1}.[4] = r_4_132{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a2{1} = a2_8{2} /\ a3{1} = a3_8{2} /\ b{1} = s_x44{1} /\ b_8{2} = s_x44{2} /\ r{1}.[0] = r_0_18{2} /\ r{1}.[1] = r_1_58{2} /\ r{1}.[2] = r_2_87{2} /\ r{1}.[3] = r_3_115{2} /\ r{1}.[4] = r_4_134{2} /\ r{1}.[5] = r_5_124{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    a3{1} = a3_8{2} /\ b{1} = s_x44{1} /\ b_8{2} = s_x44{2} /\ r{1}.[0] = r_0_18{2} /\ r{1}.[1] = r_1_58{2} /\ r{1}.[2] = r_2_88{2} /\ r{1}.[3] = r_3_117{2} /\ r{1}.[4] = r_4_136{2} /\ r{1}.[5] = r_5_126{2} /\ r{1}.[6] = r_6_86{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ eq4_b32 s_x44{1} s_x44{2} /\
    r{1}.[0] = r_0_18{2} /\ r{1}.[1] = r_1_58{2} /\ r{1}.[2] = r_2_88{2} /\ r{1}.[3] = r_3_118{2} /\ r{1}.[4] = r_4_138{2} /\ r{1}.[5] = r_5_128{2} /\ r{1}.[6] = r_6_88{2} /\ r{1}.[7] = r_7_58{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x44.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 h_s_x44 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    m0{1} = m_rdx_128{2} /\ zero0{1} = zero_127{2} /\
    r00{1} = r0_76{2} /\ r1{1} = r1_96{2} /\ r2{1} = r2_77{2} /\
    r3{1} = r3_77{2} /\ r4{1} = x_297{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a4{1}.[0] = a_0_31{2} /\ a4{1}.[1] = a_1_31{2} /\
    a4{1}.[2] = a_2_31{2} /\ a4{1}.[3] = a_3_31{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 28: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_33{2} /\
    t{1}.[1] = a_1_33{2} /\
    t{1}.[2] = a_2_33{2} /\
    t{1}.[3] = a_3_33{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ zero{1} = zero_130{2} /\ r{1}.[1] = r_1_59{2} /\ r{1}.[2] = r_2_90{2} /\ r{1}.[3] = r_3_120{2} /\ r{1}.[4] = r_4_140{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ r{1}.[1] = r_1_59{2} /\ r{1}.[2] = r_2_90{2} /\ r{1}.[3] = r_3_121{2} /\ r{1}.[4] = r_4_142{2} /\ r{1}.[5] = r_5_131{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ r{1}.[1] = r_1_59{2} /\ r{1}.[2] = r_2_90{2} /\ r{1}.[3] = r_3_121{2} /\ r{1}.[4] = r_4_142{2} /\ r{1}.[5] = r_5_132{2} /\ r{1}.[6] = r_6_90{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ cf{1} = cf_672{2} /\ zero{1} = zero_132{2} /\ r{1}.[1] = r_1_60{2} /\ r{1}.[2] = r_2_91{2} /\ r{1}.[3] = r_3_122{2} /\ r{1}.[4] = r_4_143{2} /\ r{1}.[5] = r_5_133{2} /\ r{1}.[6] = r_6_91{2} /\ r{1}.[7] = r_7_60{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      r{1}.[0] = r_0_19{2} /\ r{1}.[1] = r_1_61{2} /\ r{1}.[2] = r_2_92{2} /\ r{1}.[3] = r_3_123{2} /\ r{1}.[4] = r_4_144{2} /\ r{1}.[5] = r_5_134{2} /\ r{1}.[6] = r_6_92{2} /\ r{1}.[7] = r_7_61{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      m0{1} = m_rdx_136{2} /\ zero0{1} = zero_133{2} /\ r00{1} = r0_80{2} /\ r1{1} = r1_101{2} /\ r2{1} = r2_81{2} /\ r3{1} = r3_81{2} /\ r4{1} = x_306{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
      a4{1}.[0] = a_0_32{2} /\ a4{1}.[1] = a_1_32{2} /\ a4{1}.[2] = a_2_32{2} /\ a4{1}.[3] = a_3_32{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2} /\
    cont{1} = cont_7{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2} /\
    cont{1} = cont_7{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2} /\
    cont{1} = cont_7{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2} /\
    cont{1} = cont_7{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_x3{1} s_x3{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_33{2} /\
    a{1}.[1] = a_1_33{2} /\
    a{1}.[2] = a_2_33{2} /\
    a{1}.[3] = a_3_33{2} /\
    s_n{1} = s_n_7{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ zero{1} = zero_130{2} /\ r{1}.[1] = r_1_59{2} /\ r{1}.[2] = r_2_90{2} /\ r{1}.[3] = r_3_120{2} /\ r{1}.[4] = r_4_140{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ r{1}.[1] = r_1_59{2} /\ r{1}.[2] = r_2_90{2} /\ r{1}.[3] = r_3_121{2} /\ r{1}.[4] = r_4_142{2} /\ r{1}.[5] = r_5_131{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ r{1}.[1] = r_1_59{2} /\ r{1}.[2] = r_2_90{2} /\ r{1}.[3] = r_3_121{2} /\ r{1}.[4] = r_4_142{2} /\ r{1}.[5] = r_5_132{2} /\ r{1}.[6] = r_6_90{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          a00{1} = x_298{2} /\ a1{1} = x_299{2} /\ a2{1} = x_300{2} /\ a3{1} = x_301{2} /\ cf{1} = cf_672{2} /\ zero{1} = zero_132{2} /\ r{1}.[1] = r_1_60{2} /\ r{1}.[2] = r_2_91{2} /\ r{1}.[3] = r_3_122{2} /\ r{1}.[4] = r_4_143{2} /\ r{1}.[5] = r_5_133{2} /\ r{1}.[6] = r_6_91{2} /\ r{1}.[7] = r_7_60{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          r{1}.[0] = r_0_19{2} /\ r{1}.[1] = r_1_61{2} /\ r{1}.[2] = r_2_92{2} /\ r{1}.[3] = r_3_123{2} /\ r{1}.[4] = r_4_144{2} /\ r{1}.[5] = r_5_134{2} /\ r{1}.[6] = r_6_92{2} /\ r{1}.[7] = r_7_61{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          m0{1} = m_rdx_136{2} /\ zero0{1} = zero_133{2} /\ r00{1} = r0_80{2} /\ r1{1} = r1_101{2} /\ r2{1} = r2_81{2} /\ r3{1} = r3_81{2} /\ r4{1} = x_306{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_7{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_7{2} /\
          a4{1}.[0] = a_0_32{2} /\ a4{1}.[1] = a_1_32{2} /\ a4{1}.[2] = a_2_32{2} /\ a4{1}.[3] = a_3_32{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 29: MUL s_x3 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_36{2} /\
    t{1}.[1] = a_1_36{2} /\
    t{1}.[2] = a_2_36{2} /\
    t{1}.[3] = a_3_36{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a1{1} = a1_9{2} /\ a2{1} = a2_9{2} /\ a3{1} = a3_9{2} /\ b{1} = s_x3{1} /\ b_9{2} = s_x3{2} /\ r{1}.[0] = r_0_20{2} /\ r{1}.[1] = r_1_63{2} /\ r{1}.[2] = r_2_94{2} /\ r{1}.[3] = r_3_125{2} /\ r{1}.[4] = r_4_146{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a2{1} = a2_9{2} /\ a3{1} = a3_9{2} /\ b{1} = s_x3{1} /\ b_9{2} = s_x3{2} /\ r{1}.[0] = r_0_20{2} /\ r{1}.[1] = r_1_64{2} /\ r{1}.[2] = r_2_96{2} /\ r{1}.[3] = r_3_127{2} /\ r{1}.[4] = r_4_148{2} /\ r{1}.[5] = r_5_137{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a3{1} = a3_9{2} /\ b{1} = s_x3{1} /\ b_9{2} = s_x3{2} /\ r{1}.[0] = r_0_20{2} /\ r{1}.[1] = r_1_64{2} /\ r{1}.[2] = r_2_97{2} /\ r{1}.[3] = r_3_129{2} /\ r{1}.[4] = r_4_150{2} /\ r{1}.[5] = r_5_139{2} /\ r{1}.[6] = r_6_95{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_x3{1} s_x3{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    r{1}.[0] = r_0_20{2} /\ r{1}.[1] = r_1_64{2} /\ r{1}.[2] = r_2_97{2} /\ r{1}.[3] = r_3_130{2} /\ r{1}.[4] = r_4_152{2} /\ r{1}.[5] = r_5_141{2} /\ r{1}.[6] = r_6_97{2} /\ r{1}.[7] = r_7_64{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x3.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_x3 h_s_tmp h_s_x22 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    m0{1} = m_rdx_141{2} /\ zero0{1} = zero_140{2} /\
    r00{1} = r0_84{2} /\ r1{1} = r1_106{2} /\ r2{1} = r2_85{2} /\
    r3{1} = r3_85{2} /\ r4{1} = x_327{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a4{1}.[0] = a_0_34{2} /\ a4{1}.[1] = a_1_34{2} /\
    a4{1}.[2] = a_2_34{2} /\ a4{1}.[3] = a_3_34{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 30: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    t{1}.[0] = a_0_36{2} /\
    t{1}.[1] = a_1_36{2} /\
    t{1}.[2] = a_2_36{2} /\
    t{1}.[3] = a_3_36{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ zero{1} = zero_143{2} /\ r{1}.[1] = r_1_65{2} /\ r{1}.[2] = r_2_99{2} /\ r{1}.[3] = r_3_132{2} /\ r{1}.[4] = r_4_154{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ r{1}.[1] = r_1_65{2} /\ r{1}.[2] = r_2_99{2} /\ r{1}.[3] = r_3_133{2} /\ r{1}.[4] = r_4_156{2} /\ r{1}.[5] = r_5_144{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ r{1}.[1] = r_1_65{2} /\ r{1}.[2] = r_2_99{2} /\ r{1}.[3] = r_3_133{2} /\ r{1}.[4] = r_4_156{2} /\ r{1}.[5] = r_5_145{2} /\ r{1}.[6] = r_6_99{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ cf{1} = cf_738{2} /\ zero{1} = zero_145{2} /\ r{1}.[1] = r_1_66{2} /\ r{1}.[2] = r_2_100{2} /\ r{1}.[3] = r_3_134{2} /\ r{1}.[4] = r_4_157{2} /\ r{1}.[5] = r_5_146{2} /\ r{1}.[6] = r_6_100{2} /\ r{1}.[7] = r_7_66{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      r{1}.[0] = r_0_21{2} /\ r{1}.[1] = r_1_67{2} /\ r{1}.[2] = r_2_101{2} /\ r{1}.[3] = r_3_135{2} /\ r{1}.[4] = r_4_158{2} /\ r{1}.[5] = r_5_147{2} /\ r{1}.[6] = r_6_101{2} /\ r{1}.[7] = r_7_67{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      m0{1} = m_rdx_149{2} /\ zero0{1} = zero_146{2} /\ r00{1} = r0_88{2} /\ r1{1} = r1_111{2} /\ r2{1} = r2_89{2} /\ r3{1} = r3_89{2} /\ r4{1} = x_336{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
      a4{1}.[0] = a_0_35{2} /\ a4{1}.[1] = a_1_35{2} /\ a4{1}.[2] = a_2_35{2} /\ a4{1}.[3] = a_3_35{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2} /\
    cont{1} = cont_8{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2} /\
    cont{1} = cont_8{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2} /\
    cont{1} = cont_8{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2} /\
    cont{1} = cont_8{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    eq4_b32 s_x22{1} s_x22{2} /\
    a{1}.[0] = a_0_36{2} /\
    a{1}.[1] = a_1_36{2} /\
    a{1}.[2] = a_2_36{2} /\
    a{1}.[3] = a_3_36{2} /\
    s_n{1} = s_n_8{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ zero{1} = zero_143{2} /\ r{1}.[1] = r_1_65{2} /\ r{1}.[2] = r_2_99{2} /\ r{1}.[3] = r_3_132{2} /\ r{1}.[4] = r_4_154{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ r{1}.[1] = r_1_65{2} /\ r{1}.[2] = r_2_99{2} /\ r{1}.[3] = r_3_133{2} /\ r{1}.[4] = r_4_156{2} /\ r{1}.[5] = r_5_144{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ r{1}.[1] = r_1_65{2} /\ r{1}.[2] = r_2_99{2} /\ r{1}.[3] = r_3_133{2} /\ r{1}.[4] = r_4_156{2} /\ r{1}.[5] = r_5_145{2} /\ r{1}.[6] = r_6_99{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          a00{1} = x_328{2} /\ a1{1} = x_329{2} /\ a2{1} = x_330{2} /\ a3{1} = x_331{2} /\ cf{1} = cf_738{2} /\ zero{1} = zero_145{2} /\ r{1}.[1] = r_1_66{2} /\ r{1}.[2] = r_2_100{2} /\ r{1}.[3] = r_3_134{2} /\ r{1}.[4] = r_4_157{2} /\ r{1}.[5] = r_5_146{2} /\ r{1}.[6] = r_6_100{2} /\ r{1}.[7] = r_7_66{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          r{1}.[0] = r_0_21{2} /\ r{1}.[1] = r_1_67{2} /\ r{1}.[2] = r_2_101{2} /\ r{1}.[3] = r_3_135{2} /\ r{1}.[4] = r_4_158{2} /\ r{1}.[5] = r_5_147{2} /\ r{1}.[6] = r_6_101{2} /\ r{1}.[7] = r_7_67{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          m0{1} = m_rdx_149{2} /\ zero0{1} = zero_146{2} /\ r00{1} = r0_88{2} /\ r1{1} = r1_111{2} /\ r2{1} = r2_89{2} /\ r3{1} = r3_89{2} /\ r4{1} = x_336{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_8{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\ s_n{1} = s_n_8{2} /\
          a4{1}.[0] = a_0_35{2} /\ a4{1}.[1] = a_1_35{2} /\ a4{1}.[2] = a_2_35{2} /\ a4{1}.[3] = a_3_35{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 31: MUL s_x22 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_39{2} /\
    t{1}.[1] = a_1_39{2} /\
    t{1}.[2] = a_2_39{2} /\
    t{1}.[3] = a_3_39{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a1{1} = a1_10{2} /\ a2{1} = a2_10{2} /\ a3{1} = a3_10{2} /\ b{1} = s_x22{1} /\ b_10{2} = s_x22{2} /\ r{1}.[0] = r_0_22{2} /\ r{1}.[1] = r_1_69{2} /\ r{1}.[2] = r_2_103{2} /\ r{1}.[3] = r_3_137{2} /\ r{1}.[4] = r_4_160{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a2{1} = a2_10{2} /\ a3{1} = a3_10{2} /\ b{1} = s_x22{1} /\ b_10{2} = s_x22{2} /\ r{1}.[0] = r_0_22{2} /\ r{1}.[1] = r_1_70{2} /\ r{1}.[2] = r_2_105{2} /\ r{1}.[3] = r_3_139{2} /\ r{1}.[4] = r_4_162{2} /\ r{1}.[5] = r_5_150{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    a3{1} = a3_10{2} /\ b{1} = s_x22{1} /\ b_10{2} = s_x22{2} /\ r{1}.[0] = r_0_22{2} /\ r{1}.[1] = r_1_70{2} /\ r{1}.[2] = r_2_106{2} /\ r{1}.[3] = r_3_141{2} /\ r{1}.[4] = r_4_164{2} /\ r{1}.[5] = r_5_152{2} /\ r{1}.[6] = r_6_104{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ eq4_b32 s_x22{1} s_x22{2} /\
    r{1}.[0] = r_0_22{2} /\ r{1}.[1] = r_1_70{2} /\ r{1}.[2] = r_2_106{2} /\ r{1}.[3] = r_3_142{2} /\ r{1}.[4] = r_4_166{2} /\ r{1}.[5] = r_5_154{2} /\ r{1}.[6] = r_6_106{2} /\ r{1}.[7] = r_7_70{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x22.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp h_s_x22 ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    m0{1} = m_rdx_154{2} /\ zero0{1} = zero_153{2} /\
    r00{1} = r0_92{2} /\ r1{1} = r1_116{2} /\ r2{1} = r2_93{2} /\
    r3{1} = r3_93{2} /\ r4{1} = x_357{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a4{1}.[0] = a_0_37{2} /\ a4{1}.[1] = a_1_37{2} /\
    a4{1}.[2] = a_2_37{2} /\ a4{1}.[3] = a_3_37{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 32: SQR_N *)
seq 2 131 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_39{2} /\
    t{1}.[1] = a_1_39{2} /\
    t{1}.[2] = a_2_39{2} /\
    t{1}.[3] = a_3_39{2}
).
  inline Secp256k1_fp.M.fp_sqr_n.
  seq 5 2 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2}
  ); first by wp; skip => />.
  seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2}
  ).
    inline *.
    seq 39 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ zero{1} = zero_156{2} /\ r{1}.[1] = r_1_71{2} /\ r{1}.[2] = r_2_108{2} /\ r{1}.[3] = r_3_144{2} /\ r{1}.[4] = r_4_168{2}
    ); first by wp; skip => />.
    seq 28 12 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ r{1}.[1] = r_1_71{2} /\ r{1}.[2] = r_2_108{2} /\ r{1}.[3] = r_3_145{2} /\ r{1}.[4] = r_4_170{2} /\ r{1}.[5] = r_5_157{2}
    ); first by wp; skip => />.
    seq 14 7 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ r{1}.[1] = r_1_71{2} /\ r{1}.[2] = r_2_108{2} /\ r{1}.[3] = r_3_145{2} /\ r{1}.[4] = r_4_170{2} /\ r{1}.[5] = r_5_158{2} /\ r{1}.[6] = r_6_108{2}
    ); first by wp; skip => />.
    seq 23 9 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ cf{1} = cf_804{2} /\ zero{1} = zero_158{2} /\ r{1}.[1] = r_1_72{2} /\ r{1}.[2] = r_2_109{2} /\ r{1}.[3] = r_3_146{2} /\ r{1}.[4] = r_4_171{2} /\ r{1}.[5] = r_5_159{2} /\ r{1}.[6] = r_6_109{2} /\ r{1}.[7] = r_7_72{2}
    ); first by wp; skip => />.
    seq 47 19 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      r{1}.[0] = r_0_23{2} /\ r{1}.[1] = r_1_73{2} /\ r{1}.[2] = r_2_110{2} /\ r{1}.[3] = r_3_147{2} /\ r{1}.[4] = r_4_172{2} /\ r{1}.[5] = r_5_160{2} /\ r{1}.[6] = r_6_110{2} /\ r{1}.[7] = r_7_73{2}
    ); first by wp; skip => />.
    seq 42 29 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      m0{1} = m_rdx_162{2} /\ zero0{1} = zero_159{2} /\ r00{1} = r0_96{2} /\ r1{1} = r1_121{2} /\ r2{1} = r2_97{2} /\ r3{1} = r3_97{2} /\ r4{1} = x_366{2}
    ); first by wp; skip => />.
    seq 19 15 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
      a4{1}.[0] = a_0_38{2} /\ a4{1}.[1] = a_1_38{2} /\ a4{1}.[2] = a_2_38{2} /\ a4{1}.[3] = a_3_38{2}
    ); first by wp; skip => />.
    by wp; skip => />.
  seq 5 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2} /\
    cont{1} = cont_9{2}
  ); first by wp; skip => />.
  seq 1 1 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2} /\
    cont{1} = cont_9{2}
  ).
    while (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2} /\
    cont{1} = cont_9{2}
    ).
      seq 1 1 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2} /\
    cont{1} = cont_9{2}
      ); first by wp; skip => />.
      seq 1 121 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_x2{1} s_x2{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    a{1}.[0] = a_0_39{2} /\
    a{1}.[1] = a_1_39{2} /\
    a{1}.[2] = a_2_39{2} /\
    a{1}.[3] = a_3_39{2} /\
    s_n{1} = s_n_9{2}
      ).
        inline *.
        seq 39 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ zero{1} = zero_156{2} /\ r{1}.[1] = r_1_71{2} /\ r{1}.[2] = r_2_108{2} /\ r{1}.[3] = r_3_144{2} /\ r{1}.[4] = r_4_168{2}
        ); first by wp; skip => />.
        seq 28 12 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ r{1}.[1] = r_1_71{2} /\ r{1}.[2] = r_2_108{2} /\ r{1}.[3] = r_3_145{2} /\ r{1}.[4] = r_4_170{2} /\ r{1}.[5] = r_5_157{2}
        ); first by wp; skip => />.
        seq 14 7 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ r{1}.[1] = r_1_71{2} /\ r{1}.[2] = r_2_108{2} /\ r{1}.[3] = r_3_145{2} /\ r{1}.[4] = r_4_170{2} /\ r{1}.[5] = r_5_158{2} /\ r{1}.[6] = r_6_108{2}
        ); first by wp; skip => />.
        seq 23 9 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          a00{1} = x_358{2} /\ a1{1} = x_359{2} /\ a2{1} = x_360{2} /\ a3{1} = x_361{2} /\ cf{1} = cf_804{2} /\ zero{1} = zero_158{2} /\ r{1}.[1] = r_1_72{2} /\ r{1}.[2] = r_2_109{2} /\ r{1}.[3] = r_3_146{2} /\ r{1}.[4] = r_4_171{2} /\ r{1}.[5] = r_5_159{2} /\ r{1}.[6] = r_6_109{2} /\ r{1}.[7] = r_7_72{2}
        ); first by wp; skip => />.
        seq 47 19 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          r{1}.[0] = r_0_23{2} /\ r{1}.[1] = r_1_73{2} /\ r{1}.[2] = r_2_110{2} /\ r{1}.[3] = r_3_147{2} /\ r{1}.[4] = r_4_172{2} /\ r{1}.[5] = r_5_160{2} /\ r{1}.[6] = r_6_110{2} /\ r{1}.[7] = r_7_73{2}
        ); first by wp; skip => />.
        seq 42 29 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          m0{1} = m_rdx_162{2} /\ zero0{1} = zero_159{2} /\ r00{1} = r0_96{2} /\ r1{1} = r1_121{2} /\ r2{1} = r2_97{2} /\ r3{1} = r3_97{2} /\ r4{1} = x_366{2}
        ); first by wp; skip => />.
        seq 19 15 : (
          ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf_9{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\ s_n{1} = s_n_9{2} /\
          a4{1}.[0] = a_0_38{2} /\ a4{1}.[1] = a_1_38{2} /\ a4{1}.[2] = a_2_38{2} /\ a4{1}.[3] = a_3_38{2}
        ); first by wp; skip => />.
        by wp; skip => />.
      by wp; skip => />.
    by skip => />.
  by wp; skip => />.

(* Block 33: MUL s_x2 *)
seq 1 154 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_41{2} /\
    t{1}.[1] = a_1_41{2} /\
    t{1}.[2] = a_2_41{2} /\
    t{1}.[3] = a_3_41{2}
).
  inline *.
  seq 54 23 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a1{1} = a1_11{2} /\ a2{1} = a2_11{2} /\ a3{1} = a3_11{2} /\ b{1} = s_x2{1} /\ b_11{2} = s_x2{2} /\ r{1}.[0] = r_0_24{2} /\ r{1}.[1] = r_1_75{2} /\ r{1}.[2] = r_2_112{2} /\ r{1}.[3] = r_3_149{2} /\ r{1}.[4] = r_4_174{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp ht0 ht1 ht2 ht3.
    have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp ht0 ht1 ht2 ht3 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a2{1} = a2_11{2} /\ a3{1} = a3_11{2} /\ b{1} = s_x2{1} /\ b_11{2} = s_x2{2} /\ r{1}.[0] = r_0_24{2} /\ r{1}.[1] = r_1_76{2} /\ r{1}.[2] = r_2_114{2} /\ r{1}.[3] = r_3_151{2} /\ r{1}.[4] = r_4_176{2} /\ r{1}.[5] = r_5_163{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp ha1 ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp ha1 ha2 ha3 hr0 hr1 hr2 hr3 hr4 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a3{1} = a3_11{2} /\ b{1} = s_x2{1} /\ b_11{2} = s_x2{2} /\ r{1}.[0] = r_0_24{2} /\ r{1}.[1] = r_1_76{2} /\ r{1}.[2] = r_2_115{2} /\ r{1}.[3] = r_3_153{2} /\ r{1}.[4] = r_4_178{2} /\ r{1}.[5] = r_5_165{2} /\ r{1}.[6] = r_6_113{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp ha2 ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp ha2 ha3 hr0 hr1 hr2 hr3 hr4 hr5 => />.
  seq 54 24 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_x2{1} s_x2{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    r{1}.[0] = r_0_24{2} /\ r{1}.[1] = r_1_76{2} /\ r{1}.[2] = r_2_115{2} /\ r{1}.[3] = r_3_154{2} /\ r{1}.[4] = r_4_180{2} /\ r{1}.[5] = r_5_167{2} /\ r{1}.[6] = r_6_115{2} /\ r{1}.[7] = r_7_76{2}
  ).
    wp; skip => &1 &2 [#] hm hrp hmsf h_s_a h_s_x2 h_s_tmp ha3 hb1 hb2 hr0 hr1 hr2 hr3 hr4 hr5 hr6.
    rewrite hb1 hb2; have [-> [-> [-> ->]]] := h_s_x2.
    by move: hm hrp hmsf h_s_a h_s_x2 h_s_tmp ha3 hr0 hr1 hr2 hr3 hr4 hr5 hr6 => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    m0{1} = m_rdx_167{2} /\ zero0{1} = zero_166{2} /\
    r00{1} = r0_100{2} /\ r1{1} = r1_126{2} /\ r2{1} = r2_101{2} /\
    r3{1} = r3_101{2} /\ r4{1} = x_387{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a4{1}.[0] = a_0_40{2} /\ a4{1}.[1] = a_1_40{2} /\
    a4{1}.[2] = a_2_40{2} /\ a4{1}.[3] = a_3_40{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 34: SQR *)
seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_43{2} /\
    t{1}.[1] = a_1_43{2} /\
    t{1}.[2] = a_2_43{2} /\
    t{1}.[3] = a_3_43{2}
).
  inline *.
  seq 39 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_388{2} /\ a1{1} = x_389{2} /\ a2{1} = x_390{2} /\ a3{1} = x_391{2} /\ zero{1} = zero_169{2} /\ r{1}.[1] = r_1_77{2} /\ r{1}.[2] = r_2_117{2} /\ r{1}.[3] = r_3_156{2} /\ r{1}.[4] = r_4_182{2}
  ); first by wp; skip => />.
  seq 28 12 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_388{2} /\ a1{1} = x_389{2} /\ a2{1} = x_390{2} /\ a3{1} = x_391{2} /\ r{1}.[1] = r_1_77{2} /\ r{1}.[2] = r_2_117{2} /\ r{1}.[3] = r_3_157{2} /\ r{1}.[4] = r_4_184{2} /\ r{1}.[5] = r_5_170{2}
  ); first by wp; skip => />.
  seq 14 7 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_388{2} /\ a1{1} = x_389{2} /\ a2{1} = x_390{2} /\ a3{1} = x_391{2} /\ r{1}.[1] = r_1_77{2} /\ r{1}.[2] = r_2_117{2} /\ r{1}.[3] = r_3_157{2} /\ r{1}.[4] = r_4_184{2} /\ r{1}.[5] = r_5_171{2} /\ r{1}.[6] = r_6_117{2}
  ); first by wp; skip => />.
  seq 23 9 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_388{2} /\ a1{1} = x_389{2} /\ a2{1} = x_390{2} /\ a3{1} = x_391{2} /\ cf{1} = cf_870{2} /\ zero{1} = zero_171{2} /\ r{1}.[1] = r_1_78{2} /\ r{1}.[2] = r_2_118{2} /\ r{1}.[3] = r_3_158{2} /\ r{1}.[4] = r_4_185{2} /\ r{1}.[5] = r_5_172{2} /\ r{1}.[6] = r_6_118{2} /\ r{1}.[7] = r_7_78{2}
  ); first by wp; skip => />.
  seq 47 19 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    r{1}.[0] = r_0_25{2} /\ r{1}.[1] = r_1_79{2} /\ r{1}.[2] = r_2_119{2} /\ r{1}.[3] = r_3_159{2} /\ r{1}.[4] = r_4_186{2} /\ r{1}.[5] = r_5_173{2} /\ r{1}.[6] = r_6_119{2} /\ r{1}.[7] = r_7_79{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    m0{1} = m_rdx_175{2} /\ zero0{1} = zero_172{2} /\ r00{1} = r0_104{2} /\ r1{1} = r1_131{2} /\ r2{1} = r2_105{2} /\ r3{1} = r3_105{2} /\ r4{1} = x_396{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a4{1}.[0] = a_0_42{2} /\ a4{1}.[1] = a_1_42{2} /\ a4{1}.[2] = a_2_42{2} /\ a4{1}.[3] = a_3_42{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 35: SQR *)
seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_45{2} /\
    t{1}.[1] = a_1_45{2} /\
    t{1}.[2] = a_2_45{2} /\
    t{1}.[3] = a_3_45{2}
).
  inline *.
  seq 39 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_397{2} /\ a1{1} = x_398{2} /\ a2{1} = x_399{2} /\ a3{1} = x_400{2} /\ zero{1} = zero_175{2} /\ r{1}.[1] = r_1_80{2} /\ r{1}.[2] = r_2_121{2} /\ r{1}.[3] = r_3_161{2} /\ r{1}.[4] = r_4_188{2}
  ); first by wp; skip => />.
  seq 28 12 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_397{2} /\ a1{1} = x_398{2} /\ a2{1} = x_399{2} /\ a3{1} = x_400{2} /\ r{1}.[1] = r_1_80{2} /\ r{1}.[2] = r_2_121{2} /\ r{1}.[3] = r_3_162{2} /\ r{1}.[4] = r_4_190{2} /\ r{1}.[5] = r_5_176{2}
  ); first by wp; skip => />.
  seq 14 7 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_397{2} /\ a1{1} = x_398{2} /\ a2{1} = x_399{2} /\ a3{1} = x_400{2} /\ r{1}.[1] = r_1_80{2} /\ r{1}.[2] = r_2_121{2} /\ r{1}.[3] = r_3_162{2} /\ r{1}.[4] = r_4_190{2} /\ r{1}.[5] = r_5_177{2} /\ r{1}.[6] = r_6_121{2}
  ); first by wp; skip => />.
  seq 23 9 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_397{2} /\ a1{1} = x_398{2} /\ a2{1} = x_399{2} /\ a3{1} = x_400{2} /\ cf{1} = cf_901{2} /\ zero{1} = zero_177{2} /\ r{1}.[1] = r_1_81{2} /\ r{1}.[2] = r_2_122{2} /\ r{1}.[3] = r_3_163{2} /\ r{1}.[4] = r_4_191{2} /\ r{1}.[5] = r_5_178{2} /\ r{1}.[6] = r_6_122{2} /\ r{1}.[7] = r_7_81{2}
  ); first by wp; skip => />.
  seq 47 19 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    r{1}.[0] = r_0_26{2} /\ r{1}.[1] = r_1_82{2} /\ r{1}.[2] = r_2_123{2} /\ r{1}.[3] = r_3_164{2} /\ r{1}.[4] = r_4_192{2} /\ r{1}.[5] = r_5_179{2} /\ r{1}.[6] = r_6_123{2} /\ r{1}.[7] = r_7_82{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    m0{1} = m_rdx_183{2} /\ zero0{1} = zero_178{2} /\ r00{1} = r0_108{2} /\ r1{1} = r1_136{2} /\ r2{1} = r2_109{2} /\ r3{1} = r3_109{2} /\ r4{1} = x_405{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a4{1}.[0] = a_0_44{2} /\ a4{1}.[1] = a_1_44{2} /\ a4{1}.[2] = a_2_44{2} /\ a4{1}.[3] = a_3_44{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 36: COPY s_tmp *)
seq 2 4 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    t{1}.[0] = a_0_45{2} /\
    t{1}.[1] = a_1_45{2} /\
    t{1}.[2] = a_2_45{2} /\
    t{1}.[3] = a_3_45{2}
).
  rcondt {1} 2; [by move=> &m; wp; skip |];
  rcondt {1} 4; [by move=> &m; wp; skip |];
  rcondt {1} 6; [by move=> &m; wp; skip |];
  rcondt {1} 8; [by move=> &m; wp; skip |];
  rcondf {1} 10; [by move=> &m; wp; skip |].
  by wp; skip => /> *; rewrite /eq4_b32 !BArray32.get_set64E_eq !BArray32.get_set64E_neq.

(* Block 37: CHK_SQR *)
seq 1 121 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\
    eq4_b32 s_a{1} s_a{2} /\
    eq4_b32 s_tmp{1} s_tmp{2} /\
    chk{1}.[0] = chk_0_0{2} /\
    chk{1}.[1] = chk_1_0{2} /\
    chk{1}.[2] = chk_2_0{2} /\
    chk{1}.[3] = chk_3_0{2}
).
  inline *.
  seq 39 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_406{2} /\ a1{1} = x_407{2} /\ a2{1} = x_408{2} /\ a3{1} = x_409{2} /\ zero{1} = zero_181{2} /\ r{1}.[1] = r_1_83{2} /\ r{1}.[2] = r_2_125{2} /\ r{1}.[3] = r_3_166{2} /\ r{1}.[4] = r_4_194{2}
  ); first by wp; skip => />.
  seq 28 12 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_406{2} /\ a1{1} = x_407{2} /\ a2{1} = x_408{2} /\ a3{1} = x_409{2} /\ r{1}.[1] = r_1_83{2} /\ r{1}.[2] = r_2_125{2} /\ r{1}.[3] = r_3_167{2} /\ r{1}.[4] = r_4_196{2} /\ r{1}.[5] = r_5_182{2}
  ); first by wp; skip => />.
  seq 14 7 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_406{2} /\ a1{1} = x_407{2} /\ a2{1} = x_408{2} /\ a3{1} = x_409{2} /\ r{1}.[1] = r_1_83{2} /\ r{1}.[2] = r_2_125{2} /\ r{1}.[3] = r_3_167{2} /\ r{1}.[4] = r_4_196{2} /\ r{1}.[5] = r_5_183{2} /\ r{1}.[6] = r_6_125{2}
  ); first by wp; skip => />.
  seq 23 9 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a0{1} = x_406{2} /\ a1{1} = x_407{2} /\ a2{1} = x_408{2} /\ a3{1} = x_409{2} /\ cf{1} = cf_932{2} /\ zero{1} = zero_183{2} /\ r{1}.[1] = r_1_84{2} /\ r{1}.[2] = r_2_126{2} /\ r{1}.[3] = r_3_168{2} /\ r{1}.[4] = r_4_197{2} /\ r{1}.[5] = r_5_184{2} /\ r{1}.[6] = r_6_126{2} /\ r{1}.[7] = r_7_84{2}
  ); first by wp; skip => />.
  seq 47 19 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    r{1}.[0] = r_0_27{2} /\ r{1}.[1] = r_1_85{2} /\ r{1}.[2] = r_2_127{2} /\ r{1}.[3] = r_3_169{2} /\ r{1}.[4] = r_4_198{2} /\ r{1}.[5] = r_5_185{2} /\ r{1}.[6] = r_6_127{2} /\ r{1}.[7] = r_7_85{2}
  ); first by wp; skip => />.
  seq 42 29 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    m0{1} = m_rdx_191{2} /\ zero0{1} = zero_184{2} /\ r00{1} = r0_112{2} /\ r1{1} = r1_141{2} /\ r2{1} = r2_113{2} /\ r3{1} = r3_113{2} /\ r4{1} = x_414{2}
  ); first by wp; skip => />.
  seq 19 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_10{2} /\ eq4_b32 s_a{1} s_a{2} /\ eq4_b32 s_tmp{1} s_tmp{2} /\
    a4{1}.[0] = chk_0{2} /\ a4{1}.[1] = chk_1{2} /\ a4{1}.[2] = chk_2{2} /\ a4{1}.[3] = chk_3{2}
  ); first by wp; skip => />.
  by wp; skip => />.

(* Block 38: TAIL *)
rcondt {1} 19; [by move=> &m; wp; skip |];
rcondt {1} 23; [by move=> &m; wp; skip |];
rcondt {1} 27; [by move=> &m; wp; skip |];
rcondt {1} 31; [by move=> &m; wp; skip |];
rcondf {1} 35; [by move=> &m; wp; skip |].
wp; skip => &1 &2 [#] hm hrp hmsf hsa htmp hc0 hc1 hc2 hc3.
have [-> [-> [-> ->]]] := hsa.
have [-> [-> [-> ->]]] := htmp.
by rewrite hm hrp hmsf hc0 hc1 hc2 hc3 /=.
qed.

lemma sfj_k1_fp_sqrt_pub_low_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fp_low.M.sfj_k1_fp_sqrt_pub :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_K1 /\
    (res = W64.one \/ res = W64.zero) /\
    (res = W64.one <=> exists y, (y * y) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
    (res = W64.one => (load4_val Glob.mem rp0 * load4_val Glob.mem rp0) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
    (res = W64.zero => load4_val Glob.mem rp0 = 0) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap; bypr => &m; split; first by done.
  move=> [#] hm hr ha.
  have <- :
    Pr[Secp256k1_fp.M.sfj_k1_fp_sqrt_pub(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       (res = W64.one \/ res = W64.zero) /\
       (res = W64.one <=> exists y, (y * y) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
       (res = W64.one => (load4_val Glob.mem rp0 * load4_val Glob.mem rp0) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
       (res = W64.zero => load4_val Glob.mem rp0 = 0) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fp_low.M.sfj_k1_fp_sqrt_pub(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_K1 /\
       (res = W64.one \/ res = W64.zero) /\
       (res = W64.one <=> exists y, (y * y) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
       (res = W64.one => (load4_val Glob.mem rp0 * load4_val Glob.mem rp0) %% P_K1 = load4_val m0 ap0 %% P_K1) /\
       (res = W64.zero => load4_val Glob.mem rp0 = 0) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fp_sqrt_pub_low_equiv => //=.
  - by byphoare (sfj_k1_fp_sqrt_pub_spec m0 rp0 ap0 hrp hap) => //=.
qed.
