/*
 * Silverfire Jasmin Secret Constant-Time Signing Bridge (Guarded Vault Only)
 *
 * Strictly separated from sf_jasmin_pub_bridge.c: linked ONLY into guarded
 * native vault signing targets (libs/crypto_ffi and libs/crypto_ecdsa vault stub,
 * completely garbage-collected out of verify-only workers like selune_mcw).
 *
 * R1-02 Workspace Isolation:
 * - All transitive ARM64 secret intermediates (nonce inverses, recoded Booth
 *   comb digits, projective/homogeneous accumulators, RCB temporaries, SafeGCD
 *   divsteps state, and bridge staging) reside strictly inside caller-supplied
 *   64-byte aligned sfj_arm64_sign_ws_t workspaces or an internal mlocked,
 *   MADV_DONTFORK, MADV_DONTDUMP, PROT_NONE-guarded fallback arena — NEVER in
 *   automatic thread-stack arrays — and are explicitly wiped + readback-verified
 *   inside the active PSTATE.DIT frame on every exit.
 */

#if !defined(_GNU_SOURCE)
#define _GNU_SOURCE
#endif

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if defined(__linux__) || defined(__unix__)
#include <signal.h>
#include <sys/mman.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/syscall.h>
#endif
#endif

#include "sf_jasmin_abi.h"

#if defined(SELUNE_RELEASE_BUILD) && defined(SFJ_TEST_HOOKS)
#error "SFJ_TEST_HOOKS is forbidden in SELUNE_RELEASE_BUILD"
#endif

#include "sf_precomp_secp.h"
#include "sf_precomp_p256.h"

#ifndef SFJ_CT_BRIDGE_LINKAGE
#define SFJ_CT_BRIDGE_LINKAGE SFJ_HIDDEN
#endif

#if defined(__GNUC__) || defined(__clang__)
#define SFJ_CT_BRIDGE_NOINLINE __attribute__((noinline))
#define SFJ_CT_BRIDGE_ALWAYS_INLINE static inline __attribute__((always_inline))
#else
#define SFJ_CT_BRIDGE_NOINLINE
#define SFJ_CT_BRIDGE_ALWAYS_INLINE static inline
#endif

#if defined(__clang__)
#if __has_attribute(no_stack_protector)
#define SFJ_CT_BRIDGE_NO_SSP __attribute__((no_stack_protector))
#else
#define SFJ_CT_BRIDGE_NO_SSP
#endif
#elif defined(__GNUC__) && (__GNUC__ >= 11)
#define SFJ_CT_BRIDGE_NO_SSP __attribute__((no_stack_protector))
#else
#define SFJ_CT_BRIDGE_NO_SSP
#endif

#if defined(__SANITIZE_ADDRESS__)
#define SFJ_ASAN_ACTIVE 1
#elif defined(__has_feature)
#if __has_feature(address_sanitizer)
#define SFJ_ASAN_ACTIVE 1
#endif
#endif

static int g_sfj_vault_last_dit_posture = SFJ_DIT_UNAVAILABLE;

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_last_dit_posture(void);
SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_last_dit_posture(void)
{
    return (int32_t)__atomic_load_n(&g_sfj_vault_last_dit_posture, __ATOMIC_ACQUIRE);
}

static void sfj_ct_bridge_scrub_u64(uint64_t *p, size_t n)
{
    volatile uint64_t *vp = (volatile uint64_t *)p;
    for (size_t i = 0U; i < n; ++i) {
        vp[i] = 0ULL;
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" :: "r"(vp) : "memory");
#endif
}

static uint64_t sfj_ct_bridge_scrub_verify_u64(uint64_t *p, size_t n)
{
    return sfj_ws_wipe_verify_u64((volatile uint64_t *)p, n);
}

/* =========================================================================
 * Signal Masking & Host Fault-Signal Posture Check Across Secret Regions (SFC-026)
 *
 * Blocks maskable signals outside the synchronous fault set
 * (SIGSEGV/BUS/FPE/ILL/TRAP/SYS/ABRT) via direct Linux SYS_rt_sigprocmask
 * on a scalar 64-bit mask (zero stack sigset_t array, zero sigfillset@plt,
 * zero __stack_chk_fail@plt) BEFORE workspace acquisition, secret load, or
 * PSTATE.DIT entry, and restores the exact caller signal mask strictly AFTER
 * all owned transient workspace state is wiped and readback-verified
 * (including all error and retry exits).
 *
 * Per POSIX and Owner Decision #2, the synchronous fault set
 * (SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS, SIGABRT) remains
 * unmasked; sfj_host_signal_posture_check() enforces fail-closed host
 * posture by rejecting any non-default disposition (!= SIG_DFL or SA_SIGINFO)
 * installed on those 7 catchable excluded signals before secret work begins.
 * ========================================================================= */

#ifdef SFJ_TEST_HOOKS
typedef void (*sfj_test_midsign_hook_fn)(const sfj_arm64_sign_ws_t *ws, void *ctx);
static int g_sfj_test_fail_sigmask_enter = 0;
static sfj_test_midsign_hook_fn g_sfj_test_midsign_hook = NULL;
static void *g_sfj_test_midsign_ctx = NULL;

SFJ_CT_BRIDGE_LINKAGE void sfj_test_set_fail_sigmask_enter(int fail);
SFJ_CT_BRIDGE_LINKAGE void sfj_test_set_fail_sigmask_enter(int fail)
{
    __atomic_store_n(&g_sfj_test_fail_sigmask_enter, fail ? 1 : 0, __ATOMIC_RELEASE);
}

SFJ_CT_BRIDGE_LINKAGE void sfj_test_set_midsign_hook(
    sfj_test_midsign_hook_fn fn, void *ctx);
SFJ_CT_BRIDGE_LINKAGE void sfj_test_set_midsign_hook(
    sfj_test_midsign_hook_fn fn, void *ctx)
{
    __atomic_store_n(&g_sfj_test_midsign_ctx, ctx, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_test_midsign_hook, fn, __ATOMIC_RELEASE);
}
#endif

#if defined(__linux__)
#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(SIGSEGV >= 1 && SIGSEGV <= 64, "SIGSEGV in 1..64");
_Static_assert(SIGBUS  >= 1 && SIGBUS  <= 64, "SIGBUS in 1..64");
_Static_assert(SIGFPE  >= 1 && SIGFPE  <= 64, "SIGFPE in 1..64");
_Static_assert(SIGILL  >= 1 && SIGILL  <= 64, "SIGILL in 1..64");
_Static_assert(SIGTRAP >= 1 && SIGTRAP <= 64, "SIGTRAP in 1..64");
_Static_assert(SIGSYS  >= 1 && SIGSYS  <= 64, "SIGSYS in 1..64");
_Static_assert(SIGABRT >= 1 && SIGABRT <= 64, "SIGABRT in 1..64");
_Static_assert(SIGKILL >= 1 && SIGKILL <= 64, "SIGKILL in 1..64");
_Static_assert(SIGSTOP >= 1 && SIGSTOP <= 64, "SIGSTOP in 1..64");
#endif

struct sfj_kernel_sigaction {
    void (*ksa_handler)(int);
    unsigned long ksa_flags;
    void (*ksa_restorer)(void);
    uint64_t ksa_mask;
};

static const uint64_t SFJ_LINUX_EXCLUDED_SIG_BITS =
    (1ULL << ((unsigned)SIGSEGV - 1U)) |
    (1ULL << ((unsigned)SIGBUS  - 1U)) |
    (1ULL << ((unsigned)SIGFPE  - 1U)) |
    (1ULL << ((unsigned)SIGILL  - 1U)) |
    (1ULL << ((unsigned)SIGTRAP - 1U)) |
    (1ULL << ((unsigned)SIGSYS  - 1U)) |
    (1ULL << ((unsigned)SIGABRT - 1U)) |
    (1ULL << ((unsigned)SIGKILL - 1U)) |
    (1ULL << ((unsigned)SIGSTOP - 1U));

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE SFJ_CT_BRIDGE_NO_SSP int32_t
sfj_host_signal_posture_check(void)
{
    static const int excluded_catchable[7] = {
        SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS, SIGABRT
    };
    for (size_t i = 0U; i < 7U; ++i) {
        struct sfj_kernel_sigaction old_ksa;
        old_ksa.ksa_handler = SIG_IGN;
        old_ksa.ksa_flags = 0UL;
        old_ksa.ksa_restorer = NULL;
        old_ksa.ksa_mask = 0ULL;
        long rc = syscall(SYS_rt_sigaction, excluded_catchable[i],
                          (const void *)NULL, &old_ksa, (size_t)8U);
        if (rc != 0L) {
            return SFJ_ERROR;
        }
        if (old_ksa.ksa_handler != SIG_DFL ||
            (old_ksa.ksa_flags & (unsigned long)SA_SIGINFO) != 0UL) {
            return SFJ_ERROR;
        }
    }
    return SFJ_OK;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE SFJ_CT_BRIDGE_NO_SSP sfj_sigmask_state_t
sfj_sigmask_enter(void)
{
    sfj_sigmask_state_t st;
    st.mask = 0ULL;
    st.ok = 0;
#ifdef SFJ_TEST_HOOKS
    if (__atomic_load_n(&g_sfj_test_fail_sigmask_enter, __ATOMIC_ACQUIRE) != 0) {
        return st;
    }
#endif
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        return st;
    }
#endif
    static const uint64_t block_mask = ~SFJ_LINUX_EXCLUDED_SIG_BITS;
    uint64_t old_mask = 0ULL;
    long rc = syscall(SYS_rt_sigprocmask, SIG_BLOCK,
                      &block_mask, &old_mask, (size_t)8U);
    if (rc != 0L) {
        return st;
    }
    st.mask = old_mask;
    st.ok = 1;
    return st;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE SFJ_CT_BRIDGE_NO_SSP void
sfj_sigmask_leave(sfj_sigmask_state_t state)
{
    if (!state.ok) {
        return;
    }
    uint64_t restore_mask = state.mask;
    long rc = syscall(SYS_rt_sigprocmask, SIG_SETMASK,
                      &restore_mask, (void *)NULL, (size_t)8U);
    if (rc != 0L) {
        abort();
    }
}
#elif defined(__unix__) || defined(__APPLE__)
SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE int32_t
sfj_host_signal_posture_check(void)
{
    static const int excluded_catchable[7] = {
        SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS, SIGABRT
    };
    for (size_t i = 0U; i < 7U; ++i) {
        struct sigaction old_sa;
        memset(&old_sa, 0, sizeof(old_sa));
        if (sigaction(excluded_catchable[i], NULL, &old_sa) != 0) {
            return SFJ_ERROR;
        }
        if ((old_sa.sa_flags & SA_SIGINFO) != 0 || old_sa.sa_handler != SIG_DFL) {
            return SFJ_ERROR;
        }
    }
    return SFJ_OK;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE sfj_sigmask_state_t
sfj_sigmask_enter(void)
{
    sfj_sigmask_state_t st = sfj_sigmask_none();
#ifdef SFJ_TEST_HOOKS
    if (__atomic_load_n(&g_sfj_test_fail_sigmask_enter, __ATOMIC_ACQUIRE) != 0) {
        return st;
    }
#endif
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        return st;
    }
#endif
    sigset_t block_set, saved_set;
    if (sizeof(sigset_t) > sizeof(st.mask) || sigfillset(&block_set) != 0) {
        return st;
    }
    (void)sigdelset(&block_set, SIGSEGV);
    (void)sigdelset(&block_set, SIGBUS);
    (void)sigdelset(&block_set, SIGFPE);
    (void)sigdelset(&block_set, SIGILL);
    (void)sigdelset(&block_set, SIGTRAP);
    (void)sigdelset(&block_set, SIGSYS);
    (void)sigdelset(&block_set, SIGABRT);
    (void)sigdelset(&block_set, SIGKILL);
    (void)sigdelset(&block_set, SIGSTOP);
    if (pthread_sigmask(SIG_BLOCK, &block_set, &saved_set) != 0) {
        return st;
    }
    memcpy(st.mask, &saved_set, sizeof(saved_set));
    st.ok = 1;
    return st;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE void
sfj_sigmask_leave(sfj_sigmask_state_t state)
{
    if (!state.ok) {
        return;
    }
    sigset_t saved_set;
    memcpy(&saved_set, state.mask, sizeof(saved_set));
    if (pthread_sigmask(SIG_SETMASK, &saved_set, NULL) != 0) {
        abort();
    }
}
#else
SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE int32_t
sfj_host_signal_posture_check(void)
{
    return SFJ_OK;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE sfj_sigmask_state_t
sfj_sigmask_enter(void)
{
    sfj_sigmask_state_t st = sfj_sigmask_none();
    st.ok = 1;
    return st;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE void
sfj_sigmask_leave(sfj_sigmask_state_t state)
{
    (void)state;
}
#endif

/* =========================================================================
 * Guarded, Mlocked, MADV_DONTFORK/MADV_DONTDUMP Fallback Workspace Arena
 *
 * Every slot occupies its own page-aligned, mlocked, MADV_DONTFORK,
 * MADV_DONTDUMP range flanked directly BELOW and ABOVE by a PROT_NONE guard
 * page:
 *   [PROT_NONE][slot 0][PROT_NONE][slot 1]...[PROT_NONE][slot N-1][PROT_NONE]
 *
 * On AArch64 while SP points inside ws->jasmin_stack (ws+1408..3456), placing
 * a PROT_NONE guard page directly below EVERY slot base guarantees that even
 * if another thread installs a non-SA_ONSTACK handler for an unblocked fault
 * signal mid-sign, pushing a ~4.7 KiB rt_sigframe overflows into PROT_NONE
 * and fails closed with an immediate kernel SIGSEGV rather than clobbering an
 * adjacent workspace. PROT_NONE guard pages are not mlocked and do not count
 * toward RLIMIT_MEMLOCK (8 * 4 KiB = 32 KiB <= 64 KiB on 4 KiB-page hosts).
 * ========================================================================= */

#define SFJ_ARM64_WS_POOL_SLOTS 8U

struct sfj_ws_pool_s {
    void *map_base;
    size_t map_bytes;
    uint8_t *slots_base;
    size_t slot_data_bytes;
    size_t slot_stride;
    size_t page_size;
    int64_t owner_pid;
    int state;   /* 0 = uninit, 2 = ready, 3 = failed */
    int mlocked; /* 1 iff mlock() succeeded for every slot */
    int init_lock;
    uint32_t busy_mask;
};

static struct sfj_ws_pool_s g_sfj_ws_pool = {
    NULL, 0U, NULL, 0U, 0U, 0U, 0LL, 0, 0, 0, 0U
};

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE uint64_t
sfj_arm64_ws_wipe_verify_scratch(sfj_arm64_sign_ws_t *ws)
{
    if (ws == NULL) {
        return ~0ULL;
    }
    return sfj_arm64_ws_wipe_verify_scratch_inline(ws);
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE uint64_t
sfj_arm64_ws_wipe_verify_all(sfj_arm64_sign_ws_t *ws)
{
    if (ws == NULL) {
        return ~0ULL;
    }
    return sfj_arm64_ws_wipe_verify_all_inline(ws);
}

static int64_t sfj_ws_current_pid(void)
{
#if defined(__linux__) || defined(__unix__)
    return (int64_t)getpid();
#else
    return 1LL;
#endif
}

static SFJ_CT_BRIDGE_NOINLINE int sfj_arm64_ws_pool_ensure_init(void)
{
    int64_t cur_pid = sfj_ws_current_pid();
    if (__atomic_load_n(&g_sfj_ws_pool.state, __ATOMIC_ACQUIRE) == 2 &&
        __atomic_load_n(&g_sfj_ws_pool.owner_pid, __ATOMIC_ACQUIRE) == cur_pid &&
        __atomic_load_n(&g_sfj_ws_pool.mlocked, __ATOMIC_ACQUIRE) == 1) {
        return 1;
    }

    while (__atomic_exchange_n(&g_sfj_ws_pool.init_lock, 1, __ATOMIC_ACQUIRE) != 0) {
        /* Brief spin while another thread maps/locks the fallback arena. */
    }

    int st = __atomic_load_n(&g_sfj_ws_pool.state, __ATOMIC_RELAXED);
    int64_t prev_pid = __atomic_load_n(&g_sfj_ws_pool.owner_pid, __ATOMIC_RELAXED);
    if (st == 2 && prev_pid == cur_pid && g_sfj_ws_pool.mlocked == 1) {
        __atomic_store_n(&g_sfj_ws_pool.init_lock, 0, __ATOMIC_RELEASE);
        return 1;
    }

    /* Fork safety: in a forked child, NEVER touch or unmap parent's MADV_DONTFORK range. */
    if (st == 2 && prev_pid != cur_pid) {
        g_sfj_ws_pool.map_base = NULL;
        g_sfj_ws_pool.map_bytes = 0U;
        g_sfj_ws_pool.slots_base = NULL;
        g_sfj_ws_pool.slot_data_bytes = 0U;
        g_sfj_ws_pool.slot_stride = 0U;
        g_sfj_ws_pool.page_size = 0U;
        g_sfj_ws_pool.mlocked = 0;
        __atomic_store_n(&g_sfj_ws_pool.busy_mask, 0U, __ATOMIC_RELAXED);
        __atomic_store_n(&g_sfj_ws_pool.state, 0, __ATOMIC_RELAXED);
    }

#if defined(__linux__) || defined(__unix__)
    long ps = sysconf(_SC_PAGESIZE);
    size_t page_sz = (ps > 0L) ? (size_t)ps : 4096U;
    size_t slot_data_bytes =
        ((sizeof(sfj_arm64_sign_ws_t) + page_sz - 1U) / page_sz) * page_sz;
    size_t slot_stride = slot_data_bytes + page_sz;
    size_t total_bytes = page_sz + (size_t)SFJ_ARM64_WS_POOL_SLOTS * slot_stride;

    void *base = mmap(NULL, total_bytes, PROT_NONE,
                      MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (base == MAP_FAILED) {
        __atomic_store_n(&g_sfj_ws_pool.state, 3, __ATOMIC_RELEASE);
        __atomic_store_n(&g_sfj_ws_pool.init_lock, 0, __ATOMIC_RELEASE);
        return 0;
    }

    uint8_t *slots_base = (uint8_t *)base + page_sz;
    uint32_t locked_slots = 0U;
    for (uint32_t i = 0U; i < SFJ_ARM64_WS_POOL_SLOTS; ++i) {
        uint8_t *slot_mem = slots_base + (size_t)i * slot_stride;
        if (mprotect(slot_mem, slot_data_bytes, PROT_READ | PROT_WRITE) != 0) {
            goto init_fail;
        }
#if defined(__linux__)
#ifndef MADV_DONTFORK
#error "MADV_DONTFORK is required on Linux for guarded secret scratch arenas"
#endif
#ifndef MADV_DONTDUMP
#error "MADV_DONTDUMP is required on Linux for guarded secret scratch arenas"
#endif
        if (madvise(slot_mem, slot_data_bytes, MADV_DONTFORK) != 0 ||
            madvise(slot_mem, slot_data_bytes, MADV_DONTDUMP) != 0) {
            goto init_fail;
        }
#endif
        if (mlock(slot_mem, slot_data_bytes) != 0) {
            goto init_fail;
        }
        locked_slots = i + 1U;
        if (sfj_arm64_ws_wipe_verify_all((sfj_arm64_sign_ws_t *)(void *)slot_mem) != 0ULL) {
            goto init_fail;
        }
    }

    g_sfj_ws_pool.map_base = base;
    g_sfj_ws_pool.map_bytes = total_bytes;
    g_sfj_ws_pool.slots_base = slots_base;
    g_sfj_ws_pool.slot_data_bytes = slot_data_bytes;
    g_sfj_ws_pool.slot_stride = slot_stride;
    g_sfj_ws_pool.page_size = page_sz;
    __atomic_store_n(&g_sfj_ws_pool.owner_pid, cur_pid, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_ws_pool.mlocked, 1, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_ws_pool.busy_mask, 0U, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_ws_pool.state, 2, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_ws_pool.init_lock, 0, __ATOMIC_RELEASE);
    return 1;

init_fail:
    for (uint32_t j = 0U; j < locked_slots; ++j) {
        uint8_t *slot_mem = slots_base + (size_t)j * slot_stride;
        (void)munlock(slot_mem, slot_data_bytes);
    }
    (void)munmap(base, total_bytes);
    __atomic_store_n(&g_sfj_ws_pool.state, 3, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_ws_pool.init_lock, 0, __ATOMIC_RELEASE);
    return 0;
#else
    __atomic_store_n(&g_sfj_ws_pool.state, 3, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_ws_pool.init_lock, 0, __ATOMIC_RELEASE);
    return 0;
#endif
}

static SFJ_CT_BRIDGE_NOINLINE sfj_arm64_sign_ws_t *
sfj_arm64_ws_try_acquire(void)
{
    if (!sfj_arm64_ws_pool_ensure_init()) {
        return NULL;
    }
    for (uint32_t attempt = 0U; attempt < 64U; ++attempt) {
        uint32_t cur = __atomic_load_n(&g_sfj_ws_pool.busy_mask, __ATOMIC_ACQUIRE);
        for (uint32_t idx = 0U; idx < SFJ_ARM64_WS_POOL_SLOTS; ++idx) {
            uint32_t bit = (1U << idx);
            if ((cur & bit) == 0U) {
                uint32_t next = cur | bit;
                if (__atomic_compare_exchange_n(
                        &g_sfj_ws_pool.busy_mask, &cur, next, 0,
                        __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) {
                    uint8_t *slot_mem =
                        g_sfj_ws_pool.slots_base +
                        (size_t)idx * g_sfj_ws_pool.slot_stride;
                    return (sfj_arm64_sign_ws_t *)(void *)slot_mem;
                }
                break;
            }
        }
        if ((cur & ((1U << SFJ_ARM64_WS_POOL_SLOTS) - 1U)) ==
            ((1U << SFJ_ARM64_WS_POOL_SLOTS) - 1U)) {
            return NULL;
        }
    }
    return NULL;
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE sfj_arm64_sign_ws_t *
sfj_arm64_ws_acquire_standalone(void)
{
    return sfj_arm64_ws_try_acquire();
}

SFJ_CT_BRIDGE_LINKAGE SFJ_CT_BRIDGE_NOINLINE void
sfj_arm64_ws_release_fallback(sfj_arm64_sign_ws_t *ws)
{
    if (ws == NULL) {
        return;
    }
    if (__atomic_load_n(&g_sfj_ws_pool.state, __ATOMIC_ACQUIRE) != 2) {
        return;
    }
    uint8_t *base = g_sfj_ws_pool.slots_base;
    size_t stride = g_sfj_ws_pool.slot_stride;
    if (base == NULL || stride == 0U) {
        return;
    }
    uintptr_t p = (uintptr_t)ws;
    uintptr_t lo = (uintptr_t)base;
    uintptr_t span = (uintptr_t)SFJ_ARM64_WS_POOL_SLOTS * (uintptr_t)stride;
    if (p < lo || (p - lo) >= span) {
        return;
    }
    uintptr_t diff = p - lo;
    if ((diff % (uintptr_t)stride) != 0U) {
        return;
    }
    uint32_t slot = (uint32_t)(diff / (uintptr_t)stride);
    if (slot >= SFJ_ARM64_WS_POOL_SLOTS) {
        return;
    }
    uint32_t bit = (1U << slot);
    __atomic_fetch_and(&g_sfj_ws_pool.busy_mask, ~bit, __ATOMIC_RELEASE);
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_arm64_ws_pool_is_mlocked(void)
{
    if (!sfj_arm64_ws_pool_ensure_init()) {
        return 0;
    }
    return (__atomic_load_n(&g_sfj_ws_pool.mlocked, __ATOMIC_ACQUIRE) == 1) ? 1 : 0;
}

static inline uint64_t sfj_ct_load_be64(const uint8_t p[8])
{
    return ((uint64_t)p[0] << 56) |
           ((uint64_t)p[1] << 48) |
           ((uint64_t)p[2] << 40) |
           ((uint64_t)p[3] << 32) |
           ((uint64_t)p[4] << 24) |
           ((uint64_t)p[5] << 16) |
           ((uint64_t)p[6] <<  8) |
           ((uint64_t)p[7]);
}

static inline void sfj_ct_store_be64(uint8_t p[8], uint64_t v)
{
    p[0] = (uint8_t)(v >> 56);
    p[1] = (uint8_t)(v >> 48);
    p[2] = (uint8_t)(v >> 40);
    p[3] = (uint8_t)(v >> 32);
    p[4] = (uint8_t)(v >> 24);
    p[5] = (uint8_t)(v >> 16);
    p[6] = (uint8_t)(v >>  8);
    p[7] = (uint8_t)(v);
}

static inline void sfj_ct_be32_to_le4(const uint8_t in[32], uint64_t out[4])
{
    out[3] = sfj_ct_load_be64(in +  0U);
    out[2] = sfj_ct_load_be64(in +  8U);
    out[1] = sfj_ct_load_be64(in + 16U);
    out[0] = sfj_ct_load_be64(in + 24U);
}

static inline void sfj_ct_le4_to_be32(const uint64_t in[4], uint8_t out[32])
{
    sfj_ct_store_be64(out +  0U, in[3]);
    sfj_ct_store_be64(out +  8U, in[2]);
    sfj_ct_store_be64(out + 16U, in[1]);
    sfj_ct_store_be64(out + 24U, in[0]);
}

struct sfj_vault_frame {
    uint64_t d_le[4];
    uint64_t k_le[4];
    uint8_t  out_r_be[32];
    uint8_t  out_s_be[32];
};

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_ct_available(void)
{
#if defined(__x86_64__)
    return sfj_cpu_has_adx_bmi2() ? 1 : 0;
#elif defined(__aarch64__)
    return sfj_cpu_has_arm_dit() ? 1 : 0;
#else
    return 0;
#endif
}

/*
 * Core implementation of one constant-time ECDSA signing attempt ([k]G + r + s)
 * strictly on caller-supplied mlocked vault limb buffers and a locked 64-byte
 * aligned workspace (either caller-supplied or acquired from the internal
 * mlocked/guarded fallback arena). Always inlined into both legacy
 * sfj_vault_sign_core_ct and workspace-explicit sfj_vault_sign_core_ct_ws so
 * every linked entrypoint owns one complete single-outer PSTATE.DIT frame.
 */
SFJ_CT_BRIDGE_ALWAYS_INLINE int32_t sfj_vault_sign_core_ct_impl(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    sfj_arm64_sign_ws_t *caller_ws,
    int keep_attempt_bufs)
{
    if (out_r == NULL || out_s == NULL || d == NULL || k == NULL || z == NULL) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        if (out_r != NULL) {
            sfj_ct_bridge_scrub_u64(out_r, 4U);
        }
        if (out_s != NULL) {
            sfj_ct_bridge_scrub_u64(out_s, 4U);
        }
        return SFJ_ERROR;
    }
    if (!sfj_vault_ct_available()) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return -1;
    }
    if (curve_id != (uint32_t)SFJ_K1_ECDSA && curve_id != (uint32_t)SFJ_P256_ECDSA) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return SFJ_ERROR;
    }

    if (caller_ws != NULL && (((uintptr_t)caller_ws) & 63U) != 0U) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return SFJ_ERROR;
    }

    sfj_sigmask_state_t saved_sigmask = sfj_sigmask_enter();
    if (!saved_sigmask.ok) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return SFJ_ERROR;
    }

    int acquired_fb = 0;
    sfj_arm64_sign_ws_t *ws = caller_ws;
    if (ws == NULL) {
        ws = sfj_arm64_ws_try_acquire();
        if (ws == NULL) {
            __atomic_store_n(&g_sfj_vault_last_dit_posture,
                             SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
            sfj_ct_bridge_scrub_u64(out_r, 4U);
            sfj_ct_bridge_scrub_u64(out_s, 4U);
            sfj_sigmask_leave(saved_sigmask);
            return SFJ_ERROR;
        }
        acquired_fb = 1;
    }

#if defined(__x86_64__)
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     sfj_dit_posture(), __ATOMIC_RELEASE);
    int32_t ret = SFJ_ERROR;
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        /* Note secp256k1 kernel argument order: (out_rs, d, k, z, comb_tbl). */
        uint64_t rc = sfj_k1_sign_core_ct_x86(
            ws->out_pair, d, k, z, sfj_k1_ct_comb_table);
        for (size_t i = 0U; i < 4U; ++i) {
            out_r[i] = ws->out_pair[i];
            out_s[i] = ws->out_pair[4U + i];
        }
        ret = (int32_t)rc;
    } else {
        /* Note P-256 kernel argument order: (out_r, out_s, k, d, z, comb_tbl). */
        ret = sfj_p256_sign_core_ct_x86(
            out_r, out_s, k, d, z, sfj_p256_precomp_ct_table);
    }
#ifdef SFJ_TEST_HOOKS
    {
        sfj_test_midsign_hook_fn hook =
            __atomic_load_n(&g_sfj_test_midsign_hook, __ATOMIC_ACQUIRE);
        if (hook != NULL) {
            hook(ws, __atomic_load_n(&g_sfj_test_midsign_ctx, __ATOMIC_ACQUIRE));
        }
    }
#endif
    uint64_t wipe_or = keep_attempt_bufs
        ? (sfj_arm64_ws_wipe_verify_scratch(ws) |
           sfj_ct_bridge_scrub_verify_u64(ws->out_pair, 8U))
        : sfj_arm64_ws_wipe_verify_all(ws);
    if (wipe_or != 0ULL) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        ret = SFJ_ERROR;
    }
    if (acquired_fb) {
        sfj_arm64_ws_release_fallback(ws);
    }
    sfj_sigmask_leave(saved_sigmask);
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        ret = SFJ_ERROR;
    }
#endif
    return ret;
#elif defined(__aarch64__)
    /* Single outer PSTATE.DIT frame (V032-H-022 / R1-02 / R1-19):
     * enter once, verify live bit-24 readback before secret work, call
     * no-nested-DIT *_in_dit leaf helper strictly on locked workspace ws,
     * wipe + verify ws inside DIT, re-verify bit 24 before exit, and restore
     * caller's prior DIT state with exact saved_dit token on every exit. */
    uint64_t saved_dit = sfj_arm_dit_enter();
    int dit_before = sfj_arm_dit_is_active();
    if ((saved_dit & 1ULL) == 0ULL || !dit_before) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        if (keep_attempt_bufs) {
            (void)sfj_arm64_ws_wipe_verify_scratch(ws);
            (void)sfj_ct_bridge_scrub_verify_u64(ws->out_pair, 8U);
        } else {
            (void)sfj_arm64_ws_wipe_verify_all(ws);
        }
        sfj_arm_dit_leave(saved_dit);
        if (acquired_fb) {
            sfj_arm64_ws_release_fallback(ws);
        }
        sfj_sigmask_leave(saved_sigmask);
        return SFJ_ERROR;
    }

    int32_t ret = SFJ_ERROR;
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        /* Note secp256k1 kernel argument order: (out_rs, d, k, z, comb_tbl, ws). */
        uint64_t rc = sfj_k1_sign_core_ct_arm_in_dit(
            ws->out_pair, d, k, z, sfj_k1_ct_comb_table, ws);
        for (size_t i = 0U; i < 4U; ++i) {
            out_r[i] = ws->out_pair[i];
            out_s[i] = ws->out_pair[4U + i];
        }
        ret = (int32_t)rc;
    } else {
        /* Note P-256 kernel argument order: (out_r, out_s, k, d, z, ws). */
        ret = sfj_p256_sign_core_ct_arm_in_dit(out_r, out_s, k, d, z, ws);
    }

#ifdef SFJ_TEST_HOOKS
    {
        sfj_test_midsign_hook_fn hook =
            __atomic_load_n(&g_sfj_test_midsign_hook, __ATOMIC_ACQUIRE);
        if (hook != NULL) {
            hook(ws, __atomic_load_n(&g_sfj_test_midsign_ctx, __ATOMIC_ACQUIRE));
        }
    }
#endif

    uint64_t wipe_or = keep_attempt_bufs
        ? (sfj_arm64_ws_wipe_verify_scratch(ws) |
           sfj_ct_bridge_scrub_verify_u64(ws->out_pair, 8U))
        : sfj_arm64_ws_wipe_verify_all(ws);

    int dit_after = sfj_arm_dit_is_active();
    int verified_posture = (dit_before && dit_after) ? SFJ_DIT_ENFORCED
                                                     : SFJ_DIT_UNAVAILABLE;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     verified_posture, __ATOMIC_RELEASE);
    if (!dit_after || wipe_or != 0ULL) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        ret = SFJ_ERROR;
    }
    sfj_arm_dit_leave(saved_dit);
    if (acquired_fb) {
        sfj_arm64_ws_release_fallback(ws);
    }
    sfj_sigmask_leave(saved_sigmask);
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        ret = SFJ_ERROR;
    }
#endif
    return ret;
#else
    (void)keep_attempt_bufs;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
    sfj_ct_bridge_scrub_u64(out_r, 4U);
    sfj_ct_bridge_scrub_u64(out_s, 4U);
    (void)sfj_arm64_ws_wipe_verify_all(ws);
    if (acquired_fb) {
        sfj_arm64_ws_release_fallback(ws);
    }
    sfj_sigmask_leave(saved_sigmask);
    return -1;
#endif
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_core_ct_ws(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    sfj_arm64_sign_ws_t *ws)
{
    return sfj_vault_sign_core_ct_impl(curve_id, out_r, out_s, d, k, z, ws, 0);
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_core_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4])
{
    return sfj_vault_sign_core_ct_impl(curve_id, out_r, out_s, d, k, z, NULL, 0);
}

/*
 * Checked vault signing boundary enforcing r == ([k]G).x mod n binding (A2-02 / V032-H-014):
 * - verify_r_from_k == 0 is unconditionally rejected with SFJ_ERROR, SFJ_DIT_NOT_RUN posture,
 *   and zeroed outputs before entering any secret signing leaf.
 * - When expected_r != NULL, verifies in constant time that the k-derived r equals expected_r;
 *   any mismatch zeroes outputs and fails closed with SFJ_ERROR.
 */
SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_s_checked_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    const uint64_t expected_r[4],
    int verify_r_from_k);

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_s_checked_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    const uint64_t expected_r[4],
    int verify_r_from_k)
{
    if (verify_r_from_k == 0 || out_r == NULL || out_s == NULL ||
        d == NULL || k == NULL || z == NULL) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        if (out_r != NULL) {
            sfj_ct_bridge_scrub_u64(out_r, 4U);
        }
        if (out_s != NULL) {
            sfj_ct_bridge_scrub_u64(out_s, 4U);
        }
        return SFJ_ERROR;
    }

    int32_t rc = sfj_vault_sign_core_ct(curve_id, out_r, out_s, d, k, z);
    if (rc != SFJ_OK) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return rc;
    }

    if (expected_r != NULL) {
        uint64_t diff = (out_r[0] ^ expected_r[0]) |
                        (out_r[1] ^ expected_r[1]) |
                        (out_r[2] ^ expected_r[2]) |
                        (out_r[3] ^ expected_r[3]);
        if (diff != 0ULL) {
            sfj_ct_bridge_scrub_u64(out_r, 4U);
            sfj_ct_bridge_scrub_u64(out_s, 4U);
            return SFJ_ERROR;
        }
    }
    return SFJ_OK;
}

SFJ_CT_BRIDGE_ALWAYS_INLINE int32_t sfj_vault_scalar_mul_base_ct_impl(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4],
    sfj_arm64_sign_ws_t *caller_ws)
{
    if (out_x == NULL || out_y == NULL || k == NULL) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        if (out_x != NULL) {
            sfj_ct_bridge_scrub_u64(out_x, 4U);
        }
        if (out_y != NULL) {
            sfj_ct_bridge_scrub_u64(out_y, 4U);
        }
        return SFJ_ERROR;
    }
    if (!sfj_vault_ct_available()) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return -1;
    }
    if (curve_id != (uint32_t)SFJ_K1_ECDSA && curve_id != (uint32_t)SFJ_P256_ECDSA) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return SFJ_ERROR;
    }

    if (caller_ws != NULL && (((uintptr_t)caller_ws) & 63U) != 0U) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return SFJ_ERROR;
    }

    sfj_sigmask_state_t saved_sigmask = sfj_sigmask_enter();
    if (!saved_sigmask.ok) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return SFJ_ERROR;
    }

    int acquired_fb = 0;
    sfj_arm64_sign_ws_t *ws = caller_ws;
    if (ws == NULL) {
        ws = sfj_arm64_ws_try_acquire();
        if (ws == NULL) {
            __atomic_store_n(&g_sfj_vault_last_dit_posture,
                             SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
            sfj_ct_bridge_scrub_u64(out_x, 4U);
            sfj_ct_bridge_scrub_u64(out_y, 4U);
            sfj_sigmask_leave(saved_sigmask);
            return SFJ_ERROR;
        }
        acquired_fb = 1;
    }

#if defined(__x86_64__)
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     sfj_dit_posture(), __ATOMIC_RELEASE);
    int32_t ret = SFJ_INVALID;
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        uint64_t finite = sfj_k1_scalar_mul_base_ct_x86(
            ws->out_pair, k, sfj_k1_ct_comb_table);
        for (size_t i = 0U; i < 4U; ++i) {
            out_x[i] = ws->out_pair[i];
            out_y[i] = ws->out_pair[4U + i];
        }
        ret = (finite == 1ULL) ? SFJ_OK : SFJ_INVALID;
    } else {
        sfj_p256_scalar_mul_base_ct_x86(out_x, out_y, k, sfj_p256_precomp_ct_table);
        uint64_t nz = out_x[0] | out_x[1] | out_x[2] | out_x[3] |
                      out_y[0] | out_y[1] | out_y[2] | out_y[3];
        ret = (nz != 0ULL) ? SFJ_OK : SFJ_INVALID;
    }
#ifdef SFJ_TEST_HOOKS
    {
        sfj_test_midsign_hook_fn hook =
            __atomic_load_n(&g_sfj_test_midsign_hook, __ATOMIC_ACQUIRE);
        if (hook != NULL) {
            hook(ws, __atomic_load_n(&g_sfj_test_midsign_ctx, __ATOMIC_ACQUIRE));
        }
    }
#endif
    if (sfj_arm64_ws_wipe_verify_all(ws) != 0ULL) {
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        ret = SFJ_ERROR;
    }
    if (acquired_fb) {
        sfj_arm64_ws_release_fallback(ws);
    }
    sfj_sigmask_leave(saved_sigmask);
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        ret = SFJ_ERROR;
    }
#endif
    return ret;
#elif defined(__aarch64__)
    uint64_t saved_dit = sfj_arm_dit_enter();
    int dit_before = sfj_arm_dit_is_active();
    if ((saved_dit & 1ULL) == 0ULL || !dit_before) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        (void)sfj_arm64_ws_wipe_verify_all(ws);
        sfj_arm_dit_leave(saved_dit);
        if (acquired_fb) {
            sfj_arm64_ws_release_fallback(ws);
        }
        sfj_sigmask_leave(saved_sigmask);
        return SFJ_ERROR;
    }

    int32_t ret = SFJ_ERROR;
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        uint64_t finite = sfj_k1_scalar_mul_base_ct_arm_in_dit(
            ws->out_pair, k, sfj_k1_ct_comb_table, ws);
        for (size_t i = 0U; i < 4U; ++i) {
            out_x[i] = ws->out_pair[i];
            out_y[i] = ws->out_pair[4U + i];
        }
        ret = (finite == 1ULL) ? SFJ_OK : SFJ_INVALID;
    } else {
        sfj_p256_scalar_mul_base_ct_arm_in_dit(out_x, out_y, k, ws);
        uint64_t nz = out_x[0] | out_x[1] | out_x[2] | out_x[3] |
                      out_y[0] | out_y[1] | out_y[2] | out_y[3];
        ret = (nz != 0ULL) ? SFJ_OK : SFJ_INVALID;
    }

#ifdef SFJ_TEST_HOOKS
    {
        sfj_test_midsign_hook_fn hook =
            __atomic_load_n(&g_sfj_test_midsign_hook, __ATOMIC_ACQUIRE);
        if (hook != NULL) {
            hook(ws, __atomic_load_n(&g_sfj_test_midsign_ctx, __ATOMIC_ACQUIRE));
        }
    }
#endif

    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_all(ws);

    int dit_after = sfj_arm_dit_is_active();
    int verified_posture = (dit_before && dit_after) ? SFJ_DIT_ENFORCED
                                                     : SFJ_DIT_UNAVAILABLE;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     verified_posture, __ATOMIC_RELEASE);
    if (!dit_after || wipe_or != 0ULL) {
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        ret = SFJ_ERROR;
    }
    sfj_arm_dit_leave(saved_dit);
    if (acquired_fb) {
        sfj_arm64_ws_release_fallback(ws);
    }
    sfj_sigmask_leave(saved_sigmask);
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        ret = SFJ_ERROR;
    }
#endif
    return ret;
#else
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
    sfj_ct_bridge_scrub_u64(out_x, 4U);
    sfj_ct_bridge_scrub_u64(out_y, 4U);
    (void)sfj_arm64_ws_wipe_verify_all(ws);
    if (acquired_fb) {
        sfj_arm64_ws_release_fallback(ws);
    }
    sfj_sigmask_leave(saved_sigmask);
    return -1;
#endif
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_scalar_mul_base_ct_ws(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4],
    sfj_arm64_sign_ws_t *ws)
{
    return sfj_vault_scalar_mul_base_ct_impl(curve_id, out_x, out_y, k, ws);
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_scalar_mul_base_ct(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4])
{
    return sfj_vault_scalar_mul_base_ct_impl(curve_id, out_x, out_y, k, NULL);
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_sign_attempt_v1(
    struct sfj_vault_frame *frame,
    const struct sfj_attempt_v1 *in)
{
    if (frame == NULL || in == NULL) {
        return SFJ_ERROR;
    }
    if ((((uintptr_t)in) & 7U) != 0U || (((uintptr_t)frame) & 15U) != 0U) {
        return SFJ_ERROR;
    }
    if (in->abi != SFJ_ABI_V1) {
        return SFJ_ERROR;
    }
    if (in->suite != SFJ_K1_ECDSA && in->suite != SFJ_P256_ECDSA) {
        return SFJ_ERROR;
    }
    memset(frame->out_r_be, 0, 32U);
    memset(frame->out_s_be, 0, 32U);

    if (!sfj_vault_ct_available()) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        return SFJ_ERROR;
    }

    sfj_sigmask_state_t saved_sigmask = sfj_sigmask_enter();
    if (!saved_sigmask.ok) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        return SFJ_ERROR;
    }

    sfj_arm64_sign_ws_t *ws = sfj_arm64_ws_try_acquire();
    if (ws == NULL) {
        sfj_sigmask_leave(saved_sigmask);
        return SFJ_ERROR;
    }

    sfj_ct_be32_to_le4(in->digest, ws->attempt_z);
    int32_t rc = sfj_vault_sign_core_ct_impl(
        in->suite, ws->attempt_r, ws->attempt_s,
        frame->d_le, frame->k_le, ws->attempt_z, ws, 1);
    if (rc == SFJ_OK) {
        sfj_ct_le4_to_be32(ws->attempt_r, frame->out_r_be);
        sfj_ct_le4_to_be32(ws->attempt_s, frame->out_s_be);
    }
    if (sfj_arm64_ws_wipe_verify_all(ws) != 0ULL) {
        memset(frame->out_r_be, 0, 32U);
        memset(frame->out_s_be, 0, 32U);
        rc = SFJ_ERROR;
    }
    sfj_arm64_ws_release_fallback(ws);
    sfj_sigmask_leave(saved_sigmask);
#ifndef SFJ_ASAN_ACTIVE
    if (sfj_host_signal_posture_check() != SFJ_OK) {
        memset(frame->out_r_be, 0, 32U);
        memset(frame->out_s_be, 0, 32U);
        rc = SFJ_ERROR;
    }
#endif
    return (rc < 0) ? SFJ_ERROR : rc;
}
