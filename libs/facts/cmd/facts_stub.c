/*
 * Native SQLite3 + POSIX atomic-FS + subprocess C-FFI stub for hoskinson/agentic_facts/cmd.
 * Uses integer handle tables (never exposing raw C pointers to MoonBit),
 * atomic mkstemps+fsync+rename writes, and fork/execvp (never a shell).
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif

#include <moonbit.h>
#include <sqlite3.h>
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

#define MAX_DBS 32
#define MAX_STMTS 128

static sqlite3 *g_dbs[MAX_DBS];
static char g_db_err[MAX_DBS][1024];
static sqlite3_stmt *g_stmts[MAX_STMTS];
static int g_stmt_db[MAX_STMTS];

static void copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

static void record_db_err(int db_id, const char *msg) {
    if (db_id < 0 || db_id >= MAX_DBS) return;
    if (!msg) msg = "";
    snprintf(g_db_err[db_id], sizeof(g_db_err[db_id]), "%s", msg);
}

static int mkdir_p_cstr(const char *orig) {
    char path[PATH_MAX];
    size_t len = strlen(orig);
    if (len == 0 || len >= sizeof(path)) return -1;
    memcpy(path, orig, len + 1);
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

static void fsync_dir_cstr(const char *dir_path) {
    int fd = open(dir_path, O_RDONLY);
    if (fd >= 0) {
        fsync(fd);
        close(fd);
    }
}

/* ---------- SQLite3 FFI ---------- */

MOONBIT_FFI_EXPORT
int32_t facts_sql_open(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int slot = -1;
    for (int i = 0; i < MAX_DBS; i++) {
        if (g_dbs[i] == NULL) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(
        path,
        &db,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
        NULL
    );
    if (rc != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return -1;
    }
    sqlite3_busy_timeout(db, 30000);
    g_dbs[slot] = db;
    g_db_err[slot][0] = '\0';
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_close(int32_t db_id) {
    if (db_id < 0 || db_id >= MAX_DBS || !g_dbs[db_id]) return -1;
    for (int i = 0; i < MAX_STMTS; i++) {
        if (g_stmts[i] && g_stmt_db[i] == db_id) {
            sqlite3_finalize(g_stmts[i]);
            g_stmts[i] = NULL;
            g_stmt_db[i] = -1;
        }
    }
    int rc = sqlite3_close(g_dbs[db_id]);
    g_dbs[db_id] = NULL;
    g_db_err[db_id][0] = '\0';
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_exec(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= MAX_DBS || !g_dbs[db_id]) return SQLITE_MISUSE;
    char *sql = (char *)malloc((size_t)(sql_len < 0 ? 0 : sql_len) + 1);
    if (!sql) return SQLITE_NOMEM;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len > 0 ? sql_len : 0] = '\0';
    char *errmsg = NULL;
    int rc = sqlite3_exec(g_dbs[db_id], sql, NULL, NULL, &errmsg);
    free(sql);
    if (errmsg) {
        record_db_err(db_id, errmsg);
        sqlite3_free(errmsg);
    } else if (rc != SQLITE_OK) {
        record_db_err(db_id, sqlite3_errmsg(g_dbs[db_id]));
    } else {
        g_db_err[db_id][0] = '\0';
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_errmsg(int32_t db_id, uint8_t *out_buf, int32_t out_cap) {
    if (db_id < 0 || db_id >= MAX_DBS) return 0;
    const char *msg = g_db_err[db_id];
    if (!msg[0] && g_dbs[db_id]) {
        msg = sqlite3_errmsg(g_dbs[db_id]);
    }
    if (!msg) return 0;
    int32_t len = (int32_t)strlen(msg);
    if (len > out_cap) len = out_cap;
    if (len > 0) memcpy(out_buf, msg, (size_t)len);
    return len;
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_changes(int32_t db_id) {
    if (db_id < 0 || db_id >= MAX_DBS || !g_dbs[db_id]) return 0;
    return sqlite3_changes(g_dbs[db_id]);
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_prepare(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= MAX_DBS || !g_dbs[db_id]) return -SQLITE_MISUSE;
    int slot = -1;
    for (int i = 0; i < MAX_STMTS; i++) {
        if (g_stmts[i] == NULL) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -SQLITE_NOMEM;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(
        g_dbs[db_id],
        (const char *)sql_buf,
        sql_len,
        &stmt,
        NULL
    );
    if (rc != SQLITE_OK || !stmt) {
        record_db_err(db_id, sqlite3_errmsg(g_dbs[db_id]));
        if (stmt) sqlite3_finalize(stmt);
        return -(rc > 0 ? rc : 1);
    }
    g_stmts[slot] = stmt;
    g_stmt_db[slot] = db_id;
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_bind_text(
    int32_t stmt_id,
    int32_t idx,
    const uint8_t *val_buf,
    int32_t val_len
) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_text(
        g_stmts[stmt_id],
        idx,
        (const char *)val_buf,
        val_len,
        SQLITE_TRANSIENT
    );
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_bind_int64(int32_t stmt_id, int32_t idx, int64_t val) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_int64(g_stmts[stmt_id], idx, (sqlite3_int64)val);
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_bind_null(int32_t stmt_id, int32_t idx) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_null(g_stmts[stmt_id], idx);
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_step(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_MISUSE;
    int rc = sqlite3_step(g_stmts[stmt_id]);
    if (rc != SQLITE_ROW && rc != SQLITE_DONE) {
        int db_id = g_stmt_db[stmt_id];
        if (db_id >= 0 && db_id < MAX_DBS && g_dbs[db_id]) {
            record_db_err(db_id, sqlite3_errmsg(g_dbs[db_id]));
        }
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_col_type(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_NULL;
    return sqlite3_column_type(g_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_col_bytes(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return -1;
    if (sqlite3_column_type(g_stmts[stmt_id], col) == SQLITE_NULL) return -1;
    (void)sqlite3_column_text(g_stmts[stmt_id], col);
    return sqlite3_column_bytes(g_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_col_text(
    int32_t stmt_id,
    int32_t col,
    uint8_t *out_buf,
    int32_t out_cap
) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return -1;
    if (sqlite3_column_type(g_stmts[stmt_id], col) == SQLITE_NULL) return -1;
    const unsigned char *txt = sqlite3_column_text(g_stmts[stmt_id], col);
    int32_t n = sqlite3_column_bytes(g_stmts[stmt_id], col);
    if (!txt || n <= 0) return 0;
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, txt, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int64_t facts_sql_col_int64(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return 0;
    return (int64_t)sqlite3_column_int64(g_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t facts_sql_finalize(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_OK;
    int rc = sqlite3_finalize(g_stmts[stmt_id]);
    g_stmts[stmt_id] = NULL;
    g_stmt_db[stmt_id] = -1;
    return rc;
}

/* ---------- Atomic File I/O & Filesystem ---------- */

MOONBIT_FFI_EXPORT
int32_t facts_atomic_write(
    const uint8_t *dest_buf,
    int32_t dest_len,
    const uint8_t *data_buf,
    int32_t data_len
) {
    char dest[PATH_MAX];
    copy_cstr(dest_buf, dest_len, dest, sizeof(dest));
    if (!dest[0]) return -1;

    char parent[PATH_MAX];
    const char *slash = strrchr(dest, '/');
    const char *base = dest;
    if (slash) {
        size_t plen = (size_t)(slash - dest);
        if (plen == 0) {
            strcpy(parent, "/");
        } else if (plen < sizeof(parent)) {
            memcpy(parent, dest, plen);
            parent[plen] = '\0';
        } else {
            return -1;
        }
        base = slash + 1;
        if (mkdir_p_cstr(parent) != 0) return -1;
    } else {
        strcpy(parent, ".");
    }

    char tmpl[PATH_MAX];
    int n = snprintf(tmpl, sizeof(tmpl), "%s/.%.64s.XXXXXX.tmp", parent, base);
    if (n <= 0 || (size_t)n >= sizeof(tmpl)) return -1;

    int fd = mkstemps(tmpl, 4);
    if (fd < 0) return -1;

    int32_t written = 0;
    while (written < data_len) {
        ssize_t w = write(fd, data_buf + written, (size_t)(data_len - written));
        if (w < 0) {
            if (errno == EINTR) continue;
            close(fd);
            unlink(tmpl);
            return -1;
        }
        written += (int32_t)w;
    }
    if (fsync(fd) != 0) {
        close(fd);
        unlink(tmpl);
        return -1;
    }
    if (close(fd) != 0) {
        unlink(tmpl);
        return -1;
    }
    if (rename(tmpl, dest) != 0) {
        unlink(tmpl);
        return -1;
    }
    fsync_dir_cstr(parent);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t facts_file_size(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) return -1;
    if (st.st_size > INT32_MAX) return -1;
    return (int32_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t facts_read_file(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int fd = open(path, O_RDONLY);
    if (fd < 0) return -1;
    int32_t total = 0;
    while (total < out_cap) {
        ssize_t r = read(fd, out_buf + total, (size_t)(out_cap - total));
        if (r < 0) {
            if (errno == EINTR) continue;
            close(fd);
            return -1;
        }
        if (r == 0) break;
        total += (int32_t)r;
    }
    close(fd);
    return total;
}

MOONBIT_FFI_EXPORT
int32_t facts_is_dir(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    return (stat(path, &st) == 0 && S_ISDIR(st.st_mode)) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t facts_is_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    return (stat(path, &st) == 0 && S_ISREG(st.st_mode)) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t facts_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return mkdir_p_cstr(path);
}

MOONBIT_FFI_EXPORT
int32_t facts_unlink(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    return unlink(path) == 0 ? 0 : -1;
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
int32_t facts_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t facts_mkdtemp(
    const uint8_t *prefix_buf,
    int32_t prefix_len,
    uint8_t *out_buf,
    int32_t out_cap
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

MOONBIT_FFI_EXPORT
int32_t facts_list_dir(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    DIR *dir = opendir(path);
    if (!dir) return -1;
    struct dirent *ent;
    int32_t off = 0;
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int32_t nlen = (int32_t)strlen(ent->d_name);
        if (off + nlen + 1 > out_cap) break;
        memcpy(out_buf + off, ent->d_name, (size_t)nlen);
        out_buf[off + nlen] = '\0';
        off += nlen + 1;
    }
    closedir(dir);
    return off;
}

MOONBIT_FFI_EXPORT
int32_t facts_realpath(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap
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
int32_t facts_get_self_exe(uint8_t *out_buf, int32_t out_cap) {
    char buf[PATH_MAX];
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n <= 0) return -1;
    buf[n] = '\0';
    if ((int32_t)n > out_cap) return -1;
    memcpy(out_buf, buf, (size_t)n);
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int64_t facts_time_unix_s(void) {
    return (int64_t)time(NULL);
}

MOONBIT_FFI_EXPORT
void facts_sleep_ms(int32_t ms) {
    if (ms <= 0) return;
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
}

/* ---------- Subprocess FFI (sync + async spawn for multi-process stress test) ---------- */

static int32_t spawn_impl(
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
        if (cwd[0] && chdir(cwd) != 0) _exit(126);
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
    return (int32_t)pid;
}

MOONBIT_FFI_EXPORT
int32_t facts_proc_spawn(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    const uint8_t *env_buf, int32_t env_len,
    const uint8_t *out_buf, int32_t out_len,
    const uint8_t *err_buf, int32_t err_len
) {
    return spawn_impl(
        argv_buf, argv_len, cwd_buf, cwd_len, env_buf, env_len,
        out_buf, out_len, err_buf, err_len
    );
}

MOONBIT_FFI_EXPORT
int32_t facts_proc_wait(int32_t pid) {
    if (pid <= 0) return -1;
    int status = 0;
    while (waitpid((pid_t)pid, &status, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

MOONBIT_FFI_EXPORT
void facts_exit(int32_t code) {
    exit(code);
}
