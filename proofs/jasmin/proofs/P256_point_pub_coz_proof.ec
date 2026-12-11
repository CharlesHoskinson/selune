(* Layer C Verification: Co-Z Forward & Backward Table Precomputation for p256_point_pub *)

require import AllCore IntDiv CoreMap List Distr Ring StdOrder StdBigop ZModP.
from Jasmin require import JModel_x86.
require import Array4 Array8 Array12 Array96.
require import Common Primes EllipticCurve P256_fp_mont_proof P256_curve P256_pub_math P256_point_pub P256_point_pub_field_proof P256_point_pub_jac_proof.

import SLH64 Ring.IntID IntOrder Bigint.

(* ============================================================================ *)
(* Part 1: Array96 Co-Z Buffer Slot & Word-Offset Helpers (No ZModpField)      *)
(* ============================================================================ *)

section P256CoZHelpers.

op qbuf_slot4 (q : W64.t Array96.t) (off : int) : W64.t Array4.t =
  Array4.init (fun j => q.[off + j]).

op qbuf_x (q : W64.t Array96.t) (k : int) : int =
  val4_arr (qbuf_slot4 q (8 * k)).

op qbuf_y (q : W64.t Array96.t) (k : int) : int =
  val4_arr (qbuf_slot4 q (8 * k + 4)).

op qbuf_h (q : W64.t Array96.t) (k : int) : int =
  val4_arr (qbuf_slot4 q (64 + 4 * (k - 1))).

op qbuf_z (q : W64.t Array96.t) : int =
  val4_arr (qbuf_slot4 q 92).

op qbuf_pt_arr (q : W64.t Array96.t) (k : int) : W64.t Array8.t =
  Array8.init (fun j => q.[8 * k + j]).

lemma qbuf_pt_arr_x (q : W64.t Array96.t) (k : int) :
  arr8_x (qbuf_pt_arr q k) = qbuf_x q k.
proof.
  by rewrite /arr8_x /qbuf_x /qbuf_slot4 /qbuf_pt_arr /val4_arr !Array4.initiE //= !Array8.initiE //=.
qed.

lemma qbuf_pt_arr_y (q : W64.t Array96.t) (k : int) :
  arr8_y (qbuf_pt_arr q k) = qbuf_y q k.
proof.
  by rewrite /arr8_y /qbuf_y /qbuf_slot4 /qbuf_pt_arr /val4_arr !Array4.initiE //= !Array8.initiE //=.
qed.

lemma qbuf_slot4_bounds (q : W64.t Array96.t) (off : int) :
  0 <= val4_arr (qbuf_slot4 q off) < W4.
proof. exact val4_arr_bounds. qed.

lemma qbuf_slot4_eq_of_mem (q1 q2 : W64.t Array96.t) (off : int) :
  (forall j, 0 <= j < 4 => q1.[off + j] = q2.[off + j]) =>
  qbuf_slot4 q1 off = qbuf_slot4 q2 off.
proof.
  move=> h; apply Array4.ext_eq => j hj.
  by rewrite /qbuf_slot4 !Array4.initiE //=; exact (h j hj).
qed.

lemma arr4_load_qbuf_slot4 (q : W64.t Array96.t) (a : W64.t Array4.t) (off i0 i1 i2 i3 : int) :
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  a.[0 <- q.[i0]].[1 <- q.[i1]].[2 <- q.[i2]].[3 <- q.[i3]] = qbuf_slot4 q off.
proof.
  move=> -> -> -> ->; apply Array4.ext_eq => j hj.
  by rewrite /qbuf_slot4 Array4.initiE //= !Array4.get_setE //=; smt().
qed.

lemma qbuf_slot4_set4_eq (q : W64.t Array96.t) (off i0 i1 i2 i3 : int) (r0 r1 r2 r3 : W64.t) :
  0 <= off <= 92 =>
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  qbuf_slot4 q.[i0 <- r0].[i1 <- r1].[i2 <- r2].[i3 <- r3] off =
  witness.[0 <- r0].[1 <- r1].[2 <- r2].[3 <- r3].
proof.
  move=> hoff -> -> -> ->; apply Array4.ext_eq => j hj.
  rewrite /qbuf_slot4 Array4.initiE //=; do! (rewrite Array96.get_setE 1:/#); do! (rewrite Array4.get_setE 1://); smt().
qed.

lemma qbuf_slot4_set4_val (q : W64.t Array96.t) (off i0 i1 i2 i3 : int) (r0 r1 r2 r3 : W64.t) :
  0 <= off <= 92 =>
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  val4_arr (qbuf_slot4 q.[i0 <- r0].[i1 <- r1].[i2 <- r2].[i3 <- r3] off) = val4 r0 r1 r2 r3.
proof.
  move=> hoff -> -> -> ->.
  rewrite /val4_arr /qbuf_slot4 !Array4.initiE //=; do! (rewrite Array96.get_setE 1:/#); smt().
qed.

lemma qbuf_slot4_set4_frame (q : W64.t Array96.t) (off' off i0 i1 i2 i3 : int) (r0 r1 r2 r3 : W64.t) :
  0 <= off <= 92 => 0 <= off' <= 92 =>
  (off' + 4 <= off \/ off + 4 <= off') =>
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  qbuf_slot4 q.[i0 <- r0].[i1 <- r1].[i2 <- r2].[i3 <- r3] off' = qbuf_slot4 q off'.
proof.
  move=> hoff hoff' hdisj -> -> -> ->; apply qbuf_slot4_eq_of_mem => j hj.
  do! (rewrite Array96.get_setE 1:/#); smt().
qed.

lemma qbuf_slot4_set8_x (q : W64.t Array96.t) (off : int) (xn yn : W64.t Array4.t)
    (i0 i1 i2 i3 i4 i5 i6 i7 : int) :
  0 <= off <= 88 =>
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  i4 = off + 4 => i5 = off + 5 => i6 = off + 6 => i7 = off + 7 =>
  qbuf_slot4 q.[i0 <- xn.[0]].[i1 <- xn.[1]].[i2 <- xn.[2]].[i3 <- xn.[3]]
               .[i4 <- yn.[0]].[i5 <- yn.[1]].[i6 <- yn.[2]].[i7 <- yn.[3]] off = xn.
proof.
  move=> hoff -> -> -> -> -> -> -> ->; apply Array4.ext_eq => j hj.
  rewrite /qbuf_slot4 Array4.initiE //=; do! (rewrite Array96.get_setE 1:/#); smt().
qed.

lemma qbuf_slot4_set8_y (q : W64.t Array96.t) (off : int) (xn yn : W64.t Array4.t)
    (i0 i1 i2 i3 i4 i5 i6 i7 : int) :
  0 <= off <= 88 =>
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  i4 = off + 4 => i5 = off + 5 => i6 = off + 6 => i7 = off + 7 =>
  qbuf_slot4 q.[i0 <- xn.[0]].[i1 <- xn.[1]].[i2 <- xn.[2]].[i3 <- xn.[3]]
               .[i4 <- yn.[0]].[i5 <- yn.[1]].[i6 <- yn.[2]].[i7 <- yn.[3]] (off + 4) = yn.
proof.
  move=> hoff -> -> -> -> -> -> -> ->; apply Array4.ext_eq => j hj.
  rewrite /qbuf_slot4 Array4.initiE //=; do! (rewrite Array96.get_setE 1:/#); smt().
qed.

lemma qbuf_slot4_set8_frame (q : W64.t Array96.t) (off' off : int) (xn yn : W64.t Array4.t)
    (i0 i1 i2 i3 i4 i5 i6 i7 : int) :
  0 <= off <= 88 => 0 <= off' <= 92 =>
  (off' + 4 <= off \/ off + 8 <= off') =>
  i0 = off => i1 = off + 1 => i2 = off + 2 => i3 = off + 3 =>
  i4 = off + 4 => i5 = off + 5 => i6 = off + 6 => i7 = off + 7 =>
  qbuf_slot4 q.[i0 <- xn.[0]].[i1 <- xn.[1]].[i2 <- xn.[2]].[i3 <- xn.[3]]
               .[i4 <- yn.[0]].[i5 <- yn.[1]].[i6 <- yn.[2]].[i7 <- yn.[3]] off' =
  qbuf_slot4 q off'.
proof.
  move=> hoff hoff' hdisj -> -> -> -> -> -> -> ->; apply qbuf_slot4_eq_of_mem => j hj.
  do! (rewrite Array96.get_setE 1:/#); smt().
qed.

lemma coz_base4_eq (idx : W64.t) :
  1 <= W64.to_uint idx <= 7 =>
  W64.to_uint (((idx - W64.one) `<<` W8.of_int 2) + W64.of_int 64) =
  64 + 4 * (W64.to_uint idx - 1).
proof.
  move=> [hlo hhi].
  have hm1 : W64.to_uint (idx - W64.one) = W64.to_uint idx - 1
    by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
  have hsh : W64.to_uint ((idx - W64.one) `<<` W8.of_int 2) = 4 * (W64.to_uint idx - 1)
    by rewrite (W64.shl_shlw 2 _ _) 1:// W64.to_uint_shl 1:// hm1 W64_mod /W modz_small; smt().
  rewrite W64.to_uintD_small; [rewrite hsh W64.of_uintK W64_mod /W; smt() | rewrite hsh W64.of_uintK W64_mod /W; smt()].
qed.

lemma coz_base8_eq (idx : W64.t) :
  0 <= W64.to_uint idx <= 7 =>
  W64.to_uint (idx `<<` W8.of_int 3) = 8 * W64.to_uint idx.
proof.
  move=> [hlo hhi].
  by rewrite (W64.shl_shlw 3 _ _) 1:// W64.to_uint_shl 1:// W64_mod /W modz_small; smt().
qed.

lemma coz_w64_add1_small (p : W64.t) :
  0 <= W64.to_uint p < 96 =>
  W64.to_uint (p + W64.one) = W64.to_uint p + 1.
proof.
  move=> hp; rewrite W64.to_uintD_small; [rewrite W64.to_uint1 W64_mod /W; smt() | rewrite W64.to_uint1 //].
qed.

lemma coz_w64_sub1_small (p : W64.t) :
  1 <= W64.to_uint p < 96 =>
  W64.to_uint (p - W64.one) = W64.to_uint p - 1.
proof.
  move=> hp; rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1 //].
qed.

lemma coz_w64_add1_eq (k : int) :
  0 <= k < 16 => W64.of_int k + W64.one = W64.of_int (k + 1).
proof.
  move=> hk; apply W64.to_uint_eq; rewrite W64.to_uintD_small;
    [rewrite W64.to_uint1 W64.of_uintK W64_mod /W; smt() | rewrite W64.to_uint1 !W64.of_uintK W64_mod /W; smt()].
qed.

lemma coz_w64_sub1_eq (k : int) :
  1 <= k < 16 => W64.of_int k - W64.one = W64.of_int (k - 1).
proof.
  move=> hk; apply W64.to_uint_eq; rewrite W64.to_uintB;
    [rewrite W64.uleE W64.to_uint1 W64.of_uintK W64_mod /W; smt() | rewrite W64.to_uint1 !W64.of_uintK W64_mod /W; smt()].
qed.

lemma coz_base4_off (idx : W64.t) (k : int) :
  1 <= W64.to_uint idx <= 7 => 64 <= k < 68 =>
  W64.to_uint (((idx - W64.one) `<<` W8.of_int 2) + W64.of_int k) =
  4 * (W64.to_uint idx - 1) + k.
proof.
  move=> [hlo hhi] hk.
  have hm1 : W64.to_uint (idx - W64.one) = W64.to_uint idx - 1
    by rewrite W64.to_uintB; [rewrite W64.uleE W64.to_uint1; smt() | rewrite W64.to_uint1].
  have hsh : W64.to_uint ((idx - W64.one) `<<` W8.of_int 2) = 4 * (W64.to_uint idx - 1)
    by rewrite (W64.shl_shlw 2 _ _) 1:// W64.to_uint_shl 1:// hm1 W64_mod /W modz_small; smt().
  rewrite W64.to_uintD_small; [rewrite hsh W64.of_uintK W64_mod /W; smt() | rewrite hsh W64.of_uintK W64_mod /W; smt()].
qed.

lemma coz_base8_1 (idx : W64.t) :
  0 <= W64.to_uint idx <= 7 =>
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.one) = 8 * W64.to_uint idx + 1.
proof.
  move=> [hlo hhi].
  have hsh : W64.to_uint (idx `<<` W8.of_int 3) = 8 * W64.to_uint idx
    by rewrite (W64.shl_shlw 3 _ _) 1:// W64.to_uint_shl 1:// W64_mod /W modz_small; smt().
  by rewrite W64.to_uintD_small; [rewrite hsh W64.to_uint1 W64_mod /W; smt() | rewrite hsh W64.to_uint1].
qed.

lemma coz_base8_off (idx : W64.t) (d : int) :
  0 <= W64.to_uint idx <= 7 => 0 <= d < 8 =>
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int d) = 8 * W64.to_uint idx + d.
proof.
  move=> [hlo hhi] hd.
  have hsh : W64.to_uint (idx `<<` W8.of_int 3) = 8 * W64.to_uint idx
    by rewrite (W64.shl_shlw 3 _ _) 1:// W64.to_uint_shl 1:// W64_mod /W modz_small; smt().
  by rewrite W64.to_uintD_small; [rewrite hsh W64.of_uintK W64_mod /W; smt() | rewrite hsh W64.of_uintK W64_mod /W; smt()].
qed.

lemma coz_w64_add_small (p : W64.t) (d : int) :
  0 <= W64.to_uint p < 96 => 0 <= d < 8 =>
  W64.to_uint (p + W64.of_int d) = W64.to_uint p + d.
proof.
  move=> hp hd; rewrite W64.to_uintD_small; [rewrite W64.of_uintK W64_mod /W; smt() | rewrite W64.of_uintK W64_mod /W; smt()].
qed.

lemma qbuf_set4_h_props (q : W64.t Array96.t) (ii : int) (r0 r1 r2 r3 : W64.t) :
  1 <= ii <= 7 =>
  let q' = q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
            .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] in
  qbuf_h q' ii = val4 r0 r1 r2 r3 /\
  qbuf_x q' 0 = qbuf_x q 0 /\
  qbuf_y q' 0 = qbuf_y q 0 /\
  (forall j, 1 <= j < ii => qbuf_h q' j = qbuf_h q j) /\
  (forall j, 1 <= j < ii => qbuf_x q' j = qbuf_x q j) /\
  (forall j, 1 <= j < ii => qbuf_y q' j = qbuf_y q j).
proof.
  move=> hii /=; pose b := 64 + 4 * (ii - 1).
  have h1 : qbuf_h q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
                    .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] ii = val4 r0 r1 r2 r3
    by rewrite /qbuf_h (qbuf_slot4_set4_val q b _ _ _ _ r0 r1 r2 r3) //; smt().
  have h2 : qbuf_x q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
                    .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] 0 = qbuf_x q 0
    by rewrite /qbuf_x; congr; apply (qbuf_slot4_set4_frame q _ b) => //; smt().
  have h3 : qbuf_y q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
                    .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] 0 = qbuf_y q 0
    by rewrite /qbuf_y; congr; apply (qbuf_slot4_set4_frame q _ b) => //; smt().
  have h4 : forall j, 1 <= j < ii =>
      qbuf_h q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
              .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] j = qbuf_h q j
    by move=> j hj; rewrite /qbuf_h; congr; apply (qbuf_slot4_set4_frame q _ b) => //; smt().
  have h5 : forall j, 1 <= j < ii =>
      qbuf_x q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
              .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] j = qbuf_x q j
    by move=> j hj; rewrite /qbuf_x; congr; apply (qbuf_slot4_set4_frame q _ b) => //; smt().
  have h6 : forall j, 1 <= j < ii =>
      qbuf_y q.[4 * (ii - 1) + 64 <- r0].[4 * (ii - 1) + 65 <- r1]
              .[4 * (ii - 1) + 66 <- r2].[4 * (ii - 1) + 67 <- r3] j = qbuf_y q j
    by move=> j hj; rewrite /qbuf_y; congr; apply (qbuf_slot4_set4_frame q _ b) => //; smt().
  by split; [exact h1 | split; [exact h2 | split; [exact h3 | split; [exact h4 | split; [exact h5 | exact h6]]]]].
qed.

lemma qbuf_set8_fwd_props (q : W64.t Array96.t) (ii : int) (xn yn : W64.t Array4.t) :
  1 <= ii <= 7 =>
  let q' = q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]]
            .[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
            .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]]
            .[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] in
  qbuf_x q' ii = val4_arr xn /\
  qbuf_y q' ii = val4_arr yn /\
  qbuf_x q' 0 = qbuf_x q 0 /\
  qbuf_y q' 0 = qbuf_y q 0 /\
  (forall j, 1 <= j <= 7 => qbuf_h q' j = qbuf_h q j) /\
  (forall j, 1 <= j < ii => qbuf_x q' j = qbuf_x q j) /\
  (forall j, 1 <= j < ii => qbuf_y q' j = qbuf_y q j).
proof.
  move=> hii /=.
  have h1 : qbuf_x q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
                    .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] ii = val4_arr xn
    by rewrite /qbuf_x; congr; apply (qbuf_slot4_set8_x q (8 * ii) xn yn) => //; smt().
  have h2 : qbuf_y q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
                    .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] ii = val4_arr yn
    by rewrite /qbuf_y; congr; apply (qbuf_slot4_set8_y q (8 * ii) xn yn) => //; smt().
  have h3 : qbuf_x q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
                    .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] 0 = qbuf_x q 0
    by rewrite /qbuf_x; congr; apply (qbuf_slot4_set8_frame q _ (8 * ii) xn yn) => //; smt().
  have h4 : qbuf_y q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
                    .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] 0 = qbuf_y q 0
    by rewrite /qbuf_y; congr; apply (qbuf_slot4_set8_frame q _ (8 * ii) xn yn) => //; smt().
  have h5 : forall j, 1 <= j <= 7 =>
      qbuf_h q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
              .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] j = qbuf_h q j
    by move=> j hj; rewrite /qbuf_h; congr; apply (qbuf_slot4_set8_frame q _ (8 * ii) xn yn) => //; smt().
  have h6 : forall j, 1 <= j < ii =>
      qbuf_x q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
              .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] j = qbuf_x q j
    by move=> j hj; rewrite /qbuf_x; congr; apply (qbuf_slot4_set8_frame q _ (8 * ii) xn yn) => //; smt().
  have h7 : forall j, 1 <= j < ii =>
      qbuf_y q.[8 * ii <- xn.[0]].[8 * ii + 1 <- xn.[1]].[8 * ii + 2 <- xn.[2]].[8 * ii + 3 <- xn.[3]]
              .[8 * ii + 4 <- yn.[0]].[8 * ii + 5 <- yn.[1]].[8 * ii + 6 <- yn.[2]].[8 * ii + 7 <- yn.[3]] j = qbuf_y q j
    by move=> j hj; rewrite /qbuf_y; congr; apply (qbuf_slot4_set8_frame q _ (8 * ii) xn yn) => //; smt().
  by split; [exact h1 | split; [exact h2 | split; [exact h3 | split; [exact h4 | split; [exact h5 | split; [exact h6 | exact h7]]]]]].
qed.

lemma qbuf_set4_z_props (q : W64.t Array96.t) (r0 r1 r2 r3 : W64.t) :
  let q' = q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] in
  qbuf_z q' = val4 r0 r1 r2 r3 /\
  qbuf_x q' 0 = qbuf_x q 0 /\
  qbuf_y q' 0 = qbuf_y q 0 /\
  (forall j, 1 <= j <= 7 => qbuf_h q' j = qbuf_h q j) /\
  (forall j, 1 <= j < 8 => qbuf_x q' j = qbuf_x q j) /\
  (forall j, 1 <= j < 8 => qbuf_y q' j = qbuf_y q j).
proof.
  move=> /=.
  have h1 : qbuf_z q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] = val4 r0 r1 r2 r3
    by rewrite /qbuf_z (qbuf_slot4_set4_val q 92 92 93 94 95 r0 r1 r2 r3).
  have h2 : qbuf_x q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] 0 = qbuf_x q 0
    by rewrite /qbuf_x; congr; apply (qbuf_slot4_set4_frame q _ 92) => //.
  have h3 : qbuf_y q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] 0 = qbuf_y q 0
    by rewrite /qbuf_y; congr; apply (qbuf_slot4_set4_frame q _ 92) => //.
  have h4 : forall j, 1 <= j <= 7 => qbuf_h q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] j = qbuf_h q j
    by move=> j hj; rewrite /qbuf_h; congr; apply (qbuf_slot4_set4_frame q _ 92) => //; smt().
  have h5 : forall j, 1 <= j < 8 => qbuf_x q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] j = qbuf_x q j
    by move=> j hj; rewrite /qbuf_x; congr; apply (qbuf_slot4_set4_frame q _ 92) => //; smt().
  have h6 : forall j, 1 <= j < 8 => qbuf_y q.[92 <- r0].[93 <- r1].[94 <- r2].[95 <- r3] j = qbuf_y q j
    by move=> j hj; rewrite /qbuf_y; congr; apply (qbuf_slot4_set4_frame q _ 92) => //; smt().
  by split; [exact h1 | split; [exact h2 | split; [exact h3 | split; [exact h4 | split; [exact h5 | exact h6]]]]].
qed.

lemma qbuf_set8_bwd_props (q : W64.t Array96.t) (k : int) (x0 x1 x2 x3 y0 y1 y2 y3 : W64.t) :
  1 <= k <= 7 =>
  let q' = q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
            .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] in
  qbuf_x q' k = val4 x0 x1 x2 x3 /\
  qbuf_y q' k = val4 y0 y1 y2 y3 /\
  qbuf_x q' 0 = qbuf_x q 0 /\
  qbuf_y q' 0 = qbuf_y q 0 /\
  (forall j, 1 <= j <= 7 => qbuf_h q' j = qbuf_h q j) /\
  (forall j, 0 <= j < 8 => j <> k => qbuf_x q' j = qbuf_x q j) /\
  (forall j, 0 <= j < 8 => j <> k => qbuf_y q' j = qbuf_y q j).
proof.
  move=> hk /=.
  pose xn := Array4.init (fun j => if j = 0 then x0 else if j = 1 then x1 else if j = 2 then x2 else x3).
  pose yn := Array4.init (fun j => if j = 0 then y0 else if j = 1 then y1 else if j = 2 then y2 else y3).
  have hxn0 : xn.[0] = x0 by rewrite /xn Array4.initiE //=.
  have hxn1 : xn.[1] = x1 by rewrite /xn Array4.initiE //=.
  have hxn2 : xn.[2] = x2 by rewrite /xn Array4.initiE //=.
  have hxn3 : xn.[3] = x3 by rewrite /xn Array4.initiE //=.
  have hyn0 : yn.[0] = y0 by rewrite /yn Array4.initiE //=.
  have hyn1 : yn.[1] = y1 by rewrite /yn Array4.initiE //=.
  have hyn2 : yn.[2] = y2 by rewrite /yn Array4.initiE //=.
  have hyn3 : yn.[3] = y3 by rewrite /yn Array4.initiE //=.
  have hxn_v : val4_arr xn = val4 x0 x1 x2 x3 by rewrite /val4_arr hxn0 hxn1 hxn2 hxn3.
  have hyn_v : val4_arr yn = val4 y0 y1 y2 y3 by rewrite /val4_arr hyn0 hyn1 hyn2 hyn3.
  have h1 : qbuf_x q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
                    .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] k = val4 x0 x1 x2 x3
    by rewrite /qbuf_x -hxn_v; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_x q (8 * k) xn yn) => //; smt().
  have h2 : qbuf_y q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
                    .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] k = val4 y0 y1 y2 y3
    by rewrite /qbuf_y -hyn_v; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_y q (8 * k) xn yn) => //; smt().
  have h3 : qbuf_x q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
                    .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] 0 = qbuf_x q 0
    by rewrite /qbuf_x; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_frame q _ (8 * k) xn yn) => //; smt().
  have h4 : qbuf_y q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
                    .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] 0 = qbuf_y q 0
    by rewrite /qbuf_y; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_frame q _ (8 * k) xn yn) => //; smt().
  have h5 : forall j, 1 <= j <= 7 =>
      qbuf_h q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
              .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] j = qbuf_h q j
    by move=> j hj; rewrite /qbuf_h; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_frame q _ (8 * k) xn yn) => //; smt().
  have h6 : forall j, 0 <= j < 8 => j <> k =>
      qbuf_x q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
              .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] j = qbuf_x q j
    by move=> j hj hne; rewrite /qbuf_x; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_frame q _ (8 * k) xn yn) => //; smt().
  have h7 : forall j, 0 <= j < 8 => j <> k =>
      qbuf_y q.[8 * k <- x0].[8 * k + 1 <- x1].[8 * k + 2 <- x2].[8 * k + 3 <- x3]
              .[8 * k + 4 <- y0].[8 * k + 5 <- y1].[8 * k + 6 <- y2].[8 * k + 7 <- y3] j = qbuf_y q j
    by move=> j hj hne; rewrite /qbuf_y; congr; rewrite -hxn0 -hxn1 -hxn2 -hxn3 -hyn0 -hyn1 -hyn2 -hyn3; apply (qbuf_slot4_set8_frame q _ (8 * k) xn yn) => //; smt().
  by split; [exact h1 | split; [exact h2 | split; [exact h3 | split; [exact h4 | split; [exact h5 | split; [exact h6 | exact h7]]]]]].
qed.

lemma coz_to_uint_of_int_small (k : int) :
  0 <= k <= 16 => W64.to_uint (W64.of_int k) = k.
proof.
  by move=> hk; rewrite W64.of_uintK W64_mod /W modz_small; smt().
qed.

lemma coz_inc_props (s : W64.t) (ii : int) :
  1 <= ii <= 7 => W64.to_uint s = ii =>
  W64.to_uint (s + W64.one) = ii + 1 /\
  s + W64.one = W64.of_int (ii + 1) /\
  1 <= ii + 1 <= 8 /\
  0 <= W64.to_uint s <= 7.
proof.
  move=> hii hs.
  have h1 : W64.to_uint (s + W64.one) = ii + 1 by rewrite coz_w64_add1_small hs; smt().
  have h2 : s + W64.one = W64.of_int (ii + 1) by apply W64.to_uint_eq; rewrite h1 coz_to_uint_of_int_small; smt().
  by smt().
qed.

lemma coz_base8_all (idx : W64.t) :
  0 <= W64.to_uint idx <= 7 =>
  W64.to_uint (idx `<<` W8.of_int 3) = 8 * W64.to_uint idx /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.one) = 8 * W64.to_uint idx + 1 /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int 2) = 8 * W64.to_uint idx + 2 /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int 3) = 8 * W64.to_uint idx + 3 /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int 4) = 8 * W64.to_uint idx + 4 /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int 5) = 8 * W64.to_uint idx + 5 /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int 6) = 8 * W64.to_uint idx + 6 /\
  W64.to_uint ((idx `<<` W8.of_int 3) + W64.of_int 7) = 8 * W64.to_uint idx + 7.
proof.
  move=> hbd.
  split; [exact (coz_base8_eq idx hbd) |].
  split; [exact (coz_base8_1 idx hbd) |].
  by smt(coz_base8_off).
qed.

lemma coz_base4_all (idx : W64.t) :
  1 <= W64.to_uint idx <= 7 =>
  W64.to_uint (((idx - W64.one) `<<` W8.of_int 2) + W64.of_int 64) = 4 * (W64.to_uint idx - 1) + 64 /\
  W64.to_uint (((idx - W64.one) `<<` W8.of_int 2) + W64.of_int 65) = 4 * (W64.to_uint idx - 1) + 65 /\
  W64.to_uint (((idx - W64.one) `<<` W8.of_int 2) + W64.of_int 66) = 4 * (W64.to_uint idx - 1) + 66 /\
  W64.to_uint (((idx - W64.one) `<<` W8.of_int 2) + W64.of_int 67) = 4 * (W64.to_uint idx - 1) + 67.
proof. by move=> hbd; smt(coz_base4_off). qed.

lemma coz_w64_add8_all (p : W64.t) :
  0 <= W64.to_uint p < 96 =>
  W64.to_uint (p + W64.one) = W64.to_uint p + 1 /\
  W64.to_uint (p + W64.of_int 2) = W64.to_uint p + 2 /\
  W64.to_uint (p + W64.of_int 3) = W64.to_uint p + 3 /\
  W64.to_uint (p + W64.of_int 4) = W64.to_uint p + 4 /\
  W64.to_uint (p + W64.of_int 5) = W64.to_uint p + 5 /\
  W64.to_uint (p + W64.of_int 6) = W64.to_uint p + 6 /\
  W64.to_uint (p + W64.of_int 7) = W64.to_uint p + 7.
proof.
  move=> hp.
  split; [exact (coz_w64_add1_small p hp) | by smt(coz_w64_add_small)].
qed.

lemma coz_arr4_load_y (q : W64.t Array96.t) (a : W64.t Array4.t) (k : int) :
  a.[0 <- q.[8 * k + 4]].[1 <- q.[8 * k + 5]].[2 <- q.[8 * k + 6]].[3 <- q.[8 * k + 7]] =
  qbuf_slot4 q (8 * k + 4).
proof. by apply (arr4_load_qbuf_slot4 q a (8 * k + 4)) => //; smt(). qed.

lemma coz_arr4_load_h (q : W64.t Array96.t) (a : W64.t Array4.t) (k : int) :
  a.[0 <- q.[4 * (k - 1) + 64]].[1 <- q.[4 * (k - 1) + 65]].[2 <- q.[4 * (k - 1) + 66]].[3 <- q.[4 * (k - 1) + 67]] =
  qbuf_slot4 q (64 + 4 * (k - 1)).
proof. by apply (arr4_load_qbuf_slot4 q a (64 + 4 * (k - 1))) => //; smt(). qed.

lemma coz_1_7_0_16 (ii : int) : 1 <= ii <= 7 => 0 <= ii <= 16.
proof. by smt(). qed.

lemma coz_1_7_ge1 (ii : int) : 1 <= ii <= 7 => 1 <= ii.
proof. by smt(). qed.

lemma coz_1_7_le7 (ii : int) : 1 <= ii <= 7 => 1 <= ii <= 7.
proof. by done. qed.

lemma coz_1_7_2k_add2 (ii : int) : 2 * ii - 1 + 2 = 2 * ii + 1.
proof. by smt(). qed.

lemma coz_1_7_sub2_plus1 (ii : int) : 2 * (ii + 1) - 1 = 2 * ii + 1.
proof. by smt(). qed.

lemma coz_1_7_lt_range (j t ii : int) :
  1 <= ii <= 7 => 1 <= j < ii => 1 <= t < j + 1 => 1 <= t < ii.
proof. by smt(). qed.

lemma coz_1_7_lt_le7 (j ii : int) : 1 <= ii <= 7 => 1 <= j < ii => 1 <= j <= 7.
proof. by smt(). qed.

lemma coz_1_7_lt_of_succ (j ii : int) : 1 <= j < ii + 1 => j < ii => 1 <= j < ii.
proof. by smt(). qed.

lemma coz_1_7_eq_or_lt (j ii : int) : 1 <= j < ii + 1 => !(j < ii) => j = ii.
proof. by smt(). qed.

lemma coz_idx_ge8_lt8 (ii : int) : 1 <= ii <= 8 => !(ii < 8) => ii = 8.
proof. by smt(). qed.

lemma coz_bwd_ge1_ub (k : int) : 0 <= k <= 7 => 1 <= k => 1 <= k <= 7.
proof. by smt(). qed.

lemma coz_bwd_m1_bd (k : int) : 1 <= k <= 7 => 0 <= k - 1 <= 7 /\ 1 <= k < 96 /\ 0 <= 8 * k < 96.
proof. by smt(). qed.

lemma coz_bwd_hi_step (j k : int) : 1 <= k <= 7 => k - 1 < j <= 7 => j <> k => k < j <= 7.
proof. by smt(). qed.

lemma coz_bwd_lo_step (j k : int) : 1 <= j <= k - 1 => 1 <= j < k.
proof. by smt(). qed.

lemma coz_bwd_k_split (idx0 : W64.t) :
  1 <= W64.to_uint idx0 <= 7 =>
  (W64.one \ult idx0 => 1 < W64.to_uint idx0) /\
  (!(W64.one \ult idx0) => W64.to_uint idx0 = 1).
proof.
  move=> hbd; split => h.
  - by move: h; rewrite W64.ultE W64.to_uint1; smt().
  - by move: h; rewrite W64.ultE W64.to_uint1; smt().
qed.

lemma coz_1_7_0_7 (k : int) : 1 <= k <= 7 => 0 <= k <= 7 by smt().
lemma coz_1_7_self (k : int) : 1 <= k <= 7 => 1 <= k <= k by smt().
lemma coz_1_7_le7_r (k : int) : 1 <= k <= 7 => k <= 7 by smt().
lemma coz_m1_p1 (k : int) : k - 1 + 1 = k by smt().
lemma coz_7_lt_8 : 7 < 7 + 1 by smt().
lemma coz_gt7_le7 (j : int) : 7 < j <= 7 => false by smt().
lemma coz_1_le0 (j : int) : 1 <= j <= 0 => false by smt().
lemma coz_0_lt_ge1 (j : int) : 0 < j <= 7 => 1 <= j <= 7 by smt().
lemma coz_bwd_ge_from_gt (j k : int) : k - 1 < j <= 7 => k <= j <= 7 by smt().
lemma coz_bwd_lt_props (j k : int) :
  1 <= k <= 7 => 1 <= j < k => 0 <= j < 8 /\ j <> k /\ 1 <= j <= k by smt().
lemma coz_bwd_gt_props (j k : int) :
  1 <= k <= 7 => k <= j <= 7 => j <> k => 0 <= j < 8 /\ k < j <= 7 by smt().
lemma coz_bwd_eq0 (k : int) : 0 <= k <= 7 => !(1 <= k) => k = 0 by smt().
lemma coz_bwd_pos7 (j : int) : 0 <= j < 8 => j <> 0 => 0 < j <= 7 by smt().
lemma coz_1_7_lt8_iff (j : int) : 1 <= j <= 7 => 1 <= j < 8 by smt().
lemma coz_lt8_le7 (j : int) : 1 <= j < 8 => 1 <= j <= 7 by smt().
lemma coz_lt8_range (j t : int) : 1 <= j < 8 => 1 <= t < j + 1 => 1 <= t <= 7 by smt().
lemma coz_k1_7_le7 (i k : int) : 1 <= k <= 7 => k + 1 <= i <= 7 => 1 <= i <= 7 by smt().

lemma coz_bwd_ll_exit (x : W64.t) :
  W64.to_uint x <= 0 => !(W64.one \ule x).
proof.
  by move=> hx; rewrite W64.uleE W64.to_uint1; have := to_uint_bound x; smt().
qed.

lemma coz_1_lt_1 (j : int) : 1 <= j < 1 => false by smt().
lemma coz_le8_lt8_ge1 (k : int) : 1 <= k <= 8 => k < 8 => 1 <= k <= 7 by smt().
lemma coz_bwd_t7 (t j ii : int) : 1 <= ii <= 7 => 1 <= j < ii => 1 <= t < j + 1 => 1 <= t < ii by smt().
lemma coz_1_7_w64 (x : int) : 1 <= x <= 7 => 0 <= x < W by rewrite /W; smt().

lemma coz_ule1_ge1 (x : W64.t) : W64.one \ule x => 1 <= W64.to_uint x.
proof. by rewrite W64.uleE W64.to_uint1. qed.

lemma coz_bwd_ll_dec1 (x : W64.t) :
  1 <= W64.to_uint x => W64.to_uint (x - W64.one) < W64.to_uint x.
proof.
  by move=> h1; have := to_uint_bound x;
    rewrite W64.to_uintB ?W64.uleE W64.to_uint1; smt().
qed.

lemma coz_p256_2k_bounds (ii : int) :
  1 <= ii <= 7 =>
  0 < 2 * ii - 1 < N_256_val /\
  0 < 2 < N_256_val /\
  2 * ii - 1 <> 2 /\
  (2 * ii - 1) + 2 <> N_256_val.
proof.
  by move=> hii; rewrite /N_256_val; smt().
qed.

lemma coz_1_7_le8 (ii : int) : 1 <= ii <= 7 => 1 <= ii <= 8.
proof. by smt(). qed.

lemma coz_fwd_ll_abort (idx : W64.t) :
  W64.to_uint idx < 8 => 8 - W64.to_uint (W64.of_int 8) < 8 - W64.to_uint idx.
proof. by rewrite W64.of_uintK W64_mod /W /=; smt(). qed.

lemma coz_fwd_ll_step (idx : W64.t) :
  W64.to_uint idx < 8 => 8 - W64.to_uint (idx + W64.one) < 8 - W64.to_uint idx.
proof.
  move=> h; have := to_uint_bound idx;
    rewrite W64.to_uintD_small; [rewrite W64.to_uint1; smt() | rewrite W64.to_uint1; smt()].
qed.

lemma coz_fwd_ll_exit (idx : W64.t) :
  8 - W64.to_uint idx <= 0 => !(idx \ult W64.of_int 8).
proof. by rewrite W64.ultE W64.of_uintK W64_mod /W /=; smt(). qed.

lemma coz_irrefl_false (lo : int) : (lo < lo) = false by smt().
lemma coz_lt_succ (x : int) : x < x + 1 by smt().
lemma coz_rcons_lt (x : int) : x - 1 < x by smt().
lemma coz_1m1_lt : 1 - 1 < 1 by smt().
lemma coz_p1m1 (m : int) : m + 1 - 1 = m by smt().
lemma coz_8m1 : 8 - 1 = 7 by smt().
lemma coz_1_m_le (j m : int) : 1 <= j <= m - 1 => 1 <= j < m by smt().
lemma coz_le_trans (a b c : int) : a <= b => b <= c => a <= c by smt().

lemma coz_cons_ints (lo hi : int) :
  lo <= hi => lo <> hi =>
  (hi < lo) = false /\ (hi < lo + 1) = false /\
  hi - lo + 1 = (hi - (lo + 1) + 1) + 1 /\ 0 <= hi - (lo + 1) + 1 by smt().

lemma coz_split_base (n m l : int) : n <= 0 => 0 <= n => m = l + n => m = l by smt().
lemma coz_split_cons (n m l hi : int) :
  0 <= n => l <= m => m = l + (n + 1) => m <= hi =>
  l <= hi /\ l + 1 <= m /\ m = (l + 1) + n /\ 0 <= n by smt().
lemma coz_split_init (lo m : int) : lo <= m => 0 <= m - lo /\ m = lo + (m - lo) by smt().
lemma coz_rcons_split (lo hi : int) :
  lo <= hi => lo <> hi => hi = (hi - 1) + 1 /\ lo <= hi - 1 <= (hi - 1) + 1 by smt().
lemma coz_b_le (n lo b : int) : 0 <= n => b = lo + (n + 1) => lo <= b by smt().
lemma coz_b_m1 (j lo b : int) : lo <= j <= b - 1 => lo <= j <= b by smt().
lemma coz_b_init (lo hi : int) : !(hi < lo) => 0 <= hi - lo /\ hi = lo + (hi - lo) by smt().
lemma coz_split_div_i (i j : int) : 1 <= j <= 7 => j + 1 <= i <= 7 => 1 <= i <= 7 by smt().
lemma coz_make_bounds_p256 (x : int) : 0 <= x => x < P_256 => 0 <= x < P_256 by smt().

end section P256CoZHelpers.

(* ============================================================================ *)
(* Part 2: Forward & Backward Co-Z Table Precomputation Proofs                  *)
(* ============================================================================ *)

section P256PubCoZ.

import P256 P256.Fp P256.Fp.ZModpField.

op coz_h_prod (q : W64.t Array96.t) (lo hi : int) : P256.Fp.zmod =
  if hi < lo then P256.Fp.one
  else foldr (fun j acc => fp_mont_fp (qbuf_h q j) * acc) P256.Fp.one (iota_ lo (hi - lo + 1)).

lemma coz_h_prod_empty (q : W64.t Array96.t) (lo hi : int) :
  hi < lo => coz_h_prod q lo hi = P256.Fp.one.
proof. by move=> h; rewrite /coz_h_prod h. qed.

lemma coz_h_prod_sing (q : W64.t Array96.t) (lo : int) :
  coz_h_prod q lo lo = fp_mont_fp (qbuf_h q lo).
proof.
  by rewrite /coz_h_prod coz_irrefl_false /= iota1 /= mulr1.
qed.

lemma coz_h_prod_cons (q : W64.t Array96.t) (lo hi : int) :
  lo <= hi => coz_h_prod q lo hi = fp_mont_fp (qbuf_h q lo) * coz_h_prod q (lo + 1) hi.
proof.
  move=> h; case: (lo = hi) => [-> | hlt].
  - by rewrite coz_h_prod_sing coz_h_prod_empty 1:(coz_lt_succ hi) mulr1.
  - have [h1 [h2 [h3 h4]]] := coz_cons_ints lo hi h hlt.
    by rewrite /coz_h_prod h1 h2 /= h3 iotaS.
qed.

lemma coz_h_prod_split (q : W64.t Array96.t) (lo m hi : int) :
  lo <= m <= hi =>
  coz_h_prod q lo hi = coz_h_prod q lo m * coz_h_prod q (m + 1) hi.
proof.
  move=> [hlm hmh].
  have : forall n, 0 <= n => forall l, l <= m => m = l + n => m <= hi =>
    coz_h_prod q l hi = coz_h_prod q l m * coz_h_prod q (m + 1) hi.
  - elim/natind => [n hn0 hn1 l hlm' heq h3 | n hn ih hn1 l hlm' heq h3].
    + have hm : m = l by exact (coz_split_base n m l hn0 hn1 heq).
      subst m; rewrite coz_h_prod_sing coz_h_prod_cons //.
    + have [hlhi [hl1m [heq' _]]] := coz_split_cons n m l hi hn hlm' heq h3.
      rewrite (coz_h_prod_cons q l hi hlhi) (coz_h_prod_cons q l m hlm').
      by rewrite (ih hn (l + 1) hl1m heq' h3); ring.
  move=> hgen; have [? ?] := coz_split_init lo m hlm; by apply (hgen (m - lo)).
qed.

lemma coz_h_prod_rcons (q : W64.t Array96.t) (lo hi : int) :
  lo <= hi => coz_h_prod q lo hi = coz_h_prod q lo (hi - 1) * fp_mont_fp (qbuf_h q hi).
proof.
  move=> h; case: (lo = hi) => [<- | hlt].
  - by rewrite coz_h_prod_sing coz_h_prod_empty 1:(coz_rcons_lt lo) mul1r.
  - have [h1 h2] := coz_rcons_split lo hi h hlt.
    by rewrite {1}h1 (coz_h_prod_split q lo (hi - 1) ((hi - 1) + 1) h2) -h1 coz_h_prod_sing.
qed.

lemma coz_h_prod_eq (q1 q2 : W64.t Array96.t) (lo hi : int) :
  (forall j, lo <= j <= hi => qbuf_h q1 j = qbuf_h q2 j) =>
  coz_h_prod q1 lo hi = coz_h_prod q2 lo hi.
proof.
  move=> h; case: (hi < lo) => [he | hle]; first by rewrite !coz_h_prod_empty.
  have : forall n, 0 <= n => forall b, b = lo + n =>
    (forall j, lo <= j <= b => qbuf_h q1 j = qbuf_h q2 j) =>
    coz_h_prod q1 lo b = coz_h_prod q2 lo b.
  - elim/natind => [n hn0 hn1 b heq heqv | n hn ih hn1 b heq heqv].
    + have hb : b = lo by exact (coz_split_base n b lo hn0 hn1 heq).
      by rewrite hb !coz_h_prod_sing heqv // hb.
    + have hlob : lo <= b by exact (coz_b_le n lo b hn heq).
      have heqb : b - 1 = lo + n by rewrite heq; ring.
      have hbb : lo <= b <= b by split => //; exact hlob.
      have hrec : coz_h_prod q1 lo (b - 1) = coz_h_prod q2 lo (b - 1)
        by apply (ih hn (b - 1) heqb) => j hj; apply heqv; exact (coz_b_m1 j lo b hj).
      by rewrite (coz_h_prod_rcons q1 lo b hlob) (coz_h_prod_rcons q2 lo b hlob) (heqv b hbb) hrec.
  move=> hgen; have [? ?] := coz_b_init lo hi hle; by apply (hgen (hi - lo)) => //; ring.
qed.

lemma coz_h_prod_neq0 (q : W64.t Array96.t) (lo hi : int) :
  (forall j, lo <= j <= hi => fp_mont_fp (qbuf_h q j) <> P256.Fp.zero) =>
  coz_h_prod q lo hi <> P256.Fp.zero.
proof.
  move=> h; case: (hi < lo) => [he | hle]; first by rewrite coz_h_prod_empty // oner_neq0.
  have : forall n, 0 <= n => forall b, b = lo + n =>
    (forall j, lo <= j <= b => fp_mont_fp (qbuf_h q j) <> P256.Fp.zero) =>
    coz_h_prod q lo b <> P256.Fp.zero.
  - elim/natind => [n hn0 hn1 b heq hnz | n hn ih hn1 b heq hnz].
    + have hb : b = lo by exact (coz_split_base n b lo hn0 hn1 heq).
      by rewrite hb coz_h_prod_sing; apply hnz; rewrite hb.
    + have hlob : lo <= b by exact (coz_b_le n lo b hn heq).
      have heqb : b - 1 = lo + n by rewrite heq; ring.
      have hbb : lo <= b <= b by split => //; exact hlob.
      rewrite (coz_h_prod_rcons q lo b hlob) mulf_eq0 negb_or; split.
      - apply (ih hn (b - 1) heqb) => j hj; apply hnz; exact (coz_b_m1 j lo b hj).
      - exact (hnz b hbb).
  move=> hgen; have [? ?] := coz_b_init lo hi hle; by apply (hgen (hi - lo)) => //; ring.
qed.

op coz_z (z0 : P256.Fp.zmod) (q : W64.t Array96.t) (m : int) : P256.Fp.zmod =
  z0 * coz_h_prod q 1 (m - 1).

lemma coz_z_1 (z0 : P256.Fp.zmod) (q : W64.t Array96.t) :
  coz_z z0 q 1 = z0.
proof. by rewrite /coz_z coz_h_prod_empty 1:coz_1m1_lt mulr1. qed.

lemma coz_z_step (z0 : P256.Fp.zmod) (q : W64.t Array96.t) (m : int) :
  1 <= m => coz_z z0 q (m + 1) = coz_z z0 q m * fp_mont_fp (qbuf_h q m).
proof. by move=> hm; rewrite /coz_z (coz_p1m1 m) (coz_h_prod_rcons q 1 m hm); ring. qed.

lemma coz_z_eq (z0 : P256.Fp.zmod) (q1 q2 : W64.t Array96.t) (m : int) :
  (forall j, 1 <= j < m => qbuf_h q1 j = qbuf_h q2 j) =>
  coz_z z0 q1 m = coz_z z0 q2 m.
proof. by move=> h; rewrite /coz_z (coz_h_prod_eq q1 q2 1 (m - 1)) // => j hj; apply h; exact (coz_1_m_le j m hj). qed.

lemma coz_z_neq0 (z0 : P256.Fp.zmod) (q : W64.t Array96.t) (m : int) :
  z0 <> P256.Fp.zero =>
  (forall j, 1 <= j < m => fp_mont_fp (qbuf_h q j) <> P256.Fp.zero) =>
  coz_z z0 q m <> P256.Fp.zero.
proof.
  move=> hz0 hr; rewrite /coz_z mulf_eq0 negb_or; split; first exact hz0.
  by apply coz_h_prod_neq0 => j hj; apply hr; exact (coz_1_m_le j m hj).
qed.

lemma coz_z_split_div (z0 : P256.Fp.zmod) (q : W64.t Array96.t) (j : int) :
  1 <= j <= 7 =>
  (forall i, 1 <= i <= 7 => fp_mont_fp (qbuf_h q i) <> P256.Fp.zero) =>
  coz_z z0 q (j + 1) = coz_z z0 q 8 / coz_h_prod q (j + 1) 7.
proof.
  move=> hj hr.
  have hpnz : coz_h_prod q (j + 1) 7 <> P256.Fp.zero
    by apply coz_h_prod_neq0 => i hi; apply hr; exact (coz_split_div_i i j hj hi).
  have hspl : coz_z z0 q 8 = coz_z z0 q (j + 1) * coz_h_prod q (j + 1) 7.
  - by rewrite /coz_z coz_8m1 (coz_p1m1 j) (coz_h_prod_split q 1 j 7 hj); ring.
  rewrite hspl.
  have -> : (coz_z z0 q (j + 1) * coz_h_prod q (j + 1) 7) / coz_h_prod q (j + 1) 7 =
            coz_z z0 q (j + 1) * (coz_h_prod q (j + 1) 7 * inv (coz_h_prod q (j + 1) 7)) by ring.
  by rewrite (mulfV _ hpnz) mulr1.
qed.

op coz_fwd_ready (Q : P256.pt) (z_final : P256.Fp.zmod) (q : W64.t Array96.t) : bool =
  qbuf_x q 0 < P_256 /\ qbuf_y q 0 < P_256 /\
  P256.ECAff (fp_mont_fp (qbuf_x q 0)) (fp_mont_fp (qbuf_y q 0)) = Q /\
  z_final <> P256.Fp.zero /\
  (forall j, 1 <= j <= 7 =>
    qbuf_h q j < P_256 /\
    fp_mont_fp (qbuf_h q j) <> P256.Fp.zero /\
    qbuf_x q j < P_256 /\ qbuf_y q j < P_256 /\
    jac_to_pt (fp_mont_fp (qbuf_x q j)) (fp_mont_fp (qbuf_y q j))
      (z_final / coz_h_prod q (j + 1) 7) = P256.ec_mul (2 * j + 1) Q).

(* ============================================================================ *)
(* Part 2a: p256_q_coz_fwd Verification                                         *)
(* ============================================================================ *)

op coz_fwd_loop_inv (Q : P256.pt) (z0 : P256.Fp.zmod) (k : int) (ok s_ok idx s_idx : W64.t)
    (qbuf : W64.t Array96.t) (xp yp xd yd z_acc : W64.t Array4.t) : bool =
  P256.on_curve Q /\
  1 <= k <= 8 /\
  ok = W64.one /\ s_ok = W64.one /\ idx = W64.of_int k /\ s_idx = W64.of_int k /\
  z0 <> P256.Fp.zero /\
  qbuf_x qbuf 0 < P_256 /\ qbuf_y qbuf 0 < P_256 /\
  P256.ECAff (fp_mont_fp (qbuf_x qbuf 0)) (fp_mont_fp (qbuf_y qbuf 0)) = Q /\
  val4_arr xp < P_256 /\ val4_arr yp < P_256 /\
  val4_arr xd < P_256 /\ val4_arr yd < P_256 /\
  val4_arr z_acc < P_256 /\
  fp_mont_fp (val4_arr z_acc) = coz_z z0 qbuf k /\
  (forall j, 1 <= j < k =>
    qbuf_h qbuf j < P_256 /\
    fp_mont_fp (qbuf_h qbuf j) <> P256.Fp.zero /\
    qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
    jac_to_pt (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j))
      (coz_z z0 qbuf (j + 1)) = P256.ec_mul (2 * j + 1) Q) /\
  jac_to_pt (fp_mont_fp (val4_arr xp)) (fp_mont_fp (val4_arr yp))
    (coz_z z0 qbuf k) = P256.ec_mul (2 * k - 1) Q /\
  jac_to_pt (fp_mont_fp (val4_arr xd)) (fp_mont_fp (val4_arr yd))
    (coz_z z0 qbuf k) = P256.ec_mul 2 Q.

local lemma u256_is_zero_true_h : hoare [ P256_point_pub.M.u256_is_zero : true ==> true ].
proof. by conseq pub_u256_is_zero_ll. qed.

local lemma fp_sub_m_true_h : hoare [ P256_point_pub.M.fp_sub_m : true ==> true ].
proof. by conseq pub_fp_sub_m_ll. qed.

local lemma fp_sqr_m_true_h : hoare [ P256_point_pub.M.fp_sqr_m : true ==> true ].
proof. by conseq pub_fp_sqr_m_ll. qed.

local lemma fp_mul_m_true_h : hoare [ P256_point_pub.M.fp_mul_m : true ==> true ].
proof. by conseq pub_fp_mul_m_ll. qed.

lemma pub_p256_q_coz_fwd_ll : islossless P256_point_pub.M.p256_q_coz_fwd.
proof.
  proc; wp.
  seq 94 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call pub_u256_is_zero_ll; wp; call pub_fp_mul2_m_ll; wp; call pub_fp_mul3_m_ll; wp;
      call pub_fp_sub_m_ll; wp; call pub_fp_sqr_m_ll; wp; call pub_fp_mul_m_ll; wp;
      call pub_fp_sqr_m_ll; wp; skip => />.
  if; last by skip.
  wp; call pub_u256_is_zero_ll; wp.
  seq 90 : true 1%r 1%r 0%r _ (true) => //.
  - wp; call pub_fp_mul_m_ll; wp; call pub_fp_mul_m_ll; wp; call pub_fp_mul_m_ll; wp;
      call pub_fp_sqr_m_ll; wp; call pub_fp_sub_m_ll; wp; call pub_fp_mul_m_ll; wp;
      call pub_fp_sub_m_ll; wp; call pub_fp_mul2_m_ll; wp; call pub_fp_mul2_m_ll; wp;
      call pub_fp_mul2_m_ll; wp; call pub_fp_sqr_m_ll; wp; call pub_fp_sub_m_ll; wp;
      call pub_fp_sqr_m_ll; wp; call pub_fp_mul2_m_ll; wp; call pub_fp_mul2_m_ll; wp;
      call pub_fp_mul2_m_ll; wp; skip => />.
  - while (s_idx = idx) (8 - W64.to_uint idx).
    + move=> z; seq 6 : true 1%r 1%r 0%r _ (s_idx = idx /\ z = 8 - W64.to_uint idx /\ W64.to_uint idx < 8) => //.
      * wp; call u256_is_zero_true_h; wp; call fp_sub_m_true_h; skip => &hr [# -> hult] /=.
        by move: hult; rewrite W64.ultE W64.of_uintK W64_mod /W.
      * by wp; call pub_u256_is_zero_ll; wp; call pub_fp_sub_m_ll; skip => />.
      * if; first by wp; skip => &hr [# _ -> hlt _] /=; exact (coz_fwd_ll_abort idx{hr} hlt).
        wp; call pub_fp_mul_m_ll; wp; call pub_fp_sub_m_ll; wp; call pub_fp_mul_m_ll; wp;
          call pub_fp_sub_m_ll; wp; call pub_fp_sub_m_ll; wp; call pub_fp_add_m_ll; wp;
          call pub_fp_sqr_m_ll; wp; call pub_fp_mul_m_ll; wp; call pub_fp_sub_m_ll; wp;
          call pub_fp_mul_m_ll; wp; call pub_fp_mul_m_ll; wp; call pub_fp_sqr_m_ll; wp;
          call pub_fp_sub_m_ll; wp; skip => &hr [# -> -> hlt _] /=.
        by exact (coz_fwd_ll_step idx{hr} hlt).
    + by wp; skip => &hr _; split => // idx0 s_idx0; split => [_ h0 | _ _ r]; [exact (coz_fwd_ll_exit idx0 h0) | case: (r = W64.zero)].
qed.

lemma pub_p256_q_coz_fwd_hoare (qbuf0 : W64.t Array96.t) (q_aff0 : W64.t Array8.t) :
  hoare [ P256_point_pub.M.p256_q_coz_fwd :
    qbuf = qbuf0 /\ q_aff = q_aff0 /\ arr8_valid q_aff0 ==>
    res.`2 = W64.one /\
    qbuf_z res.`1 < P_256 /\
    coz_fwd_ready (arr8_pt q_aff0) (fp_mont_fp (qbuf_z res.`1)) res.`1
  ].
proof.
  proc.
  pose qx_i := arr8_x q_aff0.
  pose qy_i := arr8_y q_aff0.
  pose qx_f := fp_mont_fp qx_i.
  pose qy_f := fp_mont_fp qy_i.
  pose Q := ECAff qx_f qy_f.
  pose jg_f := qy_f * qy_f.
  pose jb_f := qx_f * jg_f.
  pose x2_f := qx_f * qx_f.
  pose ja_f := P256.f3 * (x2_f - P256.Fp.one).
  pose zd_f := P256.f2 * qy_f.
  seq 61 : (
    q_aff = q_aff0 /\ arr8_valid q_aff0 /\
    qbuf_x qbuf 0 = qx_i /\ qbuf_y qbuf 0 = qy_i /\
    val4_arr qx = qx_i /\ val4_arr qy = qy_i /\ val4_arr srm = W4 %% P_256
  ).
  - wp; skip => &hr [-> [-> hvalid]] /=.
    have hx_eq : qbuf_x qbuf0.[0 <- q_aff0.[0]].[1 <- q_aff0.[1]].[2 <- q_aff0.[2]].[3 <- q_aff0.[3]]
                             .[4 <- q_aff0.[4]].[5 <- q_aff0.[5]].[6 <- q_aff0.[6]].[7 <- q_aff0.[7]] 0 = qx_i
      by rewrite /qbuf_x /qx_i /arr8_x /val4_arr /qbuf_slot4 !Array4.initiE //= !Array96.get_setE //=.
    have hy_eq : qbuf_y qbuf0.[0 <- q_aff0.[0]].[1 <- q_aff0.[1]].[2 <- q_aff0.[2]].[3 <- q_aff0.[3]]
                             .[4 <- q_aff0.[4]].[5 <- q_aff0.[5]].[6 <- q_aff0.[6]].[7 <- q_aff0.[7]] 0 = qy_i
      by rewrite /qbuf_y /qy_i /arr8_y /val4_arr /qbuf_slot4 !Array4.initiE //= !Array96.get_setE //=.
    rewrite hx_eq hy_eq hvalid /qx_i /qy_i /arr8_x /arr8_y !arr4_set4_val /=.
    by rewrite /val4 ?W64.to_uint1 ?W64.of_uintK ?W64_mod /P_256 /W4 /W3 /W2 /W.
  seq 33 : (
    q_aff = q_aff0 /\ arr8_valid q_aff0 /\
    qbuf_x qbuf 0 = qx_i /\ qbuf_y qbuf 0 = qy_i /\
    val4_arr qx = qx_i /\ val4_arr qy = qy_i /\
    qx_i < P_256 /\ qy_i < P_256 /\
    val4_arr gamma < P_256 /\ val4_arr beta_0 < P_256 /\
    val4_arr alpha < P_256 /\ val4_arr zd < P_256 /\
    fp_mont_fp (val4_arr gamma) = jg_f /\
    fp_mont_fp (val4_arr beta_0) = jb_f /\
    fp_mont_fp (val4_arr alpha) = ja_f /\
    fp_mont_fp (val4_arr zd) = zd_f /\
    (nz = W64.zero <=> val4_arr zd = 0) /\
    s_ok = W64.zero /\ ok = W64.zero
  ).
  - wp; ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp.
    ecall (pub_fp_mul2_fp_hoare qy); wp.
    ecall (pub_fp_mul3_fp_hoare alpha); wp.
    ecall (pub_fp_sub_fp_hoare x2 srm); wp.
    ecall (pub_fp_sqr_fp_hoare qx); wp.
    ecall (pub_fp_mul_fp_hoare qx gamma); wp.
    ecall (pub_fp_sqr_fp_hoare qy); wp; skip => &hr [-> [hval [hqx0 [hqy0 [hqx [hqy hsrm]]]]]] /=.
    have [[hx_lt hy_lt] _] := hval.
    have hx_lt' : val4_arr qx{hr} < P_256 by rewrite hqx.
    have hy_lt' : val4_arr qy{hr} < P_256 by rewrite hqy.
    have hsrm_lt : val4_arr srm{hr} < P_256 by rewrite hsrm ltz_mod; exact P_256_pos.
    rewrite hy_lt' /= => rg [[_ hrg0] hrg1] /=.
    rewrite !arr4_set4_val hx_lt' hrg0 /= => rb [[_ hrb0] hrb1] /=.
    move=> rx2 [[_ hrx20] hrx21] /=.
    rewrite !arr4_set4_val hrx20 hsrm_lt /= => ra0 [[_ hra00] hra01] /=.
    rewrite !arr4_set4_val hra00 /= => ra [[_ hra0] hra1] /=.
    move=> rzd [[_ hrzd0] hrzd1] /=.
    rewrite !arr4_set4_val /= hval hqx0 hqy0 hqx hqy ?hx_lt ?hy_lt ?hrg0 ?hrb0 ?hra0 ?hrzd0 /=.
    move: hra01; rewrite hsrm fp_mont_fp_one => hra01.
    move=> rnz ->.
    by rewrite hra1 hra01 hrx21 hrb1 hrg1 hrzd1 /ja_f /jb_f /jg_f /zd_f /x2_f /qx_f /qy_f hqx hqy /=.
  if; last first.
  - wp; skip => &hr [[_ [hval [_ [_ [_ [_ [_ [_ [_ [_ [_ [hzd_lt [_ [_ [_ [hfzd [hnz _]]]]]]]]]]]]]]]]] hnz0] /=.
    have [_ honQ] := hval.
    have [hzd_nz _] := p256_coz_init_alg qx_f qy_f honQ.
    have hz_eq : val4_arr zd{hr} = 0 by rewrite -hnz.
    by move: hfzd; rewrite hz_eq fp_mont_fp_zero /zd_f => h0; move: hzd_nz; rewrite -h0.
  - pose b4_f := P256.Fp.inzmod 4 * jb_f.
    pose b8_f := P256.Fp.inzmod 8 * jb_f.
    pose xd_f := ja_f * ja_f - b8_f.
    pose g2_f := P256.Fp.inzmod 8 * (jg_f * jg_f).
    pose yd_f := ja_f * (b4_f - xd_f) - g2_f.
    pose zd2_f := zd_f * zd_f.
    pose zd3_f := zd2_f * zd_f.
    pose xp_f := qx_f * zd2_f.
    pose yp_f := qy_f * zd3_f.
    seq 45 : (
      arr8_valid q_aff0 /\ zd_f <> P256.Fp.zero /\
      qbuf_x qbuf 0 = qx_i /\ qbuf_y qbuf 0 = qy_i /\
      val4_arr qx = qx_i /\ val4_arr qy = qy_i /\ qx_i < P_256 /\ qy_i < P_256 /\
      val4_arr gamma < P_256 /\ val4_arr alpha < P_256 /\ val4_arr zd < P_256 /\
      val4_arr b4 < P_256 /\ val4_arr xd < P_256 /\ val4_arr g2 < P_256 /\
      fp_mont_fp (val4_arr gamma) = jg_f /\ fp_mont_fp (val4_arr alpha) = ja_f /\
      fp_mont_fp (val4_arr zd) = zd_f /\ fp_mont_fp (val4_arr b4) = b4_f /\
      fp_mont_fp (val4_arr xd) = xd_f /\ fp_mont_fp (val4_arr g2) = g2_f
    ).
    + wp; ecall (pub_fp_mul2_fp_hoare g2); wp.
      ecall (pub_fp_mul2_fp_hoare g2); wp.
      ecall (pub_fp_mul2_fp_hoare g2); wp.
      ecall (pub_fp_sqr_fp_hoare gamma); wp.
      ecall (pub_fp_sub_fp_hoare t1 b8); wp.
      ecall (pub_fp_sqr_fp_hoare alpha); wp.
      ecall (pub_fp_mul2_fp_hoare b4); wp.
      ecall (pub_fp_mul2_fp_hoare b4); wp.
      ecall (pub_fp_mul2_fp_hoare beta_0); wp.
      skip => &hr [[_ [hval [hqx0 [hqy0 [hqx [hqy [hx_lt [hy_lt [hgc [hbc [hac [hzc [hfg [hfb [hfa [hfz _]]]]]]]]]]]]]]]] _] /=.
      have [_ honQ] := hval.
      have [hzd_nz _] := p256_coz_init_alg qx_f qy_f honQ.
      rewrite hbc /= => rb1 [[_ hrb1] hrb1f] /=.
      rewrite !arr4_set4_val hrb1 /= => rb4 [[_ hrb4] hrb4f] /=.
      rewrite !arr4_set4_val hrb4 /= => rb8 [[_ hrb8] hrb8f] /=.
      rewrite hac /= => rt1 [[_ hrt1] hrt1f] /=.
      rewrite !arr4_set4_val hrt1 hrb8 /= => rxd [[_ hrxd] hrxdf] /=.
      rewrite hgc /= => rg1 [[_ hrg1] hrg1f] /=.
      rewrite !arr4_set4_val hrg1 /= => rg2 [[_ hrg2] hrg2f] /=.
      rewrite !arr4_set4_val hrg2 /= => rg3 [[_ hrg3] hrg3f] /=.
      rewrite !arr4_set4_val hrg3 /= => rg4 [[_ hrg4] hrg4f] /=.
      rewrite !arr4_set4_val /= hval hqx0 hqy0 hqx hqy ?hx_lt ?hy_lt ?hgc ?hac ?hzc ?hrb4 ?hrxd ?hrg4 /=.
      rewrite hrg4f hrg3f hrg2f hrg1f hrxdf hrt1f hrb8f hrb4f hrb1f hfb hfa hfg hfz /=.
      by rewrite /zd_f hzd_nz /xd_f /b8_f /b4_f /g2_f !fp_mont_fp_mul8 !fp_mont_fp_mul4.
    seq 47 : (
      coz_fwd_loop_inv Q zd_f 1 ok s_ok idx s_idx qbuf xp yp xd yd z_acc
    ).
    + wp; ecall (pub_fp_mul_fp_hoare qy zd3); wp.
      ecall (pub_fp_mul_fp_hoare qx zd2); wp.
      ecall (pub_fp_mul_fp_hoare zd2 zd); wp.
      ecall (pub_fp_sqr_fp_hoare zd); wp.
      ecall (pub_fp_sub_fp_hoare yd g2); wp.
      ecall (pub_fp_mul_fp_hoare alpha t1); wp.
      ecall (pub_fp_sub_fp_hoare b4 xd); wp.
      skip => &hr [hval [hzd_nz [hqx0 [hqy0 [hqx [hqy [hx_lt [hy_lt [hgc [hac [hzc [hb4c [hxdc [hg2c [hfg [hfa [hfz [hfb4 [hfxd hfg2]]]]]]]]]]]]]]]]]]] /=.
      rewrite hb4c hxdc /= => rt1 [[_ hrt1] hrt1f] /=.
      rewrite !arr4_set4_val hac hrt1 /= => ryd1 [[_ hryd1] hryd1f] /=.
      rewrite !arr4_set4_val hryd1 hg2c /= => ryd [[_ hryd] hrydf] /=.
      rewrite hzc /= => rzd2 [[_ hrzd2] hrzd2f] /=.
      rewrite !arr4_set4_val hrzd2 /= => rzd3 [[_ hrzd3] hrzd3f] /=.
      have hqx_lt : val4_arr qx{hr} < P_256 by rewrite hqx.
      have hqy_lt : val4_arr qy{hr} < P_256 by rewrite hqy.
      rewrite hqx_lt /= => rxp [[_ hrxp] hrxpf] /=.
      rewrite hqy_lt hrzd3 /= => ryp [[_ hryp] hrypf] /=.
      have [_ honQ] := hval.
      have [_ [hxp_pt [hxd_pt _]]] := p256_coz_init_alg qx_f qy_f honQ.
      have hfzp : fp_mont_fp (val4_arr zd{hr}) = coz_z zd_f qbuf{hr} 1 by rewrite hfz coz_z_1.
      have hfxp' : fp_mont_fp (val4 rxp.`1 rxp.`2 rxp.`3 rxp.`4) = xp_f
        by rewrite hrxpf hqx hrzd2f !hfz /xp_f /zd2_f /qx_f.
      have hfyp' : fp_mont_fp (val4 ryp.`1 ryp.`2 ryp.`3 ryp.`4) = yp_f
        by rewrite hrypf hqy hrzd3f hrzd2f !hfz /yp_f /zd3_f /zd2_f /qy_f.
      have hfyd' : fp_mont_fp (val4 ryd.`1 ryd.`2 ryd.`3 ryd.`4) = yd_f
        by rewrite hrydf hryd1f hrt1f hfa hfb4 hfxd hfg2 /yd_f.
      rewrite /coz_fwd_loop_inv !arr4_set4_val /=.
      split; [exact honQ | split; [exact hzd_nz |]].
      split; [by rewrite hqx0 | split; [by rewrite hqy0 | split; [by rewrite hqx0 hqy0 |]]].
      split; [exact hrxp | split; [exact hryp | split; [exact hxdc | split; [exact hryd | split; [exact hzc |]]]]].
      split; [exact hfzp | split; [by move=> j hj; have hc := coz_1_lt_1 j hj; case: hc |]].
      rewrite coz_z_1 hfxp' hfyp' hfxd hfyd' /=.
      split; [by rewrite P256.ec_mul_1 hxp_pt | by rewrite P256.ec_mul_2 // hxd_pt].
    seq 1 : (
      coz_fwd_loop_inv Q zd_f 8 ok s_ok idx s_idx qbuf xp yp xd yd z_acc
    ).
    + while (
        coz_fwd_loop_inv Q zd_f (W64.to_uint idx) ok s_ok idx s_idx qbuf xp yp xd yd z_acc
      ).
      * exlim idx => idx0.
        seq 6 : (
          coz_fwd_loop_inv Q zd_f (W64.to_uint idx0) ok s_ok idx s_idx qbuf xp yp xd yd z_acc /\
          1 <= W64.to_uint idx0 <= 7 /\
          r0 = h.[0] /\ r1 = h.[1] /\ r2 = h.[2] /\ r3 = h.[3] /\
          val4_arr h < P_256 /\
          fp_mont_fp (val4_arr h) = fp_mont_fp (val4_arr xp) - fp_mont_fp (val4_arr xd) /\
          (nz = W64.zero <=> val4_arr h = 0)
        ).
        -- wp; ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp;
             ecall (pub_fp_sub_fp_hoare xp xd); skip => &hr [hidx [hinv hult]] /=.
           have hlt8 : W64.to_uint idx{hr} < 8 by move: hult; rewrite W64.ultE W64.of_uintK W64_mod /W.
           have [_ [hk_bd [_ [_ [_ [_ [_ [_ [_ [_ [hxp [hyp [hxd [hyd [hzc _]]]]]]]]]]]]]]] := hinv.
           rewrite hxp hxd /= => rh [[_ hrh0] hrh1] /=.
           rewrite !arr4_set4_val /= => rnz hrnz.
           rewrite hidx hinv hrh0 hrh1 hrnz /=.
           by exact (coz_le8_lt8_ge1 (W64.to_uint idx{hr}) hk_bd hlt8).
        if.
        -- wp; skip => &hr [[hinv [hii_bd [_ [_ [_ [_ [hh_lt [hfh hnz_iff]]]]]]]] hnz0] /=.
           have [hQ_on [_ [_ [_ [_ [_ [hz0 [hq0x [hq0y [hq0pt [hxp [hyp [hxd [hyd [hzc [hfzc [hj_prev [hpt_p hpt_d]]]]]]]]]]]]]]]]]] := hinv.
           have hQ_nz : Q <> ECInf by rewrite -hq0pt.
           have hcur_nz : coz_z zd_f qbuf{hr} (W64.to_uint idx0) <> P256.Fp.zero
             by apply coz_z_neq0 => // j hj; have [_ [? _]] := hj_prev j hj.
           have [ha_bd [hb_bd [hne_ab hsum_ab]]] := coz_p256_2k_bounds (W64.to_uint idx0) hii_bd.
           have [x1 y1 x2 y2 [hm1 [hm2 hxdiff]]] :=
             p256_point_diff_x_small Q (2 * W64.to_uint idx0 - 1) 2 hQ_on hQ_nz ha_bd hb_bd hne_ab hsum_ab.
           have hz_eq0 : val4_arr h{hr} = 0 by rewrite -hnz_iff.
           have hfp_h0 : fp_mont_fp (val4_arr xp{hr}) = fp_mont_fp (val4_arr xd{hr}).
           ++ by apply subr_eq0; rewrite -hfh hz_eq0 fp_mont_fp_zero.
           have hP' : jac_to_pt (fp_mont_fp (val4_arr xp{hr})) (fp_mont_fp (val4_arr yp{hr}))
                        (coz_z zd_f qbuf{hr} (W64.to_uint idx0)) = P256.ECAff x1 y1 by rewrite hpt_p hm1.
           have hD' : jac_to_pt (fp_mont_fp (val4_arr xd{hr})) (fp_mont_fp (val4_arr yd{hr}))
                        (coz_z zd_f qbuf{hr} (W64.to_uint idx0)) = P256.ECAff x2 y2 by rewrite hpt_d hm2.
           move: hP' hD'; rewrite /jac_to_pt hcur_nz /= => [] [hx1 _] [hx2 _].
           have hc : false by apply hxdiff; rewrite -hx1 -hx2 hfp_h0.
           by case: hc.
        -- pose ii := W64.to_uint idx0.
           seq 11 : (
             coz_fwd_loop_inv Q zd_f ii ok s_ok idx s_idx qbuf xp yp xd yd z_acc /\
             1 <= ii <= 7 /\
             val4_arr h < P_256 /\
             fp_mont_fp (val4_arr h) = fp_mont_fp (val4_arr xp) - fp_mont_fp (val4_arr xd) /\
             fp_mont_fp (val4_arr h) <> P256.Fp.zero /\
             qbuf_h qbuf ii = val4_arr h
           ).
           ++ wp; skip => &hr [[hinv [hii_bd [hr0 [hr1 [hr2 [hr3 [hh_lt [hfh hnz_iff]]]]]]]] hnz_nz] /=.
              have [hQ_on [_ [hok [hsok [hidx [hsidx [hz0 [hq0x [hq0y [hq0pt [hxp [hyp [hxd [hyd [hzc [hfzc [hj_prev [hpt_p hpt_d]]]]]]]]]]]]]]]]]] := hinv.
              have h0s : W64.to_uint s_idx{hr} = ii by rewrite hsidx coz_to_uint_of_int_small //; exact (coz_1_7_0_16 ii hii_bd).
              have hii_w : W64.of_int ii = idx0 by rewrite /ii W64.to_uintK.
              have hs_bd : 1 <= W64.to_uint s_idx{hr} <= 7 by rewrite h0s; exact hii_bd.
              rewrite ?(coz_base4_off s_idx{hr} 64 hs_bd _) // ?(coz_base4_off s_idx{hr} 65 hs_bd _) //
                      ?(coz_base4_off s_idx{hr} 66 hs_bd _) // ?(coz_base4_off s_idx{hr} 67 hs_bd _) // h0s /=.
              pose q' := qbuf{hr}.[4 * (ii - 1) + 64 <- r0{hr}]
                                  .[4 * (ii - 1) + 65 <- r1{hr}]
                                  .[4 * (ii - 1) + 66 <- r2{hr}]
                                  .[4 * (ii - 1) + 67 <- r3{hr}].
              have [hq_hii_v [hq0x_f [hq0y_f [hq_old_h [hq_old_x hq_old_y]]]]] :=
                qbuf_set4_h_props qbuf{hr} ii r0{hr} r1{hr} r2{hr} r3{hr} hii_bd.
              have hq_hii : qbuf_h q' ii = val4_arr h{hr} by rewrite /q' hq_hii_v /val4_arr -hr0 -hr1 -hr2 -hr3.
              have hq_z_eq : coz_z zd_f q' ii = coz_z zd_f qbuf{hr} ii by apply coz_z_eq => j hj; exact (hq_old_h j hj).
              have hq_zj : forall j, 1 <= j < ii => coz_z zd_f q' (j + 1) = coz_z zd_f qbuf{hr} (j + 1).
              ** by move=> j hj; apply coz_z_eq => t ht; exact (hq_old_h t (coz_bwd_t7 t j ii hii_bd hj ht)).
              have hhnz : fp_mont_fp (val4_arr h{hr}) <> P256.Fp.zero.
              ** have [hlo _] := val4_arr_bounds h{hr}.
                 have hh_bd := coz_make_bounds_p256 (val4_arr h{hr}) hlo hh_lt.
                 rewrite (fp_mont_fp_zero_iff (val4_arr h{hr}) hh_bd).
                 by case: (val4_arr h{hr} = 0) => [h0 | //]; have : false by apply hnz_nz; rewrite hnz_iff h0.
              have hfzc' : fp_mont_fp (val4_arr z_acc{hr}) = coz_z zd_f qbuf{hr} ii by exact hfzc.
              have hpt_p' : jac_to_pt (fp_mont_fp (val4_arr xp{hr})) (fp_mont_fp (val4_arr yp{hr})) (coz_z zd_f qbuf{hr} ii) = ec_mul (2 * ii - 1) Q by exact hpt_p.
              have hpt_d' : jac_to_pt (fp_mont_fp (val4_arr xd{hr})) (fp_mont_fp (val4_arr yd{hr})) (coz_z zd_f qbuf{hr} ii) = ec_mul 2 Q by exact hpt_d.
              have hj_prev' : forall j, 1 <= j < ii =>
                qbuf_h qbuf{hr} j < P_256 /\ fp_mont_fp (qbuf_h qbuf{hr} j) <> zero /\
                qbuf_x qbuf{hr} j < P_256 /\ qbuf_y qbuf{hr} j < P_256 /\
                jac_to_pt (fp_mont_fp (qbuf_x qbuf{hr} j)) (fp_mont_fp (qbuf_y qbuf{hr} j)) (coz_z zd_f qbuf{hr} (j + 1)) = ec_mul (2 * j + 1) Q by exact hj_prev.
              rewrite -/q' /coz_fwd_loop_inv hQ_on hok hsok hidx hsidx hz0 hxp hyp hxd hyd hzc /= -/ii hii_w /=.
              rewrite hq0x_f hq0y_f hq0x hq0y hq0pt /=.
              rewrite hq_z_eq hfzc' hpt_p' hpt_d' /=.
              split.
              ** split; [exact (coz_1_7_le8 ii hii_bd) |].
                 by move=> j hj; rewrite (hq_old_h j hj) (hq_old_x j hj) (hq_old_y j hj) (hq_zj j hj); exact (hj_prev' j hj).
              by rewrite hii_bd hh_lt hhnz hfh hq_hii.
        -- exlim xp => xp_c; exlim yp => yp_c; exlim xd => xd_c; exlim yd => yd_c.
           pose cxp_f := fp_mont_fp (val4_arr xp_c).
           pose cyp_f := fp_mont_fp (val4_arr yp_c).
           pose cxd_f := fp_mont_fp (val4_arr xd_c).
           pose cyd_f := fp_mont_fp (val4_arr yd_c).
           pose h_f := cxp_f - cxd_f.
           pose sr_f := cyp_f - cyd_f.
           pose hh_f := h_f * h_f.
           pose ud_f := cxd_f * hh_f.
           pose up_f := cxp_f * hh_f.
           pose hhh_f := up_f - ud_f.
           pose sd_f := cyd_f * hhh_f.
           pose xn_f := sr_f * sr_f - (ud_f + up_f).
           pose yn_f := sr_f * (ud_f - xn_f) - sd_f.
           seq 30 : (
             coz_fwd_loop_inv Q zd_f ii ok s_ok idx s_idx qbuf xp yp xd yd z_acc /\
             1 <= ii <= 7 /\
             val4_arr h < P_256 /\ val4_arr sr < P_256 /\
             val4_arr ud < P_256 /\ val4_arr up < P_256 /\ val4_arr sd < P_256 /\
             fp_mont_fp (val4_arr h) = h_f /\ fp_mont_fp (val4_arr sr) = sr_f /\
             fp_mont_fp (val4_arr ud) = ud_f /\ fp_mont_fp (val4_arr up) = up_f /\
             fp_mont_fp (val4_arr sd) = sd_f /\ qbuf_h qbuf ii = val4_arr h /\
             xp = xp_c /\ yp = yp_c /\ xd = xd_c /\ yd = yd_c
           ).
           ++ wp; ecall (pub_fp_mul_fp_hoare yd hhh); wp.
              ecall (pub_fp_sub_fp_hoare up ud); wp.
              ecall (pub_fp_mul_fp_hoare xp hh); wp.
              ecall (pub_fp_mul_fp_hoare xd hh); wp.
              ecall (pub_fp_sqr_fp_hoare h); wp.
              ecall (pub_fp_sub_fp_hoare yp yd); wp; skip => &hr [hyd_eq [hxd_eq [hyp_eq [hxp_eq [hinv [hii_bd [hh_lt [hfh [hh_nz hqh]]]]]]]]] /=.
              have [_ [_ [_ [_ [_ [_ [_ [_ [_ [_ [hxp [hyp [hxd [hyd _]]]]]]]]]]]]]] := hinv.
              rewrite hyp hyd /= => rsr [[_ hrsr] hrsrf] /=.
              rewrite hh_lt /= => rhh [[_ hrhh] hrhhf] /=.
              rewrite !arr4_set4_val hxd hrhh /= => rud [[_ hrud] hrudf] /=.
              rewrite !arr4_set4_val hxp /= => rup [[_ hrup] hrupf] /=.
              rewrite !arr4_set4_val hrup hrud /= => rhhh [[_ hrhhh] hrhhhf] /=.
              rewrite !arr4_set4_val hrhhh /= => rsd [[_ hrsd] hrsdf] /=.
              rewrite !arr4_set4_val /= hinv hii_bd hrsr hrsd hqh /=.
              by rewrite hrsdf hrhhhf hrupf hrudf hrhhf hrsrf !hfh /sd_f /hhh_f /up_f /ud_f /sr_f /hh_f /h_f /cxp_f /cyp_f /cxd_f /cyd_f hxp_eq hyp_eq hxd_eq hyd_eq /=.
           seq 30 : (
             coz_fwd_loop_inv Q zd_f ii ok s_ok idx s_idx qbuf xp yp xd yd z_acc /\
             1 <= ii <= 7 /\
             val4_arr h < P_256 /\ val4_arr ud < P_256 /\ val4_arr sd < P_256 /\
             val4_arr xn < P_256 /\ val4_arr yn < P_256 /\
             fp_mont_fp (val4_arr h) = h_f /\ fp_mont_fp (val4_arr ud) = ud_f /\
             fp_mont_fp (val4_arr sd) = sd_f /\ fp_mont_fp (val4_arr xn) = xn_f /\
             fp_mont_fp (val4_arr yn) = yn_f /\ qbuf_h qbuf ii = val4_arr h /\
             xp = xp_c /\ yp = yp_c /\ xd = xd_c /\ yd = yd_c
           ).
           ++ wp; ecall (pub_fp_sub_fp_hoare t2 sd); wp.
              ecall (pub_fp_mul_fp_hoare sr t1); wp.
              ecall (pub_fp_sub_fp_hoare ud xn); wp.
              ecall (pub_fp_sub_fp_hoare t1 t2); wp.
              ecall (pub_fp_add_fp_hoare ud up); wp.
              ecall (pub_fp_sqr_fp_hoare sr); wp; skip => &hr [hinv [hii_bd [hh_lt [hsr_lt [hud_lt [hup_lt [hsd_lt [hfh [hfsr [hfud [hfup [hfsd [hqh [hxp_eq [hyp_eq [hxd_eq hyd_eq]]]]]]]]]]]]]]]] /=.
              rewrite hsr_lt /= => rt1 [[_ hrt1] hrt1f] /=.
              rewrite !arr4_set4_val hud_lt hup_lt /= => rt2 [[_ hrt2] hrt2f] /=.
              rewrite !arr4_set4_val hrt1 hrt2 /= => rxn [[_ hrxn] hrxnf] /=.
              rewrite !arr4_set4_val hrxn /= => rt1' [[_ hrt1'] hrt1'f] /=.
              rewrite !arr4_set4_val hrt1' /= => rt2' [[_ hrt2'] hrt2'f] /=.
              rewrite !arr4_set4_val hrt2' hsd_lt /= => ryn [[_ hryn] hrynf] /=.
              rewrite !arr4_set4_val /= hinv hii_bd hh_lt hryn hfh hfud hfsd hqh hxp_eq hyp_eq hxd_eq hyd_eq /=.
              by rewrite hrynf hrt2'f hrt1'f hrxnf hrt1f hrt2f !hfsr !hfud !hfup !hfsd /yn_f /xn_f.
           wp; ecall (pub_fp_mul_fp_hoare z_acc h); wp; skip => &hr [hinv [hii_bd [hh_lt [hud_lt [hsd_lt [hxn_lt [hyn_lt [hfh [hfud [hfsd [hfxn [hfyn [hqh [hxp_eq [hyp_eq [hxd_eq hyd_eq]]]]]]]]]]]]]]]] /=.
           pose zc := coz_z zd_f qbuf{hr} ii.
           have [hQ_on [_ [hok [hsok [hidx [hsidx [hz0 [hq0x [hq0y [hq0pt [hxp [hyp [hxd [hyd [hzc [hfzc [hj_prev [hpt_p hpt_d]]]]]]]]]]]]]]]]]] := hinv.
           rewrite hzc hh_lt /= => rz_new [[_ hrzc] hrzf] /=.
           have h0idx : W64.to_uint s_idx{hr} = ii by rewrite hsidx coz_to_uint_of_int_small // (coz_1_7_0_16 ii hii_bd).
           have [hinc_s [hinc_w [hinc_bd hs_bd]]] := coz_inc_props s_idx{hr} ii hii_bd h0idx.
           rewrite !(coz_base8_all s_idx{hr} hs_bd) h0idx /=.
           pose q' :=
             qbuf{hr}.[8 * ii <- xn{hr}.[0]]
                     .[8 * ii + 1 <- xn{hr}.[1]]
                     .[8 * ii + 2 <- xn{hr}.[2]]
                     .[8 * ii + 3 <- xn{hr}.[3]]
                     .[8 * ii + 4 <- yn{hr}.[0]]
                     .[8 * ii + 5 <- yn{hr}.[1]]
                     .[8 * ii + 6 <- yn{hr}.[2]]
                     .[8 * ii + 7 <- yn{hr}.[3]].
           have [hqx_ii [hqy_ii [hq0x_f [hq0y_f [hqh_frame [hqx_old hqy_old]]]]]] :=
             qbuf_set8_fwd_props qbuf{hr} ii xn{hr} yn{hr} hii_bd.
           have hj_prev' : forall j, 1 <= j < ii =>
             qbuf_h qbuf{hr} j < P_256 /\ fp_mont_fp (qbuf_h qbuf{hr} j) <> zero /\
             qbuf_x qbuf{hr} j < P_256 /\ qbuf_y qbuf{hr} j < P_256 /\
             jac_to_pt (fp_mont_fp (qbuf_x qbuf{hr} j)) (fp_mont_fp (qbuf_y qbuf{hr} j)) (coz_z zd_f qbuf{hr} (j + 1)) = ec_mul (2 * j + 1) Q by exact hj_prev.
           have hfzc' : fp_mont_fp (val4_arr z_acc{hr}) = coz_z zd_f qbuf{hr} ii by exact hfzc.
           have hpt_p' : jac_to_pt (fp_mont_fp (val4_arr xp{hr})) (fp_mont_fp (val4_arr yp{hr})) (coz_z zd_f qbuf{hr} ii) = ec_mul (2 * ii - 1) Q by exact hpt_p.
           have hpt_d' : jac_to_pt (fp_mont_fp (val4_arr xd{hr})) (fp_mont_fp (val4_arr yd{hr})) (coz_z zd_f qbuf{hr} ii) = ec_mul 2 Q by exact hpt_d.
           have hzc_nz : zc <> P256.Fp.zero.
           ++ by rewrite /zc; apply coz_z_neq0 => // j hj; have [_ [? _]] := hj_prev' j hj.
           have hQ_nz : Q <> ECInf by rewrite -hq0pt.
           have [ha_bd [hb_bd [hne_ab hsum_ab]]] := coz_p256_2k_bounds ii hii_bd.
           have [x1 y1 x2 y2 [hm1 [hm2 hxdiff]]] :=
             p256_point_diff_x_small Q (2 * ii - 1) 2 hQ_on hQ_nz ha_bd hb_bd hne_ab hsum_ab.
           have hxp_xd_neq : cxp_f <> cxd_f.
           ++ have hP' : jac_to_pt cxp_f cyp_f zc = P256.ECAff x1 y1 by rewrite /zc /cxp_f /cyp_f -hxp_eq -hyp_eq hpt_p' hm1.
              have hD' : jac_to_pt cxd_f cyd_f zc = P256.ECAff x2 y2 by rewrite /zc /cxd_f /cyd_f -hxd_eq -hyd_eq hpt_d' hm2.
              move: hP' hD'; rewrite /jac_to_pt hzc_nz /= => [] [hx1 _] [hx2 _].
              case: (cxp_f = cxd_f) => [heq | //]; have hc : false by apply hxdiff; rewrite -hx1 -hx2 heq //.
              by case: hc.
           have honP' : P256.on_curve (jac_to_pt cxp_f cyp_f zc)
             by rewrite /zc /cxp_f /cyp_f -hxp_eq -hyp_eq hpt_p'; exact (P256.ec_mul_on_curve _ _ hQ_on).
           have honD' : P256.on_curve (jac_to_pt cxd_f cyd_f zc)
             by rewrite /zc /cxd_f /cyd_f -hxd_eq -hyd_eq hpt_d'; exact (P256.ec_mul_on_curve _ _ hQ_on).
           have [hhnz' [hzhnz [hD_new hP_new]]] :=
             p256_coz_zaddu_alg cxp_f cyp_f cxd_f cyd_f zc hzc_nz honP' honD' hxp_xd_neq.
           have hadd_Q : P256.ec_add (P256.ec_mul 2 Q) (P256.ec_mul (2 * ii - 1) Q) = P256.ec_mul (2 * ii + 1) Q.
           ++ by rewrite (P256.ec_add_comm _ _ (P256.ec_mul_on_curve _ _ hQ_on) (P256.ec_mul_on_curve _ _ hQ_on)) -P256.ec_mul_add // (coz_1_7_2k_add2 ii).
           have hzp_eq : zc * h_f = coz_z zd_f q' (ii + 1).
           ++ rewrite (coz_z_step zd_f q' ii (coz_1_7_ge1 ii hii_bd)) (hqh_frame ii hii_bd) hqh hfh /zc.
              rewrite (coz_z_eq zd_f q' qbuf{hr} ii _) //.
              by move=> j hj; exact (hqh_frame j (coz_1_7_lt_le7 j ii hii_bd hj)).
           have hzj_eq : forall j, 1 <= j < ii => coz_z zd_f q' (j + 1) = coz_z zd_f qbuf{hr} (j + 1).
           ++ move=> j hj; apply coz_z_eq => t ht; exact (hqh_frame t (coz_1_7_lt_le7 t ii hii_bd (coz_1_7_lt_range j t ii hii_bd hj ht))).
           rewrite -/q' /coz_fwd_loop_inv !arr4_set4_val hinc_s hinc_w hQ_on hok hsok hz0 /=.
           split; [exact hinc_bd |].
           split; [by rewrite hq0x_f hq0x | split; [by rewrite hq0y_f hq0y | split; [by rewrite hq0x_f hq0y_f hq0pt |]]].
           split; [exact hxn_lt | split; [exact hyn_lt | split; [exact hud_lt | split; [exact hsd_lt | split; [exact hrzc |]]]]].
           split; [by rewrite hrzf hfzc' hfh -/zc -/h_f -hzp_eq |].
           split.
           ++ move=> j hj; case: (j < ii) => hlt.
              ** have hj' : 1 <= j < ii by exact (coz_1_7_lt_of_succ j ii hj hlt).
                 rewrite (hqh_frame j (coz_1_7_lt_le7 j ii hii_bd hj')) (hqx_old j hj') (hqy_old j hj') (hzj_eq j hj').
                 exact (hj_prev' j hj').
              ** have heq : j = ii by exact (coz_1_7_eq_or_lt j ii hj hlt).
                 rewrite heq (hqh_frame ii hii_bd) hqh hqx_ii hqy_ii -hzp_eq hfxn hfyn hh_lt.
                 split; [done | split; [by rewrite hfh; exact hhnz' | split; [exact hxn_lt | split; [exact hyn_lt | by rewrite hP_new /zc /cxp_f /cyp_f /cxd_f /cyd_f -hxp_eq -hyp_eq -hxd_eq -hyd_eq hpt_d' hpt_p' hadd_Q]]]].
           rewrite -hzp_eq (coz_1_7_sub2_plus1 ii).
           split; [by rewrite hfxn hfyn hP_new /zc /cxp_f /cyp_f /cxd_f /cyd_f -hxp_eq -hyp_eq -hxd_eq -hyd_eq hpt_d' hpt_p' hadd_Q |].
           by rewrite hfud hfsd hD_new /zc /cxd_f /cyd_f -hxd_eq -hyd_eq hpt_d'.
      * skip => &hr hinv; split.
        -- have [_ [_ [_ [_ [hidx1 _]]]]] := hinv.
           by rewrite {1}hidx1 W64.to_uint1.
        -- move=> idx_e ok_e qbuf_e s_idx_e s_ok_e xd_e xp_e yd_e yp_e z_e hdone hinv_e.
           have [_ [hk_bd [_ [_ [hidx_e _]]]]] := hinv_e.
           have hk8 : W64.to_uint idx_e = 8.
           ++ have hge8 : !(W64.to_uint idx_e < 8) by move: hdone; rewrite W64.ultE W64.of_uintK W64_mod /W.
              exact (coz_idx_ge8_lt8 (W64.to_uint idx_e) hk_bd hge8).
           by move: hinv_e; rewrite hk8.
    seq 9 : (
      coz_fwd_loop_inv Q zd_f 8 ok s_ok idx s_idx qbuf xp yp xd yd z_acc /\
      qbuf_z qbuf = val4_arr z_acc /\
      (nz = W64.zero <=> val4_arr z_acc = 0)
    ).
    + wp; ecall (pub_u256_is_zero_hoare r0 r1 r2 r3); wp; skip => &hr hinv /=.
      have [hQ_on [_ [hok [hsok [hidx [hsidx [hz0 [hq0x [hq0y [hq0pt [hxp [hyp [hxd [hyd [hzc [hfzc [hj_prev [hpt_p hpt_d]]]]]]]]]]]]]]]]]] := hinv.
      pose q' := qbuf{hr}.[92 <- z_acc{hr}.[0]].[93 <- z_acc{hr}.[1]].[94 <- z_acc{hr}.[2]].[95 <- z_acc{hr}.[3]].
      have [hqz [hq0x_f [hq0y_f [hqh [hqx hqy]]]]] :=
        qbuf_set4_z_props qbuf{hr} z_acc{hr}.[0] z_acc{hr}.[1] z_acc{hr}.[2] z_acc{hr}.[3].
      have hz8 : coz_z zd_f q' 8 = coz_z zd_f qbuf{hr} 8 by apply coz_z_eq => j hj; exact (hqh j (coz_lt8_le7 j hj)).
      have hzj : forall j, 1 <= j < 8 => coz_z zd_f q' (j + 1) = coz_z zd_f qbuf{hr} (j + 1).
      * move=> j hj; apply coz_z_eq => t ht; exact (hqh t (coz_lt8_range j t hj ht)).
      move=> rnz hrnz /=; rewrite -/q'.
      rewrite /coz_fwd_loop_inv hQ_on hok hsok hidx hsidx hz0 hq0x_f hq0y_f hq0x hq0y hq0pt hxp hyp hxd hyd hzc hz8 hfzc hpt_p hpt_d hqz /val4_arr hrnz /=.
      by move=> j hj; rewrite (hqh j (coz_lt8_le7 j hj)) (hqx j hj) (hqy j hj) (hzj j hj); exact (hj_prev j hj).
    seq 1 : (
      coz_fwd_loop_inv Q zd_f 8 ok s_ok idx s_idx qbuf xp yp xd yd z_acc /\
      qbuf_z qbuf = val4_arr z_acc
    ).
    + if.
      * wp; skip => &hr [[hinv [hqz hnz]] hnz0] /=.
        have [_ [_ [_ [_ [_ [_ [hz0 [_ [_ [_ [_ [_ [_ [_ [hzc [hfzc [hj_prev _]]]]]]]]]]]]]]]]] := hinv.
        have hnz_f : coz_z zd_f qbuf{hr} 8 <> P256.Fp.zero
          by apply coz_z_neq0 => // j hj; have [_ [? _]] := hj_prev j hj.
        have hz_eq0 : val4_arr z_acc{hr} = 0 by rewrite -hnz hnz0.
        have h0 : coz_z zd_f qbuf{hr} 8 = P256.Fp.zero by move: hfzc; rewrite hz_eq0 fp_mont_fp_zero => <-.
        have hc : false by apply hnz_f; exact h0.
        by case: hc.
      * by skip => &hr [[hinv [hqz _]] _].
    wp; skip => &hr [hinv hqz] /=.
    have [hQ_on [_ [hok [hsok [_ [_ [hz0 [hq0x [hq0y [hq0pt [_ [_ [_ [_ [hzc [hfzc [hj_prev _]]]]]]]]]]]]]]]]] := hinv.
    have hzf_nz : fp_mont_fp (qbuf_z qbuf{hr}) <> P256.Fp.zero
      by rewrite hqz hfzc; apply coz_z_neq0 => // j hj; have [_ [? _]] := hj_prev j hj.
    have hQ_eq : ECAff (fp_mont_fp (qbuf_x qbuf{hr} 0)) (fp_mont_fp (qbuf_y qbuf{hr} 0)) = arr8_pt q_aff0
      by rewrite hq0pt /Q /qx_f /qy_f /qx_i /qy_i /arr8_pt.
    have hqbz : qbuf_z qbuf{hr} < P_256 by rewrite hqz hzc.
    rewrite hsok hqbz /coz_fwd_ready hq0x hq0y hQ_eq hzf_nz /=.
    move=> j hj; have hj' : 1 <= j < 8 by exact (coz_1_7_lt8_iff j hj).
    have [? [? [? [? hptj]]]] := hj_prev j hj'.
    have hdiv : coz_z zd_f qbuf{hr} (j + 1) = fp_mont_fp (qbuf_z qbuf{hr}) / coz_h_prod qbuf{hr} (j + 1) 7.
    - rewrite hqz hfzc; apply coz_z_split_div => // i hi.
      have hi' : 1 <= i < 8 by exact (coz_1_7_lt8_iff i hi).
      by have [_ [? _]] := hj_prev i hi'.
    rewrite -hdiv; split; [done | split; [done | split; [done | split; [done | rewrite hptj /Q /qx_f /qy_f /qx_i /qy_i /arr8_pt //]]]].
qed.

lemma pub_p256_q_coz_fwd_spec (qbuf0 : W64.t Array96.t) (q_aff0 : W64.t Array8.t) :
  arr8_valid q_aff0 =>
  phoare [ P256_point_pub.M.p256_q_coz_fwd :
    qbuf = qbuf0 /\ q_aff = q_aff0 ==>
    res.`2 = W64.one /\
    qbuf_z res.`1 < P_256 /\
    coz_fwd_ready (arr8_pt q_aff0) (fp_mont_fp (qbuf_z res.`1)) res.`1
  ] = 1%r.
proof.
  by move=> hv; conseq (: true ==> true) (pub_p256_q_coz_fwd_hoare qbuf0 q_aff0) => //;
    exact pub_p256_q_coz_fwd_ll.
qed.

(* ============================================================================ *)
(* Part 2b: p256_q_coz_bwd Verification                                         *)
(* ============================================================================ *)

op coz_bwd_loop_inv (Q : P256.pt) (z_final : P256.Fp.zmod) (qbuf0 : W64.t Array96.t)
    (idx s_idx : W64.t) (qbuf : W64.t Array96.t) (z_inv : W64.t Array4.t) : bool =
  P256.on_curve Q /\
  z_final <> P256.Fp.zero /\
  0 <= W64.to_uint idx <= 7 /\ s_idx = idx /\
  qbuf_x qbuf 0 < P_256 /\ qbuf_y qbuf 0 < P_256 /\
  P256.ECAff (fp_mont_fp (qbuf_x qbuf 0)) (fp_mont_fp (qbuf_y qbuf 0)) = Q /\
  (forall j, 1 <= j <= 7 =>
    qbuf_h qbuf j = qbuf_h qbuf0 j /\
    qbuf_h qbuf j < P_256 /\
    fp_mont_fp (qbuf_h qbuf j) <> P256.Fp.zero) /\
  (forall j, 1 <= j <= W64.to_uint idx =>
    qbuf_x qbuf j = qbuf_x qbuf0 j /\ qbuf_y qbuf j = qbuf_y qbuf0 j /\
    qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
    jac_to_pt (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j))
      (z_final / coz_h_prod qbuf0 (j + 1) 7) = P256.ec_mul (2 * j + 1) Q) /\
  (forall j, W64.to_uint idx < j <= 7 =>
    qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
    P256.ECAff (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j)) =
      P256.ec_mul (2 * j + 1) Q) /\
  val4_arr z_inv < P_256 /\
  (1 <= W64.to_uint idx =>
    fp_mont_fp (val4_arr z_inv) = inv z_final * coz_h_prod qbuf0 (W64.to_uint idx + 1) 7).

lemma pub_p256_q_coz_bwd_ll : islossless P256_point_pub.M.p256_q_coz_bwd.
proof.
  proc; wp.
  while (s_idx = idx) (W64.to_uint idx).
  - move=> z; seq 55 : true 1%r 1%r 0%r _ (s_idx = idx /\ z = W64.to_uint idx /\ 1 <= W64.to_uint idx) => //.
    + wp; call fp_mul_m_true_h; wp; call fp_mul_m_true_h; wp; call fp_mul_m_true_h; wp; call fp_sqr_m_true_h;
        skip => &hr [# -> hule hz] /=.
      by rewrite -hz; split; [done | exact (coz_ule1_ge1 idx{hr} hule)].
    + by wp; call pub_fp_mul_m_ll; wp; call pub_fp_mul_m_ll; wp;
        call pub_fp_mul_m_ll; wp; call pub_fp_sqr_m_ll; skip => />.
    + seq 1 : true 1%r 1%r 0%r _ (s_idx = idx /\ z = W64.to_uint idx /\ 1 <= W64.to_uint idx) => //.
      * by if; [wp; call fp_mul_m_true_h; wp; skip | skip].
      * by if; [wp; call pub_fp_mul_m_ll; wp; skip => /> | skip].
      * wp; skip => &hr [-> [-> h1]] /=.
        by exact (coz_bwd_ll_dec1 idx{hr} h1).
  - by wp; skip => &hr _; split; [done | move=> idx0 s0; split; [move=> _ h0; exact (coz_bwd_ll_exit idx0 h0) | done]].
qed.

lemma pub_p256_q_coz_bwd_hoare (Q : P256.pt) (z_final : P256.Fp.zmod) (qbuf0 : W64.t Array96.t) :
  hoare [ P256_point_pub.M.p256_q_coz_bwd :
    qbuf = qbuf0 /\
    P256.on_curve Q /\
    coz_fwd_ready Q z_final qbuf0 /\
    qbuf_z qbuf0 < P_256 /\
    fp_mont_fp (qbuf_z qbuf0) = inv z_final ==>
    forall j, 0 <= j < 8 =>
      qbuf_x res j < P_256 /\
      qbuf_y res j < P_256 /\
      arr8_valid (qbuf_pt_arr res j) /\
      arr8_pt (qbuf_pt_arr res j) = P256.ec_mul (2 * j + 1) Q
  ].
proof.
  proc.
  seq 16 : (
    coz_bwd_loop_inv Q z_final qbuf0 idx s_idx qbuf z_inv
  ).
  - wp; skip => &hr [-> [hQ_on [hready [hz_lt hz_inv]]]] /=.
    have [hq0x [hq0y [hq0pt [hzf_nz hj_all]]]] := hready.
    have hzinv_arr : val4_arr (witness.[0 <- qbuf0.[92]].[1 <- qbuf0.[93]].[2 <- qbuf0.[94]].[3 <- qbuf0.[95]]) = qbuf_z qbuf0
      by rewrite /qbuf_z /val4_arr /qbuf_slot4 !Array4.initiE //= !Array4.get_setE //=.
    rewrite /coz_bwd_loop_inv !W64.of_uintK W64_mod /W /= hQ_on hzf_nz hq0x hq0y hq0pt hzinv_arr hz_lt hz_inv (coz_h_prod_empty qbuf0 8 7 coz_7_lt_8) mulr1 /=.
    split; [by move=> j hj; have [hqh_lt [hqh_nz _]] := hj_all j hj |].
    split; [by move=> j hj; have [_ [_ [hx_lt [hy_lt hpt]]]] := hj_all j hj |].
    by move=> j hj; have hc := coz_gt7_le7 j hj; case: hc.
  while (coz_bwd_loop_inv Q z_final qbuf0 idx s_idx qbuf z_inv).
  - exlim idx => idx0.
    pose k := W64.to_uint idx0.
    seq 10 : (
      coz_bwd_loop_inv Q z_final qbuf0 idx0 s_idx qbuf z_inv /\
      1 <= k <= 7 /\ idx = idx0 /\
      val4_arr inv2 < P_256 /\ val4_arr inv3 < P_256 /\
      fp_mont_fp (val4_arr inv2) = fp_mont_fp (val4_arr z_inv) * fp_mont_fp (val4_arr z_inv) /\
      fp_mont_fp (val4_arr inv3) = (fp_mont_fp (val4_arr z_inv) * fp_mont_fp (val4_arr z_inv)) * fp_mont_fp (val4_arr z_inv)
    ).
    + wp; ecall (pub_fp_mul_fp_hoare inv2 z_inv); wp; ecall (pub_fp_sqr_fp_hoare z_inv);
        skip => &hr [hidx [hinv hule]] /=.
      have hge1 : 1 <= W64.to_uint idx{hr} by move: hule; rewrite W64.uleE W64.to_uint1.
      have [hQ_on [hzf_nz [hk_bd [hsidx [hq0x [hq0y [hq0pt [hh_all [hj_lo [hj_hi [hz_lt hz_fp]]]]]]]]]]] := hinv.
      rewrite hz_lt /= => r2 [[_ hr2] hr2f] /=.
      rewrite !arr4_set4_val hr2 /= => r3 [[_ hr3] hr3f] /=.
      by rewrite !arr4_set4_val /= /k hidx hinv hr3 hr3f hr2f (coz_bwd_ge1_ub (W64.to_uint idx{hr}) hk_bd hge1).
    seq 27 : (
      coz_bwd_loop_inv Q z_final qbuf0 idx0 s_idx qbuf z_inv /\
      1 <= k <= 7 /\ idx = idx0 /\
      val4_arr inv2 < P_256 /\ val4_arr inv3 < P_256 /\
      fp_mont_fp (val4_arr inv2) = fp_mont_fp (val4_arr z_inv) * fp_mont_fp (val4_arr z_inv) /\
      fp_mont_fp (val4_arr inv3) = (fp_mont_fp (val4_arr z_inv) * fp_mont_fp (val4_arr z_inv)) * fp_mont_fp (val4_arr z_inv) /\
      val4_arr qx = qbuf_x qbuf0 k /\ val4_arr qy = qbuf_y qbuf0 k /\
      val4_arr qx < P_256 /\ val4_arr qy < P_256 /\
      W64.to_uint base8 = 8 * k
    ).
    + wp; skip => &hr [hinv [hk_bd [-> [hi2 [hi3 [hfi2 hfi3]]]]]] /=.
      have [hQ_on [hzf_nz [_ [hsidx [hq0x [hq0y [hq0pt [hh_all [hj_lo [hj_hi [hz_lt hz_fp]]]]]]]]]]] := hinv.
      have h0s : W64.to_uint s_idx{hr} = k by rewrite hsidx.
      have hs_bd : 0 <= W64.to_uint s_idx{hr} <= 7 by rewrite h0s; exact (coz_1_7_0_7 k hk_bd).
      rewrite !(coz_base8_all s_idx{hr} hs_bd) h0s /=.
      have hk_self : 1 <= k <= k by exact (coz_1_7_self k hk_bd).
      have hqx_eq : val4_arr qx{hr}.[0 <- qbuf{hr}.[8 * k]].[1 <- qbuf{hr}.[8 * k + 1]]
                                     .[2 <- qbuf{hr}.[8 * k + 2]].[3 <- qbuf{hr}.[8 * k + 3]] = qbuf_x qbuf0 k.
      * have [<- _] := hj_lo k hk_self.
        by rewrite /qbuf_x (arr4_load_qbuf_slot4 qbuf{hr} qx{hr} (8 * k)) //.
      have hqy_eq : val4_arr qy{hr}.[0 <- qbuf{hr}.[8 * k + 4]].[1 <- qbuf{hr}.[8 * k + 5]]
                                     .[2 <- qbuf{hr}.[8 * k + 6]].[3 <- qbuf{hr}.[8 * k + 7]] = qbuf_y qbuf0 k.
      * have [_ [<- _]] := hj_lo k hk_self.
        by rewrite /qbuf_y (coz_arr4_load_y qbuf{hr} qy{hr} k).
      have [hqx_old [hqy_old [hqxk_lt [hqyk_lt _]]]] := hj_lo k hk_self.
      by rewrite hinv hk_bd hi2 hi3 hfi2 hfi3 hqx_eq hqy_eq -hqx_old -hqy_old hqxk_lt hqyk_lt /=.
    seq 18 : (
      P256.on_curve Q /\ z_final <> P256.Fp.zero /\
      1 <= k <= 7 /\ idx = idx0 /\ s_idx = idx0 /\
      qbuf_x qbuf 0 < P_256 /\ qbuf_y qbuf 0 < P_256 /\
      P256.ECAff (fp_mont_fp (qbuf_x qbuf 0)) (fp_mont_fp (qbuf_y qbuf 0)) = Q /\
      (forall j, 1 <= j <= 7 =>
        qbuf_h qbuf j = qbuf_h qbuf0 j /\ qbuf_h qbuf j < P_256 /\
        fp_mont_fp (qbuf_h qbuf j) <> P256.Fp.zero) /\
      (forall j, 1 <= j < k =>
        qbuf_x qbuf j = qbuf_x qbuf0 j /\ qbuf_y qbuf j = qbuf_y qbuf0 j /\
        qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
        jac_to_pt (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j))
          (z_final / coz_h_prod qbuf0 (j + 1) 7) = P256.ec_mul (2 * j + 1) Q) /\
      (forall j, k <= j <= 7 =>
        qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
        P256.ECAff (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j)) =
          P256.ec_mul (2 * j + 1) Q) /\
      val4_arr z_inv < P_256 /\
      fp_mont_fp (val4_arr z_inv) = inv z_final * coz_h_prod qbuf0 (k + 1) 7
    ).
    + wp; ecall (pub_fp_mul_fp_hoare qy inv3); wp; ecall (pub_fp_mul_fp_hoare qx inv2);
        skip => &hr [hinv [hk_bd [hidx [hi2 [hi3 [hfi2 [hfi3 [hqx [hqy [hqx_lt [hqy_lt hb8]]]]]]]]]]] /=.
      have [hQ_on [hzf_nz [_ [hsidx [hq0x [hq0y [hq0pt [hh_all [hj_lo [hj_hi [hz_lt hz_fp]]]]]]]]]]] := hinv.
      rewrite hqx_lt hi2 /= => rx_new [[_ hrx] hrxf] /=.
      rewrite hqy_lt hi3 /= => ry_new [[_ hry] hryf] /=.
      have hb_bd : 0 <= W64.to_uint base8{hr} < 96 by rewrite hb8; have [_ [_ h]] := coz_bwd_m1_bd k hk_bd; exact h.
      rewrite !(coz_w64_add8_all base8{hr} hb_bd) hb8 /=.
      pose q2 := qbuf{hr}.[8 * k <- rx_new.`1].[8 * k + 1 <- rx_new.`2]
                         .[8 * k + 2 <- rx_new.`3].[8 * k + 3 <- rx_new.`4]
                         .[8 * k + 4 <- ry_new.`1].[8 * k + 5 <- ry_new.`2]
                         .[8 * k + 6 <- ry_new.`3].[8 * k + 7 <- ry_new.`4].
      have [hqx_k [hqy_k [hq0x_f [hq0y_f [hqh_ok [hqx_ok hqy_ok]]]]]] :=
        qbuf_set8_bwd_props qbuf{hr} k rx_new.`1 rx_new.`2 rx_new.`3 rx_new.`4
          ry_new.`1 ry_new.`2 ry_new.`3 ry_new.`4 hk_bd.
      have hprod_nz : coz_h_prod qbuf0 (k + 1) 7 <> P256.Fp.zero.
      * apply coz_h_prod_neq0 => i hi; have [heq [_ hnz]] := hh_all i (coz_k1_7_le7 i k hk_bd hi); by rewrite -heq.
      pose zk := z_final / coz_h_prod qbuf0 (k + 1) 7.
      have hzk_nz' : zk <> P256.Fp.zero by apply mulf_neq0 => //; apply invr_neq0.
      have hzfp' : fp_mont_fp (val4_arr z_inv{hr}) = inv zk.
      * rewrite (hz_fp (coz_1_7_ge1 k hk_bd)) -/k /zk invfM invrK; ring.
      have hmul1 : zk * fp_mont_fp (val4_arr z_inv{hr}) = P256.Fp.one
        by rewrite hzfp' mulfV.
      have hres_k :
        P256.ECAff (fp_mont_fp (qbuf_x q2 k)) (fp_mont_fp (qbuf_y q2 k)) = P256.ec_mul (2 * k + 1) Q.
      * have hk_self : 1 <= k <= k by exact (coz_1_7_self k hk_bd).
        have hpt0 : jac_to_pt (fp_mont_fp (qbuf_x qbuf0 k)) (fp_mont_fp (qbuf_y qbuf0 k)) zk = P256.ec_mul (2 * k + 1) Q
          by have [hxk [hyk [_ [_ hpt]]]] := hj_lo k hk_self; rewrite -hxk -hyk.
        have hrescale := p256_jac_rescale (fp_mont_fp (qbuf_x qbuf0 k)) (fp_mont_fp (qbuf_y qbuf0 k)) zk
                           (fp_mont_fp (val4_arr z_inv{hr})) _.
        -- by rewrite hzfp'; apply invr_neq0.
        have hx_aff : fp_mont_fp (qbuf_x q2 k) =
                      fp_mont_fp (qbuf_x qbuf0 k) * (fp_mont_fp (val4_arr z_inv{hr}) * fp_mont_fp (val4_arr z_inv{hr}))
          by rewrite hqx_k hrxf hqx hfi2; ring.
        have hy_aff : fp_mont_fp (qbuf_y q2 k) =
                      fp_mont_fp (qbuf_y qbuf0 k) * (fp_mont_fp (val4_arr z_inv{hr}) * fp_mont_fp (val4_arr z_inv{hr}) * fp_mont_fp (val4_arr z_inv{hr}))
          by rewrite hqy_k hryf hqy hfi3; ring.
        have hone_pt : jac_to_pt (fp_mont_fp (qbuf_x q2 k)) (fp_mont_fp (qbuf_y q2 k)) P256.Fp.one =
                       P256.ECAff (fp_mont_fp (qbuf_x q2 k)) (fp_mont_fp (qbuf_y q2 k))
          by rewrite /jac_to_pt oner_neq0 /= !mulr1 !divr1.
        by rewrite -hone_pt -hmul1 hx_aff hy_aff hrescale hpt0.
      rewrite -/q2 hsidx /=.
      split; [exact hQ_on | split; [exact hzf_nz | split; [exact hk_bd |]]].
      split; [by rewrite hq0x_f hq0x | split; [by rewrite hq0y_f hq0y | split; [by rewrite hq0x_f hq0y_f hq0pt |]]].
      split; [by move=> j hj; rewrite (hqh_ok j hj); exact (hh_all j hj) |].
      split; [by move=> j hj; have [h08 [hnek hjlo]] := coz_bwd_lt_props j k hk_bd hj; rewrite (hqx_ok j h08 hnek) (hqy_ok j h08 hnek); exact (hj_lo j hjlo) |].
      split.
      * move=> j hj; case: (j = k) => [-> | hne].
        -- split; [by rewrite hqx_k hrx | split; [by rewrite hqy_k hry | exact hres_k]].
        -- have [h08 hkj] := coz_bwd_gt_props j k hk_bd hj hne.
           by rewrite (hqx_ok j h08 hne) (hqy_ok j h08 hne); exact (hj_hi j hkj).
      split; [exact hz_lt | by rewrite (hz_fp (coz_1_7_ge1 k hk_bd)) -/k].
    seq 1 : (
      P256.on_curve Q /\ z_final <> P256.Fp.zero /\
      1 <= k <= 7 /\ idx = idx0 /\ s_idx = idx0 /\
      qbuf_x qbuf 0 < P_256 /\ qbuf_y qbuf 0 < P_256 /\
      P256.ECAff (fp_mont_fp (qbuf_x qbuf 0)) (fp_mont_fp (qbuf_y qbuf 0)) = Q /\
      (forall j, 1 <= j <= 7 =>
        qbuf_h qbuf j = qbuf_h qbuf0 j /\ qbuf_h qbuf j < P_256 /\
        fp_mont_fp (qbuf_h qbuf j) <> P256.Fp.zero) /\
      (forall j, 1 <= j <= k - 1 =>
        qbuf_x qbuf j = qbuf_x qbuf0 j /\ qbuf_y qbuf j = qbuf_y qbuf0 j /\
        qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
        jac_to_pt (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j))
          (z_final / coz_h_prod qbuf0 (j + 1) 7) = P256.ec_mul (2 * j + 1) Q) /\
      (forall j, k - 1 < j <= 7 =>
        qbuf_x qbuf j < P_256 /\ qbuf_y qbuf j < P_256 /\
        P256.ECAff (fp_mont_fp (qbuf_x qbuf j)) (fp_mont_fp (qbuf_y qbuf j)) =
          P256.ec_mul (2 * j + 1) Q) /\
      val4_arr z_inv < P_256 /\
      (1 <= k - 1 =>
        fp_mont_fp (val4_arr z_inv) = inv z_final * coz_h_prod qbuf0 (k - 1 + 1) 7)
    ).
    + if.
      * wp; ecall (pub_fp_mul_fp_hoare z_inv sh); wp; skip => &hr [[hQ_on [hzf_nz [hk_bd [-> [hsidx [hq0x [hq0y [hq0pt [hh_all [hj_lo [hj_hi [hz_lt hz_fp]]]]]]]]]]]] hgt1] /=.
        have hkgt : 1 < k by have [h _] := coz_bwd_k_split idx0 hk_bd; exact (h hgt1).
        have hi_bd : 1 <= W64.to_uint idx0 <= 7 by rewrite -/k; exact hk_bd.
        rewrite !(coz_base4_all idx0 hi_bd) -/k /=.
        have hsh_eq : val4_arr sh{hr}.[0 <- qbuf{hr}.[4 * (k - 1) + 64]].[1 <- qbuf{hr}.[4 * (k - 1) + 65]]
                                       .[2 <- qbuf{hr}.[4 * (k - 1) + 66]].[3 <- qbuf{hr}.[4 * (k - 1) + 67]] = qbuf_h qbuf0 k.
        -- have [<- _] := hh_all k hk_bd.
           by rewrite /qbuf_h (coz_arr4_load_h qbuf{hr} sh{hr} k).
        have [hh_eq [hh_lt hh_nz]] := hh_all k hk_bd.
        have hsh_lt : val4_arr sh{hr}.[0 <- qbuf{hr}.[4 * (k - 1) + 64]].[1 <- qbuf{hr}.[4 * (k - 1) + 65]]
                                       .[2 <- qbuf{hr}.[4 * (k - 1) + 66]].[3 <- qbuf{hr}.[4 * (k - 1) + 67]] < P_256
          by rewrite hsh_eq -hh_eq.
        rewrite hz_lt hsh_lt /= => r_zinv [[_ hrz] hrzf] /=.
        rewrite !arr4_set4_val /= hQ_on hzf_nz hk_bd hsidx hq0x hq0y hq0pt hrz /=.
        split; [exact hh_all |].
        split; [by move=> j hj; exact (hj_lo j (coz_bwd_lo_step j k hj)) |].
        split; [by move=> j hj; exact (hj_hi j (coz_bwd_ge_from_gt j k hj)) |].
        move=> _; rewrite hrzf hz_fp hsh_eq.
        have -> : (inv z_final * coz_h_prod qbuf0 (k + 1) 7) * fp_mont_fp (qbuf_h qbuf0 k) =
                  inv z_final * (fp_mont_fp (qbuf_h qbuf0 k) * coz_h_prod qbuf0 (k + 1) 7) by ring.
        by rewrite -?/k -(coz_h_prod_cons qbuf0 k 7 (coz_1_7_le7_r k hk_bd)).
      * wp; skip => &hr [[hQ_on [hzf_nz [hk_bd [-> [hsidx [hq0x [hq0y [hq0pt [hh_all [hj_lo [hj_hi [hz_lt _]]]]]]]]]]]] hle1] /=.
        have hk1 : k = 1 by have [_ h] := coz_bwd_k_split idx0 hk_bd; exact (h hle1).
        move: hj_hi; rewrite hk1 => hj_hi1.
        rewrite /= hQ_on hzf_nz hsidx hq0x hq0y hq0pt hz_lt /=.
        split; [exact hh_all |].
        split; [by move=> j hj; have hc := coz_1_le0 j hj; case: hc |].
        by move=> j hj; exact (hj_hi1 j (coz_0_lt_ge1 j hj)).
    wp; skip => &hr [hQ_on [hzf_nz [hk_bd [hidx [hsidx [hq0x [hq0y [hq0pt [hh_all [hj_lo [hj_hi [hz_lt hz_fp]]]]]]]]]]]] /=.
    have [_ [hk96 _]] := coz_bwd_m1_bd k hk_bd.
    have hdec : W64.to_uint (idx0 - W64.one) = k - 1 by rewrite (coz_w64_sub1_small idx0 hk96) /k.
    rewrite hsidx /coz_bwd_loop_inv hQ_on hzf_nz hq0x hq0y hq0pt hz_lt /= hdec.
    split; [by have [h _] := coz_bwd_m1_bd k hk_bd; exact h |].
    split; [exact hh_all |].
    split; [exact hj_lo |].
    by split; [exact hj_hi | exact hz_fp].
  - skip => &hr hinv; split; [exact hinv |].
    move=> idx_e qbuf_e s_idx_e z_inv_e hdone [hQ_on [_ [hk_bd [_ [hq0x [hq0y [hq0pt [_ [_ [hj_hi _]]]]]]]]]].
    have hlt1 : !(1 <= W64.to_uint idx_e) by move: hdone; rewrite W64.uleE W64.to_uint1.
    have hk0 : W64.to_uint idx_e = 0 by exact (coz_bwd_eq0 (W64.to_uint idx_e) hk_bd hlt1).
    move=> j hj; case: (j = 0) => [-> | hne].
    + by rewrite /arr8_valid /arr8_canon /arr8_pt qbuf_pt_arr_x qbuf_pt_arr_y hq0x hq0y hq0pt /= P256.ec_mul_1 /= hQ_on.
    + have hj' : W64.to_uint idx_e < j <= 7 by rewrite hk0; exact (coz_bwd_pos7 j hj hne).
      have [hxj [hyj hptj]] := hj_hi j hj'.
      by rewrite /arr8_valid /arr8_canon /arr8_pt qbuf_pt_arr_x qbuf_pt_arr_y hxj hyj hptj /= (P256.ec_mul_on_curve _ Q hQ_on).
qed.

lemma pub_p256_q_coz_bwd_spec (Q : P256.pt) (z_final : P256.Fp.zmod) (qbuf0 : W64.t Array96.t) :
  P256.on_curve Q =>
  coz_fwd_ready Q z_final qbuf0 =>
  qbuf_z qbuf0 < P_256 =>
  fp_mont_fp (qbuf_z qbuf0) = inv z_final =>
  phoare [ P256_point_pub.M.p256_q_coz_bwd :
    qbuf = qbuf0 ==>
    forall j, 0 <= j < 8 =>
      qbuf_x res j < P_256 /\
      qbuf_y res j < P_256 /\
      arr8_valid (qbuf_pt_arr res j) /\
      arr8_pt (qbuf_pt_arr res j) = P256.ec_mul (2 * j + 1) Q
  ] = 1%r.
proof.
  by move=> hQ hready hz_lt hz_inv;
    conseq (: true ==> true) (pub_p256_q_coz_bwd_hoare Q z_final qbuf0) => //;
    exact pub_p256_q_coz_bwd_ll.
qed.

end section P256PubCoZ.
