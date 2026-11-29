/*
 * SQLite3 C-FFI stub for PersistentEvidenceCache in hoskinson/agentic_validate/cmd.
 * Uses prepared parameterized queries only (zero SQL injection) and opaque row handles
 * so arbitrarily large evidence/attestation JSON payloads never truncate.
 */

#include <moonbit.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static const char *CACHE_SCHEMA_SQL =
    "PRAGMA busy_timeout=5000;"
    "CREATE TABLE IF NOT EXISTS cache_entries ("
    "  cache_key TEXT PRIMARY KEY,"
    "  obligation TEXT NOT NULL,"
    "  method TEXT NOT NULL,"
    "  specification_digest TEXT NOT NULL,"
    "  status TEXT NOT NULL,"
    "  writer_id TEXT NOT NULL,"
    "  writer_sig TEXT NOT NULL,"
    "  record_json TEXT NOT NULL,"
    "  attestation_json TEXT,"
    "  created_at REAL NOT NULL"
    ");"
    "CREATE TABLE IF NOT EXISTS audit_log ("
    "  seq INTEGER PRIMARY KEY AUTOINCREMENT,"
    "  event_type TEXT NOT NULL,"
    "  cache_key TEXT,"
    "  obligation TEXT,"
    "  status TEXT,"
    "  writer_id TEXT,"
    "  detail TEXT,"
    "  created_at REAL NOT NULL"
    ");"
    "CREATE TABLE IF NOT EXISTS quarantine ("
    "  obligation TEXT PRIMARY KEY,"
    "  reason TEXT NOT NULL,"
    "  created_at REAL NOT NULL"
    ");"
    "CREATE TABLE IF NOT EXISTS supersessions ("
    "  seq INTEGER PRIMARY KEY AUTOINCREMENT,"
    "  target_evidence_id TEXT NOT NULL,"
    "  superseded_by TEXT NOT NULL,"
    "  reason TEXT NOT NULL,"
    "  created_at REAL NOT NULL"
    ");";

MOONBIT_FFI_EXPORT
int64_t val_sqlite_open(const uint8_t *path_buf, int32_t path_len) {
    if (path_len <= 0) return 0;
    char *path = (char *)malloc((size_t)path_len + 1);
    if (!path) return 0;
    memcpy(path, path_buf, (size_t)path_len);
    path[path_len] = '\0';

    sqlite3 *db = NULL;
    int rc = sqlite3_open(path, &db);
    free(path);
    if (rc != SQLITE_OK || !db) {
        if (db) sqlite3_close(db);
        return 0;
    }

    char *errmsg = NULL;
    rc = sqlite3_exec(db, CACHE_SCHEMA_SQL, NULL, NULL, &errmsg);
    if (errmsg) sqlite3_free(errmsg);
    if (rc != SQLITE_OK) {
        sqlite3_close(db);
        return 0;
    }
    return (int64_t)(intptr_t)db;
}

MOONBIT_FFI_EXPORT
void val_sqlite_close(int64_t handle) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (db) sqlite3_close(db);
}

static void bind_opt_text(sqlite3_stmt *stmt, int idx, int32_t present, const uint8_t *buf, int32_t len) {
    if (!present) {
        sqlite3_bind_null(stmt, idx);
    } else {
        sqlite3_bind_text(stmt, idx, (const char *)buf, len, SQLITE_TRANSIENT);
    }
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_audit(
    int64_t handle,
    const uint8_t *ev_buf, int32_t ev_len,
    int32_t has_ck, const uint8_t *ck_buf, int32_t ck_len,
    int32_t has_ob, const uint8_t *ob_buf, int32_t ob_len,
    int32_t has_st, const uint8_t *st_buf, int32_t st_len,
    int32_t has_wid, const uint8_t *wid_buf, int32_t wid_len,
    const uint8_t *det_buf, int32_t det_len,
    double created_at
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return -1;
    sqlite3_stmt *stmt = NULL;
    const char *sql =
        "INSERT INTO audit_log(event_type, cache_key, obligation, status, writer_id, detail, created_at) "
        "VALUES (?, ?, ?, ?, ?, ?, ?)";
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) != SQLITE_OK) return -1;
    sqlite3_bind_text(stmt, 1, (const char *)ev_buf, ev_len, SQLITE_TRANSIENT);
    bind_opt_text(stmt, 2, has_ck, ck_buf, ck_len);
    bind_opt_text(stmt, 3, has_ob, ob_buf, ob_len);
    bind_opt_text(stmt, 4, has_st, st_buf, st_len);
    bind_opt_text(stmt, 5, has_wid, wid_buf, wid_len);
    sqlite3_bind_text(stmt, 6, (const char *)det_buf, det_len, SQLITE_TRANSIENT);
    sqlite3_bind_double(stmt, 7, created_at);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_DONE) ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_quarantine(
    int64_t handle,
    const uint8_t *ob_buf, int32_t ob_len,
    const uint8_t *reason_buf, int32_t reason_len,
    double created_at
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return -1;
    sqlite3_stmt *s1 = NULL;
    if (sqlite3_prepare_v2(
            db,
            "INSERT OR REPLACE INTO quarantine(obligation, reason, created_at) VALUES (?, ?, ?)",
            -1, &s1, NULL) != SQLITE_OK) {
        return -1;
    }
    sqlite3_bind_text(s1, 1, (const char *)ob_buf, ob_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(s1, 2, (const char *)reason_buf, reason_len, SQLITE_TRANSIENT);
    sqlite3_bind_double(s1, 3, created_at);
    int rc1 = sqlite3_step(s1);
    sqlite3_finalize(s1);
    if (rc1 != SQLITE_DONE) return -1;

    sqlite3_stmt *s2 = NULL;
    if (sqlite3_prepare_v2(db, "DELETE FROM cache_entries WHERE obligation = ?", -1, &s2, NULL) != SQLITE_OK) {
        return -1;
    }
    sqlite3_bind_text(s2, 1, (const char *)ob_buf, ob_len, SQLITE_TRANSIENT);
    int rc2 = sqlite3_step(s2);
    sqlite3_finalize(s2);
    return (rc2 == SQLITE_DONE) ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_is_quarantined(
    int64_t handle,
    const uint8_t *ob_buf, int32_t ob_len
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return 0;
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, "SELECT 1 FROM quarantine WHERE obligation = ?", -1, &stmt, NULL) != SQLITE_OK) {
        return 0;
    }
    sqlite3_bind_text(stmt, 1, (const char *)ob_buf, ob_len, SQLITE_TRANSIENT);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_ROW) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_supersede(
    int64_t handle,
    const uint8_t *target_buf, int32_t target_len,
    const uint8_t *by_buf, int32_t by_len,
    const uint8_t *reason_buf, int32_t reason_len,
    double created_at
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return -1;
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(
            db,
            "INSERT INTO supersessions(target_evidence_id, superseded_by, reason, created_at) VALUES (?, ?, ?, ?)",
            -1, &stmt, NULL) != SQLITE_OK) {
        return -1;
    }
    sqlite3_bind_text(stmt, 1, (const char *)target_buf, target_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 2, (const char *)by_buf, by_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 3, (const char *)reason_buf, reason_len, SQLITE_TRANSIENT);
    sqlite3_bind_double(stmt, 4, created_at);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_DONE) ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_is_superseded(
    int64_t handle,
    const uint8_t *target_buf, int32_t target_len
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return 0;
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(
            db,
            "SELECT 1 FROM supersessions WHERE target_evidence_id = ? LIMIT 1",
            -1, &stmt, NULL) != SQLITE_OK) {
        return 0;
    }
    sqlite3_bind_text(stmt, 1, (const char *)target_buf, target_len, SQLITE_TRANSIENT);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_ROW) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_store_entry(
    int64_t handle,
    const uint8_t *ck_buf, int32_t ck_len,
    const uint8_t *ob_buf, int32_t ob_len,
    const uint8_t *meth_buf, int32_t meth_len,
    const uint8_t *spec_buf, int32_t spec_len,
    const uint8_t *st_buf, int32_t st_len,
    const uint8_t *wid_buf, int32_t wid_len,
    const uint8_t *wsig_buf, int32_t wsig_len,
    const uint8_t *rec_buf, int32_t rec_len,
    int32_t has_att, const uint8_t *att_buf, int32_t att_len,
    double created_at
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return -1;
    sqlite3_stmt *stmt = NULL;
    const char *sql =
        "INSERT OR REPLACE INTO cache_entries("
        "cache_key, obligation, method, specification_digest, status, writer_id, writer_sig, record_json, attestation_json, created_at"
        ") VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)";
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) != SQLITE_OK) return -1;
    sqlite3_bind_text(stmt, 1, (const char *)ck_buf, ck_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 2, (const char *)ob_buf, ob_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 3, (const char *)meth_buf, meth_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 4, (const char *)spec_buf, spec_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 5, (const char *)st_buf, st_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 6, (const char *)wid_buf, wid_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 7, (const char *)wsig_buf, wsig_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 8, (const char *)rec_buf, rec_len, SQLITE_TRANSIENT);
    bind_opt_text(stmt, 9, has_att, att_buf, att_len);
    sqlite3_bind_double(stmt, 10, created_at);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_DONE) ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_delete_entry(
    int64_t handle,
    const uint8_t *ck_buf, int32_t ck_len
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return -1;
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, "DELETE FROM cache_entries WHERE cache_key = ?", -1, &stmt, NULL) != SQLITE_OK) {
        return -1;
    }
    sqlite3_bind_text(stmt, 1, (const char *)ck_buf, ck_len, SQLITE_TRANSIENT);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_DONE) ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_tamper_writer_sig(
    int64_t handle,
    const uint8_t *ck_buf, int32_t ck_len,
    const uint8_t *sig_buf, int32_t sig_len
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return -1;
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(
            db,
            "UPDATE cache_entries SET writer_sig = ? WHERE cache_key = ?",
            -1, &stmt, NULL) != SQLITE_OK) {
        return -1;
    }
    sqlite3_bind_text(stmt, 1, (const char *)sig_buf, sig_len, SQLITE_TRANSIENT);
    sqlite3_bind_text(stmt, 2, (const char *)ck_buf, ck_len, SQLITE_TRANSIENT);
    int rc = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return (rc == SQLITE_DONE) ? 0 : -1;
}

typedef struct {
    uint8_t *cols[5];
    int32_t lens[5]; /* -1 means SQL NULL */
} ValCacheRow;

MOONBIT_FFI_EXPORT
int64_t val_sqlite_get_entry(
    int64_t handle,
    const uint8_t *ck_buf, int32_t ck_len
) {
    sqlite3 *db = (sqlite3 *)(intptr_t)handle;
    if (!db) return 0;
    sqlite3_stmt *stmt = NULL;
    const char *sql =
        "SELECT status, writer_id, writer_sig, record_json, attestation_json "
        "FROM cache_entries WHERE cache_key = ?";
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) != SQLITE_OK) return 0;
    sqlite3_bind_text(stmt, 1, (const char *)ck_buf, ck_len, SQLITE_TRANSIENT);
    int rc = sqlite3_step(stmt);
    if (rc != SQLITE_ROW) {
        sqlite3_finalize(stmt);
        return 0;
    }

    ValCacheRow *row = (ValCacheRow *)calloc(1, sizeof(ValCacheRow));
    if (!row) {
        sqlite3_finalize(stmt);
        return 0;
    }
    for (int i = 0; i < 5; i++) {
        if (sqlite3_column_type(stmt, i) == SQLITE_NULL) {
            row->cols[i] = NULL;
            row->lens[i] = -1;
        } else {
            const unsigned char *txt = sqlite3_column_text(stmt, i);
            int n = sqlite3_column_bytes(stmt, i);
            row->lens[i] = (int32_t)n;
            if (n > 0 && txt) {
                row->cols[i] = (uint8_t *)malloc((size_t)n);
                if (row->cols[i]) {
                    memcpy(row->cols[i], txt, (size_t)n);
                } else {
                    row->lens[i] = 0;
                }
            }
        }
    }
    sqlite3_finalize(stmt);
    return (int64_t)(intptr_t)row;
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_row_col_len(int64_t row_handle, int32_t col) {
    ValCacheRow *row = (ValCacheRow *)(intptr_t)row_handle;
    if (!row || col < 0 || col >= 5) return -1;
    return row->lens[col];
}

MOONBIT_FFI_EXPORT
int32_t val_sqlite_row_col_copy(
    int64_t row_handle, int32_t col,
    uint8_t *out_buf, int32_t out_cap
) {
    ValCacheRow *row = (ValCacheRow *)(intptr_t)row_handle;
    if (!row || col < 0 || col >= 5 || row->lens[col] <= 0 || !row->cols[col]) return 0;
    int32_t n = row->lens[col];
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, row->cols[col], (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
void val_sqlite_row_free(int64_t row_handle) {
    ValCacheRow *row = (ValCacheRow *)(intptr_t)row_handle;
    if (!row) return;
    for (int i = 0; i < 5; i++) {
        free(row->cols[i]);
    }
    free(row);
}
