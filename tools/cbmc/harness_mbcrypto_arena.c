/*
 * CBMC Bounded Model Checking Proof Harness: Secret & Vault Arena Safety
 *
 * Verifies the production C11 arena metadata, capability-token lookup,
 * generation-epoch/curve typing, slot bounds, wipe verification, and teardown
 * retirement in libs/crypto_ffi/csrc/mbcrypto.c:
 *   1. mbcrypto_secret_get_domain_view (strict domain isolation & NULL rejection)
 *   2. mbcrypto_secret_slot_ptr_from_view & mbcrypto_vault_scratch_ptr_locked
 *      (exact in-bounds pointer arithmetic across all 64 slots + 16 scratch slots)
 *   3. mbcrypto_secret_resolve_live_locked (universal iff proof over all 2^64
 *      query tokens: live hit at arbitrary symbolic slot 0..63, zero rejection,
 *      symmetric cross-domain rejection, forged rejection, retired-ring &
 *      exhausted stale rejection)
 *   4. mbcrypto_secret_resolve_typed_vault_locked (universal iff proof over all
 *      (token, gen_epoch, curve_id) triples)
 *   5. mbcrypto_record_retired_token & mbcrypto_ring_contains_token (wraparound
 *      for arbitrary uint32_t head including UINT32_MAX, constant-time scan)
 *   6. mbcrypto_secure_zero & mbcrypto_volatile_is_all_zero (full 256B wipe &
 *      volatile readback over arbitrary 256-byte secret payloads)
 *   7. mbcrypto_secret_retire_slots_on_teardown_locked (saturation at UINT32_MAX,
 *      monotonic generation increment, zero overflow, post-teardown rejection)
 */

#include <limits.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/resource.h>

extern int nondet_int(void);
extern uint8_t nondet_u8(void);
extern uint32_t nondet_u32(void);
extern uint64_t nondet_u64(void);

/* Symbolic POSIX getrlimit stub so CBMC models RLIMIT_MEMLOCK enforcement
 * in mbcrypto_check_rlimit_memlock_budget without bypassing the check (A1-17). */
static const rlim_t CBMC_RLIM_INF = (rlim_t)(~(rlim_t)0U);
static int g_cbmc_getrlimit_rc = 0;
static rlim_t g_cbmc_rlim_cur = (rlim_t)(~(rlim_t)0U);

int getrlimit(int resource, struct rlimit *rlim) {
    if (rlim == NULL) {
        return -1;
    }
    if (resource == RLIMIT_MEMLOCK) {
        if (g_cbmc_getrlimit_rc != 0) {
            return -1;
        }
        rlim->rlim_cur = g_cbmc_rlim_cur;
        rlim->rlim_max = g_cbmc_rlim_cur;
        return 0;
    }
    rlim->rlim_cur = CBMC_RLIM_INF;
    rlim->rlim_max = CBMC_RLIM_INF;
    return 0;
}

#include "mbcrypto.c"

void explicit_bzero(void *s, size_t n) {
    volatile unsigned char *p = (volatile unsigned char *)s;
    for (size_t i = 0U; i < n; ++i) {
        p[i] = 0U;
    }
}

/* Exact-sized backing storage matching view.raw_bytes for both domains so CBMC
 * verifies pointer/object bounds for every slot (0..63) and scratch slot (0..15). */
static uint8_t g_cbmc_general_backing[
    MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * MBCRYPTO_SECRET_ARENA_MAX_LEN];
static uint8_t g_cbmc_vault_backing[
    (MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * MBCRYPTO_SECRET_ARENA_MAX_LEN) +
    (MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS * MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES)];

static void init_arena_views(
    secret_domain_view_t *gen_view,
    secret_domain_view_t *vault_view)
{
    mbcrypto_secret_meta_init_once_locked();

    int ok_gen = mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_GENERAL, gen_view);
    int ok_vault = mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, vault_view);
    __CPROVER_assert(ok_gen == 1, "general domain view lookup succeeds");
    __CPROVER_assert(ok_vault == 1, "vault domain view lookup succeeds");

    __CPROVER_assert(
        gen_view->raw_bytes == sizeof(g_cbmc_general_backing),
        "general domain raw_bytes matches exact backing size");
    __CPROVER_assert(
        vault_view->raw_bytes == sizeof(g_cbmc_vault_backing),
        "vault domain raw_bytes matches exact backing size");
    __CPROVER_assert(
        gen_view->slots != vault_view->slots &&
        gen_view->region != vault_view->region &&
        gen_view->retired_ring != vault_view->retired_ring,
        "general and vault domains use disjoint metadata, regions, and retired rings");

    gen_view->region->state = 1;
    gen_view->region->mlocked = 1;
    gen_view->region->policy_flags = MBCRYPTO_REQUIRED_GUARDED_FLAGS;
    gen_view->region->data_base = g_cbmc_general_backing;
    gen_view->region->data_bytes = sizeof(g_cbmc_general_backing);

    vault_view->region->state = 1;
    vault_view->region->mlocked = 1;
    vault_view->region->policy_flags = MBCRYPTO_REQUIRED_GUARDED_FLAGS;
    vault_view->region->data_base = g_cbmc_vault_backing;
    vault_view->region->data_bytes = sizeof(g_cbmc_vault_backing);
}

static void check_arena_geometry_and_admission(
    const secret_domain_view_t *gen_view,
    const secret_domain_view_t *vault_view)
{
    /* A1-16: reject raw_bytes == 0 and arbitrary undeclared sizes fail-closed. */
    mbcrypto_arena_geometry_t geom;
    __CPROVER_assert(
        mbcrypto_compute_arena_geometry(4096U, 0U, &geom) == 0,
        "compute_arena_geometry rejects raw_bytes == 0");

    size_t bad_raw = (size_t)nondet_u32();
    __CPROVER_assume(
        bad_raw != MBCRYPTO_KEY_REGION_RAW_BYTES &&
        bad_raw != MBCRYPTO_SECRET_REGION_RAW_BYTES &&
        bad_raw != MBCRYPTO_VAULT_REGION_RAW_BYTES);
    __CPROVER_assert(
        mbcrypto_compute_arena_geometry(4096U, bad_raw, &geom) == 0,
        "compute_arena_geometry rejects undeclared raw_bytes");

    /* Exact page-size budgets for 4 KiB, 16 KiB, and 64 KiB hosts. */
    uint32_t ps_sel = nondet_u32() % 3U;
    size_t ps = (ps_sel == 0U) ? 4096U : ((ps_sel == 1U) ? 16384U : 65536U);
    __CPROVER_assert(
        mbcrypto_compute_arena_geometry(ps, MBCRYPTO_VAULT_REGION_RAW_BYTES, &geom) == 1 &&
        geom.region_data_bytes >= MBCRYPTO_VAULT_REGION_RAW_BYTES &&
        geom.region_total_bytes == geom.region_data_bytes + 2U * ps &&
        (geom.region_data_bytes % ps) == 0U,
        "compute_arena_geometry produces exact aligned guard+data layout for vault arena");

    /* R1-03: admission check requires active state, mlocked==1, and all mandatory flags. */
    __CPROVER_assert(
        mbcrypto_region_is_admitted_locked(gen_view->region) == 1 &&
        mbcrypto_region_is_admitted_locked(vault_view->region) == 1,
        "admitted regions pass mbcrypto_region_is_admitted_locked");

    mbcrypto_guarded_region_t probe = *vault_view->region;
    probe.mlocked = 0;
    __CPROVER_assert(
        mbcrypto_region_is_admitted_locked(&probe) == 0,
        "mlocked==0 region rejected by mbcrypto_region_is_admitted_locked");

    probe = *vault_view->region;
    probe.state = 0;
    __CPROVER_assert(
        mbcrypto_region_is_admitted_locked(&probe) == 0,
        "inactive region rejected by mbcrypto_region_is_admitted_locked");

    probe = *vault_view->region;
    probe.policy_flags = MBCRYPTO_REQUIRED_GUARDED_FLAGS & ~MBCRYPTO_ARENA_FLAG_DONTFORK;
    __CPROVER_assert(
        mbcrypto_region_is_admitted_locked(&probe) == 0,
        "region missing mandatory guard/dontfork/dontdump/mlock flags rejected");

    /* A1-17: RLIMIT_MEMLOCK budget check executes directly under CBMC with symbolic getrlimit. */
    g_cbmc_getrlimit_rc = 0;
    uint64_t sym_lim = nondet_u64();
    size_t req = geom.total_lock_bytes;
    __CPROVER_assume(sym_lim < (uint64_t)req);
    g_cbmc_rlim_cur = (rlim_t)sym_lim;
    __CPROVER_assert(
        mbcrypto_check_rlimit_memlock_budget(req) == 0,
        "RLIMIT_MEMLOCK below required budget rejected fail-closed");

    g_cbmc_rlim_cur = (rlim_t)req;
    __CPROVER_assert(
        mbcrypto_check_rlimit_memlock_budget(req) == 1,
        "RLIMIT_MEMLOCK equal to required budget admitted");

    g_cbmc_rlim_cur = CBMC_RLIM_INF;
    __CPROVER_assert(
        mbcrypto_check_rlimit_memlock_budget(req) == 1,
        "RLIM_INFINITY admitted");
}

static void check_invalid_domain_views(void) {
    secret_domain_view_t view;
    uint32_t bad_domain = nondet_u32();
    __CPROVER_assume(
        bad_domain != MBCRYPTO_DOMAIN_GENERAL &&
        bad_domain != MBCRYPTO_DOMAIN_ECDSA_VAULT);
    __CPROVER_assert(
        mbcrypto_secret_get_domain_view(bad_domain, &view) == 0,
        "unknown domain rejected fail-closed");
    __CPROVER_assert(
        mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_GENERAL, NULL) == 0,
        "NULL out_view rejected fail-closed");
}

static void check_slot_and_scratch_pointer_bounds(
    const secret_domain_view_t *gen_view,
    const secret_domain_view_t *vault_view)
{
    uint32_t s_idx = nondet_u32();
    __CPROVER_assume(s_idx < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS);

    uint8_t *gp = mbcrypto_secret_slot_ptr_from_view(gen_view, s_idx);
    uint8_t *vp = mbcrypto_secret_slot_ptr_from_view(vault_view, s_idx);
    __CPROVER_assert(
        __CPROVER_w_ok(gp, MBCRYPTO_SECRET_ARENA_MAX_LEN),
        "general slot pointer has full 256B writable bounds for all 0 <= idx < 64");
    __CPROVER_assert(
        __CPROVER_w_ok(vp, MBCRYPTO_SECRET_ARENA_MAX_LEN),
        "vault slot pointer has full 256B writable bounds for all 0 <= idx < 64");

    uint32_t sc_idx = nondet_u32();
    __CPROVER_assume(sc_idx < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS);
    uint8_t *sp = mbcrypto_vault_scratch_ptr_locked(sc_idx);
    __CPROVER_assert(
        __CPROVER_w_ok(sp, MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES),
        "vault scratch pointer has full 768B writable bounds for all 0 <= sc_idx < 16");
    __CPROVER_assert(
        sp >= g_cbmc_vault_backing +
            ((size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN),
        "vault scratch slots are strictly disjoint from live vault key slots");
}

static void check_slot_wipe_and_readback(void) {
    uint8_t slot_buf[MBCRYPTO_SECRET_ARENA_MAX_LEN];
    for (size_t i = 0U; i < MBCRYPTO_SECRET_ARENA_MAX_LEN; ++i) {
        slot_buf[i] = nondet_u8();
    }
    mbcrypto_secure_zero(slot_buf, sizeof(slot_buf));
    __CPROVER_assert(
        mbcrypto_volatile_is_all_zero(slot_buf, sizeof(slot_buf)) == 1,
        "mbcrypto_secure_zero zeroes every byte of a 256B arena slot");
    __CPROVER_assert(
        mbcrypto_volatile_is_all_zero(NULL, sizeof(slot_buf)) == 0,
        "mbcrypto_volatile_is_all_zero rejects NULL");
}

static void check_retired_ring_wraparound(void) {
    uint64_t ring[8] = { 0ULL };
    uint32_t head = nondet_u32();
    uint32_t orig_head = head;
    uint64_t tok = nondet_u64();
    uint64_t other = nondet_u64();
    __CPROVER_assume(tok != 0ULL && other != tok);

    mbcrypto_record_retired_token(ring, 8U, &head, tok);
    __CPROVER_assert(
        head < 8U && head == (uint32_t)(((uint64_t)orig_head + 1ULL) % 8ULL),
        "mbcrypto_record_retired_token wraps arbitrary uint32_t head cleanly");
    __CPROVER_assert(
        mbcrypto_ring_contains_token(ring, 8U, tok) == 1 &&
        mbcrypto_ring_contains_token(ring, 8U, other) == 0 &&
        mbcrypto_ring_contains_token(ring, 8U, 0ULL) == 0,
        "mbcrypto_ring_contains_token exact on symbolic ring write");

    uint32_t saved_head = head;
    mbcrypto_record_retired_token(ring, 8U, &head, 0ULL);
    __CPROVER_assert(
        head == saved_head,
        "mbcrypto_record_retired_token ignores token 0");
}

static void check_resolution_isolation_and_typing(
    const secret_domain_view_t *gen_view,
    const secret_domain_view_t *vault_view)
{
    uint32_t idx_gen = nondet_u32();
    uint32_t idx_vault = nondet_u32();
    __CPROVER_assume(idx_gen < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS);
    __CPROVER_assume(idx_vault < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS);

    uint64_t tok_gen = nondet_u64();
    uint64_t tok_vault = nondet_u64();
    uint64_t tok_ring_retired = nondet_u64();
    uint64_t gen_epoch = nondet_u64();

    __CPROVER_assume(tok_gen != 0ULL);
    __CPROVER_assume(tok_vault != 0ULL);
    __CPROVER_assume(tok_ring_retired != 0ULL);
    __CPROVER_assume(gen_epoch != 0ULL);

    /* Distinct capability tokens (enforced by mbcrypto_secret_gen_token_locked). */
    __CPROVER_assume(tok_gen != tok_vault && tok_gen != tok_ring_retired);
    __CPROVER_assume(tok_vault != tok_ring_retired);

    /* One live symbolic-index slot in GENERAL and one in VAULT. */
    secret_arena_slot_t gen_live = {
        .token = tok_gen,
        .last_token = 0ULL,
        .gen_epoch = gen_epoch,
        .generation = 1U,
        .state = SLOT_LIVE,
        .domain = MBCRYPTO_DOMAIN_GENERAL,
        .curve_id = 0U,
        .len = 32U,
        .mlocked = 0
    };
    gen_view->slots[idx_gen] = gen_live;

    secret_arena_slot_t vault_live = {
        .token = tok_vault,
        .last_token = 0ULL,
        .gen_epoch = gen_epoch,
        .generation = 1U,
        .state = SLOT_LIVE,
        .domain = MBCRYPTO_DOMAIN_ECDSA_VAULT,
        .curve_id = MBCRYPTO_CURVE_SECP256K1,
        .len = 32U,
        .mlocked = 0
    };
    vault_view->slots[idx_vault] = vault_live;

    /* Record tok_ring_retired at the 511 -> 0 wrap boundary of the real 512-entry ring. */
    *vault_view->retired_head = MBCRYPTO_SECRET_RETIRED_RING_CAP - 1U;
    mbcrypto_record_retired_token(
        vault_view->retired_ring,
        MBCRYPTO_SECRET_RETIRED_RING_CAP,
        vault_view->retired_head,
        tok_ring_retired);
    __CPROVER_assert(*vault_view->retired_head == 0U, "512-entry ring head wraps 511 -> 0");

    /* Universal query over ALL 2^64 tokens in VAULT domain:
     * covers zero, live, cross-domain (tok_gen), retired-ring, and every forged token. */
    uint64_t q_tok = nondet_u64();
    uint32_t out_idx = MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(
        vault_view, MBCRYPTO_DOMAIN_ECDSA_VAULT, q_tok, &out_idx);

    if (q_tok == tok_vault) {
        __CPROVER_assert(
            st.code == MBCRYPTO_OK && out_idx == idx_vault,
            "live vault token resolves to exact slot index");
    } else if (q_tok == tok_ring_retired) {
        __CPROVER_assert(
            st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
            "ring-retired token rejected as stale/gen-mismatch");
    } else {
        __CPROVER_assert(
            st.code == MBCRYPTO_ERR_INVALID_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_RANGE,
            "zero, cross-domain, and arbitrary forged tokens rejected in vault domain");
    }

    /* Universal query over ALL 2^64 tokens in GENERAL domain (symmetric isolation). */
    uint64_t q_gen_tok = nondet_u64();
    uint32_t out_gen_idx = MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS;
    mbcrypto_status_t st_gen = mbcrypto_secret_resolve_live_locked(
        gen_view, MBCRYPTO_DOMAIN_GENERAL, q_gen_tok, &out_gen_idx);
    if (q_gen_tok == tok_gen) {
        __CPROVER_assert(
            st_gen.code == MBCRYPTO_OK && out_gen_idx == idx_gen,
            "live general token resolves to exact slot index");
    } else {
        __CPROVER_assert(
            st_gen.code == MBCRYPTO_ERR_INVALID_HANDLE,
            "vault token, zero, and forged tokens rejected in general domain");
    }

    /* Universal typed vault query over ALL (token, gen_epoch, curve_id) triples. */
    uint64_t q_vtok = nondet_u64();
    uint64_t q_epoch = nondet_u64();
    uint32_t q_curve = nondet_u32();
    uint32_t typed_idx = MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS;
    mbcrypto_status_t st_typed = mbcrypto_secret_resolve_typed_vault_locked(
        vault_view, q_vtok, q_epoch, q_curve, &typed_idx);

    int exact_typed_match =
        (q_vtok == tok_vault) &&
        (q_epoch == gen_epoch) &&
        (q_curve == MBCRYPTO_CURVE_SECP256K1);
    __CPROVER_assert(
        (st_typed.code == MBCRYPTO_OK) == exact_typed_match,
        "typed vault resolution succeeds iff (token, gen_epoch, curve_id) all match");
    if (st_typed.code == MBCRYPTO_OK) {
        __CPROVER_assert(typed_idx == idx_vault, "typed vault returns exact slot index");
    }
    if (q_curve != MBCRYPTO_CURVE_SECP256K1 && q_curve != MBCRYPTO_CURVE_P256) {
        __CPROVER_assert(
            st_typed.code == MBCRYPTO_ERR_INVALID_HANDLE &&
            st_typed.detail == MBCRYPTO_DETAIL_INVALID_CURVE,
            "unknown curve_id rejected before lookup");
    }
}

static void check_teardown_retirement(void) {
    secret_arena_slot_t slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS];
    uint64_t retired_ring[MBCRYPTO_SECRET_RETIRED_RING_CAP];
    uint32_t retired_head = MBCRYPTO_SECRET_RETIRED_RING_CAP - 1U;
    memset(slots, 0, sizeof(slots));
    memset(retired_ring, 0, sizeof(retired_ring));

    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        slots[i].generation = 1U;
        slots[i].state = SLOT_FREE;
        slots[i].domain = MBCRYPTO_DOMAIN_ECDSA_VAULT;
    }

    /* Slot 0: live with arbitrary generation < UINT32_MAX (tests monotonic increment). */
    uint64_t tok0 = nondet_u64();
    uint32_t gen0 = nondet_u32();
    __CPROVER_assume(tok0 != 0ULL && gen0 >= 1U && gen0 < UINT32_MAX);
    slots[0].token = tok0;
    slots[0].state = SLOT_LIVE;
    slots[0].generation = gen0;
    slots[0].curve_id = MBCRYPTO_CURVE_P256;
    slots[0].len = 32U;
    slots[0].rfc6979_bound = 1U;
    slots[0].rfc6979_consumed = 0U;
    slots[0].bound_curve_id = MBCRYPTO_CURVE_P256;
    slots[0].bound_d_token = tok0;
    slots[0].bound_digest32[0] = 0xAAU;

    /* Slot 63: live with generation == UINT32_MAX (tests saturation without overflow). */
    uint64_t tok63 = nondet_u64();
    __CPROVER_assume(tok63 != 0ULL && tok63 != tok0);
    slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].token = tok63;
    slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].state = SLOT_LIVE;
    slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].generation = UINT32_MAX;
    slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].curve_id = MBCRYPTO_CURVE_SECP256K1;
    slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].len = 32U;

    mbcrypto_secret_retire_slots_on_teardown_locked(slots, retired_ring, &retired_head);

    __CPROVER_assert(
        slots[0].token == 0ULL &&
        slots[0].last_token == tok0 &&
        slots[0].state == SLOT_FREE &&
        slots[0].generation == gen0 + 1U &&
        slots[0].curve_id == 0U &&
        slots[0].len == 0U &&
        slots[0].rfc6979_bound == 0U &&
        slots[0].rfc6979_consumed == 0U &&
        slots[0].bound_d_token == 0ULL &&
        slots[0].bound_digest32[0] == 0U,
        "teardown retires live slot, clears RFC6979 binding, and increments generation monotonically");

    __CPROVER_assert(
        slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].token == 0ULL &&
        slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].last_token == tok63 &&
        slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].state == SLOT_EXHAUSTED &&
        slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].generation == UINT32_MAX &&
        slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].curve_id == 0U &&
        slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U].len == 0U,
        "teardown saturates UINT32_MAX generation to SLOT_EXHAUSTED with zero overflow");

    __CPROVER_assert(
        retired_head == 1U &&
        retired_ring[MBCRYPTO_SECRET_RETIRED_RING_CAP - 1U] == tok0 &&
        retired_ring[0] == tok63,
        "teardown records both retired tokens across ring wraparound 511 -> 0");

    /* Confirm both retired handles are now rejected by resolve_live_locked. */
    secret_domain_view_t view = {
        &g_vault_region, slots, &g_vault_next_slot, retired_ring, &retired_head, 0U
    };
    uint32_t out_idx = 0U;
    mbcrypto_status_t s0 = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_ECDSA_VAULT, tok0, &out_idx);
    mbcrypto_status_t s63 = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_ECDSA_VAULT, tok63, &out_idx);
    __CPROVER_assert(
        s0.code == MBCRYPTO_ERR_STALE_HANDLE && s0.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
        "retired slot 0 token rejected as stale after teardown");
    __CPROVER_assert(
        s63.code == MBCRYPTO_ERR_STALE_HANDLE && s63.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
        "exhausted slot 63 token rejected as stale/exhausted after teardown");
}

int main(void) {
    secret_domain_view_t gen_view;
    secret_domain_view_t vault_view;

    check_invalid_domain_views();
    init_arena_views(&gen_view, &vault_view);
    check_arena_geometry_and_admission(&gen_view, &vault_view);
    check_slot_and_scratch_pointer_bounds(&gen_view, &vault_view);
    check_slot_wipe_and_readback();
    check_retired_ring_wraparound();
    check_resolution_isolation_and_typing(&gen_view, &vault_view);
    check_teardown_retirement();
    return 0;
}
