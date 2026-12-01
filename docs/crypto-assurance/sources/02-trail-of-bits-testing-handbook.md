---
source_id: SRC-02
title: "Trail of Bits Application Security Testing Handbook — Cryptography, Constant-Time Analysis & Memory Zeroization"
authors: "Trail of Bits"
urls:
  - "https://appsec.guide/docs/crypto/"
  - "https://appsec.guide/docs/crypto/wycheproof/"
  - "https://appsec.guide/docs/crypto/constant_time_tool/"
  - "https://appsec.guide/docs/crypto/constant_time_tool/dudect/"
  - "https://appsec.guide/docs/crypto/constant_time_tool/timecop/"
  - "https://appsec.guide/docs/languages/rust/memory-zeroization/"
captured_at: "2026-12-01"
fetched_via: "scrapling extract get --ai-targeted"
---

## Wycheproof

Source: `https://appsec.guide/docs/crypto/wycheproof/`

* [Overview](#overview)
* [Repository Structure](#repository-structure)
* [Test Vector Structure](#test-vector-structure)
* [Test files](#test-files)
  + [Test Groups](#test-groups)
  + [Test Vectors](#test-vectors)
* [CI Setup](#ci-setup)
  + [Git Submodule](#git-submodule)
  + [Fetching test vectors](#fetching-test-vectors)
* [Ideal Use Case](#ideal-use-case)
* [Real-world examples](#real-world-examples)
  + [Case study: elliptic npm](#case-study-elliptic-npm)

Wycheproof
===========================

[Wycheproof](https://github.com/C2SP/wycheproof) is an extensive collection of test vectors designed to verify the correctness and test against known attacks for existing cryptographic algorithms.
Originally developed by Google, Wycheproof is a community-managed project where contributors can add test vectors for specific cryptographic constructions.

Overview
-----------------------

Wycheproof provides sets of test vectors to uncover known vulnerabilities in cryptographic implementations.
It supports a wide range of cryptographic algorithms, including:

* AES-GCM
* ChaCha20-Poly1305
* ECDH
* RSA

and many more.

All test vectors are stored in the official
[GitHub repository](https://github.com/C2SP/wycheproof).
The vector files can be found in the `testvectors_v1` folder and corresponding JSON schemas files are in the `schemas` folder.

The test vectors, stored in JSON-encoded files, can be used as input in a testing harness to verify the correctness of a cryptographic implementation by comparing the actual output to the expected output specified in the test vector. The
[JSON schema](https://json-schema.org/) files describe the structure of the test vectors.

To use the test vectors provided by Wycheproof, integrate them into the testing procedures of the cryptographic library you want to test by writing a testing harness.
This testing harness should parse the JSON file for the specific construction and use the inputs and expected outputs from each test vector to verify the implementation.
In some cases it may be easiest to generate a language-specific representation of the JSON data using the JSON schema files, e.g. with tools like
[omissis/go-jsonschema](https://github.com/omissis/go-jsonschema).

Repository Structure
-----------------------------------------------

The Wycheproof repository is structured as follows:

```
┣ 📜 README.md       : Project overview
┣ 📂 doc             : Documentation
┣ 📂 schemas         : Test vector schemas
┗ 📂 testvectors_v1  : Test vectors
```

For most developers, the essential folders are `schemas` and `testvectors_v1` as they contain all the schemas and JSON-encoded test vectors.
The structure of the two folders and how each test file is structured are explained below.

Test Vector Structure
-------------------------------------------------

Each JSON test file tests a specific cryptographic construction, such as AES-GCM for example.
Each JSON file consists of multiple *test groups*, and each test group contains multiple test vectors.
For example, for AES-GCM, all test vectors are stored in `aes_gcm_test.json`, comprising 44 test groups and 316 test vectors.

```
📂 testvectors_v1
┣ 📜 aes_gcm_test.json
┃   ┣━━ test group 1
┃   ┃   ┣━━ test vector 1
┃   ┃   ┣━━ test vector ...
┃   ┃   ┗━━ test vector 67
┃   ┣━━ test group ...
┃   ┃   ┗━━ test vector ...
┃   ┗━━ test group 44
┃       ┣━━ test vector 315
┃       ┗━━ test vector 316
┣ 📜 ecdh_secp256k1_test.json
┃   ┣━━ test group 1
┃   ┃   ┣━━ test vector 1
┃   ┃   ┣━━ ...
...
```

The visualization above shows an example of how the `testvectors_v1` folder structures different cryptographic algorithms like **AES-GCM** and **ECDH** into different files.
Each file contains multiple test groups, and each test group contains multiple test vectors.
The following describes in greater detail how each test file is structured and the commonalities between test files of different constructions.

Test files
---------------------------

A test file stores all test vectors used to test a cryptographic algorithm.
All test files share common attributes:

```
"algorithm"         : The name of the algorithm tested
"schema"            : The JSON schema which can be found in the `schema` folder at the root of the Wycheproof project
"numberOfTests"     : The total number of test vectors inside this file
"header"            : More detailed description of the intended of the test vectors present in the current file
"notes"             : Provides a more in depth explanation of different flags present in each test vector
"testGroups"        : An array of one or multiple test groups
```

### Test Groups

Test groups group sets of tests based on shared attributes, such as key sizes, IV sizes, public keys, or curves.
This classification allows for the extraction of tests that meet specific criteria relevant to the construction being tested.

### Test Vectors

Each test vector includes all necessary inputs and expected outputs for a specific cryptographic algorithm.
While the structure varies between different algorithms, all test vectors share certain attributes:

#### Shared Attributes

Wycheproof test vectors contain certain attributes which are present in all test vectors.
The commonalities between all test vectors are four fields:

* `tcId`: A unique identifier for the test vector within a file.
* `comment`: Additional information about the test cases.
* `flags`: Descriptions of specific test case types and their potential dangers, referenced in the `notes` field.
* `result`: If the test should succeed or not.

The `result` field is important and can take three different values:

* **valid**: Test case should succeed.
* **acceptable**: Test case is allowed to succeed but contains some non ideal attributes. Ideally this test case should fail but it is acceptable if it passes.
* **invalid**: Test case should fail.

#### Unique Attributes

Unique attributes are specific to the inputs and outputs of the tested cryptographic algorithm.
For instance, AES-GCM tests include `key`, `iv`, `aad`, `msg`, `ct`, and `tag`, while the test for ECDH for secp256k1 includes `public`, `private`, and `shared`.

CI Setup
-----------------------

Over time, Wycheproof might add new test vectors to existing test files.
This greatly benefits developers as they only need to write the testing harness once and profit from new test vectors added without needing additional work. Therefore, it is recommended to ensure that the test vectors used inside the testing harness are kept up to date.
We recommend adding Wycheproof as a submodule to the GitHub repository.
If this is not possible, we also provide a simple script fetching specific test vectors from the Wycheproof repository.

For some language ecosystems, Wycheproof is available as a package. For example, for PHP
[via packagist](https://packagist.org/packages/c2sp/wycheproof) and for Go as a
[go.mod module with an embedded FS](https://github.com/C2SP/wycheproof/blob/main/testvectors.go).

### Git Submodule

Adding Wycheproof as a git submodule will ensure that you can automatically use new test vectors added to the construction under test.

```
git submodule add git@github.com:C2SP/wycheproof.git
```

### Fetching test vectors

*(Truncated; see upstream URL for full examples.)*

---

## Constant-Time Analysis Tooling

Source: `https://appsec.guide/docs/crypto/constant_time_tool/`

* [Background](#background)
  + [Common constant time violation patterns](#common-constant-time-violation-patterns)
  + [Example: Modular Exponentiation Timing Attacks](#example-modular-exponentiation-timing-attacks)
* [Constant Time Tooling](#constant-time-tooling)
  + [Formal Tools](#formal-tools)
  + [Symbolic tools](#symbolic-tools)
  + [Dynamic Tools](#dynamic-tools)
  + [Statistical Tools](#statistical-tools)
* [Further Reading](#further-reading)

Constant time analysis tooling
===================================================================

Timing attacks are side channels that exploit variations in execution time to extract secret information.

Unlike cryptanalysis, which seeks to find weaknesses and break the theoretical security guarantees of a cryptographic protocol, timing attacks leverage implementation flaws in specific protocols. While specific cryptographic constructions, such as asymmetric cryptography, may be more vulnerable to timing attacks, this vector can affect any cryptographic implementation.

To mitigate timing attacks, it is best practice to ensure implementations are constant-time, meaning the execution time of cryptographic functions should remain constant regardless of the input. In practice, one should ensure that **the code path and any memory accesses are independent of secret data**. Not all timing differences are exploitable, but removing any differences ensures the security of the implementation. To ensure that an implementation is constant-time, cryptography practitioners have developed various tools to detect non-constant-time code.

This entry is divided into two sections.
The first provides
[background](#background) information on timing attacks and a concrete
[example](#example-modular-exponentiation-timing-attacks).
The second section focuses on different
[tools](#constant-time-tooling) practitioners can use to check if an implementation is constant time and categorizes them into four distinct classes, each with its advantages and limitations.

Background
---------------------------

Timing attacks on cryptographic implementations were introduced by
[Kocher](https://paulkocher.com/doc/TimingAttacks.pdf) in 1996. Over the years, various researchers have expanded on these attacks. Notably,
[Schindler](https://link.springer.com/content/pdf/10.1007/3-540-44499-8_8.pdf) demonstrated attacks on RSA implementations, which used a specific optimization improvement, and in 2003, Brumley and Boneh published
[Remote Timing Attacks are Practical](https://www.usenix.org/legacy/events/sec03/tech/brumley/brumley.pdf), successfully extracting secret keys from OpenSSL. Also, symmetric ciphers like AES can be vulnerable to timing attacks, as shown in
[Cache-timing attacks on AES](https://cr.yp.to/antiforgery/cachetiming-20050414.pdf).
More recently, the post-quantum algorithm Kyber was found to have timing vulnerabilities in its official implementation, dubbed
[KyberSlash](https://eprint.iacr.org/2024/1049.pdf). The
[CWE-385](https://cwe.mitre.org/data/definitions/385.html) catalog tracks timing vulnerabilities found in implementations.

Generally, to exploit a timing attack, two key prerequisites must be met:

1. Access to an oracle allowing sufficient queries.
2. A timing dependency between the secret and attacker-controlled data

The number of queries needed depends on the severity of the timing leakage. If the timing leakage signal is strong relative to the noise introduced by all other instructions or network latency, a few measurements may suffice; otherwise, millions might be needed. Timing dependencies occur due to differences in execution traces or instruction timings.

### Common constant time violation patterns

The four most common patterns that violate the constant time property stem from these four patterns, which are all dependent on secret data:

```
// 1. Conditional jumps
if(secret == 1):
{
...
}
while(secret > 0)
{
...
}

// 2. Array access
lookup_table[secret];

// 3. Integer division (processor dependent)
data = secret / m;

// 4. Shift operation (processor dependent)
data = a << secret;
```

When writing code that performs any operation using secret data, one should consider these four patterns and aim to avoid them.

**Conditional jumps** result in executing different instructions and generally lead to the most significant time differences out of the four patterns. Making the program’s execution flow dependent on secret data will lead to vast timing differences, depending on how different the two branches are.

**Array access** and more general memory access, dependent on secret data, can be used to extract the indexing value due to timing differences when accessing memory locations. These timing differences primarily stem from the utilization of caches and whether or not a given value is inside the cache. Ciphers like AES, which use substitution tables dependent on secret data, are suitable for this attack even over the network, as demonstrated here
[Cache-timing attacks on AES](https://cr.yp.to/antiforgery/cachetiming-20050414.pdf).

**Integer division and shift operations** can leak the secret if the divisor or the amount by which the value is shifted depends on secret data.
These operations can leak the secret data depending on the CPU architecture or compiler used.

In cases where it is impossible to avoid these patterns because the cryptographic algorithm requires them, one should employ
[masking techniques](https://link.springer.com/chapter/10.1007/978-3-642-38348-9_9) to remove or reduce any correlation between the execution time and the secret data.

The next section will illustrate how timing attacks on modular exponentiation exploit conditional jumps.

### Example: Modular Exponentiation Timing Attacks

[Kocher](https://paulkocher.com/doc/TimingAttacks.pdf) showed that algorithms used to calculate modular exponentiation are susceptible to timing attacks.
Popular cryptographic systems like **RSA** and **Diffie-Hellman** use modular exponentiation, so this vulnerability poses a significant security risk.
In RSA, for example, decryption involves raising the ciphertext \(ct\) to the secret exponent \(d\) modulo the public modulus \(N\):

$$
ct^{d} \mod{N}
$$

If an attacker can query the decryption function with different values for \(ct\) under the same secret exponent \(d\), they may deduce the value of \(d\) based on the time taken for the computations.
Since modular exponentiation is computationally intensive and widely used, optimizing this operation can greatly enhance performance.
One such optimization, known as *exponentiation by squaring* or the *right-to-left binary method*, reduces the number of multiplications to \(\log{d}\).

$$
\begin{flalign}
& \textbf{Input: } \text{base }y,\text{exponent } d=\{d\_n,\cdots,d\_0\}\_2,\text{modulus } N \\
&r = 1 \\
&\textbf{for } i=|n| \text{ downto } 0: \\
&\quad\textbf{if } d\_i == 1: \\
&\quad\quad r = r \* y \mod{N} \\
&\quad y = y \* y \mod{N} \\
&\textbf{return }r
\end{flalign}
$$

*(Truncated; see upstream URL for full examples.)*

---

## Dudect

Source: `https://appsec.guide/docs/crypto/constant_time_tool/dudect/`

* [Overview](#overview)
* [Setup](#setup)
* [Working with Dudect](#working-with-dudect)
  + [Do One Computation](#do-one-computation)
  + [Prepare Inputs](#prepare-inputs)
  + [Dudect Loop](#dudect-loop)
* [Improving Measurement Accuracy](#improving-measurement-accuracy)
* [Template](#template)
  + [CI Setup](#ci-setup)
* [Limitations](#limitations)

Dudect
===================

Overview
-----------------------

[Dudect](https://github.com/oreparaz/dudect/) is a statistical constant-time analysis tool that measures the execution time of a specific *code section* for two *input classes* and aims to find the statical difference between the measurements of the two classes.
If the timing measurements for the two input classes deviate from one another, it would suggest that the code is dependent on the input and, therefore, not constant time.
The two most commonly used input classes are:

1. **Fixed input class**: \(\mathbf{A}=\{a,a,\cdots,a\}, |A|=n\)
2. **Random input class**: \(\mathbf{B}=\{b\_1,b\_2,\cdots,b\_n\},|B|=n\)

The code section under analysis receives an input \(i \in \{\mathbf{A}, \mathbf{B}\}\), chosen randomly.
Dudect performs multiple timing measurements, grouping them based on the input class \(\{\mathbf{A},\mathbf{B}\}\) of the input \(i\).
After collecting a user-specified number of measurements, a
[Welch’s t-test](https://en.wikipedia.org/wiki/Welch%27s_t-test) evaluates the differences between the two measurement sets.
If there is a significant difference, the t-value will reflect this, indicating that the code’s execution time varies based on the input.

Setup
-----------------

Dudect currently supports x86 architecture and has a
[pull request](https://github.com/oreparaz/dudect/pull/36) for ARM-based architectures.
To start using Dudect, include the header file `dudect.h`, which defines all internal functions.

```
#define DUDECT_IMPLEMENTATION
#include "dudect.h"
```

Since Dudect uses the C math library `<math.h>`, the compiler must link the library with the `-lm` flag.

gcc

```
gcc -lm ct_test.c -o ct_test
```

clang

```
clang -lm ct_test.c -o ct_test
```

Now, the compiler will link all the required files but will fail due to two functions that need to be implemented by the user.
The following explains what these two functions do and how to configure Dudect.

Working with Dudect
---------------------------------------------

Dudect measures the execution time of a specific code section using different inputs.
It requires two main pieces of information:

1. What code section should be measured? \(\rightarrow\) `do_one_computation`
2. What input should be provided to the code? \(\rightarrow\) `prepare_inputs`

### Do One Computation

All code specified inside the `do_one_computation` function is timed by Dudect.

```
uint8_t do_one_computation(uint8_t *data) {
    ...
}
```

Dudect executes this function multiple times with input data from one of the input classes chosen randomly.

### Prepare Inputs

The input provided to the computation function is implemented inside the `prepare_inputs` function and is precomputed in bulk instead of calling it every time before timing `do_one_computation`.

```
void prepare_inputs(dudect_config_t *c, uint8_t *input_data, uint8_t *classes){
    for (size_t i = 0; i < c->number_measurements; i++) {
        classes[i] = randombit();
        uint8_t *input = input_data + (size_t)i * c->chunk_size;
        if (classes[i] == 0) {
            ... // Input class A
        } else {
            ... // Input class B
        }
    }
}
```

All input data is stored sequentially in the `input_data` array, and the class of each input is randomly determined.
Dudect uses this data as input for the `do_one_computation` function.
During the Welch’s t-test, Dudect needs to know which input belongs to which input class.
Therefore, the `classes` array contains 1 or 0 to indicate the input class, aiding in the t-test analysis.

Lastly, configure Dudect with the size required of each individual input and the number of measurements performed per iteration.

```
dudect_config_t config = {
    .chunk_size = /* Size of a single input */,
    .number_measurements = ...,
};
dudect_ctx_t ctx;
dudect_init(&ctx, &config);
```

The `dudect_init(&ctx, &config);` function allocates all necessary memory regions for storing input data, timing measurements, etc.

### Dudect Loop

To capture timing measurements, `dudect_main(&ctx)` is called, which:

1. Precomputes all inputs by calling `prepare_inputs` and storing them in the continuous `ctx->input_data` array.
2. Executes and times the `do_one_computation` function `number_measurements` number of times.
3. Continuously updates and prints statistics of the collected measurements.

The function `dudect_main` must be called at least twice to calibrate the thresholds.
It can be run in an endless loop until significant differences are detected.

```
int run_test(void) {
    ...
    dudect_state_t state = DUDECT_NO_LEAKAGE_EVIDENCE_YET;
    while (state == DUDECT_NO_LEAKAGE_EVIDENCE_YET) {
        state = dudect_main(&ctx);
    }
    dudect_free(&ctx);
    return (int)state;
}
```

Use the `timeout` command to run the process for a specified time.

```
timeout <NumberOfSeconds> ./ct_test
```

Dudect calculates new statistics using the t-test after each iteration and reports them, e.g.:

```
meas:    1.20 M, max t:   +1.61, max tau: 1.47e-03, (5/tau)^2: 1.16e+07. For the moment, maybe constant time.
```

A high absolute `t-value` suggests possible timing variance, which implies data-dependent execution paths.
If Dudect consistently reports that the measurements are `maybe constant time`, it means that the timing differences detected are not statistically significant.

Improving Measurement Accuracy
-------------------------------------------------------------------

To ensure Dudect detects potential timing leakages, it is crucial to reduce noise that might overshadow timing differences between the input classes.
Dudect statistically removes outlier measurements, but many measurements may still be necessary.
Precise measurements can help reduce the time needed to detect leakages.
To improve the accuracy of the collected measurements, it is recommended to:

**Reduce Code Noise**:
Only run the specific function you want to test, avoiding operations that may add overhead, such as *key generation* or *cipher initialization*.

**Reduce Operating System Noise**:
For precise measurements, especially in short code sections, reduce noise from the operating system.
One can **pin the process to a CPU core** and **isolate this core** to reduce the noise.
Doing so will reduce the number of context switches performed during the execution, providing more consistent and accurate measurements.

Use the `taskset` command to pin the process to a core:

```
taskset -c 2 ./ct_test
```

Avoid cores 0 and 1, as the OS often uses them for other tasks.
Pinning a task prevents performance costs associated with cache invalidation during process execution on different CPUs.
For further noise reduction, consider setting specific kernel boot parameters.
More information can be found in this
[guide](https://manuel.bernhardt.io/posts/2023-11-16-core-pinning/).

Template
-----------------------

Dudect provides
[example code](https://github.com/oreparaz/dudect/tree/master/examples) for AES and other ciphers, which is a good starting point.
The following is a simple template that can be used to start:

*(Truncated; see upstream URL for full examples.)*

---

## Timecop

Source: `https://appsec.guide/docs/crypto/constant_time_tool/timecop/`

* [Overview](#overview)
* [Setup](#setup)
* [Valgrind Background](#valgrind-background)
  + [Uninitialized Variables](#uninitialized-variables)
* [Timecop Macros](#timecop-macros)
* [Example](#example)
  + [Valgrind Debugging with GDB Integration](#valgrind-debugging-with-gdb-integration)
* [Limitations](#limitations)

Timecop (~~Valgrind~~)
=============================================

[Timecop](https://post-apocalyptic-crypto.org/timecop/) is a wrapper around
[Valgrind](https://valgrind.org/) designed to detect potential timing leaks dynamically.
It allows developers to mark memory regions as secret, and if during runtime, a branching instruction or memory access is performed that is dependent on the secret memory region, Valgrind will report the behavior, helping to identify timing vulnerabilities.

Overview
-----------------------

Timecop is a C macro wrapper around functions provided by Valgrind.

Setup
-----------------

To use Timecop, you must first install Valgrind.
Ensure your platform is supported by checking the
[supported platforms](https://valgrind.org/info/platforms.html).

Debian & Ubuntu

```
sudo apt-get install valgrind
```

Arch Linux

```
sudo pacman -S valgrind
```

Fedora

```
sudo yum -y install valgrind
```

Mac (Intel based)

```
brew install valgrind
```

Verify the installation with:

```
valgrind --version
```

After installing Valgrind, all that is needed is to include the header file `poison.h` of Timecop, which can be found
[here](https://post-apocalyptic-crypto.org/timecop/#source-code).

```
#include "poison.h"
```

Alternatively, use Valgrind’s memory-checking functions directly by including the `memcheck` library:

```
#include "valgrind/memcheck.h"

// VALGRIND_MAKE_MEM_UNDEFINED(addr, len)
// VALGRIND_MAKE_MEM_DEFINED(addr, len)
// VALGRIND_CHECK_MEM_IS_DEFINED(addr, len)
```

Valgrind Background
---------------------------------------------

Valgrind is a powerful tool that tracks memory operations during execution and reports violations such as memory leaks or use-after-free violations.
The effects of memory violations are often not directly apparent, making it difficult to detect them, which is why Valgrind has become a popular tool.
Valgrind works by running the binary on a synthetic CPU created by Valgrind and does not introduce any instrumentations during the compilation process.
Doing so allows it to run on any binary and makes debugging more straightforward, but it comes at the cost of runtime performance.

### Uninitialized Variables

One of the memory violations Valgrind can track is the usage of *uninitialized variables*.
For example:

```
int a;
```

Using the value of these uninitialized variables in languages like C corresponds to undefined behavior and should, therefore, be avoided.
Valgrind tracks the usage of uninitialized variables and allows them to propagate to other values and memory regions.
Once the program uses the uninitialized values for either:

* *Conditional jump*: Altering the execution trace
* *Move*: Altering the memory access patterns

Valgrind will issue a report.

Consider the following example of the propagation of uninitialized values:

```
1int main(){
2  int x;
3  int z[10] = {0};
4  int y = x + 1;
5  int a = z[y];
6  return 0;
7}
```

Running Valgrind on a binary with debug symbols enabled will generate a report pinpointing where uninitialized values are used.

```
$ valgrind --leak-check=full --show-leak-kinds=all --track-origins=yes ./main
...
==49626== Use of uninitialised value of size 8
==49626==    at 0x10916F: main (main.c:5)
==49626==  Uninitialised value was created by a stack allocation
==49626==    at 0x109139: main (main.c:1)
...
```

Timecop Macros
-----------------------------------

Timecop uses Valgrind’s capabilities to track uninitialized values as a proxy for detecting constant time violations. It uses Valgrind’s internal functionality to manually declare memory regions as undefined and wraps these internal functions in C macros.

It provides three C macros:

* `poison(addr, len)`: Marks the memory region from `[addr] <-> [addr+len]` as undefined. Valgrind will report any conditional jumps or memory accesses during runtime.
* `unpoison(addr, len)`: Undoes the poison operation by marking the memory region as defined.
* `is_poisoned(addr, len)`: Checks if any part of the memory region is poisoned.

Since many constant time violations occur due to memory access or control flow changes, which depend on a secret value, using Valgrind’s ability to track these operations can help developers find timing vulnerabilities.
Importantly, Valgrind does not report any other operations performed on the secret value, such as math operations.

Example
---------------------

Below is a simple example of a modular exponentiation operation used in RSA, which we described in the intro section.

```
 1#include <stdio.h>
 2#include "valgrind/memcheck.h"
 3
 4#define poison(addr, len) VALGRIND_MAKE_MEM_UNDEFINED(addr, len)
 5#define unpoison(addr, len) VALGRIND_MAKE_MEM_DEFINED(addr, len)
 6#define is_poisoned(addr, len) VALGRIND_CHECK_MEM_IS_DEFINED(addr, len)
 7
 8typedef unsigned long long ull;
 9
10ull mod_exp(ull y, ull d, ull n) {
11    ull r = 1;
12    y = y % n;
13    while (d > 0) {
14        if (d & 1) {
15            r = (r * y) % n;
16        }
17        y = (y * y) % n;
18        d >>= 1;
19    }
20    return r;
21}
22
23ull rsa_decrypt(ull ct, ull d, ull n) {
24    return mod_exp(ct, d, n);
25}
26
27int main() {
28    ull n = 3233;
29    ull d = 413;
30    ull ciphertext = 2790;
31    // Poison the memory location of the secret exponent d
32    poison(&d, sizeof(ull));
33    ull plaintext = rsa_decrypt(ciphertext, d, n);
34    unpoison(&d, sizeof(ull));
35
36    printf("pt: %llu\n", plaintext);
37    return 0;
38}
```

Poisoning the memory region of the private exponent `d` will mark this value as uninitialized, and Valgrind will report any branching or memory access based on the secret exponent `d`.
Valgrind correctly identifies the problematic lines of code where the timing assumptions are not met.

```
$ valgrind --leak-check=full --show-leak-kinds=all --track-origins=yes ./toy_example

==72317== Conditional jump or move depends on uninitialised value(s)
==72317==    at 0x40115D: mod_exp (toy_example.c:14)
==72317==    by 0x4011E4: rsa_decrypt (toy_example.c:25)
==72317==    by 0x4012B7: main (toy_example.c:34)
==72317==  Uninitialised value was created by a client request
==72317==    at 0x40128C: main (toy_example.c:33)
==72317==
==72317== Conditional jump or move depends on uninitialised value(s)
==72317==    at 0x40116F: mod_exp (toy_example.c:15)
==72317==    by 0x4011E4: rsa_decrypt (toy_example.c:25)
==72317==    by 0x4012B7: main (toy_example.c:34)
==72317==  Uninitialised value was created by a client request
==72317==    at 0x40128C: main (toy_example.c:33)
```

### Valgrind Debugging with GDB Integration

Valgrind integrates with
[GDB](https://www.sourceware.org/gdb/), automatically breaking on all errors found by Valgrind. It also abstracts away the process emulation layer of Valgrind itself, allowing for easy debugging.
For a more informative GDB experience, consider using
[pwndbg](https://github.com/pwndbg/pwndbg).

To start debugging run:

```
valgrind --vgdb=yes --vgdb-error=0 ./<binary>
```

*(Truncated; see upstream URL for full examples.)*

---

## Memory Zeroization

Source: `https://appsec.guide/docs/languages/rust/memory-zeroization/`

* [Pros and cons of different approaches](#pros-and-cons-of-different-approaches)
* [Security level 1: Use ZeroizeOnDrop (the common practice)](#security-level-1-use-zeroizeondrop-the-common-practice)
* [Security level 2: Zeroization target is not moved or moved explicitly](#security-level-2-zeroization-target-is-not-moved-or-moved-explicitly)
* [Security level 3: Tear down processes, allocators, and the stack intermittently](#security-level-3-tear-down-processes-allocators-and-the-stack-intermittently)

Rust memory zeroization
=====================================================

Zeroization in the presence of optimizing compilers is difficult. In Rust, it is particularly tricky because of the constraints the compiler imposes on memory management. The compiler can infer significant aliasing information that allows unexpected copies of secret data to appear on the stack. For example, consider the pitfall described in the blog post
[“A pitfall of Rust’s move/copy/drop semantics and zeroing data”](https://benma.github.io/2020/10/16/rust-zeroize-move.html).

There are three levels of “zeroization security” that can be considered, depending on the security goals.

Pros and cons of different approaches
---------------------------------------------------------------------------------

| Security level | Pros | Cons |
| --- | --- | --- |
| **1** | Provides concrete coding rules for ensuring that a value is zeroed before it is dropped; low coding overhead | Does not achieve guaranteed zeroization; allows compiler to make copies that are not explicitly zeroed |
| **2** | Prevents moves from creating copies or enforces that copies are explicit in the code | Cannot prevent explicit dereferences from creating copies on the stack; more coding overhead |
| **3** | No need to fight with the compiler; provides the best guarantees around data isolation; achieves a conceptually simple model of data’s lifetime and zeroization | Time-consuming to implement; resource-intensive at runtime; does not provide 100% certain memory zeroization because of possible hardware-level uncertainties |

> If you have implemented level 1 or level 2 controls, then use
> [our `zeroize-audit` skill](https://github.com/trailofbits/skills/tree/main/plugins/zeroize-audit)
> to find missing zeroizations and compiler-removed wipes.

Security level 1: Use ZeroizeOnDrop (the common practice)
----------------------------------------------------------------------------------------------------------------------

Roughly, the idea is to ensure that values are zeroed whenever they fall out of scope. The
[`zeroize`](https://docs.rs/zeroize/latest/zeroize/) crate is the most common way to achieve this goal. Deriving `#[derive(ZeroizeOnDrop)]` generates a `Drop` implementation whose `drop` method calls `zeroize` on each of the value’s fields (skipping any annotated with `#[zeroize(skip)]`) when the compiler drops that value; each field must itself implement `Zeroize` or `ZeroizeOnDrop`. This approach offers a simple model of zeroization where you do not fight the compiler and simply attempt to guarantee that each drop is covered by zeroization.

Unfortunately, moves can, and often do,
[create copies](https://benma.github.io/2020/10/16/rust-zeroize-move.html): a move is compiled to a `memcpy` in the general case, and the compiler does not zero the source. Additional copies can arise from stack spilling, ABI constraints, and optimizations of heap values (see the
[`zeroize` stack/heap zeroing notes](https://docs.rs/zeroize/latest/zeroize/#stackheap-zeroing-notes)).

A simple case of failed zeroization is shown below. A stack value implementing the `ZeroizeOnDrop` trait is moved to the heap (“leak A”): only the heap value is zeroized; the old copy of the secret may remain on the stack.

```
use zeroize::{Zeroize, ZeroizeOnDrop};

#[derive(Zeroize, ZeroizeOnDrop)]
struct Secret {
    key: [u8; 32],
}

fn mac(mut key: [u8; 32], msg: &[u8]) -> u8 {
    let mut tag = 0u8;
    for (i, &b) in msg.iter().enumerate() {
        key[i % 32] ^= b;
        tag ^= key[i % 32];
    }
    tag
}

fn main() {
    let s = Secret { key: [0xab; 32] };        // built on main's stack
    let stored = Box::new(s);                  // LEAK A: stack -> heap move
    let tag = mac(stored.key, b"hello world"); // LEAK B: by-value copy
    println!("tag={:02x}", tag);
}
```

> `Drop`-based zeroization is best-effort: running a destructor is not guaranteed. A `Drop` implementation (and therefore the zeroization it performs) is skipped by
> [`mem::forget`](https://doc.rust-lang.org/std/mem/fn.forget.html) and
> [`ManuallyDrop`](https://doc.rust-lang.org/std/mem/struct.ManuallyDrop.html), by values kept alive in reference cycles (`Rc`/`Arc`), by an
> [abort](https://doc.rust-lang.org/std/process/fn.abort.html) (including a panic during unwinding, or any panic under `panic = "abort"`), and by
> [`process::exit`](https://doc.rust-lang.org/std/process/fn.exit.html). Do not rely on `ZeroizeOnDrop` alone to erase secrets on abnormal termination.

Security level 2: Zeroization target is not moved or moved explicitly
------------------------------------------------------------------------------------------------------------------------------------------------

An alternative to the best-effort approach is to fight the compiler and attempt to guarantee that copies do not live in memory.

You can attempt to prevent spurious compiler-introduced copies created by moves by disallowing moves through the
[`Pin`](https://doc.rust-lang.org/std/pin/) type. Using `Pin` provides some compile-time safety, as shown in the example below. The “leak A” from level 1 is no longer possible (code won’t compile).

```
use std::{marker::PhantomPinned, pin::pin};

use zeroize::{Zeroize, ZeroizeOnDrop};

#[derive(Zeroize, ZeroizeOnDrop)]
struct Secret {
    key: [u8; 32],
    #[zeroize(skip)]
    _pin: PhantomPinned,
}

fn mac(mut key: [u8; 32], msg: &[u8]) -> u8 {
    let mut tag = 0u8;
    for (i, &b) in msg.iter().enumerate() {
        key[i % 32] ^= b;
        tag ^= key[i % 32];
    }
    tag
}

fn main() {
    let s = pin!(Secret { key: [0xab; 32], _pin: PhantomPinned });
    // The Level 1 leak no longer type-checks:
    //     let _stored = Box::new(*s);
    //            ^^ cannot move out of dereference of `Pin<&mut Secret>`
    let tag = mac(s.key, b"hello world"); // LEAK B: by-value copy
    println!("tag={:02x}", tag);
}
```

However, this approach still does not prevent unexpected copies of data from being created in the process’s memory. The example above still discloses a copy of the secret value on the stack (“leak B”), because of the by-value copy in the call to the `mac` function.

A more involved strategy is to use the
[`secrecy`](https://docs.rs/secrecy/latest/secrecy/) crate. It prevents accidental copies of secret data and makes any secret exposure explicit in the code.

```
use secrecy::{ExposeSecret, SecretBox};

fn mac(mut key: [u8; 32], msg: &[u8]) -> u8 {
    let mut tag = 0u8;
    for (i, &b) in msg.iter().enumerate() {
        key[i % 32] ^= b;
        tag ^= key[i % 32];
    }
    tag
}

fn main() {
    let s: SecretBox<[u8; 32]> = SecretBox::init_with_mut(|k| *k = [0xab; 32]);

*(Truncated; see upstream URL for full examples.)*
