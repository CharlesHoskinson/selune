/* The white-box tests pass borrowed, NUL-terminated MoonBit byte strings.
 * Keep their unsigned-byte ABI separate from libc's const char declarations. */
#define _POSIX_C_SOURCE 200809L
#include <moonbit.h>
#include <stdlib.h>

int32_t ds_test_setenv(moonbit_bytes_t key, moonbit_bytes_t value, int32_t overwrite) {
    return setenv((const char *)key, (const char *)value, overwrite);
}

int32_t ds_test_unsetenv(moonbit_bytes_t key) {
    return unsetenv((const char *)key);
}
