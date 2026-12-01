---
source_id: SRC-06
title: "NIST FIPS 186-5 — Digital Signature Standard (DSS), Section 6: ECDSA"
authors: "National Institute of Standards and Technology (NIST)"
url: "https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.186-5.pdf"
captured_at: "2026-12-01"
fetched_via: "curl -sL + pdftotext (Section 6 lines 1611–1925)"
---

## Section 6: The Elliptic Curve Digital Signature Algorithm (ECDSA)

if the elliptic curve was generated from the seed in a verifiable fashion.
6.1.1 Domain Parameter Generation
This standard specifies four ranges for the bit length of n (see Table 1).

20

FIPS 186-5

DIGITAL SIGNATURE STANDARD (DSS)

Table 1: ECDSA Security Parameters
Bit length of n
( i.e. len(n) )

Comparable Security
Strength

224 - 255

approximately len(n)/2;
at least 112 bits

256 - 383

approximately len(n)/2;
at least 128 bits

384 - 511

approximately len(n)/2;
at least 192 bits

≥ 512

approximately len(n)/2;
at least 256 bits

ECDSA and deterministic ECDSA are defined for two arithmetic fields: the finite field GF(p)
and the finite field GF(2𝑚𝑚 ). For the field GF(p), p is required to be an odd prime.

NIST-recommended curves for ECDSA are provided in SP 800-186, Recommendations for
Discrete Logarithm-Based Cryptography: Elliptic Curve Domain Parameters.

It is recommended that the security strength associated with the bit length of n and the security
strength of the hash function be the same unless an agreement has been made between
participating entities to use a stronger hash function. A hash function that provides a lower
security strength than is associated with the bit length of n shall not be used. If the length of the
output of the hash function is greater than the bit length of n, then the leftmost len(n) bits of the
hash function output block shall be used in any calculation using the hash function output during
the generation or verification of a digital signature.
Normally, a CA should use a bit length of n whose assessed security strength is equal to or
greater than the assessed security strength associated with the bit length of n used by its
subscribers. For example, if its subscribers are using 256-bit moduli (assessed to have a security
strength of 128 bits), then a CA should use a modulus n whose bit length is equal to or greater
than 256 bits (therefore having an assessed security strength equal to or greater than 128 bits). SP
800-57, Parts 1 and 3 [12, 15], provide additional information about the comparable security
strength guidance.
6.1.2 Domain Parameter Management
Each key pair shall be correctly associated with one specific set of domain parameters (e.g., by a
public key certificate that identifies the domain parameters associated with the public key). The
domain parameters shall be protected from unauthorized modification until the set is deactivated
(if and when the set is no longer needed). The same domain parameters may be used for more
than one purpose (e.g., the same domain parameters may be used for both digital signatures and
key establishment). However, using different domain parameters reduces the risk that key pairs
generated for one purpose could be accidentally used for another purpose.
21

FIPS 186-5

6.2

DIGITAL SIGNATURE STANDARD (DSS)

Private/Public Keys

An ECDSA or deterministic ECDSA key pair consists of a private key d and a public key Q,
which are associated with a specific set of domain parameters (i.e., d, Q, and the domain
parameters are mathematically related to each other). The private key is normally used for a
period of time (i.e., the cryptoperiod); the public key may continue to be used as long as digital
signatures that have been generated using the associated private key need to be verified (i.e., the
public key may continue to be used beyond the cryptoperiod of the associated private key). See
SP 800-57, Part 1, for further guidance.
(Deterministic) ECDSA keys shall only be used for the generation and verification of
(deterministic) ECDSA digital signatures.
6.2.1 Key Pair Generation
A digital signature key pair d and Q is generated for a set of domain parameters (q, FR, h, n,
Type, a, b, G, {domain_parameter_seed}). Methods for the generation of d and Q are provided
in Appendix A.2.
6.2.2 Key Pair Management
The secure use of digital signatures depends on the management of an entity’s digital signature
key pair as specified in Section 5.2. Moreover, there are three additional requirements that
pertain to ECDSA:
1. The validity of the domain parameters shall be assured prior to the generation of the key
pair or the verification and validation of a digital signature (see Section 3).
2. Each key pair shall be associated with the domain parameters under which the key pair
was generated.
3. A key pair shall only be used to generate and verify signatures using the domain
parameters associated with that key pair.
6.3

ECDSA Per-Message Secret Number Generation

A new secret random number k, 0 < 𝑘𝑘 < 𝑛𝑛, shall be generated prior to the generation of each
digital signature for use during the signature generation process. This secret number shall be
protected from unauthorized disclosure and modification. The secret number k may be generated
either randomly (see Section 6.3.1) or in a deterministic way (see Section 6.3.2).
The value k -1 = k -1 mod n is the multiplicative inverse of k with respect to multiplication modulo
n (i.e., 0 < k -1 < n and 1 ≡ (k -1 k) mod n). This inverse is required for the signature generation
process. A technique is provided in Appendix B.1 for deriving k -1 mod n from k.
For (non-deterministic) ECDSA, both k and k -1 may be pre-computed since knowledge of the
message to be signed is not required for the computations. When k and k -1 are pre-computed,
their confidentiality and integrity shall be protected in the same manner as the private key.
6.3.1 Generation of Per-Message Secret Number for ECDSA
Methods for randomly generating the per-message secret number are provided in Appendices
22

FIPS 186-5

DIGITAL SIGNATURE STANDARD (DSS)

A.3.1 and A.3.2.
6.3.2 Generation of the Per-Message Secret Number for Deterministic ECDSA
Deterministic ECDSA is a variant of ECDSA where the per-message secret number is a function
of the message that is signed and the private key, thereby resulting in a deterministic mapping of
messages to signatures. This protects against attacks arising from generating signatures with
insufficient randomness in the per-message secret number that would reveal a private key.
Deterministic ECDSA may be desirable for devices that do not have a good source of quality
random numbers for generating the per-message secret number.
The method for deterministically generating the per-messsage secret number is provided in
Appendix A.3.3
6.4

ECDSA Digital Signature Generation and Verification

An ECDSA or deterministic ECDSA digital signature (r, s) shall be generated as specified in
Section 6.4.1 using:
1. Domain parameters that are generated in accordance with Section 6.1.1,
2. A private key that is generated as specified in Section 6.2.1,
3. A per-message secret number that is generated as specified in Section 6.3,
4. An approved hash function or XOF (extendable-output function) as discussed below,
and
5. An approved random bit generator (not needed for deterministic ECDSA).
A digital signature shall be verified as specified in Section 6.4.2 using the same domain
parameters and hash function that were used during signature generation.
An approved hash function or an XOF shall be used during the generation of digital signatures.
Approved XOFs are SHAKE128 and SHAKE256, which are specified in FIPS 202. When
SHAKE128 or SHAKE256 is used as an XOF in Sections 6.4.1 and 6.4.2 below, its output
length shall be 256 or 512 bits, respectively.
The security strength associated with the ECDSA digital signature process is no greater than the
minimum of the security strength associated with the bit length of n and the security strength of
the hash function (or XOF) that is employed. Both the security strength of the hash function (or
XOF) used and the security strength associated with the bit length of n shall meet or exceed the
security strength required for the digital signature process. The security strengths for the ranges
of the bit lengths of n and for each hash function are provided in Table 3 of SP 800-57, Part 1.
The security strengths for collision resistance for XOFs is provided in FIPS 202.
The security strength associated with the bit length of n and the security strength of the hash
function (or XOF) should be the same unless an agreement has been made between participating
entities to use a stronger hash function. When the length of the output of the hash function (or
XOF) is greater than the bit length of n, then the leftmost n bits of the hash function (or XOF)
output block shall be used in any calculation using the hash function (or XOF) output during the
generation or verification of a digital signature. A hash function (or XOF) that provides a lower
23

FIPS 186-5

DIGITAL SIGNATURE STANDARD (DSS)

security strength than the security strength associated with the bit length of n ordinarily should
not be used since this would reduce the security strength of the digital signature process to a
level no greater than that provided by the hash function (or XOF).
6.4.1 ECDSA Signature Generation Algorithm
Inputs:
1. Bit string M to be signed
2. Private key d in the interval [1, n−1] and domain parameters D
3. Approved hash function or XOF with output length of hashlen bits and a security design
strength that is the same as or greater than the security strength of the key pair
Output:

A pair of integers (r, s), each in the interval [1, n−1]

Process:
1. Compute H = Hash(M) using the established hash function or XOF where the bit string H
has hashlen bits.
2. Derive the integer e from H as follows:
a. If len(n) ≥ hashlen, set E = H. Otherwise, set E equal to the leftmost log2(n) bits of
H.
b. Convert the bit string E to the integer e as specified in Appendix B.2.1.
3. Generate a per-message secret number k, 0 < 𝑘𝑘 < 𝑛𝑛, for domain parameters D following
one of the procedures in Section 6.3.
4. Compute k -1 mod n using the routine in Appendix B.1.
5. Compute the elliptic curve point R = [k]G.
6. Set 𝑥𝑥𝑅𝑅 to the x-coordinate of the affine representation of the point R = (𝑥𝑥𝑅𝑅 , 𝑦𝑦𝑅𝑅 ).

7. Convert the field element 𝑥𝑥𝑅𝑅 to the integer 𝑟𝑟1 , using the conversion routine in NIST SP
800-186, Appendix F.1.

8. Set r = 𝑟𝑟1 mod n.

9. Compute s = 𝑘𝑘 −1 ⋅ (e + r ⋅ d) mod n.

10. Securely destroy k and 𝑘𝑘 −1 .

11. If r = 0 or if s = 0, and k was generated deterministically (using the procedure in 6.3.2),
then output failure. Otherwise, if r = 0 or if s = 0, then go to Step 3.
12. Output (r, s).
A value k shall be generated at each invocation of the signature generation algorithm. The
private key d and the per-message secret numbers k and 𝑘𝑘 −1 shall be protected from
unauthorized disclosure and modification. The per-message secret numbers k and 𝑘𝑘 −1 may be
pre-computed if k is randomly generated. If these numbers are pre-computed, their
confidentiality and integrity shall be protected in the same manner as the private key.
24

FIPS 186-5

DIGITAL SIGNATURE STANDARD (DSS)

Note that in the case of deterministic ECDSA, if r = 0 or s = 0, then generating a new permessage secret k will again lead to the same values for r and s. Statistically, this is extremely
unlikely to happen. However, should it occur, the signature generation algorithm aborts and
outputs failure.
6.4.2 ECDSA Signature Verification Algorithm
Inputs:
1. Message M
2. A pair of integers (r, s)
3. Purported signature verification key Q and domain parameters D
Output:

Accept or reject the signature over M as originating from the owner of public key Q.

Process:
From Section 6.2.2, the validity of the domain parameters shall be assured prior to the
verification and validation of a digital signature. The validity of the public key Q should also be
checked (see Appendix D.1 of SP 800-186 [5]).
1. Verify that both r and s are integers in the interval [1, n − 1]. Output “reject” if
verification fails.
2. Compute H = Hash(M) using the established hash function or XOF where the bit string H
has hashlen bits.
3. Derive the integer e from H as follows:
a. If log 2 (𝑛𝑛) ≥ hashlen, set E = H. Otherwise, set E equal to the leftmost
log 2 (𝑛𝑛) bits of H.

a. Convert the bit string E to the integer e as specified in Appendix B.2.1.
4. Compute s−1 mod n using the routine in Appendix B.1.
5. Compute u = e ⋅ s -1 mod n and v = r ⋅ s -1 mod n.

6. Compute R1 = [u]G + [v]Q. Output “reject” if R1 is the identity element (the point at
infinity).
7. Set xR to the x-coordinate of the affine representation of R1 = (𝑥𝑥𝑅𝑅 , 𝑦𝑦𝑅𝑅 ).

8. Convert the field element 𝑥𝑥𝑅𝑅 to the integer 𝑟𝑟1 , using the conversion routine in SP 800186, Appendix F.1.

6.5

9. Verify that r = 𝑟𝑟1 mod n. Output “reject” if verification fails; output “accept” otherwise.
Assurances

The intended signatory shall have assurances as specified in Section 3.1. Prior to accepting a
signature as valid, the verifier shall have assurances as specified in Section 3.3.

25

FIPS 186-5

7.

DIGITAL SIGNATURE STANDARD (DSS)

The Edwards-Curve Digital Signature Algorithm (EdDSA)

The Edwards-curve Digital Signature Algorithm (EdDSA) is a digital signature scheme using a
variant of a Schnorr signature based on twisted Edwards curves. See SP 800-186 for details on
curves approved for use with EdDSA.
Prehash EdDSA (HashEdDSA) is a version of EdDSA where the EdDSA signature is generated
on the hash of the message rather than the message itself. Prehash EdDSA is described in Section
7.8.
7.1

EdDSA Parameters

IETF RFC 8032 [6] describes the elliptic curve Edwards-curve Digital Signature Algorithm
(EdDSA) and specifies parameters for the edwards25519 and edwards448 curves 8. It also
specifies the prehash version HashEdDSA. EdDSA signatures are deterministic; a unique value
computed from the hash of the private key and the message is used in the signature generation
process. This process protects against attacks arising from generating signatures with insufficient
randomness for the per-message secret number.
Care must be taken to protect implementations against attacks, such as side-channel attacks and
fault attacks [17, 18, 19, 20, 21, 22]. A cryptographic device may leak critical information with
side-channel analysis or attacks that allow internal data or keying material to be extracted
without breaking the cryptographic primitives. It is also important to verify the correctness of
group arithmetic computations for ECC implementations. These types of attacks are of particular
concern for hardware implementations of deterministic signature schemes, as well as in
embedded or IoT devices and smartcards.
The security of the EdDSA signature scheme relies on the choices of domain parameters. The
domain parameters for EdDSA include G as a base point of prime order on the curve (i.e., G =
(𝑥𝑥𝐺𝐺 , 𝑦𝑦𝐺𝐺 )), n as the order of the point G, d as the private key, Q as the public key, an integer b,
and an integer c (c is 3 for Ed25519 and 2 for Ed448). Note that secret scalars for EdDSA are
multiples of 2c. Additionally, H is a cryptographic hash function or XOF (extendable-output
function) used during signature generation. H shall be one of the following, depending on which
curve is used (per IETF RFC 8032):
•
•

For Ed25519, SHA-512 shall be used.
For Ed448, SHAKE256 (as specified in FIPS 202) shall be used.

It is noted that Ed25519 is intended to provide approximately 128-bits of security, and Ed448 is
intended to provide approximately 224-bits of security. Future Special Publications may allow
other parameter sets or specify a randomized version of EdDSA.
7.2
