---
source_id: SRC-12
title: "Hardware Data-Independent Timing (Intel DOITM, ARM64 HWCAP_DIT/PSTATE.DIT) & OS Secret Memory Controls (madvise, mlock, explicit_bzero)"
authors: "Intel Corporation; Linux Kernel Documentation; Linux man-pages project"
urls:
  - "https://www.intel.com/content/www/us/en/developer/articles/technical/software-security-guidance/best-practices/data-operand-independent-timing-isa-guidance.html"
  - "https://docs.kernel.org/arch/arm64/elf_hwcaps.html"
  - "https://man7.org/linux/man-pages/man2/madvise.2.html"
  - "https://man7.org/linux/man-pages/man2/mlock.2.html"
  - "https://man7.org/linux/man-pages/man3/bzero.3.html"
captured_at: "2026-12-01"
fetched_via: "scrapling extract get --ai-targeted"
---

## Part I: Intel Data Operand Independent Timing Mode (DOITM)

Data Operand Independent Timing Instruction Set Architecture (ISA) Guidance
===========================================================================

ID
768873

Updated
11/13/2026

Version

Latest

Public

Key Takeaways
-------------

* Data operand independent timing (DOIT) is a useful property for code which has specifically been written to execute in constant time, such as cryptographic algorithms. This functionality is intended for use by software which has already applied other techniques to mitigate software timing side channels.
* This mode is not intended to provide any additional security benefit for software that is not already applying these software techniques. Due to its potential performance impact, Intel does not recommend enabling this mode globally. Instead, the mode should be enabled only for software that is specifically designed to benefit from the additional properties provided by the DOIT mode.

![author-image]()

By

This document describes a new feature supported by some recent Intel processors, adding a data operand independent timing mode which can be used to ensure “constant time” execution for a specific subset of instructions. Although not relevant for the majority of code, data operand independent timing (DOIT) is a useful property for code which has specifically been written to execute in constant time such as cryptographic algorithms. This mode allows constant time code to inform the processor that data operand independent timing is needed.

DOIT requires disabling hardware optimizations and/or performance features on some processors; for example, enabling data operand independent timing might disable data-dependent prefetching. This means that the DOIT mode may have a performance impact, and Intel expects the performance impact of this mode may be significantly higher on future processors.

This functionality is intended for use by software which has already applied other techniques to mitigate software timing side channels, such as those documented in [Intel's Guidelines for Mitigating Timing Side Channels Against Cryptographic Implementations](/content/www/us/en/developer/articles/technical/software-security-guidance/secure-coding/mitigate-timing-side-channel-crypto-implementation.html). Such software is typically limited to cryptographic implementations. This mode is not intended to provide any additional security benefit for software that is not already applying these software techniques. Due to its potential performance impact, Intel does not recommend enabling this mode globally. Instead, the mode should be enabled only for software that is specifically designed to benefit from the additional properties provided by the DOIT mode. In order to allow this mode to be enabled for the subset of an application that is constant time, Intel plans to add new capabilities in future processors to allow applications to dynamically enabled/disabled when system software permits.

The [data operand independent timing instructions](/content/www/us/en/developer/articles/technical/software-security-guidance/resources/data-operand-independent-timing-instructions.html) section provides a list of the instructions that have data-independent timing that can be used in conjunction with the previous guidelines. Software using these instructions for “constant time” code can enable the DOIT mode (DOITM) for data operand independent timing on a per-thread or per-process basis. Future enhancements may allow more fine-grain user mode control inside an application or library.

Instructions with Data Operand Independent Timing (DOIT)
--------------------------------------------------------

Refer to the [list of documented data operand independent timing instructions](/content/www/us/en/developer/articles/technical/software-security-guidance/resources/data-operand-independent-timing-instructions.html) for a list of instructions with data operand independent timing. Note that these data operand independent timing instructions may have variable latency for reasons unrelated to the data values (for example, loading data from memory or the encoding of the instruction). Furthermore, an instruction being included on this list does not mean that its usage is resistant to power, thermal, or frequency-based side channels. Refer to the [frequency-throttling side channel guidance](/content/www/us/en/developer/articles/technical/software-security-guidance/best-practices/frequency-throttling-side-channel-guidance.html) for more information.

### Data Values vs. Address Values

The latency of a data operand independent timing instruction does not depend on the data values on which it operates. However, the latency of these instructions may be affected by which memory address is used, as discussed in [Intel's Guidelines for Mitigating Timing Side Channels Against Cryptographic Implementations](/content/www/us/en/developer/articles/technical/software-security-guidance/secure-coding/mitigate-timing-side-channel-crypto-implementation.html), and memory addresses may be inferable by side channel attacks (regardless of the DOITM value).

### Instruction Encodings and Immediate Values

The value of code bytes can impact instruction latencies and performance, and thus the value of those code bytes may be inferable to timing or other side channel attacks (regardless of the DOITM value). For example, any instruction immediate value may be inferable using timing attacks. In general, secrets should not be encoded in code bytes (and code bytes should not be considered secret).

### Masked Operations

Masked operations have mask registers as inputs to the instruction. For example, certain Intel® Advanced Vector Extensions 512 (Intel® AVX-512) operations take a K mask register input. Some non-Intel AVX-512 operations (such as VMASKMOV, MASKMOVDQU, Gather, among others) have a mask register that is not a K mask register. For masked operations that do not access memory, the instruction latency will be invariant with respect to the mask register value.

For masked operations that access memory, the mask register (whether a K mask register or a separate register) may affect which memory addresses are accessed. Therefore, data operand independent timing instructions that read or write to memory may cause different timing depending on mask register values (regardless of the DOITM value).

Data Operand Independent Timing Mode (DOITM)
--------------------------------------------

To support use cases such as constant time code, a new model specific register (MSR) control enables data operand independent timing for the listed data operand independent timing instructions.

Specifically, when data operand independent timing mode is enabled, instructions within the data operand independent timing subset execute with timing (in terms of processor cycles) that is independent of the data values in the sources of the instruction, except for potential timing differences due to power or thermal variations. Moreover, while in data operand independent timing mode, the data values operated on by these data independent instructions will not impact the timing of other instructions. This property is true regardless of the status of data operand independent timing mode when the other instructions are executed.

When an instruction outside of the data operand independent timing subset or outside of the data operand independent timing mode is executed (either speculatively or non-speculatively), the data values operated on could potentially affect the timing both of the instruction operating on the data and of other instructions. Additionally, power consumed, CPU frequency, and telemetry recorded (such as performance monitoring events or running average power limit (RAPL) power measurements[1](#footnotes)) may differ based on the data values operated on within data operand independent timing mode. It is also possible that subsystems outside the core may implement data operand dependent features that may impact the timing in a data-dependent manner for data independent instructions.

Developers handling secret data that should only ever be processed in a data operand independent timing manner may need to consider speculative execution vulnerabilities. These vulnerabilities may cause the secret data to be handled in a data operand dependent manner and developers may need to apply additional mitigations. Refer to [Mitigating Timing Side Channels Against Cryptographic Implementations](/content/www/us/en/developer/articles/technical/software-security-guidance/secure-coding/mitigate-timing-side-channel-crypto-implementation.html).

### Data Operand Independent Timing Mode Controls

IA32\_UARCH\_MISC\_CTL[DOITM] is a data operand independent timing mode control mechanism that restricts non-data operand independent timing behavior for the [listed instructions](/content/www/us/en/developer/articles/technical/software-security-guidance/resources/data-operand-independent-timing-instructions.html). A processor supports IA32\_UARCH\_MISC\_CTL[DOITM] if IA32\_ARCH\_CAPABILITIES[12] is 1. WRMSR to IA32\_UARCH\_MISC\_CTL (MSR index 1B01H) is not defined as a serializing instruction.

Table 1: Enumeration of Data Operand Independent Timing Mode on IA32\_ARCH\_CAPABILITIES

| Register Address Hex | Register Address Dec | Register Name /  Bit Fields | Bit Description | Comment |
| --- | --- | --- | --- | --- |
| 10AH | 266 | IA32\_ARCH\_CAPABILITIES | Enumeration of Architectural Features (RO) | If CPUID.(EAX-07H, ECX=0):EDX[29]=1 |
| 10AH | 266 | 12 | DOITM: The processor supports data operand independent timing mode. |  |

For Intel® Core™ family processors based on microarchitectures before Ice Lake and Intel Atom® family processors based on microarchitectures before Gracemont that do not enumerate IA32\_UARCH\_MISC\_CTL, developers may assume that the instructions listed here operate as if DOITM is enabled.

Intel Core family processors based on Ice Lake and later, such as Tiger Lake, Lakefield, and Rocket Lake will enumerate DOITM. Intel Atom family processors based on Gracemont and later will also enumerate DOITM. Refer to the [Enumeration and Architectural MSRs](#enumeration) section for more information.

### Software Enabling

On certain processors, microcode updates may need to be loaded for IA32\_UARCH\_MISC\_CTL to be enumerated.

Software can enable data operand independent timing operation on a logical processor by setting IA32\_UARCH\_MISC\_CTL[DOITM] to 1. Setting DOITM to 1 may impact performance, and that impact may increase in future processor generations.

Users should evaluate their threat model to decide whether this is a significant threat to their applications and then ask the operating system to only deploy DOIT mode to applications that they deem necessary. Note that DOIT mode is not expected to significantly improve resistance to side channel attacks unless the software was carefully written to avoid such attacks (specifically, following the guidance in [Intel’s Guidelines for Mitigating Timing Side Channels Against Cryptographic Implementations](/content/www/us/en/developer/articles/technical/software-security-guidance/secure-coding/mitigate-timing-side-channel-crypto-implementation.html)).

Operating systems may wish to support IA32\_UARCH\_MISC\_CTL in a manner similar to [speculative store bypass disable](/content/www/us/en/developer/articles/technical/software-security-guidance/advisory-guidance/speculative-store-bypass.html).

Interactions with Other Modes of Operation
------------------------------------------

### Interactions with Intel® Software Guard Extensions (Intel® SGX)

While executing inside enclave mode, processors that enumerate support for DOITM will enable data operand independent timing mode irrespective of the settings that control the mode.

The existing Intel SGX architecture cannot manipulate DOITM and cannot trust the OS to manipulate DOITM.

To mitigate attacks on constant time code running in enclave mode, processors that enumerate support for DOITM will always enable data operand independent timing mode. This behavior is independent from the setting of DOITM itself.

This design choice considers both the complexity of extending the Intel SGX architecture to allow more dynamic control of mitigations and the existing reduced performance within enclave mode.

**Note**: Software with similar complexity concerns and which can tolerate reduced performance may also converge on a design that opts to leave DOITM always enabled.

### Interactions with Intel® Trust Domain Extension (Intel® TDX)

There are no special interactions or interactions between data operand independent timing mode and Secure Arbitration Mode-Virtual Machines Extensions (SEAM VMX) operation. In particular, the enabling of data operand independent timing mode is not impacted while operating in SEAM VMX mode.

The DOIT mode control will be made visible to trust domains (TDs) and the Intel TDX module will context switch the control between TDs. Unlike Intel SGX enclaves, TDs can decide to set this based on their threat model.

Enumeration and Architectural MSRs
----------------------------------

### DOIT Enumeration

IA32\_ARCH\_CAPABILITIES[12] enumerates support for the IA32\_UARCH\_MISC\_CTL MSR (addr 0x1B01) and bit 0 of that MSR (DOITM). This bit implements a data operand independent timing mode. This enumeration bit is called Data Operand Independent Timing Mode (DOITM).

Processors that do not enumerate IA32\_ARCH\_CAPABILITIES[DOITM] when the latest microcode is applied do not need to set IA32\_UARCH\_MISC\_CTL [DOITM] in order to have the behavior described in this document. On certain processors, MXCSR may also need to be configured to avoid data-dependent behavior for the instructions listed in [Data Operand Independent Timing Instructions with MXCSR Configuration Dependent Timing](/content/www/us/en/developer/articles/technical/software-security-guidance/resources/mcdt-data-operand-independent-timing-instructions.html). For additional information on MXCSR configuration, refer to [MXCSR Configuration Dependent Timing](/content/www/us/en/developer/articles/technical/software-security-guidance/best-practices/mxcsr-configuration-dependent-timing.html).

### IA32\_UARCH\_MISC\_CTL MSR Definition

Table 2: IA32\_UARCH\_MISC\_CTL

| Register Address Hex | Register Name / Bit Fields | Permission | Bit Description | Comment |
| --- | --- | --- | --- | --- |
| 1B01H | IA32\_UARCH\_MISC\_CTL |  |  | If IA32\_ARCH\_CAPABILITIES[DOITM]=1 |
| 1B01H | 0 | R/W | Data Operand Independent Timing Mode (DOITM) | If IA32\_ARCH\_CAPABILITIES[DOITM]=1 |
| 1B01H | 63:1 | RO | Reserved |  |

This MSR is logical processor scoped and has a reset value of 0.

Documented Data Operand Independent Timing Instructions
-------------------------------------------------------

Refer to the list of [documented Data Operand Independent Timing instructions](/content/www/us/en/developer/articles/technical/software-security-guidance/resources/data-operand-independent-timing-instructions.html).

USER\_DOITM and SUP\_DOITM Enhancements
---------------------------------------

Future Intel® processors may support the USER\_DOITM and SUP\_DOITM features. These features can enable software to efficiently apply the DOIT property to only relevant constant-time code. More details can be found in the [USER\_DOITM and SUP\_DOITM Extensions Architecture Specification](/content/www/us/en/content-details/932747/content-details.html).

Footnotes
---------

1. Refer to [Running Average Power Limit Energy Reporting](/content/www/us/en/developer/articles/technical/software-security-guidance/advisory-guidance/running-average-power-limit-energy-reporting.html).
2. MCDT\_NO is CPUID.(EAX=7H,ECX=2):EDX[5].

1

####

---

## Part II: ARM64 Data Independent Timing (`HWCAP_DIT` / `PSTATE.DIT` — Linux Kernel Documentation)

```text
:   Functionality implied by ID\_AA64ISAR0\_EL1.SM4 == 0b0001.

HWCAP\_ASIMDDP
:   Functionality implied by ID\_AA64ISAR0\_EL1.DP == 0b0001.

HWCAP\_SHA512
:   Functionality implied by ID\_AA64ISAR0\_EL1.SHA2 == 0b0010.

HWCAP\_SVE
:   Functionality implied by ID\_AA64PFR0\_EL1.SVE == 0b0001.

HWCAP\_ASIMDFHM
:   Functionality implied by ID\_AA64ISAR0\_EL1.FHM == 0b0001.

HWCAP\_DIT
:   Functionality implied by ID\_AA64PFR0\_EL1.DIT == 0b0001.

HWCAP\_USCAT
:   Functionality implied by ID\_AA64MMFR2\_EL1.AT == 0b0001.

HWCAP\_ILRCPC
:   Functionality implied by ID\_AA64ISAR1\_EL1.LRCPC == 0b0010.

HWCAP\_FLAGM
:   Functionality implied by ID\_AA64ISAR0\_EL1.TS == 0b0001.

HWCAP\_SSBS
:   Functionality implied by ID\_AA64PFR1\_EL1.SSBS == 0b0010.

HWCAP\_SB
:   Functionality implied by ID\_AA64ISAR1\_EL1.SB == 0b0001.

HWCAP\_PACA
:   Functionality implied by ID\_AA64ISAR1\_EL1.APA == 0b0001 or
    ID\_AA64ISAR1\_EL1.API == 0b0001, as described by
```

---

## Part III: Linux `madvise(2)` Secret-Page Isolation (`MADV_DONTFORK`, `MADV_DONTDUMP`)

### `MADV_DONTFORK`

esystem was added in Linux 4.3.

       MADV_DONTFORK (since Linux 2.6.16)
              Do not make the pages in this range available to the child
              after a fork(2).  This is useful to prevent copy-on-write
              semantics from changing the physical location of a page if
              the parent writes to it after a fork(2).  (Such page
              relocations cause problems for hardware that DMAs into the
              page.)

       MADV_DOFORK (since Linux 2.6.16)
              Undo the effect of MADV_DONTFORK, restoring the default
              behavior, whereby a mapping is inherited across fork(2).

       MADV_HWPOISON (since Linux 2.6.32)
              Poison the pages in the range specified by addr and size
              and handle subsequent references to those pages like a
              hardware memory corruption.  This operation is available
              only for privileged (CAP_SYS_ADMIN) processes.  This
              operation may result in the calling process receiving a
              SIGBUS and the page being unmapped.

              This feature is intended for testing of memory error-
              handling code; it is available only if the kernel was
              configured with CONFIG_MEMORY_FAILURE.

### `MADV_DONTDUMP`

iled code will be set in errno.

       MADV_DONTDUMP (since Linux 3.4)
              Exclude from a core dump those pages in the range specified
              by addr and size.  This is useful in applications that have
              large areas of memory that are known not to be useful in a
              core dump.  The effect of MADV_DONTDUMP takes precedence
              over the bit mask that is set via the
              /proc/pid/coredump_filter file (see core(5)).

       MADV_DODUMP (since Linux 3.4)
              Undo the effect of an earlier MADV_DONTDUMP.

       MADV_FREE (since Linux 4.5)
              The application no longer requires the pages in the range
              specified by addr and size.  The kernel can thus free these
              pages, but the freeing could be delayed until memory
              pressure occurs.  For each of the pages that has been
              marked to be freed but has not yet been freed, the free
              operation will be canceled if the caller writes into the
              page.  After a successful MADV_FREE operation, any stale
              data (i.e., dirty, unwritten pages) will be lost when the
              kernel frees the pages.  However, subsequent writes to
              pages in the range will succeed and then kernel cannot free
              those dirtied pages, so that the caller can always see just
              written data.  If there is no subsequent write, the kernel
              can free the pages at any time.  Once pages in the range
              have been freed, the caller will see zero-fill-on-demand
              pages upon subsequent page references.

---

## Part IV: Linux `mlock(2)` — Preventing Secret Pages from Swapping

DESCRIPTION](#DESCRIPTION) | [RETURN VALUE](#RETURN_VALUE) | [ERRORS](#ERRORS) | [VERSIONS](#VERSIONS) | [STANDARDS](#STANDARDS) | [HISTORY](#HISTORY) | [NOTES](#NOTES) | [BUGS](#BUGS) | [SEE ALSO](#SEE_ALSO) | [COLOPHON](#COLOPHON) |
|  |  |

```
mlock(2)                   System Calls Manual                   mlock(2)
```

NAME         [top](#top_of_page)
--------------------------------

```
       mlock, mlock2, munlock, mlockall, munlockall - lock and unlock
       memory
```

LIBRARY         [top](#top_of_page)
-----------------------------------

```
       Standard C library (libc, -lc)
```

SYNOPSIS         [top](#top_of_page)
------------------------------------

```
       #include <sys/mman.h>

       int mlock(size_t size;
                 const void addr[size], size_t size);
       int mlock2(size_t size;
                 const void addr[size], size_t size, unsigned int flags);
       int munlock(size_t size;
                 const void addr[size], size_t size);

       int mlockall(int flags);
       int munlockall(void);
```

DESCRIPTION         [top](#top_of_page)
---------------------------------------

```
       mlock(), mlock2(), and mlockall() lock part or all of the calling
       process's virtual address space into RAM, preventing that memory
       from being paged to the swap area.

       munlock() and munlockall() perform the converse operation,
       unlocking part or all of the calling process's virtual address
       space, so that pages in the specified virtual address range can be
       swapped out again if required by the kernel memory manager.

       Memory locking and unlocking are performed in units of whole
       pages.

   mlock(), mlock2(), and munlock()
       mlock() locks pages in the address range starting at addr and
       continuing for size bytes.  All pages that contain a part of the
       specified address range are guaranteed to be resident in RAM when
       the call returns successfully; the pages are guaranteed to stay in
       RAM until later unlocked.

       mlock2() also locks pages in the specified range starting at addr
       and continuing for size bytes.  However, the state of the pages
       contained in that range after the call returns successfully will
       depend on the value in the flags argument.

       The flags argument can be either 0 or the following constant:

       MLOCK_ONFAULT
              Lock pages that are currently resident and mark the entire
              range so that the remaining nonresident pages are locked
              when they are populated by a page fault.

       If flags is 0, mlock2() behaves exactly the same as mlock().

       munlock() unlocks pages in the address range starting at addr and
       continuing for size bytes.  After this call, all pages that
       contain a part of the specified memory range can be moved to
       external swap space again by the kernel.

   mlockall() and munlockall()
       mlockall() locks all pages mapped into the address space of the
       calling process.  This includes the pages of the code, data, and
       stack segment, as well as shared libraries, user space kernel
       data, shared memory, and memory-mapped files.  All mapped pages
       are guaranteed to be resident in RAM when the call returns
       successfully; the pages are guaranteed to stay in RAM until later
       unlocked.

       The flags argument is constructed as the bitwise OR of one or more
       of the following constants:

       MCL_CURRENT
              Lock all pages which are currently mapped into the address
              space of the process.

       MCL_FUTURE
              Lock all pages which will become mapped into the address
              space of the process in the future.  These could be, for
              instance, new pages required by a growing heap and stack as
              well as new memory-mapped files or shared memory regions.

---

## Part V: Linux `explicit_bzero(3)` — Compiler-Safe Secret Erasure

NAME](#NAME) | [LIBRARY](#LIBRARY) | [SYNOPSIS](#SYNOPSIS) | [DESCRIPTION](#DESCRIPTION) | [RETURN VALUE](#RETURN_VALUE) | [ATTRIBUTES](#ATTRIBUTES) | [STANDARDS](#STANDARDS) | [HISTORY](#HISTORY) | [CAVEATS](#CAVEATS) | [SEE ALSO](#SEE_ALSO) | [
