/*
 * Portable POSIX process (with process-group timeout), bwrap support,
 * urandom ephemeral keygen, copytree, and temp-dir stub for hoskinson/agentic_policy CLI.
 * Never invokes a shell.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static void copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

static int64_t monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
    return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000);
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_run_timeout(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    const uint8_t *out_buf, int32_t out_len,
    const uint8_t *err_buf, int32_t err_len,
    int32_t timeout_s
) {
    if (argv_len <= 0) return -1;

    char *argv_copy = (char *)malloc((size_t)argv_len + 2);
    if (!argv_copy) return -1;
    memcpy(argv_copy, argv_buf, (size_t)argv_len);
    argv_copy[argv_len] = '\0';
    argv_copy[argv_len + 1] = '\0';

    char *argv[512];
    int argc = 0;
    int32_t pos = 0;
    while (pos < argv_len && argc < 511) {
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

    pid_t pid = fork();
    if (pid < 0) {
        free(argv_copy);
        return -1;
    }

    if (pid == 0) {
        setsid();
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
        setenv("LC_ALL", "C", 1);
        setenv("TZ", "UTC", 1);
        execvp(argv[0], argv);
        _exit(127);
    }

    free(argv_copy);

    int status = 0;
    if (timeout_s <= 0) {
        while (waitpid(pid, &status, 0) < 0) {
            if (errno != EINTR) return -1;
        }
    } else {
        int64_t deadline = monotonic_ms() + (int64_t)timeout_s * 1000;
        for (;;) {
            pid_t w = waitpid(pid, &status, WNOHANG);
            if (w == pid) break;
            if (w < 0) {
                if (errno == EINTR) continue;
                return -1;
            }
            if (monotonic_ms() >= deadline) {
                kill(-pid, SIGKILL);
                kill(pid, SIGKILL);
                while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
                return -124;
            }
            struct timespec sl = { 0, 10000000L }; /* 10ms */
            nanosleep(&sl, NULL);
        }
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_mkdtemp(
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

static int rm_rf_impl(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return 0;
    if (!S_ISDIR(st.st_mode)) {
        return unlink(path);
    }
    DIR *dir = opendir(path);
    if (!dir) return -1;
    struct dirent *ent;
    char child[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
        if (n > 0 && (size_t)n < sizeof(child)) {
            rm_rf_impl(child);
        }
    }
    closedir(dir);
    return rmdir(path);
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_realpath(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    char resolved[PATH_MAX];
    if (!realpath(path, resolved)) return -1;
    int32_t rlen = (int32_t)strlen(resolved);
    if (rlen > out_cap) return -1;
    memcpy(out_buf, resolved, (size_t)rlen);
    return rlen;
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_getenv(
    const uint8_t *name_buf, int32_t name_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char name[256];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    const char *val = getenv(name);
    if (!val) return -1;
    int32_t rlen = (int32_t)strlen(val);
    if (rlen > out_cap) rlen = out_cap;
    memcpy(out_buf, val, (size_t)rlen);
    return rlen;
}

static int mkdir_p_impl(const char *in_path) {
    char path[PATH_MAX];
    size_t len = strlen(in_path);
    if (len == 0 || len >= sizeof(path)) return -1;
    memcpy(path, in_path, len + 1);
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
int32_t policy_proc_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return mkdir_p_impl(path);
}

static int copy_file_impl(const char *src, const char *dst, mode_t mode) {
    int in_fd = open(src, O_RDONLY);
    if (in_fd < 0) return -1;
    int out_fd = open(dst, O_WRONLY | O_CREAT | O_TRUNC, mode & 0777);
    if (out_fd < 0) {
        close(in_fd);
        return -1;
    }
    char buf[16384];
    ssize_t r;
    while ((r = read(in_fd, buf, sizeof(buf))) > 0) {
        ssize_t off = 0;
        while (off < r) {
            ssize_t w = write(out_fd, buf + off, (size_t)(r - off));
            if (w <= 0) {
                close(in_fd);
                close(out_fd);
                return -1;
            }
            off += w;
        }
    }
    close(in_fd);
    close(out_fd);
    return r < 0 ? -1 : 0;
}

static int copy_tree_impl(const char *src, const char *dst) {
    if (mkdir_p_impl(dst) != 0) return -1;
    DIR *dir = opendir(src);
    if (!dir) return -1;
    struct dirent *ent;
    char s_child[PATH_MAX];
    char d_child[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        if (strcmp(ent->d_name, "_build") == 0 ||
            strcmp(ent->d_name, "target") == 0 ||
            strcmp(ent->d_name, ".git") == 0) continue;
        if (snprintf(s_child, sizeof(s_child), "%s/%s", src, ent->d_name) >= (int)sizeof(s_child)) continue;
        if (snprintf(d_child, sizeof(d_child), "%s/%s", dst, ent->d_name) >= (int)sizeof(d_child)) continue;
        struct stat st;
        if (lstat(s_child, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            if (copy_tree_impl(s_child, d_child) != 0) {
                closedir(dir);
                return -1;
            }
        } else if (S_ISREG(st.st_mode)) {
            if (copy_file_impl(s_child, d_child, st.st_mode) != 0) {
                closedir(dir);
                return -1;
            }
        }
    }
    closedir(dir);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_copy_tree(
    const uint8_t *src_buf, int32_t src_len,
    const uint8_t *dst_buf, int32_t dst_len
) {
    char src[PATH_MAX];
    char dst[PATH_MAX];
    copy_cstr(src_buf, src_len, src, sizeof(src));
    copy_cstr(dst_buf, dst_len, dst, sizeof(dst));
    return copy_tree_impl(src, dst);
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_is_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISREG(st.st_mode) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_is_dir(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISDIR(st.st_mode) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t policy_proc_rand_hex(uint8_t *out_buf, int32_t out_cap) {
    static const char hex[] = "0123456789abcdef";
    uint8_t raw[32];
    if (out_cap < 64) return -1;
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd < 0) return -1;
    ssize_t got = 0;
    while (got < 32) {
        ssize_t r = read(fd, raw + got, (size_t)(32 - got));
        if (r <= 0) {
            close(fd);
            return -1;
        }
        got += r;
    }
    close(fd);
    for (int i = 0; i < 32; i++) {
        out_buf[i * 2] = (uint8_t)hex[(raw[i] >> 4) & 0x0f];
        out_buf[i * 2 + 1] = (uint8_t)hex[raw[i] & 0x0f];
    }
    return 64;
}
