/*
 * Lightweight native SQLite3 C-FFI stub for hoskinson/agentic_knowledge/graphify_cmd.
 * Stores Graphify knowledge graphs directly in SQLite graph adapter tables
 * (knowledge_graph_snapshots, knowledge_graph_nodes, knowledge_graph_edges)
 * with integer handle tables and zero external Neo4j server dependency.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#define KG_MAX_DBS 16
#define KG_MAX_STMTS 64

static sqlite3 *kg_dbs[KG_MAX_DBS];
static char kg_db_err[KG_MAX_DBS][1024];
static sqlite3_stmt *kg_stmts[KG_MAX_STMTS];
static int kg_stmt_db[KG_MAX_STMTS];

static void kg_copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

static void kg_record_err(int db_id, const char *msg) {
    if (db_id < 0 || db_id >= KG_MAX_DBS) return;
    if (!msg) msg = "";
    snprintf(kg_db_err[db_id], sizeof(kg_db_err[db_id]), "%s", msg);
}

MOONBIT_FFI_EXPORT
int32_t know_sql_open(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    kg_copy_cstr(path_buf, path_len, path, sizeof(path));
    int slot = -1;
    for (int i = 0; i < KG_MAX_DBS; i++) {
        if (kg_dbs[i] == NULL) {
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
    sqlite3_busy_timeout(db, 15000);
    kg_dbs[slot] = db;
    kg_db_err[slot][0] = '\0';
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t know_sql_close(int32_t db_id) {
    if (db_id < 0 || db_id >= KG_MAX_DBS || !kg_dbs[db_id]) return -1;
    for (int i = 0; i < KG_MAX_STMTS; i++) {
        if (kg_stmts[i] && kg_stmt_db[i] == db_id) {
            sqlite3_finalize(kg_stmts[i]);
            kg_stmts[i] = NULL;
            kg_stmt_db[i] = -1;
        }
    }
    int rc = sqlite3_close(kg_dbs[db_id]);
    kg_dbs[db_id] = NULL;
    kg_db_err[db_id][0] = '\0';
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t know_sql_exec(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= KG_MAX_DBS || !kg_dbs[db_id]) return SQLITE_MISUSE;
    char *sql = (char *)malloc((size_t)(sql_len < 0 ? 0 : sql_len) + 1);
    if (!sql) return SQLITE_NOMEM;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len > 0 ? sql_len : 0] = '\0';
    char *errmsg = NULL;
    int rc = sqlite3_exec(kg_dbs[db_id], sql, NULL, NULL, &errmsg);
    free(sql);
    if (errmsg) {
        kg_record_err(db_id, errmsg);
        sqlite3_free(errmsg);
    } else if (rc != SQLITE_OK) {
        kg_record_err(db_id, sqlite3_errmsg(kg_dbs[db_id]));
    } else {
        kg_db_err[db_id][0] = '\0';
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t know_sql_errmsg(int32_t db_id, uint8_t *out_buf, int32_t out_cap) {
    if (db_id < 0 || db_id >= KG_MAX_DBS) return 0;
    const char *msg = kg_db_err[db_id];
    if (!msg[0] && kg_dbs[db_id]) {
        msg = sqlite3_errmsg(kg_dbs[db_id]);
    }
    if (!msg) return 0;
    int32_t len = (int32_t)strlen(msg);
    if (len > out_cap) len = out_cap;
    if (len > 0) memcpy(out_buf, msg, (size_t)len);
    return len;
}

MOONBIT_FFI_EXPORT
int32_t know_sql_prepare(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
    if (db_id < 0 || db_id >= KG_MAX_DBS || !kg_dbs[db_id]) return -SQLITE_MISUSE;
    int slot = -1;
    for (int i = 0; i < KG_MAX_STMTS; i++) {
        if (kg_stmts[i] == NULL) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -SQLITE_NOMEM;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(
        kg_dbs[db_id],
        (const char *)sql_buf,
        sql_len,
        &stmt,
        NULL
    );
    if (rc != SQLITE_OK || !stmt) {
        kg_record_err(db_id, sqlite3_errmsg(kg_dbs[db_id]));
        if (stmt) sqlite3_finalize(stmt);
        return -(rc > 0 ? rc : 1);
    }
    kg_stmts[slot] = stmt;
    kg_stmt_db[slot] = db_id;
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t know_sql_bind_text(
    int32_t stmt_id,
    int32_t idx,
    const uint8_t *val_buf,
    int32_t val_len
) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_text(
        kg_stmts[stmt_id],
        idx,
        (const char *)val_buf,
        val_len,
        SQLITE_TRANSIENT
    );
}

MOONBIT_FFI_EXPORT
int32_t know_sql_bind_int64(int32_t stmt_id, int32_t idx, int64_t val) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_int64(kg_stmts[stmt_id], idx, (sqlite3_int64)val);
}

MOONBIT_FFI_EXPORT
int32_t know_sql_step(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return SQLITE_MISUSE;
    int rc = sqlite3_step(kg_stmts[stmt_id]);
    if (rc != SQLITE_ROW && rc != SQLITE_DONE) {
        int db_id = kg_stmt_db[stmt_id];
        if (db_id >= 0 && db_id < KG_MAX_DBS && kg_dbs[db_id]) {
            kg_record_err(db_id, sqlite3_errmsg(kg_dbs[db_id]));
        }
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t know_sql_col_bytes(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return -1;
    if (sqlite3_column_type(kg_stmts[stmt_id], col) == SQLITE_NULL) return -1;
    (void)sqlite3_column_text(kg_stmts[stmt_id], col);
    return sqlite3_column_bytes(kg_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t know_sql_col_text(
    int32_t stmt_id,
    int32_t col,
    uint8_t *out_buf,
    int32_t out_cap
) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return -1;
    if (sqlite3_column_type(kg_stmts[stmt_id], col) == SQLITE_NULL) return -1;
    const unsigned char *txt = sqlite3_column_text(kg_stmts[stmt_id], col);
    int32_t n = sqlite3_column_bytes(kg_stmts[stmt_id], col);
    if (!txt || n <= 0) return 0;
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, txt, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int64_t know_sql_col_int64(int32_t stmt_id, int32_t col) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return 0;
    return (int64_t)sqlite3_column_int64(kg_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t know_sql_finalize(int32_t stmt_id) {
    if (stmt_id < 0 || stmt_id >= KG_MAX_STMTS || !kg_stmts[stmt_id]) return 0;
    int rc = sqlite3_finalize(kg_stmts[stmt_id]);
    kg_stmts[stmt_id] = NULL;
    kg_stmt_db[stmt_id] = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int64_t know_time_unix_s(void) {
    return (int64_t)time(NULL);
}
