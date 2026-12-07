/*
 * Native C-FFI stub for pure MoonBit 1.0 RC1 Agent Worktree Cells Controller.
 * Provides:
 *  - Parameterized SQLite3 C API (WAL + FULL + busy_timeout + exact changes() for CAS)
 *  - Safe fork/execvp subprocess runner with timeout & optional stdin/stdout/stderr files
 *  - Async spawn / poll / wait / kill for supervised cells, cgroups & parallel workers
 *  - POSIX filesystem & strict errno-preserving reads for P0-12 cgroup observation
 *  - /dev/urandom entropy, lstat mode/uid/gid/mtime, realpath, symlink, rename, rm_rf
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE 1
#endif

#include <moonbit.h>
#include <sqlite3.h>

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
#include <sys/statvfs.h>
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

static void prepend_path_dir_if_exists(const char *dir) {
    if (!dir || !dir[0]) return;
    struct stat st;
    if (stat(dir, &st) != 0 || !S_ISDIR(st.st_mode)) return;
    const char *cur = getenv("PATH");
    if (cur && strstr(cur, dir) != NULL) return;
    size_t need = strlen(dir) + (cur ? strlen(cur) + 2 : 1);
    char *joined = (char *)malloc(need);
    if (!joined) return;
    if (cur && cur[0]) {
        snprintf(joined, need, "%s:%s", dir, cur);
    } else {
        snprintf(joined, need, "%s", dir);
    }
    setenv("PATH", joined, 1);
    free(joined);
}

static void ensure_toolchain_paths(void) {
    const char *home = getenv("HOME");
    if (!home || !home[0]) return;
    char buf[PATH_MAX];
    int n = snprintf(buf, sizeof(buf), "%s/.local/bin", home);
    if (n > 0 && (size_t)n < sizeof(buf)) prepend_path_dir_if_exists(buf);
    n = snprintf(buf, sizeof(buf), "%s/.elan/bin", home);
    if (n > 0 && (size_t)n < sizeof(buf)) prepend_path_dir_if_exists(buf);
    n = snprintf(buf, sizeof(buf), "%s/.moon/bin", home);
    if (n > 0 && (size_t)n < sizeof(buf)) prepend_path_dir_if_exists(buf);
}

/* =========================================================================
 * SQLite3 C API Bindings
 * ========================================================================= */

MOONBIT_FFI_EXPORT
int64_t cells_sql_open(const uint8_t *path_buf, int32_t path_len, int32_t readonly) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return 0;
    sqlite3 *db = NULL;
    int flags = readonly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE);
    int rc = sqlite3_open_v2(path, &db, flags, NULL);
    if (rc != SQLITE_OK || !db) {
        if (db) sqlite3_close(db);
        return 0;
    }
    sqlite3_busy_timeout(db, 30000);
    if (!readonly) {
        sqlite3_exec(db, "PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;", NULL, NULL, NULL);
    }
    return (int64_t)(uintptr_t)db;
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_close(int64_t db_handle) {
    if (db_handle == 0) return 0;
    sqlite3 *db = (sqlite3 *)(uintptr_t)db_handle;
    return sqlite3_close_v2(db);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_exec(int64_t db_handle, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_handle == 0 || sql_len < 0) return -1;
    sqlite3 *db = (sqlite3 *)(uintptr_t)db_handle;
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) return -1;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len] = '\0';
    int rc = sqlite3_exec(db, sql, NULL, NULL, NULL);
    free(sql);
    return rc;
}

MOONBIT_FFI_EXPORT
int64_t cells_sql_prepare(int64_t db_handle, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_handle == 0 || sql_len <= 0) return 0;
    sqlite3 *db = (sqlite3 *)(uintptr_t)db_handle;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(db, (const char *)sql_buf, sql_len, &stmt, NULL);
    if (rc != SQLITE_OK || !stmt) {
        if (stmt) sqlite3_finalize(stmt);
        return 0;
    }
    return (int64_t)(uintptr_t)stmt;
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_bind_text(
    int64_t stmt_handle,
    int32_t idx,
    const uint8_t *val_buf,
    int32_t val_len
) {
    if (stmt_handle == 0) return -1;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return sqlite3_bind_text(stmt, idx, (const char *)val_buf, val_len, SQLITE_TRANSIENT);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_bind_int64(int64_t stmt_handle, int32_t idx, int64_t val) {
    if (stmt_handle == 0) return -1;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return sqlite3_bind_int64(stmt, idx, (sqlite3_int64)val);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_bind_null(int64_t stmt_handle, int32_t idx) {
    if (stmt_handle == 0) return -1;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return sqlite3_bind_null(stmt, idx);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_step(int64_t stmt_handle) {
    if (stmt_handle == 0) return -1;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return sqlite3_step(stmt);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_column_type(int64_t stmt_handle, int32_t col) {
    if (stmt_handle == 0) return SQLITE_NULL;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return sqlite3_column_type(stmt, col);
}

MOONBIT_FFI_EXPORT
int64_t cells_sql_column_int64(int64_t stmt_handle, int32_t col) {
    if (stmt_handle == 0) return 0;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return (int64_t)sqlite3_column_int64(stmt, col);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_column_text(
    int64_t stmt_handle,
    int32_t col,
    uint8_t *out_buf,
    int32_t out_cap
) {
    if (stmt_handle == 0) return -1;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    if (sqlite3_column_type(stmt, col) == SQLITE_NULL) return -2;
    const unsigned char *txt = sqlite3_column_text(stmt, col);
    int32_t n = sqlite3_column_bytes(stmt, col);
    if (!txt || n <= 0) return 0;
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, txt, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_finalize(int64_t stmt_handle) {
    if (stmt_handle == 0) return 0;
    sqlite3_stmt *stmt = (sqlite3_stmt *)(uintptr_t)stmt_handle;
    return sqlite3_finalize(stmt);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_changes(int64_t db_handle) {
    if (db_handle == 0) return 0;
    sqlite3 *db = (sqlite3 *)(uintptr_t)db_handle;
    return sqlite3_changes(db);
}

MOONBIT_FFI_EXPORT
int32_t cells_sql_errmsg(int64_t db_handle, uint8_t *out_buf, int32_t out_cap) {
    if (db_handle == 0) return 0;
    sqlite3 *db = (sqlite3 *)(uintptr_t)db_handle;
    const char *msg = sqlite3_errmsg(db);
    if (!msg) return 0;
    int32_t n = (int32_t)strlen(msg);
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, msg, (size_t)n);
    return n;
}

/* =========================================================================
 * Subprocess Execution (Sync with Timeout & Async Spawn/Poll/Kill)
 * ========================================================================= */

static int64_t mono_now_ms_impl(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

static pid_t spawn_impl(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    const uint8_t *env_buf, int32_t env_len,
    const uint8_t *in_buf, int32_t in_len,
    const uint8_t *out_buf, int32_t out_len,
    const uint8_t *err_buf, int32_t err_len,
    int32_t new_pgrp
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
    char in_path[PATH_MAX];
    char out_path[PATH_MAX];
    char err_path[PATH_MAX];
    copy_cstr(cwd_buf, cwd_len, cwd, sizeof(cwd));
    copy_cstr(in_buf, in_len, in_path, sizeof(in_path));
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
        if (new_pgrp) setpgid(0, 0);
        if (in_path[0]) {
            int fd_in = open(in_path, O_RDONLY);
            if (fd_in < 0) _exit(126);
            dup2(fd_in, STDIN_FILENO);
            if (fd_in > 2) close(fd_in);
        } else {
            int devnull = open("/dev/null", O_RDONLY);
            if (devnull >= 0) {
                dup2(devnull, STDIN_FILENO);
                if (devnull > 2) close(devnull);
            }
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
        setenv("GIT_NO_LAZY_FETCH", "1", 1);
        setenv("LC_ALL", "C", 1);
        setenv("TZ", "UTC", 1);
        ensure_toolchain_paths();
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
    return pid;
}

static int32_t decode_wait_status(int status) {
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t cells_proc_run(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    const uint8_t *env_buf, int32_t env_len,
    const uint8_t *in_buf, int32_t in_len,
    const uint8_t *out_buf, int32_t out_len,
    const uint8_t *err_buf, int32_t err_len,
    int32_t timeout_ms
) {
    pid_t pid = spawn_impl(
        argv_buf, argv_len, cwd_buf, cwd_len, env_buf, env_len,
        in_buf, in_len, out_buf, out_len, err_buf, err_len,
        timeout_ms > 0 ? 1 : 0
    );
    if (pid < 0) return -1;

    int status = 0;
    if (timeout_ms <= 0) {
        while (waitpid(pid, &status, 0) < 0) {
            if (errno != EINTR) return -1;
        }
        return decode_wait_status(status);
    }

    int64_t deadline = mono_now_ms_impl() + (int64_t)timeout_ms;
    while (1) {
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid) return decode_wait_status(status);
        if (r < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (mono_now_ms_impl() >= deadline) {
            kill(-pid, SIGKILL);
            kill(pid, SIGKILL);
            while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
            return -124;
        }
        struct timespec ts = { 0, 10 * 1000 * 1000 }; /* 10ms */
        nanosleep(&ts, NULL);
    }
}

MOONBIT_FFI_EXPORT
int32_t cells_proc_spawn(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    const uint8_t *env_buf, int32_t env_len,
    const uint8_t *out_buf, int32_t out_len,
    const uint8_t *err_buf, int32_t err_len
) {
    pid_t pid = spawn_impl(
        argv_buf, argv_len, cwd_buf, cwd_len, env_buf, env_len,
        NULL, 0, out_buf, out_len, err_buf, err_len, 0
    );
    return (int32_t)pid;
}

MOONBIT_FFI_EXPORT
int32_t cells_proc_poll(int32_t pid) {
    if (pid <= 0) return -1;
    int status = 0;
    pid_t r = waitpid((pid_t)pid, &status, WNOHANG);
    if (r == 0) return -2; /* still running */
    if (r < 0) return -1;
    return decode_wait_status(status);
}

MOONBIT_FFI_EXPORT
int32_t cells_proc_wait(int32_t pid, int32_t timeout_ms) {
    if (pid <= 0) return -1;
    int status = 0;
    if (timeout_ms <= 0) {
        while (waitpid((pid_t)pid, &status, 0) < 0) {
            if (errno != EINTR) return -1;
        }
        return decode_wait_status(status);
    }
    int64_t deadline = mono_now_ms_impl() + (int64_t)timeout_ms;
    while (1) {
        pid_t r = waitpid((pid_t)pid, &status, WNOHANG);
        if (r == (pid_t)pid) return decode_wait_status(status);
        if (r < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (mono_now_ms_impl() >= deadline) return -2;
        struct timespec ts = { 0, 10 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }
}

MOONBIT_FFI_EXPORT
int32_t cells_proc_kill(int32_t pid, int32_t sig) {
    if (pid <= 0) return -1;
    return kill((pid_t)pid, sig) == 0 ? 0 : -errno;
}

MOONBIT_FFI_EXPORT
int32_t cells_host_os(void) {
#if defined(__APPLE__)
    return 1; /* Darwin: /usr/bin/sandbox-exec Seatbelt backend */
#elif defined(__linux__)
    return 0; /* Linux: systemd-run + bwrap + cgroup v2 backend */
#else
    return 2; /* unsupported */
#endif
}

MOONBIT_FFI_EXPORT
void cells_sleep_ms(int32_t ms) {
    if (ms <= 0) return;
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
}

/* =========================================================================
 * Time, Identity, Entropy & Environment
 * ========================================================================= */

MOONBIT_FFI_EXPORT
int64_t cells_time_now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

MOONBIT_FFI_EXPORT
int64_t cells_mono_now_ms(void) {
    return mono_now_ms_impl();
}

MOONBIT_FFI_EXPORT
int64_t cells_time_now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}

MOONBIT_FFI_EXPORT
int32_t cells_getuid(void) { return (int32_t)getuid(); }

MOONBIT_FFI_EXPORT
int32_t cells_geteuid(void) { return (int32_t)geteuid(); }

MOONBIT_FFI_EXPORT
int32_t cells_getgid(void) { return (int32_t)getgid(); }

MOONBIT_FFI_EXPORT
int32_t cells_getegid(void) { return (int32_t)getegid(); }

MOONBIT_FFI_EXPORT
int32_t cells_getpid(void) { return (int32_t)getpid(); }

MOONBIT_FFI_EXPORT
int32_t cells_gethostname(uint8_t *out_buf, int32_t out_cap) {
    if (!out_buf || out_cap <= 0) return -1;
    char name[256];
    memset(name, 0, sizeof(name));
    if (gethostname(name, sizeof(name) - 1) != 0) return -1;
    name[sizeof(name) - 1] = '\0';
    size_t len = strlen(name);
    if (len == 0) return -1;
    if ((int32_t)len > out_cap) len = (size_t)out_cap;
    memcpy(out_buf, name, len);
    return (int32_t)len;
}

MOONBIT_FFI_EXPORT
int32_t cells_random_hex(int32_t nbytes, uint8_t *out_buf, int32_t out_cap) {
    if (nbytes <= 0 || nbytes * 2 > out_cap || nbytes > 256) return -1;
    uint8_t raw[256];
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd < 0) return -1;
    ssize_t got = 0;
    while (got < nbytes) {
        ssize_t r = read(fd, raw + got, (size_t)(nbytes - got));
        if (r <= 0) {
            close(fd);
            return -1;
        }
        got += r;
    }
    close(fd);
    static const char hex[] = "0123456789abcdef";
    for (int32_t i = 0; i < nbytes; i++) {
        out_buf[i * 2] = (uint8_t)hex[(raw[i] >> 4) & 0xf];
        out_buf[i * 2 + 1] = (uint8_t)hex[raw[i] & 0xf];
    }
    return nbytes * 2;
}

MOONBIT_FFI_EXPORT
int32_t cells_getenv(const uint8_t *name_buf, int32_t name_len, uint8_t *out_buf, int32_t out_cap) {
    char name[256];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    const char *v = getenv(name);
    if (!v) return -1;
    int32_t n = (int32_t)strlen(v);
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, v, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int32_t cells_setenv(const uint8_t *k_buf, int32_t k_len, const uint8_t *v_buf, int32_t v_len) {
    char k[256];
    char v[4096];
    copy_cstr(k_buf, k_len, k, sizeof(k));
    copy_cstr(v_buf, v_len, v, sizeof(v));
    return setenv(k, v, 1) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t cells_unsetenv(const uint8_t *k_buf, int32_t k_len) {
    char k[256];
    copy_cstr(k_buf, k_len, k, sizeof(k));
    return unsetenv(k) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t cells_self_exe(uint8_t *out_buf, int32_t out_cap) {
    char buf[PATH_MAX];
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n <= 0) return -1;
    buf[n] = '\0';
    if (n > out_cap) return -1;
    memcpy(out_buf, buf, (size_t)n);
    return (int32_t)n;
}

/* =========================================================================
 * Filesystem Helpers (Strict Errno Preservation for P0-12 & Boundary Checks)
 * ========================================================================= */

/*
 * Returns:
 *   0 on success (writes [kind, mode_perm, uid, gid, size, mtime_ms] into out6)
 *     kind: 1 = regular file, 2 = directory, 3 = symlink, 4 = other
 *   1 if ENOENT
 *   -errno on any other error (e.g. -EACCES, -EIO)
 */
MOONBIT_FFI_EXPORT
int32_t cells_lstat_info(const uint8_t *path_buf, int32_t path_len, int64_t *out6) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (lstat(path, &st) != 0) {
        if (errno == ENOENT) return 1;
        return -errno;
    }
    int64_t kind = 4;
    if (S_ISLNK(st.st_mode)) kind = 3;
    else if (S_ISDIR(st.st_mode)) kind = 2;
    else if (S_ISREG(st.st_mode)) kind = 1;
    out6[0] = kind;
    out6[1] = (int64_t)(st.st_mode & 0777);
    out6[2] = (int64_t)st.st_uid;
    out6[3] = (int64_t)st.st_gid;
    out6[4] = (int64_t)st.st_size;
#if defined(__APPLE__)
    /* Darwin spells it st_mtimespec (POSIX st_mtim is glibc-only). */
    out6[5] =
        (int64_t)st.st_mtimespec.tv_sec * 1000LL +
        (int64_t)(st.st_mtimespec.tv_nsec / 1000000LL);
#else
    out6[5] = (int64_t)st.st_mtim.tv_sec * 1000LL + (int64_t)(st.st_mtim.tv_nsec / 1000000LL);
#endif
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t cells_chmod(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return chmod(path, (mode_t)mode) == 0 ? 0 : -errno;
}

MOONBIT_FFI_EXPORT
int32_t cells_rename(
    const uint8_t *src_buf, int32_t src_len,
    const uint8_t *dst_buf, int32_t dst_len
) {
    char src[PATH_MAX];
    char dst[PATH_MAX];
    copy_cstr(src_buf, src_len, src, sizeof(src));
    copy_cstr(dst_buf, dst_len, dst, sizeof(dst));
    return rename(src, dst) == 0 ? 0 : -errno;
}

MOONBIT_FFI_EXPORT
int32_t cells_unlink(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return unlink(path) == 0 ? 0 : -errno;
}

MOONBIT_FFI_EXPORT
int32_t cells_rmdir(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return rmdir(path) == 0 ? 0 : -errno;
}

MOONBIT_FFI_EXPORT
int32_t cells_symlink(
    const uint8_t *target_buf, int32_t target_len,
    const uint8_t *link_buf, int32_t link_len
) {
    char target[PATH_MAX];
    char linkp[PATH_MAX];
    copy_cstr(target_buf, target_len, target, sizeof(target));
    copy_cstr(link_buf, link_len, linkp, sizeof(linkp));
    return symlink(target, linkp) == 0 ? 0 : -errno;
}

MOONBIT_FFI_EXPORT
int32_t cells_mkdir_p(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;
    for (char *p = path + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(path, (mode_t)mode) != 0 && errno != EEXIST) return -errno;
            *p = '/';
        }
    }
    if (mkdir(path, (mode_t)mode) != 0 && errno != EEXIST) return -errno;
    return 0;
}

static int rm_rf_impl(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) {
        return (errno == ENOENT) ? 0 : -errno;
    }
    if (!S_ISDIR(st.st_mode)) {
        return unlink(path) == 0 ? 0 : -errno;
    }
    DIR *dir = opendir(path);
    if (!dir) return -errno;
    struct dirent *ent;
    char child[PATH_MAX];
    int rc = 0;
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
        if (n > 0 && (size_t)n < sizeof(child)) {
            int sub = rm_rf_impl(child);
            if (sub != 0 && rc == 0) rc = sub;
        }
    }
    closedir(dir);
    if (rmdir(path) != 0 && rc == 0) rc = -errno;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t cells_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path);
}

static int64_t dir_size_impl(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return 0;
    if (!S_ISDIR(st.st_mode)) {
        return S_ISREG(st.st_mode) ? (int64_t)st.st_size : 0;
    }
    DIR *dir = opendir(path);
    if (!dir) return 0;
    int64_t total = 0;
    struct dirent *ent;
    char child[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
        if (n > 0 && (size_t)n < sizeof(child)) {
            total += dir_size_impl(child);
        }
    }
    closedir(dir);
    return total;
}

MOONBIT_FFI_EXPORT
int64_t cells_dir_size_bytes(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return 0;
    return dir_size_impl(path);
}

MOONBIT_FFI_EXPORT
int32_t cells_realpath(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    char resolved[PATH_MAX];
    if (!realpath(path, resolved)) return -errno;
    int32_t n = (int32_t)strlen(resolved);
    if (n > out_cap) return -1;
    memcpy(out_buf, resolved, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int32_t cells_getcwd(uint8_t *out_buf, int32_t out_cap) {
    char buf[PATH_MAX];
    if (!getcwd(buf, sizeof(buf))) return -1;
    int32_t n = (int32_t)strlen(buf);
    if (n > out_cap) return -1;
    memcpy(out_buf, buf, (size_t)n);
    return n;
}

/*
 * Lists directory entries separated by NUL bytes.
 * Returns total bytes written (>= 0), or -errno on error.
 */
MOONBIT_FFI_EXPORT
int32_t cells_listdir(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    DIR *dir = opendir(path);
    if (!dir) return -errno;
    int32_t off = 0;
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int32_t nlen = (int32_t)strlen(ent->d_name);
        if (off + nlen + 1 > out_cap) {
            closedir(dir);
            return -ENOSPC;
        }
        memcpy(out_buf + off, ent->d_name, (size_t)nlen);
        off += nlen;
        out_buf[off++] = 0;
    }
    closedir(dir);
    return off;
}

/*
 * Strictly reads file contents into out_buf, distinguishing ENOENT (-ENOENT) from EACCES/EIO (-errno).
 */
MOONBIT_FFI_EXPORT
int32_t cells_read_file_strict(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int fd = open(path, O_RDONLY);
    if (fd < 0) return -errno;
    int32_t total = 0;
    while (total < out_cap) {
        ssize_t r = read(fd, out_buf + total, (size_t)(out_cap - total));
        if (r == 0) break;
        if (r < 0) {
            if (errno == EINTR) continue;
            int e = errno;
            close(fd);
            return -e;
        }
        total += (int32_t)r;
    }
    close(fd);
    return total;
}

MOONBIT_FFI_EXPORT
int32_t cells_write_file_strict(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len,
    int32_t mode
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, (mode_t)mode);
    if (fd < 0) return -errno;
    int32_t off = 0;
    while (off < data_len) {
        ssize_t w = write(fd, data_buf + off, (size_t)(data_len - off));
        if (w < 0) {
            if (errno == EINTR) continue;
            int e = errno;
            close(fd);
            return -e;
        }
        off += (int32_t)w;
    }
    close(fd);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t cells_mkdtemp(
    const uint8_t *dir_buf, int32_t dir_len,
    const uint8_t *pref_buf, int32_t pref_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char dir[PATH_MAX];
    char pref[256];
    copy_cstr(dir_buf, dir_len, dir, sizeof(dir));
    copy_cstr(pref_buf, pref_len, pref, sizeof(pref));
    if (!dir[0]) {
        const char *tmp = getenv("TMPDIR");
        if (!tmp || !tmp[0]) tmp = "/tmp";
        snprintf(dir, sizeof(dir), "%s", tmp);
    }
    char tmpl[PATH_MAX];
    int n = snprintf(tmpl, sizeof(tmpl), "%s/%sXXXXXX", dir, pref);
    if (n <= 0 || (size_t)n >= sizeof(tmpl)) return -1;
    if (!mkdtemp(tmpl)) return -errno;
    int32_t rlen = (int32_t)strlen(tmpl);
    if (rlen > out_cap) return -1;
    memcpy(out_buf, tmpl, (size_t)rlen);
    return rlen;
}

MOONBIT_FFI_EXPORT
int32_t cells_which(const uint8_t *exe_buf, int32_t exe_len, uint8_t *out_buf, int32_t out_cap) {
    char exe[256];
    copy_cstr(exe_buf, exe_len, exe, sizeof(exe));
    if (!exe[0]) return -1;
    char candidate[PATH_MAX];
    char resolved[PATH_MAX];
    if (strchr(exe, '/') != NULL) {
        if (access(exe, X_OK) == 0 && realpath(exe, resolved)) {
            int32_t n = (int32_t)strlen(resolved);
            if (n > out_cap) return -1;
            memcpy(out_buf, resolved, (size_t)n);
            return n;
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
                    int32_t n = (int32_t)strlen(resolved);
                    if (n > out_cap) return -1;
                    memcpy(out_buf, resolved, (size_t)n);
                    return n;
                }
            }
            if (!colon) break;
            p = colon + 1;
        }
    }
    return -1;
}

/* Returns used percentage * 100 (0..10000), or -1 on error */
MOONBIT_FFI_EXPORT
int32_t cells_fs_used_bps(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct statvfs vfs;
    if (statvfs(path, &vfs) != 0 || vfs.f_blocks == 0) return -1;
    uint64_t total = (uint64_t)vfs.f_blocks;
    uint64_t avail = (uint64_t)vfs.f_bavail;
    uint64_t used = total > avail ? (total - avail) : 0;
    return (int32_t)((used * 10000ULL) / total);
}

MOONBIT_FFI_EXPORT
int32_t cells_access_w(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return access(path, W_OK) == 0 ? 0 : -1;
}
