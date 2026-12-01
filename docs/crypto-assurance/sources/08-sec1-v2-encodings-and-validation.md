---
source_id: SRC-08
title: "SEC 1: Elliptic Curve Cryptography (Version 2.0) — Point Encodings, Public-Key Validation & ECDSA"
authors: "Certicom Research / Standards for Efficient Cryptography Group (SECG)"
url: "https://www.secg.org/sec1-v2.pdf"
captured_at: "2026-12-01"
fetched_via: "curl -sL + pdftotext (Sections 2.3.3–2.3.4, 3.2.2.1, 4.1.3–4.1.4)"
---

## Sections 2.3.3 & 2.3.4: Elliptic-Curve-Point-to-Octet-String & Octet-String-to-Point Conversion

2.3.3

Elliptic-Curve-Point-to-Octet-String Conversion

Elliptic curve points should be converted to octet strings as described in this section. Informally,
if point compression is being used, the idea is that the compressed y-coordinate is placed in the
leftmost octet of the octet string along with an indication that point compression is on, and the
x-coordinate is placed in the remainder of the octet string; otherwise if point compression is off,
the leftmost octet indicates that point compression is off, and the remainder of the octet string
contains the x-coordinate followed by the y-coordinate. Formally the conversion routine is specified
as follows:
Setup: Decide whether or not to represent points using point compression.
Input: A point P on an elliptic curve over Fq defined by the field elements a, b.
Output: An octet string M of length mlen octets where mlen = 1 if P = O, mlen = d(log2 q)/8e+1
if P 6= O and point compression is used, and mlen = 2d(log2 q)/8e + 1 if P 6= O and point
compression is not used.
Actions: Convert P to an octet string M = M0 M1 . . . Mmlen−1 as follows:
1. If P = O, output M = 0016 .
2. If P = (xP , yP ) 6= O and point compression is being used, proceed as follows:
2.1. Convert the field element xP to an octet string X of length d(log2 q)/8e octets using the
conversion routine specified in Section 2.3.5.
2.2. Derive from yP a single bit ỹP as follows (this allows the y-coordinate to be represented
compactly using a single bit):
2.2.1. If q = p is an odd prime, set ỹP = yP (mod 2).
2.2.2. If q = 2m , set ỹP = 0 if xP = 0, otherwise compute z = zm−1 xm−1 + · · · + z1 x + z0
such that z = yP x−1
P and set ỹP = z0 .
Page 10 of 138

§2 Mathematical Foundations

SEC 1 Ver. 2.0

2.3 Data Types and Conversions

2.3. Assign the value 0216 to the single octet Y if ỹP = 0, or the value 0316 if ỹP = 1.
2.4. Output M = Y k X.
3. If P = (xP , yP ) 6= O and point compression is not being used, proceed as follows:
3.1. Convert the field element xP to an octet string X of length d(log2 q)/8e octets using the
conversion routine specified in Section 2.3.5.
3.2. Convert the field element yP to an octet string Y of length d(log2 q)/8e octets using the
conversion routine specified in Section 2.3.5.
3.3. Output M = 0416 k X k Y .
2.3.4

Octet-String-to-Elliptic-Curve-Point Conversion

Octet strings should be converted to elliptic curve points as described in this section. Informally
the idea is that, if the octet string represents a compressed point, the compressed y-coordinate is
recovered from the leftmost octet, the x-coordinate is recovered from the remainder of the octet
string, and then the point compression process is reversed; otherwise the leftmost octet of the octet
string is removed, the x-coordinate is recovered from the left half of the remaining octet string,
and the y-coordinate is recovered from the right half of the remaining octet string. Formally the
conversion routine is specified as follows:
Input: An elliptic curve over Fq defined by the field elements a, b, and an octet string M which is
either the single octet 0016 , an octet string of length mlen = d(log2 q)/8e + 1, or an octet string of
length mlen = 2d(log2 q)/8e + 1.
Output: An elliptic curve point P , or “invalid”.
Actions: Convert M to an elliptic curve point P as follows:
1. If M = 0016 , output P = O.
2. If M has length d(log2 q)/8e + 1 octets, proceed as follows:
2.1. Parse M = Y k X as a single octet Y followed by d(log2 q)/8e octets X.
2.2. Convert X to a field element xP of Fq using the conversion routine specified in Section 2.3.6. Output “invalid” and stop if the routine outputs “invalid”.
2.3. If Y = 0216 , set ỹP = 0, and if Y = 0316 , set ỹP = 1. Otherwise output “invalid” and
stop.
2.4. Derive from xP and ỹP an elliptic curve point P = (xP , yP ), where:
2.4.1. If q = p is an odd prime, compute the field element α ≡ x3P + axP + b (mod p), and
compute a square root β of α modulo p. Output “invalid” and stop if there are
no square roots of α modulo p, otherwise set yP = β if β ≡ ỹP (mod 2), and set
yP = p − β if β 6≡ ỹP (mod 2).
m−1
2.4.2. If q = 2m and xP = 0, output yP = b2
in F2m .
§2 Mathematical Foundations

Page 11 of 138

2.3 Data Types and Conversions

SEC 1 Ver. 2.0

2.4.3. If q = 2m and xP 6= 0, compute the field element β = xP + a + bx−2
P in F2m , and
m−1
2
find an element z = zm−1 x
+ · · · + z1 x + z0 such that z + z = β in F2m . Output
“invalid” and stop if no such z exists, otherwise set yP = xP z in F2m if z0 = ỹP ,
and set yP = xP (z + 1) in F2m if z0 6= ỹP .
2.5. Output P = (xP , yP ).
3. If M has length 2d(log2 q)/8e + 1 octets, proceed as follows:
3.1. Parse M = W k X k Y as a single octet W followed by d(log2 q)/8e octets X followed by
d(log2 q)/8e octets Y .
3.2. Check that W = 0416 . If W 6= 0416 , output “invalid” and stop.
3.3. Convert X to a field element xP of Fq using the conversion routine specified in Section 2.3.6. Output “invalid” and stop if the routine outputs “invalid”.
3.4. Convert Y to a field element yP of Fq using the conversion routine specified in Section 2.3.6. Output “invalid” and stop if the routine outputs “invalid”.
3.5. Check that P = (xP , yP ) satisfies the defining equation of the elliptic curve.
3.6. Output P = (xP , yP ).
2.3.5

Field-Element-to-Octet-String Conversion

Field elements should be converted to octet strings as described in this section. Informally the
idea is that, if the field is Fp , convert the integer to an octet string, and if the field is F2m , view the
coefficients of the polynomial as a bit string with the highest degree term on the left and convert
the bit string to an octet string. Formally the conversion routine is specified as follows:

---

## Section 3.2.2.1: Elliptic Curve Public Key Validation Primitive

3.2.2.1

Elliptic Curve Public Key Validation Primitive

The elliptic curve public key validation primitive should be used to check that an elliptic curve
public key is valid as follows:
Input: Valid elliptic curve domain parameters T = (p, a, b, G, n, h) or (m, f (x), a, b, G, n, h), and
an elliptic curve public key Q = (xQ , yQ ) associated with T .
Output: An indication of whether the elliptic curve public key is valid or not — either “valid” or
“invalid”.
Actions: Validate the elliptic curve public key as follows:
1. Check that Q 6= O.
2. If T represents elliptic curve domain parameters over Fp , check that xQ and yQ are integers
in the interval [0, p − 1], and that:
2
yQ
≡ x3Q + axQ + b

(mod p).

3. If T represents elliptic curve domain parameters over F2m , check that xQ and yQ are binary
polynomials of degree at most m − 1, and that:
2
yQ
+ xQ yQ = x3Q + ax2Q + b in F2m .

4. Check that nQ = O.
5. If any of the checks fail, output “invalid”, otherwise output “valid”.
Page 24 of 138

§3 Cryptographic Components

SEC 1 Ver. 2.0

3.2 Elliptic Curve Key Pairs

In the routine above, Steps 1, 2, and 3 check that Q is a point on E other than the point at infinity,
and Step 4 checks that Q is a scalar multiple of G.
In Step 4, it may not be necessary to compute the point nQ. For example, if h = 1, then nQ = O
is implied by the checks in Steps 2 and 3, because this property holds for all points Q ∈ E. If
h = 2 and T represents elliptic curve domain parameters over F2m , then it suffices to check that
the trace of xQ is 1. Similar checks may be performed in other situations where h is small.
3.2.3

Partial Validation of Elliptic Curve Public Keys

Sometimes it is sufficient for an entity using an elliptic curve public key to receive an assurance
that the public key is partially valid, rather than “fully” valid — here an elliptic curve public key
Q is said to be partially valid if Q is a point on the associated elliptic curve but it is not necessarily
the case that Q = dG for some d.
The MQV key agreement scheme and the Diffie-Hellman scheme using the cofactor Diffie-Hellman
primitive are both examples of schemes designed to provide security even when entities only check
that the public keys involved are partially valid. (This feature is desirable because it means that
the schemes enjoy a computational advantage in some circumstances over schemes like the DiffieHellman scheme with the “standard” Diffie-Hellman primitive which require “fully” valid public
keys. The computational advantage stems from the fact that public key partial validation is more
efficient than public key “full” validation.)
There are four acceptable methods for an entity U to receive an assurance that an elliptic curve
public key is partially valid. At least one of the methods must be supplied, although in many cases
greater security may be obtained by carrying out more than one of the methods.
The four acceptable methods are:
1. Entity U performs partial validation of the elliptic curve public key itself using the public
key partial validation primitive described in Section 3.2.3.1.
2. Entity U generates the elliptic curve public key itself using a trusted system that in turn uses
the primitive specified in Section 3.2.1.
3. Entity U receives assurance in an authentic manner that a party trusted with respect to U ’s
use of the elliptic curve public key has performed partial validation of the public key using
the public key partial validation primitive described in Section 3.2.3.1.
4. Entity U receives assurance in an authentic manner that a party trusted with respect to U ’s
use of the elliptic curve public key generated the public key using a trusted system that in
turn uses the primitive specified in Section 3.2.1.
3.2.3.1

Elliptic Curve Public Key Partial Validation Primitive

---

## Sections 4.1.3 & 4.1.4: ECDSA Signing and Verifying Operations

4.1.3

Signing Operation

Entity U must sign messages using ECDSA using the keys and parameters established during the
setup procedure and the key deployment procedure as follows:
Input: The signing operation takes as input an octet string M which is the message to be signed.
Output: A signature S = (r, s) on M consisting of a pair of integers r and s, or “invalid”.
Actions: Generate a signature S on M as follows:
1. Select an ephemeral elliptic curve key pair (k, R) with R = (xR , yR ) associated with the
elliptic curve domain parameters T established during the setup procedure using the key pair
generation primitive specified in Section 3.2.1.
Page 44 of 138

§4 Signature Schemes

SEC 1 Ver. 2.0

4.1 Elliptic Curve Digital Signature Algorithm

2. Convert the field element xR to an integer xR using the conversion routine specified in Section 2.3.9.
3. Set r = xR mod n. If r = 0, or optionally r fails to meet other publicly verifiable criteria (see
below), return to Step 1.
4. Use the hash function selected during the setup procedure to compute the hash value:
H = Hash(M )
of length hashlen octets as specified in Section 3.5. If the hash function outputs “invalid”,
output “invalid” and stop.
5. Derive an integer e from H as follows:
5.1. Convert the octet string H to a bit string H using the conversion routine specified in
Section 2.3.2.
5.2. Set E = H if dlog2 ne ≥ 8(hashlen), and set E equal to the leftmost dlog2 ne bits of H
if dlog2 ne < 8(hashlen).
5.3. Convert the bit string E to an octet string E using the conversion routine specified in
Section 2.3.1.
5.4. Convert the octet string E to an integer e using the conversion routine specified in
Section 2.3.8.
6. Compute:
s = k −1 (e + rdU ) mod n.
If s = 0, return to Step 1.
7. Output S = (r, s). Optionally, output additional information needed to recover R efficiently
from r (see below).
The signer may replace (r, s) with (r, −s mod n), because this is an equivalent signature.
The publicly verifiable criteria that r may be conditioned to satisfy may include that xR is uniquely
recoverable from r in that only one of the integers xR = r + jn for j ∈ {0, 1, 2 . . . , h} represents a
valid x-coordinate of a multiple of G. For the recommended curves [SEC 2] with h = 1 and h = 2,
the number of valid candidate x-coordinates is usually one, so this is a vacuous check.
The additional information needed to compute R can consist of the point R itself, in either compressed or uncompressed form. However, since r provides considerable information about xR , it
is often sufficient to provide no extra information to determine xR . At worst, log2 (h + 1) bits are
needed to find xR from r. In any case, information needed to recover yR can take the form of single
bit, or the full value of yR depending on whether compactness or speed is preferred.
§4 Signature Schemes

Page 45 of 138

4.1 Elliptic Curve Digital Signature Algorithm
4.1.4

SEC 1 Ver. 2.0

Verifying Operation

Entity V must verify signed messages from entity U using ECDSA using the keys and parameters
established during the setup procedure and the key deployment procedure as follows:
Input: The verifying operation takes as input:
1. An octet string M which is the message.
2. Entity U ’s purported signature S = (r, s) on M .
3. Optional: extra information to recover R efficiently from r (see below).
Output: An indication of whether the purported signature on M is valid or not — either “valid”
or “invalid”.
Actions: Verify the purported signature S on M as follows:
1. If r and s are not both integers in the interval [1, n − 1], output “invalid” and stop.
2. Use the hash function established during the setup procedure to compute the hash value:
H = Hash(M )
of length hashlen octets as specified in Section 3.5. If the hash function outputs “invalid”,
output “invalid” and stop.
3. Derive an integer e from H as follows:
3.1. Convert the octet string H to a bit string H using the conversion routine specified in
Section 2.3.2.
3.2. Set E = H if dlog2 ne ≥ 8(hashlen), and set E equal to the leftmost dlog2 ne bits of H
if dlog2 ne < 8(hashlen).
3.3. Convert the bit string E to an octet string E using the conversion routine specified in
Section 2.3.1.
3.4. Convert the octet string E to an integer e using the conversion routine specified in
Section 2.3.8.
4. Compute:
u1 = es−1 mod n

and

u2 = rs−1 mod n.

5. Compute:
R = (xR , yR ) = u1 G + u2 QU .
If R = O, output “invalid” and stop.
6. Convert the field element xR to an integer xR using the conversion routine specified in Section 2.3.9.
Page 46 of 138

§4 Signature Schemes

SEC 1 Ver. 2.0

4.1 Elliptic Curve Digital Signature Algorithm

7. Set v = xR mod n.
8. Compare v and r — if v = r, output “valid”, and if v 6= r, output “invalid”.
The optional input of extra information used to recover R efficiently from r is not used in the actions
above. Nevertheless, it may be used in an equivalent sequence of actions to achieve more efficient
verification. For example, if one recovers R from r, then one may verify that sR = eG + rQU . More
generally, one may choose some integer t, and verify that tsR = teG + trQU√. A t can be chosen so
that both the integers (ts mod n) and (tr mod n) have size approximately n, which can be used
to make the verification operation faster.
4.1.5

Alternative Verifying Operation

A signer U may verify U ’s own signatures more efficiently with the following operation, which uses
U ’s own private key.
A situation where this could be useful is when a CA verifies its own certificates.
All verification steps are the same, except that in Step 5, the verifier instead computes
R = (xR , yR ) = (u1 + u2 d)G
The benefits of this are that the verifier needs just a single scalar multiplication, and pre-computed
multiples of G can accelerate this computation.
4.1.6

Public Key Recovery Operation

Given an ECDSA signature (r, s) and EC domain parameters, it is generally possible to determine
the public key Q, at least to within a small number of choices.
This is useful for generating self-signed signatures.
This is also useful in bandwidth constrained environments, when transmission of public keys cannot
be afforded. Entity U could send a signature to entity V , who recovers QU . Entity V can look
up the public key in some certificate or directory, and if it matches then the signature can be
accepted. Alternatively, entity U may transmit the signature together with the certificate except
that the public key is omitted from the certificate. For example, in long certificate chains signed
with ECDSA, bandwidth can be saved by omission of the public keys.
Potentially, several candidate public keys can be recovered from a signature. At a small cost, the
signer can generate the ECDSA signature in such a way that only one of the candidate public keys
is viable, and such that the verifier has a very small additional cost of determining which is the
correct public key.
Input: The public key recovery operations takes as input:
1. Elliptic curve domain parameters T = (p, a, b, G, n, h) or T = (m, f (x), a, b, G, n, h) at the
desired security level.
§4 Signature Schemes
