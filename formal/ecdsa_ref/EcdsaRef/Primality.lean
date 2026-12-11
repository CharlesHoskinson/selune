module

public import NativeSecpVerify
public import Mathlib.NumberTheory.LucasPrimality
public import Mathlib.Data.List.Prime
import Mathlib.Tactic

@[expose] public section

namespace EcdsaRef.Primality

/-- A finite Lucas certificate: the list contains the prime factors of `N-1`,
    including multiplicities. The modular powers are checked by Lean. -/
theorem prime_of_certificate (N a : Nat) (factors : List Nat)
    (hfactor : factors.prod = N - 1)
    (hprimes : ∀ q ∈ factors, Nat.Prime q)
    (hfull : (a : ZMod N) ^ (N - 1) = 1)
    (hpartial : ∀ q ∈ factors, (a : ZMod N) ^ ((N - 1) / q) ≠ 1) :
    Nat.Prime N := by
  apply lucas_primality N (a : ZMod N) hfull
  intro q hq hdiv
  exact hpartial q (mem_list_primes_of_dvd_prod (Nat.prime_iff.mp hq)
    (fun r hr => Nat.prime_iff.mp (hprimes r hr))
    (hfactor ▸ hdiv))

-- Numeric witnesses and factorizations are independently checked below.
-- They were identified from the published secp256k1 Pratt certificate at
-- https://github.com/KeyAIGit/ecdlp-lean-verification/blob/main/Ecdlp/Proved/Secp256k1PrimeP.lean
theorem prime_13331831 : Nat.Prime 13331831 := by
  refine prime_of_certificate 13331831 13 [2, 5, 971, 1373] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl <;> native_decide

theorem prime_173378833005251801 : Nat.Prime 173378833005251801 := by
  refine prime_of_certificate 173378833005251801 6
    [2, 2, 2, 5, 5, 2621, 24809, 13331831] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> norm_num [prime_13331831]
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_22149492674086928081353 : Nat.Prime 22149492674086928081353 := by
  refine prime_of_certificate 22149492674086928081353 5
    [2, 2, 2, 3, 5323, 173378833005251801] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_173378833005251801
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_132896956044521568488119 : Nat.Prime 132896956044521568488119 := by
  refine prime_of_certificate 132896956044521568488119 6
    [2, 3, 22149492674086928081353] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl
      <;> first
        | exact prime_22149492674086928081353
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl
      <;> native_decide

theorem prime_107590001 : Nat.Prime 107590001 := by
  refine prime_of_certificate 107590001 3
    [2, 2, 2, 2, 5, 5, 5, 5, 7, 29, 53] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_1206781 : Nat.Prime 1206781 := by
  refine prime_of_certificate 1206781 10
    [2, 2, 3, 5, 20113] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_7240687 : Nat.Prime 7240687 := by
  refine prime_of_certificate 7240687 3
    [2, 3, 1206781] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl
      <;> first
        | exact prime_1206781
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl
      <;> native_decide

theorem prime_255515944373312847190720520512484175977 : Nat.Prime 255515944373312847190720520512484175977 := by
  refine prime_of_certificate 255515944373312847190720520512484175977 3
    [2, 2, 2, 7, 7, 11, 1627, 2657, 4423, 96557, 41201, 107590001, 7240687] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_107590001
        | exact prime_7240687
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_205115282021455665897114700593932402728804164701536103180137503955397371 : Nat.Prime 205115282021455665897114700593932402728804164701536103180137503955397371 := by
  refine prime_of_certificate 205115282021455665897114700593932402728804164701536103180137503955397371 10
    [2, 3, 5, 29, 29, 31, 7723, 132896956044521568488119, 255515944373312847190720520512484175977] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_132896956044521568488119
        | exact prime_255515944373312847190720520512484175977
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_115792089237316195423570985008687907853269984665640564039457584007908834671663 : Nat.Prime 115792089237316195423570985008687907853269984665640564039457584007908834671663 := by
  refine prime_of_certificate 115792089237316195423570985008687907853269984665640564039457584007908834671663 3
    [2, 3, 7, 13441, 205115282021455665897114700593932402728804164701536103180137503955397371] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_205115282021455665897114700593932402728804164701536103180137503955397371
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem secp256k1_p_prime : Nat.Prime NativeSecpVerify.p := by
  simpa [NativeSecpVerify.p] using
    prime_115792089237316195423570985008687907853269984665640564039457584007908834671663

-- Numeric witnesses and factorizations for `n` were identified from
-- https://github.com/KeyAIGit/ecdlp-lean-verification/blob/main/Ecdlp/Proved/Secp256k1PrimeN.lean

theorem prime_4681609 : Nat.Prime 4681609 := by
  refine prime_of_certificate 4681609 23
    [2, 2, 2, 3, 97, 2011] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl
      <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_107361793816595537 : Nat.Prime 107361793816595537 := by
  refine prime_of_certificate 107361793816595537 3
    [2, 2, 2, 2, 16699, 85831, 4681609] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_4681609
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_44706919 : Nat.Prime 44706919 := by
  refine prime_of_certificate 44706919 6
    [2, 3, 797, 9349] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl
      <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_174723607534414371449 : Nat.Prime 174723607534414371449 := by
  refine prime_of_certificate 174723607534414371449 3
    [2, 2, 2, 17, 59, 4051, 120233, 44706919] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_44706919
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_545358713 : Nat.Prime 545358713 := by
  refine prime_of_certificate 545358713 5
    [2, 2, 2, 41, 59, 28181] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl
      <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_1627771 : Nat.Prime 1627771 := by
  refine prime_of_certificate 1627771 3
    [2, 3, 5, 29, 1871] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_297159362677 : Nat.Prime 297159362677 := by
  refine prime_of_certificate 297159362677 2
    [2, 2, 3, 3, 11, 461, 1627771] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_1627771
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_29047611873442575647497758179 : Nat.Prime 29047611873442575647497758179 := by
  refine prime_of_certificate 29047611873442575647497758179 2
    [2, 293, 305873, 545358713, 297159362677] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_545358713
        | exact prime_297159362677
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_341948486974166000522343609283189 : Nat.Prime 341948486974166000522343609283189 := by
  refine prime_of_certificate 341948486974166000522343609283189 2
    [2, 2, 3, 3, 3, 109, 29047611873442575647497758179] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_29047611873442575647497758179
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem prime_115792089237316195423570985008687907852837564279074904382605163141518161494337 : Nat.Prime 115792089237316195423570985008687907852837564279074904382605163141518161494337 := by
  refine prime_of_certificate 115792089237316195423570985008687907852837564279074904382605163141518161494337 7
    [2, 2, 2, 2, 2, 2, 3, 149, 631, 107361793816595537, 174723607534414371449, 341948486974166000522343609283189] ?_ ?_ ?_ ?_
  · norm_num
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> first
        | exact prime_107361793816595537
        | exact prime_174723607534414371449
        | exact prime_341948486974166000522343609283189
        | norm_num
  · native_decide
  · intro q hq
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hq
    rcases hq with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
      <;> native_decide

theorem secp256k1_n_prime : Nat.Prime NativeSecpVerify.n := by
  simpa [NativeSecpVerify.n] using
    prime_115792089237316195423570985008687907852837564279074904382605163141518161494337

end EcdsaRef.Primality
