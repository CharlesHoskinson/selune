/*
 * Native C-FFI stub for `hoskinson/agentic_ramdisk/tenant_store`.
 *
 * Uses the `ds_ts_` symbol prefix to avoid collisions with
 * `libs/ramdisk/dreamscape_stub.c`, `service_stub.c`, and `pki_fs_stub.c`.
 *
 * Provides lock-free, symlink-refusing `(st_dev, st_ino)` file identity probes
 * for canonical tenant lease broker binding (`N-1`).
 */

#define _GNU_SOURCE
#define _DEFAULT_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <moonbit.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int ds_ts_copy_cstr(
    const uint8_t *buf,
    int32_t len,
    char *out,
    size_t out_cap
) {
    if (!buf || !out || len <= 0 || (size_t)len >= out_cap) {
        return -1;
    }
    for (int32_t i = 0; i < len; i++) {
        if (buf[i] == 0) {
            return -1;
        }
    }
    memcpy(out, buf, (size_t)len);
    out[len] = '\0';
    return 0;
}

/*
 * Opens `path` with `O_RDONLY | O_NOFOLLOW | O_CLOEXEC`, verifies `S_ISREG`,
 * and writes `[st_dev, st_ino]` into `out2`.
 *
 * Return codes:
 *   0  -> success
 *  -2  -> ENOENT (does not exist)
 *  -3  -> symlink (`ELOOP`), non-directory parent (`ENOTDIR`), or non-regular file
 *  -1  -> invalid input or other OS error
 */
MOONBIT_FFI_EXPORT
int32_t ds_ts_stat_regular_nofollow(
    const uint8_t *path_buf,
    int32_t path_len,
    int64_t *out2
) {
    char path[PATH_MAX];
    if (!out2 || ds_ts_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) {
        return -1;
    }
    out2[0] = 0;
    out2[1] = 0;

    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        if (errno == ENOENT) return -2;
        if (errno == ELOOP || errno == ENOTDIR) return -3;
        return -1;
    }
    struct stat st;
    int rc = fstat(fd, &st);
    close(fd);
    if (rc != 0) {
        return -1;
    }
    if (!S_ISREG(st.st_mode)) {
        return -3;
    }
    out2[0] = (int64_t)st.st_dev;
    out2[1] = (int64_t)st.st_ino;
    return 0;
}

/*
 * Walks `rel` component-by-component starting from `base_dir` using
 * `openat(..., O_NOFOLLOW | O_CLOEXEC)`, refusing any symlink, `.`/`..`
 * segment, cross-device mount crossing, or non-regular final file.
 *
 * Writes `[file_st_dev, file_st_ino, base_st_dev]` into `out3`.
 *
 * Return codes:
 *   0  -> success
 *  -2  -> ENOENT
 *  -3  -> symlink / traversal / mount crossing / non-regular file
 *  -1  -> invalid input or other OS error
 */
MOONBIT_FFI_EXPORT
int32_t ds_ts_stat_confined_reg_dev_ino(
    const uint8_t *base_buf,
    int32_t base_len,
    const uint8_t *rel_buf,
    int32_t rel_len,
    int64_t *out3
) {
    char base[PATH_MAX];
    char rel[PATH_MAX];
    if (!out3 ||
        ds_ts_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_ts_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    out3[0] = 0;
    out3[1] = 0;
    out3[2] = 0;

    if (rel[0] == '/' || rel[rel_len - 1] == '/') {
        return -3;
    }

    int cur_fd = open(base, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (cur_fd < 0) {
        return errno == ENOENT ? -2 : -1;
    }
    struct stat base_st;
    if (fstat(cur_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(cur_fd);
        return -1;
    }

    const char *p = rel;
    while (*p != '\0') {
        const char *slash = strchr(p, '/');
        size_t seg_len = slash ? (size_t)(slash - p) : strlen(p);
        if (seg_len == 0 || seg_len >= NAME_MAX + 1) {
            close(cur_fd);
            return -3;
        }
        char seg[NAME_MAX + 1];
        memcpy(seg, p, seg_len);
        seg[seg_len] = '\0';
        if (strcmp(seg, ".") == 0 || strcmp(seg, "..") == 0) {
            close(cur_fd);
            return -3;
        }

        if (slash != NULL) {
            int next_fd = openat(
                cur_fd,
                seg,
                O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
            );
            close(cur_fd);
            if (next_fd < 0) {
                if (errno == ENOENT) return -2;
                if (errno == ELOOP || errno == ENOTDIR) return -3;
                return -1;
            }
            struct stat seg_st;
            if (fstat(next_fd, &seg_st) != 0 ||
                !S_ISDIR(seg_st.st_mode) ||
                seg_st.st_dev != base_st.st_dev) {
                close(next_fd);
                return -3;
            }
            cur_fd = next_fd;
            p = slash + 1;
        } else {
            int file_fd = openat(cur_fd, seg, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
            close(cur_fd);
            if (file_fd < 0) {
                if (errno == ENOENT) return -2;
                if (errno == ELOOP || errno == ENOTDIR) return -3;
                return -1;
            }
            struct stat file_st;
            int rc = fstat(file_fd, &file_st);
            close(file_fd);
            if (rc != 0) {
                return -1;
            }
            if (!S_ISREG(file_st.st_mode) || file_st.st_dev != base_st.st_dev) {
                return -3;
            }
            out3[0] = (int64_t)file_st.st_dev;
            out3[1] = (int64_t)file_st.st_ino;
            out3[2] = (int64_t)base_st.st_dev;
            return 0;
        }
    }

    close(cur_fd);
    return -3;
}
