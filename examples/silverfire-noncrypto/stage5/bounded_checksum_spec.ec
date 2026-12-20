(*
 * Silverfire v1.0.0 Non-Crypto Stage 5 EasyCrypt Functional Specification (Q14-10)
 *
 * Binds the straight-line bounded Adler-16 rolling checksum kernel (`adler16_step`,
 * `adler16_pack`, `bounded_checksum_step`) corresponding to an authored <=200-line
 * straight-line x86-64 `.jazz` kernel contract.
 *
 * Status note: authored functional specification artifact for Q14-10; live
 * `easycrypt` solver execution is `NEEDS-RUN` on hosts without `easycrypt`
 * installed, and Stage 5/6 `.jazz` execution (Q14-09) is owned separately by T15b.
 *)

require import AllCore IntDiv StdOrder.
import IntOrder.

op ADLER16_MOD : int = 251.

op valid_adler16_lane (x : int) : bool = 0 <= x /\ x < ADLER16_MOD.
op valid_byte_val (b : int) : bool = 0 <= b /\ b <= 255.

(* Pure functional specification matching checksum.mbt::adler16_reduce *)
op adler16_reduce_spec (x : int) : int =
  if 502 <= x then x - 502
  else if 251 <= x then x - 251
  else x.

(* Pure functional specification matching checksum.mbt::adler16_step *)
op adler16_step (s1 s2 byte_val : int) : int * int =
  let n1 = adler16_reduce_spec (s1 + byte_val) in
  let n2 = adler16_reduce_spec (s2 + n1) in
  (n1, n2).

(* Pure functional specification matching checksum.mbt::adler16_pack *)
op adler16_pack (s1 s2 : int) : int = s2 * 256 + s1.

(* Pure functional specification matching checksum.mbt::bounded_checksum_step *)
op bounded_checksum_step (s1 s2 byte_val : int) : int =
  let st = adler16_step s1 s2 byte_val in
  adler16_pack st.`1 st.`2.

lemma adler16_reduce_spec_mod (x : int) :
  0 <= x <= 506 =>
  adler16_reduce_spec x = x %% ADLER16_MOD /\ valid_adler16_lane (adler16_reduce_spec x).
proof.
  rewrite /adler16_reduce_spec /valid_adler16_lane /ADLER16_MOD.
  smt().
qed.

lemma adler16_step_preserves_bounds (s1 s2 b : int) :
  valid_adler16_lane s1 =>
  valid_adler16_lane s2 =>
  valid_byte_val b =>
  valid_adler16_lane (adler16_step s1 s2 b).`1 /\
  valid_adler16_lane (adler16_step s1 s2 b).`2.
proof.
  rewrite /adler16_step /adler16_reduce_spec /valid_adler16_lane /valid_byte_val /ADLER16_MOD.
  smt().
qed.

(* Straight-line Stage 5 kernel module signature and Hoare functional contract *)
module type BoundedChecksumKernel = {
  proc adler16_step_proc (s1 : int, s2 : int, byte_val : int) : int * int
  proc bounded_checksum_step_proc (s1 : int, s2 : int, byte_val : int) : int
}.

module BoundedChecksumRef : BoundedChecksumKernel = {
  proc adler16_step_proc (s1 : int, s2 : int, byte_val : int) : int * int = {
    var raw1, n1, raw2, n2 : int;
    raw1 <- s1 + byte_val;
    n1 <- adler16_reduce_spec raw1;
    raw2 <- s2 + n1;
    n2 <- adler16_reduce_spec raw2;
    return (n1, n2);
  }

  proc bounded_checksum_step_proc (s1 : int, s2 : int, byte_val : int) : int = {
    var st : int * int;
    st <@ adler16_step_proc(s1, s2, byte_val);
    return adler16_pack st.`1 st.`2;
  }
}.

hoare adler16_step_functional_correctness (s1_0 s2_0 b_0 : int) :
  BoundedChecksumRef.adler16_step_proc :
    s1 = s1_0 /\ s2 = s2_0 /\ byte_val = b_0 /\
    valid_adler16_lane s1_0 /\ valid_adler16_lane s2_0 /\ valid_byte_val b_0
  ==>
    res = adler16_step s1_0 s2_0 b_0 /\
    valid_adler16_lane res.`1 /\ valid_adler16_lane res.`2.
proof.
  proc.
  wp; skip => &hr [# -> -> -> hs1 hs2 hb].
  split; [by rewrite /adler16_step | by apply adler16_step_preserves_bounds].
qed.

hoare bounded_checksum_step_functional_correctness (s1_0 s2_0 b_0 : int) :
  BoundedChecksumRef.bounded_checksum_step_proc :
    s1 = s1_0 /\ s2 = s2_0 /\ byte_val = b_0 /\
    valid_adler16_lane s1_0 /\ valid_adler16_lane s2_0 /\ valid_byte_val b_0
  ==>
    res = bounded_checksum_step s1_0 s2_0 b_0 /\ 0 <= res /\ res < 65536.
proof.
  proc.
  call (adler16_step_functional_correctness s1_0 s2_0 b_0).
  skip => &hr [# -> -> -> hs1 hs2 hb].
  split => // res [# -> h1 h2].
  rewrite /bounded_checksum_step /adler16_pack /valid_adler16_lane /ADLER16_MOD in h1 h2 *.
  smt().
qed.
