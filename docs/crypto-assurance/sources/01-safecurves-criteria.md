---
source_id: SRC-01
title: "SafeCurves: Choosing Safe Curves for Elliptic-Curve Cryptography"
authors: "Daniel J. Bernstein and Tanja Lange"
urls:
  - "https://safecurves.cr.yp.to/"
  - "https://safecurves.cr.yp.to/complete.html"
  - "https://safecurves.cr.yp.to/ladder.html"
  - "https://safecurves.cr.yp.to/twist.html"
  - "https://safecurves.cr.yp.to/ind.html"
  - "https://safecurves.cr.yp.to/rigid.html"
captured_at: "2026-12-01"
fetched_via: "scrapling extract get --ai-targeted"
---

## SafeCurves Overview & Criteria Matrix

Source: `https://safecurves.cr.yp.to/`

|  |
| --- |
| SafeCurves: choosing safe curves for elliptic-curve cryptography |

---

*(Per-curve evaluation tables truncated; see upstream URL for full curve matrix.)*

---

## Completeness (Exceptional-Case Immunity)

Source: `https://safecurves.cr.yp.to/complete.html`

|  |
| --- |
| SafeCurves: choosing safe curves for elliptic-curve cryptography |

---

|  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| |  |  | | --- | --- | | |  | | --- | | [Introduction](index.html) | | | |  | | --- | | **Curve parameters:** | | [Fields](field.html) | | [Equations](equation.html) | | [Base points](base.html) | | [Prime proofs](primeproofs.html) | | | |  | | --- | | **ECDLP security:** | | [Rho](rho.html) | | [Transfers](transfer.html) | | [Discriminants](disc.html) | | [Rigidity](rigid.html) | | | |  | | --- | | **ECC security:** | | [Ladders](ladder.html) | | [Twists](twist.html) | | Completeness | | [Indistinguishability](ind.html) | | | |  | | --- | | **More information:** | | [References](refs.html) | | [Verification](verify.html) | | | Completeness The simplest inner loop for scalar multiplication, computing the curve point nP given an integer n and a curve point P, looks like this:   * Q ← Q+Q. * Q ← Q+P if current bit of n is set.   The simplest way to implement + is to copy the "addition formulas" from an ECC book. But *for Weierstrass curves* this doesn't work: the scalar-multiplication formulas consistently fail random tests. The problem is that the standard Weierstrass "addition formulas" don't always work: in particular, they fail for the doublings Q+Q.  Because this implementation fails random tests, it will be fixed. The simplest fix is as follows:   * Q ← dbl(Q). * Q ← Q+P if current bit of n is set.   This passes random tests, but it still fails if Q happens to match P. This will *not* be caught by random tests.  Maybe the implementor instead has "+" check for its inputs being equal. But this is less likely as an implementation strategy: it produces a slower and *more complicated* implementation. Furthermore, it does not catch all the failure cases. For example, the standard Weierstrass addition formulas fail if Q happens to match -P. This will *not* be caught by random tests.  Attackers can trigger these failure cases inside typical ECC protocols, and in some cases can learn part of all of n by analyzing the responses. See, e.g., [2003 Izu–Takagi](refs.html#2003/izu-exceptional). Complete addition laws [2007 Bernstein–Lange](refs.html#2007/bernstein-newelliptic) showed that the Edwards addition law is **complete** for every complete Edwards curve E. This means that, for *every* rational point P on E, and for *every* rational point Q on E, the Edwards addition law for inputs P and Q produces as output exactly P+Q. There are no exceptional cases. The Edwards addition law can be used for complete single-scalar multiplication, complete double-scalar multiplication, etc.  [2006 Bernstein](refs.html#2006/bernstein-curve25519) had shown a more limited form of completeness for the [Montgomery ladder](ladder.html) on Montgomery curves y^2=x^3+Ax^2+x with a unique point of order 2, i.e., with A^2-4 not a square. Specifically, given X0(P) as input, the Montgomery ladder always produces X0(nP) as output; here X0(P) means 0 if P=0, and otherwise the x-coordinate of P. It is possible that ladders provide completeness for other curves, but the analysis is not easy; the only literature is a second [2006 Bernstein](refs.html#2006/bernstein-curvezero) paper on this topic.  Subsequent research has introduced other complete scalar-multiplication formulas. However, many of these formulas are considerably slower and more complicated than standard incomplete scalar-multiplication formulas, creating major conflicts between simplicity, efficiency, and security.  SafeCurves requires curves to support simple, fast, *complete*, constant-time single-coordinate single-scalar multiplication. This includes the SafeCurves [ladder](ladder.html) requirement but goes further by requiring completeness. SafeCurves also requires curves to support simple, fast, *complete*, constant-time multi-scalar multiplication. Does completeness of a curve guarantee completeness of the addition law? No. For example, on complete Edwards curves, the original Edwards addition law is complete, but the dual addition law introduced in [2008 Hisil–Wong–Carter–Dawson](refs.html#2008/hisil) is not. The SafeCurves requirement ensures that completeness is a viable option but does not ensure that it is the only option. Specific curves The following table reports the support for complete scalar multiplication on various existing curves:   | Curve | Complete single-scalar formulas? | Complete multi-scalar formulas? | Number of points of order 2 | Number of points of order 4 | | --- | --- | --- | --- | --- | | Anomalous | **False** | **False** | 0 | 0 | | M-221 | True✔ | True✔ | 1 | 2 | | E-222 | True✔ | True✔ | 1 | 2 | | NIST P-224 | **False** | **False** | 0 | 0 | | Curve1174 | True✔ | True✔ | 1 | 2 | | Curve25519 | True✔ | True✔ | 1 | 2 | | BN(2,254) | **False** | **False** | 0 | 0 | | brainpoolP256t1 | **False** | **False** | 0 | 0 | | ANSSI FRP256v1 | **False** | **False** | 0 | 0 | | NIST P-256 | **False** | **False** | 0 | 0 | | secp256k1 | **False** | **False** | 0 | 0 | | E-382 | True✔ | True✔ | 1 | 2 | | M-383 | True✔ | True✔ | 1 | 2 | | Curve383187 | True✔ | True✔ | 1 | 2 | | brainpoolP384t1 | **False** | **False** | 0 | 0 | | NIST P-384 | **False** | **False** | 0 | 0 | | Curve41417 | True✔ | True✔ | 1 | 2 | | Ed448-Goldilocks | True✔ | True✔ | 1 | 2 | | M-511 | True✔ | True✔ | 1 | 2 | | E-521 | True✔ | True✔ | 1 | 2 |  ---  **Version:** This is version 2013.10.14 of the complete.html web page. |

---

## Montgomery Ladder & Simple Constant-Time Formulas

Source: `https://safecurves.cr.yp.to/ladder.html`

|  |
| --- |
| SafeCurves: choosing safe curves for elliptic-curve cryptography |

---

|  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| |  |  | | --- | --- | | |  | | --- | | [Introduction](index.html) | | | |  | | --- | | **Curve parameters:** | | [Fields](field.html) | | [Equations](equation.html) | | [Base points](base.html) | | [Prime proofs](primeproofs.html) | | | |  | | --- | | **ECDLP security:** | | [Rho](rho.html) | | [Transfers](transfer.html) | | [Discriminants](disc.html) | | [Rigidity](rigid.html) | | | |  | | --- | | **ECC security:** | | Ladders | | [Twists](twist.html) | | [Completeness](complete.html) | | [Indistinguishability](ind.html) | | | |  | | --- | | **More information:** | | [References](refs.html) | | [Verification](verify.html) | | | Ladders The most important computation in ECC is single-scalar multiplication: computing the curve point nP given an integer n and a curve point P. This is the bottleneck in   * key generation: n is Alice's secret key, P is a standard base point, nP is Alice's public key; * signing: n is a nonce, P is a standard base point, nP is part of the signature; * DH: n is Alice's secret key, P is Bob's public key,   some hash of nP is the secret key shared between Alice and Bob.   Montgomery curves y^2=x^3+Ax^2+x support a very simple scalar-multiplication method, the **Montgomery ladder**, introduced by [1987 Montgomery](refs.html#1987/montgomery-speeding). There are several reasons that the Montgomery ladder is simpler than, e.g., the standard short-Weierstrass scalar-multiplication methods:   * The standard short-Weierstrass methods have two input coordinates, x(P) and y(P).   The Montgomery ladder has only one input coordinate, x(P). * To avoid inner-loop divisions   the standard short-Weierstrass methods internally use three coordinates, X and Y and Z,   to represent x = X/Z^2 and y = Y/Z^3.   The Montgomery ladder uses only two coordinates, X and Z,   to represent x = X/Z. * There are actually many different standard short-Weierstrass methods,   using many different addition-subtraction-doubling chains.   The simpler chains are slower and leak secret data through timing.   The Montgomery ladder uses a single standard chain,   always following a simple, highly efficient double-add pattern.   SafeCurves requires curves to support simple, fast, constant-time single-coordinate single-scalar multiplication, avoiding conflicts between simplicity, efficiency, and security. This is not a requirement specifically to use Montgomery curves: there are other types of curves that support simple, fast, constant-time ladders. "Fast" means that implementations of scalar multiplication for the same curve cannot be much faster, and "simple" means that reasonably fast implementations of scalar multiplication for the same curve cannot be much more concise. At this time there are no examples close enough to the edge to warrant quantification of "much". Isomorphism (and birational equivalence) One can sometimes convert a short Weierstrass curve y^2=x^3+ax+b to a Montgomery curve as follows. Find r satisfying r^3+ar+b=0. Find s satisfying s^2=3r^2+a. Define u=(x-r)/s, B=1/s^3, and A=3r/s. Then By^2=u^3+Au^2+u. One can perform x-coordinate scalar multiplication on y^2=x^3+ax+b by converting x to u, performing u-coordinate scalar multiplication on By^2=u^3+Au^2+u with the Montgomery ladder, and converting back.  The reason this does not always work is that, for the majority of curves, the field F\_p does not contain suitable elements r and s. One can work around this by replacing F\_p with an extension field, but this requires much less simple field operations inside scalar multiplication.  In particular, curves of prime order or 2\*prime order can never be converted to Montgomery curves over F\_p: Montgomery curves always have order divisible by 4. The Brier–Joye ladder [2003 Brier–Joye](refs.html#2003/brier-ladder) presented a constant-time x-coordinate ladder applicable to every short Weierstrass curve y^2=x^3+ax+b. However, the Brier–Joye ladder is much slower than the Montgomery ladder: it requires 19 field operations per bit, many more field operations than standard addition chains for short Weierstrass curves. It thus creates a conflict between efficiency and security. Specific curves The following table reports the ladder support for various existing curves:   | Curve | Montgomery ladder? | Cofactor | | --- | --- | --- | | Anomalous | **False** | 1 | | M-221 | True✔ | 2^3 | | E-222 | True✔ | 2^2 | | NIST P-224 | **False** | 1 | | Curve1174 | True✔ | 2^2 | | Curve25519 | True✔ | 2^3 | | BN(2,254) | **False** | 1 | | brainpoolP256t1 | **False** | 1 | | ANSSI FRP256v1 | **False** | 1 | | NIST P-256 | **False** | 1 | | secp256k1 | **False** | 1 | | E-382 | True✔ | 2^2 | | M-383 | True✔ | 2^3 | | Curve383187 | True✔ | 2^3 | | brainpoolP384t1 | **False** | 1 | | NIST P-384 | **False** | 1 | | Curve41417 | True✔ | 2^3 | | Ed448-Goldilocks | True✔ | 2^2 | | M-511 | True✔ | 2^3 | | E-521 | True✔ | 2^2 |  ---  **Version:** This is version 2013.10.13 of the ladder.html web page. |

---

## Twist Security & Invalid-Curve Attacks

Source: `https://safecurves.cr.yp.to/twist.html`

|  |
| --- |
| SafeCurves: choosing safe curves for elliptic-curve cryptography |

---

*(Per-curve evaluation tables truncated; see upstream URL for full curve matrix.)*

---

## Indistinguishability

Source: `https://safecurves.cr.yp.to/ind.html`

|  |
| --- |
| SafeCurves: choosing safe curves for elliptic-curve cryptography |

---

|  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| |  |  | | --- | --- | | |  | | --- | | [Introduction](index.html) | | | |  | | --- | | **Curve parameters:** | | [Fields](field.html) | | [Equations](equation.html) | | [Base points](base.html) | | [Prime proofs](primeproofs.html) | | | |  | | --- | | **ECDLP security:** | | [Rho](rho.html) | | [Transfers](transfer.html) | | [Discriminants](disc.html) | | [Rigidity](rigid.html) | | | |  | | --- | | **ECC security:** | | [Ladders](ladder.html) | | [Twists](twist.html) | | [Completeness](complete.html) | | Indistinguishability | | | |  | | --- | | **More information:** | | [References](refs.html) | | [Verification](verify.html) | | | Indistinguishability from uniform random strings Standard representations of elliptic-curve points are easily distinguishable from uniform random strings. This poses a problem for many cryptographic protocols using elliptic curves: censorship-circumvention protocols, for example, and password-authenticated key-exchange protocols.  The typical workaround is for the protocol to bounce randomly between a curve and its twist (assuming [twist security](twist.html)), but this is complicated and error-prone. For example, a password-authenticated key-exchange protocol from 2001 Boyd–Montague–Nguyen was discovered more than ten years later to be breakable by a twist attack.  [2013 Bernstein–Hamburg–Krasnova–Lange](refs.html#2013/bernstein-elligator) introduced the following solution to the underlying problem. Construct an efficient constant-time bijective map between a large set of b-bit strings (large enough to be indistinguishable from all b-bit strings; i.e., very close to 2^b possibilities) and a large set of rational points on an elliptic curve (e.g., about half of all points). Use uniform random points in this set, and represent them by the corresponding strings under this bijective map. These strings are indistinguishable from uniform random b-bit strings.  Known constructions of these bijective maps place various requirements on the elliptic curve. Specifically:   * "Elligator 1" requires a prime congruent to 3 mod 4   and a complete Edwards curve x^2+y^2=1+dx^2y^2   where d has the form -(c+1)^2/(c-1)^2 with c=2/s^2.   The idea of Elligator 1 can be extended to more curves   but is inherently limited to primes congruent to 3 mod 4   and to curves whose group order is a multiple of 4. * "Elligator 2" works for any odd prime   and any curve of the form y^2=x^3+Ax^2+Bx with nonzero AB(A^2-4B).   This includes all Montgomery curves y^2=x^3+Ax^2+x except for one curve y^2=x^3+x.   It also includes, after conversion,   all Edwards curves x^2+y^2=1+dx^2y^2 except for one curve x^2+y^2=1-x^2y^2.   More generally, it includes all curves with points of order 2,   except for j-invariant 1728. * There is another construction for Hessian curves.   The order of a Hessian curve is always a multiple of 3.   The following table reports the availability of these maps for various existing curves:   | Curve | Supports indistinguishability? | Notes | | --- | --- | --- | | Anomalous | **False** | Elligator 2: No. | | M-221 | True✔ | Elligator 2: Yes. | | E-222 | True✔ | Elligator 2: Yes. | | NIST P-224 | **False** | Elligator 2: No. | | Curve1174 | True✔ | Elligator 2: Yes. | | Curve25519 | True✔ | Elligator 2: Yes. | | BN(2,254) | **False** | Elligator 2: No. | | brainpoolP256t1 | **False** | Elligator 2: No. | | ANSSI FRP256v1 | **False** | Elligator 2: No. | | NIST P-256 | **False** | Elligator 2: No. | | secp256k1 | **False** | Elligator 2: No. | | E-382 | True✔ | Elligator 2: Yes. | | M-383 | True✔ | Elligator 2: Yes. | | Curve383187 | True✔ | Elligator 2: Yes. | | brainpoolP384t1 | **False** | Elligator 2: No. | | NIST P-384 | **False** | Elligator 2: No. | | Curve41417 | True✔ | Elligator 2: Yes. | | Ed448-Goldilocks | True✔ | Elligator 2: Yes. | | M-511 | True✔ | Elligator 2: Yes. | | E-521 | True✔ | Elligator 2: Yes. |  ---  **Version:** This is version 2013.10.13 of the ind.html web page. |

---

## Rigidity of Curve Parameters

Source: `https://safecurves.cr.yp.to/rigid.html`

|  |
| --- |
| SafeCurves: choosing safe curves for elliptic-curve cryptography |

---

*(Per-curve evaluation tables truncated; see upstream URL for full curve matrix.)*
