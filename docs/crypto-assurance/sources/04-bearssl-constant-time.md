---
source_id: SRC-04
title: "BearSSL — Why Constant-Time Crypto? (Branches, Cache/Memory, Division/Mul, Compiler & Assembly)"
authors: "Thomas Pornin"
url: "https://www.bearssl.org/constanttime.html"
captured_at: "2026-12-01"
fetched_via: "scrapling extract get --ai-targeted"
---

* [Constant-Time Crypto](constanttime.html)

---

* + [Why Constant-Time Crypto?](#why-constant-time-crypto)
  + [Generic Tools](#generic-tools)
    - [Execution Model](#execution-model)
    - [Compiler Woes](#compiler-woes)
    - [C Code Snippets](#c-code-snippets)
    - [Bitslicing](#bitslicing)
  + [Constant-Time in BearSSL](#constant-time-in-bearssl)
    - [AES](#aes)
    - [DES](#des)
    - [GHASH (for GCM)](#ghash-for-gcm)
    - [ChaCha20](#chacha20)
    - [Poly1305](#poly1305)
    - [Hash functions](#hash-functions)
    - [HMAC](#hmac)
    - [CBC padding](#cbc-padding)
    - [RSA](#rsa)
    - [Elliptic Curves](#elliptic-curves)
  + [Future Developments](#future-developments)

---

* [Constant-Time Mul](ctmul.html)
* [Speed Benchmarks](speed.html)
* [Size Calculator](sizes.html)
* [BoarSSL and Twrch](boarssl.html)
* [TLS 1.3 Status](tls13.html)
* [Big Integer Design](bigint.html)
* [Extra Information](misc.html)
* [Contribute](contrib.html)

Why Constant-Time Crypto?
=========================

In 1996, Paul Kocher published a novel attack on RSA, specifically on RSA *implementations*, that extracted information on the private key by simply measuring the time taken by the private key operation on various inputs. It took a few years for people to accept the idea that such attacks were practical and could be enacted remotely on, for instance, an SSL server; see [this article](http://crypto.stanford.edu/~dabo/abstracts/ssl-timing.html) from Boneh and Brumley in 2003, who conclude that:

> Our results demonstrate that timing attacks against network servers are practical and therefore all security systems should defend against them.

Since then, many timing attacks have been demonstrated in lab conditions, against both symmetric and asymmetric cryptographic systems.

This requires a few comments. First, while timing attacks work well in research conditions, they are extremely rarely spotted in the wild (I am not aware of a single case). Timing attacks usually require many attempts to gather enough samples for statistics to reveal the sought timing difference; as such, they tend to be somewhat slow and not very discreet. This does not mean that timing attacks are not real or do not apply, only that the state of the security of many systems is such that typical attackers have easier, faster ways in.

Another important point is that when timing attacks apply, they are all-encompassing: if the context is such that secret information held in a system may leak through external timing measures, then *everything* the system does may be subject to such leaking. This is not limited to cryptographic algorithms. Research on timing attacks tends to focus on secret keys because keys are high-value targets (a key *concentrates* a lot of secrecy), and cryptographers talk mostly about cryptography; however, even if all cryptographic algorithms in your system are protected against timing attacks, you are not necessarily out of trouble in that respect. In BearSSL I am doing my part, by providing constant-time implementations for all operations that are relevant to SSL; but slapping a constant-time SSL implementation over existing software is not sufficient to achieve general timing immunity. This is only a good start.

Timing attacks are a subset of a more general class of attacks known as *side-channel attacks*. A computer system runs operations in a conceptual abstract machine, that takes some inputs and provides some outputs; side-channel attacks are all about exploiting the difference between that abstract model and the real thing. In the context of smart card security, for instance, power analysis attacks (in particular *Differential Power Analysis*, that compares power usage between successive runs) have proven to be a great threat. Timing attacks still have a special place in that they can be applied remotely, through a network, while all other side-channel leakages require the attacker to be physically close to its target.

**Constant-time implementations** are pieces of code that do not leak secret information through timing analysis. This is one of the two main ways to defeat timing attacks: since such attacks exploit differences in execution time that depend on secret elements, make it so that execution time does not depend on secret elements. Or, more precisely, that variations in execution time are *not correlated* with secret elements: execution time may still vary, but not in a way that can be traced back to any kind of value that you wish to keep secret, in particular (but not only) cryptographic keys.

The other main method is *masking*. For instance, in the case of RSA, the core operation is computing *m**d* mod *n*, for a messsage *m* (encrypted message to decrypt, or hashed and padded data to sign), modulus *n* (a public value) and private exponent *d*. Masking entails generating a random integer *r* modulo *n*, and really computing *r*-1(*mr**e*)*d* mod *n*. Thus, the private exponent is applied on a value that the attacker does not know (the product of *m* with *r**e*), depriving him of any chance of correlating the execution time with the actual message or private key data.

Masking has some drawbacks, in particular:

* It works only in algorithms that have an algebraic structure that is amenable to such manipulations.
* Whether the masking is really efficient at thwarting attacks depends on a mathematical analysis which rarely leads to a conclusive proof (i.e. it more often is: “This breaks the attack as described, and nobody found a way to fix it. Yet.”).
* Masking with a random value requires a source of randomness, which can be a hard requirement, especially in embedded systems. Even if a strong RNG is available at some level (a running SSL client or server mostly needs one anyway), bringing it to the implementation of a nominally deterministic algorithm (e.g. RSA decryption) can be troublesome in terms of internal API.

For these reasons, BearSSL aims for constant-time implementations for all algorithms, or at least all implementations used by default. For instance, for AES, version 0.3 contains *five* implementations, three of them being constant-time (and used by default), the two others meant only for special purposes.

Generic Tools
=============

Execution Model
---------------

Most elementary operations (opcodes in the machine language) are constant-time. The potentially non-constant-time operations to look for are the following:

* **Memory accesses**. Whenever a table element is read from or written to, the *address* of the element may leak. In general, in the presence of caches, out-of-cache accesses take longer time; moreover, the new access will evict from cache some older data, and the eviction victim depends on the target address, so this can be detected afterwards. Cache-based leaks have been successfully leveraged to retrieve secret keys (for both RSA and AES implementations) by remote attackers, or by attackers running their own code on the same hardware (from another unprivileged process, or even from another *virtual machine* co-hosted on the same CPU). All levels of cache could be exploited that way.

  Even in cache-less architectures, memory accesses may leak some data; for instance, many Flash controllers will take an extra delay to serve read requests that occur at the very start of a block.
* **Conditional jumps**. Since executing code involves reading the opcodes from RAM or ROM, a conditional jump necessarily involves reading bytes from distinct addresses, so the points about memory accesses apply. But there is also an additional effect in that conditional jumps are subject to jump prediction: modern CPU try to work out in advance how the jump will be taken, and fetch the corresponding instructions. A bad prediction entails a detectable delay. Jump prediction uses both static rules, and a dedicated cache system, which can lead to the same kind of attack as table lookups.

  Note that conditional jumps may leak information on the condition. This is a problem only if the condition is secret. For instance, when implementing AES-128, there are ten rounds, so an implementation may use a loop with a conditional jump that will exit after the tenth round. That AES-128 includes ten rounds is not secret, so that specific conditional jump is not problematic.
* **Integer divisions**. On architectures that provide an integer division opcode, the hardware implementation often uses microcode, and, in some platforms, will trigger a faster code path when the divisor and/or the dividend is small. On architectures that do *not* provide a division opcode, use of integer division (the `/` or `%` C operators) may trigger the use of a compiler-provided subroutine that may exhibit the same behaviour.

  *Some* divisions can be optimised into shifts and masking, but C compilers can make surprising choices in that respect; also, the C standard mandates that `(-1) / 2 == 0`, while most CPU will right-shift `-1` into `-1` (arithmetic shift with sign extension), so divisions by powers of two may still involve some special code with conditional jumps if signed types are involved.
* **Shifts and rotations** can have an execution time that depends on the shift/rotation count. This is not the case on CPU that feature a “barrel shifter”. Famously, the Pentium IV (NetBurst architecture) does not have barrel shifters, so shift and rotation counts may leak through timing. The shifted or rotated data, though, does not leak. This point impacts mostly algorithms that use shift or rotations by amounts that depend on potentially secret data (e.g. RC5 encryption).
* **Multiplications** might be a problem in older systems. This one is very irksome: in almost all recent CPU designs, multiplications are constant-time, but some older CPU may have shortcuts that make multiplications faster when operands are small. In the Intel x86 line, the 80486 had a variable-time multiplication, while the Pentium has constant-time multiplication. One of the most recent yet significant CPU designs with variable-time multiplication is the ARM9.

Not having constant-time multiplications is a severe impediment to implementations of many cryptographic algorithms, in particular (but not only) asymmetric cryptography. Since modern CPU offer constant-time multiplications, I decided to assume, in BearSSL, that integer multiplications are constant-time. This is an **important caveat** which should be minded by, in particular, people deploying systems that use ARM7 or ARM9 processors.

A [dedicated page](ctmul.html) has been added to list architectures with non-constant-time multiplications, and possible workarounds.

Compiler Woes
-------------

The C programming language is defined to run in an abstract machine under the “as if” rule, so the compiler is free to translate your code in any sequence of instructions that yield the expected result, with execution time *not* being part of the observable elements that must be preserved.

In that respect, there is a kind of truce between compilers and cryptographic developers, with occasional incidents. In older times, a C compiler was a very straightforward piece of software, a kind of “portable assembler”; the developer would easily guess how his code would be converted to machine opcodes. This is no longer true; compilers now run complex, expensive optimisation algorithms that often bite the unwary, especially in association with the dreaded *undefined behaviour*. “UB” is C terminology for “anything goes”, and they mean it.

For instance, adding two `int` values with a result that would not fit in the range allowed for `int` triggers UB. A “traditional” C developer would assume that the addition is mapped to the underlying opcode, so the addition would use modular reduction (value would be truncated to its low 32 bits, in two’s complement representation, on a typical 32-bit machine). However, since out-of-range signed values imply UB, compiler optimisations may break such assumptions. To take a concrete example, suppose that you write an implementation for big integers, and you represent such integer values as arrays of `int32_t` values. Using a signed type would be a bit weird, but it would make some sort of sense if the developer is in fact converting an existing implementation in Java to C code, because Java does not have unsigned types[1](#fn1), and *guarantees* modular arithmetics.

So you could have, as part of that implementation, a function that adds two big integers together. That function could look like this:

```
#include <stddef.h>
#include <stdint.h>

/*
 * Compute z = x + y. Source and destination operands have the same
 * length. The final carry is returned.
 */
int32_t
add(int32_t *z, const int32_t *x, const int32_t *y, size_t len)
{
        int32_t cc;
        size_t u;

        cc = 0;
        for (u = 0; u < len; u ++) {
                int32_t xw, yw, zw;

                xw = x[u];
                yw = y[u];
                zw = xw + yw + cc;
                z[u] = zw;
                cc &= (xw == zw);
                cc |= (zw - (int32_t)0x80000000) < (xw - (int32_t)0x80000000);
        }
        return cc;
}
```

The interesting part here is the subtractions with the `0x80000000` constants. This is typical of translated-from-Java code, in which it would look like `xw - Integer.MIN_VALUE`. The idea is that after adding two 32-bit words, there may be a carry, which is detected by the result having “wrapped around”. The developer thus wants an *unsigned* comparison, but, in Java, there is no such thing, so instead one must add that constant value to get both comparison operands within the signed integer range, so that the signed comparison does the intended job. Our envisioned developer, translating his Java prototype into C code, will simply use the same trick, as shown above.

Now let’s compile that with a fairly normal C compiler (GCC, as installed with Ubuntu 16.04, i.e. not the most confidential of things ever). With basic optimisations (`gcc -O`), we get this assembly output:

```
        .globl        add
        .type        add, @function
add:
.LFB0:
        .cfi_startproc
        testq        %rcx, %rcx
        je        .L4
        movl        $0, %r9d
        movl        $0, %eax
.L3:
        movl        (%rsi,%r9,4), %r10d
        movl        %r10d, %r8d
        addl        (%rdx,%r9,4), %r8d
        addl        %eax, %r8d
        movl        %r8d, (%rdi,%r9,4)
        cmpl        %r8d, %r10d
        sete        %r11b
        movzbl        %r11b, %r11d
        andl        %r11d, %eax
        addl        $-2147483648, %r8d
        addl        $-2147483648, %r10d
        cmpl        %r10d, %r8d
        setl        %r8b
        movzbl        %r8b, %r8d
        orl        %r8d, %eax
        addq        $1, %r9
        cmpq        %r9, %rcx
        jne        .L3
        rep ret
.L4:
        movl        $0, %eax
        ret
        .cfi_endproc
.LFE0:
        .size        add, .-add
```

(This is on a 64-bit x86 machine.)

We see the `addl $-2147483648, %r*d` opcodes, that correspond to our subtractions with `0x80000000`. So far so good.

The assembly output above does not seem that much optimised, though, so let’s use more aggressive options, namely `gcc -O9`. And now we get that:

```
        .globl        add
        .type        add, @function
add:
.LFB0:
        .cfi_startproc
        testq        %rcx, %rcx
        je        .L4
        xorl        %r8d, %r8d
        xorl        %eax, %eax
        .p2align 4,,10
        .p2align 3
.L3:
        movl        (%rsi,%r8,4), %r10d
        movl        (%rdx,%r8,4), %r9d
        xorl        %r11d, %r11d
        addl        %r10d, %r9d
        addl        %eax, %r9d
        cmpl        %r9d, %r10d
        movl        %r9d, (%rdi,%r8,4)
        sete        %r11b
        andl        %r11d, %eax
        cmpl        %r9d, %r10d
        setg        %r9b
        addq        $1, %r8
        movzbl        %r9b, %r9d
        orl        %r9d, %eax
        cmpq        %r8, %rcx
        jne        .L3
        rep ret
.L4:
        xorl        %eax, %eax
        ret
        .cfi_endproc
.LFE0:
        .size        add, .-add
```

The additions are gone! What has happened here? Namely, the aggressive optimiser noticed that the same constant was subtracted from both operands of the comparison operation, and so they should not, mathematically speaking, impact the comparison result. Indeed, operations that go out of range for signed integer types trigger UB, so the compiler may assume that operations do *not* go out of range, and optimise things accordingly. However, the “going out of range” is important in the code above, and the removal of the `addl` opcodes breaks the code (it will compute wrong carries).

*(Middle algorithm-specific AES/RSA notes omitted for brevity; see full essay at https://www.bearssl.org/constanttime.html.)*

  Alternatively we could use 1-bit windows, but then the savings would be slight: for each multiplier bit, we would compute one doubling and one addition, but since we can no longer guarantee that none of these additions is a doubling-in-disguise, then we must throw in another doubling “just in case” (constant-time operation forbids conditional execution, so the doubling must always be done). The end result is a bigger code, more complex but not faster than simply computing the two point multiplications separately.

  The final addition must still handle the special cases, so it also entails a doubling and some conditional copying; see [the implementation](https://www.bearssl.org/gitweb/?p=BearSSL;a=blob;f=src/ec/ec_prime_i31.c;h=ce4d4abdb88dcdfd9d0bb36fceaa0ff304bcacb8;hb=5f045c759957fdff8c85716e6af99e10901fdac0#l756).
* The specialised implementations for curve P-256 include some “fixed-point” optimisations, by which [precomputed multiples of the conventional generator](https://www.bearssl.org/gitweb/?p=BearSSL;a=blob;f=src/ec/ec_p256_m31.c;h=0631a135f7d1a0a3b0e1d39e34c967fd884341d2;hb=5f045c759957fdff8c85716e6af99e10901fdac0#l1138) are used to save on point additions. A [constant-time lookup](https://www.bearssl.org/gitweb/?p=BearSSL;a=blob;f=src/ec/ec_p256_m31.c;h=0631a135f7d1a0a3b0e1d39e34c967fd884341d2;hb=5f045c759957fdff8c85716e6af99e10901fdac0#l1237) is used to avoid leakage.

Curve25519 allows for much simpler code (for instance, there is no need for validation, since all sequences of 32 bytes are by definition valid), and the “natural” Montgomery ladder is constant-time.

Future Developments
===================

Future work in BearSSL, regarding constant-time implementations, will focus on the following:

* Architecture-specific AES implementations, especially using the dedicated AES instructions on architectures that offer them, or the vector instructions such as SSSE3 (following the techniques described by [Michael Hamburg](https://shiftleft.org/papers/vector_aes/vector_aes.pdf)). In particular, a fast, *non-parallel* constant-time implementation of AES would benefit CBC encryption.
* Using Cantor-Kaltofen multiplication algorithm for a constant-time GHASH with a mixed bitslice strategy.
* Better big integer code, in particular using Karatsuba decomposition for moduli small enough that the extra stack space can be afforded (so basically for elliptic curves, perhaps not for RSA).
* Benchmarks and optimisations on the Cortex M0 or M0+, where the fast multiplication but lack of opcode yielding the high 32 bits is likely to challenge our assumptions.

---

1. Except the 16-bit `char` type.[↩](#fnref1)
2. For a more advanced experience, try *writing* a compiler. This is very pedagogical.[↩](#fnref2)
3. Mapping source bits into their proper emplacements within internal variables is akin to matrix transposition, i.e. mirroring along the diagonal, hence the name “orthogonal code”.[↩](#fnref3)
4. For instance, the Cortex M0 and M0+ both exist in two versions, one with a 32-cycle multiplier, the other with a 1-cycle multiplier; of course, the 1-cycle multiplier is largely preferable for performance, but even the 32-cycle multiplier is constant-time.[↩](#fnref4)
5. Constant-time execution is also good for performance in that case, because carry propagation with conditional jumps would likely induce branch stalls.[↩](#fnref5)
6. It would have helped a bit if the padding had been located between plaintext and MAC value, not after the MAC value. But, of course, an encrypt-then-MAC setup would have been even better.[↩](#fnref6)

© **Thomas Pornin 2018**
Please report any problem with this web site to: [`<pornin@bolet.org>`](mailto:pornin@bolet.org?subject=BearSSL%20web%20site)
