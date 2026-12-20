(*
 * Silverfire v1.0.0 Non-Crypto Bounded Checksum EasyCrypt Functional Specification
 * and Relational Equivalence Statement Template (`Q12-04`, `Q12-18`, `Q14-10`).
 *
 * Binds:
 *   - Reference Jasmin source: libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz
 *   - MoonBit reference kernel: examples/silverfire-noncrypto/checksum.mbt
 *   - CBMC C11 model:           libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c
 *   - SMT-LIB2 bitvector check: proofs/jasmin/smt/noncrypto_checksum_equiv.smt2
 *
 * EXECUTION STATUS: NEEDS-RUN (pending owner hold T-OWN-02 / T15b for live
 * `jasminc 2026.09.1`, `jasmin-ct`, `jasmin2ec`, and `easycrypt` binaries on host).
 * Do NOT treat this template as a discharged EasyCrypt execution receipt until
 * live `jasmin2ec` extraction and `easycrypt` checking produce a GateVerifier-bound
 * L2 Proved ReceiptV2 on the exact repository tree.
 *)

require import AllCore IntDiv StdOrder.
import IntOrder.

op ADLER16_MOD  : int = 251.
op ADLER16_MOD2 : int = 502.

op valid_lane (x : int) : bool = 0 <= x /\ x < ADLER16_MOD.
op valid_byte (b : int) : bool = 0 <= b /\ b <= 255.

(* Pure functional specification matching checksum.mbt and noncrypto_bounded_checksum.jazz *)
op adler16_reduce_spec (x : int) : int =
  if ADLER16_MOD2 <= x then x - ADLER16_MOD2
  else if ADLER16_MOD <= x then x - ADLER16_MOD
  else x.

op adler16_step_spec (s1 s2 byte_val : int) : int * int =
  let n1 = adler16_reduce_spec (s1 + byte_val) in
  let n2 = adler16_reduce_spec (s2 + n1) in
  (n1, n2).

op adler16_pack_spec (n1 n2 : int) : int = n2 * 256 + n1.

op bounded_checksum_step_spec (s1 s2 byte_val : int) : int =
  let st = adler16_step_spec s1 s2 byte_val in
  adler16_pack_spec st.`1 st.`2.

op bounded_checksum_block4_spec (s1 s2 b0 b1 b2 b3 : int) : int * int * int =
  let st0 = adler16_step_spec s1 s2 b0 in
  let st1 = adler16_step_spec st0.`1 st0.`2 b1 in
  let st2 = adler16_step_spec st1.`1 st1.`2 b2 in
  let st3 = adler16_step_spec st2.`1 st2.`2 b3 in
  (st3.`1, st3.`2, adler16_pack_spec st3.`1 st3.`2).

lemma adler16_reduce_spec_sound (x : int) :
  0 <= x <= 506 =>
  adler16_reduce_spec x = x %% ADLER16_MOD /\ valid_lane (adler16_reduce_spec x).
proof.
  rewrite /adler16_reduce_spec /valid_lane /ADLER16_MOD /ADLER16_MOD2.
  smt().
qed.

lemma adler16_step_spec_bounds (s1 s2 b : int) :
  valid_lane s1 => valid_lane s2 => valid_byte b =>
  valid_lane (adler16_step_spec s1 s2 b).`1 /\
  valid_lane (adler16_step_spec s1 s2 b).`2 /\
  0 <= bounded_checksum_step_spec s1 s2 b < 65536.
proof.
  rewrite /bounded_checksum_step_spec /adler16_pack_spec /adler16_step_spec
          /adler16_reduce_spec /valid_lane /valid_byte /ADLER16_MOD /ADLER16_MOD2.
  smt().
qed.

(* Module signature for Jasmin-extracted reference and rewrite candidates *)
module type NonCryptoChecksumKernel = {
  proc sfj_noncrypto_adler16_step (s1_in : int, s2_in : int, byte_in : int) : int * int * int
  proc sfj_noncrypto_adler16_block4 (s1_in : int, s2_in : int, b0 : int, b1 : int, b2 : int, b3 : int) : int * int * int
}.

(* Frozen reference functional model (to be linked to jasmin2ec output in T15b) *)
module NonCryptoChecksumRef : NonCryptoChecksumKernel = {
  proc sfj_noncrypto_adler16_step (s1_in : int, s2_in : int, byte_in : int) : int * int * int = {
    var raw1, n1, raw2, n2, packed : int;
    raw1 <- s1_in + byte_in;
    n1 <- adler16_reduce_spec raw1;
    raw2 <- s2_in + n1;
    n2 <- adler16_reduce_spec raw2;
    packed <- adler16_pack_spec n1 n2;
    return (n1, n2, packed);
  }

  proc sfj_noncrypto_adler16_block4 (s1_in : int, s2_in : int, b0 : int, b1 : int, b2 : int, b3 : int) : int * int * int = {
    var s1, s2, packed : int;
    (s1, s2, packed) <@ sfj_noncrypto_adler16_step(s1_in, s2_in, b0);
    (s1, s2, packed) <@ sfj_noncrypto_adler16_step(s1, s2, b1);
    (s1, s2, packed) <@ sfj_noncrypto_adler16_step(s1, s2, b2);
    (s1, s2, packed) <@ sfj_noncrypto_adler16_step(s1, s2, b3);
    return (s1, s2, packed);
  }
}.

(* Functional correctness Hoare contract for the frozen reference *)
hoare ref_adler16_step_functional (s1_0 s2_0 b_0 : int) :
  NonCryptoChecksumRef.sfj_noncrypto_adler16_step :
    s1_in = s1_0 /\ s2_in = s2_0 /\ byte_in = b_0 /\
    valid_lane s1_0 /\ valid_lane s2_0 /\ valid_byte b_0
  ==>
    res.`1 = (adler16_step_spec s1_0 s2_0 b_0).`1 /\
    res.`2 = (adler16_step_spec s1_0 s2_0 b_0).`2 /\
    res.`3 = bounded_checksum_step_spec s1_0 s2_0 b_0.
proof.
  proc; wp; skip => &hr [# -> -> -> hs1 hs2 hb].
  by rewrite /bounded_checksum_step_spec /adler16_step_spec.
qed.

(*
 * Relational equivalence obligation template for Stage 5/6 rewrite candidates (Q12-04):
 * Given a rewritten candidate module `Cand : NonCryptoChecksumKernel` extracted
 * through `jasmin2ec`, Stage 5/6 requires proving:
 *
 *   equiv noncrypto_bounded_checksum_step_equiv :
 *     NonCryptoChecksumRef.sfj_noncrypto_adler16_step ~ Cand.sfj_noncrypto_adler16_step :
 *       ={s1_in, s2_in, byte_in} /\
 *       valid_lane s1_in{1} /\ valid_lane s2_in{1} /\ valid_byte byte_in{1}
 *     ==> ={res}.
 *
 *   equiv noncrypto_bounded_checksum_block4_equiv :
 *     NonCryptoChecksumRef.sfj_noncrypto_adler16_block4 ~ Cand.sfj_noncrypto_adler16_block4 :
 *       ={s1_in, s2_in, b0, b1, b2, b3} /\
 *       valid_lane s1_in{1} /\ valid_lane s2_in{1} /\
 *       valid_byte b0{1} /\ valid_byte b1{1} /\ valid_byte b2{1} /\ valid_byte b3{1}
 *     ==> ={res}.
 *
 * Live solver check: NEEDS-RUN (pending T-OWN-02 EasyCrypt + jasmin2ec installation).
 *)
section CandidateRelationalEquivTemplate.
  declare module Cand <: NonCryptoChecksumKernel.

  (* Self-equivalence sanity lemma for the frozen reference against itself *)
  equiv ref_step_self_equiv :
    NonCryptoChecksumRef.sfj_noncrypto_adler16_step ~ NonCryptoChecksumRef.sfj_noncrypto_adler16_step :
      ={s1_in, s2_in, byte_in} /\
      valid_lane s1_in{1} /\ valid_lane s2_in{1} /\ valid_byte byte_in{1}
    ==> ={res}.
  proof.
    proc; wp; skip => />.
  qed.
end section CandidateRelationalEquivTemplate.
