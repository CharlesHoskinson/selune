require import AllCore IntDiv.
from Jasmin require import JModel_x86.
import SLH64.
require import Array4 Array5 BArray40.
require import Common LoweringCommon Secp256k1_fn Secp256k1_fn_low Secp256k1_fn_proof Secp256k1_fn_inv_proof.

pred eq5_b40 (a : W64.t Array5.t) (b : BArray40.t) =
  BArray40.get64 b 0 = a.[0] /\
  BArray40.get64 b 1 = a.[1] /\
  BArray40.get64 b 2 = a.[2] /\
  BArray40.get64 b 3 = a.[3] /\
  BArray40.get64 b 4 = a.[4].

lemma sfj_k1_fn_inv_ct_low_equiv :
  equiv [ Secp256k1_fn.M.sfj_k1_fn_inv_ct ~ Secp256k1_fn_low.M.sfj_k1_fn_inv_ct :
    ={Glob.mem, rp, ap} ==> ={Glob.mem}
  ].
proof.
  proc.
  seq 18 48 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\
    x{1}.[0] = x_0_0{2} /\ x{1}.[1] = x_1_0{2} /\ x{1}.[2] = x_2_0{2} /\ x{1}.[3] = x_3_0{2}
  ); first (
    inline {1} Secp256k1_fn.M.fn_canon;
    by wp; skip => &1 &2; rewrite ?addr0_w64 /= => />
  ).
  seq 28 30 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq5_b40 g{1} g{2}
  ); first by wp; skip => &1 &2; rewrite /eq5_b40 //= => />.
  seq 5 10 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> hg; rewrite /eq5_b40 //= => />.
  seq 14 16 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\
    eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> hf hg; move: hf hg; rewrite /eq5_b40 w64_of_int_neg1 //= => />.
  seq 7 57 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); first (
    inline {1} Secp256k1_fn.M.sg59_divsteps;
    seq 31 27 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ mask1{1} = mask1_0{2} /\ mask2{1} = mask2_1{2} /\ y{1} = y_1{2} /\ z{1} = z_1{2} /\ g1{1} = g_0{2} /\ f1{1} = f_0{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> hf hg hd he; have [-> _] := hf; have [-> _] := hg; rewrite /= => />
    | seq 24 25 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont0{1} = cont{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ f1{1} = f_0{2} /\ g1{1} = g_1{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
        by wp; skip => &1 &2; rewrite /= => />
      | seq 1 1 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont0{1} = cont{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ f1{1} = f_0{2} /\ g1{1} = g_1{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
          while (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont0{1} = cont{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ f1{1} = f_0{2} /\ g1{1} = g_1{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
            seq 18 18 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ mask1{1} = mask1_0{2} /\ mask2{1} = mask2_1{2} /\ y{1} = y_1{2} /\ z{1} = z_1{2} /\ g1{1} = g_0{2} /\ f1{1} = f_0{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
              by wp; skip => />
            | by wp; skip => &1 &2; rewrite /= => />
            ]
          | by skip => />
          ]
        | by wp; skip => />
        ]
      ]
    ]
  ).
  seq 1 215 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
  ); first (
    inline {1} Secp256k1_fn.M.fn_sg62_update_de_one;
    inline {1} Secp256k1_fn.M.sg_madd_sn;
    inline {1} Secp256k1_fn.M.sg_madd_ss;
    inline {1} Secp256k1_fn.M.sg_asr62;
    inline {1} Secp256k1_fn.M.mulx_u64;
    seq 28 27 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi{2} /\ c_lo{1} = acc_lo{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hf hg hd he;
         have [-> [_ [_ [_ ->]]]] := hd; have [-> [_ [_ [_ ->]]]] := he; rewrite /= => />
    |
    seq 59 33 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_2{2} /\ c_lo{1} = acc_lo_2{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he;
         have [-> _] := hd; have [-> _] := he; rewrite /= ?Array5.get_setE /= => />
    |
    seq 62 37 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_5{2} /\ c_lo{1} = acc_lo_5{2} /\ BArray40.get64 nd{2} 0 = nd0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he;
         have [_ [-> _]] := hd; have [_ [-> _]] := he; rewrite /= ?Array5.get_setE /= => />
    |
    seq 62 36 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_8{2} /\ c_lo{1} = acc_lo_8{2} /\ BArray40.get64 nd{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd{2} 1 = nd0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he;
         have [_ [_ [-> _]]] := hd; have [_ [_ [-> _]]] := he; rewrite /= ?Array5.get_setE /= => />
    |
    seq 62 36 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_11{2} /\ c_lo{1} = acc_lo_11{2} /\ BArray40.get64 nd{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd{2} 1 = nd0{1}.[1] /\ BArray40.get64 nd{2} 2 = nd0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he;
         have [_ [_ [_ [-> _]]]] := hd; have [_ [_ [_ [-> _]]]] := he; rewrite /= ?Array5.get_setE /= => />
    |
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he;
         have [_ [_ [_ [_ ->]]]] := hd; have [_ [_ [_ [_ ->]]]] := he;
         move: hf hg hd he; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
    ]]]]]
  ).
  seq 1 140 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
  ); first (
    inline {1} Secp256k1_fn.M.sg62_update_fg_one;
    inline {1} Secp256k1_fn.M.sg_madd_sn;
    inline {1} Secp256k1_fn.M.sg_madd_ss;
    inline {1} Secp256k1_fn.M.sg_asr62;
    inline {1} Secp256k1_fn.M.mulx_u64;
    seq 49 28 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_16{2} /\ c_lo{1} = acc_lo_16{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hf hg hd he hnd;
         have [-> _] := hf; have [-> _] := hg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 44 26 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_18{2} /\ c_lo{1} = acc_lo_18{2} /\ BArray40.get64 nf{2} 0 = nf0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd;
         have [_ [-> _]] := hf; have [_ [-> _]] := hg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 44 25 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_20{2} /\ c_lo{1} = acc_lo_20{2} /\ BArray40.get64 nf{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf{2} 1 = nf0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he hnd;
         have [_ [_ [-> _]]] := hf; have [_ [_ [-> _]]] := hg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 44 25 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_22{2} /\ c_lo{1} = acc_lo_22{2} /\ BArray40.get64 nf{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf{2} 1 = nf0{1}.[1] /\ BArray40.get64 nf{2} 2 = nf0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he hnd;
         have [_ [_ [_ [-> _]]]] := hf; have [_ [_ [_ [-> _]]]] := hg; rewrite /= ?Array5.get_setE /= => />
    |
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he hnd;
         have [_ [_ [_ [_ ->]]]] := hf; have [_ [_ [_ [_ ->]]]] := hg;
         move: hf hg hd he hnd; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
    ]]]]
  ).
  seq 2 2 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2});
    first by wp; skip => />.
  seq 1 215 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
  ); first (
    inline {1} Secp256k1_fn.M.fn_sg62_update_de_one;
    inline {1} Secp256k1_fn.M.sg_madd_sn;
    inline {1} Secp256k1_fn.M.sg_madd_ss;
    inline {1} Secp256k1_fn.M.sg_asr62;
    inline {1} Secp256k1_fn.M.mulx_u64;
    seq 28 27 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_24{2} /\ c_lo{1} = acc_lo_24{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> hf hg hd he hnd hnf;
         have [-> [_ [_ [_ ->]]]] := hd; have [-> [_ [_ [_ ->]]]] := he; rewrite /= => />
    |
    seq 59 33 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_27{2} /\ c_lo{1} = acc_lo_27{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd hnf;
         have [-> _] := hd; have [-> _] := he; rewrite /= ?Array5.get_setE /= => />
    |
    seq 62 37 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_30{2} /\ c_lo{1} = acc_lo_30{2} /\ BArray40.get64 nd_1{2} 0 = nd0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd hnf;
         have [_ [-> _]] := hd; have [_ [-> _]] := he; rewrite /= ?Array5.get_setE /= => />
    |
    seq 62 36 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_33{2} /\ c_lo{1} = acc_lo_33{2} /\ BArray40.get64 nd_1{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd_1{2} 1 = nd0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he hnd hnf;
         have [_ [_ [-> _]]] := hd; have [_ [_ [-> _]]] := he; rewrite /= ?Array5.get_setE /= => />
    |
    seq 62 36 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_36{2} /\ c_lo{1} = acc_lo_36{2} /\ BArray40.get64 nd_1{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd_1{2} 1 = nd0{1}.[1] /\ BArray40.get64 nd_1{2} 2 = nd0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he hnd hnf;
         have [_ [_ [_ [-> _]]]] := hd; have [_ [_ [_ [-> _]]]] := he; rewrite /= ?Array5.get_setE /= => />
    |
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he hnd hnf;
         have [_ [_ [_ [_ ->]]]] := hd; have [_ [_ [_ [_ ->]]]] := he;
         move: hf hg hd he hnd hnf; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
    ]]]]]
  ).
  seq 1 140 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 ng{1} ng{2}
  ); first (
    inline {1} Secp256k1_fn.M.sg62_update_fg_one;
    inline {1} Secp256k1_fn.M.sg_madd_sn;
    inline {1} Secp256k1_fn.M.sg_madd_ss;
    inline {1} Secp256k1_fn.M.sg_asr62;
    inline {1} Secp256k1_fn.M.mulx_u64;
    seq 49 28 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_41{2} /\ c_lo{1} = acc_lo_41{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> hf hg hd he hnd hnf hne;
         have [-> _] := hf; have [-> _] := hg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 44 26 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_43{2} /\ c_lo{1} = acc_lo_43{2} /\ BArray40.get64 nf_1{2} 0 = nf0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd hnf hne;
         have [_ [-> _]] := hf; have [_ [-> _]] := hg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 44 25 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_45{2} /\ c_lo{1} = acc_lo_45{2} /\ BArray40.get64 nf_1{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf_1{2} 1 = nf0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he hnd hnf hne;
         have [_ [_ [-> _]]] := hf; have [_ [_ [-> _]]] := hg; rewrite /= ?Array5.get_setE /= => />
    |
    seq 44 25 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_47{2} /\ c_lo{1} = acc_lo_47{2} /\ BArray40.get64 nf_1{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf_1{2} 1 = nf0{1}.[1] /\ BArray40.get64 nf_1{2} 2 = nf0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
    ); [
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he hnd hnf hne;
         have [_ [_ [_ [-> _]]]] := hf; have [_ [_ [_ [-> _]]]] := hg; rewrite /= ?Array5.get_setE /= => />
    |
      by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he hnd hnf hne;
         have [_ [_ [_ [_ ->]]]] := hf; have [_ [_ [_ [_ ->]]]] := hg;
         move: hf hg hd he hnd hnf hne; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
    ]]]]
  ).
  seq 1 0 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 0 /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
    first by wp; skip => &1 &2 [#] -> -> -> -> -> _ _ _ _ hnd hne hnf hng; rewrite /= => />.
  rcondt{1} 1; first by auto.
  seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 1 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
    first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hnd hne hnf hng;
      have [-> _] := hnd; have [-> _] := hne; have [-> _] := hnf; have [-> _] := hng; rewrite /= ?Array5.get_setE /= => />.
  rcondt{1} 1; first by auto.
  seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 2 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ BArray40.get64 d{2} 1 = d{1}.[1] /\ BArray40.get64 e{2} 1 = e{1}.[1] /\ BArray40.get64 f{2} 1 = f{1}.[1] /\ BArray40.get64 g{2} 1 = g{1}.[1] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
    first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hnd hne hnf hng;
      have [_ [-> _]] := hnd; have [_ [-> _]] := hne; have [_ [-> _]] := hnf; have [_ [-> _]] := hng; rewrite /= ?Array5.get_setE /= => />.
  rcondt{1} 1; first by auto.
  seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 3 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ BArray40.get64 d{2} 1 = d{1}.[1] /\ BArray40.get64 e{2} 1 = e{1}.[1] /\ BArray40.get64 f{2} 1 = f{1}.[1] /\ BArray40.get64 g{2} 1 = g{1}.[1] /\ BArray40.get64 d{2} 2 = d{1}.[2] /\ BArray40.get64 e{2} 2 = e{1}.[2] /\ BArray40.get64 f{2} 2 = f{1}.[2] /\ BArray40.get64 g{2} 2 = g{1}.[2] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
    first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hnd hne hnf hng;
      have [_ [_ [-> _]]] := hnd; have [_ [_ [-> _]]] := hne; have [_ [_ [-> _]]] := hnf; have [_ [_ [-> _]]] := hng; rewrite /= ?Array5.get_setE /= => />.
  rcondt{1} 1; first by auto.
  seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 4 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ BArray40.get64 d{2} 1 = d{1}.[1] /\ BArray40.get64 e{2} 1 = e{1}.[1] /\ BArray40.get64 f{2} 1 = f{1}.[1] /\ BArray40.get64 g{2} 1 = g{1}.[1] /\ BArray40.get64 d{2} 2 = d{1}.[2] /\ BArray40.get64 e{2} 2 = e{1}.[2] /\ BArray40.get64 f{2} 2 = f{1}.[2] /\ BArray40.get64 g{2} 2 = g{1}.[2] /\ BArray40.get64 d{2} 3 = d{1}.[3] /\ BArray40.get64 e{2} 3 = e{1}.[3] /\ BArray40.get64 f{2} 3 = f{1}.[3] /\ BArray40.get64 g{2} 3 = g{1}.[3] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
    first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hs8 hs9 hs10 hs11 hnd hne hnf hng;
      have [_ [_ [_ [-> _]]]] := hnd; have [_ [_ [_ [-> _]]]] := hne; have [_ [_ [_ [-> _]]]] := hnf; have [_ [_ [_ [-> _]]]] := hng; rewrite /= ?Array5.get_setE /= => />.
  rcondt{1} 1; first by auto.
  seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 5 /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2});
    first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hs8 hs9 hs10 hs11 hs12 hs13 hs14 hs15 hnd hne hnf hng;
      have [_ [_ [_ [_ ->]]]] := hnd; have [_ [_ [_ [_ ->]]]] := hne; have [_ [_ [_ [_ ->]]]] := hnf; have [_ [_ [_ [_ ->]]]] := hng; rewrite /eq5_b40 /= ?Array5.get_setE /= => />.
  rcondf{1} 1; first by auto.
  seq 5 6 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont{1} = cont_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); first by wp; skip => &1 &2; rewrite /= => />.
  seq 1 1 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont{1} = cont_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}).
  - while (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont{1} = cont_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); last by skip => />.
    seq 1 1 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); first by wp; skip => />.
    seq 7 57 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); first (
      inline {1} Secp256k1_fn.M.sg59_divsteps;
      seq 31 27 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ mask1{1} = mask1_0{2} /\ mask2{1} = mask2_1{2} /\ y{1} = y_1{2} /\ z{1} = z_1{2} /\ g1{1} = g_0{2} /\ f1{1} = f_0{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> hf hg hd he; have [-> _] := hf; have [-> _] := hg; rewrite /= => />
      | seq 24 25 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont0{1} = cont{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ f1{1} = f_0{2} /\ g1{1} = g_1{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
          by wp; skip => &1 &2; rewrite /= => />
        | seq 1 1 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont0{1} = cont{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ f1{1} = f_0{2} /\ g1{1} = g_1{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
            while (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ cont0{1} = cont{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ f1{1} = f_0{2} /\ g1{1} = g_1{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
              seq 18 18 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf0{1} = msf{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ zeta_00{1} = zeta_2{2} /\ i{1} = i{2} /\ mask1{1} = mask1_0{2} /\ mask2{1} = mask2_1{2} /\ y{1} = y_1{2} /\ z{1} = z_1{2} /\ g1{1} = g_0{2} /\ f1{1} = f_0{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ q0{1} = q{2} /\ r0{1} = r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}); [
                by wp; skip => />
              | by wp; skip => &1 &2; rewrite /= => />
              ]
            | by skip => />
            ]
          | by wp; skip => />
          ]
        ]
      ]
    ).
    seq 1 215 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
    ); first (
      inline {1} Secp256k1_fn.M.fn_sg62_update_de_one;
      inline {1} Secp256k1_fn.M.sg_madd_sn;
      inline {1} Secp256k1_fn.M.sg_madd_ss;
      inline {1} Secp256k1_fn.M.sg_asr62;
      inline {1} Secp256k1_fn.M.mulx_u64;
      seq 28 27 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi{2} /\ c_lo{1} = acc_lo{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hf hg hd he;
           have [-> [_ [_ [_ ->]]]] := hd; have [-> [_ [_ [_ ->]]]] := he; rewrite /= => />
      |
      seq 59 33 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_2{2} /\ c_lo{1} = acc_lo_2{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he;
           have [-> _] := hd; have [-> _] := he; rewrite /= ?Array5.get_setE /= => />
      |
      seq 62 37 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_5{2} /\ c_lo{1} = acc_lo_5{2} /\ BArray40.get64 nd{2} 0 = nd0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he;
           have [_ [-> _]] := hd; have [_ [-> _]] := he; rewrite /= ?Array5.get_setE /= => />
      |
      seq 62 36 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_8{2} /\ c_lo{1} = acc_lo_8{2} /\ BArray40.get64 nd{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd{2} 1 = nd0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he;
           have [_ [_ [-> _]]] := hd; have [_ [_ [-> _]]] := he; rewrite /= ?Array5.get_setE /= => />
      |
      seq 62 36 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ u{1} = m_rdx{2} /\ v{1} = m_rdx_0{2} /\ d0{1} = d{1} /\ d_0{2} = d{2} /\ e0{1} = e{1} /\ e_0{2} = e{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_0{2} /\ md{1} = m_rdx_1{2} /\ c_hi{1} = acc_hi_11{2} /\ c_lo{1} = acc_lo_11{2} /\ BArray40.get64 nd{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd{2} 1 = nd0{1}.[1] /\ BArray40.get64 nd{2} 2 = nd0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he;
           have [_ [_ [_ [-> _]]]] := hd; have [_ [_ [_ [-> _]]]] := he; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he;
           have [_ [_ [_ [_ ->]]]] := hd; have [_ [_ [_ [_ ->]]]] := he;
           move: hf hg hd he; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]]
    ).
    seq 1 140 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
    ); first (
      inline {1} Secp256k1_fn.M.sg62_update_fg_one;
      inline {1} Secp256k1_fn.M.sg_madd_sn;
      inline {1} Secp256k1_fn.M.sg_madd_ss;
      inline {1} Secp256k1_fn.M.sg_asr62;
      inline {1} Secp256k1_fn.M.mulx_u64;
      seq 49 28 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_16{2} /\ c_lo{1} = acc_lo_16{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hf hg hd he hnd;
           have [-> _] := hf; have [-> _] := hg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 44 26 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_18{2} /\ c_lo{1} = acc_lo_18{2} /\ BArray40.get64 nf{2} 0 = nf0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd;
           have [_ [-> _]] := hf; have [_ [-> _]] := hg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 44 25 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_20{2} /\ c_lo{1} = acc_lo_20{2} /\ BArray40.get64 nf{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf{2} 1 = nf0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he hnd;
           have [_ [_ [-> _]]] := hf; have [_ [_ [-> _]]] := hg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 44 25 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ s_q{1} = s_q{2} /\ s_r{1} = s_r{2} /\ f0{1} = f{1} /\ f_1{2} = f{2} /\ g0{1} = g{1} /\ g_2{2} = g{2} /\ u0{1} = m_rdx{2} /\ v0{1} = m_rdx_0{2} /\ m620{1} = m62_1{2} /\ c_hi{1} = acc_hi_22{2} /\ c_lo{1} = acc_lo_22{2} /\ BArray40.get64 nf{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf{2} 1 = nf0{1}.[1] /\ BArray40.get64 nf{2} 2 = nf0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he hnd;
           have [_ [_ [_ [-> _]]]] := hf; have [_ [_ [_ [-> _]]]] := hg; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he hnd;
           have [_ [_ [_ [_ ->]]]] := hf; have [_ [_ [_ [_ ->]]]] := hg;
           move: hf hg hd he hnd; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]
    ).
    seq 2 2 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2});
      first by wp; skip => />.
    seq 1 215 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
    ); first (
      inline {1} Secp256k1_fn.M.fn_sg62_update_de_one;
      inline {1} Secp256k1_fn.M.sg_madd_sn;
      inline {1} Secp256k1_fn.M.sg_madd_ss;
      inline {1} Secp256k1_fn.M.sg_asr62;
      inline {1} Secp256k1_fn.M.mulx_u64;
      seq 28 27 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_24{2} /\ c_lo{1} = acc_lo_24{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> hf hg hd he hnd hnf;
           have [-> [_ [_ [_ ->]]]] := hd; have [-> [_ [_ [_ ->]]]] := he; rewrite /= => />
      |
      seq 59 33 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_27{2} /\ c_lo{1} = acc_lo_27{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd hnf;
           have [-> _] := hd; have [-> _] := he; rewrite /= ?Array5.get_setE /= => />
      |
      seq 62 37 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_30{2} /\ c_lo{1} = acc_lo_30{2} /\ BArray40.get64 nd_1{2} 0 = nd0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd hnf;
           have [_ [-> _]] := hd; have [_ [-> _]] := he; rewrite /= ?Array5.get_setE /= => />
      |
      seq 62 36 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_33{2} /\ c_lo{1} = acc_lo_33{2} /\ BArray40.get64 nd_1{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd_1{2} 1 = nd0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he hnd hnf;
           have [_ [_ [-> _]]] := hd; have [_ [_ [-> _]]] := he; rewrite /= ?Array5.get_setE /= => />
      |
      seq 62 36 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ q{1} = m_rdx_2{2} /\ r{1} = m_rdx_3{2} /\ d0{1} = d{1} /\ d_1{2} = d{2} /\ e0{1} = e{1} /\ e_1{2} = e{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_2{2} /\ md{1} = m_rdx_4{2} /\ c_hi{1} = acc_hi_36{2} /\ c_lo{1} = acc_lo_36{2} /\ BArray40.get64 nd_1{2} 0 = nd0{1}.[0] /\ BArray40.get64 nd_1{2} 1 = nd0{1}.[1] /\ BArray40.get64 nd_1{2} 2 = nd0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he hnd hnf;
           have [_ [_ [_ [-> _]]]] := hd; have [_ [_ [_ [-> _]]]] := he; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he hnd hnf;
           have [_ [_ [_ [_ ->]]]] := hd; have [_ [_ [_ [_ ->]]]] := he;
           move: hf hg hd he hnd hnf; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]]
    ).
    seq 1 140 : (
      ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 ng{1} ng{2}
    ); first (
      inline {1} Secp256k1_fn.M.sg62_update_fg_one;
      inline {1} Secp256k1_fn.M.sg_madd_sn;
      inline {1} Secp256k1_fn.M.sg_madd_ss;
      inline {1} Secp256k1_fn.M.sg_asr62;
      inline {1} Secp256k1_fn.M.mulx_u64;
      seq 49 28 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_41{2} /\ c_lo{1} = acc_lo_41{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> hf hg hd he hnd hnf hne;
           have [-> _] := hf; have [-> _] := hg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 44 26 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_43{2} /\ c_lo{1} = acc_lo_43{2} /\ BArray40.get64 nf_1{2} 0 = nf0{1}.[0] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hf hg hd he hnd hnf hne;
           have [_ [-> _]] := hf; have [_ [-> _]] := hg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 44 25 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_45{2} /\ c_lo{1} = acc_lo_45{2} /\ BArray40.get64 nf_1{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf_1{2} 1 = nf0{1}.[1] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hf hg hd he hnd hnf hne;
           have [_ [_ [-> _]]] := hf; have [_ [_ [-> _]]] := hg; rewrite /= ?Array5.get_setE /= => />
      |
      seq 44 25 : (
        ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ f0{1} = f{1} /\ f_2{2} = f{2} /\ g0{1} = g{1} /\ g_3{2} = g{2} /\ u0{1} = m_rdx_2{2} /\ v0{1} = m_rdx_3{2} /\ m620{1} = m62_3{2} /\ c_hi{1} = acc_hi_47{2} /\ c_lo{1} = acc_lo_47{2} /\ BArray40.get64 nf_1{2} 0 = nf0{1}.[0] /\ BArray40.get64 nf_1{2} 1 = nf0{1}.[1] /\ BArray40.get64 nf_1{2} 2 = nf0{1}.[2] /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2} /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ne{1} ne{2}
      ); [
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hf hg hd he hnd hnf hne;
           have [_ [_ [_ [-> _]]]] := hf; have [_ [_ [_ [-> _]]]] := hg; rewrite /= ?Array5.get_setE /= => />
      |
        by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> -> -> -> -> -> hr0 hr1 hr2 hf hg hd he hnd hnf hne;
           have [_ [_ [_ [_ ->]]]] := hf; have [_ [_ [_ [_ ->]]]] := hg;
           move: hf hg hd he hnd hnf hne; rewrite /eq5_b40 /= ?Array5.get_setE /= => />
      ]]]]
    ).
    seq 1 0 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 0 /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
      first by wp; skip => &1 &2 [#] -> -> -> -> -> _ _ _ _ hnd hne hnf hng; rewrite /= => />.
    rcondt{1} 1; first by auto.
    seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 1 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hnd hne hnf hng;
        have [-> _] := hnd; have [-> _] := hne; have [-> _] := hnf; have [-> _] := hng; rewrite /= ?Array5.get_setE /= => />.
    rcondt{1} 1; first by auto.
    seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 2 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ BArray40.get64 d{2} 1 = d{1}.[1] /\ BArray40.get64 e{2} 1 = e{1}.[1] /\ BArray40.get64 f{2} 1 = f{1}.[1] /\ BArray40.get64 g{2} 1 = g{1}.[1] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hnd hne hnf hng;
        have [_ [-> _]] := hnd; have [_ [-> _]] := hne; have [_ [-> _]] := hnf; have [_ [-> _]] := hng; rewrite /= ?Array5.get_setE /= => />.
    rcondt{1} 1; first by auto.
    seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 3 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ BArray40.get64 d{2} 1 = d{1}.[1] /\ BArray40.get64 e{2} 1 = e{1}.[1] /\ BArray40.get64 f{2} 1 = f{1}.[1] /\ BArray40.get64 g{2} 1 = g{1}.[1] /\ BArray40.get64 d{2} 2 = d{1}.[2] /\ BArray40.get64 e{2} 2 = e{1}.[2] /\ BArray40.get64 f{2} 2 = f{1}.[2] /\ BArray40.get64 g{2} 2 = g{1}.[2] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hnd hne hnf hng;
        have [_ [_ [-> _]]] := hnd; have [_ [_ [-> _]]] := hne; have [_ [_ [-> _]]] := hnf; have [_ [_ [-> _]]] := hng; rewrite /= ?Array5.get_setE /= => />.
    rcondt{1} 1; first by auto.
    seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 4 /\ BArray40.get64 d{2} 0 = d{1}.[0] /\ BArray40.get64 e{2} 0 = e{1}.[0] /\ BArray40.get64 f{2} 0 = f{1}.[0] /\ BArray40.get64 g{2} 0 = g{1}.[0] /\ BArray40.get64 d{2} 1 = d{1}.[1] /\ BArray40.get64 e{2} 1 = e{1}.[1] /\ BArray40.get64 f{2} 1 = f{1}.[1] /\ BArray40.get64 g{2} 1 = g{1}.[1] /\ BArray40.get64 d{2} 2 = d{1}.[2] /\ BArray40.get64 e{2} 2 = e{1}.[2] /\ BArray40.get64 f{2} 2 = f{1}.[2] /\ BArray40.get64 g{2} 2 = g{1}.[2] /\ BArray40.get64 d{2} 3 = d{1}.[3] /\ BArray40.get64 e{2} 3 = e{1}.[3] /\ BArray40.get64 f{2} 3 = f{1}.[3] /\ BArray40.get64 g{2} 3 = g{1}.[3] /\ eq5_b40 nd{1} nd_0{2} /\ eq5_b40 ne{1} ne{2} /\ eq5_b40 nf{1} nf_0{2} /\ eq5_b40 ng{1} ng{2});
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hs8 hs9 hs10 hs11 hnd hne hnf hng;
        have [_ [_ [_ [-> _]]]] := hnd; have [_ [_ [_ [-> _]]]] := hne; have [_ [_ [_ [-> _]]]] := hnf; have [_ [_ [_ [-> _]]]] := hng; rewrite /= ?Array5.get_setE /= => />.
    rcondt{1} 1; first by auto.
    seq 9 8 : (={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_0{2} /\ s_zeta{1} = s_zeta{2} /\ s_iter{1} = s_iter{2} /\ j{1} = 5 /\ eq5_b40 d{1} d{2} /\ eq5_b40 e{1} e{2} /\ eq5_b40 f{1} f{2} /\ eq5_b40 g{1} g{2});
      first by wp; skip => &1 &2 [#] -> -> -> -> -> -> hs0 hs1 hs2 hs3 hs4 hs5 hs6 hs7 hs8 hs9 hs10 hs11 hs12 hs13 hs14 hs15 hnd hne hnf hng;
        have [_ [_ [_ [_ ->]]]] := hnd; have [_ [_ [_ [_ ->]]]] := hne; have [_ [_ [_ [_ ->]]]] := hnf; have [_ [_ [_ [_ ->]]]] := hng; rewrite /eq5_b40 /= ?Array5.get_setE /= => />.
    rcondf{1} 1; first by auto.
    by wp; skip => &1 &2; rewrite /= => />.
  seq 9 10 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\ mask{1} = mask_0{2} /\
    l0{1} = l0{2} /\ l1{1} = l1{2} /\ l2{1} = l2{2} /\ l3{1} = l3{2} /\ l4{1} = l4{2} /\
    eq5_b40 f{1} f{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> _ _ -> hf _ hd _; have [-> [-> [-> [-> ->]]]] := hd; rewrite /= => />.
  seq 14 16 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\ mask{1} = mask_0{2} /\
    l0{1} = l0_1{2} /\ l1{1} = l1_1{2} /\ c{1} = c_4{2} /\
    l2{1} = l2{2} /\ l3{1} = l3{2} /\ l4{1} = l4{2} /\ eq5_b40 f{1} f{2}
  ); first by wp; skip => />.
  seq 18 20 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\
    l0{1} = l0_1{2} /\ l1{1} = l1_1{2} /\ l2{1} = l2_1{2} /\ l3{1} = l3_1{2} /\ l4{1} = l4_1{2} /\
    eq5_b40 f{1} f{2}
  ); first by wp; skip => />.
  seq 17 17 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\
    mask{1} = mask_2{2} /\ nmask{1} = nmask_0{2} /\ c{1} = c_17{2} /\
    ng0{1} = ng0_0{2} /\ ng1{1} = ng1_0{2} /\ ng2{1} = ng2_0{2} /\
    l0{1} = l0_1{2} /\ l1{1} = l1_1{2} /\ l2{1} = l2_1{2} /\ l3{1} = l3_1{2} /\ l4{1} = l4_1{2}
  ); first by wp; skip => &1 &2 [#] -> -> -> -> -> -> -> -> -> hf; have [_ [_ [_ [_ ->]]]] := hf; rewrite /= => />.
  seq 6 6 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\
    mask{1} = mask_2{2} /\ nmask{1} = nmask_0{2} /\
    ng0{1} = ng0_0{2} /\ ng1{1} = ng1_0{2} /\ ng2{1} = ng2_0{2} /\ ng3{1} = ng3_0{2} /\ ng4{1} = ng4_0{2} /\
    l0{1} = l0_1{2} /\ l1{1} = l1_1{2} /\ l2{1} = l2_1{2} /\ l3{1} = l3_1{2} /\ l4{1} = l4_1{2}
  ); first by wp; skip => />.
  seq 15 15 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\
    l0{1} = l0_3{2} /\ l1{1} = l1_3{2} /\ l2{1} = l2_3{2} /\ l3{1} = l3_3{2} /\ l4{1} = l4_3{2}
  ); first by wp; skip => />.
  seq 16 18 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\ m62{1} = m62_4{2} /\ mask{1} = mask_4{2} /\
    l0{1} = l0_5{2} /\ l1{1} = l1_5{2} /\ c{1} = c_25{2} /\
    l2{1} = l2_3{2} /\ l3{1} = l3_3{2} /\ l4{1} = l4_3{2}
  ); first by wp; skip => />.
  seq 18 20 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\
    l0{1} = l0_5{2} /\ l1{1} = l1_5{2} /\ l2{1} = l2_5{2} /\ l3{1} = l3_5{2} /\ l4{1} = l4_5{2}
  ); first by wp; skip => />.
  seq 18 18 : (
    ={Glob.mem} /\ s_rp{1} = s_rp{2} /\ msf{1} = msf_1{2} /\
    t0{1} = t0_43{2} /\ t1{1} = t1_13{2} /\ t2{1} = t2_7{2} /\ t3{1} = t3_7{2}
  ); first by wp; skip => />.
  by wp; skip => &1 &2; rewrite ?addr0_w64 /= => />.
qed.

lemma sfj_k1_fn_inv_ct_low_spec (m0 : global_mem_t) (rp0 ap0 : W64.t) :
  valid_ptr32 rp0 => valid_ptr32 ap0 =>
  phoare [ Secp256k1_fn_low.M.sfj_k1_fn_inv_ct :
    Glob.mem = m0 /\ rp = rp0 /\ ap = ap0 ==>
    0 <= load4_val Glob.mem rp0 < N_K1 /\
    (let a_c = load4_val m0 ap0 %% N_K1 in
      (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
      (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_K1 = 1)) /\
    forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]
  ] = 1%r.
proof.
  move=> hrp hap; bypr => &m; split; first by done.
  move=> [#] hm hr ha.
  have <- :
    Pr[Secp256k1_fn.M.sfj_k1_fn_inv_ct(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       (let a_c = load4_val m0 ap0 %% N_K1 in
         (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
         (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_K1 = 1)) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]] =
    Pr[Secp256k1_fn_low.M.sfj_k1_fn_inv_ct(rp{m}, ap{m}) @ &m :
       0 <= load4_val Glob.mem rp0 < N_K1 /\
       (let a_c = load4_val m0 ap0 %% N_K1 in
         (a_c = 0 => load4_val Glob.mem rp0 = 0) /\
         (a_c <> 0 => (load4_val Glob.mem rp0 * a_c) %% N_K1 = 1)) /\
       forall j, !(W64.to_uint rp0 <= j < W64.to_uint rp0 + 32) => Glob.mem.[j] = m0.[j]].
  - by byequiv sfj_k1_fn_inv_ct_low_equiv => //=.
  - by byphoare (Secp256k1_fn_inv_proof.sfj_k1_fn_inv_ct_spec m0 rp0 ap0 hrp hap) => //=.
qed.
