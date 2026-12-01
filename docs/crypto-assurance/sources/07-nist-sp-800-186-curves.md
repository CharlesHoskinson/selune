---
source_id: SRC-07
title: "NIST SP 800-186 — Recommendations for Discrete Logarithm-based Cryptography: Elliptic Curve Domain Parameters"
authors: "National Institute of Standards and Technology (NIST)"
url: "https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-186.pdf"
captured_at: "2026-12-01"
fetched_via: "curl -sL + pdftotext (Section 3.2.1.3 P-256 & Appendix D Validation Routines)"
---

## Section 3.2.1.3: P-256 Domain Parameters

(=0x5b056c7e 11dd68f4 0469ee7f 3c7a7d74 f7d12111 6506d031 218291fb)
3.2.1.3.

P-256

The elliptic curve P-256 is a Weierstrass curve Wa,b defined over the prime field GF(p) that has
order h⋅n, where h = 1, and n is a prime number. The quadratic twist of this curve has order h1⋅n1,
where h1 = 3 × 5 × 13 × 179, and 𝑛𝑛1 is a prime number. This curve has domain parameters D =
(p, h, n, Type, a, b, G, {Seed, c}), where the Type is “Weierstrass curve,” and the other
parameters are defined as follows:
p:

2256 − 2224 + 2192 + 296 − 1
= 115792089210356248762697446949407573530\

1 For the quadratic twist of P-224, the value of n is the 117-bit number 177594041488131583478651368420021457. This value
1
is significantly smaller than the order n of the basepoint G of P-224. As a result, it is essential to verify domain parameter validity
to ensure that users are performing operations on P-224 and not on its quadratic twist.

10

NIST SP 800-186
February 2023

h:
n:

tr:
a:

b:

Gx:

Gy:

Discrete Logarithm-based Cryptography:
Elliptic Curve Domain Parameters

086143415290314195533631308867097853951
(=0xffffffff 00000001 00000000 00000000 00000000 ffffffff ffffffff
ffffffff )

1
115792089210356248762697446949407573529\
996955224135760342422259061068512044369
(=0xffffffff 00000000 ffffffff ffffffff bce6faad a7179e84 f3b9cac2
fc632551)
89188191154553853111372247798585809583
(=(p+1) − h⋅ n = 0x43190553 58e8617b 0c46353d 039cdaaf)
−3
= 115792089210356248762697446949407573530\
086143415290314195533631308867097853948
(=0xffffffff 00000001 00000000 00000000 00000000 ffffffff ffffffff
fffffffc)
41058363725152142129326129780047268409\
114441015993725554835256314039467401291
(=0x5ac635d8 aa3a93e7 b3ebbd55 769886bc 651d06b0 cc53b0f6 3bce3c3e
27d2604b)
48439561293906451759052585252797914202\
762949526041747995844080717082404635286
(=0x6b17d1f2 e12c4247 f8bce6e5 63a440f2 77037d81 2deb33a0 f4a13945
d898c296)
36134250956749795798585127919587881956\
611106672985015071877198253568414405109
(=0x4fe342e2 fe1a7f9b 8ee7eb4a 7c0f9e16 2bce3357 6b315ece cbb64068
37bf51f5)

Seed: 0xc49d3608 86e70493 6a6678e1 139d26b7 819f7e90
c:
57436011470200155964173534038266061871\
440426244159038175955947309464595790349
(=0x7efba166 2985be94 03cb055c 75d4f7e0 ce8d84a9 c5114abc af317768
0104fa0d)
3.2.1.4.

P-384

---

## Appendix D: Elliptic Curve Routines (Point Validation & Representation)

Appendix D. Elliptic Curve Routines
D.1.

Public Key Validation

D.1.1. Non-binary Curves in Short-Weierstrass Form
D.1.1.1.

Partial Public Key Validation

Inputs:
1. Weierstrass curve Wa,b defined over the prime field GF(p)
2. Point Q
Output: ACCEPT or REJECT Q as an affine point on Wa,b.
Process:
1. If Q is the point at infinity ∅, output REJECT.
2. Let Q = (x, y). Verify that x and y are integers in the interval [0, p−1]. Output REJECT if
verification fails.
3. Verify that (x, y) is a point on Wa,b by checking that (x, y) satisfies the defining equation
y2 = x3 + a x + b, where computations are carried out in GF(p). Output REJECT if
verification fails.
4. Otherwise, output ACCEPT.
D.1.1.2.

Full Public Key Validation

Inputs:
1. Weierstrass curve Wa,b defined over the prime field GF(p)
2. Point Q
Output: ACCEPT or REJECT Q as a point on Wa,b of order n.
Process:
1. Perform partial public key validation on Q using the procedure of Appendix D.1.1.1.
Output REJECT if this procedure outputs REJECT.
2. Verify that n Q = ∅. Output REJECT if verification fails.
3. Otherwise, output ACCEPT.
D.1.2. Montgomery Curves
D.1.2.1.

Partial Public Key Validation

Inputs:
1. Montgomery curve MA,B defined over the prime field GF(p)
42

NIST SP 800-186
February 2023

Discrete Logarithm-based Cryptography:
Elliptic Curve Domain Parameters

2. Point Q
Output: ACCEPT or REJECT Q as an affine point on MA,B.
Process:
1. If Q is the point at infinity ∅, output REJECT.
2. Let Q = (u, v). Verify that both u and v are integers in the interval [0, p−1]. Output
REJECT if verification fails.
3. Verify that (u, v) is a point on MA,B by checking that (u, v) satisfies the defining equation
Bv2 = u (u2 + A u + 1), where computations are carried out in GF(p). Output REJECT if
verification fails.
4. Otherwise, output ACCEPT.
D.1.2.2.

Full Public Key Validation

Inputs:
1. Montgomery curve MA,B defined over the prime field GF(p)
2. Point Q
Output: ACCEPT or REJECT Q as a point on MA,B of order n.
Process:
1. Perform partial public key validation on Q using the procedure of Appendix D.1.2.1.
Output REJECT if this procedure outputs REJECT.
2. Verify that n Q = ∅. Output REJECT if verification fails.
3. Otherwise, output ACCEPT.
D.1.3. Twisted Edwards Curves
D.1.3.1.

Partial Public Key Validation

Inputs:
1. Edwards curve Ea,d defined over the prime field GF(p)
2. Point Q
Output: ACCEPT or REJECT Q as an affine point on Ea,d.
Process:
1. Verify that both x and y are integers in the interval [0, p−1]. Output REJECT if
verification fails.
2. Let Q = (x, y). Verify that (x, y) is a point on Ea,d by checking that (x, y) satisfies the
defining equation a x2 + y2 = 1+ d x2 y2, where computations are carried out in GF(p).
Output REJECT if verification fails.
43

NIST SP 800-186
February 2023

Discrete Logarithm-based Cryptography:
Elliptic Curve Domain Parameters

3. Otherwise, output ACCEPT.
D.1.3.2.

Full Public Key Validation

Inputs:
1. Edwards curve Ea,d defined over the prime field GF(p)
2. Point Q
Output: ACCEPT or REJECT Q as a point on Ea,d of order n.
Process:
1. Perform partial public key validation on Q using the procedure of Appendix D.1.3.1.
Output REJECT if this procedure outputs REJECT.
2. If Q = (0,1), output REJECT.
3. Verify that n Q = (0,1). Output REJECT if verification fails.
4. Otherwise, output ACCEPT.
D.1.4. Binary Curves in Short-Weierstrass Form
D.1.4.1.

Partial Public Key Validation

Inputs:
1. Weierstrass curve Ba,b defined over the binary field GF(2m)
2. Point Q
Output: ACCEPT or REJECT Q as an affine point on Ba,b.
Process:
1. If Q is the point at infinity ∅, output REJECT.
2. Let Q = (x, y). Verify that both x and y are binary polynomials in GF(2m) according to the
field representation indicated by the parameter FR. Output REJECT if verification fails.
3. Verify that (x, y) is a point on the Ba,b by checking that (x, y) satisfies the defining
equation y2 + x y = x3 + a x2 + b, where computations are carried out in GF(2m) according
to the field representation indicated by the parameter FR. Output REJECT if verification
fails.
4. Otherwise, output ACCEPT.
D.1.4.2.

Full Public Key Validation

Inputs:
1. Weierstrass curve Ba,b defined over the binary field GF(2m)
2. Point Q

44

NIST SP 800-186
February 2023

Discrete Logarithm-based Cryptography:
Elliptic Curve Domain Parameters

Output: ACCEPT or REJECT Q as a point on Ba,b of order n.
Process:
1. Perform partial public key validation on Q using the procedure of Appendix D.1.4.1.
Output REJECT if this procedure outputs REJECT.
2. Verify that n Q = ∅. Output REJECT if verification fails.
3. Otherwise, output ACCEPT.
D.2.

Point Compression

Point compression allows for a shorter representation of elliptic curve points in affine
coordinates by exploiting algebraic relationships between the coordinate values based on the
defining equation of the curve in question. Point compression followed by its inverse “point
decompression” is the identity map.
D.2.1. Prime Curves in Short-Weierstrass Form
Point compression for non-binary curves in short-Weierstrass form is defined as follows:
Inputs:
1. Weierstrass curve Wa,b defined over the prime field GF(p)
2. Point P on Wa,b
Output: Compressed point P
Process:
1. If P is the point at infinity ∅, set P = P.
2. If P = (x, y), set P = (x, y), where y = y mod 2.
3. Output P.
Point decompression of an object P with respect to this Weierstrass curve is defined as follows:
Inputs:
1. Object P
2. Weierstrass curve Wa,b defined over the prime field GF(p)
Output: Point P on Wa,b or INVALID
Process:
1. If P is the point at infinity ∅, output P = P.
2. If P is the ordered pair (x, t), where x is an element of GF(p), and t is an element of {0,
1}:
2.1 Compute w = x3 + a x + b.

45

NIST SP 800-186
February 2023

Discrete Logarithm-based Cryptography:
Elliptic Curve Domain Parameters

2.2 Compute a square root y of w in GF(p) using the procedure of Appendix E.3. Output
INVALID if that procedure outputs INVALID.
2.3 If y = 0 and t = 1, output INVALID.
2.4 If t ≠ y mod 2, set y = p−y.
2.5 Output P = (x, y).
3. Output INVALID.
D.2.2. Binary Curves in Short-Weierstrass Form
Point compression for binary curves in short-Weierstrass form is defined as follows:
Inputs:
1. Weierstrass curve Ba,b defined over the binary field GF(2m)
2. Point P on Ba,b
Output: Compressed point P
Process:
1. If P is the point at infinity ∅, set P = P.
2. If P = (x, y) and x=0, set P = (x, y), where y = 0.
3. If P = (x, y) and x ≠ 0:
3.1 Compute 𝑎𝑎 = y/x, where 𝑎𝑎 = 𝑎𝑎0 + 𝑎𝑎1 𝑧𝑧 + ⋯ + 𝑎𝑎𝑚𝑚−1 𝑧𝑧 𝑚𝑚−1 .
3.2 Set P = (x, y), where y = 𝑎𝑎0 .
4. Output P.

Consequently, for each affine point P = (x, y) on the Weierstrass curve Ba,b, the compressed
point P is an ordered pair (x, t), where x is an element of GF(2m), and t is an element of GF(2).
Point decompression of an object P with respect to this Weierstrass curve is defined as follows:
Inputs:
1. Object P
