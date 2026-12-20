/*
 * Portable POSIX C stub for Q12-17 real OS read-only checker-cell enforcement.
 * Performs lstat() mode bit verification (mode & 0222 == 0 on dir and all
 * contained files) and a live OS write probe (O_CREAT|O_EXCL|O_WRONLY) confirming
 * EACCES or EROFS while leaving all checker files untouched.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static void copy_path(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

static int scan_tree_write_bits(
    const char *dir_path,
    int depth,
    int32_t *out_file_write_bits,
    int32_t *out_has_symlink
) {
    if (depth > 16) {
        *out_file_write_bits |= 0222;
        return -1;
    }
    DIR *dp = opendir(dir_path);
    if (!dp) {
        *out_file_write_bits |= 0222;
        return -1;
    }
    struct dirent *ent;
    while ((ent = readdir(dp)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) {
            continue;
        }
        char child[PATH_MAX];
        int n = snprintf(child, sizeof(child), "%s/%s", dir_path, ent->d_name);
        if (n <= 0 || (size_t)n >= sizeof(child)) {
            *out_file_write_bits |= 0222;
            closedir(dp);
            return -1;
        }
        struct stat st;
        if (lstat(child, &st) != 0) {
            *out_file_write_bits |= 0222;
            closedir(dp);
            return -1;
        }
        if (S_ISLNK(st.st_mode)) {
            *out_has_symlink = 1;
            continue;
        }
        *out_file_write_bits |= (int32_t)(st.st_mode & 0222);
        if (S_ISDIR(st.st_mode)) {
            if (scan_tree_write_bits(child, depth + 1, out_file_write_bits, out_has_symlink) != 0) {
                closedir(dp);
                return -1;
            }
        }
    }
    closedir(dp);
    return 0;
}

/*
 * out_results[0] = is_dir (1 or 0)
 * out_results[1] = is_symlink_or_contains_symlink (1 or 0)
 * out_results[2] = dir_write_bits (st_mode & 0222)
 * out_results[3] = file_write_bits (OR of st_mode & 0222 across contained entries)
 * out_results[4] = write_probe_denied (1 iff open(O_CREAT|O_EXCL|O_WRONLY) failed with EACCES/EROFS)
 * out_results[5] = probe_errno (errno observed during probe, 0 if open unexpectedly succeeded)
 */
MOONBIT_FFI_EXPORT
int32_t sf_q12_probe_dir_ro(
    const uint8_t *dir_buf,
    int32_t dir_len,
    int32_t *out_results
) {
    out_results[0] = 0;
    out_results[1] = 0;
    out_results[2] = 0222;
    out_results[3] = 0222;
    out_results[4] = 0;
    out_results[5] = 0;

    if (dir_len <= 0) return -1;

    char path[PATH_MAX];
    copy_path(dir_buf, dir_len, path, sizeof(path));

    struct stat st;
    if (lstat(path, &st) != 0) {
        out_results[5] = errno;
        return -1;
    }
    if (S_ISLNK(st.st_mode)) {
        out_results[1] = 1;
        return 0;
    }
    if (!S_ISDIR(st.st_mode)) {
        return 0;
    }
    out_results[0] = 1;
    out_results[2] = (int32_t)(st.st_mode & 0222);

    int32_t file_bits = 0;
    int32_t has_sym = 0;
    scan_tree_write_bits(path, 0, &file_bits, &has_sym);
    out_results[1] = has_sym;
    out_results[3] = file_bits;

    /* Live OS write probe: attempt to create a non-existent probe file. */
    char probe[PATH_MAX];
    int n = snprintf(
        probe,
        sizeof(probe),
        "%s/.sf_q12_ro_probe_%ld",
        path,
        (long)getpid()
    );
    if (n <= 0 || (size_t)n >= sizeof(probe)) {
        return -1;
    }
    errno = 0;
    int fd = open(probe, O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (fd >= 0) {
        close(fd);
        (void)unlink(probe);
        out_results[4] = 0;
        out_results[5] = 0;
        return 0;
    }
    int err = errno;
    out_results[5] = err;
    if (err == EACCES || err == EROFS || err == EPERM) {
        out_results[4] = 1;
    } else {
        out_results[4] = 0;
    }
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t sf_q12_chmod_path(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
    if (path_len <= 0) return -1;
    char path[PATH_MAX];
    copy_path(path_buf, path_len, path, sizeof(path));
    if (chmod(path, (mode_t)mode) != 0) {
        return -1;
    }
    return 0;
}
