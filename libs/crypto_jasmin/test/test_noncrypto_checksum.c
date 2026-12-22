/* SysV AMD64 test. Link with gen/x86_64/noncrypto_bounded_checksum.s. */
#include <stdint.h>
#include <stdio.h>

extern uint64_t sfj_noncrypto_adler16_step(uint64_t *, uint64_t, uint64_t,
                                          uint64_t);
extern uint64_t sfj_noncrypto_adler16_block4(uint64_t *, uint64_t, uint64_t,
                                            const unsigned char *);

int main(void) {
    uint64_t out[2];
    for (unsigned i = 0; i < 251; ++i) {
        for (unsigned j = 0; j < 251; ++j) {
            for (unsigned k = 0; k < 256; ++k) {
                unsigned a = (i + k) % 251, b = (j + a) % 251;
                uint64_t value = sfj_noncrypto_adler16_step(out, i, j, k);
                if (value != b * 256 + a || out[0] != a || out[1] != b) {
                    fprintf(stderr, "step failed (%u, %u, %u)\n", i, j, k);
                    return 1;
                }
                if (k % 5 != 0) continue;
                unsigned char buf[4] = {k, i, j, 255 - k};
                for (unsigned n = 1; n < 4; ++n) {
                    a = (a + buf[n]) % 251;
                    b = (b + a) % 251;
                }
                value = sfj_noncrypto_adler16_block4(out, i, j, buf);
                if (value != b * 256 + a || out[0] != a || out[1] != b) {
                    fprintf(stderr, "block4 failed (%u, %u, %u)\n", i, j, k);
                    return 1;
                }
            }
        }
    }
    return 0;
}
