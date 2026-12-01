---
source_id: SRC-03
title: "Google / C2SP Project Wycheproof — ECDSA, ECDH, Encoding Formats & Vulnerability Catalog"
authors: "Daniel Bleichenbacher, Thai Duong, Filippo Valsorda & C2SP Contributors"
urls:
  - "https://github.com/C2SP/wycheproof/blob/main/README.md"
  - "https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md"
  - "https://github.com/C2SP/wycheproof/blob/main/doc/ecdh.md"
  - "https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md"
  - "https://github.com/C2SP/wycheproof/blob/main/doc/formats.md"
captured_at: "2026-12-01"
fetched_via: "gh api repos/C2SP/wycheproof/contents/..."
---

## Project Wycheproof Overview

Source: `https://github.com/C2SP/wycheproof/blob/main/README.md`

# Project Wycheproof

Project Wycheproof is a [community managed](https://github.com/C2SP) repository
of test vectors that can be used by cryptography library developers to test
against known attacks, specification inconsistencies, and other various
implementation bugs.

Test vectors are maintained as JSON test vector data, with accompanying
[JSON schema](https://json-schema.org/docs) files that document the structure
of the test vector data.

## Getting started

1. Clone this repository. You may also want to integrate Wycheproof as a Git
   submodule or otherwise set up automation to keep track of changes over time.
2. Write (_or generate from the JSON schema files_) code to load the vector data
   as appropriate for your implementation language/project.
3. For each algorithm of interest, identify the inputs to your cryptography
   APIs, and the produced outputs, mapping back to what the test vectors
   provide.
4. Iterate through applicable test vectors, ensuring that the results
   produced by your API when given the relevant input data matches the test
   vector expected results.
5. For best results, integrate this process into your continuous integration
   (CI) process so tests are run for all new contributions/changes.

You may find it helpful to examine how other projects like
[pyca/cryptography](https://github.com/pyca/cryptography) have
[integrated Wycheproof's test vectors](https://github.com/pyca/cryptography/tree/ec689a96c98037fc9929e830f551a85cac3973d3/tests/wycheproof).

## Coverage

Project Wycheproof has test vectors for the most popular crypto algorithms,
including

- AEGIS
- AES-EAX
- AES-FF1
- AES-GCM
- AES-SIV
- ARIA
- ASCON v1.2 AEAD (Ascon-128, Ascon-128a, Ascon-80pq; pre-standardization)
- NIST SP 800-232 Ascon-AEAD128
- Camellia
- ChaCha20 and XChaCha20 counter boundaries
- ChaCha20-Poly1305
- [Chunked encryption (Cobblestone)](doc/c2sp_chunked_encryption.md)
- XChaCha20-Poly1305
- XChaCha20-Poly1305 Secretstream counter and rekey boundaries
- [DH](doc/dh.md)
- DHIES
- [DSA](doc/dsa.md)
- [ECDH](doc/ecdh.md)
- ECDSA
- EdDSA, including Ed25519 small- and mixed-order public keys
- Ed25519-to-X25519 public-key conversion
- ECIES
- HKDF
- [HPKE](doc/hpke.md)
- HMAC
- KMAC
- MORUS
- PBKDF2
- Ristretto255 scalar inversion
- [RSA](doc/rsa.md)
- SEED
- SipHash
- SM4
- VMAC
- X25519, X448
- BLS-12-381
- ML-KEM (CRYSTALS-Kyber)
- [ML-DSA (CRYSTALS-Dilithium)](doc/mldsa.md)

The test vectors detect whether a library is vulnerable to many attacks,
including

*   Invalid curve attacks
*   Biased nonces in digital signature schemes
*   Of course, all Bleichenbacher’s attacks
*   And many more -- we have over 80 test cases

We welcome contribution of new test vector data, and algorithms.

## Contributing

If you want to contribute, please read [CONTRIBUTING](CONTRIBUTING.md) and send
us pull requests. You can also report bugs or request new tests as
[GitHub issues](https://github.com/C2SP/wycheproof/issues/new).

## Development Priorities

We're in the process of revitalizing development and maintenance of Project
Wycheproof as a C2SP project with a renewed focus on the test vector data.

Our immediate priority is adding additional algorithm and test case coverage to
the test vector data.

## FAQ

### Why is the project called "Wycheproof"?

Project Wycheproof is named after
[Mount Wycheproof](https://en.wikipedia.org/wiki/Mount_Wycheproof), the smallest
mountain in the world. The main motivation for the project at the time of its
creation was to have a goal that is achievable. The smaller the mountain the
more likely it is to be able to climb it.

### What downstream projects use Wycheproof testvectors?

Wycheproof test vectors are used in some form by a number of important
cryptography projects and libraries. In alphabetical order, these include:

* [aws-lc](https://github.com/aws/aws-lc)
* [bc-rust](https://github.com/bcgit/bc-rust)
* [BoringSSL](https://boringssl.googlesource.com/boringssl/)
* [Botan](https://botan.randombit.net/)
* [FreeHSM](https://github.com/afchine1337/freehsm)
* [Go cryptography](https://golang.org)
* [Graviola](https://github.com/ctz/graviola)
* [leancrypto](https://github.com/smuellerDD/leancrypto)
* [liboqs](https://github.com/open-quantum-safe/liboqs)
* [LibreSSL](https://github.com/libressl/portable)
* [NSS](https://firefox-source-docs.mozilla.org/security/nss/index.html)
* [Odin](https://github.com/odin-lang/odin)
* [OpenSSL](https://openssl.org/)
* [OpenTitan](https://github.com/lowRISC/opentitan)
* [pyca/cryptography](https://cryptography.io/en/latest/)
* [PyCryptdome](https://www.pycryptodome.org/)
* [RustCrypto](https://github.com/RustCrypto/)
* [swift-crypto](https://github.com/apple/swift-crypto)
* [Tink](https://developers.google.com/tink)
* [wolfSSL](https://github.com/wolfSSL/wolfssl)
* [Zig](https://github.com/ziglang/zig)

If your project uses test vectors from Wycheproof, feel free to open a PR
to add it to the list above!

### Has Wycheproof testing found notable bugs?

See [doc/bugs.md](doc/bugs.md) for some notable historic bugs found using
Wycheproof's test harnesses, or test vector data.

### Where is the `testvectors/` directory?

We recently combined the `testvectors/` and `testvectors_v1/` directories into
a single unified directory with one consistent approach to schemas.

Users requiring the original ("v0") test vector data can clone this repo from
the [`wycheproof-v0-vectors`] tag, but are encouraged to consider updating to
use `testvectors_v1/` to benefit from future updates. If there are features/test
coverage from `testvectors/` missing from `testvectors_v1/`, or there's another
issue blocking your update please open an issue describing your needs.

[`wycheproof-v0-vectors`]: https://github.com/C2SP/wycheproof/releases/tag/wycheproof-v0-vectors

### Is there additional documentation about test vectors?

Some legacy documentation for [files](doc/files.md), [formats](doc/formats.md)
and [types](doc/types.md) are available, but not necessarily in-sync with the
current test vector state.

In general, prefer referencing the [schema files](schemas) since these are tested
[in CI](https://github.com/cpu/wycheproof/actions/workflows/vectorlint.yml) to
ensure vector file contents match their advertised schema.

### Where is the test harness code?

Historically Wycheproof also included test harnesses (e.g. for Java and
Javascript cryptography implementations) that tested a variety of attacks
directly against implementations. Since transitioning to community support
these harnesses have [been removed][harness-rm] (but still exist in `git`
history for interested parties at [cd27d64]). Our current focus is on
implementation-agnostic test vectors.

Testing 3rd party cryptography libraries directly means flaws are only
uncovered after they have been committed, and potentially released, by the
projects under test. Instead, we encourage downstream projects to regularly test
their code using Wycheproof test vectors as part of their development process.
This approach helps catch flaws _before_ they can become CVEs, means new
features get tested immediately, and helps distribute the maintenance burden.
This allows the Wycheproof maintainers to focus on test vectors instead of
tracking downstream development of many projects while simultaneously
maintaining an ever-increasing number of language & project-specific test
harnesses.

Parties interested in test harnesses may find continued work by
Daniel Bleichenbacher in [Rooterberg](https://github.com/bleichenbacher-daniel/Rooterberg)
of interest.

[harness-rm]: https://github.com/C2SP/wycheproof/commit/d9b8297cc998fd1a11e64cdd585a671e8923f48b
[cd27d64]: https://github.com/C2SP/wycheproof/tree/cd27d6419bedd83cbd24611ec54b6d4bfdb0cdca

### What license is Wycheproof offered under?

Copyright 2016-2026 The Wycheproof Authors, offered under the
[Apache License 2.0](/LICENSE).

### Who created Wycheproof?

Project Wycheproof was originally created and maintained by:

*   Daniel Bleichenbacher
*   Thai Duong
*   Emilia Kasper
*   Quan Nguyen
*   Charles Lee

---

## ECDSA Test Vector Categories & Vulnerability Classes

Source: `https://github.com/C2SP/wycheproof/blob/main/doc/ecdsa.md`

# ECDSA

[TOC]

The elliptic curve digital signature algorithm (ECDSA) is one of three signature
schemes descripted in the digital signature standard
[[FIPS-186-4]](bib.md#fips-186-4).

## Signature generation

ECDSA requires that each signature is computed with a new one-time secret k.
This secret value should be close to uniformly distributed. If that is not the
case then ECDSA signatures can leak the private key that was used to generate
the signature. Two methods for generating the one-time secrets are described in
Section B.5.1 or B.5.2 of [[FIPS-186-4]](bib.md#fips-186-4). There is also the
possibility that the use of mismatched implementations for key generation and
signature generation are leaking the private keys.

## Signature verification

An ECDSA signature is a DER encoded tuple of two integers (r,s). To verify a
signature of a message $$m$$ the verifier first checks $$0 < r < n$$ and $$0 < s
< n$$. The verifier computes a (potentially truncated) hash $$z$$ of the message
$$m$$ and computes.

$$u_1=zs^{-1}\bmod{n}$$

$$u_2=rs^{-1}\bmod{n}$$

$$R = u_1G + u_2Y$$, where $$G$$ is the generator of the EC group and $$Y$$ is
the point of the public key.

The signature is valid if $$r$$ is equal to the x-coordinate of R.

## Bugs

### Weak one-time keys.

An important requirement for ECDSA signatures is that an attacker cannot learn
information about the nonces $$k$$ used for the signature generation. Generating
$$k$$ in a biased manner or leaking information about $$k$$ through side
channels can easily lead to practical attacks. Collecting even a small number of
signatures with biased $$k$$ can be enough to detect the private key
(e.g.,[[HowSma99]](bib.md#howsma99), [[NguSpa03]](bib.md#nguspa03)).

Breitner and Heninger analyzed a large number of ECDSA signatures in
[[BreHen19]](bib.md#brehen19) and found many cases where ECDSA signatures used
short nonces. A remarkable fact about this paper is that it analyzed ECDSA
signatures without knowing the secret key. To determine if the one-time keys
$$k$$ are biased it is necessary to recover the private key at the same time.

Non-constant time operations and other side channels can leak information about
the signing operations. Such issues are the cause for a large number of CVEs:
e.g., CVE-2014-0076, CVE-2016-7056, CVE-2016-2849, CVE-2016-7056, CVE-2018-12436
are just a few examples.

Project Wycheproof contains a small number of tests for biased one-time keys and
timing leaks. Since these tests require signature generation they only run
against JCE providers. The tests itself are also limited. A larger number of
vulnerabilities can be detected using the LLL algorithm. Unfortunately, we are
not aware of an efficient implementation of LLL in Java. Some more advanced
detections are however implemented in
[[ProjectParanoid]](bib.md#paranoidcrypto).

### Range checks

ECDSA signatures require that $$0 < r < n$$ and $$0 < s < n$$. If a library
omits these range checks and has a couple of additional weaknesses then it may
be possible that signatures can be forged.

Madden discovered in 2022 that OpenJDK above version 15 always accepted the
signature $$(0,0)$$ as valid [[Madden22]](bib.md#madden22). Another instance of
this vulnerability was found in Stark Bank's implementation:
[Arbitrary Signature Forgery in Stark Bank ECDSA Libraries](https://research.nccgroup.com/2021/11/08/technical-advisory-arbitrary-signature-forgery-in-stark-bank-ecdsa-libraries/) (CVE-2021-43568 to CVE-2021-43572).
A more recent recurrence of the bug is CVE-2022-41340.

One observation here is that libraries fall for the attack, even though it
requires multiple incorrect or missing steps. The range check alone would not
allow signature forgeries if the modular inverse would reject non-invertible
values or if the libraries do not return 0 for the x-coordinate of the point
at infinity. It is quite unfortunate that libraries often implement underlying
functions such as modular inverses without sufficient parameters checks and
that attacks exist that require such chains of bugs.

### Arithmetic errors

Elliptic curve implementations often use specialized methods for arithmetic
operations. This is typically done to speed up the primitives and to protect the
implementation from timing leaks. But specialized implementations have the
disadvantage that they frequently contain arithmetic errors. An examples of such
a bug is CVE-2020-13895.

The typical method for detecting arithmetic errors is to generate test vectors
with edge case signatures. For example it is possible to construct test vectors
with any values for (r, s), by selecting r and s first and then computing a
matching public key. Similarly it is possible to construct test cases for other
special case values such as $$u_1$$ and $$u_2$$.

Project Wycheproof typically contains valid ECDSA signatures with edge case
values. Hence the effect of arithmetic errors is that the faulty library rejects
valid signatures. It is however important to note that the same error that
renders valid signatures invalid, may also have the effect that invalid
signatures pass as valid. Hence arithmetic errors should not be underestimated.

### Signature malleability

A signature scheme has signature malleability when it is possible to slightly
modify an existing signature for a message $$m$$ so that the modified result is
still a valid signature for the message $$m$$. One property of ECDSA is that if
a pair $$(r,s)$$ is a valid signature for a message $$m$$ then $$(r, n-s)$$ is
also a valid signature. Typically signature malleability is not a security
issue. However, when the design of a protocol is flawed then it can be possible
to exploit such properties. An example of such a protocol flaw is described in
(https://en.bitcoin.it/wiki/Transaction_malleability).

A question that poses itself is whether ASN.1 encoded signatures should require
DER encoding or if alternative BER encoding are incorrect. The encoding of ECDSA
signatures is not addressed in the DSS standard
[[FIPS-186-4]](bib.md#fips-186-4).Other references such as RFC 6979 specify that
ASN.1 encoded ECDSA signatures should use DER to generate a signature, but don't
mention verification.

Hence one has to refer to common practice. Many cryptographic libraries do
indeed expect that ECDSA signatures are DER encoded, hence generating a
signature that is not DER encoded clearly should be a bug. Common mistakes in
the DER encoding are:

*   not including a leading zero in the encoding of an integer. An additional
    leading zero byte is required for a positive integer when the most
    significant byte would otherwise have a value in the range 128 .. 255, since
    a leading byte in the range 128 .. 255 represents a negative integer.
*   including unnecessary leading zero bytes in the encoding of an integer. DER
    requires that the shortest possible representation of an integer is used.

There are some CVEs where libraries were reported that accepted other than DER
encodings: e.g., CVE-2020-14966, CVE-2020-13822, CVE-2019-14859,
CVE-2016-1000342. (Some of these CVEs whave have high vulnerability scores,
which appears to be a bit surprising).

Wycheproof test vectors for ECDSA signature verifiction with alternative BER
encoding have a "BER" flag to indicate the nature of the modification. The
motivation of such flags is to make it simpler to determine if a library suffers
from additional problems.

---

## ECDH & Elliptic-Curve Point Validation Vectors

Source: `https://github.com/C2SP/wycheproof/blob/main/doc/ecdh.md`

# ECDH

[TOC]

## ECDH description:

See https://en.wikipedia.org/wiki/Elliptic_curve_Diffie%E2%80%93Hellman

## Invalid key attack

Some libraries do not check if the elliptic curve points received from another
party are points on the curve. This can often be exploited to find private keys
[[BeMeMu00]](bib.md#bememu00)), [[ABMSV03]](bib.md#abmsv03). Encodings of public
keys typically contain the curve for the public key point. If such an encoding
is used in the key exchange then it is important to check that the public and
secret key used to compute the shared ECDH secret are using the same curve.

Failing to check for these problems is a frequent problem:
[[CVE-2015-6924]](bib.md#cve-2015-6924),
[[CVE-2015-7940]](bib.md#cve-2015-7940),
[[CVE-2016-9121]](bib.md#cve-2016-9121),
[[CVE-2017-16007]](bib.md#cve-2017-16007),
[[CVE-2018-5383]](bib.md#cve-2018-5383).

The test vectors check for the following problems:

*   point is not on curve
*   point is on twist
*   curve of public key is used for ECDH
*   parameters of public key are used for ECDH

### Countermeasures

*   use point compression. Formats such as X509EncodedKeySpec in Java include
    bits that indicate whether the point is compressed or not. Hence an attacker
    can always choose to use uncompressed points as long as this option is
    incorrectly implemented.
*   check that public and private key use the same curve
*   restrict the protocol to named curves
*   reconstruct the public key explicitly using the parameters of the private
    key.

## Side channel attacks that may be detectable by Wycheproof

### Arithmetic errors

Arithmetic errors in the implementation of the elliptic curve point
multiplication can lead to attacks.

### Timing differences

Large enough timing differences can give a signal that is exploitable.

### Typical attacks

In a typical attack scenario the malicious party is able to choose the ephemeral
key, and has means to detect if the computation of the other party triggers a
special case.

One particular attack has been proposed in [[Goubin03]](bib.md#goubin03). The
author pointed out that points with a coordinate 0 keeps this property even if
the projective or Jacobian coordinates are randomized. If a point multiplication
that encounters such a point can be distinguished from other point
multiplication (e.g. because the integer arithmetic is not constant time) then
an attack is possible. The attack has been extended by Akishita and Takagi
[[AkiTak03]](bib.md#akitak03). The authors showed that other places in a point
multiplication have similar properties and hence that additional attacks are
possible. The golang library was susceptible to this attack, since doubling a
point with x-coordinate 1 typically resulted in an virtually endless loop
[[CVE-2019-6486]](bib.md#cve-2019-6486). A recent survey about timing and side
channel attaks is [[AbVaLo19]](bib.md#abvalo19)).

## Side channel attacks that are not detectable by Wycheproof

Physical side channel attacks e.g. based on power analsis or electromagnetic
emanation have been demonstrated [[GPPT16]](bib.md#gppt16). Testing for such
side channels is not possible in Wycheproof.

### Countermeasures

*   constant time implementation (does not cover arithmetic errors)
*   randomization (harder than it looks)
*   Checking that points are on the curve after point multiplication. (Detects a
    potential problem, but does not prevent it).

## Invalid encodings

Another type of bugs is the handling of invalid encodings. The damage of these
kind of bugs depends on the exception handling. A frequent consequence of not
testing encoding properly are denial of service attacks.

The test vectors contain a number of invalid encoded ephemeral keys. Some of the
test vectors contain a shared secret key. This is done so that a ECDH
computation done after importing an invalid key can be evaluate. I.e. If
importing a key is somewhat forgiving, but the ECDH computation is nevertheless
correct then this is less likely to lead to an attack than if the ECDH
computation after importing an invalid key leads to an incorrect point
multiplication.

---

## Catalog of Historical Cryptographic Implementation Bugs

Source: `https://github.com/C2SP/wycheproof/blob/main/doc/bugs.md`

# Historic bugs found by Project Wycheproof

## Package OpenJDK

|           Summary                |            Credits         |         CVE       |       Upstream Acknowledgement          | Tests                                  |
|:---------------------------:     |:--------------------------:|:-----------------:|:--------------------------------------: |:---------------------------------------:
| Biased DSA, leaks signing key    | Daniel Bleichenbacher      |CVE-2016-0695      | Oracle Critical Patch Update April 2016 | DsaTest: testDsaBias, testBiasSha1WithDSA                    |
| GCM's timing attack, leaks auth key | Quan Nguyen                |CVE-2016-3426      | Oracle Critical Patch Update April 2016 | N/A                                    |
| GCM updateAAD                    | Quan nguyen                | N/A               | Oracle Critical Patch Update April 2016 | AesGcmTest: testLateUpdateAAD          |
| GCM wrapped around counter, leaks auth key      | Quan Nguyen                | N/A               | Oracle Critical Patch Update April 2016 | AesGcmTest: testWrappedAroundCounter    |
| DSA ArrayIndexOutOfBoundsException   | Daniel Bleichenbacher      | CVE-2016-5546     | Oracle Critical Patch Update Jan 2017   | DsaTest: testInvalidSignatures         |
|  RSA  OutOfMemoryError           | Daniel Bleichenbacher      | CVE-2016-5547     | Oracle Critical Patch Update Jan 2017   | RsaSignatureTest: testVectors          |
| DSA accepts modified signatures  | Daniel Bleichenbacher      | CVE-2016-5546     | Oracle Critical Patch Update Jan 2017   | DsaTest: testModifiedSignatures        |
| DSA Timing Attack                | Daniel Bleichenbacher      | CVE-2016-5548     | Oracle Critical Patch Update Jan 2017   | DsaTest: testTiming                    |
| ECDSA accepts modified signatures| Daniel Bleichenbacher      | CVE-2016-5546     | Oracle Critical Patch Update Jan 2017   | EcdsaTest: testModifiedSignatures      |
| ECDSA Timing Attack              | Daniel Bleichenbacher      | CVE-2016-5549     | Oracle Critical Patch Update Jan 2017   | EcdsaTest: testTiming                  |
| Biased ECDSA                     | Daniel Bleichenbacher      |                   |                                        | Ecdsa: testBias                        |

## Package Conscrypt

|           Summary                |            Credits         |         CVE       |       Upstream Acknowledgement          | Tests                                  |
|:---------------------------:     |:--------------------------:|:-----------------:|:--------------------------------------: |:---------------------------------------:
| ECDH Invalid Curve Attack        | Daniel Bleichenbacher      |  N/A              |                                         | EcdhTest: multiple tests               |
| GCM IV reuse                     | Daniel Bleichenbacher      |  N/A              |                                         | AesGcmTest: testIvReuse                |
| GCM weak default tag length      | Quan Nguyen                |  N/A              |                                         | AesGcmTest: testDefaultTagSizeIvParameterSpec                            |

## Package BouncyCastle v1.55 and older
|           Summary                |            Credits         |         CVE       |       Upstream Acknowledgement          | Tests                                  |
|:---------------------------:     |:--------------------------:|:-----------------:|:--------------------------------------: |:---------------------------------------:
| v1.55 ECDH upstream fix was incomplete | Daniel Bleichenbacher      |  N/A              |                                         | Ecdh: multiple tests                   |
| ECDHC Invalid curve attack       | Daniel Bleichenbacher      |  N/A              |                                         | EcdhTest: testModifiedPublic,testModifiedPublicSpec, testWrongOrder          |
| v1.55 PKCS #1 RSA is more vulnerable to CCA attack | Daniel Bleichenbacher      |  N/A              |                                         | RsaTest: testExceptions                |
| Dhies uses unsafe ECB mode       | Daniel Bleichenbacher      | CVE-2016-1000344  |                                         | DhiesTest                              |
| ECIES use unsafe ECB mode by default for "ECIESWithAES" or "ECIESwithDESede"       | Daniel Bleichenbacher      | CVE-2016-1000352  |                                         | EciesTest: testNotEcb, testDefaultEcies|
| 1.52 ECIESWithAES-CBC is vulnerable to padding oracle attack         | Daniel Bleichenbacher      | CVE-2016-1000345  |                                         | EciesTest: testExceptions              |
| GCM reuses IV after doFinal()    | Daniel Bleichenbacher      | N/A               |                                         |                                        |
| ECDSA accepts invalid signatures | Daniel Bleichenbacher      | CVE-2016-1000342  |                                         | EcdsaTest: testModifiedSignatures      |
| DSA accepts invalid signatures   | Daniel Bleichenbacher      | CVE-2016-1000338  |                                         | DsaTest: testModifiedsignatures        |
| DSA generates weak key           | Daniel Bleichenbacher      | CVE-2016-1000343  |                                         | DsaTest: testKeyGeneration             |
| Allows invalid DH public key     | Daniel Bleichenbacher      | CVE-2016-1000346  |                                         | DhTest: incomplete                     |
| DSA timing attacks               | Daniel Bleichenbacher      | CVE-2016-1000341  |                                         | DsaTest: testTiming                    |
| GCM Wrapped Around Counter       | Quan Nguyen                | CVE-2015-6644     | Nexus Security Bullentin Jan 2016       | AesGcmTest: testWrappedAroundCounter   |

## Package Go JOSE (https://github.com/square/go-jose)
|           Summary                |            Credits         |         CVE       |       Upstream Acknowledgement          | Tests                                  |
|:---------------------------:     |:--------------------------:|:-----------------:|:--------------------------------------: |:---------------------------------------:
| ECDH Invalid Curve Attack        | Quan Nguyen                | CVE-2016-9121     | $5500 total by Square Inc. for all bugs | |
| Multiple signatures, auth bypass | Quan Nguyen                | CVE-2016-9122     |                                         | |
| Integer overflow, HMAC bypass    | Quan Nguyen                | CVE-2016-9123     |                                         | |
| Accepts embedded HMAC key        | Quan Nguyen                |   N/A             |                                         | |

## Package Go crypto

|           Summary                |            Credits         |         CVE       |       Upstream Acknowledgement          | Tests                                  |
|:---------------------------:     |:--------------------------:|:-----------------:|:--------------------------------------: |:---------------------------------------:
| GCM wrapped around counter       | Quan Nguyen                |  N/A              |   goo.gl/OdhZcY  |
| P-384 and P-521 ScalarMult DoS   | Daniel Bleichenbacher, Harris Baskaran            | CVE-2019-6486     | [golang/go#29903](https://github.com/golang/go/issues/29903) | ecdh_secp384r1_test.json, ecdh_secp521r1_test.json |

## Package Nimbus JOSE+JWT (https://connect2id.com/products/nimbus-jose-jwt)
|           Summary                |            Credits         |         CVE       |       Upstream Acknowledgement          | Tests                                  |
|:---------------------------:     |:--------------------------:|:-----------------:|:--------------------------------------: |:---------------------------------------:
| CBC-HMAC is vulnerable to padding oracle attack  | Quan Nguyen                |  N/A              |   https://goo.gl/ACZQeI  |
| CBC-HMAC integer overflow, HMAC bypass  | Quan Nguyen                |  N/A              |   https://goo.gl/ACZQeI  |

*(Truncated; see upstream GitHub file.)*

---

## Test Vector Formats & Signature Encodings

Source: `https://github.com/C2SP/wycheproof/blob/main/doc/formats.md`

# Wycheproof formats for test vectors

## Overview

This document contains a general overview over the formats used and conventions
used for all test test vectors. Test types have specific formats, which are
defined in [types.md](types.md). The test files and the tests intended with
these test files are described in [files.md](files.md). In a number of cases
there are distinct tests for distinct output formats. E.g. DSA and ECDSA
signatures both have separate test vector files for ASN encoded signatures and
P1363 encoded signatures.

## Test vectors

The latest test vectors have version 0.9. This version differs from previous
versions in a number of places and is anticipated to be used for version 1.0. A
significant difference is that the new test vectors contain more information
about the test that is performed with the test vector. This information contains
links to CVEs, papers and tries to classify potential bugs by type and effect.

## JSON schemas

All test vector files contain valid JSON. The root structure contains the field
"schema", which is the file name of the JSON schema for this file. The JSON
schemas are in the directory `wycheproof/schemas/`. The JSON schemas are still
in an experimental state. Being unfamiliar with JSON schemas it is often not
clear which syntax is well supported. Hence some changes in the schemas should
be expected in the future.

However, the plan is that major changes in the format of a test vector file will
be reflected by a changed JSON schema file.

## General conventions

*   The data included in the header of the test vector file and the test groups
    are always well formatted. Only inputs contained in the individual tests may
    be malformed.
*   The file name for test vectors has typically the format
    `<algorithm>_<parameters>_test.json`.
*   The header of testGroups often contains a key in multiple formats. All
    formats encode the same key. Hence a tester can use the format that is
    supported by the library that is tested.

## Naming of primitives and algebraic structures

### Hash functions

Wycheproof uses the following strings to denote hash functions: SHA-1, SHA-224,
SHA-256, SHA-384, SHA-512, SHA3-224, SHA3-256, SHA3-384, SHA3-512, SHA-512/224
SHA-512/256, SHAKE128 and SHAKE256. Some protocols use the variants of SHA-3,
namely KECCAK-224, KECCAK-256, KECCAK-384 and KECCAK-512.

### Elliptic curves

The following names for elliptic curves are used in Wycheproof. Some of the
curves have a jwk equivalent. Weak curves are curves with a security level below
112-bits. These curves are typically not tested.

**Curve name**  | **jwk name** | **oid**               | **comments and references**
:-------------- | :----------- | :-------------------- | :--------------------------
secp160k1       |              | 1.3.132.0.9           | weak curve
secp160r1       |              | 1.3.132.0.8           | weak curve
secp160r2       |              | 1.3.132.0.30          | weak curve
secp192k1       |              | 1.3.132.0.31          | weak curve
secp192r1       |              | 1.2.840.10045.3.1.1   | [RFC 3279], weak curve
secp224k1       |              | 1.3.132.0.32          |
secp224r1       |              | 1.3.132.0.33          | [RFC 5480]
secp256r1       | P-256        | 1.2.840.10045.3.1.7   | [RFC 3279]
secp256k1       | secp256k1    | 1.3.132.0.10          | the name P-256K was previously proposed in https://tools.ietf.org/html/draft-jones-webauthn-secp256k1-00
secp384r1       | P-384        | 1.3.132.0.34          | [RFC 5480]
secp521r1       | P-521        | 1.3.132.0.35          | [RFC 5480]
brainpoolP224r1 |              | 1.3.36.3.3.2.8.1.1.5  | [RFC 5639]
brainpoolP224t1 |              | 1.3.36.3.3.2.8.1.1.6  | [RFC 5639]
brainpoolP256r1 |              | 1.3.36.3.3.2.8.1.1.7  | [RFC 5639]
brainpoolP256t1 |              | 1.3.36.3.3.2.8.1.1.8  | [RFC 5639]
brainpoolP320r1 |              | 1.3.36.3.3.2.8.1.1.9  | [RFC 5639]
brainpoolP320t1 |              | 1.3.36.3.3.2.8.1.1.10 | [RFC 5639]
brainpoolP384r1 |              | 1.3.36.3.3.2.8.1.1.11 | [RFC 5639]
brainpoolP384t1 |              | 1.3.36.3.3.2.8.1.1.12 | [RFC 5639]
brainpoolP512r1 |              | 1.3.36.3.3.2.8.1.1.13 | [RFC 5639]
brainpoolP512t1 |              | 1.3.36.3.3.2.8.1.1.14 | [RFC 5639]
curve25519      |              |                       | Section 4.1 [RFC 7748]
curve448        |              |                       | Section 4.2 [RFC 7748]
edwards25519    | Ed25519      |                       | A curve that is used in Eddsa. It is isomorphic to curve25519. See [RFC 8032], [RFC 8037]
edwards448      | Ed448        |                       | A curve that is used in Eddsa. It is isomorphic to curve448. See [RFC 8032], [RFC 8037]

## Test groups and tests

Test vectors are divided into several test groups. A test group is a list of
test vectors that use some common parameters (e.g. the same public key and
algorithm)

## Data types

Some data types that don't have an exact match in Json use a specific format as
described below

**Type** | **Representation**
:------- | :-----------------
HexBytes | This is an array of bytes represented as by hexadecimal string.
CompressedHexBytes | A byte string represented by the lowercase hexadecimal encoding of a zlib-compressed stream. See [CompressedHexBytes](#compressedhexbytes).
BigInt   | An integer in hexadecimal representation using a twos complement representation and big-endian order. The integer is negative if the first byte is greater character is greater than 7. Starting with version 0.7 the size is always a multiple of 2. This simplifies conversion to an array of bytes. Examples: 259: "0103", -192: "ff40", 0: "00", 255: "00ff"
Asn      | A hexadecimal encoded array of bytes. This may be a valid or invalid ASN encoding.
Der      | A valid DER encoding represented as a hexadecimal string.
Pem      | A valid PEM encoded key

### CompressedHexBytes

`CompressedHexBytes` is a JSON string containing an even number of lowercase
hexadecimal digits. Decode the hex to bytes, then decompress those bytes as a
zlib stream to obtain the input to the cryptographic operation. This is not
gzip or raw DEFLATE, and the compressed bytes are not themselves the
cryptographic input.

The stream must be complete, including a valid zlib checksum, and consume all
the hex-decoded bytes. Trailing bytes, including a second concatenated stream,
are not allowed. These checks are performed by
[`vectorgen`'s format validator](../vectorgen/lint.go).
An `invalid` test result describes the cryptographic input after decompression;
it does not mean the compression wrapper may be malformed.

For example, `"789c4b4c4a0600024d0127"` decompresses to the three bytes
`61 62 63` (`abc`). `"789c030000000001"` decompresses to an empty byte string;
an empty JSON string is not a valid compressed stream. Different compressed
representations can yield the same bytes, so consumers should compare the
decompressed input, not require one compressor's particular output.

Some vectors expand to multiple MiB. Consumers handling untrusted vector files
should enforce their own decompression resource limits.

## General format

This is the format for a file with test vectors.

**Field name**   | **Type**    | **Explanation**
:--------------- | :---------- | :--------------
algorithm        | str         | The name of the algorithm
schema           | str         | The name of the JSON schema defining the format of the test vectors.
generatorVersion | str         | The version of the generator that generated the test vectors.
numberOfTests    | int         | the number of test cases in the test vector file.
header           | list of str | description of the file
notes            | dictionary  | A dictionary describing flags. (modified in v. 0.9)
testGroups       | list        | a list of test groups. The format of the test group depends on the algorithm that is tested.

The `generatorVersion` is currently at 0.9. This version includes a large
fraction of the changes from previous versions that are planned for version 1.0.

A flag tries to give information about the nature of the test vector. Much of
the information is experimental and may need to be changed in future versions. A
description of a flag in notes can have the following fields:

*(Truncated; see upstream GitHub file.)*
