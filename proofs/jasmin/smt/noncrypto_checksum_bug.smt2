; Silverfire v1.0.0 T15 Negative Control SMT-LIB2 Query (QF_BV, planted bug)
; Plants a single-fold reduction bug (omitting the x >= 502 subtraction) which
; diverges from mod 251 for s1 + b0 in [502, 505].
;
; Expected result across z3, cvc5, and bitwuzla: sat

(set-logic QF_BV)

(define-fun MOD251 () (_ BitVec 64) (_ bv251 64))
(define-fun BYTE_MAX () (_ BitVec 64) (_ bv255 64))

; Planted-bug reduction: only subtracts 251 once (fails when x >= 502)
(define-fun buggy_jasmin_reduce ((x (_ BitVec 64))) (_ BitVec 64)
  (ite (bvuge x MOD251) (bvsub x MOD251) x))

(define-fun spec_reduce ((x (_ BitVec 64))) (_ BitVec 64)
  (bvurem x MOD251))

(declare-const s1 (_ BitVec 64))
(declare-const s2 (_ BitVec 64))
(declare-const b0 (_ BitVec 64))

(assert (bvult s1 MOD251))
(assert (bvult s2 MOD251))
(assert (bvule b0 BYTE_MAX))

(define-fun j_n1 () (_ BitVec 64) (buggy_jasmin_reduce (bvadd s1 b0)))
(define-fun s_n1 () (_ BitVec 64) (spec_reduce (bvadd s1 b0)))

; Assert existence of a diverging counterexample (must be sat)
(assert (not (= j_n1 s_n1)))

(check-sat)
