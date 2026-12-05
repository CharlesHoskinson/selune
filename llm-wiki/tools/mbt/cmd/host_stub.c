/*
 * Portable POSIX host helper stub for native MoonBit llm-wiki & SIM CLI.
 * Uses direct fork/execvp (never a shell), realpath, access/stat, localtime_r,
 * and stderr writing. Zero external library dependencies.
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

MOONBIT_FFI_EXPORT
int32_t wiki_proc_run(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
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

    pid_t pid = fork();
    if (pid < 0) {
        free(argv_copy);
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
        execvp(argv[0], argv);
        _exit(127);
    }

    free(argv_copy);

    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t wiki_realpath(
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
int32_t wiki_is_executable(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return 0;
    struct stat st;
    if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) return 0;
    return access(path, X_OK) == 0 ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t wiki_which(
    const uint8_t *exe_buf, int32_t exe_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char exe[PATH_MAX];
    copy_cstr(exe_buf, exe_len, exe, sizeof(exe));
    if (!exe[0]) return -1;

    char candidate[PATH_MAX];

    if (strchr(exe, '/') != NULL) {
        struct stat st;
        if (stat(exe, &st) == 0 && S_ISREG(st.st_mode) && access(exe, X_OK) == 0) {
            int32_t rlen = (int32_t)strlen(exe);
            if (rlen > out_cap) return -1;
            memcpy(out_buf, exe, (size_t)rlen);
            return rlen;
        }
        return -1;
    }

    const char *path_env = getenv("PATH");
    if (!path_env || !path_env[0]) return -1;

    const char *p = path_env;
    while (*p) {
        const char *colon = strchr(p, ':');
        size_t dlen = colon ? (size_t)(colon - p) : strlen(p);
        if (dlen > 0 && dlen + strlen(exe) + 2 < sizeof(candidate)) {
            memcpy(candidate, p, dlen);
            candidate[dlen] = '/';
            strcpy(candidate + dlen + 1, exe);
            struct stat st;
            if (stat(candidate, &st) == 0 && S_ISREG(st.st_mode) && access(candidate, X_OK) == 0) {
                int32_t rlen = (int32_t)strlen(candidate);
                if (rlen > out_cap) return -1;
                memcpy(out_buf, candidate, (size_t)rlen);
                return rlen;
            }
        }
        if (!colon) break;
        p = colon + 1;
    }
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t wiki_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;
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
int32_t wiki_mkdtemp(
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
int32_t wiki_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t wiki_now_utc(uint8_t *out_buf, int32_t out_cap) {
    struct timespec ts;
    time_t secs;
    long nsec = 0;
    if (clock_gettime(CLOCK_REALTIME, &ts) == 0) {
        secs = ts.tv_sec;
        nsec = ts.tv_nsec;
        if (nsec < 0 || nsec >= 1000000000L) nsec = 0;
    } else {
        secs = time(NULL);
    }
    struct tm ut;
    if (!gmtime_r(&secs, &ut)) return -1;
    char buf[48];
    int n;
    if (nsec > 0) {
        char frac[16];
        int flen = snprintf(frac, sizeof(frac), "%09ld", nsec);
        while (flen > 0 && frac[flen - 1] == '0') flen--;
        frac[flen] = '\0';
        n = snprintf(
            buf, sizeof(buf), "%04d-%02d-%02dT%02d:%02d:%02d.%sZ",
            ut.tm_year + 1900, ut.tm_mon + 1, ut.tm_mday,
            ut.tm_hour, ut.tm_min, ut.tm_sec, frac
        );
    } else {
        n = snprintf(
            buf, sizeof(buf), "%04d-%02d-%02dT%02d:%02d:%02dZ",
            ut.tm_year + 1900, ut.tm_mon + 1, ut.tm_mday,
            ut.tm_hour, ut.tm_min, ut.tm_sec
        );
    }
    if (n <= 0 || n > out_cap) return -1;
    memcpy(out_buf, buf, (size_t)n);
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t wiki_eprintln(const uint8_t *msg_buf, int32_t msg_len) {
    if (msg_len > 0) {
        (void)fwrite(msg_buf, 1, (size_t)msg_len, stderr);
    }
    (void)fputc('\n', stderr);
    (void)fflush(stderr);
    return 0;
}
