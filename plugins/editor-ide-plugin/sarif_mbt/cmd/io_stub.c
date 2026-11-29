/*
 * Minimal POSIX stdin & mkdir -p helper stub for hoskinson/agentic_sarif/cmd.
 */

#define _POSIX_C_SOURCE 200809L

#include <moonbit.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

MOONBIT_FFI_EXPORT
int32_t sarif_io_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    if (path_len <= 0) return 0;
    char path[PATH_MAX];
    size_t n = (size_t)path_len;
    if (n >= sizeof(path)) n = sizeof(path) - 1;
    memcpy(path, path_buf, n);
    path[n] = '\0';
    for (char *p = path + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(path, 0755) != 0 && errno != EEXIST) return -1;
            *p = '/';
        }
    }
    if (mkdir(path, 0755) != 0 && errno != EEXIST) return -1;
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t sarif_io_stdin_is_tty(void) {
    return isatty(STDIN_FILENO) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t sarif_io_read_stdin_chunk(uint8_t *out_buf, int32_t out_cap) {
    if (out_cap <= 0) return 0;
    ssize_t n = read(STDIN_FILENO, out_buf, (size_t)out_cap);
    if (n < 0) return -1;
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t sarif_io_write_stdout(const uint8_t *buf, int32_t len) {
    if (len <= 0) return 0;
    int32_t off = 0;
    while (off < len) {
        ssize_t w = write(STDOUT_FILENO, buf + off, (size_t)(len - off));
        if (w < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        off += (int32_t)w;
    }
    return 0;
}
