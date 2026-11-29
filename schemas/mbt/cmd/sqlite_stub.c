/*
 * Minimal native SQLite3 C-FFI stub for live in-memory DDL & trigger testing
 * in hoskinson/agentic_schemas/cmd.
 */

#include <moonbit.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define SCHEMAS_MAX_DBS 16

static sqlite3 *g_dbs[SCHEMAS_MAX_DBS] = {0};

static void write_err_msg(uint8_t *err_buf, int32_t err_cap, const char *msg) {
    if (!err_buf || err_cap <= 0) return;
    if (!msg) {
        err_buf[0] = '\0';
        return;
    }
    size_t n = strlen(msg);
    if (n >= (size_t)err_cap) n = (size_t)err_cap - 1;
    if (n > 0) memcpy(err_buf, msg, n);
    err_buf[n] = '\0';
}

MOONBIT_FFI_EXPORT
int32_t schemas_sqlite_open_memory(void) {
    int slot = -1;
    for (int i = 0; i < SCHEMAS_MAX_DBS; i++) {
        if (g_dbs[i] == NULL) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;
    sqlite3 *db = NULL;
    int rc = sqlite3_open(":memory:", &db);
    if (rc != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return -1;
    }
    g_dbs[slot] = db;
    return slot;
}

MOONBIT_FFI_EXPORT
int32_t schemas_sqlite_close(int32_t handle) {
    if (handle < 0 || handle >= SCHEMAS_MAX_DBS || g_dbs[handle] == NULL) {
        return -1;
    }
    int rc = sqlite3_close(g_dbs[handle]);
    g_dbs[handle] = NULL;
    return rc & 0xFF;
}

MOONBIT_FFI_EXPORT
int32_t schemas_sqlite_exec(
    int32_t handle,
    const uint8_t *sql_buf,
    int32_t sql_len,
    uint8_t *err_buf,
    int32_t err_cap
) {
    write_err_msg(err_buf, err_cap, "");
    if (handle < 0 || handle >= SCHEMAS_MAX_DBS || g_dbs[handle] == NULL) {
        write_err_msg(err_buf, err_cap, "invalid sqlite handle");
        return -1;
    }
    if (sql_len < 0) {
        write_err_msg(err_buf, err_cap, "negative sql length");
        return -1;
    }
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) {
        write_err_msg(err_buf, err_cap, "out of memory");
        return -1;
    }
    if (sql_len > 0) {
        memcpy(sql, sql_buf, (size_t)sql_len);
    }
    sql[sql_len] = '\0';

    char *errmsg = NULL;
    int rc = sqlite3_exec(g_dbs[handle], sql, NULL, NULL, &errmsg);
    if (errmsg) {
        write_err_msg(err_buf, err_cap, errmsg);
        sqlite3_free(errmsg);
    } else if (rc != SQLITE_OK) {
        write_err_msg(err_buf, err_cap, sqlite3_errmsg(g_dbs[handle]));
    }
    free(sql);
    return rc & 0xFF;
}

MOONBIT_FFI_EXPORT
int32_t schemas_sqlite_query_int(
    int32_t handle,
    const uint8_t *sql_buf,
    int32_t sql_len,
    int32_t *out_pair
) {
    if (out_pair) {
        out_pair[0] = -1;
        out_pair[1] = 0;
    }
    if (handle < 0 || handle >= SCHEMAS_MAX_DBS || g_dbs[handle] == NULL || !out_pair) {
        return -1;
    }
    if (sql_len < 0) return -1;
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) return -1;
    if (sql_len > 0) memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len] = '\0';

    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(g_dbs[handle], sql, sql_len, &stmt, NULL);
    free(sql);
    if (rc != SQLITE_OK || !stmt) {
        out_pair[0] = rc & 0xFF;
        return rc & 0xFF;
    }
    int step_rc = sqlite3_step(stmt);
    if (step_rc == SQLITE_ROW) {
        out_pair[0] = 0;
        out_pair[1] = sqlite3_column_int(stmt, 0);
        sqlite3_finalize(stmt);
        return 0;
    }
    sqlite3_finalize(stmt);
    out_pair[0] = step_rc & 0xFF;
    return step_rc & 0xFF;
}
