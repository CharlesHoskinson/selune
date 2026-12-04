require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array5 BArray40.
require import Common LoweringCommon P256_fp_mont P256_fp_mont_low P256_fp_mont_proof P256_fp_sqrt_proof P256_fp_inv_proof.

pred eq5_b40 (a : W64.t Array5.t) (b : BArray40.t) =
  BArray40.get64 b 0 = a.[0] /\
  BArray40.get64 b 1 = a.[1] /\
  BArray40.get64 b 2 = a.[2] /\
  BArray40.get64 b 3 = a.[3] /\
  BArray40.get64 b 4 = a.[4].

lemma sfj_p256_fp_inv_ct_low_equiv :
  equiv [ P256_fp_mont.M.sfj_p256_fp_inv_ct ~ P256_fp_mont_low.M.sfj_p256_fp_inv_ct :
    ={Glob.mem, outp, ap} ==> ={Glob.mem}
  ].
proof.
  proc.
  seq 17 40 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\
    x0{1} = x0{2} /\ x1{1} = x1{2} /\ x2{1} = x2{2} /\ x3{1} = x3{2} /\ m62{1} = m62{2}
  ); first by wp; skip => />.
  seq 27 28 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\
    eq5_b40 sg{1} sg{2}
  ); first by wp; skip => &1 &2; rewrite /eq5_b40 //= => />.
  seq 10 14 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\
    eq5_b40 sg{1} sg{2} /\ eq5_b40 sf{1} sf{2}
  ); first by wp; skip => &1 &2; rewrite /eq5_b40 //= => />.
  seq 6 7 : (
    ={Glob.mem} /\ outp{1} = outp_1{2} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\
    t1{1} = t1_20{2} /\
    eq5_b40 sg{1} sg{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sd{1} sd{2}
  ); first by wp; skip => &1 &2; rewrite /eq5_b40 //= => />.
  seq 11 13 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ loop_b{1} = loop_b{2} /\ s_zeta{1} = s_zeta{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2});
    first by wp; skip => &1 &2; rewrite /eq5_b40 w64_of_int_neg1 //= => />.
  seq 1 1 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ loop_b{1} = loop_b{2} /\ s_zeta{1} = s_zeta{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}).
  - while (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ loop_b{1} = loop_b{2} /\ s_zeta{1} = s_zeta{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}); last by skip => />.
    seq 5 15 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\
      s_batch{1} = s_batch{2} /\ zeta_0{1} = zeta_1{2} /\
      u{1} = u_1{2} /\ v{1} = v_1{2} /\ q{1} = q_0{2} /\ r{1} = r_0{2} /\
      eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_safegcd62_divsteps_half;
      seq 16 13 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf{2} /\
        s_batch{1} = s_batch{2} /\ loop_c{1} = loop_c{2} /\
        zeta_00{1} = zeta_1{2} /\ f{1} = f_0{2} /\ g{1} = g_1{2} /\
        u0{1} = u_1{2} /\ v0{1} = v_1{2} /\ q0{1} = q_0{2} /\ r0{1} = r_0{2} /\ cnt{1} = cnt{2} /\
        eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2; rewrite /= /eq5_b40 => /> h00 h01 h02 h03 h04 h10 h11 h12 h13 h14; rewrite h00 h10 //=
      | seq 1 1 : (
          ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf{2} /\
          s_batch{1} = s_batch{2} /\ loop_c{1} = loop_c{2} /\
          zeta_00{1} = zeta_1{2} /\ f{1} = f_0{2} /\ g{1} = g_1{2} /\
          u0{1} = u_1{2} /\ v0{1} = v_1{2} /\ q0{1} = q_0{2} /\ r0{1} = r_0{2} /\ cnt{1} = cnt{2} /\
          eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
        ); [
          while (
            ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf{2} /\
            s_batch{1} = s_batch{2} /\ loop_c{1} = loop_c{2} /\
            zeta_00{1} = zeta_1{2} /\ f{1} = f_0{2} /\ g{1} = g_1{2} /\
            u0{1} = u_1{2} /\ v0{1} = v_1{2} /\ q0{1} = q_0{2} /\ r0{1} = r_0{2} /\ cnt{1} = cnt{2} /\
            eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
          ); [
            seq 15 15 : (
              ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf{2} /\
              s_batch{1} = s_batch{2} /\ loop_c{1} = loop_c{2} /\
              zeta_00{1} = zeta_1{2} /\ f{1} = f_0{2} /\ g{1} = g_1{2} /\
              u0{1} = u_1{2} /\ v0{1} = v_1{2} /\ q0{1} = q_0{2} /\ r0{1} = r_0{2} /\ cnt{1} = cnt{2} /\
              c1_m{1} = c1_m_0{2} /\ nc1_m{1} = nc1_m_0{2} /\ m_add{1} = m_add_1{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
            ); [
              by wp; skip => />
            | seq 11 11 : (
                ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf{2} /\
                s_batch{1} = s_batch{2} /\ loop_c{1} = loop_c{2} /\
                zeta_00{1} = zeta_1{2} /\ f{1} = f_0{2} /\ g{1} = g_1{2} /\
                u0{1} = u_1{2} /\ v0{1} = v_1{2} /\ q0{1} = q_0{2} /\ r0{1} = r_0{2} /\ cnt{1} = cnt{2} /\
                c1_m{1} = c1_m_0{2} /\ nc1_m{1} = nc1_m_0{2} /\ m_add{1} = m_add_1{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
              ); [
                by wp; skip => />
              | seq 11 11 : (
                  ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf{2} /\
                  s_batch{1} = s_batch{2} /\ loop_c{1} = loop_c{2} /\
                  zeta_00{1} = zeta_1{2} /\ f{1} = f_0{2} /\ g{1} = g_1{2} /\
                  u0{1} = u_1{2} /\ v0{1} = v_1{2} /\ q0{1} = q_0{2} /\ r0{1} = r_0{2} /\ cnt{1} = cnt{2} /\
                  c1_m{1} = c1_m_0{2} /\ nc1_m{1} = nc1_m_0{2} /\ m_add{1} = m_add_1{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
                ); [
                  by wp; skip => />
                | by wp; skip => />
                ]
              ]
            ]
          | by skip => />
          ]
        | by wp; skip => />
        ]
      ]
    ).
    seq 14 33 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = a{2} /\ v{1} = a_0{2} /\ md{1} = a_1{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_sg62_calc_m;
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsf hsg hsd hse;
         have [-> [_ [_ [_ ->]]]] := hsd; have [-> [_ [_ [_ ->]]]] := hse; rewrite /= => />
    ).
    seq 1 118 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_sg62_lin3_p;
      inline {1} P256_fp_mont.M.mac_s128;
      inline {1} P256_fp_mont.M.asr62_s128;
      seq 47 27 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx{2} = sd{2} /\ sy{1} = se{1} /\ sy{2} = se{2} /\ c0{1} = a{2} /\ c1{1} = a_0{2} /\ cm{1} = a_1{2} /\ m620{1} = m62_1{2} /\ hi{1} = acc_hi_3{2} /\ lo{1} = acc_lo_4{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse;
        have [-> _] := hsd; have [-> _] := hse; rewrite /= ?Array5.get_setE /= => />
      |
      seq 41 25 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx{2} = sd{2} /\ sy{1} = se{1} /\ sy{2} = se{2} /\ c0{1} = a{2} /\ c1{1} = a_0{2} /\ cm{1} = a_1{2} /\ m620{1} = m62_1{2} /\ hi{1} = acc_hi_7{2} /\ lo{1} = acc_lo_9{2} /\ BArray40.get64 res_0{2} 0 = res_0{1}.[0] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse;
        have [_ [-> _]] := hsd; have [_ [-> _]] := hse; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 18 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx{2} = sd{2} /\ sy{1} = se{1} /\ sy{2} = se{2} /\ c0{1} = a{2} /\ c1{1} = a_0{2} /\ cm{1} = a_1{2} /\ m620{1} = m62_1{2} /\ hi{1} = acc_hi_10{2} /\ lo{1} = acc_lo_13{2} /\ BArray40.get64 res_0{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_0{2} 1 = res_0{1}.[1] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hsf hsg hsd hse;
        have [_ [_ [-> _]]] := hsd; have [_ [_ [-> _]]] := hse; rewrite /= ?Array5.get_setE /= => />
      |
      seq 41 24 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx{2} = sd{2} /\ sy{1} = se{1} /\ sy{2} = se{2} /\ c0{1} = a{2} /\ c1{1} = a_0{2} /\ cm{1} = a_1{2} /\ m620{1} = m62_1{2} /\ hi{1} = acc_hi_14{2} /\ lo{1} = acc_lo_18{2} /\ BArray40.get64 res_0{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_0{2} 1 = res_0{1}.[1] /\ BArray40.get64 res_0{2} 2 = res_0{1}.[2] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hsf hsg hsd hse;
        have [_ [_ [_ [-> _]]]] := hsd; have [_ [_ [_ [-> _]]]] := hse; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hsf hsg hsd hse;
           have [_ [_ [_ [_ ->]]]] := hsd; have [_ [_ [_ [_ ->]]]] := hse;
           move: hsf hsg hsd hse; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]
    ).
    seq 9 28 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ q{1} = a_10{2} /\ r{1} = a_11{2} /\ me{1} = a_12{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_sg62_calc_m;
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnd;
         have [-> [_ [_ [_ ->]]]] := hsd; have [-> [_ [_ [_ ->]]]] := hse; rewrite /= => />
    ).
    seq 1 118 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2} /\ eq5_b40 sne{1} sne{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_sg62_lin3_p;
      inline {1} P256_fp_mont.M.mac_s128;
      inline {1} P256_fp_mont.M.asr62_s128;
      seq 47 27 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx_0{2} = sd{2} /\ sy{1} = se{1} /\ sy_0{2} = se{2} /\ c0{1} = a_10{2} /\ c1{1} = a_11{2} /\ cm{1} = a_12{2} /\ m620{1} = m62_3{2} /\ hi{1} = acc_hi_22{2} /\ lo{1} = acc_lo_28{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnd;
        have [-> _] := hsd; have [-> _] := hse; rewrite /= ?Array5.get_setE /= => />
      |
      seq 41 25 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx_0{2} = sd{2} /\ sy{1} = se{1} /\ sy_0{2} = se{2} /\ c0{1} = a_10{2} /\ c1{1} = a_11{2} /\ cm{1} = a_12{2} /\ m620{1} = m62_3{2} /\ hi{1} = acc_hi_26{2} /\ lo{1} = acc_lo_33{2} /\ BArray40.get64 res_1{2} 0 = res_0{1}.[0] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnd;
        have [_ [-> _]] := hsd; have [_ [-> _]] := hse; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 18 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx_0{2} = sd{2} /\ sy{1} = se{1} /\ sy_0{2} = se{2} /\ c0{1} = a_10{2} /\ c1{1} = a_11{2} /\ cm{1} = a_12{2} /\ m620{1} = m62_3{2} /\ hi{1} = acc_hi_29{2} /\ lo{1} = acc_lo_37{2} /\ BArray40.get64 res_1{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_1{2} 1 = res_0{1}.[1] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hsf hsg hsd hse hsnd;
        have [_ [_ [-> _]]] := hsd; have [_ [_ [-> _]]] := hse; rewrite /= ?Array5.get_setE /= => />
      |
      seq 41 24 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sd{1} /\ sx_0{2} = sd{2} /\ sy{1} = se{1} /\ sy_0{2} = se{2} /\ c0{1} = a_10{2} /\ c1{1} = a_11{2} /\ cm{1} = a_12{2} /\ m620{1} = m62_3{2} /\ hi{1} = acc_hi_33{2} /\ lo{1} = acc_lo_42{2} /\ BArray40.get64 res_1{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_1{2} 1 = res_0{1}.[1] /\ BArray40.get64 res_1{2} 2 = res_0{1}.[2] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hsf hsg hsd hse hsnd;
        have [_ [_ [_ [-> _]]]] := hsd; have [_ [_ [_ [-> _]]]] := hse; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hsf hsg hsd hse hsnd;
           have [_ [_ [_ [_ ->]]]] := hsd; have [_ [_ [_ [_ ->]]]] := hse;
           move: hsf hsg hsd hse hsnd; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]
    ).
    seq 10 10 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 sne{1} sne{2} );
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnd hsne;
        have [-> [-> [-> [-> ->]]]] := hsnd; move: hsf hsg hse hsne; rewrite /eq5_b40 /= ?Array5.get_setE /= => />.
    seq 10 10 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} );
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsne;
        have [-> [-> [-> [-> ->]]]] := hsne; move: hsf hsg hsd; rewrite /eq5_b40 /= ?Array5.get_setE /= => />.
    seq 2 2 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = a_21{2} /\ v{1} = a_22{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} );
      first by wp; skip => />.
    seq 1 95 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_sg62_lin2;
      inline {1} P256_fp_mont.M.mac_s128;
      inline {1} P256_fp_mont.M.asr62_s128;
      seq 36 21 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_1{2} = sf{2} /\ sy{1} = sg{1} /\ sy_1{2} = sg{2} /\ c0{1} = a_21{2} /\ c1{1} = a_22{2} /\ m620{1} = m62_4{2} /\ hi{1} = acc_hi_40{2} /\ lo{1} = acc_lo_51{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse;
        have [-> _] := hsf; have [-> _] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 19 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_1{2} = sf{2} /\ sy{1} = sg{1} /\ sy_1{2} = sg{2} /\ c0{1} = a_21{2} /\ c1{1} = a_22{2} /\ m620{1} = m62_4{2} /\ hi{1} = acc_hi_43{2} /\ lo{1} = acc_lo_55{2} /\ BArray40.get64 res_2{2} 0 = res_0{1}.[0] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse;
        have [_ [-> _]] := hsf; have [_ [-> _]] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 18 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_1{2} = sf{2} /\ sy{1} = sg{1} /\ sy_1{2} = sg{2} /\ c0{1} = a_21{2} /\ c1{1} = a_22{2} /\ m620{1} = m62_4{2} /\ hi{1} = acc_hi_46{2} /\ lo{1} = acc_lo_59{2} /\ BArray40.get64 res_2{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_2{2} 1 = res_0{1}.[1] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hsf hsg hsd hse;
        have [_ [_ [-> _]]] := hsf; have [_ [_ [-> _]]] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 18 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_1{2} = sf{2} /\ sy{1} = sg{1} /\ sy_1{2} = sg{2} /\ c0{1} = a_21{2} /\ c1{1} = a_22{2} /\ m620{1} = m62_4{2} /\ hi{1} = acc_hi_49{2} /\ lo{1} = acc_lo_63{2} /\ BArray40.get64 res_2{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_2{2} 1 = res_0{1}.[1] /\ BArray40.get64 res_2{2} 2 = res_0{1}.[2] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hsf hsg hsd hse;
        have [_ [_ [_ [-> _]]]] := hsf; have [_ [_ [_ [-> _]]]] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hsf hsg hsd hse;
           have [_ [_ [_ [_ ->]]]] := hsf; have [_ [_ [_ [_ ->]]]] := hsg;
           move: hsf hsg hsd hse; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]
    ).
    seq 2 2 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ q{1} = a_31{2} /\ r{1} = a_32{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2} );
      first by wp; skip => />.
    seq 1 95 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2} /\ eq5_b40 sng{1} sng{2}
    ); first (
      inline {1} P256_fp_mont.M.fp_sg62_lin2;
      inline {1} P256_fp_mont.M.mac_s128;
      inline {1} P256_fp_mont.M.asr62_s128;
      seq 36 21 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_2{2} = sf{2} /\ sy{1} = sg{1} /\ sy_2{2} = sg{2} /\ c0{1} = a_31{2} /\ c1{1} = a_32{2} /\ m620{1} = m62_5{2} /\ hi{1} = acc_hi_55{2} /\ lo{1} = acc_lo_71{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnf;
        have [-> _] := hsf; have [-> _] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 19 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_2{2} = sf{2} /\ sy{1} = sg{1} /\ sy_2{2} = sg{2} /\ c0{1} = a_31{2} /\ c1{1} = a_32{2} /\ m620{1} = m62_5{2} /\ hi{1} = acc_hi_58{2} /\ lo{1} = acc_lo_75{2} /\ BArray40.get64 res_3{2} 0 = res_0{1}.[0] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnf;
        have [_ [-> _]] := hsf; have [_ [-> _]] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 18 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_2{2} = sf{2} /\ sy{1} = sg{1} /\ sy_2{2} = sg{2} /\ c0{1} = a_31{2} /\ c1{1} = a_32{2} /\ m620{1} = m62_5{2} /\ hi{1} = acc_hi_61{2} /\ lo{1} = acc_lo_79{2} /\ BArray40.get64 res_3{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_3{2} 1 = res_0{1}.[1] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hsf hsg hsd hse hsnf;
        have [_ [_ [-> _]]] := hsf; have [_ [_ [-> _]]] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 31 18 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ sx{1} = sf{1} /\ sx_2{2} = sf{2} /\ sy{1} = sg{1} /\ sy_2{2} = sg{2} /\ c0{1} = a_31{2} /\ c1{1} = a_32{2} /\ m620{1} = m62_5{2} /\ hi{1} = acc_hi_64{2} /\ lo{1} = acc_lo_83{2} /\ BArray40.get64 res_3{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_3{2} 1 = res_0{1}.[1] /\ BArray40.get64 res_3{2} 2 = res_0{1}.[2] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snf{1} snf{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hsf hsg hsd hse hsnf;
        have [_ [_ [_ [-> _]]]] := hsf; have [_ [_ [_ [-> _]]]] := hsg; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hsf hsg hsd hse hsnf;
           have [_ [_ [_ [_ ->]]]] := hsf; have [_ [_ [_ [_ ->]]]] := hsg;
           move: hsf hsg hsd hse hsnf; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]
    ).
    seq 10 10 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 sng{1} sng{2} );
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnf hsng;
        have [-> [-> [-> [-> ->]]]] := hsnf; move: hsg hsd hse hsng; rewrite /eq5_b40 /= ?Array5.get_setE /= => />.
    seq 10 10 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_0{2} /\ s_batch{1} = s_batch{2} /\ s_zeta{1} = s_zeta{2} /\ s_u{1} = s_u{2} /\ s_v{1} = s_v{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} );
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsng;
        have [-> [-> [-> [-> ->]]]] := hsng; move: hsf hsd hse; rewrite /eq5_b40 /= ?Array5.get_setE /= => />.
    by wp; skip => />.
  seq 5 15 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    u{1} = u_2{2} /\ v{1} = v_2{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
  ); first (
    inline {1} P256_fp_mont.M.fp_safegcd62_divsteps_half;
    seq 16 13 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf_1{2} /\ loop_c{1} = loop_c_0{2} /\
      zeta_00{1} = zeta_3{2} /\ f{1} = f_2{2} /\ g{1} = g_2{2} /\
      u0{1} = u_2{2} /\ v0{1} = v_2{2} /\ q0{1} = q_1{2} /\ r0{1} = r_1{2} /\ cnt{1} = cnt_0{2} /\
      eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); [
      by wp; skip => &1 &2; rewrite /= /eq5_b40 => /> h00 h01 h02 h03 h04 h10 h11 h12 h13 h14; rewrite h00 h10 //=
    | seq 1 1 : (
        ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf_1{2} /\ loop_c{1} = loop_c_0{2} /\
        zeta_00{1} = zeta_3{2} /\ f{1} = f_2{2} /\ g{1} = g_2{2} /\
        u0{1} = u_2{2} /\ v0{1} = v_2{2} /\ q0{1} = q_1{2} /\ r0{1} = r_1{2} /\ cnt{1} = cnt_0{2} /\
        eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
      ); [
        while (
          ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf_1{2} /\ loop_c{1} = loop_c_0{2} /\
          zeta_00{1} = zeta_3{2} /\ f{1} = f_2{2} /\ g{1} = g_2{2} /\
          u0{1} = u_2{2} /\ v0{1} = v_2{2} /\ q0{1} = q_1{2} /\ r0{1} = r_1{2} /\ cnt{1} = cnt_0{2} /\
          eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
        ); [
          seq 15 15 : (
            ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf_1{2} /\ loop_c{1} = loop_c_0{2} /\
            zeta_00{1} = zeta_3{2} /\ f{1} = f_2{2} /\ g{1} = g_2{2} /\
            u0{1} = u_2{2} /\ v0{1} = v_2{2} /\ q0{1} = q_1{2} /\ r0{1} = r_1{2} /\ cnt{1} = cnt_0{2} /\
            c1_m{1} = c1_m_2{2} /\ nc1_m{1} = nc1_m_2{2} /\ m_add{1} = m_add_4{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
          ); [
            by wp; skip => />
          | seq 11 11 : (
              ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf_1{2} /\ loop_c{1} = loop_c_0{2} /\
              zeta_00{1} = zeta_3{2} /\ f{1} = f_2{2} /\ g{1} = g_2{2} /\
              u0{1} = u_2{2} /\ v0{1} = v_2{2} /\ q0{1} = q_1{2} /\ r0{1} = r_1{2} /\ cnt{1} = cnt_0{2} /\
              c1_m{1} = c1_m_2{2} /\ nc1_m{1} = nc1_m_2{2} /\ m_add{1} = m_add_4{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
            ); [
              by wp; skip => />
            | seq 11 11 : (
                ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf0{1} = msf_1{2} /\ loop_c{1} = loop_c_0{2} /\
                zeta_00{1} = zeta_3{2} /\ f{1} = f_2{2} /\ g{1} = g_2{2} /\
                u0{1} = u_2{2} /\ v0{1} = v_2{2} /\ q0{1} = q_1{2} /\ r0{1} = r_1{2} /\ cnt{1} = cnt_0{2} /\
                c1_m{1} = c1_m_2{2} /\ nc1_m{1} = nc1_m_2{2} /\ m_add{1} = m_add_4{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
              ); [
                by wp; skip => />
              | by wp; skip => />
              ]
            ]
          ]
        | by skip => />
        ]
      | by wp; skip => />
      ]
    ]
  ).
  seq 11 30 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ u{1} = a_41{2} /\ v{1} = a_42{2} /\ md{1} = a_43{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
  ); first (
    inline {1} P256_fp_mont.M.fp_sg62_calc_m;
    by wp; skip => &1 &2 [#] -> -> -> -> -> hsf hsg hsd hse;
       have [-> [_ [_ [_ ->]]]] := hsd; have [-> [_ [_ [_ ->]]]] := hse; rewrite /= => />
  ).
  seq 1 118 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2}
  ); first (
    inline {1} P256_fp_mont.M.fp_sg62_lin3_p;
    inline {1} P256_fp_mont.M.mac_s128;
    inline {1} P256_fp_mont.M.asr62_s128;
    seq 47 27 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sd{1} /\ sx_3{2} = sd{2} /\ sy{1} = se{1} /\ sy_3{2} = se{2} /\ c0{1} = a_41{2} /\ c1{1} = a_42{2} /\ cm{1} = a_43{2} /\ m620{1} = m62_7{2} /\ hi{1} = acc_hi_71{2} /\ lo{1} = acc_lo_92{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> hsf hsg hsd hse;
      have [-> _] := hsd; have [-> _] := hse; rewrite /= ?Array5.get_setE /= => />
    |
    seq 41 25 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sd{1} /\ sx_3{2} = sd{2} /\ sy{1} = se{1} /\ sy_3{2} = se{2} /\ c0{1} = a_41{2} /\ c1{1} = a_42{2} /\ cm{1} = a_43{2} /\ m620{1} = m62_7{2} /\ hi{1} = acc_hi_75{2} /\ lo{1} = acc_lo_97{2} /\ BArray40.get64 res_4{2} 0 = res_0{1}.[0] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse;
      have [_ [-> _]] := hsd; have [_ [-> _]] := hse; rewrite /= ?Array5.get_setE /= => />
    |
    seq 31 18 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sd{1} /\ sx_3{2} = sd{2} /\ sy{1} = se{1} /\ sy_3{2} = se{2} /\ c0{1} = a_41{2} /\ c1{1} = a_42{2} /\ cm{1} = a_43{2} /\ m620{1} = m62_7{2} /\ hi{1} = acc_hi_78{2} /\ lo{1} = acc_lo_101{2} /\ BArray40.get64 res_4{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_4{2} 1 = res_0{1}.[1] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hsf hsg hsd hse;
      have [_ [_ [-> _]]] := hsd; have [_ [_ [-> _]]] := hse; rewrite /= ?Array5.get_setE /= => />
    |
    seq 41 24 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sd{1} /\ sx_3{2} = sd{2} /\ sy{1} = se{1} /\ sy_3{2} = se{2} /\ c0{1} = a_41{2} /\ c1{1} = a_42{2} /\ cm{1} = a_43{2} /\ m620{1} = m62_7{2} /\ hi{1} = acc_hi_82{2} /\ lo{1} = acc_lo_106{2} /\ BArray40.get64 res_4{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_4{2} 1 = res_0{1}.[1] /\ BArray40.get64 res_4{2} 2 = res_0{1}.[2] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hsf hsg hsd hse;
      have [_ [_ [_ [-> _]]]] := hsd; have [_ [_ [_ [-> _]]]] := hse; rewrite /= ?Array5.get_setE /= => />
    |
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hsf hsg hsd hse;
         have [_ [_ [_ [_ ->]]]] := hsd; have [_ [_ [_ [_ ->]]]] := hse;
         move: hsf hsg hsd hse; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
    ]]]]
  ).
  seq 2 2 : (={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ u{1} = a_53{2} /\ v{1} = a_54{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2} );
    first by wp; skip => />.
  seq 1 95 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2} /\ eq5_b40 snf{1} snf_0{2}
  ); first (
    inline {1} P256_fp_mont.M.fp_sg62_lin2;
    inline {1} P256_fp_mont.M.mac_s128;
    inline {1} P256_fp_mont.M.asr62_s128;
    seq 36 21 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sf{1} /\ sx_4{2} = sf{2} /\ sy{1} = sg{1} /\ sy_4{2} = sg{2} /\ c0{1} = a_53{2} /\ c1{1} = a_54{2} /\ m620{1} = m62_8{2} /\ hi{1} = acc_hi_89{2} /\ lo{1} = acc_lo_115{2} /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> hsf hsg hsd hse hsnd;
      have [-> _] := hsf; have [-> _] := hsg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 31 19 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sf{1} /\ sx_4{2} = sf{2} /\ sy{1} = sg{1} /\ sy_4{2} = sg{2} /\ c0{1} = a_53{2} /\ c1{1} = a_54{2} /\ m620{1} = m62_8{2} /\ hi{1} = acc_hi_92{2} /\ lo{1} = acc_lo_119{2} /\ BArray40.get64 res_5{2} 0 = res_0{1}.[0] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hsf hsg hsd hse hsnd;
      have [_ [-> _]] := hsf; have [_ [-> _]] := hsg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 31 18 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sf{1} /\ sx_4{2} = sf{2} /\ sy{1} = sg{1} /\ sy_4{2} = sg{2} /\ c0{1} = a_53{2} /\ c1{1} = a_54{2} /\ m620{1} = m62_8{2} /\ hi{1} = acc_hi_95{2} /\ lo{1} = acc_lo_123{2} /\ BArray40.get64 res_5{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_5{2} 1 = res_0{1}.[1] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hsf hsg hsd hse hsnd;
      have [_ [_ [-> _]]] := hsf; have [_ [_ [-> _]]] := hsg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 31 18 : (
      ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ s_u{1} = s_u_0{2} /\ s_v{1} = s_v_0{2} /\ sx{1} = sf{1} /\ sx_4{2} = sf{2} /\ sy{1} = sg{1} /\ sy_4{2} = sg{2} /\ c0{1} = a_53{2} /\ c1{1} = a_54{2} /\ m620{1} = m62_8{2} /\ hi{1} = acc_hi_98{2} /\ lo{1} = acc_lo_127{2} /\ BArray40.get64 res_5{2} 0 = res_0{1}.[0] /\ BArray40.get64 res_5{2} 1 = res_0{1}.[1] /\ BArray40.get64 res_5{2} 2 = res_0{1}.[2] /\ eq5_b40 sf{1} sf{2} /\ eq5_b40 sg{1} sg{2} /\ eq5_b40 sd{1} sd{2} /\ eq5_b40 se{1} se{2} /\ eq5_b40 snd{1} snd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hsf hsg hsd hse hsnd;
      have [_ [_ [_ [-> _]]]] := hsf; have [_ [_ [_ [-> _]]]] := hsg; rewrite /= ?Array5.get_setE /= => />
    |
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hsf hsg hsd hse hsnd;
         have [_ [_ [_ [_ ->]]]] := hsf; have [_ [_ [_ [_ ->]]]] := hsg;
         move: hsf hsg hsd hse hsnd; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
    ]]]]
  ).
  seq 8 9 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    m62{1} = m62_9{2} /\ m1{1} = m1_0{2} /\
    d0{1} = d0_2{2} /\ d1{1} = d1{2} /\ d2{1} = d2{2} /\ d3{1} = d3{2} /\ d4{1} = d4{2} /\ eq5_b40 snf{1} snf_0{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> _ _ _ _ _ _ hsnd hsnf; have [-> [-> [-> [-> ->]]]] := hsnd; rewrite /= => />.
  seq 14 16 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    m62{1} = m62_9{2} /\ m1{1} = m1_0{2} /\
    d0{1} = d0_4{2} /\ d1{1} = d1_1{2} /\ c{1} = c_4{2} /\
    d2{1} = d2{2} /\ d3{1} = d3{2} /\ d4{1} = d4{2} /\ eq5_b40 snf{1} snf_0{2}
  ); first by wp; skip => />.
  seq 15 16 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    m62{1} = m62_9{2} /\
    d0{1} = d0_4{2} /\ d1{1} = d1_1{2} /\ d2{1} = d2_1{2} /\ d3{1} = d3_1{2} /\ d4{1} = d4_1{2} /\
    eq5_b40 snf{1} snf_0{2}
  ); first by wp; skip => />.
  seq 5 5 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    m62{1} = m62_9{2} /\ fm{1} = fm_0{2} /\ nfm{1} = nfm_0{2} /\ c{1} = c_10{2} /\
    d0{1} = d0_4{2} /\ d1{1} = d1_1{2} /\ d2{1} = d2_1{2} /\ d3{1} = d3_1{2} /\ d4{1} = d4_1{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hsnf; have [_ [_ [_ [_ ->]]]] := hsnf; rewrite /= => />.
  seq 12 12 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    m62{1} = m62_9{2} /\ fm{1} = fm_0{2} /\ nfm{1} = nfm_0{2} /\ c{1} = c_16{2} /\
    ng0{1} = ng0_0{2} /\ ng1{1} = ng1_0{2} /\ ng2{1} = ng2_0{2} /\
    d0{1} = d0_4{2} /\ d1{1} = d1_1{2} /\ d2{1} = d2_1{2} /\ d3{1} = d3_1{2} /\ d4{1} = d4_1{2}
  ); first by wp; skip => />.
  seq 6 6 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    m62{1} = m62_9{2} /\ fm{1} = fm_0{2} /\ nfm{1} = nfm_0{2} /\
    ng0{1} = ng0_0{2} /\ ng1{1} = ng1_0{2} /\ ng2{1} = ng2_0{2} /\ ng3{1} = ng3_0{2} /\ ng4{1} = ng4_0{2} /\
    d0{1} = d0_4{2} /\ d1{1} = d1_1{2} /\ d2{1} = d2_1{2} /\ d3{1} = d3_1{2} /\ d4{1} = d4_1{2}
  ); first by wp; skip => />.
  seq 15 15 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ m62{1} = m62_9{2} /\
    d0{1} = d0_6{2} /\ d1{1} = d1_3{2} /\ d2{1} = d2_3{2} /\ d3{1} = d3_3{2} /\ d4{1} = d4_3{2}
  ); first by wp; skip => />.
  seq 2 2 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ m62{1} = m62_9{2} /\ m1{1} = m1_2{2} /\
    d0{1} = d0_6{2} /\ d1{1} = d1_3{2} /\ d2{1} = d2_3{2} /\ d3{1} = d3_3{2} /\ d4{1} = d4_3{2}
  ); first by wp; skip => />.
  seq 14 16 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\ m62{1} = m62_9{2} /\ m1{1} = m1_2{2} /\
    d0{1} = d0_8{2} /\ d1{1} = d1_5{2} /\ c{1} = c_24{2} /\ d2{1} = d2_3{2} /\ d3{1} = d3_3{2} /\ d4{1} = d4_3{2}
  ); first by wp; skip => />.
  seq 15 16 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    d0{1} = d0_8{2} /\ d1{1} = d1_5{2} /\ d2{1} = d2_5{2} /\ d3{1} = d3_5{2} /\ d4{1} = d4_5{2}
  ); first by wp; skip => />.
  seq 10 10 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    x0{1} = x0_1{2} /\ x1{1} = x1_1{2} /\ d2{1} = d2_5{2} /\ d3{1} = d3_5{2} /\ d4{1} = d4_5{2}
  ); first by wp; skip => />.
  seq 12 12 : (
    ={Glob.mem} /\ s_outp{1} = s_outp{2} /\ msf{1} = msf_2{2} /\
    x0{1} = x0_1{2} /\ x1{1} = x1_1{2} /\ x2{1} = x2_1{2} /\ x3{1} = x3_1{2}
  ); first by wp; skip => />.
  by wp; skip => &1 &2; rewrite ?addr0_w64 /= => />.
qed.

lemma sfj_p256_fp_inv_ct_low_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 => load4_val m0 ap0 < P_256 =>
  phoare [ P256_fp_mont_low.M.sfj_p256_fp_inv_ct :
    Glob.mem = m0 /\ outp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < P_256 /\
    (let a_c = load4_val m0 ap0 in
      (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
      (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% P_256 = 1)) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap ha_lt; bypr => &m; split; first by done.
  move=> [#] hm ho ha.
  have <- :
    Pr[P256_fp_mont.M.sfj_p256_fp_inv_ct(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_256 /\
       (let a_c = load4_val m0 ap0 in
         (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
         (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% P_256 = 1)) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[P256_fp_mont_low.M.sfj_p256_fp_inv_ct(outp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < P_256 /\
       (let a_c = load4_val m0 ap0 in
         (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
         (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% P_256 = 1)) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_p256_fp_inv_ct_low_equiv => //=.
  - by byphoare (P256_fp_inv_proof.sfj_p256_fp_inv_ct_spec m0 rp0 ap0 hrp hap ha_lt) => //=.
qed.
