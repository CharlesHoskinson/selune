# Primary Source: BINSEC `doc/sse/relse.md` & `doc/sse/secret-erasure.md`

- **URL:** https://github.com/binsec/binsec/blob/master/doc/sse/relse.md
- **URL (Secret Erasure):** https://github.com/binsec/binsec/blob/master/doc/sse/secret-erasure.md
- **Retrieved via:** `gh api`

## doc/sse/relse.md
# SSE Tutorial \#4: Checking *constant-time* security property

In this post, we will exercise the **REL**ational **S**ymbolic **E**xecution engine of **BINSEC** to check that a given function body conforms to the **constant-time** paradigm.  

Constant-time programming is one of the ways to ensure that a given implementation does not leak information over any sensitive data (e.g. private cryptographic keys) through a *timing* side channel.

Indeed, a run may take more or less time depending on the path taken (control flow leak), and on almost any modern processor, timing may also vary depending on its cache behavior (memory access leak).

**BINSEC** verifies that no sensitive data (tagged as **secret**) affects the control flow decision: whatever the *secrets*, two runs with the same other inputs (tagged as **public**) will follow the same path. At the same time, it also verifies that these two runs will always access the same addresses in memory.

We will illustrate this with the function `memcmp`.
You can find everything about this tutorial in [/examples/relse/quickstart](../../examples/relse/quickstart).

### Requirements

To run to completion we will need:
- the **BINSEC** tool (`>= 0.8`, see [install instructions](../../INSTALL.md));
- a SMT solver, preferably [**ocaml-bitwuzla**](../../INSTALL.md#Dependencies)
  (but would work with **bitwuzla**, **boolector**, **Z3**, etc.).

### The `memcmp` function

We will use the usual definition of the function.
```c
int memcmp(const void *s1, const void *s2, size_t n);
```
The `memcmp` function compares the first `n` bytes of the memory areas `S1` and `s2`. It returns an integer less than, equal to, or greater than zero if the the first `n` bytes of `s1` is found, respectively, to be less than, to match, or be greater than the first `n` bytes of `s2`.

### The test harness

In order to ease the verification process, we will rely on the following test harness.

```c
#include <stdlib.h>

int memcmp(const void *s1, const void *s2, size_t n); /* function under analysis */

#define SIZE (1 << 4) /* 16B */
char s1[SIZE];   /* secret buffer */
char s2[SIZE];   /* public buffer */
size_t n = SIZE; /* public variable */

int main(int argc, char *argv[])
{
	int res = memcmp(s1, s2, n);
	
	/* ensure the result is in [-1..1] */
	res |= res >> 1;
	res |= res >> 2;
	res |= res >> 4;
	res |= res >> 8;
	res |= res >> 16;
	res = (res & 1) | (res >> 31);
	
	exit(res); /* identify halting point and prevent compiler optimizations */
}
```
It just wraps the call to `memcmp`, performs a constant-time reduction of its result before calling the `exit` function.

:information_source: *It is not strictly necessary but using the result of `memcmp` as an argument to `exit` avoid compiler optimizations to remove the call.*

This test harness will allow us to configure more easily the relational engine of **BINSEC**. Indeed, it gives us a well known starting point (`main`), a named ending point (`exit`) and several global symbols to mark as **public** or **secret** (`s1`, `s2` and `n`).

Let us write the corresponding script.

```
starting from <main>

with concrete stack pointer
secret global s1
public global s2, n

assume 0 < n < 10

halt at <exit>
explore all
```

The analysis will start from `main`, trying to explore all path that reach `exit`. We mark the variable `s1` as `secret` while `s2` and `n` are tagged `public`.

:information_source: *We can further add constraints on these symbolic variables. For instance, here we limit the number of rounds (`size`) in the range`[1..9]`.* 

:information_source: *We also concretize the stack pointer. Otherwise, the analysis would likely be stuck reasoning on non meaningful memory aliasing.*

### First (*non constant-time*) candidate

Here is a common way to implement the function `memcmp`.

```c
#include <stddef.h>

int memcmp(const void *s1, const void *s2, size_t n)
{
    const char *p1 = (const char *)s1, *p2 = (const char *)s2;
    for (size_t i = 0; i < n; i += 1) {
        if (p1[i] < p2[i]) return -1;
        else if (p1[i] > p2[i]) return 1;
    }
    return 0;
}
```

Let us run **BINSEC** on it.  
First, we need to compile it to obtain its binary version.
```console
$ gcc -g -m32 -static test_harness.c candidate_1.c -o candidate_1
```

Then we can run the following command.
```console
$ binsec -sse -checkct -sse-script checkct.cfg candidate_1
```

It will output the following.
```console
[checkct:result] Instruction 0x080497dc has control flow leak (0.045s)
[checkct:result] Instruction 0x080497fd has control flow leak (0.047s)
...
[checkct:result] Program status is : insecure (0.083)
[checkct:info] 27 visited paths covering 91 instructions
[checkct:info] 39 / 41 control flow checks pass
[checkct:info] 882 / 882 memory access checks pass
```

So now, we know that this candidate for `memcmp` is not constant time.
We can go further by asking **BINSEC** detailed models of the leaks found using the option `-checkct-stats-file`.

```console
$ binsec -sse -checkct -sse-script checkct.cfg -checkct-stats-file candidate_1.toml candidate_1
```
The report contains entries for each detected leak as show in the following.

```toml
["CT report"."Insecurity models".0x080497dc.public]
ebp = ["0x29f7b444"]
ebx = ["0x1e1f5018"]
n = ["0x00000009"]
s2 = ["0x0000000000000000000000003ee7ed5f"]
["CT report"."Insecurity models".0x080497dc.secret1]
s1 = ["0x000000000000000000000000210c23b1"]
["CT report"."Insecurity models".0x080497dc.secret2]
s1 = ["0x993cfe58a8a1fb8c1bc948ebcd42df64"]
```
It gives the valuation of the public and secret value declared in the script.  
It correspond to the following C initialization.
```
/* secret 1 */
char s1[SIZE] = {

  0xb1, 0x23, 0x0c, 0x21, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
};
/* public */
char s2[SIZE] = {
  0x5f, 0xed, 0xe7, 0x3e, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
};
size_t n = 0x00000009;
```
```
/* secret 2 */
char s1[SIZE] = {
  0x64, 0xdf, 0x42, 0xcd, 0xeb, 0x48, 0xc9, 0x1b,
  0x8c, 0xfb, 0xa1, 0xa8, 0x58, 0xfe, 0x3c, 0x99
};
```
:warning: *In C, the content of the buffer is written in `little endian` wherease the bitvector given by the model is written in `big endian`. Bytes have to be swapped between the two representations. It is not the case for the variable `n` (integer) that is written in `big endian` both in C and in the model.*

:information_source: Since we compiled the binary with debug information (`-g`), we can further try to link back the leak to the C code. For instance, the following command shows the mapping between lines in C and program addresses`.

```console
$ objdump --dwarf=decodedline candidate_1
```
Here, we can find that the address of the leak at `0x80497df` is between `0x80497de` and `0x80497e5` and thus matches the line `7` in `candidate_1.c`.

```
File name                            Line number    Starting address    View    Stmt
...
candidate_1.c                                  7           0x80497c4               x
candidate_1.c                                  7           0x80497cf               x

## doc/sse/secret-erasure.md
# How to \#3: Reproduce the TOPS 2023 secret erasure experiments

In this post, we will exercise the **REL**ational **S**ymbolic **E**xecution engine of **BINSEC** to check that no secret data remains in memory after returning from a given function, also known as **secret-erasure** property.

 Indeed, a critical section should keep the secret data in memory no longer than necessary to prevent an attacker from exploiting a memory disclosure vulnerability and accessing the stored secret. Such code can thus use a so-called *scrubbing function* to fill the secret storage with public data (e.g. all zeros).
 Yet, the compiler may consider such writes as dead assignments and optimize them out, leaving the executable code unprotected.

 The relational analysis plugin `checkct` now proposes a **secret-erasure** check inspired by the [Daniel et al. paper](https://binsec.github.io/assets/publications/papers/2022-tops.pdf) to ensure that memory does not contain any secret past a given point, in the present case, a function return. The following presents how to configure **binsec** to run on the existing *properties vs compiler* benchmark [rel_bench](https://github.com/binsec/rel_bench/tree/main/properties_vs_compilers/secret-erasure). This benchmark offers more than one thousand `x86-32` binary challenges derived from 17 *scrubbing* functions, different compiler versions (`clang` and `gcc`) and multiple optimization levels (`-O0` to `-O3`).

### Setup

We need a working version of **BINSEC** version `0.10` or above with at least one SMT solver available (see [install instructions](../../INSTALL.md)).
Then we can download one of the binary challenges from the benchmark repository.

```console
$ wget https://github.com/binsec/rel_bench/raw/15ed83089660519858865d5a37b45b3a0e5f2195/properties_vs_compilers/secret-erasure/bin/secret-erasure_MEMORY_BARRIER_MFENCE_O3_gcc_8.3.0
$ chmod +x secret-erasure_MEMORY_BARRIER_MFENCE_O3_gcc_8.3.0
```

### Starting from a core dump

As discussed in the previous [How to](./advanced_users.md), starting from a core dump can help to deal with dynamically loaded library, but it can also ease the configuration of the symbolic execution engine.

We can use the [`make_coredump.sh`](../../utils/make_coredump.sh) to automatically generate a snapshot of the process at the entry of the `main` function.
```console
$ make_coredump.sh core.snapshot secret-erasure_MEMORY_BARRIER_MFENCE_O3_gcc_8.3.0
```

We then have to put the following in the script.
```text
starting from core
``` 

### Working without a test harness

In the previous [RELSE tutorial](./relse.md), we used global variables to define what were the secret and public data at the C level.
Here, it is not possible because we already have a compiled binary code. Yet, it is not a big issue for two reasons:
- first, **BINSEC** supports symbolic variable creation at any arbitrary place (e.g. *loc* `:=` *[* `nondet` *|* `secret` *]*);
- furthermore, the benchmark uses `libsym` functions (like `high_input_32`) to introduce new secret or public data -- we only need to stub them to support the whole benchmark.

So we can replace the functions as follows.
```text
replace <high_input_32> (ptr) by
  @[ptr, 32] := secret as high_input_32
  return
end

replace <low_input_32> (ptr) by
  @[ptr, 32] := nondet as low_input_32
  return
end
```

### Dealing with unsupported opcodes

While it tries to be as complete as possible, **BINSEC** may miss the semantic definition of an instruction.
When this issue arises, feel free to open an issue in the [GitHub repository](https://github.com/binsec/binsec/issues).
Alternatively, we can deal with it by replacing the opcode by a stub in the script, similarly to what we do for addresses or functions.

Here, for instance, we can stub the `mfence` instruction by a simple skip.
```text
replace opcode 0f ae f0 by 
end
```

### Secret erasure check

Finally, we can instruct the `checkct` plugin to check the *secret-erasure property* at the end of the function `main`.
```text
check secret erasure over <main>
```

For verification purpose, we should use the `explore all` goal to cover all the execution paths.
The minimal working example script ends up as follows.
```text
starting from core

replace <high_input_32> (ptr) by
  @[ptr, 32] := secret as high_input_32
  return
end

replace <low_input_32> (ptr) by
  @[ptr, 32] := nondet as low_input_32
  return
end

replace opcode 0f ae f0 by 
end

check secret erasure over <main>

explore all
```

We can then invoke **BINSEC** with the following command line.
```console
$ binsec -sse -checkct -sse-script check.ini core.snapshot
```

### Full benchmark evaluation

We automatized the benchmark evaluation with a [bash script](../../examples/relse/secret-erasure/analyze.sh).
It automatically downloads the challenges and outputs the analysis result in the same format as the original version.

```console
$ wget https://raw.githubusercontent.com/binsec/rel_bench/15ed83089660519858865d5a37b45b3a0e5f2195/properties_vs_compilers/secret-erasure/all-opt.log
$ ./analyze.sh all-opt > all-opt-new.log
$ diff all-opt-new.log all-opt.log
```

:information_source: We can split the SE script in several files for readability or reusability purpose. Here, for instance, the analysis reads the definition from the three scripts [check.in](../../examples/relse/secret-erasure/check.ini), [libsym.in](../../examples/relse/secret-erasure/libsym.ini) and [mfence.ini](../../examples/relse/secret-erasure/mfence.ini).

:information_source: If your script contains more stubs that the functions present in the binary, **BINSEC** will complain and stop as it cannot find the extra symbols. We can suppress this error setting the option `-sse-missing-symbol` to either `warn` or `quiet`.

### Conclusion

We have seen how easy it is to run the experiments from the legacy version of [**BINSEC/Rel**](https://github.com/binsec/Rel).
The `checkct` plugin benefits from the **BINSEC** platform progress, including performance improvements and new architecture supports and it should open up new opportunities for verification of the *secret erasure property*.

Have a nice day :-)

