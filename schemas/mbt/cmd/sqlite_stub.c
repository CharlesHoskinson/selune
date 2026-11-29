/*
 * Minimal native SQLite3 C-FFI stub for live in-memory DDL & trigger testing
 * in hoskinson/agentic_schemas/cmd.
 */

#include <moonbit.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifndef _WIN32
#include <limits.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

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

#ifndef _WIN32
static int find_scip_in_path(char *resolved, size_t cap) {
    const char *path_env = getenv("PATH");
    if (!path_env || !*path_env) return 0;
    const char *p = path_env;
    while (*p) {
        const char *colon = strchr(p, ':');
        size_t dir_len = colon ? (size_t)(colon - p) : strlen(p);
        if (dir_len > 0 && dir_len + 6 < cap) {
            memcpy(resolved, p, dir_len);
            resolved[dir_len] = '/';
            memcpy(resolved + dir_len + 1, "scip", 5);
            if (access(resolved, X_OK) == 0) {
                return 1;
            }
        }
        if (!colon) break;
        p = colon + 1;
    }
    return 0;
}
#endif

/*
 * Optional external `scip lint <file.scip>` hook (G16):
 *   returns -2 when `scip` CLI is absent on PATH
 *   returns  0 when `scip lint` passes
 *   returns >0 (or -1 on exec error) when `scip lint` reports issues
 */
MOONBIT_FFI_EXPORT
int32_t schemas_run_scip_lint(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap
) {
    write_err_msg(out_buf, out_cap, "");
#ifdef _WIN32
    (void)path_buf;
    (void)path_len;
    write_err_msg(out_buf, out_cap, "scip CLI hook unsupported on Win32");
    return -2;
#else
    if (!path_buf || path_len <= 0) {
        write_err_msg(out_buf, out_cap, "invalid scip file path");
        return -1;
    }
    char scip_bin[PATH_MAX];
    if (!find_scip_in_path(scip_bin, sizeof(scip_bin))) {
        write_err_msg(out_buf, out_cap, "scip CLI not installed on PATH");
        return -2;
    }
    char *scip_path = (char *)malloc((size_t)path_len + 1);
    if (!scip_path) {
        write_err_msg(out_buf, out_cap, "out of memory");
        return -1;
    }
    memcpy(scip_path, path_buf, (size_t)path_len);
    scip_path[path_len] = '\0';

    int pipefd[2];
    if (pipe(pipefd) != 0) {
        free(scip_path);
        write_err_msg(out_buf, out_cap, "pipe failed");
        return -1;
    }
    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        free(scip_path);
        write_err_msg(out_buf, out_cap, "fork failed");
        return -1;
    }
    if (pid == 0) {
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        dup2(pipefd[1], STDERR_FILENO);
        close(pipefd[1]);
        char *argv[4];
        argv[0] = scip_bin;
        argv[1] = "lint";
        argv[2] = scip_path;
        argv[3] = NULL;
        execv(scip_bin, argv);
        _exit(127);
    }
    close(pipefd[1]);
    free(scip_path);

    size_t total = 0;
    if (out_buf && out_cap > 1) {
        while (total + 1 < (size_t)out_cap) {
            ssize_t r = read(pipefd[0], out_buf + total, (size_t)out_cap - 1 - total);
            if (r <= 0) break;
            total += (size_t)r;
        }
        out_buf[total] = '\0';
    }
    close(pipefd[0]);

    int status = 0;
    if (waitpid(pid, &status, 0) < 0) {
        return -1;
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    return 1;
#endif
}
