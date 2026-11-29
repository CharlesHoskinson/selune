/*
 * Portable POSIX C99 native FFI stub for SeluneCraft tools CLI (MoonBit 1.0 RC1).
 * Uses fork/execvp directly (never a shell) and standard POSIX file I/O.
 * Requires no external libraries beyond standard libc.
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
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#ifndef O_CLOEXEC
#define O_CLOEXEC 0
#endif

#ifndef RENAME_EXCHANGE
#define RENAME_EXCHANGE (1 << 1)
#endif

static void copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

MOONBIT_FFI_EXPORT
int32_t sc2_proc_run(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    const uint8_t *env_buf, int32_t env_len,
    const uint8_t *out_buf, int32_t out_len,
    const uint8_t *err_buf, int32_t err_len
) {
    if (argv_len <= 0) return -1;

    char *argv_copy = (char *)malloc((size_t)argv_len + 2);
    if (!argv_copy) return -1;
    memcpy(argv_copy, argv_buf, (size_t)argv_len);
    argv_copy[argv_len] = '\0';
    argv_copy[argv_len + 1] = '\0';

    char *argv[256];
    int argc = 0;
    int32_t pos = 0;
    while (pos < argv_len && argc < 255) {
        argv[argc++] = argv_copy + pos;
        while (pos < argv_len && argv_copy[pos] != '\0') pos++;
        pos++;
    }
    argv[argc] = NULL;
    if (argc == 0) {
        free(argv_copy);
        return -1;
    }

    char cwd[PATH_MAX];
    char out_path[PATH_MAX];
    char err_path[PATH_MAX];
    copy_cstr(cwd_buf, cwd_len, cwd, sizeof(cwd));
    copy_cstr(out_buf, out_len, out_path, sizeof(out_path));
    copy_cstr(err_buf, err_len, err_path, sizeof(err_path));

    char *env_copy = NULL;
    if (env_len > 0) {
        env_copy = (char *)malloc((size_t)env_len + 2);
        if (!env_copy) {
            free(argv_copy);
            return -1;
        }
        memcpy(env_copy, env_buf, (size_t)env_len);
        env_copy[env_len] = '\0';
        env_copy[env_len + 1] = '\0';
    }

    pid_t pid = fork();
    if (pid < 0) {
        free(argv_copy);
        if (env_copy) free(env_copy);
        return -1;
    }

    if (pid == 0) {
        int devnull = open("/dev/null", O_RDONLY);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            if (devnull > 2) close(devnull);
        }
        if (out_path[0]) {
            int fd_out = open(out_path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
            if (fd_out < 0) _exit(126);
            dup2(fd_out, STDOUT_FILENO);
            if (fd_out > 2) close(fd_out);
        }
        if (err_path[0]) {
            int fd_err = open(err_path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
            if (fd_err < 0) _exit(126);
            dup2(fd_err, STDERR_FILENO);
            if (fd_err > 2) close(fd_err);
        }
        if (cwd[0] && chdir(cwd) != 0) {
            _exit(126);
        }
        if (env_copy && env_len > 0) {
            int32_t epos = 0;
            while (epos < env_len) {
                char *entry = env_copy + epos;
                char *eq = strchr(entry, '=');
                if (eq && eq > entry) {
                    *eq = '\0';
                    setenv(entry, eq + 1, 1);
                }
                while (epos < env_len && env_copy[epos] != '\0') epos++;
                epos++;
            }
        }
        execvp(argv[0], argv);
        _exit(127);
    }

    free(argv_copy);
    if (env_copy) free(env_copy);

    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t sc2_mkdtemp(
    const uint8_t *prefix_buf, int32_t prefix_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char pref[256];
    copy_cstr(prefix_buf, prefix_len, pref, sizeof(pref));
    const char *tmpdir = getenv("TMPDIR");
    if (!tmpdir || !tmpdir[0]) tmpdir = "/tmp";
    char tmpl[PATH_MAX];
    int n = snprintf(tmpl, sizeof(tmpl), "%s/%sXXXXXX", tmpdir, pref);
    if (n <= 0 || (size_t)n >= sizeof(tmpl)) return -1;
    if (!mkdtemp(tmpl)) return -1;
    int32_t rlen = (int32_t)strlen(tmpl);
    if (rlen > out_cap) return -1;
    memcpy(out_buf, tmpl, (size_t)rlen);
    return rlen;
}

static int is_valid_single_component(const char *name);
static int open_dir_nofollow(const char *dir_path);
static int split_parent_nofollow(const char *path, int *out_dir_fd, char *out_base, size_t base_cap);

/*
 * Recursively unlink all contents inside an already-opened directory fd using
 * openat(..., O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) and unlinkat().
 * Never re-resolves paths by name and never follows symbolic links.
 */
static int rm_rf_fd_contents(int dir_fd) {
    int dup_fd = fcntl(dir_fd, F_DUPFD_CLOEXEC, 0);
    if (dup_fd < 0) return -1;
    DIR *dir = fdopendir(dup_fd);
    if (!dir) {
        close(dup_fd);
        return -1;
    }
    int rc = 0;
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        struct stat st;
        if (fstatat(dir_fd, ent->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0) {
            if (errno != ENOENT) rc = -1;
            continue;
        }
        if (S_ISDIR(st.st_mode)) {
            int sub_fd = openat(dir_fd, ent->d_name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
            if (sub_fd >= 0) {
                if (rm_rf_fd_contents(sub_fd) != 0) rc = -1;
                close(sub_fd);
            } else if (errno != ENOENT) {
                rc = -1;
            }
            if (unlinkat(dir_fd, ent->d_name, AT_REMOVEDIR) != 0 && errno != ENOENT) {
                rc = -1;
            }
        } else {
            if (unlinkat(dir_fd, ent->d_name, 0) != 0 && errno != ENOENT) {
                rc = -1;
            }
        }
    }
    closedir(dir);
    return rc;
}

static int rm_rf_at_nofollow(int parent_fd, const char *name) {
    if (parent_fd < 0 || !is_valid_single_component(name)) return -1;
    struct stat st;
    if (fstatat(parent_fd, name, &st, AT_SYMLINK_NOFOLLOW) != 0) {
        return errno == ENOENT ? 0 : -1;
    }
    if (!S_ISDIR(st.st_mode)) {
        return (unlinkat(parent_fd, name, 0) == 0 || errno == ENOENT) ? 0 : -1;
    }
    int child_fd = openat(parent_fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (child_fd < 0) {
        return errno == ENOENT ? 0 : -1;
    }
    int rc = rm_rf_fd_contents(child_fd);
    close(child_fd);
    if (unlinkat(parent_fd, name, AT_REMOVEDIR) != 0 && errno != ENOENT) {
        return -1;
    }
    return rc;
}

/*
 * Walk and create every path component strictly via dirfd:
 * openat(..., O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC), and on ENOENT
 * create with mkdirat(cur_fd, comp, 0755) then re-open with O_NOFOLLOW | O_DIRECTORY.
 * Rejects any symlinked ancestor BEFORE creating any directory.
 */
static int mkdir_p_open_nofollow(const char *dir_path) {
    if (!dir_path || !dir_path[0]) return -1;
    int cur_fd = -1;
    const char *p = dir_path;
    if (*p == '/') {
        cur_fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (cur_fd < 0) return -1;
        while (*p == '/') p++;
    } else {
        cur_fd = open(".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (cur_fd < 0) return -1;
    }

    char comp[NAME_MAX + 1];
    while (*p) {
        const char *slash = strchr(p, '/');
        size_t len = slash ? (size_t)(slash - p) : strlen(p);
        if (len == 0) {
            p = slash + 1;
            continue;
        }
        if (len >= sizeof(comp)) {
            close(cur_fd);
            return -1;
        }
        memcpy(comp, p, len);
        comp[len] = '\0';
        if (strcmp(comp, ".") != 0) {
            int next_fd = openat(cur_fd, comp, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
            if (next_fd < 0) {
                if (errno == ENOENT && strcmp(comp, "..") != 0) {
                    if (mkdirat(cur_fd, comp, 0755) != 0 && errno != EEXIST) {
                        close(cur_fd);
                        return -1;
                    }
                    next_fd = openat(cur_fd, comp, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
                }
                if (next_fd < 0) {
                    close(cur_fd);
                    return -1;
                }
            }
            close(cur_fd);
            cur_fd = next_fd;
        }
        if (!slash) break;
        p = slash + 1;
        while (*p == '/') p++;
    }
    struct stat st;
    if (fstat(cur_fd, &st) != 0 || !S_ISDIR(st.st_mode)) {
        close(cur_fd);
        return -1;
    }
    return cur_fd;
}

MOONBIT_FFI_EXPORT
int32_t sc2_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    int parent_fd = -1;
    char base[NAME_MAX + 1];
    if (split_parent_nofollow(path, &parent_fd, base, sizeof(base)) != 0) {
        return -1;
    }
    int rc = rm_rf_at_nofollow(parent_fd, base);
    close(parent_fd);
    return rc == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t sc2_unlink(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;
    return unlink(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t sc2_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int fd = mkdir_p_open_nofollow(path);
    if (fd < 0) return -1;
    close(fd);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t sc2_mkdir_p_open_nofollow(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return mkdir_p_open_nofollow(path);
}

MOONBIT_FFI_EXPORT
int32_t sc2_getenv(
    const uint8_t *name_buf, int32_t name_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char name[256];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    const char *val = getenv(name);
    if (!val) return -1;
    int32_t rlen = (int32_t)strlen(val);
    if (rlen > out_cap) rlen = out_cap;
    if (rlen > 0) memcpy(out_buf, val, (size_t)rlen);
    return rlen;
}

MOONBIT_FFI_EXPORT
int32_t sc2_getuid(void) {
    return (int32_t)getuid();
}

static int is_executable_file(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    if (!S_ISREG(st.st_mode)) return 0;
    return access(path, X_OK) == 0;
}

MOONBIT_FFI_EXPORT
int32_t sc2_which(
    const uint8_t *exe_buf, int32_t exe_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char exe[256];
    copy_cstr(exe_buf, exe_len, exe, sizeof(exe));
    if (!exe[0]) return -1;

    char candidate[PATH_MAX];
    char resolved[PATH_MAX];

    if (strchr(exe, '/') != NULL) {
        if (is_executable_file(exe) && realpath(exe, resolved)) {
            int32_t rlen = (int32_t)strlen(resolved);
            if (rlen > out_cap) return -1;
            memcpy(out_buf, resolved, (size_t)rlen);
            return rlen;
        }
        return -1;
    }

    const char *path_env = getenv("PATH");
    if (path_env && path_env[0]) {
        const char *p = path_env;
        while (*p) {
            const char *colon = strchr(p, ':');
            size_t dlen = colon ? (size_t)(colon - p) : strlen(p);
            if (dlen > 0 && dlen + strlen(exe) + 2 < sizeof(candidate)) {
                memcpy(candidate, p, dlen);
                candidate[dlen] = '/';
                strcpy(candidate + dlen + 1, exe);
                if (is_executable_file(candidate) && realpath(candidate, resolved)) {
                    int32_t rlen = (int32_t)strlen(resolved);
                    if (rlen > out_cap) return -1;
                    memcpy(out_buf, resolved, (size_t)rlen);
                    return rlen;
                }
            }
            if (!colon) break;
            p = colon + 1;
        }
    }
    return -1;
}

static int is_valid_single_component(const char *name) {
    if (!name || !name[0]) return 0;
    if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) return 0;
    if (strchr(name, '/') != NULL) return 0;
    return 1;
}

/*
 * Open a directory by walking EVERY path component with O_NOFOLLOW | O_DIRECTORY
 * via openat(), ensuring neither the target directory nor any intermediate segment
 * is a symbolic link (P0-6).
 */
static int open_dir_nofollow(const char *dir_path) {
    if (!dir_path || !dir_path[0]) return -1;
    int cur_fd = -1;
    const char *p = dir_path;
    if (*p == '/') {
        cur_fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (cur_fd < 0) return -1;
        while (*p == '/') p++;
    } else {
        cur_fd = open(".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (cur_fd < 0) return -1;
    }

    char comp[NAME_MAX + 1];
    while (*p) {
        const char *slash = strchr(p, '/');
        size_t len = slash ? (size_t)(slash - p) : strlen(p);
        if (len == 0) {
            p = slash + 1;
            continue;
        }
        if (len >= sizeof(comp)) {
            close(cur_fd);
            return -1;
        }
        memcpy(comp, p, len);
        comp[len] = '\0';
        if (strcmp(comp, ".") != 0) {
            int next_fd = openat(cur_fd, comp, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
            close(cur_fd);
            if (next_fd < 0) return -1;
            cur_fd = next_fd;
        }
        if (!slash) break;
        p = slash + 1;
        while (*p == '/') p++;
    }
    struct stat st;
    if (fstat(cur_fd, &st) != 0 || !S_ISDIR(st.st_mode)) {
        close(cur_fd);
        return -1;
    }
    return cur_fd;
}

/*
 * Split `path` into a verified parent directory descriptor (via open_dir_nofollow)
 * and a validated single basename component (no '/', not '.', not '..').
 */
static int split_parent_nofollow(const char *path, int *out_dir_fd, char *out_base, size_t base_cap) {
    if (!path || !path[0] || !out_dir_fd || !out_base || base_cap < 2) return -1;
    char tmp[PATH_MAX];
    size_t plen = strlen(path);
    if (plen == 0 || plen >= sizeof(tmp)) return -1;
    memcpy(tmp, path, plen + 1);
    while (plen > 1 && tmp[plen - 1] == '/') {
        tmp[--plen] = '\0';
    }
    if (strcmp(tmp, "/") == 0) return -1;
    char *slash = strrchr(tmp, '/');
    const char *base = NULL;
    const char *parent = NULL;
    if (!slash) {
        parent = ".";
        base = tmp;
    } else if (slash == tmp) {
        parent = "/";
        base = slash + 1;
    } else {
        *slash = '\0';
        parent = tmp;
        base = slash + 1;
    }
    if (!is_valid_single_component(base)) return -1;
    if (strlen(base) >= base_cap) return -1;
    strcpy(out_base, base);
    int dfd = open_dir_nofollow(parent);
    if (dfd < 0) return -1;
    *out_dir_fd = dfd;
    return 0;
}

static int read_fd_all(int fd, uint8_t *out_buf, int32_t out_cap) {
    int32_t total = 0;
    while (total < out_cap) {
        ssize_t n = read(fd, out_buf + total, (size_t)(out_cap - total));
        if (n < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (n == 0) break;
        total += (int32_t)n;
    }
    return total;
}

static int write_at_atomic_nofollow(
    int dir_fd,
    const char *base,
    const uint8_t *data_buf,
    int32_t data_len,
    int32_t mode
) {
    if (dir_fd < 0 || !is_valid_single_component(base) || data_len < 0) return -1;
    struct stat st;
    if (fstatat(dir_fd, base, &st, AT_SYMLINK_NOFOLLOW) == 0) {
        if (S_ISLNK(st.st_mode) || S_ISDIR(st.st_mode)) {
            return -1;
        }
    }
    char tmp_name[NAME_MAX + 1];
    static unsigned long tmp_seq = 0;
    tmp_seq++;
    int n_tmp = snprintf(
        tmp_name, sizeof(tmp_name), ".%s.sc2tmp.%ld.%lu", base, (long)getpid(), tmp_seq
    );
    if (n_tmp < 0 || (size_t)n_tmp >= sizeof(tmp_name)) return -1;
    unlinkat(dir_fd, tmp_name, 0);
    int fd = openat(
        dir_fd,
        tmp_name,
        O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
        (mode_t)mode
    );
    if (fd < 0) return -1;
    int32_t written = 0;
    while (written < data_len) {
        ssize_t n = write(fd, data_buf + written, (size_t)(data_len - written));
        if (n < 0) {
            if (errno == EINTR) continue;
            close(fd);
            unlinkat(dir_fd, tmp_name, 0);
            return -1;
        }
        written += (int32_t)n;
    }
    if (fchmod(fd, (mode_t)mode) != 0) {
        close(fd);
        unlinkat(dir_fd, tmp_name, 0);
        return -1;
    }
    if (close(fd) != 0) {
        unlinkat(dir_fd, tmp_name, 0);
        return -1;
    }
    /* Re-verify target is not a symlink right before renameat */
    if (fstatat(dir_fd, base, &st, AT_SYMLINK_NOFOLLOW) == 0 && S_ISLNK(st.st_mode)) {
        unlinkat(dir_fd, tmp_name, 0);
        return -1;
    }
    if (renameat(dir_fd, tmp_name, dir_fd, base) != 0) {
        unlinkat(dir_fd, tmp_name, 0);
        return -1;
    }
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t sc2_is_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return 0;
    int dir_fd = -1;
    char base[NAME_MAX + 1];
    if (split_parent_nofollow(path, &dir_fd, base, sizeof(base)) != 0) return 0;
    struct stat st;
    int ok = (fstatat(dir_fd, base, &st, AT_SYMLINK_NOFOLLOW) == 0 && S_ISREG(st.st_mode)) ? 1 : 0;
    close(dir_fd);
    return ok;
}

MOONBIT_FFI_EXPORT
int64_t sc2_file_size(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;
    int dir_fd = -1;
    char base[NAME_MAX + 1];
    if (split_parent_nofollow(path, &dir_fd, base, sizeof(base)) != 0) return -1;
    struct stat st;
    int64_t res = -1;
    if (fstatat(dir_fd, base, &st, AT_SYMLINK_NOFOLLOW) == 0 && S_ISREG(st.st_mode)) {
        res = (int64_t)st.st_size;
    }
    close(dir_fd);
    return res;
}

MOONBIT_FFI_EXPORT
int32_t sc2_read_file(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || out_cap < 0) return -1;
    int dir_fd = -1;
    char base[NAME_MAX + 1];
    if (split_parent_nofollow(path, &dir_fd, base, sizeof(base)) != 0) return -1;
    int fd = openat(dir_fd, base, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    close(dir_fd);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        close(fd);
        return -1;
    }
    int32_t total = read_fd_all(fd, out_buf, out_cap);
    close(fd);
    return total;
}

MOONBIT_FFI_EXPORT
int32_t sc2_write_file(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len,
    int32_t mode
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || data_len < 0) return -1;
    int dir_fd = -1;
    char base[NAME_MAX + 1];
    if (split_parent_nofollow(path, &dir_fd, base, sizeof(base)) != 0) return -1;
    int rc = write_at_atomic_nofollow(dir_fd, base, data_buf, data_len, mode);
    close(dir_fd);
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t sc2_open_dir_nofollow(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;
    return open_dir_nofollow(path);
}

MOONBIT_FFI_EXPORT
int32_t sc2_close_fd(int32_t fd) {
    if (fd < 0) return -1;
    return close(fd) == 0 ? 0 : -1;
}

/*
 * Returns >= 0 byte size for regular file, -2 if entry is a symlink, -1 if missing/non-regular.
 */
MOONBIT_FFI_EXPORT
int64_t sc2_stat_at_nofollow(int32_t dir_fd, const uint8_t *name_buf, int32_t name_len) {
    char name[NAME_MAX + 1];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    if (dir_fd < 0 || !is_valid_single_component(name)) return -1;
    struct stat st;
    if (fstatat(dir_fd, name, &st, AT_SYMLINK_NOFOLLOW) != 0) return -1;
    if (S_ISLNK(st.st_mode)) return -2;
    if (!S_ISREG(st.st_mode)) return -1;
    return (int64_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t sc2_read_at_nofollow(
    int32_t dir_fd,
    const uint8_t *name_buf, int32_t name_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char name[NAME_MAX + 1];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    if (dir_fd < 0 || !is_valid_single_component(name) || out_cap < 0) return -1;
    int fd = openat(dir_fd, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        close(fd);
        return -1;
    }
    int32_t total = read_fd_all(fd, out_buf, out_cap);
    close(fd);
    return total;
}

MOONBIT_FFI_EXPORT
int32_t sc2_write_at_nofollow(
    int32_t dir_fd,
    const uint8_t *name_buf, int32_t name_len,
    const uint8_t *data_buf, int32_t data_len,
    int32_t mode
) {
    char name[NAME_MAX + 1];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    return write_at_atomic_nofollow(dir_fd, name, data_buf, data_len, mode);
}

/*
 * Create a versioned sibling staging directory next to `target_dir` inside the verified
 * non-symlink parent directory (P0-6, P0-7). Writes full path of staging dir into out_buf.
 */
MOONBIT_FFI_EXPORT
int32_t sc2_mkstage_sibling(
    const uint8_t *target_buf, int32_t target_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char target[PATH_MAX];
    copy_cstr(target_buf, target_len, target, sizeof(target));
    if (!target[0]) return -1;
    int parent_fd = -1;
    char base[NAME_MAX + 1];
    if (split_parent_nofollow(target, &parent_fd, base, sizeof(base)) != 0) return -1;

    /* Reject if target itself already exists as a symlink or non-directory */
    struct stat tst;
    if (fstatat(parent_fd, base, &tst, AT_SYMLINK_NOFOLLOW) == 0) {
        if (S_ISLNK(tst.st_mode) || !S_ISDIR(tst.st_mode)) {
            close(parent_fd);
            return -1;
        }
    }

    /* Extract parent path string for returning full sibling staging path */
    char clean_target[PATH_MAX];
    size_t plen = strlen(target);
    memcpy(clean_target, target, plen + 1);
    while (plen > 1 && clean_target[plen - 1] == '/') clean_target[--plen] = '\0';
    char *slash = strrchr(clean_target, '/');
    char parent_str[PATH_MAX];
    if (!slash) {
        strcpy(parent_str, ".");
    } else if (slash == clean_target) {
        strcpy(parent_str, "/");
    } else {
        size_t dlen = (size_t)(slash - clean_target);
        memcpy(parent_str, clean_target, dlen);
        parent_str[dlen] = '\0';
    }

    static unsigned long stage_seq = 0;
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    char stage_name[NAME_MAX + 1];
    int created = 0;
    for (int attempt = 0; attempt < 64; attempt++) {
        stage_seq++;
        int n = snprintf(
            stage_name,
            sizeof(stage_name),
            ".%s.stage.%ld.%lu.%ld",
            base,
            (long)getpid(),
            stage_seq,
            (long)(ts.tv_nsec & 0xfffff)
        );
        if (n <= 0 || (size_t)n >= sizeof(stage_name)) break;
        if (mkdirat(parent_fd, stage_name, 0755) == 0) {
            created = 1;
            break;
        }
        if (errno != EEXIST) break;
    }
    close(parent_fd);
    if (!created) return -1;

    char full_stage[PATH_MAX];
    int fn = (strcmp(parent_str, "/") == 0)
        ? snprintf(full_stage, sizeof(full_stage), "/%s", stage_name)
        : snprintf(full_stage, sizeof(full_stage), "%s/%s", parent_str, stage_name);
    if (fn <= 0 || (size_t)fn >= sizeof(full_stage) || fn > out_cap) return -1;
    memcpy(out_buf, full_stage, (size_t)fn);
    return (int32_t)fn;
}

static int clone_tree_preserving_nofollow(int src_fd, int dst_fd, int skip_root_bank_files) {
    int dup_fd = dup(src_fd);
    if (dup_fd < 0) return -1;
    DIR *dir = fdopendir(dup_fd);
    if (!dir) {
        close(dup_fd);
        return -1;
    }
    struct dirent *ent;
    int rc = 0;
    while ((ent = readdir(dir)) != NULL) {
        const char *name = ent->d_name;
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;
        struct stat st;
        if (fstatat(src_fd, name, &st, AT_SYMLINK_NOFOLLOW) != 0) {
            rc = -1;
            break;
        }
        if (S_ISLNK(st.st_mode)) {
            /* Refuse preserving/following symlinks inside audio bank directory */
            rc = -1;
            break;
        }
        if (S_ISDIR(st.st_mode)) {
            if (mkdirat(dst_fd, name, st.st_mode & 0777) != 0 && errno != EEXIST) {
                rc = -1;
                break;
            }
            int sub_src = openat(src_fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
            int sub_dst = openat(dst_fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
            if (sub_src < 0 || sub_dst < 0) {
                if (sub_src >= 0) close(sub_src);
                if (sub_dst >= 0) close(sub_dst);
                rc = -1;
                break;
            }
            int sub_rc = clone_tree_preserving_nofollow(sub_src, sub_dst, 0);
            close(sub_src);
            close(sub_dst);
            if (sub_rc != 0) {
                rc = -1;
                break;
            }
        } else if (S_ISREG(st.st_mode)) {
            if (skip_root_bank_files && strcmp(name, "manifest.json") == 0) {
                continue;
            }
            /* Only link if not already populated in dst_fd */
            struct stat dst_st;
            if (fstatat(dst_fd, name, &dst_st, AT_SYMLINK_NOFOLLOW) == 0) {
                continue;
            }
            if (linkat(src_fd, name, dst_fd, name, 0) != 0) {
                /* Fallback to safe byte copy if cross-device or hardlinks unsupported */
                int rfd = openat(src_fd, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
                if (rfd < 0) { rc = -1; break; }
                int wfd = openat(dst_fd, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, st.st_mode & 0777);
                if (wfd < 0) { close(rfd); rc = -1; break; }
                uint8_t copybuf[16384];
                ssize_t nr;
                while ((nr = read(rfd, copybuf, sizeof(copybuf))) > 0) {
                    ssize_t off = 0;
                    while (off < nr) {
                        ssize_t nw = write(wfd, copybuf + off, (size_t)(nr - off));
                        if (nw < 0) {
                            if (errno == EINTR) continue;
                            rc = -1;
                            break;
                        }
                        off += nw;
                    }
                    if (rc != 0) break;
                }
                if (nr < 0) rc = -1;
                close(rfd);
                if (close(wfd) != 0) rc = -1;
                if (rc != 0) break;
            }
        }
    }
    closedir(dir);
    return rc;
}

/*
 * Preserve non-replaced sibling assets (subdirectories like `ost/`, `art/`, `album.json`,
 * and untouched cached files) from `src_dir` into `stage_dir` using O_NOFOLLOW (P0-6, P0-7).
 */
MOONBIT_FFI_EXPORT
int32_t sc2_preserve_bank_siblings(
    const uint8_t *src_buf, int32_t src_len,
    const uint8_t *stage_buf, int32_t stage_len
) {
    char src_dir[PATH_MAX];
    char stage_dir[PATH_MAX];
    copy_cstr(src_buf, src_len, src_dir, sizeof(src_dir));
    copy_cstr(stage_buf, stage_len, stage_dir, sizeof(stage_dir));
    int sfd = open_dir_nofollow(src_dir);
    if (sfd < 0) return -1;
    int dfd = open_dir_nofollow(stage_dir);
    if (dfd < 0) {
        close(sfd);
        return -1;
    }
    int rc = clone_tree_preserving_nofollow(sfd, dfd, 1);
    close(sfd);
    close(dfd);
    return rc == 0 ? 0 : -1;
}

/*
 * Atomically publish `stage_dir` into `target_dir` using Linux renameat2(RENAME_EXCHANGE)
 * anchored to the verified non-symlink parent directory descriptor (P0-6, P0-7).
 * After a successful exchange, `stage_dir` holds the previous bank directory and is removed.
 */
MOONBIT_FFI_EXPORT
int32_t sc2_atomic_swap_dir(
    const uint8_t *stage_buf, int32_t stage_len,
    const uint8_t *target_buf, int32_t target_len
) {
    char stage_dir[PATH_MAX];
    char target_dir[PATH_MAX];
    copy_cstr(stage_buf, stage_len, stage_dir, sizeof(stage_dir));
    copy_cstr(target_buf, target_len, target_dir, sizeof(target_dir));
    if (!stage_dir[0] || !target_dir[0]) return -1;

    int p_stage_fd = -1;
    int p_target_fd = -1;
    char stage_base[NAME_MAX + 1];
    char target_base[NAME_MAX + 1];
    if (split_parent_nofollow(stage_dir, &p_stage_fd, stage_base, sizeof(stage_base)) != 0) {
        return -1;
    }
    if (split_parent_nofollow(target_dir, &p_target_fd, target_base, sizeof(target_base)) != 0) {
        close(p_stage_fd);
        return -1;
    }
    struct stat pst1, pst2;
    if (fstat(p_stage_fd, &pst1) != 0 || fstat(p_target_fd, &pst2) != 0 ||
        pst1.st_dev != pst2.st_dev || pst1.st_ino != pst2.st_ino) {
        close(p_stage_fd);
        close(p_target_fd);
        return -1;
    }
    close(p_stage_fd);

    struct stat sst;
    if (fstatat(p_target_fd, stage_base, &sst, AT_SYMLINK_NOFOLLOW) != 0 ||
        !S_ISDIR(sst.st_mode)) {
        close(p_target_fd);
        return -1;
    }
    struct stat tst;
    int target_exists = (fstatat(p_target_fd, target_base, &tst, AT_SYMLINK_NOFOLLOW) == 0);
    if (target_exists && (S_ISLNK(tst.st_mode) || !S_ISDIR(tst.st_mode))) {
        close(p_target_fd);
        return -1;
    }

    int rc = -1;
    if (!target_exists) {
        rc = renameat(p_target_fd, stage_base, p_target_fd, target_base);
    } else {
        /* Pin old target dirfd BEFORE RENAME_EXCHANGE so post-swap cleanup never re-resolves by path. */
        int old_target_fd = openat(p_target_fd, target_base, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (old_target_fd < 0) {
            close(p_target_fd);
            return -1;
        }
        struct stat old_st;
        if (fstat(old_target_fd, &old_st) != 0 || !S_ISDIR(old_st.st_mode)) {
            close(old_target_fd);
            close(p_target_fd);
            return -1;
        }
        rc = (int)syscall(SYS_renameat2, p_target_fd, stage_base, p_target_fd, target_base, (unsigned int)RENAME_EXCHANGE);
        if (rc == 0) {
            /* Clean up old bank directory via pre-acquired dirfd + unlinkat(p_target_fd, stage_base, AT_REMOVEDIR). */
            rm_rf_fd_contents(old_target_fd);
            close(old_target_fd);
            unlinkat(p_target_fd, stage_base, AT_REMOVEDIR);
        } else {
            close(old_target_fd);
        }
    }
    close(p_target_fd);
    return rc == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t sc2_symlink(
    const uint8_t *target_buf, int32_t target_len,
    const uint8_t *link_buf, int32_t link_len
) {
    char target[PATH_MAX];
    char linkpath[PATH_MAX];
    copy_cstr(target_buf, target_len, target, sizeof(target));
    copy_cstr(link_buf, link_len, linkpath, sizeof(linkpath));
    if (!target[0] || !linkpath[0]) return -1;
    return symlink(target, linkpath) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t sc2_sleep_ms(int32_t ms) {
    if (ms <= 0) return 0;
    struct timespec req;
    req.tv_sec = ms / 1000;
    req.tv_nsec = (long)(ms % 1000) * 1000000L;
    while (nanosleep(&req, &req) != 0) {
        if (errno != EINTR) return -1;
    }
    return 0;
}

MOONBIT_FFI_EXPORT
int64_t sc2_monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
    return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000L);
}
