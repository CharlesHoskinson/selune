/*
 * Native SQLite3 WAL + FULL synchronous C-FFI stub for hoskinson/agentic_crypto_store.
 * Confines every borrowed byte view strictly to its synchronous call (zero pointer retention)
 * and manages SQLite handles via bounded integer tables.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <sqlite3.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#define CSTORE_MAX_DBS 32
#define CSTORE_MAX_STMTS 128

static sqlite3 *g_cstore_dbs[CSTORE_MAX_DBS];
static char g_cstore_err[CSTORE_MAX_DBS][1024];
static sqlite3_stmt *g_cstore_stmts[CSTORE_MAX_STMTS];
static int g_cstore_stmt_db[CSTORE_MAX_STMTS];

static void cstore_copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

static void cstore_record_err(int db_id, const char *msg) {
    if (db_id < 0 || db_id >= CSTORE_MAX_DBS) return;
    if (!msg) msg = "";
    snprintf(g_cstore_err[db_id], sizeof(g_cstore_err[db_id]), "%s", msg);
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    cstore_copy_cstr(path_buf, path_len, path, sizeof(path));
    size_t len = strlen(path);
    if (len == 0 || len >= sizeof(path)) return -1;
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
int32_t cstore_sql_unlink(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    cstore_copy_cstr(path_buf, path_len, path, sizeof(path));
    if (path[0] == '\0') return -1;
    if (unlink(path) == 0 || errno == ENOENT) return 0;
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_open(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    cstore_copy_cstr(path_buf, path_len, path, sizeof(path));
    int slot = -1;
    for (int i = 0; i < CSTORE_MAX_DBS; i++) {
        if (g_cstore_dbs[i] == NULL) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(
        path,
        &db,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
        NULL
    );
    if (rc != SQLITE_OK || db == NULL) {
        if (db != NULL) sqlite3_close_v2(db);
        return -1;
    }
    sqlite3_extended_result_codes(db, 1);
    g_cstore_dbs[slot] = db;
    g_cstore_err[slot][0] = '\0';
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_close(int32_t db_id) {
    if (db_id < 0 || db_id >= CSTORE_MAX_DBS || g_cstore_dbs[db_id] == NULL) {
        return -1;
    }
    for (int i = 0; i < CSTORE_MAX_STMTS; i++) {
        if (g_cstore_stmts[i] != NULL && g_cstore_stmt_db[i] == db_id) {
            sqlite3_finalize(g_cstore_stmts[i]);
            g_cstore_stmts[i] = NULL;
            g_cstore_stmt_db[i] = -1;
        }
    }
    int rc = sqlite3_close_v2(g_cstore_dbs[db_id]);
    g_cstore_dbs[db_id] = NULL;
    g_cstore_err[db_id][0] = '\0';
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_exec(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= CSTORE_MAX_DBS || g_cstore_dbs[db_id] == NULL) {
        return -1;
    }
    if (sql_len < 0) return -1;
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) return -1;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len] = '\0';
    char *errmsg = NULL;
    int rc = sqlite3_exec(g_cstore_dbs[db_id], sql, NULL, NULL, &errmsg);
    free(sql);
    if (errmsg != NULL) {
        cstore_record_err(db_id, errmsg);
        sqlite3_free(errmsg);
    } else if (rc != SQLITE_OK) {
        cstore_record_err(db_id, sqlite3_errmsg(g_cstore_dbs[db_id]));
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_prepare(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= CSTORE_MAX_DBS || g_cstore_dbs[db_id] == NULL) {
        return -1;
    }
    int slot = -1;
    for (int i = 0; i < CSTORE_MAX_STMTS; i++) {
        if (g_cstore_stmts[i] == NULL) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(
        g_cstore_dbs[db_id],
        (const char *)sql_buf,
        sql_len,
        &stmt,
        NULL
    );
    if (rc != SQLITE_OK || stmt == NULL) {
        cstore_record_err(db_id, sqlite3_errmsg(g_cstore_dbs[db_id]));
        if (stmt != NULL) sqlite3_finalize(stmt);
        return -1;
    }
    g_cstore_stmts[slot] = stmt;
    g_cstore_stmt_db[slot] = db_id;
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_bind_text(
    int32_t stmt_id,
    int32_t idx,
    const uint8_t *val_buf,
    int32_t val_len
) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return -1;
    }
    return sqlite3_bind_text(
        g_cstore_stmts[stmt_id],
        idx,
        (const char *)val_buf,
        val_len,
        SQLITE_TRANSIENT
    );
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_bind_int64(int32_t stmt_id, int32_t idx, int64_t val) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return -1;
    }
    return sqlite3_bind_int64(g_cstore_stmts[stmt_id], idx, (sqlite3_int64)val);
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_step(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return -1;
    }
    int rc = sqlite3_step(g_cstore_stmts[stmt_id]);
    int db_id = g_cstore_stmt_db[stmt_id];
    if (rc != SQLITE_ROW && rc != SQLITE_DONE && db_id >= 0 && g_cstore_dbs[db_id] != NULL) {
        cstore_record_err(db_id, sqlite3_errmsg(g_cstore_dbs[db_id]));
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_col_bytes(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return 0;
    }
    return sqlite3_column_bytes(g_cstore_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_col_text(
    int32_t stmt_id,
    int32_t col,
    uint8_t *out_buf,
    int32_t out_cap
) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return 0;
    }
    const unsigned char *txt = sqlite3_column_text(g_cstore_stmts[stmt_id], col);
    int n = sqlite3_column_bytes(g_cstore_stmts[stmt_id], col);
    if (!txt || n <= 0 || out_cap <= 0) return 0;
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, txt, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int64_t cstore_sql_col_int64(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return 0;
    }
    return (int64_t)sqlite3_column_int64(g_cstore_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_finalize(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= CSTORE_MAX_STMTS || g_cstore_stmts[stmt_id] == NULL) {
        return 0;
    }
    int rc = sqlite3_finalize(g_cstore_stmts[stmt_id]);
    g_cstore_stmts[stmt_id] = NULL;
    g_cstore_stmt_db[stmt_id] = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t cstore_sql_errmsg(int32_t db_id, uint8_t *out_buf, int32_t out_cap) {
    if (db_id < 0 || db_id >= CSTORE_MAX_DBS || out_cap <= 0) return 0;
    size_t n = strlen(g_cstore_err[db_id]);
    if (n > (size_t)out_cap) n = (size_t)out_cap;
    if (n > 0) memcpy(out_buf, g_cstore_err[db_id], n);
    return (int32_t)n;
}

/*
 * Real process-loss injector for SCR-032 durability tests:
 * Forks a child process (parent must have no open SQLite handle on the DB)
 * that opens db_path in WAL+FULL mode, runs BEGIN IMMEDIATE + sql_buf,
 * optionally runs COMMIT when commit_before_crash != 0, and immediately
 * terminates with _exit(99) (abrupt process loss without close or ack).
 */
MOONBIT_FFI_EXPORT
int32_t cstore_sql_fork_crash(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *sql_buf,
    int32_t sql_len,
    int32_t commit_before_crash
) {
    char path[PATH_MAX];
    cstore_copy_cstr(path_buf, path_len, path, sizeof(path));
    if (sql_len < 0) return -1;
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) return -1;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len] = '\0';

    pid_t pid = fork();
    if (pid < 0) {
        free(sql);
        return -1;
    }
    if (pid == 0) {
        sqlite3 *db = NULL;
        if (sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE, NULL) != SQLITE_OK || db == NULL) {
            _exit(71);
        }
        if (sqlite3_exec(db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL; BEGIN IMMEDIATE;", NULL, NULL, NULL) != SQLITE_OK) {
            _exit(72);
        }
        if (sqlite3_exec(db, sql, NULL, NULL, NULL) != SQLITE_OK) {
            _exit(73);
        }
        if (commit_before_crash != 0) {
            if (sqlite3_exec(db, "COMMIT;", NULL, NULL, NULL) != SQLITE_OK) {
                _exit(74);
            }
        }
        /* Abrupt process termination without sqlite3_close or caller ack */
        _exit(99);
    }
    free(sql);
    int status = 0;
    if (waitpid(pid, &status, 0) < 0) return -1;
    if (WIFEXITED(status)) return (int32_t)WEXITSTATUS(status);
    return -2;
}
