/*
 * CBMC Bounded Model Checking Harness for Silverfire Non-Crypto Straight-Line
 * Bounded Adler-16 Checksum Jasmin Kernel (`noncrypto_bounded_checksum.jazz`).
 *
 * Mirrors:
 *   - MoonBit reference: examples/silverfire-noncrypto/checksum.mbt
 *   - EasyCrypt spec:    proofs/jasmin/proofs/NonCrypto_bounded_checksum_spec.ec
 *   - Jasmin x86-64:     libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz
 *
 * Run clean (expect VERIFICATION SUCCESSFUL, rc=0):
 *   cbmc --bitwuzla --c11 --bounds-check --pointer-check --pointer-overflow-check \
 *        --signed-overflow-check --div-by-zero-check --undefined-shift-check \
 *        --unwinding-assertions libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c
 *
 * Run negative control (expect VERIFICATION FAILED, rc=10):
 *   cbmc --bitwuzla -DPLANT_BUG --c11 --bounds-check --pointer-check \
 *        --pointer-overflow-check --signed-overflow-check --div-by-zero-check \
 *        --undefined-shift-check --unwinding-assertions \
 *        libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c
 */

#include <stdint.h>
#include <stddef.h>

extern void __CPROVER_assume(_Bool);
extern void __CPROVER_assert(_Bool, const char *);

#define ADLER16_MOD 251ULL
#define ADLER16_MOD2 502ULL

static uint64_t nondet_u64(void) {
    uint64_t x;
    return x;
}

static uint8_t nondet_u8(void) {
    uint8_t x;
    return x;
}

/* Pure C reference matching examples/silverfire-noncrypto/checksum.mbt */
static uint64_t adler16_reduce_ref(uint64_t x) {
    if (x >= ADLER16_MOD2) {
        return x - ADLER16_MOD2;
    } else if (x >= ADLER16_MOD) {
        return x - ADLER16_MOD;
    } else {
        return x;
    }
}

static uint64_t bounded_checksum_step_ref(
    uint64_t *out_s1,
    uint64_t *out_s2,
    uint64_t s1,
    uint64_t s2,
    uint64_t byte_val
) {
    uint64_t raw1 = s1 + byte_val;
    uint64_t n1 = adler16_reduce_ref(raw1);
    uint64_t raw2 = s2 + n1;
    uint64_t n2 = adler16_reduce_ref(raw2);
    *out_s1 = n1;
    *out_s2 = n2;
    return (n2 * 256ULL) + n1;
}

/*
 * Straight-line branchless x86-64 Jasmin model matching
 * libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz:
 *   - Architectural SLH mask msf = 0 (speculative protection preserves address)
 *   - Branchless conditional-move reduction via two comparisons against 251 and 502
 *   - Packed return = (n2 << 8) | n1
 */
static uint64_t jasmin_adler16_reduce_model(uint64_t x) {
    uint64_t r = x;
    uint64_t sub1 = x - ADLER16_MOD;
    _Bool ge1 = (x >= ADLER16_MOD);
    r = ge1 ? sub1 : r;
#ifndef PLANT_BUG
    uint64_t sub2 = x - ADLER16_MOD2;
    _Bool ge2 = (x >= ADLER16_MOD2);
    r = ge2 ? sub2 : r;
#endif
    return r;
}

static uint64_t sfj_noncrypto_adler16_step_model(
    uint64_t outp[2],
    uint64_t s1_in,
    uint64_t s2_in,
    uint64_t byte_in
) {
    uint64_t msf = 0ULL; /* #init_msf() architectural value */
    uint64_t raw1 = s1_in + byte_in;
    uint64_t n1 = jasmin_adler16_reduce_model(raw1);
    uint64_t raw2 = s2_in + n1;
    uint64_t n2 = jasmin_adler16_reduce_model(raw2);
    /* #protect(outp, msf) is identity under architectural execution (msf == 0) */
    uint64_t mask = ~msf;
    outp[0] = n1 & mask;
    outp[1] = n2 & mask;
    return (n2 << 8) | n1;
}

static uint64_t sfj_noncrypto_adler16_block4_model(
    uint64_t outp[2],
    uint64_t s1_in,
    uint64_t s2_in,
    const uint8_t buf[4]
) {
    uint64_t st[2];
    uint64_t packed = 0ULL;
    uint64_t s1 = s1_in;
    uint64_t s2 = s2_in;

    packed = sfj_noncrypto_adler16_step_model(st, s1, s2, (uint64_t)buf[0]);
    s1 = st[0]; s2 = st[1];
    packed = sfj_noncrypto_adler16_step_model(st, s1, s2, (uint64_t)buf[1]);
    s1 = st[0]; s2 = st[1];
    packed = sfj_noncrypto_adler16_step_model(st, s1, s2, (uint64_t)buf[2]);
    s1 = st[0]; s2 = st[1];
    packed = sfj_noncrypto_adler16_step_model(st, s1, s2, (uint64_t)buf[3]);
    outp[0] = st[0];
    outp[1] = st[1];
    return packed;
}

int main(void) {
    /* 1. Single-step universal symbolic proof over all valid (s1, s2, byte_val) */
    uint64_t s1 = nondet_u64();
    uint64_t s2 = nondet_u64();
    uint64_t b  = nondet_u64();
    __CPROVER_assume(s1 < ADLER16_MOD);
    __CPROVER_assume(s2 < ADLER16_MOD);
    __CPROVER_assume(b <= 255ULL);

    uint64_t ref_n1 = 0ULL, ref_n2 = 0ULL;
    uint64_t ref_packed = bounded_checksum_step_ref(&ref_n1, &ref_n2, s1, s2, b);

    uint64_t jazz_out[2] = { 0ULL, 0ULL };
    uint64_t jazz_packed = sfj_noncrypto_adler16_step_model(jazz_out, s1, s2, b);

    __CPROVER_assert(jazz_out[0] < ADLER16_MOD, "jasmin n1 in [0, 251)");
    __CPROVER_assert(jazz_out[1] < ADLER16_MOD, "jasmin n2 in [0, 251)");
    __CPROVER_assert(jazz_packed < 65536ULL, "jasmin packed checksum fits uint16");
    __CPROVER_assert(jazz_out[0] == ref_n1, "jasmin n1 equals C/MoonBit reference");
    __CPROVER_assert(jazz_out[1] == ref_n2, "jasmin n2 equals C/MoonBit reference");
    __CPROVER_assert(jazz_packed == ref_packed, "jasmin packed equals C/MoonBit reference");
    __CPROVER_assert(jazz_out[0] == (s1 + b) % ADLER16_MOD, "jasmin n1 matches exact mod 251");
    __CPROVER_assert(jazz_out[1] == (s2 + jazz_out[0]) % ADLER16_MOD, "jasmin n2 matches exact mod 251");

    /* 2. Straight-line 4-byte block equivalence proof over arbitrary symbolic bytes */
    uint8_t buf[4];
    buf[0] = nondet_u8();
    buf[1] = nondet_u8();
    buf[2] = nondet_u8();
    buf[3] = nondet_u8();

    uint64_t rs1 = s1, rs2 = s2, rp = 0ULL;
    for (int i = 0; i < 4; i++) {
        rp = bounded_checksum_step_ref(&rs1, &rs2, rs1, rs2, (uint64_t)buf[i]);
    }

    uint64_t blk_out[2] = { 0ULL, 0ULL };
    uint64_t blk_packed = sfj_noncrypto_adler16_block4_model(blk_out, s1, s2, buf);

    __CPROVER_assert(blk_out[0] == rs1, "block4 n1 equals reference");
    __CPROVER_assert(blk_out[1] == rs2, "block4 n2 equals reference");
    __CPROVER_assert(blk_packed == rp, "block4 packed equals reference");
    __CPROVER_assert(blk_out[0] < ADLER16_MOD && blk_out[1] < ADLER16_MOD, "block4 lanes bounded");

    return 0;
}
