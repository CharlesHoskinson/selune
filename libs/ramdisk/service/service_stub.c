/*
 * Native C-FFI stub for Dreamscape isolated daemon service layer
 * (`hoskinson/agentic_ramdisk/service`).
 *
 * All exported symbols use the `ds_svc_` prefix to guarantee zero symbol
 * collisions with `libs/ramdisk/dreamscape_stub.c`.
 *
 * Provides:
 * - Linux AF_UNIX SOCK_STREAM transport + SO_PEERCRED peer identity lookup
 * - OS identity, monotonic/realtime clocks, getrandom, boot_id
 * - Atomic fsync'd file I/O for external protected high-water witnesses
 * - SQLite3 WAL/FULL control-store bindings for crash-durable transactions
 */

#define _GNU_SOURCE
#define _DEFAULT_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <moonbit.h>
#include <poll.h>
#include <pthread.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int ds_svc_copy_cstr(const uint8_t *buf, int32_t len, char *out, size_t cap) {
    if (!buf || len <= 0 || (size_t)len >= cap) return -1;
    for (int32_t i = 0; i < len; i++) {
        if (buf[i] == 0) return -1;
    }
    memcpy(out, buf, (size_t)len);
    out[len] = '\0';
    return 0;
}

/* ============================================================================
 * OS Identity, Clocks, Entropy, Boot ID
 * ============================================================================ */

int64_t ds_svc_getuid(void) {
    return (int64_t)getuid();
}

int64_t ds_svc_getgid(void) {
    return (int64_t)getgid();
}

int64_t ds_svc_getpid(void) {
    return (int64_t)getpid();
}

int64_t ds_svc_monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return -1;
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

int64_t ds_svc_realtime_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_REALTIME, &ts) != 0) return -1;
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

int32_t ds_svc_getrandom(uint8_t *out, int32_t len) {
    if (!out || len <= 0) return -1;
    int32_t off = 0;
    while (off < len) {
        ssize_t n = getrandom(out + off, (size_t)(len - off), 0);
        if (n < 0) {
            if (errno == EINTR) continue;
            return -errno;
        }
        off += (int32_t)n;
    }
    return off;
}

int32_t ds_svc_boot_id(uint8_t *out, int32_t cap) {
    if (!out || cap <= 0) return -1;
    int fd = open("/proc/sys/kernel/random/boot_id", O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -errno;
    ssize_t n = read(fd, out, (size_t)cap);
    int saved = errno;
    close(fd);
    if (n < 0) return -saved;
    while (n > 0 && (out[n - 1] == '\n' || out[n - 1] == '\r' || out[n - 1] == ' ')) {
        n--;
    }
    return (int32_t)n;
}

/* ============================================================================
 * Linux AF_UNIX SOCK_STREAM + SO_PEERCRED
 * ============================================================================ */

int32_t ds_svc_unix_listen(const uint8_t *path_buf, int32_t path_len) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    if (ds_svc_copy_cstr(path_buf, path_len, addr.sun_path, sizeof(addr.sun_path)) != 0) {
        return -EINVAL;
    }
    addr.sun_family = AF_UNIX;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return -errno;
    (void)unlink(addr.sun_path);
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        int err = errno;
        close(fd);
        return -err;
    }
    (void)chmod(addr.sun_path, 0600);
    if (listen(fd, 16) != 0) {
        int err = errno;
        close(fd);
        (void)unlink(addr.sun_path);
        return -err;
    }
    return fd;
}

int32_t ds_svc_unix_accept(int32_t listen_fd, int32_t timeout_ms) {
    if (listen_fd < 0) return -EBADF;
    struct pollfd pfd;
    pfd.fd = listen_fd;
    pfd.events = POLLIN;
    pfd.revents = 0;
    int rc = poll(&pfd, 1, timeout_ms);
    if (rc == 0) return -ETIMEDOUT;
    if (rc < 0) return -errno;
    int client_fd = accept4(listen_fd, NULL, NULL, SOCK_CLOEXEC);
    if (client_fd < 0) return -errno;
    return client_fd;
}

int32_t ds_svc_unix_connect(const uint8_t *path_buf, int32_t path_len) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    if (ds_svc_copy_cstr(path_buf, path_len, addr.sun_path, sizeof(addr.sun_path)) != 0) {
        return -EINVAL;
    }
    addr.sun_family = AF_UNIX;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return -errno;
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        int err = errno;
        close(fd);
        return -err;
    }
    return fd;
}

int32_t ds_svc_unix_socketpair(int32_t *out_pair) {
    if (!out_pair) return -EINVAL;
    int fds[2] = { -1, -1 };
    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, fds) != 0) {
        return -errno;
    }
    out_pair[0] = fds[0];
    out_pair[1] = fds[1];
    return 0;
}

int32_t ds_svc_peercred(int32_t fd, int64_t *out_triple) {
    if (fd < 0 || !out_triple) return -EINVAL;
    struct ucred cred;
    socklen_t len = sizeof(cred);
    memset(&cred, 0, sizeof(cred));
    if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &cred, &len) != 0) {
        return -errno;
    }
    out_triple[0] = (int64_t)cred.pid;
    out_triple[1] = (int64_t)cred.uid;
    out_triple[2] = (int64_t)cred.gid;
    return 0;
}

int32_t ds_svc_fd_write_all(int32_t fd, const uint8_t *buf, int32_t len) {
    if (fd < 0 || (!buf && len > 0) || len < 0) return -EINVAL;
    int32_t off = 0;
    while (off < len) {
        ssize_t n = send(fd, buf + off, (size_t)(len - off), MSG_NOSIGNAL);
        if (n < 0) {
            if (errno == EINTR) continue;
            return -errno;
        }
        if (n == 0) return -EPIPE;
        off += (int32_t)n;
    }
    return off;
}

int32_t ds_svc_fd_read_exact(int32_t fd, uint8_t *buf, int32_t len, int32_t timeout_ms) {
    if (fd < 0 || (!buf && len > 0) || len < 0) return -EINVAL;
    int32_t off = 0;
    while (off < len) {
        struct pollfd pfd;
        pfd.fd = fd;
        pfd.events = POLLIN;
        pfd.revents = 0;
        int prc = poll(&pfd, 1, timeout_ms);
        if (prc == 0) return -ETIMEDOUT;
        if (prc < 0) {
            if (errno == EINTR) continue;
            return -errno;
        }
        ssize_t n = recv(fd, buf + off, (size_t)(len - off), 0);
        if (n < 0) {
            if (errno == EINTR) continue;
            return -errno;
        }
        if (n == 0) return -ECONNRESET;
        off += (int32_t)n;
    }
    return off;
}

int32_t ds_svc_fd_close(int32_t fd) {
    if (fd < 0) return 0;
    return close(fd) == 0 ? 0 : -errno;
}

int32_t ds_svc_unlink(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -EINVAL;
    if (unlink(path) != 0 && errno != ENOENT) return -errno;
    return 0;
}

/* ============================================================================
 * Atomic Fsync'd Durable Files (External Protected High-Water Witness)
 * ============================================================================ */

static int ds_svc_sync_parent_dir(const char *path) {
    char dir[PATH_MAX];
    size_t n = strlen(path);
    if (n >= sizeof(dir)) return -ENAMETOOLONG;
    memcpy(dir, path, n + 1);
    char *slash = strrchr(dir, '/');
    if (!slash) {
        strcpy(dir, ".");
    } else if (slash == dir) {
        dir[1] = '\0';
    } else {
        *slash = '\0';
    }
    int dfd = open(dir, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (dfd < 0) return -errno;
    int rc = fsync(dfd) == 0 ? 0 : -errno;
    close(dfd);
    return rc;
}

int32_t ds_svc_mkdir_p(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -EINVAL;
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

static uint64_t ds_svc_tmp_counter = 0;

int32_t ds_svc_atomic_write_file(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data,
    int32_t data_len,
    int32_t mode
) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -EINVAL;
    if (!data && data_len > 0) return -EINVAL;
    char tmp[PATH_MAX];
    uint64_t seq = __sync_add_and_fetch(&ds_svc_tmp_counter, 1ULL);
    int n = snprintf(tmp, sizeof(tmp), "%s.tmp.%ld.%llu", path, (long)getpid(), (unsigned long long)seq);
    if (n <= 0 || (size_t)n >= sizeof(tmp)) return -ENAMETOOLONG;

    int fd = open(tmp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, (mode_t)mode);
    if (fd < 0) return -errno;
    int32_t off = 0;
    while (off < data_len) {
        ssize_t w = write(fd, data + off, (size_t)(data_len - off));
        if (w < 0) {
            if (errno == EINTR) continue;
            int err = errno;
            close(fd);
            (void)unlink(tmp);
            return -err;
        }
        off += (int32_t)w;
    }
    if (fsync(fd) != 0) {
        int err = errno;
        close(fd);
        (void)unlink(tmp);
        return -err;
    }
    if (close(fd) != 0) {
        int err = errno;
        (void)unlink(tmp);
        return -err;
    }
    if (rename(tmp, path) != 0) {
        int err = errno;
        (void)unlink(tmp);
        return -err;
    }
    (void)ds_svc_sync_parent_dir(path);
    return 0;
}

int32_t ds_svc_read_file(const uint8_t *path_buf, int32_t path_len, uint8_t *out, int32_t cap) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -EINVAL;
    if (!out || cap <= 0) return -EINVAL;
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return -errno;
    int32_t total = 0;
    while (total < cap) {
        ssize_t r = read(fd, out + total, (size_t)(cap - total));
        if (r < 0) {
            if (errno == EINTR) continue;
            int err = errno;
            close(fd);
            return -err;
        }
        if (r == 0) break;
        total += (int32_t)r;
    }
    close(fd);
    return total;
}

int32_t ds_svc_file_exists(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return 0;
    struct stat st;
    return lstat(path, &st) == 0 ? 1 : 0;
}

int32_t ds_svc_remove_sqlite_files(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -EINVAL;
    (void)unlink(path);
    char side[PATH_MAX];
    if (snprintf(side, sizeof(side), "%s-wal", path) < (int)sizeof(side)) (void)unlink(side);
    if (snprintf(side, sizeof(side), "%s-shm", path) < (int)sizeof(side)) (void)unlink(side);
    return 0;
}

/* ============================================================================
 * SQLite3 WAL/FULL Control Store (isolated handle table)
 * ============================================================================ */

#define DS_SVC_MAX_DBS 64
#define DS_SVC_MAX_STMTS 256

static sqlite3 *ds_svc_dbs[DS_SVC_MAX_DBS];
static uint64_t ds_svc_db_gen[DS_SVC_MAX_DBS];
static sqlite3_stmt *ds_svc_stmts[DS_SVC_MAX_STMTS];
static int ds_svc_stmt_db[DS_SVC_MAX_STMTS];
static uint64_t ds_svc_stmt_gen[DS_SVC_MAX_STMTS];
static pthread_mutex_t ds_svc_sql_mutex = PTHREAD_MUTEX_INITIALIZER;

static int64_t ds_svc_pack_handle(int slot, uint64_t gen) {
    return (int64_t)(((gen & 0x7FFFFFFFFFFFULL) << 16) | (uint64_t)(slot & 0xFFFF));
}

static int ds_svc_unpack_db(int64_t h) {
    if (h <= 0) return -1;
    int slot = (int)((uint64_t)h & 0xFFFFULL);
    uint64_t gen = ((uint64_t)h >> 16) & 0x7FFFFFFFFFFFULL;
    if (slot < 0 || slot >= DS_SVC_MAX_DBS) return -1;
    if (!ds_svc_dbs[slot] || ds_svc_db_gen[slot] != gen) return -1;
    return slot;
}

static int ds_svc_unpack_stmt(int64_t h) {
    if (h <= 0) return -1;
    int slot = (int)((uint64_t)h & 0xFFFFULL);
    uint64_t gen = ((uint64_t)h >> 16) & 0x7FFFFFFFFFFFULL;
    if (slot < 0 || slot >= DS_SVC_MAX_STMTS) return -1;
    if (!ds_svc_stmts[slot] || ds_svc_stmt_gen[slot] != gen) return -1;
    return slot;
}

int64_t ds_svc_db_open(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_svc_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    sqlite3 *db = NULL;
    int flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX;
    if (sqlite3_open_v2(path, &db, flags, NULL) != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return -1;
    }
    sqlite3_busy_timeout(db, 5000);
    const char *init_sql =
        "PRAGMA journal_mode=WAL;"
        "PRAGMA synchronous=FULL;"
        "PRAGMA foreign_keys=ON;";
    if (sqlite3_exec(db, init_sql, NULL, NULL, NULL) != SQLITE_OK) {
        sqlite3_close(db);
        return -1;
    }
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int slot = -1;
    for (int i = 0; i < DS_SVC_MAX_DBS; i++) {
        if (!ds_svc_dbs[i]) {
            slot = i;
            break;
        }
    }
    if (slot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        sqlite3_close(db);
        return -1;
    }
    ds_svc_dbs[slot] = db;
    ds_svc_db_gen[slot] = ds_svc_db_gen[slot] + 1ULL;
    if (ds_svc_db_gen[slot] == 0ULL) ds_svc_db_gen[slot] = 1ULL;
    int64_t handle = ds_svc_pack_handle(slot, ds_svc_db_gen[slot]);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return handle;
}

int32_t ds_svc_db_close(int64_t db_handle) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int slot = ds_svc_unpack_db(db_handle);
    if (slot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    for (int i = 0; i < DS_SVC_MAX_STMTS; i++) {
        if (ds_svc_stmts[i] && ds_svc_stmt_db[i] == slot) {
            sqlite3_finalize(ds_svc_stmts[i]);
            ds_svc_stmts[i] = NULL;
            ds_svc_stmt_db[i] = -1;
            ds_svc_stmt_gen[i]++;
        }
    }
    sqlite3 *db = ds_svc_dbs[slot];
    ds_svc_dbs[slot] = NULL;
    ds_svc_db_gen[slot]++;
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return sqlite3_close_v2(db) == SQLITE_OK ? 0 : -1;
}

int32_t ds_svc_db_exec(int64_t db_handle, const uint8_t *sql_buf, int32_t sql_len) {
    if (!sql_buf || sql_len <= 0) return -1;
    char *sql = (char *)malloc((size_t)sql_len + 1);
    if (!sql) return -1;
    memcpy(sql, sql_buf, (size_t)sql_len);
    sql[sql_len] = '\0';

    pthread_mutex_lock(&ds_svc_sql_mutex);
    int slot = ds_svc_unpack_db(db_handle);
    if (slot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        free(sql);
        return -1;
    }
    sqlite3 *db = ds_svc_dbs[slot];
    int rc = sqlite3_exec(db, sql, NULL, NULL, NULL);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    free(sql);
    return rc == SQLITE_OK ? 0 : -rc;
}

int64_t ds_svc_db_prepare(int64_t db_handle, const uint8_t *sql_buf, int32_t sql_len) {
    if (!sql_buf || sql_len <= 0) return -1;
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int dslot = ds_svc_unpack_db(db_handle);
    if (dslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int sslot = -1;
    for (int i = 0; i < DS_SVC_MAX_STMTS; i++) {
        if (!ds_svc_stmts[i]) {
            sslot = i;
            break;
        }
    }
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(ds_svc_dbs[dslot], (const char *)sql_buf, sql_len, &stmt, NULL);
    if (rc != SQLITE_OK || !stmt) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    ds_svc_stmts[sslot] = stmt;
    ds_svc_stmt_db[sslot] = dslot;
    ds_svc_stmt_gen[sslot]++;
    if (ds_svc_stmt_gen[sslot] == 0ULL) ds_svc_stmt_gen[sslot] = 1ULL;
    int64_t h = ds_svc_pack_handle(sslot, ds_svc_stmt_gen[sslot]);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return h;
}

int32_t ds_svc_db_bind_text(int64_t stmt_handle, int32_t idx, const uint8_t *val, int32_t len) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int rc = sqlite3_bind_text(
        ds_svc_stmts[sslot],
        idx,
        val ? (const char *)val : "",
        len,
        SQLITE_TRANSIENT
    );
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return rc == SQLITE_OK ? 0 : -rc;
}

int32_t ds_svc_db_bind_blob(int64_t stmt_handle, int32_t idx, const uint8_t *val, int32_t len) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int rc = sqlite3_bind_blob(
        ds_svc_stmts[sslot],
        idx,
        val ? (const void *)val : (const void *)"",
        len,
        SQLITE_TRANSIENT
    );
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return rc == SQLITE_OK ? 0 : -rc;
}

int32_t ds_svc_db_bind_int64(int64_t stmt_handle, int32_t idx, int64_t val) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int rc = sqlite3_bind_int64(ds_svc_stmts[sslot], idx, (sqlite3_int64)val);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return rc == SQLITE_OK ? 0 : -rc;
}

int32_t ds_svc_db_step(int64_t stmt_handle) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int rc = sqlite3_step(ds_svc_stmts[sslot]);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    if (rc == SQLITE_ROW) return 100;
    if (rc == SQLITE_DONE) return 101;
    return -rc;
}

int64_t ds_svc_db_col_int64(int64_t stmt_handle, int32_t col) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return 0;
    }
    int64_t v = (int64_t)sqlite3_column_int64(ds_svc_stmts[sslot], col);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return v;
}

int32_t ds_svc_db_col_bytes_len(int64_t stmt_handle, int32_t col) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int n = sqlite3_column_bytes(ds_svc_stmts[sslot], col);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return (int32_t)n;
}

int32_t ds_svc_db_col_bytes(int64_t stmt_handle, int32_t col, uint8_t *out, int32_t cap) {
    if (!out || cap < 0) return -1;
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    const void *ptr = sqlite3_column_blob(ds_svc_stmts[sslot], col);
    int n = sqlite3_column_bytes(ds_svc_stmts[sslot], col);
    if (n > cap) n = cap;
    if (ptr && n > 0) {
        memcpy(out, ptr, (size_t)n);
    }
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return (int32_t)n;
}

int32_t ds_svc_db_finalize(int64_t stmt_handle) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int sslot = ds_svc_unpack_stmt(stmt_handle);
    if (sslot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int rc = sqlite3_finalize(ds_svc_stmts[sslot]);
    ds_svc_stmts[sslot] = NULL;
    ds_svc_stmt_db[sslot] = -1;
    ds_svc_stmt_gen[sslot]++;
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return rc == SQLITE_OK ? 0 : -rc;
}

int32_t ds_svc_db_changes(int64_t db_handle) {
    pthread_mutex_lock(&ds_svc_sql_mutex);
    int slot = ds_svc_unpack_db(db_handle);
    if (slot < 0) {
        pthread_mutex_unlock(&ds_svc_sql_mutex);
        return -1;
    }
    int n = sqlite3_changes(ds_svc_dbs[slot]);
    pthread_mutex_unlock(&ds_svc_sql_mutex);
    return (int32_t)n;
}
