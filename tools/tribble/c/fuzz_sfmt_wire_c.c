/*
 * Tribble — Selune Multi-Layer Continuous Fuzzing Stack
 * Target 3 (c_sfmt_wire): libFuzzer + ASan/UBSan harness over the safe pure
 * wire-decoding, handle-token, triple-encoding, verdict-mapping, and SHA-256
 * subset of ffi/c/src/silverfire_client.c.
 *
 * STRICT SAFETY RULE:
 *   NEVER routes fuzz bytes to posix_spawn, kill, system, socketpair,
 *   open/pread, or any OS/process/filesystem function!
 *   Calls ONLY pure in-memory decoders/encoders/validators:
 *     - sf_decode_hdr / sf_encode_hdr
 *     - sf_decode_handle_token / sf_encode_handle_token
 *     - sf_verdict_code_to_outcome
 *     - sf_encoded_triple_len / sf_write_encoded_triple / sf_encode_verify_triple_alloc
 *     - sf_sha256_init / sf_sha256_update / sf_sha256_final (vs OpenSSL SHA256)
 */

#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <openssl/sha.h>

/* Include the C11 implementation directly to exercise internal static pure wire
 * helpers without mutating tracked production sources. */
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wunused-function"
#include "../../../ffi/c/src/silverfire_client.c"
#pragma GCC diagnostic pop

static uint32_t read_u32_le_safe(const uint8_t *p) {
    return ((uint32_t)p[0]) |
           ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) |
           ((uint32_t)p[3] << 24);
}

static uint64_t read_u64_le_safe(const uint8_t *p) {
    return ((uint64_t)read_u32_le_safe(p)) |
           ((uint64_t)read_u32_le_safe(p + 4U) << 32);
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size == 0U || size > 4096U) {
        return 0;
    }

    uint8_t mode = data[0] & 0x07U;
    const uint8_t *body = data + 1U;
    size_t body_len = size - 1U;

    /* 1. SFMT 32-byte wire header decode + canonical re-encode bijection oracle */
    if (body_len >= SFMT_HEADER_BYTES) {
        uint32_t max_frame = SF_MAX_FRAME_BYTES;
        if (body_len >= SFMT_HEADER_BYTES + 4U) {
            max_frame = read_u32_le_safe(body + SFMT_HEADER_BYTES);
        }

        sf_sfmt_hdr_t hdr;
        memset(&hdr, 0, sizeof(hdr));
        int rc = sf_decode_hdr(body, max_frame, &hdr);
        if (rc == 0) {
            /* Accepted header invariants */
            if (hdr.version != SFMT_VERSION_U16) abort();
            if (hdr.msg_type < SFMT_MSG_READY || hdr.msg_type > SFMT_MSG_ERROR) abort();
            if (hdr.payload_len > max_frame || hdr.payload_len > SF_MAX_FRAME_BYTES) abort();

            /* Re-encode MUST match original 32-byte header bit-for-bit */
            uint8_t reencoded[SFMT_HEADER_BYTES];
            sf_encode_hdr(
                reencoded,
                hdr.msg_type,
                hdr.epoch,
                hdr.op_kind,
                hdr.start_slot,
                hdr.item_count,
                hdr.payload_len);
            if (memcmp(reencoded, body, SFMT_HEADER_BYTES) != 0) {
                abort();
            }
        }
    }

    /* 2. Opaque handle token decode/encode round-trip & tag rejection oracle */
    if (body_len >= 10U) {
        uint64_t raw_tok = read_u64_le_safe(body);
        uint32_t expected_kind = (uint32_t)(body[8] & 0x03U);
        uint32_t idx = 0U;
        uint64_t gen = 0ULL;

        int ok = sf_decode_handle_token((const void *)(uintptr_t)raw_tok, expected_kind, &idx, &gen);
        if (ok) {
            if (raw_tok == 0ULL || idx >= SF_HANDLE_SLOTS || gen == 0ULL) abort();
            uintptr_t rt = sf_encode_handle_token(expected_kind, idx, gen);
            uint32_t idx2 = 0U;
            uint64_t gen2 = 0ULL;
            if (!sf_decode_handle_token((const void *)rt, expected_kind, &idx2, &gen2)) {
                abort();
            }
            if (idx2 != idx || gen2 != gen) abort();

            /* Decoding with a different kind MUST fail closed */
            uint32_t wrong_kind = (expected_kind + 1U) & 0x03U;
            if (sf_decode_handle_token((const void *)rt, wrong_kind, &idx2, &gen2) != 0) {
                abort();
            }
        }

        /* Synthesize a valid token from fuzzed (kind, slot, gen) and verify decode */
        uint32_t syn_slot = (uint32_t)(body[9] % SF_HANDLE_SLOTS);
        uint64_t syn_gen = (raw_tok & SF_HANDLE_MAX_GEN);
        uintptr_t syn_tok = sf_encode_handle_token(expected_kind, syn_slot, syn_gen);
        uint32_t out_slot = 0U;
        uint64_t out_gen = 0ULL;
        int syn_ok = sf_decode_handle_token((const void *)syn_tok, expected_kind, &out_slot, &out_gen);
        if (syn_gen == 0ULL) {
            if (syn_ok != 0) abort();
        } else {
            if (!syn_ok || out_slot != syn_slot || out_gen != syn_gen) abort();
        }
    }

    /* 3. Worker verdict code -> public sf_verify_outcome_t mapping (0=ok, -1=err) */
    if (body_len >= 4U) {
        uint32_t vcode = read_u32_le_safe(body);
        sf_verify_outcome_t outcome = -1;
        int rc = sf_verdict_code_to_outcome(vcode, &outcome);
        if (vcode == SFMT_VERDICT_OK) {
            if (rc != 0 || outcome != SF_VERIFY_VALID) abort();
        } else if (vcode == SFMT_VERDICT_INVALID_SIG) {
            if (rc != 0 || outcome != SF_VERIFY_INVALID_SIGNATURE) abort();
        } else if (vcode == SFMT_VERDICT_MALFORMED_CRYPTO ||
                   vcode == SFMT_VERDICT_INVALID_ITEM) {
            if (rc != 0 || outcome != SF_VERIFY_MALFORMED_INPUT) abort();
        } else {
            if (rc != -1) abort();
        }
    }

    /* 4. Verify-triple wire encoding length-overflow & serialization oracle */
    if (body_len >= 8U) {
        uint32_t max_frame = read_u32_le_safe(body);
        if ((mode & 1U) == 0U) {
            max_frame = 16U + (max_frame % 4096U);
        }
        const uint8_t *rest = body + 4U;
        size_t rest_len = body_len - 4U;

        size_t klen = (size_t)rest[0] % (rest_len + 1U);
        size_t rem1 = rest_len - klen;
        size_t ilen = (rest_len > 1U) ? ((size_t)rest[1] % (rem1 + 1U)) : 0U;
        size_t rem2 = rem1 - ilen;
        size_t slen = rem2;

        sf_bytes_view_t key_v = { (klen > 0U) ? rest : NULL, klen };
        sf_bytes_view_t inp_v = { (ilen > 0U) ? (rest + klen) : NULL, ilen };
        sf_bytes_view_t sig_v = { (slen > 0U) ? (rest + klen + ilen) : NULL, slen };

        uint8_t *encoded = NULL;
        size_t encoded_len = 0U;
        sf_status_t st = sf_encode_verify_triple_alloc(
            key_v, inp_v, sig_v, max_frame, &encoded, &encoded_len);

        size_t needed = 12U + klen + ilen + slen;
        int should_ok = (max_frame >= 16U) && (needed <= (size_t)max_frame - 4U);

        if (should_ok) {
            if (st != SF_OK || encoded == NULL || encoded_len != needed) abort();
            /* Verify exact wire framing layout */
            size_t pos = 0U;
            if (read_u32_le_safe(encoded + pos) != (uint32_t)klen) abort();
            pos += 4U;
            if (klen > 0U && memcmp(encoded + pos, key_v.data, klen) != 0) abort();
            pos += klen;
            if (read_u32_le_safe(encoded + pos) != (uint32_t)ilen) abort();
            pos += 4U;
            if (ilen > 0U && memcmp(encoded + pos, inp_v.data, ilen) != 0) abort();
            pos += ilen;
            if (read_u32_le_safe(encoded + pos) != (uint32_t)slen) abort();
            pos += 4U;
            if (slen > 0U && memcmp(encoded + pos, sig_v.data, slen) != 0) abort();
            free(encoded);
        } else {
            if (st == SF_OK || encoded != NULL) abort();
        }

        /* Null pointer with non-zero length MUST always be rejected */
        sf_bytes_view_t bad_v = { NULL, 1U };
        size_t dummy_len = 0U;
        if (sf_encoded_triple_len(bad_v, inp_v, sig_v, SF_MAX_FRAME_BYTES, &dummy_len) == SF_OK) {
            abort();
        }
    }

    /* 5. Internal FIPS 180-4 SHA-256 streaming parity vs OpenSSL SHA256 */
    {
        sf_sha256_ctx_t ctx;
        sf_sha256_init(&ctx);
        size_t off = 0U;
        size_t step = (size_t)(data[0] & 0x3FU) + 1U;
        while (off < body_len) {
            size_t chunk = (body_len - off < step) ? (body_len - off) : step;
            sf_sha256_update(&ctx, body + off, chunk);
            off += chunk;
        }
        uint8_t sf_dig[32], ref_dig[32];
        sf_sha256_final(&ctx, sf_dig);
        SHA256(body, body_len, ref_dig);
        if (memcmp(sf_dig, ref_dig, 32U) != 0) {
            abort();
        }
    }

    return 0;
}
