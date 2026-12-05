/*
 * Portable POSIX process and path helper stub for native MARS 1.0 CLI.
 * Uses fork/execvp with real file descriptors (never a shell), preventing
 * command injection and Node.js pipe truncation on large JSON outputs.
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
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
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

static void ensure_toolchain_path(void) {
    const char *home = getenv("HOME");
    if (!home || !home[0]) return;
    char elan_bin[PATH_MAX];
    int n = snprintf(elan_bin, sizeof(elan_bin), "%s/.elan/bin", home);
    if (n <= 0 || (size_t)n >= sizeof(elan_bin)) return;
    struct stat st;
    if (stat(elan_bin, &st) != 0 || !S_ISDIR(st.st_mode)) return;
    const char *cur = getenv("PATH");
    if (cur && strstr(cur, elan_bin) != NULL) return;
    size_t need = strlen(elan_bin) + (cur ? strlen(cur) + 2 : 1);
    char *joined = (char *)malloc(need);
    if (!joined) return;
    if (cur && cur[0]) {
        snprintf(joined, need, "%s:%s", elan_bin, cur);
    } else {
        snprintf(joined, need, "%s", elan_bin);
    }
    setenv("PATH", joined, 1);
    free(joined);
}

MOONBIT_FFI_EXPORT
int32_t mars_proc_run(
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
        ensure_toolchain_path();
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
int32_t mars_proc_mkdtemp(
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
int32_t mars_proc_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t mars_proc_realpath(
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
int32_t mars_proc_getenv(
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

MOONBIT_FFI_EXPORT
int32_t mars_proc_which(
    const uint8_t *exe_buf, int32_t exe_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char exe[256];
    copy_cstr(exe_buf, exe_len, exe, sizeof(exe));
    if (!exe[0]) return -1;

    char candidate[PATH_MAX];
    char resolved[PATH_MAX];

    if (strchr(exe, '/') != NULL) {
        if (access(exe, X_OK) == 0 && realpath(exe, resolved)) {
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
                if (access(candidate, X_OK) == 0 && realpath(candidate, resolved)) {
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

    const char *home = getenv("HOME");
    if (home && home[0]) {
        int n = snprintf(candidate, sizeof(candidate), "%s/.elan/bin/%s", home, exe);
        if (n > 0 && (size_t)n < sizeof(candidate) && access(candidate, X_OK) == 0 &&
            realpath(candidate, resolved)) {
            int32_t rlen = (int32_t)strlen(resolved);
            if (rlen > out_cap) return -1;
            memcpy(out_buf, resolved, (size_t)rlen);
            return rlen;
        }
    }
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t mars_proc_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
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
void mars_flush_stdout(void) {
    fflush(stdout);
}
