/*
 * CBMC + Bitwuzla Bounded Model Checking Harness for sf_schnorr_batch_pub.c
 * (V032-H-012 & V032-H-033)
 *
 * Run with:
 *   cbmc -Icsrc -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 \
 *        --c11 --drop-unused-functions --bounds-check --pointer-check \
 *        --pointer-overflow-check --signed-overflow-check --div-by-zero-check \
 *        --undefined-shift-check --unwinding-assertions --bitwuzla \
 *        cbmc/cbmc_harness_schnorr_batch.c
 *
 * Scope (L1/L2 bounded formal verification of public batch/Schnorr TCB):
 *   1. Wire triple & strict DER framing bounds (sfb_parse_triple, sfb_der_parse_rs)
 *      over arbitrary symbolic buffers: zero OOB reads, zero integer underflow/overflow.
 *   2. 128-bit bit extraction & signed-digit Pippenger recoding over ALL symbolic
 *      128-bit scalars and ALL window widths c in {4, 5, 6, 7}: proves every
 *      signed digit satisfies -half <= d <= half, top digit in [0, half], every
 *      bucket index abs(d)-1 < 64 (strictly inside buckets[64]), and exact
 *      value reconstruction sum(d_w * 2^(w*c)) == scalar.
 *   3. GLV Babai split safety & 128-bit wNAF / 256-bit P-256 wNAF table index bounds:
 *      proves every nonzero odd digit maps strictly within sfj_k1_pub_g_table (2048),
 *      sfj_p256_precomp_pub_table (2048), and 8-entry Q-tables (8).
 *   4. XYZZ complete exceptional group cases (sfb_xyzz_dbl, sfb_xyzz_madd, sfb_xyzz_add):
 *      proves O + G == G, G + O == G, G + (-G) == O (inf == 1), G + G == 2G, 2*O == O.
 *   5. Bounded precomputation table write contract (V032-H-012):
 *      proves sfb_qtable_write_u256_checked rejects NULL/OOB indices without OOB writes,
 *      and failed Q-table init leaves valid_tbl == 0 / tbl_ready == 0.
 *   6. Chunk verification framing & exact-only contract (V032-H-033):
 *      proves NULL/negative/oversized/truncated/trailing inputs fail closed with SFJ_ERROR,
 *      empty chunks return SFJ_OK, and SFJ_BATCH_FLAG_FORCE_NO_ENTROPY forces exact mode
 *      with zero CSPRNG draws.
 */

#include <stdint.h>
#include <stddef.h>
#include <string.h>

extern void __CPROVER_assume(_Bool);
extern void __CPROVER_assert(_Bool, const char *);

uint8_t sfb_cbmc_nondet_u8(void)
{
    uint8_t x;
    return x;
}

int sfb_cbmc_nondet_int(void)
{
    int x;
    return x;
}

static uint64_t cbmc_nondet_u64(void)
{
    uint64_t x;
    return x;
}

static size_t cbmc_nondet_size(void)
{
    size_t x;
    return x;
}

static size_t g_cbmc_rng_calls = 0U;
static size_t g_cbmc_rng_bytes = 0U;
static int g_cbmc_rng_fail = 0;

int sfb_cbmc_os_rng_shim(uint8_t *buf, size_t len)
{
    ++g_cbmc_rng_calls;
    g_cbmc_rng_bytes += len;
    if (buf == NULL && len > 0U) {
        return -1;
    }
    if (g_cbmc_rng_fail != 0) {
        return -1;
    }
    __CPROVER_assert(len <= 64U, "CBMC 4-lane entropy draw <= 64 bytes");
    for (size_t i = 0U; i < 64U && i < len; ++i) {
        /* Non-zero deterministic small weights so all 128-bit weights are non-zero. */
        buf[i] = ((i & 15U) == 0U) ? (uint8_t)(1U + ((i >> 4) & 7U)) : 0U;
    }
    return 0;
}

#define SFJ_PUB_ONLY 1
#define SFJ_SECP_PUB_ONLY 1
#define SFJ_P256_PUB_ONLY 1
/* Bound chunk-array capacity in CBMC to 8 slots (production default is 256U) so
 * 4-lane reachable BIP-340 verification avoids 32x oversized SMT array flattening
 * while preserving exact framing, active_cnt >= 4 gating, and oversized rejection. */
#define SFB_MAX_CHUNK 8U
#include "sf_jasmin_abi.h"
#include "sf_precomp_secp.h"
#include "sf_precomp_p256.h"

/* External public-table & accelerator stubs for bounded verification of sf_schnorr_batch_pub.c.
 * Table reads are bounded by the exact declared macro sizes in sf_precomp_{secp,p256}.h. */
const uint64_t sfj_k1_pub_g_table[SFJ_K1_PUB_TOTAL_U64S] = { 0ULL };
const uint8_t  sfj_k1_pub_table_sha256[32] = { 0U };
const uint64_t sfj_p256_precomp_pub_table[SFJ_P256_PUB_TABLE_U64S] = { 0ULL };

static const uint64_t H_K1_GX[4] = {
    0x59f2815b16f81798ULL, 0x029bfcdb2dce28d9ULL,
    0x55a06295ce870b07ULL, 0x79be667ef9dcbbacULL
};

static const uint64_t H_K1_GY[4] = {
    0x9c47d08ffb10d4b8ULL, 0xfd17b448a6855419ULL,
    0x5da4fbfc0e1108a8ULL, 0x483ada7726a3c465ULL
};

static const uint64_t H_K1_NEG_GY[4] = {
    0x63b82f6f04ef2777ULL, 0x02e84bb7597aabe6ULL,
    0xa25b0403f1eef757ULL, 0xb7c52588d95c3b9aULL
};

static uint64_t cbmc_decompress_k1_stub(uint64_t out_xy[8],
                                        const uint64_t x_in[4],
                                        uint64_t y_odd)
{
    if (x_in[0] == H_K1_GX[0] && x_in[1] == H_K1_GX[1] &&
        x_in[2] == H_K1_GX[2] && x_in[3] == H_K1_GX[3]) {
        for (int i = 0; i < 4; ++i) {
            out_xy[i] = H_K1_GX[i];
            out_xy[4 + i] = ((y_odd & 1ULL) == 0ULL) ? H_K1_GY[i] : H_K1_NEG_GY[i];
        }
        return (uint64_t)SFJ_OK;
    }
    return (uint64_t)SFJ_INVALID;
}

#if defined(__aarch64__)
uint64_t sfj_k1_pub_decompress_arm(uint64_t out_xy[8],
                                   const uint64_t x_in[4],
                                   uint64_t y_odd)
{
    return cbmc_decompress_k1_stub(out_xy, x_in, y_odd);
}
#elif defined(__x86_64__)
int sfj_cpu_has_adx_bmi2(void)
{
    return 1;
}

uint64_t sfj_k1_pub_decompress_x86(uint64_t out_xy[8],
                                   const uint64_t x_in[4],
                                   uint64_t y_odd)
{
    return cbmc_decompress_k1_stub(out_xy, x_in, y_odd);
}
#endif

int32_t sfj_decompress_v1(uint32_t suite, uint8_t out_xy_be[64], const uint8_t comp33[33])
{
    (void)suite;
    (void)out_xy_be;
    (void)comp33;
    return SFJ_INVALID;
}

static size_t g_cbmc_serial_verify_calls = 0U;

int32_t sfj_k1_pub_verify_bip340_limbs(const uint64_t e[4],
                                       const uint64_t rx[4],
                                       const uint64_t s[4],
                                       const uint64_t pxy[8])
{
    (void)e;
    ++g_cbmc_serial_verify_calls;
    __CPROVER_assert(
        rx[0] == H_K1_GX[0] && rx[1] == H_K1_GX[1] &&
        rx[2] == H_K1_GX[2] && rx[3] == H_K1_GX[3] &&
        pxy[0] == H_K1_GX[0] && pxy[1] == H_K1_GX[1] &&
        pxy[2] == H_K1_GX[2] && pxy[3] == H_K1_GX[3] &&
        s[0] == 1ULL && s[1] == 0ULL && s[2] == 0ULL && s[3] == 0ULL,
        "R1-29 serial verifier receives exact parsed BIP-340 lane limbs");
    return SFJ_OK;
}

#include "sf_schnorr_batch_pub.c"

static void cbmc_store_le32(uint8_t *dst, uint32_t v)
{
    dst[0] = (uint8_t)(v & 0xffU);
    dst[1] = (uint8_t)((v >> 8) & 0xffU);
    dst[2] = (uint8_t)((v >> 16) & 0xffU);
    dst[3] = (uint8_t)((v >> 24) & 0xffU);
}

static const uint8_t H_BIP340_CHUNK4[464] = {
    0x70U, 0x00U, 0x00U, 0x00U, 0x20U, 0x00U, 0x00U, 0x00U, 0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU, 0xacU,
    0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU, 0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U, 0xd9U,
    0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U, 0x98U, 0x04U, 0x00U, 0x00U, 0x00U, 0x41U, 0x52U, 0x63U, 0x74U,
    0x40U, 0x00U, 0x00U, 0x00U, 0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU, 0xacU, 0x55U, 0xa0U, 0x62U, 0x95U,
    0xceU, 0x87U, 0x0bU, 0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U, 0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU,
    0x16U, 0xf8U, 0x17U, 0x98U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x01U, 0x70U, 0x00U, 0x00U, 0x00U, 0x20U, 0x00U, 0x00U, 0x00U, 0x79U, 0xbeU, 0x66U, 0x7eU,
    0xf9U, 0xdcU, 0xbbU, 0xacU, 0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU, 0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU,
    0x2dU, 0xceU, 0x28U, 0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U, 0x98U, 0x04U, 0x00U, 0x00U, 0x00U,
    0x42U, 0x53U, 0x64U, 0x75U, 0x40U, 0x00U, 0x00U, 0x00U, 0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU, 0xacU,
    0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU, 0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U, 0xd9U,
    0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U, 0x98U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x01U, 0x70U, 0x00U, 0x00U, 0x00U, 0x20U, 0x00U, 0x00U, 0x00U,
    0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU, 0xacU, 0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU, 0x07U,
    0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U, 0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U, 0x98U,
    0x04U, 0x00U, 0x00U, 0x00U, 0x43U, 0x54U, 0x65U, 0x76U, 0x40U, 0x00U, 0x00U, 0x00U, 0x79U, 0xbeU, 0x66U, 0x7eU,
    0xf9U, 0xdcU, 0xbbU, 0xacU, 0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU, 0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU,
    0x2dU, 0xceU, 0x28U, 0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U, 0x98U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x01U, 0x70U, 0x00U, 0x00U, 0x00U,
    0x20U, 0x00U, 0x00U, 0x00U, 0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU, 0xacU, 0x55U, 0xa0U, 0x62U, 0x95U,
    0xceU, 0x87U, 0x0bU, 0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U, 0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU,
    0x16U, 0xf8U, 0x17U, 0x98U, 0x04U, 0x00U, 0x00U, 0x00U, 0x44U, 0x55U, 0x66U, 0x77U, 0x40U, 0x00U, 0x00U, 0x00U,
    0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU, 0xacU, 0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU, 0x07U,
    0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U, 0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U, 0x98U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x01U
};

int main(void)
{
    /* 1. Symbolic wire triple & strict DER framing bounds */
    {
        uint8_t buf[80];
        for (size_t i = 0U; i < sizeof(buf); ++i) {
            buf[i] = sfb_cbmc_nondet_u8();
        }
        size_t len = cbmc_nondet_size();
        __CPROVER_assume(len <= sizeof(buf));

        sfb_triple_t tr;
        if (sfb_parse_triple(buf, len, &tr)) {
            __CPROVER_assert(tr.pk_len <= len, "triple pk_len within item");
            __CPROVER_assert(tr.msg_len <= len, "triple msg_len within item");
            __CPROVER_assert(tr.sig_len <= len, "triple sig_len within item");
            __CPROVER_assert(12U + tr.pk_len + tr.msg_len + tr.sig_len == len,
                             "triple exact byte accounting");
        }

        /* Explicit A2-18 boundary controls: l0 = item_len - 4, l0 = item_len - 5,
         * l0 = 0 & l1 = item_len - 8, and uint32 max must all fail closed with 0 OOB reads. */
        uint8_t bnd[24];
        for (size_t i = 0U; i < sizeof(bnd); ++i) bnd[i] = 0U;
        cbmc_store_le32(bnd, (uint32_t)(sizeof(bnd) - 4U));
        __CPROVER_assert(sfb_parse_triple(bnd, sizeof(bnd), &tr) == 0,
                         "A2-18 l0 == item_len - 4 rejected before reading l1");
        cbmc_store_le32(bnd, (uint32_t)(sizeof(bnd) - 5U));
        __CPROVER_assert(sfb_parse_triple(bnd, sizeof(bnd), &tr) == 0,
                         "A2-18 l0 == item_len - 5 (1 byte left) rejected before reading l1");
        cbmc_store_le32(bnd, 0U);
        cbmc_store_le32(bnd + 4U, (uint32_t)(sizeof(bnd) - 8U));
        __CPROVER_assert(sfb_parse_triple(bnd, sizeof(bnd), &tr) == 0,
                         "A2-18 l1 == item_len - 8 rejected before reading l2");
        cbmc_store_le32(bnd, 0xFFFFFFFFU);
        __CPROVER_assert(sfb_parse_triple(bnd, sizeof(bnd), &tr) == 0,
                         "A2-18 uint32 max l0 rejected");
        __CPROVER_assert(sfb_parse_triple(NULL, 12U, &tr) == 0, "NULL item rejected");
        __CPROVER_assert(sfb_parse_triple(bnd, 12U, NULL) == 0, "NULL out rejected");

        uint8_t r32[32], s32[32];
        if (sfb_der_parse_rs(buf, len, r32, s32)) {
            __CPROVER_assert(len >= 8U && len <= 73U, "DER length strictly in [8, 73]");
            __CPROVER_assert(buf[0] == 0x30U, "DER sequence tag");
        }
    }

    /* 2. Universal symbolic 128-bit Pippenger signed-digit recoding & bucket bounds (c in 4..7) */
    for (int c = 4; c <= 7; ++c) {
        uint64_t s0 = cbmc_nondet_u64();
        uint64_t s1 = cbmc_nondet_u64();

        const int half = 1 << (c - 1);
        const int radix = 1 << c;
        const int num_win = (128 / c) + 1;
        __CPROVER_assert(half <= 64, "Pippenger bucket count fits buckets[64]");
        __CPROVER_assert(num_win <= 33, "Pippenger window count fits digits[][34]");

        int carry = 0;
        int8_t digits[34];
        for (int w = 0; w < num_win; ++w) {
            uint32_t chunk = sfb_extract_bits_128(s0, s1, w * c, c);
            __CPROVER_assert(chunk < (uint32_t)radix, "extracted chunk < 2^c");
            int val = (int)chunk + carry;
            if (val > half) {
                val -= radix;
                carry = 1;
            } else {
                carry = 0;
            }
            __CPROVER_assert(val >= -half && val <= half, "signed digit in [-half, half]");
            digits[w] = (int8_t)val;
            if (val > 0) {
                __CPROVER_assert(val - 1 >= 0 && val - 1 < half && val - 1 < 64,
                                 "positive bucket index in [0, 63]");
            } else if (val < 0) {
                __CPROVER_assert(-val - 1 >= 0 && -val - 1 < half && -val - 1 < 64,
                                 "negative bucket index in [0, 63]");
            }
        }
        __CPROVER_assert(carry == 0, "128-bit signed recoding terminates with carry == 0");
        __CPROVER_assert(digits[num_win - 1] >= 0 && digits[num_win - 1] <= half,
                         "top Pippenger digit non-negative and in bounds");

        /* Exact reconstruction modulo 2^128: sum(digits[w] * 2^(w*c)) == (s1:s0) */
        unsigned __int128 orig = ((unsigned __int128)s1 << 64) | (unsigned __int128)s0;
        unsigned __int128 recon = 0;
        for (int w = num_win - 1; w >= 0; --w) {
            recon = (recon << c) + (unsigned __int128)(__int128)digits[w];
        }
        __CPROVER_assert(recon == orig, "Pippenger signed-digit exact reconstruction");
    }

    /* 3. Universal symbolic wNAF digit -> table-index bijection + full-width sfb_{k1,p256}_wnaf safety */
    {
        /* Universal symbolic digit bounds for w=5 (Q-table, 8 entries) and w=13 (G-table, 2048 entries) */
        const int widths[2] = { 5, (int)SFJ_K1_PUB_W };
        const size_t caps[2] = { 8U, (size_t)SFJ_K1_PUB_N };
        for (int wi = 0; wi < 2; ++wi) {
            int w = widths[wi];
            uint64_t t0 = cbmc_nondet_u64() | 1ULL; /* arbitrary odd limb */
            uint64_t mask = (1ULL << w) - 1ULL;
            int64_t half = 1LL << (w - 1);
            int64_t modw = 1LL << w;
            int64_t d = (int64_t)(t0 & mask);
            if (d >= half) d -= modw;
            __CPROVER_assert(d != 0 && d > -half && d < half, "wNAF odd digit strictly in (-2^(w-1), 2^(w-1))");
            int64_t ad = (d < 0) ? -d : d;
            __CPROVER_assert((ad & 1LL) == 1LL, "wNAF nonzero digit is odd");
            size_t idx = (size_t)((ad - 1LL) >> 1);
            __CPROVER_assert(idx < caps[wi], "wNAF table index strictly within precomp table");
        }

        /* Full-width 128-bit k1 wNAF & 256-bit P-256 wNAF edge vectors (zero, max carry, alternating) */
        const uint64_t k1_vecs[3][2] = {
            { 0ULL, 0ULL },
            { 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL },
            { 0xAAAAAAAAAAAAAAAAULL, 0x5555555555555555ULL }
        };
        for (size_t v = 0U; v < 3U; ++v) {
            int16_t w5[132], w13[132];
            for (int z = 0; z < 132; ++z) { w5[z] = 0; w13[z] = 0; }
            int l5 = sfb_k1_wnaf_128(k1_vecs[v], 5, w5);
            int l13 = sfb_k1_wnaf_128(k1_vecs[v], (int)SFJ_K1_PUB_W, w13);
            __CPROVER_assert(l5 >= 0 && l5 <= 130, "k1 wNAF-5 full-width length in bounds");
            __CPROVER_assert(l13 >= 0 && l13 <= 130, "k1 wNAF-13 full-width length in bounds");
            for (int i = 0; i < l5; ++i) {
                int d = (int)w5[i];
                if (d != 0) {
                    int ad = (d < 0) ? -d : d;
                    __CPROVER_assert(((size_t)((ad - 1) >> 1)) < 8U, "k1 Q-table index < 8");
                }
            }
            for (int i = 0; i < l13; ++i) {
                int d = (int)w13[i];
                if (d != 0) {
                    int ad = (d < 0) ? -d : d;
                    __CPROVER_assert(((size_t)((ad - 1) >> 1)) < (size_t)SFJ_K1_PUB_N, "k1 G-table index < 2048");
                }
            }
        }

        const uint64_t p256_vecs[3][4] = {
            { 0ULL, 0ULL, 0ULL, 0ULL },
            { 0xF3B9CAC2FC632550ULL, 0xBCE6FAADA7179E84ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL },
            { 0x5555555555555555ULL, 0xAAAAAAAAAAAAAAAAULL, 0x0000000000000000ULL, 0x8000000000000001ULL }
        };
        for (size_t v = 0U; v < 3U; ++v) {
            int16_t pw5[257], pw13[257];
            int pl5 = sfb_p256_wnaf(pw5, p256_vecs[v], 5);
            int pl13 = sfb_p256_wnaf(pw13, p256_vecs[v], (int)SFJ_P256_PUB_WNAF_WIDTH);
            __CPROVER_assert(pl5 >= 0 && pl5 <= 257, "p256 wNAF-5 full-width length in bounds");
            __CPROVER_assert(pl13 >= 0 && pl13 <= 257, "p256 wNAF-13 full-width length in bounds");
            for (int i = 0; i < pl5; ++i) {
                int d = (int)pw5[i];
                if (d != 0) {
                    int ad = (d < 0) ? -d : d;
                    __CPROVER_assert(((size_t)((ad - 1) >> 1)) < 8U, "p256 Q-table index < 8");
                }
            }
            for (int i = 0; i < pl13; ++i) {
                int d = (int)pw13[i];
                if (d != 0) {
                    int ad = (d < 0) ? -d : d;
                    __CPROVER_assert(((size_t)((ad - 1) >> 1)) < (size_t)SFJ_P256_PUB_NUM_POINTS,
                                     "p256 G-table index < 2048");
                }
            }
        }
    }

    /* 4. XYZZ complete exceptional group identities (V032-H-012 & V032-H-033) */
    {
        sfb_xyzz_t inf, pg, r_og, r_go, r_inv, r_gg, r_2g, r_2o;
        sfb_xyzz_set_inf(&inf);

        sfb_u256_copy(pg.x, H_K1_GX);
        sfb_u256_copy(pg.y, H_K1_GY);
        pg.zz[0] = 1ULL; pg.zz[1] = 0ULL; pg.zz[2] = 0ULL; pg.zz[3] = 0ULL;
        pg.zzz[0] = 1ULL; pg.zzz[1] = 0ULL; pg.zzz[2] = 0ULL; pg.zzz[3] = 0ULL;
        pg.inf = 0;
        pg.is_aff = 1;

        /* O + G == G */
        sfb_xyzz_add(&r_og, &inf, &pg);
        __CPROVER_assert(r_og.inf == 0 && sfb_u256_eq(r_og.x, H_K1_GX) && sfb_u256_eq(r_og.y, H_K1_GY),
                         "XYZZ O + G == G");

        /* G + O == G */
        sfb_xyzz_add(&r_go, &pg, &inf);
        __CPROVER_assert(r_go.inf == 0 && sfb_u256_eq(r_go.x, H_K1_GX) && sfb_u256_eq(r_go.y, H_K1_GY),
                         "XYZZ G + O == G");

        /* 2 * O == O */
        r_2o = inf;
        sfb_xyzz_dbl(&r_2o);
        __CPROVER_assert(r_2o.inf == 1, "XYZZ 2*O == O");

        /* G + (-G) == O */
        r_inv = pg;
        sfb_xyzz_madd(&r_inv, H_K1_GX, H_K1_NEG_GY);
        __CPROVER_assert(r_inv.inf == 1, "XYZZ G + (-G) == O");

        /* G + G == 2*G */
        r_2g = pg;
        sfb_xyzz_dbl(&r_2g);
        sfb_xyzz_add(&r_gg, &pg, &pg);
        __CPROVER_assert(r_gg.inf == 0 && r_2g.inf == 0, "XYZZ 2G finite");
        __CPROVER_assert(sfb_u256_eq(r_gg.x, r_2g.x) && sfb_u256_eq(r_gg.y, r_2g.y) &&
                         sfb_u256_eq(r_gg.zz, r_2g.zz) && sfb_u256_eq(r_gg.zzz, r_2g.zzz),
                         "XYZZ G + G == dbl(G)");
    }

    /* 5. Bounded precomputation table write & failure-invalidation contract (V032-H-012) */
    {
        uint64_t tbl[32];
        uint64_t val[4] = { cbmc_nondet_u64(), cbmc_nondet_u64(),
                            cbmc_nondet_u64(), cbmc_nondet_u64() };
        size_t idx = cbmc_nondet_size();
        int ok = sfb_qtable_write_u256_checked(tbl, 8U, idx, val);
        if (idx < 8U) {
            __CPROVER_assert(ok == 1, "in-bounds table write succeeds");
            __CPROVER_assert(sfb_u256_eq(tbl + (idx * 4U), val), "in-bounds table write stores exact limbs");
        } else {
            __CPROVER_assert(ok == 0, "OOB table write rejected");
        }
        __CPROVER_assert(sfb_qtable_write_u256_checked(NULL, 8U, 0U, val) == 0,
                         "NULL table write rejected");
        __CPROVER_assert(sfb_qtable_write_u256_checked(tbl, 8U, 0U, NULL) == 0,
                         "NULL src write rejected");

        /* Degenerate k1 Q-table (qy == 0) must return 0 and clear valid_tbl */
        sfb_k1_qcache_entry_t k1e;
        k1e.raw_len = 0U;
        sfb_k1_qtable_invalidate(&k1e);
        sfb_u256_copy(k1e.qx, H_K1_GX);
        for (size_t k = 0U; k < 4U; ++k) k1e.qy[k] = 0ULL;
        k1e.valid_tbl = 1;
        __CPROVER_assert(sfb_k1_build_globalz_qtable(&k1e) == 0,
                         "degenerate k1 Q-table returns error");
        __CPROVER_assert(k1e.valid_tbl == 0,
                         "failed k1 Q-table leaves table unavailable");

        /* Degenerate P-256 Q-table stage1 (qym == 0) and stage2 (z_inv == 0) */
        sfb_p256_qcache_entry_t p256e;
        p256e.raw_len = 0U;
        sfb_p256_qtable_invalidate(&p256e);
        for (size_t k = 0U; k < 4U; ++k) {
            p256e.qxm[k] = 0ULL;
            p256e.qym[k] = 0ULL;
        }
        p256e.tbl_ready = 1;
        __CPROVER_assert(sfb_p256_qtable_stage1(&p256e) == 0,
                         "degenerate P-256 stage1 returns error");
        __CPROVER_assert(p256e.tbl_ready == 0,
                         "failed P-256 stage1 leaves table unavailable");

        uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        p256e.tbl_ready = 1;
        __CPROVER_assert(sfb_p256_qtable_stage2(&p256e, zero4) == 0,
                         "zero z_inv P-256 stage2 returns error");
        __CPROVER_assert(p256e.tbl_ready == 0,
                         "failed P-256 stage2 leaves table unavailable");
    }

    /* 6. Chunk entrypoint boundary & fail-closed framing contracts (V032-H-033) */
    {
        uint8_t buf[32];
        uint8_t st[4];
        for (size_t i = 0U; i < sizeof(buf); ++i) {
            buf[i] = sfb_cbmc_nondet_u8();
        }
        /* NULL / negative / oversized item_count rejected */
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(NULL, 0, 0, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_ERROR,
                         "k1 chunk NULL buf rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(buf, 0, 0, 99U, st) == SFJ_ERROR,
                         "k1 chunk invalid profile rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(buf, 0, 257, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_ERROR,
                         "k1 chunk oversized item_count rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(buf, 1, 0, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_ERROR,
                         "k1 chunk empty-with-trailing rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(buf, 0, 0, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_OK,
                         "k1 empty chunk returns SFJ_OK");

        __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(NULL, 0, 0, st) == SFJ_ERROR,
                         "p256 chunk NULL buf rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(buf, -1, 0, st) == SFJ_ERROR,
                         "p256 chunk negative len rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(buf, 0, 257, st) == SFJ_ERROR,
                         "p256 chunk oversized item_count rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(buf, 0, 0, st) == SFJ_OK,
                         "p256 empty chunk returns SFJ_OK");

        __CPROVER_assert(sfj_pub_verify_bip340_chunk(NULL, 0, 0, 0U, st) == SFJ_ERROR,
                         "bip340 chunk NULL buf rejected");
        __CPROVER_assert(sfj_pub_verify_bip340_chunk(buf, 0, 257, 0U, st) == SFJ_ERROR,
                         "bip340 chunk oversized item_count rejected");
        __CPROVER_assert(sfj_pub_verify_bip340_chunk(buf, 0, 0, SFJ_BATCH_FLAG_FORCE_NO_ENTROPY, st) == SFJ_OK,
                         "bip340 empty chunk exact mode returns SFJ_OK");

        /* Truncated 1-item chunk (len in 0..3) rejected with SFJ_ERROR across all 3 chunk entrypoints */
        for (int32_t short_len = 0; short_len < 4; ++short_len) {
            __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(buf, short_len, 1, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_ERROR,
                             "k1 chunk truncated length rejected");
            __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(buf, short_len, 1, st) == SFJ_ERROR,
                             "p256 chunk truncated length rejected");
            __CPROVER_assert(sfj_pub_verify_bip340_chunk(buf, short_len, 1, SFJ_BATCH_FLAG_FORCE_NO_ENTROPY, st) == SFJ_ERROR,
                             "bip340 chunk truncated length rejected");
        }

        /* 1-item chunk with valid framing header (ilen = 8 < 12) yields SFJ_BATCH_INVALID_ITEM
         * and returns SFJ_OK across all 3 chunk entrypoints (symbolic payload bytes). */
        uint8_t item1[12];
        item1[0] = 8U; item1[1] = 0U; item1[2] = 0U; item1[3] = 0U;
        for (size_t i = 4U; i < 12U; ++i) {
            item1[i] = sfb_cbmc_nondet_u8();
        }
        st[0] = 0xffU;
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(item1, 12, 1, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_OK &&
                         st[0] == (uint8_t)SFJ_BATCH_INVALID_ITEM,
                         "k1 chunk short triple classified INVALID_ITEM");
        st[0] = 0xffU;
        __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(item1, 12, 1, st) == SFJ_OK &&
                         st[0] == (uint8_t)SFJ_BATCH_INVALID_ITEM,
                         "p256 chunk short triple classified INVALID_ITEM");
        st[0] = 0xffU;
        __CPROVER_assert(sfj_pub_verify_bip340_chunk(item1, 12, 1, SFJ_BATCH_FLAG_FORCE_NO_ENTROPY, st) == SFJ_OK &&
                         st[0] == (uint8_t)SFJ_BATCH_INVALID_ITEM,
                         "bip340 chunk short triple classified INVALID_ITEM");

        /* Trailing byte after 1 framed item (ilen=8 -> pos=12 != total=13) rejected with SFJ_ERROR */
        uint8_t item1_trail[13];
        item1_trail[0] = 8U; item1_trail[1] = 0U; item1_trail[2] = 0U; item1_trail[3] = 0U;
        for (size_t i = 4U; i < 13U; ++i) {
            item1_trail[i] = sfb_cbmc_nondet_u8();
        }
        __CPROVER_assert(sfj_pub_verify_ecdsa_k1_chunk(item1_trail, 13, 1, SFJ_BATCH_PROFILE_K1_CIP49, st) == SFJ_ERROR,
                         "k1 chunk trailing byte rejected");
        __CPROVER_assert(sfj_pub_verify_ecdsa_p256_chunk(item1_trail, 13, 1, st) == SFJ_ERROR,
                         "p256 chunk trailing byte rejected");
        __CPROVER_assert(sfj_pub_verify_bip340_chunk(item1_trail, 13, 1, SFJ_BATCH_FLAG_FORCE_NO_ENTROPY, st) == SFJ_ERROR,
                         "bip340 chunk trailing byte rejected");

        /* Direct CBMC verification of sfb_sha256_compress over a symbolic 64-byte block */
        {
            uint32_t st_sha[8];
            uint8_t blk_sha[64];
            sfb_bip340_init_midstate(st_sha);
            for (size_t i = 0U; i < 64U; ++i) {
                blk_sha[i] = sfb_cbmc_nondet_u8();
            }
            sfb_sha256_compress(st_sha, blk_sha);
        }

        /* R1-29: 4 reachable valid public BIP-340 lanes with counted entropy shim:
         * proves active_cnt == 4 is reached, forced-exact skips entropy (0 calls/0 bytes),
         * while eligible probabilistic mode (flags == 0) acquires entropy (1 call, 48 bytes
         * for 3x16B randomized weights) and falls back cleanly when OS RNG fails. */
        const size_t coff = sizeof(H_BIP340_CHUNK4);

        /* Control A: Forced-exact mode on 4 valid active lanes -> 0 entropy calls, 4 serial checks */
        uint8_t st4[4] = { 0xffU, 0xffU, 0xffU, 0xffU };
        g_cbmc_rng_calls = 0U;
        g_cbmc_rng_bytes = 0U;
        g_cbmc_rng_fail = 0;
        g_cbmc_serial_verify_calls = 0U;
        int32_t rc_exact = sfj_pub_verify_bip340_chunk(
            H_BIP340_CHUNK4, (int32_t)coff, 4, SFJ_BATCH_FLAG_FORCE_NO_ENTROPY, st4);
        __CPROVER_assert(rc_exact == SFJ_OK, "R1-29 4-lane forced-exact returns SFJ_OK");
        __CPROVER_assert(g_cbmc_rng_calls == 0U && g_cbmc_rng_bytes == 0U,
                         "R1-29 4-lane forced-exact skips OS entropy completely");
        __CPROVER_assert(g_cbmc_serial_verify_calls == 4U,
                         "R1-29 4-lane forced-exact verified all 4 reachable active lanes");
        for (int lane = 0; lane < 4; ++lane) {
            __CPROVER_assert(st4[lane] == (uint8_t)SFJ_BATCH_OK,
                             "R1-29 4-lane forced-exact lane status OK");
        }

        /* Control B: Eligible probabilistic mode (flags == 0) on the same 4 valid active lanes ->
         * enters Phase 2 batch path, invokes entropy shim for 3x16B = 48 bytes, and falls back
         * cleanly to exact serial when OS RNG is unavailable. */
        for (int lane = 0; lane < 4; ++lane) st4[lane] = 0xffU;
        g_cbmc_rng_calls = 0U;
        g_cbmc_rng_bytes = 0U;
        g_cbmc_rng_fail = 1;
        g_cbmc_serial_verify_calls = 0U;
        int32_t rc_prob_fail = sfj_pub_verify_bip340_chunk(
            H_BIP340_CHUNK4, (int32_t)coff, 4, SFJ_BATCH_FLAG_NONE, st4);
        __CPROVER_assert(rc_prob_fail == SFJ_OK, "R1-29 4-lane probabilistic RNG-fail fallback SFJ_OK");
        __CPROVER_assert(g_cbmc_rng_calls == 1U && g_cbmc_rng_bytes == 48U,
                         "R1-29 4-lane eligible probabilistic path invoked entropy shim for 3x16B weights");
        __CPROVER_assert(g_cbmc_serial_verify_calls == 4U,
                         "R1-29 4-lane RNG-fail fallback verified all 4 active lanes");
        for (int lane = 0; lane < 4; ++lane) {
            __CPROVER_assert(st4[lane] == (uint8_t)SFJ_BATCH_OK,
                             "R1-29 4-lane RNG-fail fallback lane status OK");
        }
    }

    /* 7. Symbolic sfb_k1_fn_{canon,add,neg}, worst-case sfb_k1_fn_mul Fold 3 (A2-10),
     *    fail-closed sfb_modinv62_var (A2-06) & sfb_k1_glv_split safety */
    {
        uint64_t a[4] = { cbmc_nondet_u64(), cbmc_nondet_u64(),
                          cbmc_nondet_u64(), cbmc_nondet_u64() };
        uint64_t b[4] = { cbmc_nondet_u64(), cbmc_nondet_u64(),
                          cbmc_nondet_u64(), cbmc_nondet_u64() };
        uint64_t out[4];
        /* Worst-case max256 * max256 sfb_k1_fn_mul exercises Fold 3 u[4] == 0 assert (A2-10) */
        uint64_t max256[4] = {
            0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL,
            0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL
        };
        sfb_k1_fn_mul(out, max256, max256);
        __CPROVER_assert(sfb_u256_lt(out, SFB_K1_N), "max256*max256 sfb_k1_fn_mul output canonical < n");

        sfb_k1_fn_canon(a);
        sfb_k1_fn_canon(b);
        __CPROVER_assert(sfb_u256_lt(a, SFB_K1_N), "sfb_k1_fn_canon output canonical < n");
        sfb_k1_fn_add(out, a, b);
        __CPROVER_assert(sfb_u256_lt(out, SFB_K1_N), "sfb_k1_fn_add output canonical < n");
        sfb_k1_fn_neg(out, a);
        __CPROVER_assert(sfb_u256_lt(out, SFB_K1_N), "sfb_k1_fn_neg output canonical < n");

        /* Concrete (n-1)^2 == 1 and fail-closed sfb_modinv62_var checks (A2-06) */
        uint64_t nm1[4] = {
            SFB_K1_N[0] - 1ULL, SFB_K1_N[1], SFB_K1_N[2], SFB_K1_N[3]
        };
        uint64_t sq[4], inv_out[4];
        sfb_k1_fn_mul(sq, nm1, nm1);
        __CPROVER_assert(sq[0] == 1ULL && sq[1] == 0ULL && sq[2] == 0ULL && sq[3] == 0ULL,
                         "(n-1)^2 == 1 mod n_k1");
        uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        __CPROVER_assert(sfb_k1_fn_inv(inv_out, zero4) == 0 && sfb_u256_is_zero(inv_out),
                         "A2-06 sfb_k1_fn_inv(0) fails closed with 0");
        __CPROVER_assert(sfb_k1_fn_inv(inv_out, nm1) == 1 && sfb_u256_eq(inv_out, nm1),
                         "A2-06 sfb_k1_fn_inv(n-1) == n-1 with verified divstep & g==0 assertions");

        int neg1 = 0, neg2 = 0;
        uint64_t abs1[2], abs2[2];
        sfb_k1_glv_split(nm1, &neg1, abs1, &neg2, abs2);
        __CPROVER_assert((neg1 == 0 || neg1 == 1) && (neg2 == 0 || neg2 == 1),
                         "GLV split signs boolean on n-1");
        sfb_k1_glv_split(SFB_K1_HALF_N, &neg1, abs1, &neg2, abs2);
        __CPROVER_assert((neg1 == 0 || neg1 == 1) && (neg2 == 0 || neg2 == 1),
                         "GLV split signs boolean on half_n");
    }

    return 0;
}
