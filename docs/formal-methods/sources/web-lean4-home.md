# Primary Web Source: https://lean-lang.org/

- **URL:** https://lean-lang.org/
- **Retrieved via:** `scrapling extract get --ai-targeted`

☰

* [Install](/install)
* [Learn](/learn)
* [Community](/community)
* [Use Cases](/use-cases)
* [FRO](/fro)
* [Playground](https://live.lean-lang.org/?from=lean)
* [Mathlib](https://leanprover-community.github.io/)
* [CSLib](https://www.cslib.io/)
* [Reservoir](https://reservoir.lean-lang.org/)

* [Install](/install)
* [Learn](/learn)
* [Community](/community)
* [Use Cases](/use-cases)
* [Playground](https://live.lean-lang.org/?from=lean)
* [Mathlib](https://leanprover-community.github.io/)
* [CSLib](https://www.cslib.io/)
* [Reservoir](https://reservoir.lean-lang.org/)
* FRO
  + [Home](/fro)
  + [About](/fro/about)
  + [Team](/fro/team)
  + [Roadmap](/fro/roadmap)
  + [Contact](/fro/contact)

*The Proof in the Code* by Kevin Hartnett FROM Quanta Books | [**available now**](https://www.quantabooks.org/books/the-proof-in-the-code/)×

Lean is an open-source programming language and proof assistant that enables correct, maintainable, and formally verified code

[Get Started](/getting-started)

Powerful Automation

Mathematics

Program Verification

`` /-- Induction and SMT-like reasoning using `grind` -/
theorem geometric_series_sum (x : Int) (n : Nat) :
(x - 1) * ((List.range n).map (x ^ ·)).sum
= x ^ n - 1 := by
induction n <;> grind [List.range_succ]
/-- Algebraic reasoning using `grind` -/
theorem eulers_four_square_identity (a b c d p q r s : Int) :
(a^2 + b^2 + c^2 + d^2) * (p^2 + q^2 + r^2 + s^2) =
(a*p - b*q - c*r - d*s)^2 + (a*q + b*p + c*s - d*r)^2
+ (a*r - b*s + c*p + d*q)^2
+ (a*s + b*r - c*q + d*p)^2 := by
grind
/-- `bv_decide` decides bitvector equations -/
theorem power_of_two_bit_test (x : BitVec 64) :
(x != 0 && x &&& (x - 1) == 0) = (x.cpop == 1) := by
bv_decide ``

`` /-- A prime is a number larger than 1 with only trivial divisors -/
def IsPrime (n : Nat) := 1 < n ∧ ∀ k, 1 < k → k < n → ¬ k ∣ n
/-- Every number larger than 1 has a prime factor -/
theorem exists_prime_factor :
∀ n, 1 < n → ∃ k, IsPrime k ∧ k ∣ n := by
intro n h1
-- Either `n` is prime...
by_cases hprime : IsPrime n
· grind [Nat.dvd_refl]
-- ... or it has a non-trivial divisor with a prime factor
· obtain ⟨k, _⟩ : ∃ k, 1 < k ∧ k < n ∧ k ∣ n := by
simp_all [IsPrime]
obtain ⟨p, _, _⟩ := exists_prime_factor k (by grind)
grind [Nat.dvd_trans]
/-- The factorial, defined recursively, with custom notation -/
def factorial : Nat → Nat
| 0 => 1
| n+1 => (n + 1) * factorial n
notation:10000 n "!" => factorial n
/-- The factorial is always positive -/
theorem factorial_pos : ∀ n, 0 < n ! := by
intro n; induction n <;> grind [factorial]
/-- ... and divided by its constituent factors -/
theorem dvd_factorial : ∀ n, ∀ k ≤ n, 0 < k → k ∣ n ! := by
intro n; induction n <;>
grind [Nat.dvd_mul_right, Nat.dvd_mul_left_of_dvd, factorial]
/-- We show that we find arbitrary large (and thus infinitely
many) prime numbers, by picking an arbitrary number `n`
and showing that `n! + 1` has a prime factor larger than `n`
-/
theorem InfinitudeOfPrimes : ∀ n, ∃ p > n, IsPrime p := by
intro n
have : 1 < n ! + 1 := by grind [factorial_pos]
obtain ⟨p, hp, _⟩ := exists_prime_factor (n ! + 1) this
suffices ¬p ≤ n by grind
intro (_ : p ≤ n)
have : 1 < p := hp.1
have : p ∣ n ! := dvd_factorial n p ‹p ≤ n› (by grind)
have := Nat.dvd_sub ‹p ∣ n ! + 1› ‹p ∣ n !›
grind [Nat.add_sub_cancel_left, Nat.dvd_one] ``

`` /-- Every a[m] is proven in bounds at compile time
Recursing on `m` instead of `m + 1` loops forever, so Lean would reject it
-/
def bsearch (a : Array UInt64) (x : UInt64) (lo hi : Nat)
(h : hi ≤ a.size) : Option Nat :=
if _ : lo < hi then
let m := lo + (hi - lo) / 2
if a[m] < x then bsearch a x (m + 1) hi h
else if x < a[m] then bsearch a x lo m (by lia)
else some m
else none
termination_by hi - lo
/-- On sorted input, `none` means x really is absent:
no off-by-one can skip over it
-/
theorem bsearch_none (a : Array UInt64) (x lo hi h)
(sorted : a.toList.Pairwise (· ≤ ·))
(hn : bsearch a x lo hi h = none) :
∀ i (_ : lo ≤ i) (_ : i < hi), a[i] ≠ x := by
fun_induction bsearch <;>
grind [List.pairwise_iff_getElem] ``

Grind is a powerful tool that can help you prove theorems quickly and efficiently.

Build a formal argument one tactic at a time and let Lean track every remaining goal.

Index safety, termination and correctness are all checked by Lean, so off-by-one bugs never compile.

### Trustworthy

Lean's minimal trusted kernel guarantees absolute correctness in mathematical proof, software and hardware verification.

### Powerful

From elementary concepts to cutting-edge research, Lean's expressive language and extensive built-in tools let users focus on the big picture rather than routine details.

### Extensible

Lean's metaprogramming capabilities enable users to extend the language with domain-specific notations and new proof automation techniques.

USE CASES

Lean in Action
==============

Showcasing real-world applications.

Mathlib

Mathlib is Lean's comprehensive mathematical library containing over a million lines of formalized mathematics spanning algebra, analysis, topology, probability, and computer science. This community-driven resource enables mathematicians to tackle frontier research problems and engineers to build verified systems by providing a rigorously verified foundation of mathematical knowledge that eliminates duplication of effort.

[Explore Project →](/use-cases/mathlib)

Aeneas

Cedar

[![Image of a grid with the LEAN logo with Mathlib below.](/static/png/mathlib.png)**Mathlib**The community mathematics libraryMathlib is Lean's comprehensive mathematical library containing over a million lines of formalized mathematics spanning algebra, analysis, topology, probability, and computer science. This community-driven resource enables mathematicians to tackle frontier research problems and engineers to build verified systems by providing a rigorously verified foundation of mathematical knowledge that eliminates duplication of effort.Explore Project →](/use-cases/mathlib)[![Aeneas (the greek mythology character) hurt by an arrow, with a finger in the head](/static/png/aeneas.png)**Aeneas**Verified RustAeneas takes a novel approach to Rust verification. Unlike other verification approaches that must reason about memory directly, Aeneas leverages Rust's rich type system to eliminate memory reasoning entirely for many Rust programs.Explore Project →](/use-cases/aeneas)[![A green background with a stylized cedar tree image and the word cedar](/static/png/cedar.png)**Cedar**Verified authorization policiesAWS uses Lean and verification-guided development to formally verify Cedar, the AWS authorization policy language. The approach involves creating executable models in Lean, proving security properties, and validating them against production code through differential testing. This achieves high assurance with minimal runtime overhead, demonstrating Lean's viability for verifying critical software.Explore Project →](/use-cases/cedar)

MORE FROM THE LEAN ECOSYSTEM

![The Tau Ceti logo](/static/png/tauceti.png)

### Tau Ceti

Tau Ceti uses AI to build a reusable library of formalized mathematics on top of Mathlib. Humans direct the work through curated roadmaps, AI contributors write and review the code, and Lean's kernel checks the proofs. Recent results include Burnside's theorem, Carathéodory's boundary extension theorem, and Schur–Weyl duality. The goal is to provide the foundations researchers need to reach the mathematical research frontier.

[Read more](/use-cases/tau-ceti)

![Pierre de Fermat painting by Rolland Lefebvre](/static/png/fermat.png)

### Fermat's Last Theorem

The Fermat's Last Theorem project is formalizing one of mathematics' most complex proofs in Lean, demonstrating the proof assistant's capacity to handle frontier research mathematics. This ambitious work is creating formalized definitions for advanced number-theoretic objects, enabling mathematicians to build machine-verified proofs of cutting-edge results while establishing Lean as a powerful platform for mathematical collaboration.

[Read more](/use-cases/flt)

USE CASES

### Browse the full gallery

See how engineering teams and research labs are putting Lean to work.

