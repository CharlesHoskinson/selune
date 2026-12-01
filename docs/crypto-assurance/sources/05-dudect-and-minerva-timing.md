---
source_id: SRC-05
title: "dudect Statistical Timing Leakage Methodology & Minerva ECDSA Nonce Bit-Length Timing Attack"
authors: "Oscar Reparaz, Josep Balasch, Ingrid Verbauwhede (dudect); Jan Jancar, Vladimir Sedlacek, Petr Svenda, Marek Sys (Minerva)"
urls:
  - "https://github.com/oreparaz/dudect/blob/master/README.md"
  - "https://github.com/oreparaz/dudect/blob/master/src/dudect.h"
  - "https://eprint.iacr.org/2016/1123"
  - "https://minerva.crocs.fi.muni.cz/"
captured_at: "2026-12-01"
fetched_via: "gh api repos/oreparaz/dudect + scrapling extract get --ai-targeted"
---

## Part I: dudect (IACR ePrint 2016/1123 & Reference Implementation)

### IACR Abstract (`https://eprint.iacr.org/2016/1123`)

Dude, is my code constant time?](/2016/1123.pdf)

Oscar Reparaz, Josep Balasch, and Ingrid Verbauwhede

##### Abstract

This paper introduces dudect: a tool to assess whether a piece of code runs in constant time or not on a given platform. We base our approach on leakage detection techniques, resulting in a very compact, easy to use and easy to maintain tool. Our methodology fits in around 300 lines of C and runs on the target platform. The approach is substantially different from previous solutions. Contrary to others, our solution requires no modeling of hardware behavior. Our solution can be used in black-box testing, yet benefits from implementation details if available. We show the effectiveness of our approach by detecting several variable-time cryptographic implementations. We place a prototype implementation of dudect in the public domain.

##### Metadata

Available format(s)
:   [![](/img/file-pdf.svg)PDF](/2016/1123.pdf)

Category
:   [Implementation](/search?category=IMPLEMENTATION)

Publication info
:   Published elsewhere. Minor revision. DATE 2017

Keywords
:   [constant-time software](/search?q=constant-time%20software)[timing attack](/search?q=timing%20attack)[leakage detection](/search?q=leakage%20detection)[SPA](/search?q=SPA)[side-channel analysis](/search?q=side-channel%20analysis)

Contact author(s)
:   oscar reparaz @ esat kuleuven be

History
:   2016-12-01: received

Short URL
:   <https://ia.cr/2016/1123>

License
:   [![Creative Commons Attribution](/img/license/CC_BY.svg "Creative Commons Attribution")
    CC BY](https://creativecommons.org/licenses/by/4.0/)

**

### Repository README (`https://github.com/oreparaz/dudect/blob/master/README.md`)

dudect: dude, is my code constant time?
=======================================

This is a humble try at determining whether a piece of code runs in
constant time or not. The approach is easy: run it with different
inputs, measure execution time and apply statistics.
This tool is fairly small: the relevant code is around 350 lines.

The approach is described in our paper:
> Oscar Reparaz, Josep Balasch and Ingrid Verbauwhede
> [dude, is my code constant time?](https://eprint.iacr.org/2016/1123.pdf)
> DATE 2017

Requirements
------------
A C compiler.

Quick start
-----------
To build, run `make`. This builds a bunch of binaries named `dudect_*`.

Typical output
--------------

Let's have a look at `memcmp()`-based comparison of passwords or MAC tags.
It fails very quickly:

```
$ ./dudect_cmpmemcmp_-O2
meas:    0.37 M, max t: +1271.13, max tau: 3.47e-03, (5/tau)^2: 2.07e+06. Definitely not constant time.
```

The output says: the tested function was executed 370k times
("measurements") and we got a t statistic value of 1271,
deeming the implementation not constant time. t values
larger than 5 mean there is very likely a timing leakage.
(The other figures are not so relevant now.)

Now try some crypto. This is a 32-bit AES128 implementation:
```
$ ./dudect_aes32_-O2
meas:    0.59 M, max t: +561.16, max tau: 9.58e-04, (5/tau)^2: 2.72e+07. Definitely not constant time.
```

In this case, the output says that after 590k measurements we got
a t statistic of 561. A value of 561 is overwhelming evidence
that there is timing leakage.

The two previous cases were easy to catch, since the timing leaks are
huge. There are some cases that are a bit more elaborated. In those
cases, the tool may not detect at first the timing leak, but only when
enough measurements are accumulated. For example let's try a curve25519
implementation with an intentional timing leak:

```
 $ ./dudect_donnabad_-O2
meas:    0.00 M, not enough measurements (9000 still to go).
[...]
meas:    0.01 M, max t:   +0.36, max tau: 3.59e-05, (5/tau)^2: 1.94e+10. For the moment, maybe constant time.
meas:    0.02 M, max t:   +8.22, max tau: 4.02e-04, (5/tau)^2: 1.55e+08. For the moment, maybe constant time.
[...]
meas:    0.02 M, max t:  +11.35, max tau: 5.63e-04, (5/tau)^2: 7.89e+07. Probably not constant time.
meas:    0.02 M, max t:  +16.38, max tau: 7.91e-04, (5/tau)^2: 4.00e+07. Probably not constant time.
meas:    0.02 M, max t:  +23.71, max tau: 1.20e-03, (5/tau)^2: 1.73e+07. Probably not constant time.
^C
```

(I Ctrl-C'ed after some minutes.) Here is what happened:

 * at first we didn't have enough measurements;
 * after 10k measurements (0.01 M) the timing leak is not yet detectable
   (the t statistic is smaller than 10).
 * Once we have around 20k measurements, the timing leak starts to be
   detectable, and we can conclude that the implementation is not constant time
   (t value larger than 10).

If the code exhibits timing variability, the t statistic grows as more
measurements are available. If it surpasses 10 then most likely there
is some timing leak.

If there is no leak, the t statistic will not go beyond 10, for whatever
number of measurements. This is the case when testing a constant-time
piece of code:

```
$ ./dudect_cmpct_-O2
meas:    1.00 M, max t:   +1.94, max tau: 1.94e-06, (5/tau)^2: 6.64e+12. For the moment, maybe constant time.
meas:    2.00 M, max t:   +1.85, max tau: 9.27e-07, (5/tau)^2: 2.91e+13. For the moment, maybe constant time.
meas:    3.00 M, max t:   +1.56, max tau: 5.20e-07, (5/tau)^2: 9.24e+13. For the moment, maybe constant time.
meas:    4.00 M, max t:   +1.63, max tau: 4.08e-07, (5/tau)^2: 1.50e+14. For the moment, maybe constant time.
meas:    4.98 M, max t:   +1.22, max tau: 2.45e-07, (5/tau)^2: 4.15e+14. For the moment, maybe constant time.
meas:    5.98 M, max t:   +1.32, max tau: 2.20e-07, (5/tau)^2: 5.14e+14. For the moment, maybe constant time.
meas:    7.00 M, max t:   +1.52, max tau: 2.17e-07, (5/tau)^2: 5.33e+14. For the moment, maybe constant time.
meas:    7.96 M, max t:   +1.70, max tau: 2.13e-07, (5/tau)^2: 5.52e+14. For the moment, maybe constant time.
meas:    9.00 M, max t:   +1.19, max tau: 1.33e-07, (5/tau)^2: 1.42e+15. For the moment, maybe constant time.
[...]
meas:   70.71 M, max t:   +2.78, max tau: 3.93e-08, (5/tau)^2: 1.62e+16. For the moment, maybe constant time.
^C
```

Here the t statistic will never go beyond 10, since the code is
constant time. The tool runs until it sees enough evidence that
the code is not constant time. This means that *if* the code is
constant time, it will run forever. Just Ctrl-C it when you think
you are done.

Examples
--------

* `dudect_aes32` T-tables implementation of the AES.
  A nice example of variable-time crypto implementation.

* `dudect_aesbitsliced` [Bitsliced](https://eprint.iacr.org/2009/129)
  constant-time AES implementation.

* `dudect_donna` Langley's curve25519-donna. Intended to yield
  constant-time code.

* `dudect_donnabad` Variant with a glaring timing leak.

* For an example on how to use dudect in a C++ code base, see https://github.com/oreparaz/dudect/pull/23 .

Checking your code for constant time
------------------------------------

`dudect` is distributed as a single-file library for easy building.
Steps:
* Copy `dudect.h` to your include directories
* Add `#include "dudect.h"` from your source files.
* See [this minimal example](examples/simple/example.c) for a fully
contained example. You'll need to write the following functions:
   - `do_one_computation()`,
   - `prepare_inputs()` and
   - call `dudect_main()` from your main function

Further notes
-------------

Whether some piece of code executes in constant time depends on lots of
factors, such as: how the code is written, compiler version,
compiler flags, architecture, microcode version, phase of the moon,
etc. To see how different compiler optimization levels affect this,
compare the artifact `dudect_simple_O0` (no optimization, runs in variable
time in a 2019 MacBook) vs `dudect_simple_O2` (optimized, can't
detect leakage with a few million measurements on same platform).

Questions
---------

**How does this work?**
   In a nutshell, this code takes two different inputs, runs the
   piece of code many times for each input and measures how much
   time it takes. If there is a statistical difference on the
   (average) time it takes to run with different inputs, the
   implementation is deemed not time constant. For details, read
   [our paper](https://eprint.iacr.org/2016/1123.pdf) or have a look
   at [the source](src/fixture.c).

**Is this a timing attack?**
   No. This is [leakage detection](http://saluc.engr.uconn.edu/refs/sidechannel/coron04statistics.pdf).
   Presence of leakage is necessary, but not sufficient for an
   attack to work.

**My code passes this tests. Does it mean it is really time constant?**
   Absolutely not. The test implemented is perhaps the simplest form
   of leakage detection. For serious assessment, you should also run
   many other tests, with specially crafted input vectors.
   The test harness implemented here is not yet that comprehensive.
   You're encourage to submit an implementation that is not constant
   time yet passes the test--in that way we can improve the test suite.
   The more you know about the implementation, the better you can
   design input vectors. For inspiration, see [these RSA test vectors](http://csrc.nist.gov/news_events/non-invasive-attack-testing-workshop/papers/09_Jaffe.pdf).

**This was done before.**
   Sure. For example, see the previous work of [Barthe et al.](http://fdupress.net/publications.html#ct-verif) or [Langley](https://github.com/agl/ctgrind).
   Here we take another, very different approach. We do not
   try to formally verify that the piece of code is constant time, but
   rely on actual measurements on the target platform to gather
   statistical evidence to disprove the null hypothesis "the code
   seems to run in constant time". Also, this is standard C code and
   you don't need any exotic tools to run it.

**Warning: experimental quality software.**

Credits
-------

The following people have contributed to `dudect` through code, bug reports, issues or ideas:

* Ján Jančár
* Yolan Romailler
* greyspectrum
* dinosaure
* matbok
* RashidAlsuwaidi
* paul90317
* Fabian Albert (https://github.com/FAlbertDev)
* Anjan Roy (https://github.com/itzmeanjan)

The approach is described in this paper
> Oscar Reparaz, Josep Balasch and Ingrid Verbauwhede
> [dude, is my code constant time?](https://eprint.iacr.org/2016/1123.pdf)
> DATE 2017

Contact
-------
Oscar Reparaz ([COSIC/KU Leuven](http://cosic.be))

(oscar dot reparaz at esat dot kuleuven dot be)

### Key Welch t-Test Thresholds & Cropping Definitions (`src/dudect.h`)

```c
 different inputs and performs a Welch's t-test to determine if the function
   - the previous observation is highly heuristic. We also keep the uncropped
     probably redundant since we're doing as well a t-test on cropped
#ifndef DUDECT_IMPLEMENTATION
#ifndef DUDECT_H_INCLUDED
#define DUDECT_H_INCLUDED
#ifdef DUDECT_VISIBLITY_STATIC
#define DUDECT_VISIBILITY static
#define DUDECT_VISIBILITY extern
   The interface of dudect begins here, to be compiled only if DUDECT_IMPLEMENTATION is not defined.
#define DUDECT_ENOUGH_MEASUREMENTS (10000) /* do not draw any conclusion before we reach this many measurements */
#define DUDECT_NUMBER_PERCENTILES  (100)
   - 1 first order uncropped test,
   - DUDECT_NUMBER_PERCENTILES tests
#define DUDECT_TESTS (1+DUDECT_NUMBER_PERCENTILES+1)
  ttest_ctx_t *ttest_ctxs[DUDECT_TESTS];
  int64_t *percentiles;
  DUDECT_LEAKAGE_FOUND=0,
  DUDECT_NO_LEAKAGE_EVIDENCE_YET
DUDECT_VISIBILITY int dudect_init(dudect_ctx_t *ctx, dudect_config_t *conf);
DUDECT_VISIBILITY dudect_state_t dudect_main(dudect_ctx_t *c);
DUDECT_VISIBILITY int dudect_free(dudect_ctx_t *ctx);
DUDECT_VISIBILITY void randombytes(uint8_t *x, size_t how_much);
DUDECT_VISIBILITY uint8_t randombit(void);
#endif /* DUDECT_H_INCLUDED */
#else /* DUDECT_IMPLEMENTATION */
#undef DUDECT_IMPLEMENTATION
#define DUDECT_IMPLEMENTATION
#define DUDECT_TRACE (0)
  Online Welch's t-test
  see https://en.wikipedia.org/wiki/Welch%27s_t-test
static int64_t percentile(int64_t *a_sorted, double which, size_t size) {
 set different thresholds for cropping measurements.
static void prepare_percentiles(dudect_ctx_t *ctx) {
  for (size_t i = 0; i < DUDECT_NUMBER_PERCENTILES; i++) {
    ctx->percentiles[i] = percentile(
        ctx->exec_times, 1 - (pow(0.5, 10 * (double)(i + 1) / DUDECT_NUMBER_PERCENTILES)),
// threshold values for Welch's t-test
#define t_threshold_bananas 500 // test failed, with overwhelming probability
#define t_threshold_moderate                                                   \
  10 // test failed. Pankaj likes 4.5 but let's be more lenient
    // t-test on cropped execution times, for several cropping thresholds.
    for (size_t crop_index = 0; crop_index < DUDECT_NUMBER_PERCENTILES; crop_index++) {
      if (difference < ctx->percentiles[crop_index]) {
        t_push(ctx->ttest_ctxs[crop_index + 1], difference, ctx->classes[i]);
      t_push(ctx->ttest_ctxs[1 + DUDECT_NUMBER_PERCENTILES], centered * centered, ctx->classes[i]);
#if DUDECT_TRACE
  if (x->n[0] > DUDECT_ENOUGH_MEASUREMENTS) {
#endif /* DUDECT_TRACE */
  for (size_t i = 0; i < DUDECT_TESTS; i++) {
    if (ctx->ttest_ctxs[i]->n[0] > DUDECT_ENOUGH_MEASUREMENTS) {
  #if DUDECT_TRACE
  for (size_t i = 0; i < DUDECT_TESTS; i++) {
  printf("t-test on cropped measurements\n");
  for (size_t i = 0; i < DUDECT_NUMBER_PERCENTILES; i++) {
  report_test(ctx->ttest_ctxs[1 + DUDECT_NUMBER_PERCENTILES]);
  #endif /* DUDECT_TRACE */
  if (number_traces_max_t < DUDECT_ENOUGH_MEASUREMENTS) {
    printf("not enough measurements (%.0f still to go).\n", DUDECT_ENOUGH_MEASUREMENTS-number_traces_max_t);
    return DUDECT_NO_LEAKAGE_EVIDENCE_YET;
  if (max_t > t_threshold_bananas) {
    return DUDECT_LEAKAGE_FOUND;
  if (max_t > t_threshold_moderate) {
    return DUDECT_LEAKAGE_FOUND;
  if (max_t < t_threshold_moderate) {
  return DUDECT_NO_LEAKAGE_EVIDENCE_YET;
  bool first_time = ctx->percentiles[DUDECT_NUMBER_PERCENTILES - 1] == 0;
  dudect_state_t ret = DUDECT_NO_LEAKAGE_EVIDENCE_YET;
    prepare_percentiles(ctx);
  for (int i = 0; i < DUDECT_TESTS; i++) {
  ctx->percentiles = (int64_t*) calloc(DUDECT_NUMBER_PERCENTILES, sizeof(int64_t));
  assert(ctx->percentiles);
  for (int i = 0; i < DUDECT_TESTS; i++) {
  free(ctx->percentiles);
#endif /* DUDECT_IMPLEMENTATION */
```

---

## Part II: Minerva — The Curse of ECDSA Nonces (`https://minerva.crocs.fi.muni.cz/`)

Minerva
[Minerva](#)
[Affected](#affected)
[Secure](#secure-impl)
[Q&A](#qa)
[PoC](#poc)
[Details](#details)
[Leakage](#details-leakage)
[Hidden Number Problem](#details-hnp)
[Attack improvements](#details-improvements)
[Root causes](#details-reasons)
[Disclosure](#disclosure)
[Team](#team)
[Updates](#timeline)
[Media](#media)
[Acknowledgements](#acknowledgements)
[References](#references)

![Minerva: Leaky loops](assets/img/Leaky_loops_mid.webp)

[![CRoCS logo](assets/img/crocs.svg)](https://crocs.fi.muni.cz "Visit the CRoCS website")

This page describes our discovery of a group of side-channel vulnerabilities in implementations of
ECDSA
in programmable smart cards and cryptographic software libraries. Our attack allows for practical
recovery of the long-term private key. We have found implementations which leak
the bit-length of the scalar during scalar multiplication on an elliptic curve. This leakage might seem minuscule
as the bit-length presents a very small amount of information present in the scalar. However, in the case of
ECDSA signature generation, the leaked bit-length of the random
nonce is enough for full recovery of the private key used after observing a few hundreds to a few thousands of signatures
on known messages, due to the application of lattice techniques.

We have verified our attack against
an Athena IDProtect card, running on an Inside Secure AT90SC chip,
for more affected devices see the [next section](#affected). The attack required 2100
signatures to recover the private key on the standard secp256r1 curve, using an off-the-shelf
smart card reader, running on an ordinary Linux laptop with a runtime of a few minutes after the collection of
signatures. The total time for the attack, including the collection of signatures was around 30 minutes.

We propose two new methods to recover the full private key
requiring just 500 signatures for simulated leakage data, 1200 for real cryptographic
library data, and 2100 for smartcard data. Our attack and proof-of-concept code is inspired by the method of [Brumley & Tuveri [3]](#remote),
for more details, see the [section](#details) on the attack.

The paper, containing our improvements and systematic analysis of lattice attacks on ECDSA appeared at CHES 2020.
The paper also received the Best Paper Award at CHES 2020! ![](assets/img/tada.png)

[Pre-print](assets/Minerva.pdf)

[ePrint](https://eprint.iacr.org/2020/728)

[TCHES 2020](https://tches.iacr.org/index.php/TCHES/article/view/8684)

[Code & data](https://github.com/crocs-muni/minerva)

```
@article{tches2020-Minerva,
  author    = {Jan Jancar and Vladimir Sedlacek and Petr Svenda and Marek Sys},
  title     = {Minerva: The curse of {ECDSA} nonces (Systematic analysis of lattice
               attacks on noisy leakage of bit-length of {ECDSA} nonces)},
  journal   = {IACR Transactions on Cryptographic Hardware and Embedded Systems},
  volume    = {2020},
  number    = {4},
  pages     = {281--308},
  year      = {2020},
  doi       = {10.13154/tches.v2020.i4.281-308}
}
```

**Primary contact:** Jan Jancar ENABLE@JAVASCRIPT

**Update** Added a [list](#secure-impl) of libraries and cards tested and deemed not vulnerable.

**Update** This page originally claimed an attack also applicable to EdDSA, due to the leakage
also being present in the EdDSA implementation in libgcrypt. However, an attack path for
EdDSA is not clear, as the leakage does not represent the bit-length of the random nonce modulo the curve order,
but a full SHA-512 bit hash. Without the implementation reducing this modulo the curve order (which is not required by the protocol),
the leakage does not seem to be exploitable. We have thus removed EdDSA mentions from this page.

### Affected devices and libraries

We have tested our attack on an Athena IDProtect card with CPLC data `010b.0352.0005`.
We further believe the following devices and cryptographic libraries to be affected:

#### Devices

* Athena IDProtect with card CPLC data:
   [leakage plots](#leakage-athena-head "Navigate to leakage plots.") [CVE-2019-15809](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2019-15809)
  + `010b.0352.0005`: FIPS 140-2 certificate [1711](https://csrc.nist.gov/Projects/cryptographic-module-validation-program/Certificate/1711), CC certificate [ANSSI-CC-2012/23](https://www.ssi.gouv.fr/certification_cc/athena-os755idprotect-v6-sscd/) (tested)
  + `010e.1245.0002`: FIPS 140-2 certificate [1749](https://csrc.nist.gov/Projects/cryptographic-module-validation-program/Certificate/1749)
  + `0106.0130.0401`: FIPS 140-2 certificate [1750](https://csrc.nist.gov/Projects/cryptographic-module-validation-program/Certificate/1750)
  + `010e.1245.0002`: FIPS 140-2 certificate [1764](https://csrc.nist.gov/Projects/cryptographic-module-validation-program/Certificate/1764)

#### Likely affected devices

* Valid S/A IDflex V with card CPLC data:
  + `010b.0352.0005`: FIPS 140-2 certificate [1781](https://csrc.nist.gov/Projects/Cryptographic-Module-Validation-Program/Certificate/1781) (assumed, not tested)
* SafeNet eToken 4300 with card CPLC data:
  + `010e.1245.0002`: FIPS 140-2 certificate [1800](https://csrc.nist.gov/Projects/Cryptographic-Module-Validation-Program/Certificate/1800) (assumed, not tested)
* TecSec Armored Card with card CPLC data:
  + `010e.0264.0001`: FIPS 140-2 certificate [1986](https://csrc.nist.gov/Projects/Cryptographic-Module-Validation-Program/Certificate/1986) (assumed, not tested)
  + `0108.0264.0001`: FIPS 140-2 certificate [1992](https://csrc.nist.gov/Projects/Cryptographic-Module-Validation-Program/Certificate/1992) (assumed, not tested)

#### Libraries

* libgcrypt:
   [leakage
  plots](#leakage-gcrypt-head "Navigate to leakage plots.") [CVE-2019-13627](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2019-13627) [source](https://git.gnupg.org/cgi-bin/gitweb.cgi?p=libgcrypt.git;a=blob;f=mpi/ec.c;h=89077cd94b4647a2a432f117c28d848f114fd68d;hb=refs/tags/libgcrypt-1.8.4#l1312) [fix](https://git.gnupg.org/cgi-bin/gitweb.cgi?p=libgcrypt.git;a=commit;h=b9577f7c89b4327edc09f2231bc8b31521102c79)
  + ECDSA: all versions including 1.8.4, introduced in 1.3.0, fixed in 1.8.5
  + ~~EdDSA: all versions including 1.8.4, introduced in 1.6.0, fixed in 1.8.5~~
    **Update**: The EdDSA scalar multiplication code in libgcrypt was leaking, however due to the way it was used, it was likely not exploitable.
    It did not reduce the scalar which was a SHA512 digest by the curve order, but used the digest directly, thus the leakage did not represent the bit-length of the reduced scalar.
    Thanks to Daniel J. Bernstein for the note.
* wolfSSL/wolfCrypt:
   [leakage plots](#leakage-wolfcrypt-head "Navigate to leakage plots.") [CVE-2019-13628](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2019-13628) [source](https://github.com/wolfSSL/wolfssl/blob/21f2beca9f320199fcea4a96df3e19967804144b/wolfcrypt/src/ecc.c#L2774) [fix](https://github.com/wolfSSL/wolfssl/pull/2353)
  + ECDSA: all versions including 4.0.0, fixed in 4.1.0
    The leakage in wolfSSL/wolfCrypt is minuscule and would be very hard to exploit.
* MatrixSSL:
   [leakage plots](#leakage-matrixssl-head "Navigate to leakage plots.") [CVE-2019-13629](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2019-13629) [source](https://github.com/matrixssl/matrixssl/blob/91fd0f130294629fe6f17078c5306af42ca6cfa5/crypto/pubkey/ecc_math.c#L209) no fix
  + ECDSA: all versions including 4.2.1
* SunEC/OpenJDK/Oracle JDK:
   [leakage
  plots](#leakage-sunec-head "Navigate to leakage plots.") [CVE-2019-2894](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2019-2894) [source](http://hg.openjdk.java.net/jdk/jdk13/file/31b7274c7b9e/src/jdk.crypto.ec/share/native/libsunec/impl/ec2_mont.c#l225) no fix [our patch](assets/jdk.patch)
  + ECDSA over binary field curves: all versions including JDK 12, introduced in JDK 7
* Crypto++:
   [leakage
  plots](#leakage-cryptopp-head "Navigate to leakage plots.") [CVE-2019-14318](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2019-14318) [fix](https://github.com/weidai11/cryptopp/commit/f68f00f5601f6e4aade302e92cb1a7f8e85c250f)
  + ECDSA over binary field curves: all versions including 8.2.0
  + ECDSA over prime field curves: all versions including 8.2.0, significantly smaller leakage.
* GnuTLS:
  [CVE-2024-28834](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2024-28834)
  + ECDSA on secp521r1: Found and reported by [Alicja Kario and George Pantelakis](https://gitlab.com/gnutls/gnutls/-/issues/1516) (04.12.2023).

#### Other software

* jsrsasign:  [source](https://github.com/kjur/jsrsasign) [fix](https://github.com/kjur/jsrsasign/commit/9dcb89c57408a3d4b5b66aa9138426bd92819e73) 2015 stars, 7406 uses
* elliptic:  [source](https://github.com/indutny/elliptic/) 875 stars, 2 670 640 uses
* python-ecdsa:  [source](https://github.com/warner/python-ecdsa) [CVE-2024-23342](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2024-23342) 497 stars
* easy-ecc:  [source](https://github.com/esxgx/easy-ecc/) 122 stars
* fastecdsa:  [source](https://github.com/AntonKueltz/fastecdsa) 100 stars
* ruby\_ecdsa:  [source](https://github.com/DavidEGrayson/ruby_ecdsa) 78 stars

We believe all of the cards above are affected because they share a common ECDSA component (FIPS
module
[214](https://csrc.nist.gov/Projects/Cryptographic-Algorithm-Validation-Program/details?source=ECDSA&number=214))
, which is described as Athena OS755 ECDSA2 Component on
Inside Secure AT90SC A1.0 (Firmware). We have tested the vulnerability only on the Athena IDProtect card with CPLC data
`010b.0352.0005` and ATR
`3bd518ff8191fe1fc38073c8211309`.

We believe that the source of the vulnerability of the aforementioned cards utilizing the Athena ECDSA component is
the Atmel Toolbox 00.03.11.05 with the Common Criteria certificate DCSSI-CC-2009/11
([security target](https://commoncriteriaportal.org/files/epfiles/dcssi-cible2009_11en.pdf),
[certification report](https://commoncriteriaportal.org/files/epfiles/dcssi-2009_11fr.pdf), [info page](https://www.ssi.gouv.fr/certification_cc/bibliotheque-cryptographique-atmel-toolbox-00-03-11-05/)).
The security target states the following under security functions (on pages 48 and 49):

```
- M10.6 the TSF shall provide digital signature confirming to EC-DSA standard.
    - Secure digital signature generate
    - Secure digital signature verify
    - Fast digital signature generate (see note*)
    - Fast digital signature verify (see note*)
