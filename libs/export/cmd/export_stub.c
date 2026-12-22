/*
 * Native SQLite3 + POSIX file I/O C-FFI stub for hoskinson/agentic_export/cmd.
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
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#define MAX_DBS 16
#define MAX_STMTS 64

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

MOONBIT_FFI_EXPORT
int32_t exp_sql_open(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int slot = -1;
    for (int i = 0; i < MAX_DBS; i++) {
        if (g_dbs[i] == NULL) { slot = i; break; }
    }
    if (slot < 0) return -1;
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, NULL);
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
int32_t exp_sql_close(int32_t db_id) {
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
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_exec(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= MAX_DBS || !g_dbs[db_id]) return SQLITE_MISUSE;
    char *sql = (char *)malloc((size_t)(sql_len < 0 ? 0 : sql_len) + 1);
    if (!sql) return SQLITE_NOMEM;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len > 0 ? sql_len : 0] = '\0';
    char *errmsg = NULL;
    int rc = sqlite3_exec(g_dbs[db_id], sql, NULL, NULL, &errmsg);
    free(sql);
    if (errmsg) {
        snprintf(g_db_err[db_id], sizeof(g_db_err[db_id]), "%s", errmsg);
        sqlite3_free(errmsg);
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_prepare(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= MAX_DBS || !g_dbs[db_id]) return -SQLITE_MISUSE;
    int slot = -1;
    for (int i = 0; i < MAX_STMTS; i++) {
        if (g_stmts[i] == NULL) { slot = i; break; }
    }
    if (slot < 0) return -SQLITE_NOMEM;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(g_dbs[db_id], (const char *)sql_buf, sql_len, &stmt, NULL);
    if (rc != SQLITE_OK || !stmt) {
        snprintf(g_db_err[db_id], sizeof(g_db_err[db_id]), "%s", sqlite3_errmsg(g_dbs[db_id]));
        if (stmt) sqlite3_finalize(stmt);
        return -(rc > 0 ? rc : 1);
    }
    g_stmts[slot] = stmt;
    g_stmt_db[slot] = db_id;
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_bind_text(int32_t stmt_id, int32_t idx, const uint8_t *val_buf, int32_t val_len) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_text(g_stmts[stmt_id], idx, (const char *)val_buf, val_len, SQLITE_TRANSIENT);
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_step(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_step(g_stmts[stmt_id]);
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_col_type(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_NULL;
    return sqlite3_column_type(g_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_col_bytes(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return -1;
    if (sqlite3_column_type(g_stmts[stmt_id], col) == SQLITE_NULL) return -1;
    (void)sqlite3_column_text(g_stmts[stmt_id], col);
    return sqlite3_column_bytes(g_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t exp_sql_col_text(int32_t stmt_id, int32_t col, uint8_t *out_buf, int32_t out_cap) {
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
int32_t exp_sql_finalize(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= MAX_STMTS || !g_stmts[stmt_id]) return SQLITE_OK;
    int rc = sqlite3_finalize(g_stmts[stmt_id]);
    g_stmts[stmt_id] = NULL;
    g_stmt_db[stmt_id] = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t exp_write_bytes(const uint8_t *dest_buf, int32_t dest_len, const uint8_t *data_buf, int32_t data_len) {
    char dest[PATH_MAX];
    copy_cstr(dest_buf, dest_len, dest, sizeof(dest));
    if (!dest[0]) return -1;
    const char *slash = strrchr(dest, '/');
    if (slash && slash > dest) {
        char parent[PATH_MAX];
        size_t plen = (size_t)(slash - dest);
        if (plen >= sizeof(parent)) return -1;
        memcpy(parent, dest, plen);
        parent[plen] = '\0';
        if (mkdir_p_cstr(parent) != 0) return -1;
    }
    int fd = open(dest, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return -1;
    int32_t off = 0;
    while (off < data_len) {
        ssize_t w = write(fd, data_buf + off, (size_t)(data_len - off));
        if (w < 0) {
            if (errno == EINTR) continue;
            close(fd);
            return -1;
        }
        off += (int32_t)w;
    }
    close(fd);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t exp_file_size(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) return -1;
    if (st.st_size > INT32_MAX) return -1;
    return (int32_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t exp_read_file(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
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
int32_t exp_mkdtemp(const uint8_t *prefix_buf, int32_t prefix_len, uint8_t *out_buf, int32_t out_cap) {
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
int32_t exp_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
void exp_exit(int32_t code) {
    exit(code);
}
