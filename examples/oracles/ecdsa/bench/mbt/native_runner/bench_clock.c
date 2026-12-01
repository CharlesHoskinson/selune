#define _POSIX_C_SOURCE 200809L
#include <stdint.h>
#include <time.h>

int64_t mbt_bench_now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}
