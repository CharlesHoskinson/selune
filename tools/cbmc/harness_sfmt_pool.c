#define _GNU_SOURCE
/*
 * CBMC Bounded Model Checking Proof Harness: SFMT Wire Framing, Handle Tokens & Pool Helpers
 *
 * Verifies the production C11 pure decoder/framing/bounds helpers in:
 *   - ffi/c/src/silverfire_client.c:
 *       * sf_decode_hdr / sf_encode_hdr (exact fail-closed 32B header decoding + round-trip)
 *       * sf_decode_handle_token / sf_encode_handle_token (exact bounds, kind isolation, round-trip)
 *       * sf_encoded_triple_len / sf_write_encoded_triple (overflow-free framing & write bounds)
 *       * sf_verdict_code_to_outcome / sf_profile_to_op (fail-closed enum decoding)
 *   - libs/silverfire_mt/csrc/sfmt_pool.c:
 *       * sfmt_copy_abs_path (bounds, NUL-safety, absolute-path enforcement)
 *       * sfmt_map_revents (exact poll bitmask projection across all 2^16 shorts)
 */

#include <limits.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "silverfire_client.c"

/* Avoid identical-value macro redefinition warnings when including sfmt_pool.c
 * in the same translation unit. */
#undef _GNU_SOURCE
#undef SFMT_WORKER_FD
#undef SFMT_EXEC_STAGE_FD
#include "sfmt_pool.c"

extern uint8_t nondet_u8(void);
extern uint16_t nondet_u16(void);
extern uint32_t nondet_u32(void);
extern uint64_t nondet_u64(void);
extern int32_t nondet_i32(void);
extern size_t nondet_size_t(void);
extern short nondet_short(void);

/* 1. Verify sf_decode_hdr fail-closed contract across all 2^256 headers + sf_encode_hdr round-trip. */
static void check_sf_decode_and_encode_hdr(void) {
    uint8_t raw[SFMT_HEADER_BYTES];
    sf_put_u64_le(raw + 0, nondet_u64());
    sf_put_u64_le(raw + 8, nondet_u64());
    sf_put_u64_le(raw + 16, nondet_u64());
    sf_put_u64_le(raw + 24, nondet_u64());
    uint32_t max_frame_bytes = nondet_u32();
    sf_sfmt_hdr_t hdr;
    memset(&hdr, 0, sizeof(hdr));

    int rc = sf_decode_hdr(raw, max_frame_bytes, &hdr);
    __CPROVER_assert(rc == 0 || rc == -1, "sf_decode_hdr returns 0 or -1");

    uint32_t magic = sf_get_u32_le(raw + 0);
    uint16_t version = sf_get_u16_le(raw + 4);
    uint16_t msg_type = sf_get_u16_le(raw + 6);
    uint64_t epoch = sf_get_u64_le(raw + 8);
    uint32_t op_kind = sf_get_u32_le(raw + 16);
    uint32_t start_slot = sf_get_u32_le(raw + 20);
    uint32_t item_count = sf_get_u32_le(raw + 24);
    uint32_t plen = sf_get_u32_le(raw + 28);

    int should_accept =
        (magic == SFMT_MAGIC_U32) &&
        (version == SFMT_VERSION_U16) &&
        (msg_type >= SFMT_MSG_READY && msg_type <= SFMT_MSG_ERROR) &&
        (plen <= max_frame_bytes) &&
        (plen <= SF_MAX_FRAME_BYTES);

    __CPROVER_assert(
        (rc == 0) == should_accept,
        "sf_decode_hdr accepts iff magic, version, msg_type, and payload bounds all hold");

    if (rc == 0) {
        __CPROVER_assert(
            hdr.version == SFMT_VERSION_U16 &&
            hdr.msg_type == msg_type &&
            hdr.epoch == epoch &&
            hdr.op_kind == op_kind &&
            hdr.start_slot == start_slot &&
            hdr.item_count == item_count &&
            hdr.payload_len == plen &&
            hdr.payload_len <= max_frame_bytes &&
            hdr.payload_len <= SF_MAX_FRAME_BYTES,
            "sf_decode_hdr extracts exact fields within frame bounds");
    }

    /* Round-trip encode -> decode for arbitrary valid header values. */
    uint16_t enc_type = nondet_u16();
    uint64_t enc_epoch = nondet_u64();
    uint32_t enc_op = nondet_u32();
    uint32_t enc_start = nondet_u32();
    uint32_t enc_count = nondet_u32();
    uint32_t enc_plen = nondet_u32();
    uint32_t enc_max = nondet_u32();

    __CPROVER_assume(enc_type >= SFMT_MSG_READY && enc_type <= SFMT_MSG_ERROR);
    __CPROVER_assume(enc_plen <= enc_max && enc_plen <= SF_MAX_FRAME_BYTES);

    uint8_t wire[SFMT_HEADER_BYTES];
    sf_encode_hdr(wire, enc_type, enc_epoch, enc_op, enc_start, enc_count, enc_plen);

    sf_sfmt_hdr_t rt;
    int rt_rc = sf_decode_hdr(wire, enc_max, &rt);
    __CPROVER_assert(
        rt_rc == 0 &&
        rt.version == SFMT_VERSION_U16 &&
        rt.msg_type == enc_type &&
        rt.epoch == enc_epoch &&
        rt.op_kind == enc_op &&
        rt.start_slot == enc_start &&
        rt.item_count == enc_count &&
        rt.payload_len == enc_plen,
        "sf_encode_hdr -> sf_decode_hdr round-trips losslessly");
}

/* 2. Verify sf_decode_handle_token / sf_encode_handle_token bounds & kind isolation. */
static void check_sf_handle_tokens(void) {
    uint64_t raw_val = nondet_u64();
    uint32_t expected_kind = nondet_u32();
    uint32_t idx = SF_HANDLE_SLOTS;
    uint64_t gen = 0ULL;

    int ok = sf_decode_handle_token(
        (const void *)(uintptr_t)raw_val, expected_kind, &idx, &gen);
    __CPROVER_assert(ok == 0 || ok == 1, "sf_decode_handle_token returns boolean");

    if (raw_val == 0ULL) {
        __CPROVER_assert(ok == 0, "NULL handle token always rejected");
    }

    if (ok == 1) {
        __CPROVER_assert(
            idx < SF_HANDLE_SLOTS,
            "decoded slot index is strictly < SF_HANDLE_SLOTS");
        __CPROVER_assert(
            gen >= 1ULL && gen <= SF_HANDLE_MAX_GEN,
            "decoded generation is nonzero and within 40-bit max");
        __CPROVER_assert(
            ((uint32_t)((raw_val >> 8) & 0xFFFFULL)) == SF_HANDLE_TAG_MAGIC &&
            ((uint32_t)((raw_val >> 6) & 0x3ULL)) == expected_kind,
            "decoded token matches tag magic and expected kind");
    }

    /* Round-trip & cross-kind rejection for valid encoded tokens. */
    uint32_t kind = (nondet_u32() & 1U) ? SF_HANDLE_KIND_CTX : SF_HANDLE_KIND_POOL;
    uint32_t other_kind =
        (kind == SF_HANDLE_KIND_CTX) ? SF_HANDLE_KIND_POOL : SF_HANDLE_KIND_CTX;
    uint32_t slot_idx = nondet_u32();
    uint64_t slot_gen = nondet_u64();
    __CPROVER_assume(slot_idx < SF_HANDLE_SLOTS);
    __CPROVER_assume(slot_gen >= 1ULL && slot_gen <= SF_HANDLE_MAX_GEN);

    uintptr_t encoded = sf_encode_handle_token(kind, slot_idx, slot_gen);
    __CPROVER_assert(encoded != (uintptr_t)0, "valid encoded token is never NULL");

    uint32_t out_idx = 0U;
    uint64_t out_gen = 0ULL;
    __CPROVER_assert(
        sf_decode_handle_token((const void *)encoded, kind, &out_idx, &out_gen) == 1 &&
        out_idx == slot_idx &&
        out_gen == slot_gen,
        "valid handle token round-trips identically");
    __CPROVER_assert(
        sf_decode_handle_token((const void *)encoded, other_kind, &out_idx, &out_gen) == 0,
        "handle token rejects cross-kind (ctx vs pool) confusion");
}

/* 3. Verify sf_encoded_triple_len overflow freedom & sf_write_encoded_triple write bounds. */
static void check_sf_encoded_triple(void) {
    /* (a) Unbounded length overflow & NULL-pointer rejection proof. */
    static const uint8_t dummy_byte = 0xAAU;
    sf_bytes_view_t k = { (nondet_u32() & 1U) ? &dummy_byte : NULL, nondet_size_t() };
    sf_bytes_view_t in = { (nondet_u32() & 1U) ? &dummy_byte : NULL, nondet_size_t() };
    sf_bytes_view_t sig = { (nondet_u32() & 1U) ? &dummy_byte : NULL, nondet_size_t() };
    uint32_t max_frame = nondet_u32();
    size_t total = 0U;

    sf_status_t st = sf_encoded_triple_len(k, in, sig, max_frame, &total);
    if (st == SF_OK) {
        __CPROVER_assert(max_frame >= 16U, "accepted triple requires max_frame >= 16");
        __CPROVER_assert(
            (k.len == 0U || k.data != NULL) &&
            (in.len == 0U || in.data != NULL) &&
            (sig.len == 0U || sig.data != NULL),
            "accepted triple views have non-NULL data when len > 0");
        __CPROVER_assert(
            total >= 12U && total <= (size_t)max_frame - 4U,
            "accepted triple total fits within frame limit minus 4B length prefix");
        __CPROVER_assert(
            k.len <= total - 12U &&
            in.len <= total - 12U - k.len &&
            sig.len == total - 12U - k.len - in.len,
            "accepted triple total equals 12 + k.len + in.len + sig.len without wraparound");
    } else {
        __CPROVER_assert(st == SF_ERR_BAD_ARG, "rejected triple fails closed with SF_ERR_BAD_ARG");
    }

    /* (b) Concrete bounded write-bounds proof on sf_write_encoded_triple. */
    uint8_t k_buf[8];
    uint8_t in_buf[8];
    uint8_t sig_buf[8];
    uint8_t dst[40];
    size_t kl = nondet_size_t();
    size_t il = nondet_size_t();
    size_t sl = nondet_size_t();
    __CPROVER_assume(kl <= sizeof(k_buf));
    __CPROVER_assume(il <= sizeof(in_buf));
    __CPROVER_assume(sl <= sizeof(sig_buf));

    sf_bytes_view_t kv = { k_buf, kl };
    sf_bytes_view_t iv = { in_buf, il };
    sf_bytes_view_t sv = { sig_buf, sl };
    size_t wlen = 0U;
    if (sf_encoded_triple_len(kv, iv, sv, (uint32_t)(sizeof(dst) + 4U), &wlen) == SF_OK) {
        __CPROVER_assert(wlen <= sizeof(dst), "computed triple length fits destination");
        sf_write_encoded_triple(dst, kv, iv, sv);
        __CPROVER_assert(
            sf_get_u32_le(dst) == (uint32_t)kl &&
            sf_get_u32_le(dst + 4U + kl) == (uint32_t)il &&
            sf_get_u32_le(dst + 8U + kl + il) == (uint32_t)sl,
            "sf_write_encoded_triple encodes exact little-endian length prefixes");
    }
}

/* 4. Verify fail-closed verdict & profile decoders. */
static void check_sf_enum_decoders(void) {
    uint32_t code = nondet_u32();
    sf_verify_outcome_t out = SF_VERIFY_MALFORMED_INPUT;
    int rc = sf_verdict_code_to_outcome(code, &out);
    if (code == SFMT_VERDICT_OK) {
        __CPROVER_assert(rc == 0 && out == SF_VERIFY_VALID, "OK verdict");
    } else if (code == SFMT_VERDICT_INVALID_SIG) {
        __CPROVER_assert(rc == 0 && out == SF_VERIFY_INVALID_SIGNATURE, "INVALID_SIG verdict");
    } else if (code == SFMT_VERDICT_MALFORMED_CRYPTO || code == SFMT_VERDICT_INVALID_ITEM) {
        __CPROVER_assert(rc == 0 && out == SF_VERIFY_MALFORMED_INPUT, "MALFORMED verdict");
    } else {
        __CPROVER_assert(rc == -1, "unknown verdict code rejected fail-closed");
    }

    uint32_t prof = nondet_u32();
    uint32_t op = sf_profile_to_op(prof);
    if (prof != SF_PROFILE_SECP256K1_CIP49 &&
        prof != SF_PROFILE_SECP256K1_BITCOIN_DER &&
        prof != SF_PROFILE_P256_DER) {
        __CPROVER_assert(op == 0U, "unknown profile maps fail-closed to 0");
    }
}

/* 5. Verify sfmt_pool.c pure helpers: sfmt_copy_abs_path and sfmt_map_revents. */
static void check_sfmt_pool_helpers(void) {
    char out_path[SFMT_MAX_PATH];

    /* NULL / extreme negative & positive lengths fail closed with zero OOB. */
    int32_t bad_len = nondet_i32();
    __CPROVER_assert(
        sfmt_copy_abs_path(NULL, bad_len, out_path) == -1,
        "sfmt_copy_abs_path rejects NULL buffer");

    uint8_t probe[1] = { '/' };
    __CPROVER_assume(bad_len <= 1 || bad_len >= SFMT_MAX_PATH);
    __CPROVER_assert(
        sfmt_copy_abs_path(probe, bad_len, out_path) == -1,
        "sfmt_copy_abs_path rejects out-of-range length before indexing");

    /* Bounded arbitrary byte sequence (including relative paths & embedded NULs). */
    uint8_t path_in[16];
    for (size_t i = 0U; i < sizeof(path_in); ++i) {
        path_in[i] = nondet_u8();
    }
    int32_t plen = nondet_i32();
    __CPROVER_assume(plen >= -8 && plen <= (int32_t)sizeof(path_in));

    int prc = sfmt_copy_abs_path(path_in, plen, out_path);
    __CPROVER_assert(prc == 0 || prc == -1, "sfmt_copy_abs_path returns 0 or -1");
    if (prc == 0) {
        __CPROVER_assert(
            plen >= 2 && plen < SFMT_MAX_PATH &&
            out_path[0] == '/' &&
            out_path[plen] == '\0',
            "accepted path is absolute and NUL-terminated at exact len");
        for (int32_t i = 0; i < plen; ++i) {
            __CPROVER_assert(
                out_path[i] != '\0' && (uint8_t)out_path[i] == path_in[i],
                "accepted path has no embedded NUL and preserves bytes");
        }
    }

    /* sfmt_map_revents across all 2^16 short values. */
    short rev = nondet_short();
    int32_t mapped = sfmt_map_revents(rev);
    __CPROVER_assert((mapped & ~7) == 0, "sfmt_map_revents only sets bits 0..2");
    __CPROVER_assert(
        ((mapped & 1) != 0) == ((rev & POLLIN) != 0),
        "sfmt_map_revents bit 0 matches POLLIN");
    __CPROVER_assert(
        ((mapped & 2) != 0) == ((rev & POLLOUT) != 0),
        "sfmt_map_revents bit 1 matches POLLOUT");
    __CPROVER_assert(
        ((mapped & 4) != 0) == ((rev & (POLLERR | POLLHUP | POLLNVAL)) != 0),
        "sfmt_map_revents bit 2 matches POLLERR|POLLHUP|POLLNVAL");
}

int main(void) {
    check_sf_decode_and_encode_hdr();
    check_sf_handle_tokens();
    check_sf_encoded_triple();
    check_sf_enum_decoders();
    check_sfmt_pool_helpers();
    return 0;
}
