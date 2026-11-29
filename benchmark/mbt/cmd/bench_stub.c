/*
 * Portable POSIX process, filesystem, timing, and SQLite3 C stub for the
 * pure-MoonBit Selune Sec 19/20 benchmark and 5-stage LedgerFlow E2E verifier.
 *
 * Security guarantees:
 * - Zero shell invocation (`fork` + `execvp` directly).
 * - Dedicated child process group (`setpgid(0, 0)`) with SIGTERM -> SIGKILL
 *   reaping on timeout so grandchildren can never leak.
 * - Private `mkdtemp` child allocation; `rm_rf` refuses empty paths or `/`.
 * - Parameterized SQLite3 prepared statements (zero SQL string interpolation).
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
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
int64_t bench_monotonic_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}

MOONBIT_FFI_EXPORT
int64_t bench_process_cpu_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}

static int64_t children_cpu_ns(void) {
    struct rusage ru;
    if (getrusage(RUSAGE_CHILDREN, &ru) != 0) return 0;
    int64_t u = (int64_t)ru.ru_utime.tv_sec * 1000000000LL + (int64_t)ru.ru_utime.tv_usec * 1000LL;
    int64_t s = (int64_t)ru.ru_stime.tv_sec * 1000000000LL + (int64_t)ru.ru_stime.tv_usec * 1000LL;
    return u + s;
}

static void kill_pgroup(pid_t pid, int *status_out, int *reaped_out) {
    kill(-pid, SIGTERM);
    kill(pid, SIGTERM);
    for (int i = 0; i < 4; i++) {
        pid_t wp = waitpid(pid, status_out, WNOHANG);
        if (wp == pid) {
            *reaped_out = 1;
            kill(-pid, SIGKILL);
            return;
        }
        struct timespec grace = {0, 5000000L};
        nanosleep(&grace, NULL);
    }
    kill(-pid, SIGKILL);
    kill(pid, SIGKILL);
}

/*
 * Safe synchronous POSIX execvp with optional stdin, timeout, stdout/stderr capture,
 * and exact wall_ns + RUSAGE_CHILDREN cpu_ns timing.
 *
 * out_meta[6]: [exit_code, timed_out(0/1), stdout_len, stderr_len, wall_ns, child_cpu_ns]
 */
MOONBIT_FFI_EXPORT
int32_t bench_exec(
    const uint8_t *argv_blob, int32_t argv_len, int32_t argc,
    const uint8_t *cwd_blob, int32_t cwd_len,
    const uint8_t *env_blob, int32_t env_len, int32_t envc,
    const uint8_t *stdin_blob, int32_t stdin_len,
    int64_t timeout_ms,
    uint8_t *stdout_buf, int32_t stdout_cap,
    uint8_t *stderr_buf, int32_t stderr_cap,
    int64_t *out_meta
) {
    for (int i = 0; i < 6; i++) out_meta[i] = 0;
    out_meta[0] = -1;
    if (argc <= 0 || argv_len <= 0) return -1;

    char *argv_copy = (char *)malloc((size_t)argv_len + 2);
    if (!argv_copy) return -2;
    memcpy(argv_copy, argv_blob, (size_t)argv_len);
    argv_copy[argv_len] = '\0';
    argv_copy[argv_len + 1] = '\0';

    char **argv = (char **)calloc((size_t)argc + 1, sizeof(char *));
    if (!argv) {
        free(argv_copy);
        return -2;
    }
    int32_t pos = 0;
    for (int32_t i = 0; i < argc; i++) {
        if (pos >= argv_len) {
            free(argv);
            free(argv_copy);
            return -3;
        }
        argv[i] = argv_copy + pos;
        while (pos < argv_len && argv_copy[pos] != '\0') pos++;
        pos++;
    }
    argv[argc] = NULL;

    char cwd[PATH_MAX];
    copy_cstr(cwd_blob, cwd_len, cwd, sizeof(cwd));

    char *env_copy = NULL;
    if (envc > 0 && env_len > 0) {
        env_copy = (char *)malloc((size_t)env_len + 2);
        if (!env_copy) {
            free(argv);
            free(argv_copy);
            return -2;
        }
        memcpy(env_copy, env_blob, (size_t)env_len);
        env_copy[env_len] = '\0';
        env_copy[env_len + 1] = '\0';
    }

    int in_pipe[2] = {-1, -1};
    int out_pipe[2] = {-1, -1};
    int err_pipe[2] = {-1, -1};
    if (pipe(out_pipe) != 0) {
        free(argv); free(argv_copy); free(env_copy);
        return -4;
    }
    if (pipe(err_pipe) != 0) {
        close(out_pipe[0]); close(out_pipe[1]);
        free(argv); free(argv_copy); free(env_copy);
        return -5;
    }
    if (stdin_len > 0 && pipe(in_pipe) != 0) {
        close(out_pipe[0]); close(out_pipe[1]);
        close(err_pipe[0]); close(err_pipe[1]);
        free(argv); free(argv_copy); free(env_copy);
        return -6;
    }

    int64_t cpu0 = children_cpu_ns();
    int64_t t0 = bench_monotonic_ns();
    pid_t pid = fork();
    if (pid < 0) {
        if (in_pipe[0] >= 0) { close(in_pipe[0]); close(in_pipe[1]); }
        close(out_pipe[0]); close(out_pipe[1]);
        close(err_pipe[0]); close(err_pipe[1]);
        free(argv); free(argv_copy); free(env_copy);
        return -7;
    }

    if (pid == 0) {
        setpgid(0, 0);
        if (in_pipe[0] >= 0) {
            dup2(in_pipe[0], STDIN_FILENO);
            close(in_pipe[0]);
            close(in_pipe[1]);
        } else {
            int devnull = open("/dev/null", O_RDONLY);
            if (devnull >= 0) {
                dup2(devnull, STDIN_FILENO);
                if (devnull > 2) close(devnull);
            }
        }
        dup2(out_pipe[1], STDOUT_FILENO);
        dup2(err_pipe[1], STDERR_FILENO);
        close(out_pipe[0]); close(out_pipe[1]);
        close(err_pipe[0]); close(err_pipe[1]);

        if (cwd[0] && chdir(cwd) != 0) _exit(126);

        if (env_copy && envc > 0) {
            int32_t epos = 0;
            for (int32_t i = 0; i < envc && epos < env_len; i++) {
                char *entry = env_copy + epos;
                int32_t next_epos = epos;
                while (next_epos < env_len && env_copy[next_epos] != '\0') next_epos++;
                next_epos++;
                char *eq = strchr(entry, '=');
                if (eq && eq > entry) {
                    *eq = '\0';
                    setenv(entry, eq + 1, 1);
                }
                epos = next_epos;
            }
        }
        execvp(argv[0], argv);
        _exit(127);
    }

    setpgid(pid, pid);
    close(out_pipe[1]);
    close(err_pipe[1]);
    if (in_pipe[0] >= 0) {
        close(in_pipe[0]);
        int32_t written = 0;
        while (written < stdin_len) {
            ssize_t w = write(in_pipe[1], stdin_blob + written, (size_t)(stdin_len - written));
            if (w > 0) written += (int32_t)w;
            else if (w < 0 && errno == EINTR) continue;
            else break;
        }
        close(in_pipe[1]);
    }

    fcntl(out_pipe[0], F_SETFL, O_NONBLOCK);
    fcntl(err_pipe[0], F_SETFL, O_NONBLOCK);

    int32_t out_n = 0;
    int32_t err_n = 0;
    int out_open = 1;
    int err_open = 1;
    int timed_out = 0;
    int status = 0;
    int reaped = 0;
    int64_t deadline_ns = timeout_ms > 0 ? (t0 + timeout_ms * 1000000LL) : 0;

    while (out_open || err_open) {
        struct pollfd pfds[2];
        nfds_t nfds = 0;
        int out_idx = -1, err_idx = -1;
        if (out_open) {
            out_idx = (int)nfds;
            pfds[nfds].fd = out_pipe[0];
            pfds[nfds].events = POLLIN | POLLHUP;
            nfds++;
        }
        if (err_open) {
            err_idx = (int)nfds;
            pfds[nfds].fd = err_pipe[0];
            pfds[nfds].events = POLLIN | POLLHUP;
            nfds++;
        }
        int poll_ms = 20;
        if (deadline_ns > 0) {
            int64_t rem_ms = (deadline_ns - bench_monotonic_ns()) / 1000000LL;
            if (rem_ms <= 0) {
                timed_out = 1;
                kill_pgroup(pid, &status, &reaped);
                break;
            }
            if (rem_ms < poll_ms) poll_ms = (int)rem_ms;
        }
        int pr = poll(pfds, nfds, poll_ms);
        if (pr < 0) {
            if (errno == EINTR) continue;
            break;
        }
        uint8_t sink[2048];
        if (out_idx >= 0 && (pfds[out_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
            for (;;) {
                ssize_t n = (out_n < stdout_cap)
                    ? read(out_pipe[0], stdout_buf + out_n, (size_t)(stdout_cap - out_n))
                    : read(out_pipe[0], sink, sizeof(sink));
                if (n > 0) {
                    if (out_n < stdout_cap) out_n += (int32_t)n;
                } else if (n == 0) {
                    out_open = 0;
                    break;
                } else {
                    if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                    out_open = 0;
                    break;
                }
            }
        }
        if (err_idx >= 0 && (pfds[err_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
            for (;;) {
                ssize_t n = (err_n < stderr_cap)
                    ? read(err_pipe[0], stderr_buf + err_n, (size_t)(stderr_cap - err_n))
                    : read(err_pipe[0], sink, sizeof(sink));
                if (n > 0) {
                    if (err_n < stderr_cap) err_n += (int32_t)n;
                } else if (n == 0) {
                    err_open = 0;
                    break;
                } else {
                    if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                    err_open = 0;
                    break;
                }
            }
        }
    }

    close(out_pipe[0]);
    close(err_pipe[0]);

    while (!reaped) {
        pid_t wp = waitpid(pid, &status, WNOHANG);
        if (wp == pid) { reaped = 1; break; }
        if (wp < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (!timed_out && deadline_ns > 0 && bench_monotonic_ns() >= deadline_ns) {
            timed_out = 1;
            kill_pgroup(pid, &status, &reaped);
            if (reaped) break;
        }
        if (timed_out) {
            while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
            reaped = 1;
            break;
        }
        struct timespec nap = {0, 3000000L};
        nanosleep(&nap, NULL);
    }
    if (timed_out) kill(-pid, SIGKILL);

    int64_t t1 = bench_monotonic_ns();
    int64_t cpu1 = children_cpu_ns();
    free(argv);
    free(argv_copy);
    free(env_copy);

    int exit_code = -1;
    if (timed_out) {
        exit_code = 124;
    } else if (WIFEXITED(status)) {
        exit_code = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        exit_code = 128 + WTERMSIG(status);
    }
    int64_t dcpu = cpu1 - cpu0;
    if (dcpu < 0) dcpu = 0;

    out_meta[0] = (int64_t)exit_code;
    out_meta[1] = (int64_t)timed_out;
    out_meta[2] = (int64_t)out_n;
    out_meta[3] = (int64_t)err_n;
    out_meta[4] = t1 - t0;
    out_meta[5] = dcpu;
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t bench_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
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
int32_t bench_mkdtemp_in(
    const uint8_t *parent_buf, int32_t parent_len,
    const uint8_t *prefix_buf, int32_t prefix_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char parent[PATH_MAX];
    char pref[256];
    copy_cstr(parent_buf, parent_len, parent, sizeof(parent));
    copy_cstr(prefix_buf, prefix_len, pref, sizeof(pref));
    if (!parent[0]) {
        const char *td = getenv("TMPDIR");
        if (!td || !td[0]) td = "/tmp";
        strncpy(parent, td, sizeof(parent) - 1);
        parent[sizeof(parent) - 1] = '\0';
    }
    bench_mkdir_p((const uint8_t *)parent, (int32_t)strlen(parent));
    char tmpl[PATH_MAX];
    int n = snprintf(tmpl, sizeof(tmpl), "%s/%sXXXXXX", parent, pref);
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
    if (!S_ISDIR(st.st_mode)) return unlink(path);
    DIR *dir = opendir(path);
    if (!dir) return -1;
    struct dirent *ent;
    char child[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
        if (n > 0 && (size_t)n < sizeof(child)) rm_rf_impl(child);
    }
    closedir(dir);
    return rmdir(path);
}

MOONBIT_FFI_EXPORT
int32_t bench_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int64_t bench_file_size(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return -1;
    return (int64_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t bench_is_dir(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    return (stat(path, &st) == 0 && S_ISDIR(st.st_mode)) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t bench_is_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    return (stat(path, &st) == 0 && S_ISREG(st.st_mode)) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t bench_chmod_exec(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return chmod(path, 0755) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t bench_list_dir(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    DIR *dir = opendir(path);
    if (!dir) return -1;
    int32_t pos = 0;
    struct dirent *ent;
    char child[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        size_t nlen = strlen(ent->d_name);
        int is_d = 0;
        int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
        if (n > 0 && (size_t)n < sizeof(child)) {
            struct stat st;
            if (lstat(child, &st) == 0 && S_ISDIR(st.st_mode)) is_d = 1;
        }
        int32_t need = (int32_t)nlen + (is_d ? 2 : 1);
        if (pos + need >= out_cap) break;
        memcpy(out_buf + pos, ent->d_name, nlen);
        pos += (int32_t)nlen;
        if (is_d) out_buf[pos++] = '/';
        out_buf[pos++] = '\n';
    }
    closedir(dir);
    return pos;
}

MOONBIT_FFI_EXPORT
int32_t bench_getenv(
    const uint8_t *name_buf, int32_t name_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char name[256];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    const char *v = getenv(name);
    if (!v) return -1;
    int32_t rlen = (int32_t)strlen(v);
    if (rlen > out_cap) rlen = out_cap;
    memcpy(out_buf, v, (size_t)rlen);
    return rlen;
}

MOONBIT_FFI_EXPORT
int32_t bench_realpath(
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
int32_t bench_getcwd(uint8_t *out_buf, int32_t out_cap) {
    char cwd[PATH_MAX];
    if (!getcwd(cwd, sizeof(cwd))) return -1;
    int32_t rlen = (int32_t)strlen(cwd);
    if (rlen > out_cap) return -1;
    memcpy(out_buf, cwd, (size_t)rlen);
    return rlen;
}

MOONBIT_FFI_EXPORT
int32_t bench_which(
    const uint8_t *exe_buf, int32_t exe_len,
    const uint8_t *path_buf, int32_t path_len,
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
    char path_str[PATH_MAX * 2];
    if (path_len > 0) {
        copy_cstr(path_buf, path_len, path_str, sizeof(path_str));
    } else {
        const char *pe = getenv("PATH");
        strncpy(path_str, pe ? pe : "", sizeof(path_str) - 1);
        path_str[sizeof(path_str) - 1] = '\0';
    }
    const char *p = path_str;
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
    return -1;
}

/* ============================================================================
 * In-Process libsqlite3 C FFI (Parameterized Prepared Statements)
 * ============================================================================ */

#define MAX_SQLITE_HANDLES 32
static sqlite3 *g_dbs[MAX_SQLITE_HANDLES];

MOONBIT_FFI_EXPORT
int32_t bench_sqlite_open(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int slot = -1;
    for (int i = 1; i < MAX_SQLITE_HANDLES; i++) {
        if (g_dbs[i] == NULL) { slot = i; break; }
    }
    if (slot < 0) return -1;
    sqlite3 *db = NULL;
    if (sqlite3_open(path, &db) != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return -2;
    }
    g_dbs[slot] = db;
    return (int32_t)slot;
}

MOONBIT_FFI_EXPORT
int32_t bench_sqlite_close(int32_t handle) {
    if (handle <= 0 || handle >= MAX_SQLITE_HANDLES || !g_dbs[handle]) return -1;
    int rc = sqlite3_close(g_dbs[handle]);
    g_dbs[handle] = NULL;
    return rc == SQLITE_OK ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t bench_sqlite_exec(int32_t handle, const uint8_t *sql_buf, int32_t sql_len) {
    if (handle <= 0 || handle >= MAX_SQLITE_HANDLES || !g_dbs[handle]) return -1;
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) return -2;
    memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len] = '\0';
    int rc = sqlite3_exec(g_dbs[handle], sql, NULL, NULL, NULL);
    free(sql);
    return rc == SQLITE_OK ? 0 : rc;
}

static int bind_params_blob(sqlite3_stmt *stmt, const uint8_t *params_blob, int32_t params_len, int32_t paramc) {
    int32_t pos = 0;
    for (int32_t i = 0; i < paramc; i++) {
        if (pos > params_len) return -1;
        int32_t start = pos;
        while (pos < params_len && params_blob[pos] != 0) pos++;
        int32_t plen = pos - start;
        int rc = sqlite3_bind_text(stmt, i + 1, (const char *)(params_blob + start), plen, SQLITE_TRANSIENT);
        if (rc != SQLITE_OK) return rc;
        if (pos < params_len) pos++;
    }
    return SQLITE_OK;
}

MOONBIT_FFI_EXPORT
int32_t bench_sqlite_exec_params(
    int32_t handle,
    const uint8_t *sql_buf, int32_t sql_len,
    const uint8_t *params_blob, int32_t params_len, int32_t paramc
) {
    if (handle <= 0 || handle >= MAX_SQLITE_HANDLES || !g_dbs[handle]) return -1;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(g_dbs[handle], (const char *)sql_buf, sql_len, &stmt, NULL);
    if (rc != SQLITE_OK) return rc;
    rc = bind_params_blob(stmt, params_blob, params_len, paramc);
    if (rc == SQLITE_OK) {
        rc = sqlite3_step(stmt);
        if (rc == SQLITE_DONE || rc == SQLITE_ROW) rc = SQLITE_OK;
    }
    sqlite3_finalize(stmt);
    return rc == SQLITE_OK ? 0 : rc;
}

/*
 * Execute a parameterized SELECT query and write rows into out_buf:
 * columns separated by 0x1F, rows separated by 0x1E. Returns byte length or < 0 on error.
 */
MOONBIT_FFI_EXPORT
int32_t bench_sqlite_query(
    int32_t handle,
    const uint8_t *sql_buf, int32_t sql_len,
    const uint8_t *params_blob, int32_t params_len, int32_t paramc,
    uint8_t *out_buf, int32_t out_cap
) {
    if (handle <= 0 || handle >= MAX_SQLITE_HANDLES || !g_dbs[handle]) return -1;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(g_dbs[handle], (const char *)sql_buf, sql_len, &stmt, NULL);
    if (rc != SQLITE_OK) return -2;
    if (bind_params_blob(stmt, params_blob, params_len, paramc) != SQLITE_OK) {
        sqlite3_finalize(stmt);
        return -3;
    }
    int ncols = sqlite3_column_count(stmt);
    int32_t pos = 0;
    int row_idx = 0;
    while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
        if (row_idx > 0) {
            if (pos + 1 >= out_cap) break;
            out_buf[pos++] = 0x1E;
        }
        for (int c = 0; c < ncols; c++) {
            if (c > 0) {
                if (pos + 1 >= out_cap) break;
                out_buf[pos++] = 0x1F;
            }
            const unsigned char *txt = sqlite3_column_text(stmt, c);
            int nbytes = sqlite3_column_bytes(stmt, c);
            if (txt && nbytes > 0) {
                if (pos + nbytes >= out_cap) {
                    nbytes = out_cap - pos - 1;
                    if (nbytes < 0) nbytes = 0;
                }
                if (nbytes > 0) {
                    memcpy(out_buf + pos, txt, (size_t)nbytes);
                    pos += nbytes;
                }
            }
        }
        row_idx++;
    }
    sqlite3_finalize(stmt);
    if (rc != SQLITE_DONE && rc != SQLITE_ROW) return -4;
    return pos;
}
