; Silverfire v1.0.0 T15 SMT-LIB2 Equivalence Proof (QF_BV, 64-bit registers)
; Proves bit-exact functional equivalence between the mathematical Adler-16 mod 251
; specification and the straight-line branchless x86-64 Jasmin kernel
; (`libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz`) across ALL
; valid inputs (s1 < 251, s2 < 251, b0 <= 255, b1 <= 255) for both single-step
; and 2-step chained transitions.
;
; Expected result across z3, cvc5, and bitwuzla: unsat

(set-logic QF_BV)

(define-fun MOD251 () (_ BitVec 64) (_ bv251 64))
(define-fun MOD502 () (_ BitVec 64) (_ bv502 64))
(define-fun BYTE_MAX () (_ BitVec 64) (_ bv255 64))
(define-fun PACK_BOUND () (_ BitVec 64) (_ bv65536 64))

; Straight-line branchless Jasmin x86-64 reduction:
;   r = x; if (!cf1) r = x - 251; if (!cf2) r = x - 502;
(define-fun jasmin_reduce ((x (_ BitVec 64))) (_ BitVec 64)
  (let ((r1 (ite (bvuge x MOD251) (bvsub x MOD251) x)))
    (ite (bvuge x MOD502) (bvsub x MOD502) r1)))

; Pure mathematical modular reduction modulo 251
(define-fun spec_reduce ((x (_ BitVec 64))) (_ BitVec 64)
  (bvurem x MOD251))

; Jasmin bit-level pack: (n2 << 8) | n1
(define-fun jasmin_pack ((n1 (_ BitVec 64)) (n2 (_ BitVec 64))) (_ BitVec 64)
  (bvor (bvshl n2 (_ bv8 64)) n1))

; Mathematical pack: n2 * 256 + n1
(define-fun spec_pack ((n1 (_ BitVec 64)) (n2 (_ BitVec 64))) (_ BitVec 64)
  (bvadd (bvmul n2 (_ bv256 64)) n1))

(declare-const s1 (_ BitVec 64))
(declare-const s2 (_ BitVec 64))
(declare-const b0 (_ BitVec 64))
(declare-const b1 (_ BitVec 64))

; Preconditions: canonical lanes and unsigned bytes
(assert (bvult s1 MOD251))
(assert (bvult s2 MOD251))
(assert (bvule b0 BYTE_MAX))
(assert (bvule b1 BYTE_MAX))

; Step 1: Jasmin vs Spec
(define-fun j_n1_1 () (_ BitVec 64) (jasmin_reduce (bvadd s1 b0)))
(define-fun j_n2_1 () (_ BitVec 64) (jasmin_reduce (bvadd s2 j_n1_1)))
(define-fun j_pack_1 () (_ BitVec 64) (jasmin_pack j_n1_1 j_n2_1))

(define-fun s_n1_1 () (_ BitVec 64) (spec_reduce (bvadd s1 b0)))
(define-fun s_n2_1 () (_ BitVec 64) (spec_reduce (bvadd s2 s_n1_1)))
(define-fun s_pack_1 () (_ BitVec 64) (spec_pack s_n1_1 s_n2_1))

; Step 2 (chained): Jasmin vs Spec
(define-fun j_n1_2 () (_ BitVec 64) (jasmin_reduce (bvadd j_n1_1 b1)))
(define-fun j_n2_2 () (_ BitVec 64) (jasmin_reduce (bvadd j_n2_1 j_n1_2)))
(define-fun j_pack_2 () (_ BitVec 64) (jasmin_pack j_n1_2 j_n2_2))

(define-fun s_n1_2 () (_ BitVec 64) (spec_reduce (bvadd s_n1_1 b1)))
(define-fun s_n2_2 () (_ BitVec 64) (spec_reduce (bvadd s_n2_1 s_n1_2)))
(define-fun s_pack_2 () (_ BitVec 64) (spec_pack s_n1_2 s_n2_2))

; Negated safety + functional equivalence goal (must be unsat)
(assert (or
  (not (= j_n1_1 s_n1_1))
  (not (= j_n2_1 s_n2_1))
  (not (= j_pack_1 s_pack_1))
  (not (bvult j_n1_1 MOD251))
  (not (bvult j_n2_1 MOD251))
  (not (bvult j_pack_1 PACK_BOUND))
  (not (= j_n1_2 s_n1_2))
  (not (= j_n2_2 s_n2_2))
  (not (= j_pack_2 s_pack_2))
  (not (bvult j_n1_2 MOD251))
  (not (bvult j_n2_2 MOD251))
  (not (bvult j_pack_2 PACK_BOUND))
))

(check-sat)
