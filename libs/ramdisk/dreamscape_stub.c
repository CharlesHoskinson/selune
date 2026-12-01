/*
 * Native C-FFI substrate for Dreamscape (`hoskinson/agentic_ramdisk`).
 * Provides SQLite3 (WAL, FTS5, Online Backup API), Linux host telemetry
 * (`statvfs`, `statfs`, `clock_gettime`), durable atomic filesystem ops
 * (`fsync`, directory sync, atomic rename), and argv-only subprocess execution.
 */

#define _GNU_SOURCE
#define _DEFAULT_SOURCE

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <moonbit.h>
#include <linux/magic.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/statvfs.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#define DS_MAX_DBS 64
#define DS_MAX_STMTS 256
#define DS_DEFAULT_BUSY_TIMEOUT_MS 15000
#define DS_DEADLINE_MAX_BUSY_TIMEOUT_MS 250
#define DS_SQL_DESERIALIZE_MAX_BYTES (256ULL * 1024ULL * 1024ULL)

static sqlite3 *ds_dbs[DS_MAX_DBS];
static char ds_db_err[DS_MAX_DBS][1024];
static int64_t ds_db_deadline_ms[DS_MAX_DBS];
static int ds_db_is_pinned_deserialized[DS_MAX_DBS];
static int ds_db_is_bound_file[DS_MAX_DBS];
static uint64_t ds_db_pinned_dev[DS_MAX_DBS];
static uint64_t ds_db_pinned_ino[DS_MAX_DBS];
static uint64_t ds_db_pinned_mnt_id[DS_MAX_DBS];
static sqlite3_stmt *ds_stmts[DS_MAX_STMTS];
static int ds_stmt_db[DS_MAX_STMTS];
static uint64_t ds_db_gen[DS_MAX_DBS];
static uint64_t ds_stmt_gen[DS_MAX_STMTS];
static pthread_mutex_t ds_sql_mutex = PTHREAD_MUTEX_INITIALIZER;

static int ds_validate_rel_path(const char *rel);
static int ds_open_dir_chain_mnt(
    int dirfd,
    char *path,
    uint64_t expected_dev,
    uint64_t expected_mnt_id,
    int create_missing,
    int *is_escape
);

static int ds_fd_mnt_id(int fd, uint64_t *out_mnt_id) {
    if (fd < 0 || !out_mnt_id) return -1;
#ifdef STATX_MNT_ID
    struct statx stx;
    memset(&stx, 0, sizeof(stx));
    if (statx(fd, "", AT_EMPTY_PATH | AT_SYMLINK_NOFOLLOW, STATX_MNT_ID, &stx) == 0 &&
        (stx.stx_mask & STATX_MNT_ID) != 0 &&
        stx.stx_mnt_id != 0) {
        *out_mnt_id = (uint64_t)stx.stx_mnt_id;
        return 0;
    }
#endif
    return -1;
}

static int64_t ds_clock_monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return -1;
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

static int ds_progress_cb(void *ctx) {
    int64_t deadline_ms = *(const int64_t *)ctx;
    if (deadline_ms <= 0) return 0;
    int64_t now_ms = ds_clock_monotonic_ms();
    if (now_ms < 0) return 1;
    return now_ms >= deadline_ms ? 1 : 0;
}

#define DS_SLOT_BITS 16
#define DS_GENERATION_MAX ((uint64_t)INT64_MAX >> DS_SLOT_BITS)

/* The guard covers pointer lookup through the last use of the SQLite object. */
static void ds_unlock_sql(pthread_mutex_t *const *lock) {
    pthread_mutex_unlock(*lock);
}

#define DS_SQL_LOCK                                                    \
    pthread_mutex_lock(&ds_sql_mutex);                                  \
    pthread_mutex_t *const ds_guard __attribute__((cleanup(ds_unlock_sql))) = &ds_sql_mutex

static int64_t ds_handle(uint64_t generation, int slot) {
    return (int64_t)((generation << DS_SLOT_BITS) | (uint64_t)slot);
}

static int ds_lookup_slot(int64_t handle, const uint64_t *generations, int count) {
    if (handle < 0) return -1;
    unsigned slot = (unsigned)((uint64_t)handle & UINT64_C(0xffff));
    if (slot >= (unsigned)count || generations[slot] != ((uint64_t)handle >> DS_SLOT_BITS)) {
        return -1;
    }
    return (int)slot;
}

static int ds_copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0 || (size_t)len >= cap ||
        (len > 0 && (!src || memchr(src, '\0', (size_t)len)))) return -1;
    if (len > 0) memcpy(dst, src, (size_t)len);
    dst[len] = '\0';
    return 0;
}

static void ds_record_err(int db_id, const char *msg) {
    if (db_id < 0 || db_id >= DS_MAX_DBS) return;
    if (!msg) msg = "";
    snprintf(ds_db_err[db_id], sizeof(ds_db_err[db_id]), "%s", msg);
}

/* =========================================================================
 * SQLite3 FFI
 * ========================================================================= */

static int64_t ds_sql_open_impl(
    const uint8_t *path_buf,
    int32_t path_len,
    int32_t read_only,
    int32_t busy_timeout_ms
) {
    DS_SQL_LOCK;
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    int slot = -1;
    for (int i = 0; i < DS_MAX_DBS; i++) {
        if (ds_dbs[i] == NULL && ds_db_gen[i] <= DS_GENERATION_MAX) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;
    sqlite3 *db = NULL;
    int flags = read_only
        ? (SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
        : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX);
    int rc = sqlite3_open_v2(path, &db, flags, NULL);
    if (rc != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return -1;
    }
    int timeout_ms = busy_timeout_ms > 0 ? (int)busy_timeout_ms : DS_DEFAULT_BUSY_TIMEOUT_MS;
    sqlite3_busy_timeout(db, timeout_ms);
    ds_dbs[slot] = db;
    ds_db_err[slot][0] = '\0';
    ds_db_deadline_ms[slot] = 0;
    ds_db_is_pinned_deserialized[slot] = 0;
    ds_db_is_bound_file[slot] = 0;
    ds_db_pinned_dev[slot] = 0;
    ds_db_pinned_ino[slot] = 0;
    ds_db_pinned_mnt_id[slot] = 0;
    return ds_handle(ds_db_gen[slot], slot);
}

static int ds_read_exact_random(void *buf, size_t n) {
    uint8_t *p = (uint8_t *)buf;
    size_t off = 0;
    while (off < n) {
        ssize_t r = getrandom(p + off, n - off, 0);
        if (r < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (r == 0) return -1;
        off += (size_t)r;
    }
    return 0;
}

static int ds_pread_exact(int fd, uint8_t *buf, size_t n, off_t offset) {
    size_t off = 0;
    while (off < n) {
        ssize_t r = pread(fd, buf + off, n - off, offset + (off_t)off);
        if (r < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (r == 0) return -1;
        off += (size_t)r;
    }
    return 0;
}

/*
 * Confined, symlink-refusing SQLite read-write open with live handle-to-inode
 * binding (`N-1`):
 * 1. Walks every directory component from `/` using `openat(..., O_NOFOLLOW | O_CLOEXEC)`
 *    (refusing `.`, `..`, empty segments, and symlinks anywhere in the path).
 * 2. Opens the leaf via `openat(parent_fd, leaf, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600)`,
 *    verifies `S_ISREG(st_mode)`, takes `flock(probe_fd, LOCK_EX)`, and reads `(st_dev, st_ino)`.
 * 3. Opens SQLite via `sqlite3_open_v2(..., SQLITE_OPEN_NOFOLLOW, NULL)`.
 * 4. Writes a fresh 62-bit OS-random `(user_version, application_id)` pair through SQLite,
 *    checkpoints Page 1 to the main DB file via `sqlite3_wal_checkpoint_v2(..., FULL)`, and
 *    verifies those exact 62 random bits at offset 60..71 via `pread(probe_fd, ...)` — proving
 *    SQLite's live OS file descriptor IS literally `probe_fd`'s inode `(st_dev, st_ino)`.
 * 5. Pins `(st_dev, st_ino)` directly on the `SqlDb` slot (`ds_db_is_bound_file = 1`).
 */
MOONBIT_FFI_EXPORT
int64_t ds_sql_open_nofollow_bound(
    const uint8_t *path_buf,
    int32_t path_len,
    int32_t busy_timeout_ms
) {
    DS_SQL_LOCK;
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    if (path[0] != '/' || path[1] == '\0') return -1;
    if (strncmp(path, "file:", 5) == 0 || strcmp(path, ":memory:") == 0) return -1;

    int slot = -1;
    for (int i = 0; i < DS_MAX_DBS; i++) {
        if (ds_dbs[i] == NULL && ds_db_gen[i] <= DS_GENERATION_MAX) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;

    /* Walk every component from `/` with O_NOFOLLOW to refuse symlinks anywhere in `path`. */
    char walk_buf[PATH_MAX];
    memcpy(walk_buf, path, strlen(path) + 1);
    char *slash = strrchr(walk_buf, '/');
    if (!slash || slash[1] == '\0') return -1;
    const char *leaf = slash + 1;
    if (strcmp(leaf, ".") == 0 || strcmp(leaf, "..") == 0) return -1;
    *slash = '\0';

    int dir_fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (dir_fd < 0) return -1;
    char *p = walk_buf + 1;
    while (*p != '\0') {
        while (*p == '/') p++;
        if (*p == '\0') break;
        char *seg = p;
        while (*p != '\0' && *p != '/') p++;
        char saved = *p;
        *p = '\0';
        if (strcmp(seg, ".") == 0 || strcmp(seg, "..") == 0) {
            close(dir_fd);
            return -1;
        }
        int next_fd = openat(dir_fd, seg, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        close(dir_fd);
        if (next_fd < 0) return -1;
        dir_fd = next_fd;
        if (saved == '/') p++;
    }

    int probe_fd = openat(dir_fd, leaf, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    close(dir_fd);
    if (probe_fd < 0) return -1;

    while (flock(probe_fd, LOCK_EX) != 0) {
        if (errno != EINTR) {
            close(probe_fd);
            return -1;
        }
    }
    struct stat st;
    if (fstat(probe_fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_dev == 0 || st.st_ino == 0) {
        flock(probe_fd, LOCK_UN);
        close(probe_fd);
        return -1;
    }

    sqlite3 *db = NULL;
    int flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_NOFOLLOW;
    int rc = sqlite3_open_v2(path, &db, flags, NULL);
    if (rc != SQLITE_OK || !db) {
        if (db) sqlite3_close(db);
        flock(probe_fd, LOCK_UN);
        close(probe_fd);
        return -1;
    }
    int timeout_ms = busy_timeout_ms > 0 ? (int)busy_timeout_ms : DS_DEFAULT_BUSY_TIMEOUT_MS;
    sqlite3_busy_timeout(db, timeout_ms);

    uint32_t rnd[2] = {0, 0};
    if (ds_read_exact_random(rnd, sizeof(rnd)) != 0) {
        sqlite3_close(db);
        flock(probe_fd, LOCK_UN);
        close(probe_fd);
        return -1;
    }
    uint32_t tok_uv = rnd[0] & 0x7FFFFFFFU;
    if (tok_uv == 0U) tok_uv = 1U;
    uint32_t tok_app = rnd[1] & 0x7FFFFFFFU;
    if (tok_app == 0U) tok_app = 1U;
    char pragma_sql[256];
    snprintf(
        pragma_sql,
        sizeof(pragma_sql),
        "PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA user_version=%u; PRAGMA application_id=%u;",
        tok_uv,
        tok_app
    );
    rc = sqlite3_exec(db, pragma_sql, NULL, NULL, NULL);
    if (rc != SQLITE_OK) {
        sqlite3_close(db);
        flock(probe_fd, LOCK_UN);
        close(probe_fd);
        return -1;
    }
    int n_log = 0, n_ckpt = 0;
    rc = sqlite3_wal_checkpoint_v2(db, "main", SQLITE_CHECKPOINT_FULL, &n_log, &n_ckpt);
    if (rc != SQLITE_OK || n_ckpt < n_log) {
        sqlite3_close(db);
        flock(probe_fd, LOCK_UN);
        close(probe_fd);
        return -1;
    }
    uint8_t hdr[12];
    if (ds_pread_exact(probe_fd, hdr, sizeof(hdr), 60) != 0) {
        sqlite3_close(db);
        flock(probe_fd, LOCK_UN);
        close(probe_fd);
        return -1;
    }
    uint32_t obs_uv = ((uint32_t)hdr[0] << 24) | ((uint32_t)hdr[1] << 16) | ((uint32_t)hdr[2] << 8) | (uint32_t)hdr[3];
    uint32_t obs_app = ((uint32_t)hdr[8] << 24) | ((uint32_t)hdr[9] << 16) | ((uint32_t)hdr[10] << 8) | (uint32_t)hdr[11];
    flock(probe_fd, LOCK_UN);
    close(probe_fd);
    if (obs_uv != tok_uv || obs_app != tok_app) {
        sqlite3_close(db);
        return -1;
    }

    ds_dbs[slot] = db;
    ds_db_err[slot][0] = '\0';
    ds_db_deadline_ms[slot] = 0;
    ds_db_is_pinned_deserialized[slot] = 0;
    ds_db_is_bound_file[slot] = 1;
    ds_db_pinned_dev[slot] = (uint64_t)st.st_dev;
    ds_db_pinned_ino[slot] = (uint64_t)st.st_ino;
    ds_db_pinned_mnt_id[slot] = 0;
    return ds_handle(ds_db_gen[slot], slot);
}

MOONBIT_FFI_EXPORT
int64_t ds_sql_open(const uint8_t *path_buf, int32_t path_len, int32_t read_only) {
    return ds_sql_open_impl(path_buf, path_len, read_only, DS_DEFAULT_BUSY_TIMEOUT_MS);
}

MOONBIT_FFI_EXPORT
int64_t ds_sql_open_with_timeout(
    const uint8_t *path_buf,
    int32_t path_len,
    int32_t read_only,
    int32_t busy_timeout_ms
) {
    if (busy_timeout_ms <= 0) return -1;
    return ds_sql_open_impl(path_buf, path_len, read_only, busy_timeout_ms);
}

/*
 * Opens a read-only SQLite projection via verified `openat` + `sqlite3_deserialize`:
 * 1. Verifies `mount_dirfd` via `fstat`, optional `fstatfs(TMPFS_MAGIC)`, and
 *    `statx(..., STATX_MNT_ID)` against `expected_dev_id` & `expected_mnt_id`.
 * 2. Walks `rel` with `O_NOFOLLOW` enforcing both `st_dev` and `mnt_id` at every step.
 * 3. Opens the leaf with `openat(..., O_RDONLY | O_NOFOLLOW | O_CLOEXEC)` and verifies
 *    `fstat(S_ISREG, mode 0400 when tmpfs, st_dev)`, optional `fstatfs(TMPFS_MAGIC)`,
 *    and `statx(mnt_id)` on that exact file descriptor.
 * 4. Reads exact `st_size` bytes (bounded by `DS_SQL_DESERIALIZE_MAX_BYTES`, failing closed
 *    on short read, trailing bytes, or mid-read mutation), closes `file_fd`, opens `:memory:`,
 *    and attaches the verified bytes via `sqlite3_deserialize(..., FREEONCLOSE | READONLY)`.
 * 5. Zero pathname is EVER passed to SQLite; `ds_sql_file_dev_id` and `ds_sql_file_mnt_id`
 *    return the immutable verified `(dev_id, mnt_id)` ONLY for pinned deserialized handles.
 */
MOONBIT_FFI_EXPORT
int64_t ds_sql_open_readonly_at_dirfd(
    int32_t mount_dirfd,
    const uint8_t *rel_buf,
    int32_t rel_len,
    int64_t expected_dev_id,
    int64_t expected_mnt_id,
    int32_t require_tmpfs,
    int32_t busy_timeout_ms
) {
    DS_SQL_LOCK;
    char rel[PATH_MAX];
    if (mount_dirfd < 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0 ||
        ds_validate_rel_path(rel) != 0) {
        return -1;
    }
    struct stat base_st;
    struct statfs base_fs;
    uint64_t base_mnt = 0;
    if (fstat(mount_dirfd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) return -1;
    if (expected_dev_id > 0 && (uint64_t)base_st.st_dev != (uint64_t)expected_dev_id) return -1;
    if (require_tmpfs) {
        if (fstatfs(mount_dirfd, &base_fs) != 0 || base_fs.f_type != TMPFS_MAGIC) return -1;
    }
    if (ds_fd_mnt_id(mount_dirfd, &base_mnt) != 0) return -1;
    if (expected_mnt_id > 0 && base_mnt != (uint64_t)expected_mnt_id) return -1;
    uint64_t base_dev = (uint64_t)base_st.st_dev;

    int slot = -1;
    for (int i = 0; i < DS_MAX_DBS; i++) {
        if (ds_dbs[i] == NULL && ds_db_gen[i] <= DS_GENERATION_MAX) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;

    int parent_fd = -1;
    int close_parent = 0;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        int is_escape = 0;
        parent_fd = ds_open_dir_chain_mnt(mount_dirfd, rel, base_dev, base_mnt, 0, &is_escape);
        if (parent_fd < 0) return -1;
        close_parent = 1;
    } else {
        parent_fd = mount_dirfd;
    }

    int file_fd = openat(parent_fd, leaf, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (close_parent) close(parent_fd);
    if (file_fd < 0) return -1;

    struct stat fst;
    struct statfs ffs;
    uint64_t file_mnt = 0;
    if (fstat(file_fd, &fst) != 0 ||
        !S_ISREG(fst.st_mode) ||
        (uint64_t)fst.st_dev != base_dev ||
        ds_fd_mnt_id(file_fd, &file_mnt) != 0 ||
        file_mnt != base_mnt) {
        close(file_fd);
        return -1;
    }
    if (require_tmpfs) {
        if (fstatfs(file_fd, &ffs) != 0 || ffs.f_type != TMPFS_MAGIC) {
            close(file_fd);
            return -1;
        }
        /* Hydrated tmpfs projections are sealed owner-only 0400 read-only; refuse any other mode. */
        if ((fst.st_mode & 0777) != 0400) {
            close(file_fd);
            return -1;
        }
    }
    if (fst.st_size < 100 || (uint64_t)fst.st_size > DS_SQL_DESERIALIZE_MAX_BYTES) {
        close(file_fd);
        return -1;
    }

    uint64_t file_sz = (uint64_t)fst.st_size;
    /* Allocate +32 zero-padded guard bytes per SQLite sqlite3_deserialize guidance. */
    unsigned char *buf = (unsigned char *)sqlite3_malloc64((sqlite3_uint64)(file_sz + 32ULL));
    if (!buf) {
        close(file_fd);
        return -1;
    }
    memset(buf + file_sz, 0, 32);

    uint64_t total_read = 0;
    while (total_read < file_sz) {
        size_t want = (size_t)(file_sz - total_read);
        if (want > (1U << 24)) want = (1U << 24);
        ssize_t r = read(file_fd, buf + total_read, want);
        if (r < 0) {
            if (errno == EINTR) continue;
            sqlite3_free(buf);
            close(file_fd);
            return -1;
        }
        if (r == 0) {
            /* Short read: file shrank or truncated mid-read -> fail closed. */
            sqlite3_free(buf);
            close(file_fd);
            return -1;
        }
        total_read += (uint64_t)r;
    }

    /* Fail closed if any extra trailing byte exists beyond verified st_size. */
    unsigned char extra = 0;
    ssize_t tail_r;
    do {
        tail_r = read(file_fd, &extra, 1);
    } while (tail_r < 0 && errno == EINTR);
    if (tail_r != 0) {
        sqlite3_free(buf);
        close(file_fd);
        return -1;
    }

    /* Confirm file metadata on the exact same fd did not mutate during read. */
    struct stat fst_after;
    if (fstat(file_fd, &fst_after) != 0 ||
        !S_ISREG(fst_after.st_mode) ||
        fst_after.st_dev != fst.st_dev ||
        fst_after.st_ino != fst.st_ino ||
        fst_after.st_size != fst.st_size ||
        fst_after.st_mtim.tv_sec != fst.st_mtim.tv_sec ||
        fst_after.st_mtim.tv_nsec != fst.st_mtim.tv_nsec) {
        sqlite3_free(buf);
        close(file_fd);
        return -1;
    }
    close(file_fd);

    /* Require valid standalone rollback-journal SQLite3 header; reject tampered WAL headers. */
    if (memcmp(buf, "SQLite format 3\0", 16) != 0 || buf[18] == 2 || buf[19] == 2) {
        sqlite3_free(buf);
        return -1;
    }

    /* Open pure in-memory SQLite connection (ZERO pathname resolution) and attach exact bytes. */
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(
        ":memory:",
        &db,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_MEMORY | SQLITE_OPEN_FULLMUTEX,
        NULL
    );
    if (rc != SQLITE_OK || !db) {
        if (db) sqlite3_close(db);
        sqlite3_free(buf);
        return -1;
    }
    rc = sqlite3_deserialize(
        db,
        "main",
        buf,
        (sqlite3_int64)file_sz,
        (sqlite3_int64)file_sz,
        SQLITE_DESERIALIZE_FREEONCLOSE | SQLITE_DESERIALIZE_READONLY
    );
    if (rc != SQLITE_OK) {
        /* SQLITE_DESERIALIZE_FREEONCLOSE transfers ownership of buf even on failure. */
        sqlite3_close(db);
        return -1;
    }
    int timeout_ms = busy_timeout_ms > 0 ? (int)busy_timeout_ms : DS_DEFAULT_BUSY_TIMEOUT_MS;
    sqlite3_busy_timeout(db, timeout_ms);
    ds_dbs[slot] = db;
    ds_db_err[slot][0] = '\0';
    ds_db_deadline_ms[slot] = 0;
    ds_db_is_pinned_deserialized[slot] = 1;
    ds_db_is_bound_file[slot] = 0;
    ds_db_pinned_dev[slot] = (uint64_t)fst.st_dev;
    ds_db_pinned_ino[slot] = (uint64_t)fst.st_ino;
    ds_db_pinned_mnt_id[slot] = file_mnt;
    return ds_handle(ds_db_gen[slot], slot);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_set_busy_timeout(int64_t db_id_handle, int32_t busy_timeout_ms) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id] || busy_timeout_ms < 0) {
        return SQLITE_MISUSE;
    }
    return sqlite3_busy_timeout(ds_dbs[db_id], (int)busy_timeout_ms);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_close(int64_t db_id_handle) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return -1;
    for (int i = 0; i < DS_MAX_STMTS; i++) {
        if (ds_stmts[i] && ds_stmt_db[i] == (int)db_id) {
            sqlite3_finalize(ds_stmts[i]);
            ds_stmts[i] = NULL;
            ds_stmt_db[i] = -1;
            ds_stmt_gen[i]++;
        }
    }
    ds_db_deadline_ms[db_id] = 0;
    sqlite3_progress_handler(ds_dbs[db_id], 0, NULL, NULL);
    int rc = sqlite3_close_v2(ds_dbs[db_id]);
    if (rc != SQLITE_OK) return rc;
    ds_dbs[db_id] = NULL;
    ds_db_err[db_id][0] = '\0';
    ds_db_is_pinned_deserialized[db_id] = 0;
    ds_db_is_bound_file[db_id] = 0;
    ds_db_pinned_dev[db_id] = 0;
    ds_db_pinned_ino[db_id] = 0;
    ds_db_pinned_mnt_id[db_id] = 0;
    ds_db_gen[db_id]++;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_set_deadline_ms(int64_t db_id_handle, int64_t deadline_mono_ms) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return SQLITE_MISUSE;
    if (deadline_mono_ms <= 0) {
        ds_db_deadline_ms[db_id] = 0;
        sqlite3_progress_handler(ds_dbs[db_id], 0, NULL, NULL);
        sqlite3_busy_timeout(ds_dbs[db_id], DS_DEFAULT_BUSY_TIMEOUT_MS);
        return SQLITE_OK;
    }
    ds_db_deadline_ms[db_id] = deadline_mono_ms;
    int64_t now_ms = ds_clock_monotonic_ms();
    int64_t rem_ms = (now_ms >= 0 && deadline_mono_ms > now_ms)
        ? (deadline_mono_ms - now_ms)
        : 1;
    if (rem_ms < 1) rem_ms = 1;
    if (rem_ms > DS_DEADLINE_MAX_BUSY_TIMEOUT_MS) {
        rem_ms = DS_DEADLINE_MAX_BUSY_TIMEOUT_MS;
    }
    sqlite3_busy_timeout(ds_dbs[db_id], (int)rem_ms);
    sqlite3_progress_handler(
        ds_dbs[db_id],
        1000,
        ds_progress_cb,
        &ds_db_deadline_ms[db_id]
    );
    return SQLITE_OK;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_clear_deadline(int64_t db_id_handle) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return SQLITE_MISUSE;
    ds_db_deadline_ms[db_id] = 0;
    sqlite3_progress_handler(ds_dbs[db_id], 0, NULL, NULL);
    sqlite3_busy_timeout(ds_dbs[db_id], DS_DEFAULT_BUSY_TIMEOUT_MS);
    return SQLITE_OK;
}

MOONBIT_FFI_EXPORT
int64_t ds_sql_file_dev_id(int64_t db_id_handle) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return -1;
    if (!ds_db_is_pinned_deserialized[db_id] || ds_db_pinned_dev[db_id] == 0) return -1;
    const char *fname = sqlite3_db_filename(ds_dbs[db_id], "main");
    if (fname != NULL && fname[0] != '\0') return -1;
    return (int64_t)ds_db_pinned_dev[db_id];
}

MOONBIT_FFI_EXPORT
int64_t ds_sql_file_mnt_id(int64_t db_id_handle) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return -1;
    if (!ds_db_is_pinned_deserialized[db_id] || ds_db_pinned_mnt_id[db_id] == 0) return -1;
    const char *fname = sqlite3_db_filename(ds_dbs[db_id], "main");
    if (fname != NULL && fname[0] != '\0') return -1;
    return (int64_t)ds_db_pinned_mnt_id[db_id];
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_bound_file_dev_ino(int64_t db_id_handle, int64_t *out2) {
    DS_SQL_LOCK;
    if (!out2) return -1;
    out2[0] = 0;
    out2[1] = 0;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return -1;
    if (!ds_db_is_bound_file[db_id] || ds_db_pinned_dev[db_id] == 0 || ds_db_pinned_ino[db_id] == 0) {
        return -1;
    }
    out2[0] = (int64_t)ds_db_pinned_dev[db_id];
    out2[1] = (int64_t)ds_db_pinned_ino[db_id];
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_db_filename(int64_t db_id_handle, uint8_t *out_buf, int32_t cap) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id] || !out_buf || cap <= 0) {
        return -1;
    }
    const char *fname = sqlite3_db_filename(ds_dbs[db_id], "main");
    if (!fname || fname[0] == '\0') return 0;
    size_t len = strlen(fname);
    if (len > (size_t)cap) len = (size_t)cap;
    memcpy(out_buf, fname, len);
    return (int32_t)len;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_in_transaction(int64_t db_id_handle) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return -1;
    return sqlite3_get_autocommit(ds_dbs[db_id]) == 0 ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_exec(int64_t db_id_handle, const uint8_t *sql_buf, int32_t sql_len) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return SQLITE_MISUSE;
    if (sql_len < 0 || (sql_len > 0 && memchr(sql_buf, 0, (size_t)sql_len))) return SQLITE_MISUSE;
    size_t n = (size_t)sql_len;
    char *sql = (char *)malloc(n + 1);
    if (!sql) return SQLITE_NOMEM;
    if (n > 0) memcpy(sql, sql_buf, n);
    sql[n] = '\0';
    char *errmsg = NULL;
    int rc = sqlite3_exec(ds_dbs[db_id], sql, NULL, NULL, &errmsg);
    free(sql);
    if (errmsg) {
        ds_record_err((int)db_id, errmsg);
        sqlite3_free(errmsg);
    } else if (rc != SQLITE_OK) {
        ds_record_err((int)db_id, sqlite3_errmsg(ds_dbs[db_id]));
    } else {
        ds_db_err[db_id][0] = '\0';
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int64_t ds_sql_prepare(int64_t db_id_handle, const uint8_t *sql_buf, int32_t sql_len) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return -1;
    if (sql_len <= 0 || memchr(sql_buf, 0, (size_t)sql_len)) return -1;
    int slot = -1;
    for (int i = 0; i < DS_MAX_STMTS; i++) {
        if (ds_stmts[i] == NULL && ds_stmt_gen[i] <= DS_GENERATION_MAX) {
            slot = i;
            break;
        }
    }
    if (slot < 0) return -1;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(
        ds_dbs[db_id],
        (const char *)sql_buf,
        sql_len,
        &stmt,
        NULL
    );
    if (rc != SQLITE_OK || !stmt) {
        ds_record_err((int)db_id, sqlite3_errmsg(ds_dbs[db_id]));
        return -1;
    }
    ds_stmts[slot] = stmt;
    ds_stmt_db[slot] = (int)db_id;
    return ds_handle(ds_stmt_gen[slot], slot);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_finalize(int64_t stmt_id_handle) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return -1;
    int rc = sqlite3_finalize(ds_stmts[stmt_id]);
    ds_stmts[stmt_id] = NULL;
    ds_stmt_db[stmt_id] = -1;
    ds_stmt_gen[stmt_id]++;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_reset(int64_t stmt_id_handle) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return -1;
    int rc = sqlite3_reset(ds_stmts[stmt_id]);
    sqlite3_clear_bindings(ds_stmts[stmt_id]);
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_bind_text(int64_t stmt_id_handle, int32_t idx, const uint8_t *val_buf, int32_t val_len) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_text(
        ds_stmts[stmt_id],
        idx,
        (const char *)val_buf,
        val_len < 0 ? 0 : val_len,
        SQLITE_TRANSIENT
    );
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_bind_blob(int64_t stmt_id_handle, int32_t idx, const uint8_t *val_buf, int32_t val_len) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_blob(
        ds_stmts[stmt_id],
        idx,
        val_buf,
        val_len < 0 ? 0 : val_len,
        SQLITE_TRANSIENT
    );
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_bind_int64(int64_t stmt_id_handle, int32_t idx, int64_t val) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_int64(ds_stmts[stmt_id], idx, (sqlite3_int64)val);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_bind_double(int64_t stmt_id_handle, int32_t idx, double val) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_double(ds_stmts[stmt_id], idx, val);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_bind_null(int64_t stmt_id_handle, int32_t idx) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_MISUSE;
    return sqlite3_bind_null(ds_stmts[stmt_id], idx);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_step(int64_t stmt_id_handle) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_MISUSE;
    int rc = sqlite3_step(ds_stmts[stmt_id]);
    int db_id = ds_stmt_db[stmt_id];
    if (rc != SQLITE_ROW && rc != SQLITE_DONE && db_id >= 0 && db_id < DS_MAX_DBS && ds_dbs[db_id]) {
        ds_record_err(db_id, sqlite3_errmsg(ds_dbs[db_id]));
    }
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_col_type(int64_t stmt_id_handle, int32_t col) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return SQLITE_NULL;
    return sqlite3_column_type(ds_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int64_t ds_sql_col_int64(int64_t stmt_id_handle, int32_t col) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return 0;
    return (int64_t)sqlite3_column_int64(ds_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
double ds_sql_col_double(int64_t stmt_id_handle, int32_t col) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return 0.0;
    return sqlite3_column_double(ds_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_col_bytes_len(int64_t stmt_id_handle, int32_t col) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return 0;
    return sqlite3_column_bytes(ds_stmts[stmt_id], col);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_col_text(int64_t stmt_id_handle, int32_t col, uint8_t *out_buf, int32_t out_cap) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return 0;
    const unsigned char *txt = sqlite3_column_text(ds_stmts[stmt_id], col);
    if (!txt) return 0;
    int32_t len = sqlite3_column_bytes(ds_stmts[stmt_id], col);
    if (len > out_cap) len = out_cap;
    if (len > 0) memcpy(out_buf, txt, (size_t)len);
    return len;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_col_blob(int64_t stmt_id_handle, int32_t col, uint8_t *out_buf, int32_t out_cap) {
    DS_SQL_LOCK;
    int stmt_id = ds_lookup_slot(stmt_id_handle, ds_stmt_gen, DS_MAX_STMTS);
    if (stmt_id < 0 || stmt_id >= DS_MAX_STMTS || !ds_stmts[stmt_id]) return 0;
    const void *blob = sqlite3_column_blob(ds_stmts[stmt_id], col);
    if (!blob) return 0;
    int32_t len = sqlite3_column_bytes(ds_stmts[stmt_id], col);
    if (len > out_cap) len = out_cap;
    if (len > 0) memcpy(out_buf, blob, (size_t)len);
    return len;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_changes(int64_t db_id_handle) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || db_id >= DS_MAX_DBS || !ds_dbs[db_id]) return 0;
    return sqlite3_changes(ds_dbs[db_id]);
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_errmsg(int64_t db_id_handle, uint8_t *out_buf, int32_t out_cap) {
    DS_SQL_LOCK;
    int db_id = ds_lookup_slot(db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (db_id < 0 || !ds_dbs[db_id] || out_cap < 0) return 0;
    const char *msg = ds_db_err[db_id];
    if (!msg[0] && ds_dbs[db_id]) msg = sqlite3_errmsg(ds_dbs[db_id]);
    if (!msg) return 0;
    int32_t len = (int32_t)strlen(msg);
    if (len > out_cap) len = out_cap;
    if (len > 0) memcpy(out_buf, msg, (size_t)len);
    return len;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_backup_to_file(int64_t src_db_id_handle, const uint8_t *dst_buf, int32_t dst_len) {
    DS_SQL_LOCK;
    int src_db_id = ds_lookup_slot(src_db_id_handle, ds_db_gen, DS_MAX_DBS);
    if (src_db_id < 0 || src_db_id >= DS_MAX_DBS || !ds_dbs[src_db_id]) return SQLITE_MISUSE;
    char dst_path[PATH_MAX];
    if (ds_copy_cstr(dst_buf, dst_len, dst_path, sizeof(dst_path)) != 0) return SQLITE_CANTOPEN;
    sqlite3 *dst_db = NULL;
    int rc = sqlite3_open_v2(
        dst_path,
        &dst_db,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
        NULL
    );
    if (rc != SQLITE_OK || !dst_db) {
        if (dst_db) sqlite3_close(dst_db);
        ds_record_err((int)src_db_id, "failed to open backup destination db");
        return rc != SQLITE_OK ? rc : SQLITE_CANTOPEN;
    }
    sqlite3_backup *bk = sqlite3_backup_init(dst_db, "main", ds_dbs[src_db_id], "main");
    if (!bk) {
        ds_record_err((int)src_db_id, sqlite3_errmsg(dst_db));
        sqlite3_close(dst_db);
        return SQLITE_ERROR;
    }
    /* Retry transient locks from other SQLite connections for at most 200 ms. */
    for (unsigned retries = 0;; retries++) {
        rc = sqlite3_backup_step(bk, -1);
        if ((rc != SQLITE_BUSY && rc != SQLITE_LOCKED) || retries == 20) break;
        sqlite3_sleep(10);
    }
    int finish_rc = sqlite3_backup_finish(bk);
    sqlite3_close(dst_db);
    if (rc != SQLITE_DONE) {
        ds_record_err((int)src_db_id, "sqlite3_backup_step incomplete");
        return rc;
    }
    return finish_rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_libversion_num(void) {
    return sqlite3_libversion_number();
}

MOONBIT_FFI_EXPORT
int32_t ds_sql_has_fts5(void) {
    return sqlite3_compileoption_used("ENABLE_FTS5") ? 1 : 0;
}

/* =========================================================================
 * Clocks, Host Telemetry & Filesystem Durability Primitives
 * ========================================================================= */

MOONBIT_FFI_EXPORT
int64_t ds_clock_boottime_ms(void) {
    struct timespec ts;
#ifdef CLOCK_BOOTTIME
    if (clock_gettime(CLOCK_BOOTTIME, &ts) == 0) {
        return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
    }
#endif
    if (clock_gettime(CLOCK_MONOTONIC, &ts) == 0) {
        return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
    }
    return 0;
}

MOONBIT_FFI_EXPORT
int64_t ds_clock_monotonic_ns(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) == 0) {
        return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
    }
    return 0;
}

MOONBIT_FFI_EXPORT
int64_t ds_clock_realtime_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_REALTIME, &ts) == 0) {
        return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
    }
    return 0;
}

/*
 * out64 layout (8 x int64):
 * [0] total_bytes
 * [1] free_bytes (bavail * frsize)
 * [2] used_bytes
 * [3] total_inodes
 * [4] free_inodes
 * [5] used_inodes
 * [6] f_type (TMPFS_MAGIC == 0x01021994)
 * [7] st_dev
 */
MOONBIT_FFI_EXPORT
int32_t ds_stat_mount(const uint8_t *path_buf, int32_t path_len, int64_t *out64) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    struct statvfs vfs;
    struct statfs sfs;
    struct stat st;
    if (statvfs(path, &vfs) != 0 || statfs(path, &sfs) != 0 || stat(path, &st) != 0) {
        return -1;
    }
    uint64_t frsize = vfs.f_frsize ? (uint64_t)vfs.f_frsize : (uint64_t)vfs.f_bsize;
    uint64_t total_b = (uint64_t)vfs.f_blocks * frsize;
    uint64_t free_b = (uint64_t)vfs.f_bavail * frsize;
    uint64_t used_b = total_b >= ((uint64_t)vfs.f_bfree * frsize)
        ? total_b - ((uint64_t)vfs.f_bfree * frsize)
        : 0;
    uint64_t total_i = (uint64_t)vfs.f_files;
    uint64_t free_i = (uint64_t)vfs.f_favail;
    uint64_t used_i = total_i >= (uint64_t)vfs.f_ffree ? total_i - (uint64_t)vfs.f_ffree : 0;

    out64[0] = (int64_t)total_b;
    out64[1] = (int64_t)free_b;
    out64[2] = (int64_t)used_b;
    out64[3] = (int64_t)total_i;
    out64[4] = (int64_t)free_i;
    out64[5] = (int64_t)used_i;
    out64[6] = (int64_t)sfs.f_type;
    out64[7] = (int64_t)st.st_dev;
    return 0;
}

MOONBIT_FFI_EXPORT
int64_t ds_stat_mount_id(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return -1;
    }
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) return -1;
    uint64_t mnt_id = 0;
    int rc = ds_fd_mnt_id(fd, &mnt_id);
    close(fd);
    if (rc != 0 || mnt_id == 0) return -1;
    return (int64_t)mnt_id;
}

static int ds_sync_path(const char *path) {
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return -1;
    struct stat st;
    int rc = -1;
    if (fstat(fd, &st) == 0 && (S_ISREG(st.st_mode) || S_ISDIR(st.st_mode))) rc = fsync(fd);
    return close(fd) == 0 ? rc : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_fsync_path(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    return ds_sync_path(path);
}

MOONBIT_FFI_EXPORT
int32_t ds_atomic_rename(
    const uint8_t *src_buf, int32_t src_len,
    const uint8_t *dst_buf, int32_t dst_len
) {
    char src[PATH_MAX];
    char dst[PATH_MAX];
    if (ds_copy_cstr(src_buf, src_len, src, sizeof(src)) != 0 ||
        ds_copy_cstr(dst_buf, dst_len, dst, sizeof(dst)) != 0) return -1;
    return rename(src, dst);
}

MOONBIT_FFI_EXPORT
int32_t ds_mkdir_p(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    if (path[0] == '\0') return -1;
    size_t len = strlen(path);
    for (size_t i = 1; i <= len; i++) {
        if (path[i] == '/' || path[i] == '\0') {
            char saved = path[i];
            path[i] = '\0';
            if (mkdir(path, (mode_t)mode) != 0) {
                struct stat st;
                if (errno != EEXIST || lstat(path, &st) != 0 || !S_ISDIR(st.st_mode)) {
                    return -1;
                }
            } else {
                if (ds_sync_path(path) != 0) return -1;
                char *slash = strrchr(path, '/');
                if (slash && slash != path) {
                    *slash = '\0';
                    if (ds_sync_path(path) != 0) return -1;
                    *slash = '/';
                } else if (ds_sync_path(slash ? "/" : ".") != 0) {
                    return -1;
                }
            }
            path[i] = saved;
        }
    }
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_path_kind(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return 0;
    struct stat st;
    if (lstat(path, &st) != 0) return 0; /* missing */
    if (S_ISREG(st.st_mode)) return 1;
    if (S_ISDIR(st.st_mode)) return 2;
    if (S_ISLNK(st.st_mode)) return 3;
    return 4;
}

MOONBIT_FFI_EXPORT
int64_t ds_file_size(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    struct stat st;
    if (stat(path, &st) != 0) return -1;
    return (int64_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int64_t ds_file_mtime_ns(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    struct stat st;
    if (stat(path, &st) != 0) return -1;
    return (int64_t)st.st_mtim.tv_sec * 1000000000LL + (int64_t)st.st_mtim.tv_nsec;
}

static int32_t ds_read_regular(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap, int exact) {
    char path[PATH_MAX];
    if (out_cap < 0 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        close(fd);
        return -1;
    }
    if (exact && st.st_size > out_cap) {
        close(fd);
        return -2;
    }
    int32_t total = 0;
    for (;;) {
        /* A further byte detects growth after fstat and virtual files with st_size==0. */
        uint8_t extra;
        int remaining = out_cap - total;
        if (!exact && !remaining) break;
        ssize_t n = read(fd, remaining ? out_buf + total : &extra,
                         remaining ? (size_t)remaining : 1);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) { total = -1; break; }
        if (n == 0) break;
        if (!remaining) { total = -2; break; }
        total += (int32_t)n;
    }
    return close(fd) == 0 ? total : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_read_file(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
    return ds_read_regular(path_buf, path_len, out_buf, out_cap, 1);
}

/* Used by the SQLite format probe, which intentionally reads only the header. */
MOONBIT_FFI_EXPORT
int32_t ds_read_file_prefix(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
    return ds_read_regular(path_buf, path_len, out_buf, out_cap, 0);
}

/*
 * Opens a durable checkpoint file with O_NOFOLLOW, verifies regular file on a
 * non-volatile filesystem (rejecting tmpfs/ramfs), reads exact bytes, fsyncs
 * both the opened file fd and its parent directory, and returns the byte count.
 * Error codes:
 *   -2: file exceeds out_cap
 *   -3: missing (ENOENT)
 *   -4: symlink rejected (ELOOP)
 *   -5: not a regular file
 *   -6: volatile/unpersisted filesystem (tmpfs/ramfs)
 *   -7: fsync failed on file or parent directory
 *   -1: other I/O error
 */
MOONBIT_FFI_EXPORT
int32_t ds_read_and_fsync_checkpoint(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap
) {
    char path[PATH_MAX];
    if (out_cap < 0 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return -1;
    }
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) {
        if (errno == ENOENT) return -3;
        if (errno == ELOOP) return -4;
        return -1;
    }
    struct stat st;
    if (fstat(fd, &st) != 0) {
        close(fd);
        return -1;
    }
    if (!S_ISREG(st.st_mode)) {
        close(fd);
        return -5;
    }
    struct statfs sfs;
    if (fstatfs(fd, &sfs) != 0) {
        close(fd);
        return -1;
    }
    if ((uint64_t)sfs.f_type == (uint64_t)TMPFS_MAGIC
#ifdef RAMFS_MAGIC
        || (uint64_t)sfs.f_type == (uint64_t)RAMFS_MAGIC
#endif
    ) {
        close(fd);
        return -6;
    }
    if (st.st_size > out_cap) {
        close(fd);
        return -2;
    }
    int32_t total = 0;
    for (;;) {
        uint8_t extra;
        int32_t remaining = out_cap - total;
        ssize_t n = read(fd, remaining ? out_buf + total : &extra,
                         remaining ? (size_t)remaining : 1);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) {
            close(fd);
            return -1;
        }
        if (n == 0) break;
        if (!remaining) {
            close(fd);
            return -2;
        }
        total += (int32_t)n;
    }
    if (fsync(fd) != 0) {
        close(fd);
        return -7;
    }
    if (close(fd) != 0) return -7;

    char parent[PATH_MAX];
    size_t plen = strlen(path);
    if (plen >= sizeof(parent)) return -1;
    memcpy(parent, path, plen + 1);
    char *slash = strrchr(parent, '/');
    const char *pdir = ".";
    if (slash) {
        if (slash == parent) {
            pdir = "/";
        } else {
            *slash = '\0';
            pdir = parent;
        }
    }
    int pfd = open(pdir, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (pfd < 0) return -7;
    int prc = fsync(pfd);
    if (close(pfd) != 0 || prc != 0) return -7;
    return total;
}

static int32_t ds_write_synced(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len, int32_t mode, int exclusive
) {
    char path[PATH_MAX];
    if (data_len < 0 || mode < 0 || mode > 07777 ||
        ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    int flags = O_WRONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK;
    int fd = open(path, flags | (exclusive ? O_EXCL : 0), exclusive ? 0600 : (mode_t)mode);
    if (fd < 0) return -1;
    struct stat st;
    int rc = -1;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_nlink != 1 ||
        (!exclusive && ftruncate(fd, 0) != 0)) goto done;
    int32_t written = 0;
    while (written < data_len) {
        ssize_t n = write(fd, data_buf + written, (size_t)(data_len - written));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) goto done;
        written += (int32_t)n;
    }
    if (fchmod(fd, (mode_t)mode) != 0) goto done;
    rc = fsync(fd);
done:
    if (close(fd) != 0) rc = -1;
    /* Remove a failed temporary file only if this call created it with O_EXCL. */
    if (rc != 0 && exclusive) unlink(path);
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_write_file_sync(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len, int32_t mode
) {
    return ds_write_synced(path_buf, path_len, data_buf, data_len, mode, 0);
}

MOONBIT_FFI_EXPORT
int32_t ds_write_file_exclusive(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len, int32_t mode
) {
    return ds_write_synced(path_buf, path_len, data_buf, data_len, mode, 1);
}

MOONBIT_FFI_EXPORT
int32_t ds_remove_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    if (unlink(path) == 0) return 0;
    if (errno == EISDIR || errno == EPERM) {
        if (rmdir(path) == 0) return 0;
    }
    return errno == ENOENT ? 0 : -1;
}

/* Lists complete direct children with NUL separators. */
MOONBIT_FFI_EXPORT
int32_t ds_list_dir(const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
    char path[PATH_MAX];
    if (out_cap < 0 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    int fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return -1;
    DIR *d = fdopendir(fd);
    if (!d) { close(fd); return -1; }
    int32_t pos = 0;
    for (;;) {
        errno = 0;
        struct dirent *ent = readdir(d);
        if (!ent) {
            if (errno != 0) pos = -1;
            break;
        }
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        size_t n = strlen(ent->d_name) + 1;
        if (n > (size_t)(out_cap - pos)) { pos = -2; break; }
        memcpy(out_buf + pos, ent->d_name, n);
        pos += (int32_t)n;
    }
    return closedir(d) == 0 ? pos : -1;
}

/*
 * out64 layout (3 x int64):
 * [0] st_uid
 * [1] st_mode & 07777
 * [2] st_dev
 */
MOONBIT_FFI_EXPORT
int32_t ds_stat_uid_mode(const uint8_t *path_buf, int32_t path_len, int64_t *out64) {
    char path[PATH_MAX];
    if (!out64 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return -1;
    }
    struct stat st;
    if (lstat(path, &st) != 0) return -1;
    out64[0] = (int64_t)st.st_uid;
    out64[1] = (int64_t)(st.st_mode & 07777);
    out64[2] = (int64_t)st.st_dev;
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_realpath(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char path[PATH_MAX];
    if (out_cap < 0 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return -1;
    }
    char *resolved = realpath(path, NULL);
    if (!resolved) return -1;
    size_t n = strlen(resolved);
    if (n > (size_t)INT32_MAX || n > (size_t)out_cap) {
        free(resolved);
        return -2;
    }
    if (n > 0) memcpy(out_buf, resolved, n);
    free(resolved);
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t ds_is_executable(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return 0;
    }
    struct stat st;
    if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) return 0;
    return access(path, X_OK) == 0 ? 1 : 0;
}

/* Walk each component under an already opened directory, without following links. */
static int ds_validate_rel_path(const char *rel) {
    if (!rel || !rel[0] || rel[0] == '/') return -1;
    size_t len = strlen(rel);
    if (rel[len - 1] == '/') return -1;
    const char *p = rel;
    while (*p) {
        const char *slash = strchr(p, '/');
        size_t seg_len = slash ? (size_t)(slash - p) : strlen(p);
        if (seg_len == 0) return -1;
        if ((seg_len == 1 && p[0] == '.') ||
            (seg_len == 2 && p[0] == '.' && p[1] == '.')) {
            return -1;
        }
        if (!slash) break;
        p = slash + 1;
    }
    return 0;
}

static int ds_open_dir_chain_mnt(
    int dirfd,
    char *path,
    uint64_t expected_dev,
    uint64_t expected_mnt_id,
    int create_missing,
    int *is_escape
) {
    if (is_escape) *is_escape = 0;
    int fd = fcntl(dirfd, F_DUPFD_CLOEXEC, 3);
    if (fd < 0) return -1;
    for (char *part = path; *part;) {
        char *slash = strchr(part, '/');
        if (slash) *slash = '\0';
        if (!part[0] || strcmp(part, ".") == 0 || strcmp(part, "..") == 0) {
            if (is_escape) *is_escape = 1;
            close(fd);
            return -1;
        }
        int next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (next < 0 && create_missing && errno == ENOENT) {
            if (mkdirat(fd, part, 0700) == 0 || errno == EEXIST) {
                next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
                if (next >= 0) {
                    if (fsync(next) != 0 || fsync(fd) != 0) {
                        close(next);
                        close(fd);
                        return -1;
                    }
                }
            }
        }
        if (next < 0) {
            int saved = errno;
            if (is_escape && (saved == ELOOP || saved == ENOTDIR)) *is_escape = 1;
            close(fd);
            errno = saved;
            return -1;
        }
        close(fd);
        fd = next;
        if (expected_dev) {
            struct stat st;
            if (fstat(fd, &st) != 0 || (uint64_t)st.st_dev != expected_dev) {
                if (is_escape) *is_escape = 1;
                close(fd);
                return -1;
            }
        }
        if (expected_mnt_id) {
            uint64_t cur_mnt = 0;
            if (ds_fd_mnt_id(fd, &cur_mnt) != 0 || cur_mnt != expected_mnt_id) {
                if (is_escape) *is_escape = 1;
                close(fd);
                return -1;
            }
        }
        if (!slash) break;
        part = slash + 1;
    }
    return fd;
}

static int ds_open_dir_chain_ex(
    int dirfd, char *path, uint64_t expected_dev, int create_missing, int *is_escape
) {
    return ds_open_dir_chain_mnt(dirfd, path, expected_dev, 0, create_missing, is_escape);
}

static int ds_open_dir_chain(int dirfd, char *path, uint64_t expected_dev) {
    return ds_open_dir_chain_ex(dirfd, path, expected_dev, 0, NULL);
}

static int ds_open_base_dir(const char *base, int *is_escape) {
    if (is_escape) *is_escape = 0;
    if (!base || base[0] != '/') return -1;
    char copy[PATH_MAX];
    size_t len = strlen(base);
    if (len >= sizeof(copy)) return -1;
    memcpy(copy, base, len + 1);
    while (len > 1 && copy[len - 1] == '/') {
        copy[--len] = '\0';
    }
    int fsroot = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fsroot < 0) return -1;
    if (len == 1) return fsroot;
    int fd = ds_open_dir_chain_ex(fsroot, copy + 1, 0, 0, is_escape);
    close(fsroot);
    return fd;
}

/*
 * out64 layout (6 x int64):
 * [0] kind (1=reg, 2=dir, 3=symlink, 4=other)
 * [1] st_mode & 07777
 * [2] st_size
 * [3] mtime_ns
 * [4] st_dev
 * [5] base_dev
 * Returns 0 on success, -2 if leaf ENOENT, -3 on symlink/escape/invalid rel, -1 on other error.
 */
MOONBIT_FFI_EXPORT
int32_t ds_stat_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    int64_t *out64
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (!out64 ||
        ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;
    int parent_fd = base_fd;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        parent_fd = ds_open_dir_chain_ex(base_fd, rel, base_dev, 0, &is_escape);
        close(base_fd);
        if (parent_fd < 0) return is_escape ? -3 : -1;
    }
    struct stat st;
    int rc = fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW);
    int saved = errno;
    close(parent_fd);
    if (rc != 0) {
        if (saved == ENOENT) return -2;
        if (saved == ELOOP || saved == ENOTDIR) return -3;
        return -1;
    }
    int64_t kind = 4;
    if (S_ISREG(st.st_mode)) kind = 1;
    else if (S_ISDIR(st.st_mode)) kind = 2;
    else if (S_ISLNK(st.st_mode)) kind = 3;
    out64[0] = kind;
    out64[1] = (int64_t)(st.st_mode & 07777);
    out64[2] = (int64_t)st.st_size;
    out64[3] = (int64_t)st.st_mtim.tv_sec * 1000000000LL + (int64_t)st.st_mtim.tv_nsec;
    out64[4] = (int64_t)st.st_dev;
    out64[5] = (int64_t)base_dev;
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_list_dir_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (out_cap < 0 ||
        ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (rel_len > 0 && ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    int dir_fd = base_fd;
    if (rel_len > 0) {
        dir_fd = ds_open_dir_chain_ex(base_fd, rel, (uint64_t)base_st.st_dev, 0, &is_escape);
        close(base_fd);
        if (dir_fd < 0) return is_escape ? -3 : -1;
    }
    DIR *d = fdopendir(dir_fd);
    if (!d) { close(dir_fd); return -1; }
    int32_t pos = 0;
    for (;;) {
        errno = 0;
        struct dirent *ent = readdir(d);
        if (!ent) {
            if (errno != 0) pos = -1;
            break;
        }
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        size_t n = strlen(ent->d_name) + 1;
        if (n > (size_t)(out_cap - pos)) { pos = -2; break; }
        memcpy(out_buf + pos, ent->d_name, n);
        pos += (int32_t)n;
    }
    return closedir(d) == 0 ? pos : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_read_file_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (out_cap < 0 ||
        ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;
    int parent_fd = base_fd;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        parent_fd = ds_open_dir_chain_ex(base_fd, rel, base_dev, 0, &is_escape);
        close(base_fd);
        if (parent_fd < 0) return is_escape ? -3 : -1;
    }
    int fd = openat(parent_fd, leaf, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    int saved = errno;
    close(parent_fd);
    if (fd < 0) {
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || (uint64_t)st.st_dev != base_dev) {
        close(fd);
        return -3;
    }
    if (st.st_size > out_cap) {
        close(fd);
        return -2;
    }
    int32_t total = 0;
    for (;;) {
        uint8_t extra;
        int32_t remaining = out_cap - total;
        ssize_t n = read(fd, remaining ? out_buf + total : &extra,
                         remaining ? (size_t)remaining : 1);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) { total = -1; break; }
        if (n == 0) break;
        if (!remaining) { total = -2; break; }
        total += (int32_t)n;
    }
    return close(fd) == 0 ? total : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_write_file_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    const uint8_t *data_buf, int32_t data_len,
    int32_t mode
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (data_len < 0 || mode < 0 || mode > 07777 ||
        ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;
    int parent_fd = base_fd;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        parent_fd = ds_open_dir_chain_ex(base_fd, rel, base_dev, 1, &is_escape);
        close(base_fd);
        if (parent_fd < 0) return is_escape ? -3 : -1;
    }
    int fd = openat(
        parent_fd, leaf,
        O_WRONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK,
        (mode_t)mode
    );
    if (fd < 0) {
        int saved = errno;
        close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    int32_t rc = -1;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) ||
        (uint64_t)st.st_dev != base_dev || st.st_nlink != 1) {
        rc = -3;
        goto done;
    }
    if (ftruncate(fd, 0) != 0) goto done;
    int32_t written = 0;
    while (written < data_len) {
        ssize_t n = write(fd, data_buf + written, (size_t)(data_len - written));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) goto done;
        written += (int32_t)n;
    }
    if (fchmod(fd, (mode_t)mode) != 0) goto done;
    if (fsync(fd) != 0) goto done;
    rc = 0;
done:
    if (close(fd) != 0 && rc == 0) rc = -1;
    if (rc == 0 && fsync(parent_fd) != 0) rc = -1;
    if (close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_mkdir_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    int32_t mode
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (mode < 0 || mode > 07777 ||
        ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;
    int parent_fd = base_fd;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        parent_fd = ds_open_dir_chain_ex(base_fd, rel, base_dev, 1, &is_escape);
        close(base_fd);
        if (parent_fd < 0) return is_escape ? -3 : -1;
    }
    int created = 0;
    if (mkdirat(parent_fd, leaf, (mode_t)mode) == 0) {
        created = 1;
    } else if (errno != EEXIST) {
        int saved = errno;
        close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    int dir_fd = openat(parent_fd, leaf, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dir_fd < 0) {
        int saved = errno;
        close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    int32_t rc = 0;
    if (fstat(dir_fd, &st) != 0 || !S_ISDIR(st.st_mode) || (uint64_t)st.st_dev != base_dev) {
        rc = -3;
    } else if (created) {
        if (fsync(dir_fd) != 0 || fsync(parent_fd) != 0) rc = -1;
    }
    if (close(dir_fd) != 0 && rc == 0) rc = -1;
    if (close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_chmod_fsync_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    int32_t mode
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (mode < 0 || mode > 07777 ||
        ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (rel_len > 0 && ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    if (rel_len == 0) {
        int32_t rc = (fchmod(base_fd, (mode_t)mode) == 0 && fsync(base_fd) == 0) ? 0 : -1;
        return close(base_fd) == 0 ? rc : -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;
    int parent_fd = base_fd;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        parent_fd = ds_open_dir_chain_ex(base_fd, rel, base_dev, 0, &is_escape);
        close(base_fd);
        if (parent_fd < 0) return is_escape ? -3 : -1;
    }
    int fd = openat(parent_fd, leaf, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) {
        int saved = errno;
        close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    int32_t rc = -1;
    if (fstat(fd, &st) != 0 || !(S_ISREG(st.st_mode) || S_ISDIR(st.st_mode)) ||
        (uint64_t)st.st_dev != base_dev) {
        rc = -3;
    } else if (fchmod(fd, (mode_t)mode) == 0 && fsync(fd) == 0 && fsync(parent_fd) == 0) {
        rc = 0;
    }
    if (close(fd) != 0 && rc == 0) rc = -1;
    if (close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_rename_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *src_rel_buf, int32_t src_rel_len,
    const uint8_t *dst_rel_buf, int32_t dst_rel_len
) {
    char base[PATH_MAX], src_rel[PATH_MAX], dst_rel[PATH_MAX];
    if (ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(src_rel_buf, src_rel_len, src_rel, sizeof(src_rel)) != 0 ||
        ds_copy_cstr(dst_rel_buf, dst_rel_len, dst_rel, sizeof(dst_rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(src_rel) != 0 || ds_validate_rel_path(dst_rel) != 0) {
        return -3;
    }
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;

    int src_parent_fd = -1;
    char *src_leaf = src_rel;
    char *src_slash = strrchr(src_rel, '/');
    if (src_slash) {
        *src_slash = '\0';
        src_leaf = src_slash + 1;
        src_parent_fd = ds_open_dir_chain_ex(base_fd, src_rel, base_dev, 0, &is_escape);
        if (src_parent_fd < 0) {
            int saved = errno;
            close(base_fd);
            if (is_escape) return -3;
            return saved == ENOENT ? -2 : -1;
        }
    } else {
        src_parent_fd = fcntl(base_fd, F_DUPFD_CLOEXEC, 3);
        if (src_parent_fd < 0) {
            close(base_fd);
            return -1;
        }
    }

    int dst_parent_fd = -1;
    char *dst_leaf = dst_rel;
    char *dst_slash = strrchr(dst_rel, '/');
    if (dst_slash) {
        *dst_slash = '\0';
        dst_leaf = dst_slash + 1;
        is_escape = 0;
        dst_parent_fd = ds_open_dir_chain_ex(base_fd, dst_rel, base_dev, 0, &is_escape);
        close(base_fd);
        if (dst_parent_fd < 0) {
            int saved = errno;
            close(src_parent_fd);
            if (is_escape) return -3;
            return saved == ENOENT ? -2 : -1;
        }
    } else {
        dst_parent_fd = base_fd;
    }

    struct stat src_parent_st, dst_parent_st, src_st, dst_st;
    int32_t rc = -1;
    if (fstat(src_parent_fd, &src_parent_st) != 0 ||
        fstat(dst_parent_fd, &dst_parent_st) != 0 ||
        !S_ISDIR(src_parent_st.st_mode) ||
        !S_ISDIR(dst_parent_st.st_mode) ||
        (uint64_t)src_parent_st.st_dev != base_dev ||
        (uint64_t)dst_parent_st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }
    if (fstatat(src_parent_fd, src_leaf, &src_st, AT_SYMLINK_NOFOLLOW) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = -2;
        else if (saved == ELOOP || saved == ENOTDIR) rc = -3;
        else rc = -1;
        goto done;
    }
    if (S_ISLNK(src_st.st_mode) || (uint64_t)src_st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }
    if (fstatat(dst_parent_fd, dst_leaf, &dst_st, AT_SYMLINK_NOFOLLOW) == 0) {
        if (S_ISLNK(dst_st.st_mode) || (uint64_t)dst_st.st_dev != base_dev) {
            rc = -3;
            goto done;
        }
    } else if (errno != ENOENT) {
        int saved = errno;
        rc = (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
        goto done;
    }

    if (renameat(src_parent_fd, src_leaf, dst_parent_fd, dst_leaf) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = -2;
        else if (saved == ELOOP || saved == ENOTDIR || saved == EXDEV) rc = -3;
        else rc = -1;
        goto done;
    }
    if (fsync(dst_parent_fd) != 0) {
        rc = -1;
        goto done;
    }
    if (src_parent_st.st_ino != dst_parent_st.st_ino ||
        src_parent_st.st_dev != dst_parent_st.st_dev) {
        if (fsync(src_parent_fd) != 0) {
            rc = -1;
            goto done;
        }
    }
    rc = 0;

done:
    if (close(src_parent_fd) != 0 && rc == 0) rc = -1;
    if (close(dst_parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_unlink_confined(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *rel_buf, int32_t rel_len,
    int32_t ignore_missing
) {
    char base[PATH_MAX], rel[PATH_MAX];
    if (ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) {
        close(base_fd);
        return -1;
    }
    uint64_t base_dev = (uint64_t)base_st.st_dev;
    int parent_fd = base_fd;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        parent_fd = ds_open_dir_chain_ex(base_fd, rel, base_dev, 0, &is_escape);
        int saved = errno;
        close(base_fd);
        if (parent_fd < 0) {
            if (is_escape) return -3;
            if (saved == ENOENT) return ignore_missing ? 0 : -2;
            return -1;
        }
    }
    struct stat st;
    if (fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW) != 0) {
        int saved = errno;
        close(parent_fd);
        if (saved == ENOENT) return ignore_missing ? 0 : -2;
        if (saved == ELOOP || saved == ENOTDIR) return -3;
        return -1;
    }
    if (S_ISLNK(st.st_mode) || (uint64_t)st.st_dev != base_dev) {
        close(parent_fd);
        return -3;
    }
    if (S_ISDIR(st.st_mode)) {
        close(parent_fd);
        return -1;
    }
    if (unlinkat(parent_fd, leaf, 0) != 0) {
        int saved = errno;
        close(parent_fd);
        if (saved == ENOENT) return ignore_missing ? 0 : -2;
        if (saved == ELOOP || saved == ENOTDIR) return -3;
        return -1;
    }
    int32_t rc = fsync(parent_fd) == 0 ? 0 : -1;
    if (close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

/* =========================================================================
 * Pinned Mount Dirfd Operations & H8 Checked Backup Publication
 * ========================================================================= */

/*
 * Opens a mount root directory fd via O_DIRECTORY | O_NOFOLLOW across every
 * path component from `/`, verifying:
 * - optional `fstatfs(fd) == TMPFS_MAGIC` (`require_tmpfs != 0`)
 * - optional `fstat(fd).st_dev == expected_dev_id` (`expected_dev_id > 0`)
 * - `statx(fd, "", AT_EMPTY_PATH, STATX_MNT_ID)` matches `expected_mnt_id` (`expected_mnt_id > 0`)
 * Returns fd >= 0 on success, -3 on symlink/escape/dev mismatch, -4 on non-tmpfs,
 * -5 on mount-id mismatch, -1 on other error.
 */
MOONBIT_FFI_EXPORT
int32_t ds_open_mount_dirfd(
    const uint8_t *path_buf,
    int32_t path_len,
    int64_t expected_dev_id,
    int64_t expected_mnt_id,
    int32_t require_tmpfs
) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] != '/') {
        return -1;
    }
    int is_escape = 0;
    int fd = ds_open_base_dir(path, &is_escape);
    if (fd < 0) return is_escape ? -3 : -1;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISDIR(st.st_mode)) {
        close(fd);
        return -1;
    }
    if (require_tmpfs) {
        struct statfs sfs;
        if (fstatfs(fd, &sfs) != 0 || sfs.f_type != TMPFS_MAGIC) {
            close(fd);
            return -4;
        }
    }
    if (expected_dev_id > 0 && (uint64_t)st.st_dev != (uint64_t)expected_dev_id) {
        close(fd);
        return -3;
    }
    uint64_t mnt_id = 0;
    if (ds_fd_mnt_id(fd, &mnt_id) != 0) {
        close(fd);
        return -5;
    }
    if (expected_mnt_id > 0 && mnt_id != (uint64_t)expected_mnt_id) {
        close(fd);
        return -5;
    }
    return fd;
}

MOONBIT_FFI_EXPORT
int32_t ds_close_fd(int32_t fd) {
    if (fd < 3) return -1;
    return close(fd) == 0 ? 0 : -1;
}

/*
 * out64 layout (3 x int64): [0]=dev_id, [1]=mnt_id, [2]=fs_magic
 */
MOONBIT_FFI_EXPORT
int32_t ds_dirfd_identity(int32_t dirfd, int64_t *out64) {
    if (dirfd < 0 || !out64) return -1;
    struct stat st;
    struct statfs sfs;
    uint64_t mnt_id = 0;
    if (fstat(dirfd, &st) != 0 || !S_ISDIR(st.st_mode) ||
        fstatfs(dirfd, &sfs) != 0 ||
        ds_fd_mnt_id(dirfd, &mnt_id) != 0) {
        return -1;
    }
    out64[0] = (int64_t)st.st_dev;
    out64[1] = (int64_t)mnt_id;
    out64[2] = (int64_t)sfs.f_type;
    return 0;
}

static int ds_pinned_dirfd_info(int32_t base_fd, uint64_t *out_dev, uint64_t *out_mnt) {
    if (base_fd < 0 || !out_dev || !out_mnt) return -1;
    struct stat base_st;
    if (fstat(base_fd, &base_st) != 0 || !S_ISDIR(base_st.st_mode)) return -1;
    uint64_t mnt_id = 0;
    if (ds_fd_mnt_id(base_fd, &mnt_id) != 0) return -1;
    *out_dev = (uint64_t)base_st.st_dev;
    *out_mnt = mnt_id;
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_stat_at_dirfd(
    int32_t base_fd,
    const uint8_t *rel_buf,
    int32_t rel_len,
    int64_t *out64
) {
    char rel[PATH_MAX];
    if (!out64 || base_fd < 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) return -1;

    int parent_fd = base_fd;
    int close_parent = 0;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        int is_escape = 0;
        parent_fd = ds_open_dir_chain_mnt(base_fd, rel, base_dev, base_mnt, 0, &is_escape);
        if (parent_fd < 0) return is_escape ? -3 : -1;
        close_parent = 1;
    }
    struct stat st;
    int rc = fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW);
    int saved = errno;
    uint64_t leaf_mnt = 0;
    int mnt_ok = 0;
    if (rc == 0 && !S_ISLNK(st.st_mode)) {
#ifdef STATX_MNT_ID
        struct statx stx;
        memset(&stx, 0, sizeof(stx));
        if (statx(parent_fd, leaf, AT_SYMLINK_NOFOLLOW, STATX_MNT_ID, &stx) == 0 &&
            (stx.stx_mask & STATX_MNT_ID) != 0) {
            leaf_mnt = (uint64_t)stx.stx_mnt_id;
            mnt_ok = 1;
        }
#endif
    }
    if (close_parent) close(parent_fd);
    if (rc != 0) {
        if (saved == ENOENT) return -2;
        if (saved == ELOOP || saved == ENOTDIR) return -3;
        return -1;
    }
    if (!S_ISLNK(st.st_mode) && (!mnt_ok || leaf_mnt != base_mnt)) {
        return -3;
    }
    int64_t kind = 4;
    if (S_ISREG(st.st_mode)) kind = 1;
    else if (S_ISDIR(st.st_mode)) kind = 2;
    else if (S_ISLNK(st.st_mode)) kind = 3;
    out64[0] = kind;
    out64[1] = (int64_t)(st.st_mode & 07777);
    out64[2] = (int64_t)st.st_size;
    out64[3] = (int64_t)st.st_mtim.tv_sec * 1000000000LL + (int64_t)st.st_mtim.tv_nsec;
    out64[4] = (int64_t)st.st_dev;
    out64[5] = (int64_t)base_dev;
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t ds_mkdir_at_dirfd(
    int32_t base_fd,
    const uint8_t *rel_buf,
    int32_t rel_len,
    int32_t mode
) {
    char rel[PATH_MAX];
    if (base_fd < 0 || mode < 0 || mode > 07777 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) return -1;

    int parent_fd = base_fd;
    int close_parent = 0;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        int is_escape = 0;
        parent_fd = ds_open_dir_chain_mnt(base_fd, rel, base_dev, base_mnt, 1, &is_escape);
        if (parent_fd < 0) return is_escape ? -3 : -1;
        close_parent = 1;
    }
    int created = 0;
    if (mkdirat(parent_fd, leaf, (mode_t)mode) == 0) {
        created = 1;
    } else if (errno != EEXIST) {
        int saved = errno;
        if (close_parent) close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    int dir_fd = openat(parent_fd, leaf, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dir_fd < 0) {
        int saved = errno;
        if (close_parent) close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    uint64_t dir_mnt = 0;
    int32_t rc = 0;
    if (fstat(dir_fd, &st) != 0 || !S_ISDIR(st.st_mode) ||
        (uint64_t)st.st_dev != base_dev ||
        ds_fd_mnt_id(dir_fd, &dir_mnt) != 0 || dir_mnt != base_mnt) {
        rc = -3;
    } else if (created) {
        if (fsync(dir_fd) != 0 || fsync(parent_fd) != 0) rc = -1;
    }
    if (close(dir_fd) != 0 && rc == 0) rc = -1;
    if (close_parent && close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_write_file_at_dirfd(
    int32_t base_fd,
    const uint8_t *rel_buf,
    int32_t rel_len,
    const uint8_t *data_buf,
    int32_t data_len,
    int32_t mode
) {
    char rel[PATH_MAX];
    if (base_fd < 0 || data_len < 0 || mode < 0 || mode > 07777 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) return -1;

    int parent_fd = base_fd;
    int close_parent = 0;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        int is_escape = 0;
        parent_fd = ds_open_dir_chain_mnt(base_fd, rel, base_dev, base_mnt, 1, &is_escape);
        if (parent_fd < 0) return is_escape ? -3 : -1;
        close_parent = 1;
    }
    int fd = openat(
        parent_fd, leaf,
        O_WRONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK,
        (mode_t)mode
    );
    if (fd < 0) {
        int saved = errno;
        if (close_parent) close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    uint64_t file_mnt = 0;
    int32_t rc = -1;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) ||
        (uint64_t)st.st_dev != base_dev || st.st_nlink != 1 ||
        ds_fd_mnt_id(fd, &file_mnt) != 0 || file_mnt != base_mnt) {
        rc = -3;
        goto done;
    }
    if (ftruncate(fd, 0) != 0) goto done;
    int32_t written = 0;
    while (written < data_len) {
        ssize_t n = write(fd, data_buf + written, (size_t)(data_len - written));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) goto done;
        written += (int32_t)n;
    }
    if (fchmod(fd, (mode_t)mode) != 0) goto done;
    if (fsync(fd) != 0) goto done;
    rc = 0;
done:
    if (close(fd) != 0 && rc == 0) rc = -1;
    if (rc == 0 && fsync(parent_fd) != 0) rc = -1;
    if (close_parent && close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_chmod_fsync_at_dirfd(
    int32_t base_fd,
    const uint8_t *rel_buf,
    int32_t rel_len,
    int32_t mode
) {
    char rel[PATH_MAX];
    if (base_fd < 0 || mode < 0 || mode > 07777 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (rel_len > 0 && ds_validate_rel_path(rel) != 0) return -3;
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) return -1;
    if (rel_len == 0) {
        return (fchmod(base_fd, (mode_t)mode) == 0 && fsync(base_fd) == 0) ? 0 : -1;
    }

    int parent_fd = base_fd;
    int close_parent = 0;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        int is_escape = 0;
        parent_fd = ds_open_dir_chain_mnt(base_fd, rel, base_dev, base_mnt, 0, &is_escape);
        if (parent_fd < 0) return is_escape ? -3 : -1;
        close_parent = 1;
    }
    int fd = openat(parent_fd, leaf, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) {
        int saved = errno;
        if (close_parent) close(parent_fd);
        return (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
    }
    struct stat st;
    uint64_t leaf_mnt = 0;
    int32_t rc = -1;
    if (fstat(fd, &st) != 0 || !(S_ISREG(st.st_mode) || S_ISDIR(st.st_mode)) ||
        (uint64_t)st.st_dev != base_dev ||
        ds_fd_mnt_id(fd, &leaf_mnt) != 0 || leaf_mnt != base_mnt) {
        rc = -3;
    } else if (fchmod(fd, (mode_t)mode) == 0 && fsync(fd) == 0 && fsync(parent_fd) == 0) {
        rc = 0;
    }
    if (close(fd) != 0 && rc == 0) rc = -1;
    if (close_parent && close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_rename_at_dirfd(
    int32_t base_fd,
    const uint8_t *src_rel_buf,
    int32_t src_rel_len,
    const uint8_t *dst_rel_buf,
    int32_t dst_rel_len
) {
    char src_rel[PATH_MAX], dst_rel[PATH_MAX];
    if (base_fd < 0 ||
        ds_copy_cstr(src_rel_buf, src_rel_len, src_rel, sizeof(src_rel)) != 0 ||
        ds_copy_cstr(dst_rel_buf, dst_rel_len, dst_rel, sizeof(dst_rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(src_rel) != 0 || ds_validate_rel_path(dst_rel) != 0) {
        return -3;
    }
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) return -1;

    int is_escape = 0;
    int src_parent_fd = base_fd;
    int close_src_parent = 0;
    char *src_leaf = src_rel;
    char *src_slash = strrchr(src_rel, '/');
    if (src_slash) {
        *src_slash = '\0';
        src_leaf = src_slash + 1;
        src_parent_fd = ds_open_dir_chain_mnt(base_fd, src_rel, base_dev, base_mnt, 0, &is_escape);
        if (src_parent_fd < 0) {
            if (is_escape) return -3;
            return errno == ENOENT ? -2 : -1;
        }
        close_src_parent = 1;
    }

    int dst_parent_fd = base_fd;
    int close_dst_parent = 0;
    char *dst_leaf = dst_rel;
    char *dst_slash = strrchr(dst_rel, '/');
    if (dst_slash) {
        *dst_slash = '\0';
        dst_leaf = dst_slash + 1;
        dst_parent_fd = ds_open_dir_chain_mnt(base_fd, dst_rel, base_dev, base_mnt, 0, &is_escape);
        if (dst_parent_fd < 0) {
            if (close_src_parent) close(src_parent_fd);
            if (is_escape) return -3;
            return errno == ENOENT ? -2 : -1;
        }
        close_dst_parent = 1;
    }

    struct stat src_parent_st, dst_parent_st, src_st, dst_st;
    int32_t rc = -1;
    if (fstat(src_parent_fd, &src_parent_st) != 0 ||
        fstat(dst_parent_fd, &dst_parent_st) != 0 ||
        !S_ISDIR(src_parent_st.st_mode) ||
        !S_ISDIR(dst_parent_st.st_mode) ||
        (uint64_t)src_parent_st.st_dev != base_dev ||
        (uint64_t)dst_parent_st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }
    if (fstatat(src_parent_fd, src_leaf, &src_st, AT_SYMLINK_NOFOLLOW) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = -2;
        else if (saved == ELOOP || saved == ENOTDIR) rc = -3;
        else rc = -1;
        goto done;
    }
    if (S_ISLNK(src_st.st_mode) || (uint64_t)src_st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }
    if (fstatat(dst_parent_fd, dst_leaf, &dst_st, AT_SYMLINK_NOFOLLOW) == 0) {
        if (S_ISLNK(dst_st.st_mode) || (uint64_t)dst_st.st_dev != base_dev) {
            rc = -3;
            goto done;
        }
    } else if (errno != ENOENT) {
        int saved = errno;
        rc = (saved == ELOOP || saved == ENOTDIR) ? -3 : -1;
        goto done;
    }
    if (renameat(src_parent_fd, src_leaf, dst_parent_fd, dst_leaf) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = -2;
        else if (saved == ELOOP || saved == ENOTDIR || saved == EXDEV) rc = -3;
        else rc = -1;
        goto done;
    }
    if (fsync(dst_parent_fd) != 0) {
        rc = -1;
        goto done;
    }
    if (src_parent_st.st_ino != dst_parent_st.st_ino ||
        src_parent_st.st_dev != dst_parent_st.st_dev) {
        if (fsync(src_parent_fd) != 0) {
            rc = -1;
            goto done;
        }
    }
    rc = 0;

done:
    if (close_src_parent && close(src_parent_fd) != 0 && rc == 0) rc = -1;
    if (close_dst_parent && close(dst_parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_unlink_at_dirfd(
    int32_t base_fd,
    const uint8_t *rel_buf,
    int32_t rel_len,
    int32_t ignore_missing
) {
    char rel[PATH_MAX];
    if (base_fd < 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(rel) != 0) return -3;
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) return -1;

    int parent_fd = base_fd;
    int close_parent = 0;
    char *leaf = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        leaf = slash + 1;
        int is_escape = 0;
        parent_fd = ds_open_dir_chain_mnt(base_fd, rel, base_dev, base_mnt, 0, &is_escape);
        int saved = errno;
        if (parent_fd < 0) {
            if (is_escape) return -3;
            if (saved == ENOENT) return ignore_missing ? 0 : -2;
            return -1;
        }
        close_parent = 1;
    }
    struct stat st;
    int32_t rc = -1;
    if (fstatat(parent_fd, leaf, &st, AT_SYMLINK_NOFOLLOW) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = ignore_missing ? 0 : -2;
        else if (saved == ELOOP || saved == ENOTDIR) rc = -3;
        else rc = -1;
        goto done;
    }
    if (S_ISLNK(st.st_mode) || (uint64_t)st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }
    if (S_ISDIR(st.st_mode)) {
        rc = -1;
        goto done;
    }
    if (unlinkat(parent_fd, leaf, 0) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = ignore_missing ? 0 : -2;
        else if (saved == ELOOP || saved == ENOTDIR) rc = -3;
        else rc = -1;
        goto done;
    }
    rc = fsync(parent_fd) == 0 ? 0 : -1;

done:
    if (close_parent && close(parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

/*
 * H8 destination lock & stat fingerprint:
 * Opens an existing regular file with O_NOFOLLOW, acquires exclusive non-blocking
 * flock(LOCK_EX | LOCK_NB), and records post-lock (dev, ino, size, mtime_ns, ctime_ns).
 * out64 layout (7 x int64):
 *   [0] exists (0 or 1)
 *   [1] fd (only valid when exists == 1)
 *   [2] st_dev
 *   [3] st_ino
 *   [4] st_size
 *   [5] mtime_ns
 *   [6] ctime_ns
 * Returns: 1 if file exists and is locked, 0 if ENOENT, -2 if locked/busy, -3 if symlink/non-reg, -1 error.
 */
MOONBIT_FFI_EXPORT
int32_t ds_lock_existing_file_stat(
    const uint8_t *path_buf,
    int32_t path_len,
    int64_t *out64
) {
    char path[PATH_MAX];
    if (!out64 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return -1;
    }
    memset(out64, 0, sizeof(int64_t) * 7);
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) {
        if (errno == ENOENT) return 0;
        if (errno == ELOOP || errno == ENOTDIR) return -3;
        return -1;
    }
    struct stat st;
    if (fstat(fd, &st) != 0) {
        close(fd);
        return -1;
    }
    if (!S_ISREG(st.st_mode)) {
        close(fd);
        return -3;
    }
    int rc;
    do { rc = flock(fd, LOCK_EX | LOCK_NB); } while (rc != 0 && errno == EINTR);
    if (rc != 0) {
        int err = errno;
        close(fd);
        return err == EWOULDBLOCK ? -2 : -1;
    }
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        (void)flock(fd, LOCK_UN);
        close(fd);
        return -1;
    }
    out64[0] = 1;
    out64[1] = (int64_t)fd;
    out64[2] = (int64_t)st.st_dev;
    out64[3] = (int64_t)st.st_ino;
    out64[4] = (int64_t)st.st_size;
    out64[5] = (int64_t)st.st_mtim.tv_sec * 1000000000LL + (int64_t)st.st_mtim.tv_nsec;
    out64[6] = (int64_t)st.st_ctim.tv_sec * 1000000000LL + (int64_t)st.st_ctim.tv_nsec;
    return 1;
}

static int ds_stat_matches_fingerprint(
    const struct stat *st,
    int64_t expected_dev,
    int64_t expected_ino,
    int64_t expected_size,
    int64_t expected_mtime_ns,
    int64_t expected_ctime_ns
) {
    if (!S_ISREG(st->st_mode)) return 0;
    int64_t mtime_ns = (int64_t)st->st_mtim.tv_sec * 1000000000LL + (int64_t)st->st_mtim.tv_nsec;
    int64_t ctime_ns = (int64_t)st->st_ctim.tv_sec * 1000000000LL + (int64_t)st->st_ctim.tv_nsec;
    return (int64_t)st->st_dev == expected_dev &&
           (int64_t)st->st_ino == expected_ino &&
           (int64_t)st->st_size == expected_size &&
           mtime_ns == expected_mtime_ns &&
           ctime_ns == expected_ctime_ns;
}

/* Post-RENAME_EXCHANGE identity check: rename may bump st_ctime on the moved inode,
 * while (st_dev, st_ino, st_size, st_mtim) MUST remain identical to the verified inode. */
static int ds_stat_matches_exchanged_inode(
    const struct stat *st,
    int64_t expected_dev,
    int64_t expected_ino,
    int64_t expected_size,
    int64_t expected_mtime_ns,
    int64_t expected_ctime_ns
) {
    if (!S_ISREG(st->st_mode)) return 0;
    int64_t mtime_ns = (int64_t)st->st_mtim.tv_sec * 1000000000LL + (int64_t)st->st_mtim.tv_nsec;
    int64_t ctime_ns = (int64_t)st->st_ctim.tv_sec * 1000000000LL + (int64_t)st->st_ctim.tv_nsec;
    return (int64_t)st->st_dev == expected_dev &&
           (int64_t)st->st_ino == expected_ino &&
           (int64_t)st->st_size == expected_size &&
           mtime_ns == expected_mtime_ns &&
           ctime_ns >= expected_ctime_ns;
}

/* Verifies that `<leaf>-wal`, `<leaf>-shm`, and `<leaf>-journal` are ALL absent
 * (ENOENT under AT_SYMLINK_NOFOLLOW) in `dirfd`. Returns 0 if absent, -4 if any exists. */
static int ds_sidecars_absent_at(int dirfd, const char *leaf) {
    static const char *const suffixes[3] = { "-wal", "-shm", "-journal" };
    char name[PATH_MAX];
    struct stat sc_st;
    for (int i = 0; i < 3; i++) {
        int n = snprintf(name, sizeof(name), "%s%s", leaf, suffixes[i]);
        if (n <= 0 || (size_t)n >= sizeof(name)) return -1;
        if (fstatat(dirfd, name, &sc_st, AT_SYMLINK_NOFOLLOW) == 0) {
            return -4;
        }
        if (errno != ENOENT) {
            return (errno == ELOOP || errno == ENOTDIR) ? -3 : -1;
        }
    }
    return 0;
}

/* One-shot whitebox race hook (always 0 in production; never exposed in public
 * MoonBit API) so whitebox tests can deterministically exercise post-rename
 * sidecar races and rollback-failure (-5) preservation paths (`Sol Confirm5 H8`). */
static int32_t g_ds_wbtest_post_rename_mode = 0;

MOONBIT_FFI_EXPORT
void ds_wbtest_arm_post_rename_race(int32_t mode) {
    g_ds_wbtest_post_rename_mode = mode;
}

static void ds_wbtest_write_marker_at(int dirfd, const char *leaf, const char *msg) {
    int fd = openat(dirfd, leaf, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd >= 0) {
        size_t len = strlen(msg);
        ssize_t written = write(fd, msg, len);
        (void)written;
        (void)close(fd);
    }
}

static void ds_wbtest_maybe_inject_post_rename(
    int is_noreplace,
    int src_parent_fd,
    const char *src_leaf,
    int dst_parent_fd,
    const char *dst_leaf
) {
    int32_t mode = g_ds_wbtest_post_rename_mode;
    if (mode == 0) return;
    g_ds_wbtest_post_rename_mode = 0;
    char wal_name[PATH_MAX];
    int n = snprintf(wal_name, sizeof(wal_name), "%s-wal", dst_leaf);
    if (n <= 0 || (size_t)n >= sizeof(wal_name)) return;
    if (is_noreplace) {
        if (mode == 1) {
            ds_wbtest_write_marker_at(dst_parent_fd, wal_name, "POST_RENAME_WAL");
        } else if (mode == 2) {
            ds_wbtest_write_marker_at(dst_parent_fd, wal_name, "POST_RENAME_WAL");
            ds_wbtest_write_marker_at(src_parent_fd, src_leaf, "BLOCKER_AT_SRC");
        }
    } else {
        if (mode == 3) {
            ds_wbtest_write_marker_at(dst_parent_fd, wal_name, "POST_EXCHANGE_WAL");
        } else if (mode == 4) {
            ds_wbtest_write_marker_at(dst_parent_fd, wal_name, "POST_EXCHANGE_WAL");
            (void)unlinkat(dst_parent_fd, dst_leaf, 0);
        }
    }
}

/*
 * H8 fail-closed confined backup rename:
 * - Always verifies destination sidecars (`-wal`, `-shm`, `-journal`) are ENOENT
 *   before AND after publishing; NEVER unlinks destination sidecars.
 * - When `noreplace != 0`: uses `renameat2(..., RENAME_NOREPLACE)`, returning -4 on EEXIST
 *   so a concurrently created destination is never clobbered. After rename succeeds, re-checks
 *   `ds_sidecars_absent_at`: if a sidecar appeared concurrently, verifies `(st_dev, st_ino)`
 *   matches the staged file and rolls back via `renameat2(dst -> src, RENAME_NOREPLACE)`,
 *   returning -4 if rollback succeeds or -5 if rollback fails (caller preserves `src`).
 * - When `noreplace == 0`: requires held `expected_dst_fd >= 0`, verifies both
 *   `fstat(expected_dst_fd)` and `fstatat(dst_parent_fd, dst_leaf, AT_SYMLINK_NOFOLLOW)`
 *   still match the pre-verification fingerprint, then uses atomic `RENAME_EXCHANGE`
 *   and immediately verifies the swapped-out inode at `src_leaf` matches the exact
 *   verified `(dev, ino, size, mtime_ns)` and that destination sidecars remain ENOENT;
 *   on race, checks swap-back `RENAME_EXCHANGE` return code (-4 on success, -5 on failure
 *   so the caller never unlinks a displaced backup left at `src_leaf`).
 */
MOONBIT_FFI_EXPORT
int32_t ds_rename_confined_checked(
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *src_rel_buf, int32_t src_rel_len,
    const uint8_t *dst_rel_buf, int32_t dst_rel_len,
    int32_t noreplace,
    int32_t expected_dst_fd,
    int64_t expected_dev,
    int64_t expected_ino,
    int64_t expected_size,
    int64_t expected_mtime_ns,
    int64_t expected_ctime_ns
) {
    char base[PATH_MAX], src_rel[PATH_MAX], dst_rel[PATH_MAX];
    if (ds_copy_cstr(base_buf, base_len, base, sizeof(base)) != 0 ||
        ds_copy_cstr(src_rel_buf, src_rel_len, src_rel, sizeof(src_rel)) != 0 ||
        ds_copy_cstr(dst_rel_buf, dst_rel_len, dst_rel, sizeof(dst_rel)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(src_rel) != 0 || ds_validate_rel_path(dst_rel) != 0) {
        return -3;
    }
    int is_escape = 0;
    int base_fd = ds_open_base_dir(base, &is_escape);
    if (base_fd < 0) return is_escape ? -3 : -1;
    uint64_t base_dev = 0, base_mnt = 0;
    if (ds_pinned_dirfd_info(base_fd, &base_dev, &base_mnt) != 0) {
        close(base_fd);
        return -1;
    }

    int src_parent_fd = -1, dst_parent_fd = -1;
    char *src_leaf = src_rel;
    char *src_slash = strrchr(src_rel, '/');
    if (src_slash) {
        *src_slash = '\0';
        src_leaf = src_slash + 1;
        src_parent_fd = ds_open_dir_chain_mnt(base_fd, src_rel, base_dev, base_mnt, 0, &is_escape);
        if (src_parent_fd < 0) {
            int saved = errno;
            close(base_fd);
            if (is_escape) return -3;
            return saved == ENOENT ? -2 : -1;
        }
    } else {
        src_parent_fd = fcntl(base_fd, F_DUPFD_CLOEXEC, 3);
        if (src_parent_fd < 0) {
            close(base_fd);
            return -1;
        }
    }

    char *dst_leaf = dst_rel;
    char *dst_slash = strrchr(dst_rel, '/');
    if (dst_slash) {
        *dst_slash = '\0';
        dst_leaf = dst_slash + 1;
        dst_parent_fd = ds_open_dir_chain_mnt(base_fd, dst_rel, base_dev, base_mnt, 0, &is_escape);
        if (dst_parent_fd < 0) {
            int saved = errno;
            close(src_parent_fd);
            close(base_fd);
            if (is_escape) return -3;
            return saved == ENOENT ? -2 : -1;
        }
    } else {
        dst_parent_fd = fcntl(base_fd, F_DUPFD_CLOEXEC, 3);
        if (dst_parent_fd < 0) {
            close(src_parent_fd);
            close(base_fd);
            return -1;
        }
    }
    close(base_fd);

    struct stat src_parent_st, dst_parent_st, src_st;
    int32_t rc = -1;
    if (fstat(src_parent_fd, &src_parent_st) != 0 ||
        fstat(dst_parent_fd, &dst_parent_st) != 0 ||
        !S_ISDIR(src_parent_st.st_mode) ||
        !S_ISDIR(dst_parent_st.st_mode) ||
        (uint64_t)src_parent_st.st_dev != base_dev ||
        (uint64_t)dst_parent_st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }
    if (fstatat(src_parent_fd, src_leaf, &src_st, AT_SYMLINK_NOFOLLOW) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = -2;
        else if (saved == ELOOP || saved == ENOTDIR) rc = -3;
        else rc = -1;
        goto done;
    }
    if (S_ISLNK(src_st.st_mode) || (uint64_t)src_st.st_dev != base_dev) {
        rc = -3;
        goto done;
    }

    int sc_rc = ds_sidecars_absent_at(dst_parent_fd, dst_leaf);
    if (sc_rc != 0) {
        rc = sc_rc;
        goto done;
    }

    if (noreplace) {
        if (renameat2(src_parent_fd, src_leaf, dst_parent_fd, dst_leaf, RENAME_NOREPLACE) != 0) {
            int saved = errno;
            if (saved == EEXIST) rc = -4;
            else if (saved == ENOENT) rc = -2;
            else if (saved == ELOOP || saved == ENOTDIR || saved == EXDEV) rc = -3;
            else rc = -1;
            goto done;
        }
        ds_wbtest_maybe_inject_post_rename(1, src_parent_fd, src_leaf, dst_parent_fd, dst_leaf);
        if (ds_sidecars_absent_at(dst_parent_fd, dst_leaf) != 0) {
            struct stat dst_after_st;
            if (fstatat(dst_parent_fd, dst_leaf, &dst_after_st, AT_SYMLINK_NOFOLLOW) == 0 &&
                S_ISREG(dst_after_st.st_mode) &&
                dst_after_st.st_dev == src_st.st_dev &&
                dst_after_st.st_ino == src_st.st_ino &&
                renameat2(dst_parent_fd, dst_leaf, src_parent_fd, src_leaf, RENAME_NOREPLACE) == 0) {
                rc = -4;
            } else {
                rc = -5;
            }
            goto done;
        }
    } else {
        if (expected_dst_fd < 0) {
            rc = -4;
            goto done;
        }
        struct stat fd_st, dst_st, swapped_st;
        if (fstat(expected_dst_fd, &fd_st) != 0) {
            rc = -4;
            goto done;
        }
        if (fstatat(dst_parent_fd, dst_leaf, &dst_st, AT_SYMLINK_NOFOLLOW) != 0) {
            rc = -4;
            goto done;
        }
        if (S_ISLNK(dst_st.st_mode) || (uint64_t)dst_st.st_dev != base_dev) {
            rc = -3;
            goto done;
        }
        if (!ds_stat_matches_fingerprint(&fd_st, expected_dev, expected_ino, expected_size, expected_mtime_ns, expected_ctime_ns) ||
            !ds_stat_matches_fingerprint(&dst_st, expected_dev, expected_ino, expected_size, expected_mtime_ns, expected_ctime_ns)) {
            rc = -4;
            goto done;
        }
        if (renameat2(src_parent_fd, src_leaf, dst_parent_fd, dst_leaf, RENAME_EXCHANGE) != 0) {
            int saved = errno;
            if (saved == ENOENT) rc = -2;
            else if (saved == ELOOP || saved == ENOTDIR || saved == EXDEV) rc = -3;
            else rc = -1;
            goto done;
        }
        ds_wbtest_maybe_inject_post_rename(0, src_parent_fd, src_leaf, dst_parent_fd, dst_leaf);
        if (ds_sidecars_absent_at(dst_parent_fd, dst_leaf) != 0 ||
            fstatat(src_parent_fd, src_leaf, &swapped_st, AT_SYMLINK_NOFOLLOW) != 0 ||
            !ds_stat_matches_exchanged_inode(&swapped_st, expected_dev, expected_ino, expected_size, expected_mtime_ns, expected_ctime_ns)) {
            if (renameat2(src_parent_fd, src_leaf, dst_parent_fd, dst_leaf, RENAME_EXCHANGE) == 0) {
                rc = -4;
            } else {
                rc = -5;
            }
            goto done;
        }
        if (unlinkat(src_parent_fd, src_leaf, 0) != 0) {
            rc = -1;
            goto done;
        }
    }

    if (fsync(dst_parent_fd) != 0) {
        rc = -1;
        goto done;
    }
    if (src_parent_st.st_ino != dst_parent_st.st_ino ||
        src_parent_st.st_dev != dst_parent_st.st_dev) {
        if (fsync(src_parent_fd) != 0) {
            rc = -1;
            goto done;
        }
    }
    rc = 0;

done:
    if (close(src_parent_fd) != 0 && rc == 0) rc = -1;
    if (close(dst_parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

MOONBIT_FFI_EXPORT
int32_t ds_rename_path_checked(
    const uint8_t *src_buf, int32_t src_len,
    const uint8_t *dst_parent_buf, int32_t dst_parent_len,
    const uint8_t *dst_leaf_buf, int32_t dst_leaf_len,
    int32_t noreplace,
    int32_t expected_dst_fd,
    int64_t expected_dev,
    int64_t expected_ino,
    int64_t expected_size,
    int64_t expected_mtime_ns,
    int64_t expected_ctime_ns
) {
    char src[PATH_MAX], dst_parent[PATH_MAX], dst_leaf[PATH_MAX];
    if (ds_copy_cstr(src_buf, src_len, src, sizeof(src)) != 0 ||
        ds_copy_cstr(dst_parent_buf, dst_parent_len, dst_parent, sizeof(dst_parent)) != 0 ||
        ds_copy_cstr(dst_leaf_buf, dst_leaf_len, dst_leaf, sizeof(dst_leaf)) != 0) {
        return -1;
    }
    if (ds_validate_rel_path(dst_leaf) != 0 || strchr(dst_leaf, '/') != NULL) return -3;
    int is_escape = 0;
    int dst_parent_fd = ds_open_base_dir(dst_parent, &is_escape);
    if (dst_parent_fd < 0) return is_escape ? -3 : -1;
    int32_t rc = -1;
    struct stat src_st;
    if (lstat(src, &src_st) != 0) {
        int saved = errno;
        if (saved == ENOENT) rc = -2;
        else if (saved == ELOOP || saved == ENOTDIR) rc = -3;
        else rc = -1;
        goto done;
    }
    if (S_ISLNK(src_st.st_mode)) {
        rc = -3;
        goto done;
    }
    int sc_rc = ds_sidecars_absent_at(dst_parent_fd, dst_leaf);
    if (sc_rc != 0) {
        rc = sc_rc;
        goto done;
    }
    if (noreplace) {
        if (renameat2(AT_FDCWD, src, dst_parent_fd, dst_leaf, RENAME_NOREPLACE) != 0) {
            int saved = errno;
            if (saved == EEXIST) rc = -4;
            else if (saved == ENOENT) rc = -2;
            else if (saved == ELOOP || saved == ENOTDIR || saved == EXDEV) rc = -3;
            else rc = -1;
            goto done;
        }
        ds_wbtest_maybe_inject_post_rename(1, AT_FDCWD, src, dst_parent_fd, dst_leaf);
        if (ds_sidecars_absent_at(dst_parent_fd, dst_leaf) != 0) {
            struct stat dst_after_st;
            if (fstatat(dst_parent_fd, dst_leaf, &dst_after_st, AT_SYMLINK_NOFOLLOW) == 0 &&
                S_ISREG(dst_after_st.st_mode) &&
                dst_after_st.st_dev == src_st.st_dev &&
                dst_after_st.st_ino == src_st.st_ino &&
                renameat2(dst_parent_fd, dst_leaf, AT_FDCWD, src, RENAME_NOREPLACE) == 0) {
                rc = -4;
            } else {
                rc = -5;
            }
            goto done;
        }
    } else {
        if (expected_dst_fd < 0) {
            rc = -4;
            goto done;
        }
        struct stat fd_st, dst_st, swapped_st;
        if (fstat(expected_dst_fd, &fd_st) != 0 ||
            fstatat(dst_parent_fd, dst_leaf, &dst_st, AT_SYMLINK_NOFOLLOW) != 0) {
            rc = -4;
            goto done;
        }
        if (S_ISLNK(dst_st.st_mode)) {
            rc = -3;
            goto done;
        }
        if (!ds_stat_matches_fingerprint(&fd_st, expected_dev, expected_ino, expected_size, expected_mtime_ns, expected_ctime_ns) ||
            !ds_stat_matches_fingerprint(&dst_st, expected_dev, expected_ino, expected_size, expected_mtime_ns, expected_ctime_ns)) {
            rc = -4;
            goto done;
        }
        if (renameat2(AT_FDCWD, src, dst_parent_fd, dst_leaf, RENAME_EXCHANGE) != 0) {
            int saved = errno;
            if (saved == ENOENT) rc = -2;
            else if (saved == ELOOP || saved == ENOTDIR || saved == EXDEV) rc = -3;
            else rc = -1;
            goto done;
        }
        ds_wbtest_maybe_inject_post_rename(0, AT_FDCWD, src, dst_parent_fd, dst_leaf);
        if (ds_sidecars_absent_at(dst_parent_fd, dst_leaf) != 0 ||
            lstat(src, &swapped_st) != 0 ||
            !ds_stat_matches_exchanged_inode(&swapped_st, expected_dev, expected_ino, expected_size, expected_mtime_ns, expected_ctime_ns)) {
            if (renameat2(AT_FDCWD, src, dst_parent_fd, dst_leaf, RENAME_EXCHANGE) == 0) {
                rc = -4;
            } else {
                rc = -5;
            }
            goto done;
        }
        if (unlink(src) != 0) {
            rc = -1;
            goto done;
        }
    }
    rc = fsync(dst_parent_fd) == 0 ? 0 : -1;
done:
    if (close(dst_parent_fd) != 0 && rc == 0) rc = -1;
    return rc;
}

static inline uint32_t ds_rotr32(uint32_t x, unsigned n) {
    return (x >> n) | (x << (32U - n));
}

static void ds_sha256_transform(uint32_t state[8], const uint8_t block[64]) {
    static const uint32_t k[64] = {
        0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U,
        0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
        0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
        0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
        0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU,
        0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
        0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
        0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
        0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
        0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
        0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U,
        0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
        0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U,
        0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
        0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
        0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U
    };
    uint32_t w[64];
    for (int i = 0; i < 16; i++) {
        w[i] = ((uint32_t)block[i * 4] << 24) |
               ((uint32_t)block[i * 4 + 1] << 16) |
               ((uint32_t)block[i * 4 + 2] << 8) |
               (uint32_t)block[i * 4 + 3];
    }
    for (int i = 16; i < 64; i++) {
        uint32_t s0 = ds_rotr32(w[i - 15], 7) ^ ds_rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3);
        uint32_t s1 = ds_rotr32(w[i - 2], 17) ^ ds_rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
    uint32_t a = state[0], b = state[1], c = state[2], d = state[3];
    uint32_t e = state[4], f = state[5], g = state[6], h = state[7];
    for (int i = 0; i < 64; i++) {
        uint32_t s1 = ds_rotr32(e, 6) ^ ds_rotr32(e, 11) ^ ds_rotr32(e, 25);
        uint32_t ch = (e & f) ^ ((~e) & g);
        uint32_t temp1 = h + s1 + ch + k[i] + w[i];
        uint32_t s0 = ds_rotr32(a, 2) ^ ds_rotr32(a, 13) ^ ds_rotr32(a, 22);
        uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
        uint32_t temp2 = s0 + maj;
        h = g; g = f; f = e; e = d + temp1;
        d = c; c = b; b = a; a = temp1 + temp2;
    }
    state[0] += a; state[1] += b; state[2] += c; state[3] += d;
    state[4] += e; state[5] += f; state[6] += g; state[7] += h;
}

MOONBIT_FFI_EXPORT
int32_t ds_sha256_file(const uint8_t *path_buf, int32_t path_len, uint8_t *out32) {
    char path[PATH_MAX];
    if (!out32 || ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 || path[0] == '\0') {
        return -1;
    }
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        close(fd);
        return -1;
    }
    uint32_t state[8] = {
        0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
        0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U
    };
    uint8_t buf[16384];
    uint8_t rem[64];
    size_t rem_len = 0;
    uint64_t total_bytes = 0;
    for (;;) {
        ssize_t n = read(fd, buf, sizeof(buf));
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) {
            close(fd);
            return -1;
        }
        if (n == 0) break;
        total_bytes += (uint64_t)n;
        size_t off = 0;
        size_t avail = (size_t)n;
        if (rem_len > 0) {
            size_t need = 64 - rem_len;
            size_t take = avail < need ? avail : need;
            memcpy(rem + rem_len, buf, take);
            rem_len += take;
            off += take;
            avail -= take;
            if (rem_len == 64) {
                ds_sha256_transform(state, rem);
                rem_len = 0;
            }
        }
        while (avail >= 64) {
            ds_sha256_transform(state, buf + off);
            off += 64;
            avail -= 64;
        }
        if (avail > 0) {
            memcpy(rem, buf + off, avail);
            rem_len = avail;
        }
    }
    if (close(fd) != 0) return -1;
    uint64_t bit_len = total_bytes * 8ULL;
    rem[rem_len++] = 0x80U;
    if (rem_len > 56) {
        memset(rem + rem_len, 0, 64 - rem_len);
        ds_sha256_transform(state, rem);
        rem_len = 0;
    }
    memset(rem + rem_len, 0, 56 - rem_len);
    for (int i = 0; i < 8; i++) {
        rem[56 + i] = (uint8_t)((bit_len >> (56 - i * 8)) & 0xffU);
    }
    ds_sha256_transform(state, rem);
    for (int i = 0; i < 8; i++) {
        out32[i * 4]     = (uint8_t)((state[i] >> 24) & 0xffU);
        out32[i * 4 + 1] = (uint8_t)((state[i] >> 16) & 0xffU);
        out32[i * 4 + 2] = (uint8_t)((state[i] >> 8) & 0xffU);
        out32[i * 4 + 3] = (uint8_t)(state[i] & 0xffU);
    }
    return 0;
}

static int ds_remove_at(int dirfd, const char *name, uint64_t dev, unsigned depth) {
    struct stat st;
    if (depth > 256) return -1;
    if (fstatat(dirfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0) return errno == ENOENT ? 0 : -1;
    if ((uint64_t)st.st_dev != dev || (depth == 0 && S_ISLNK(st.st_mode))) return -1;
    if (!S_ISDIR(st.st_mode)) return unlinkat(dirfd, name, 0);

    int fd = openat(dirfd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat opened;
    if (fstat(fd, &opened) != 0 || opened.st_dev != st.st_dev || opened.st_ino != st.st_ino) {
        close(fd);
        return -1;
    }
    DIR *dir = fdopendir(fd);
    if (!dir) { close(fd); return -1; }
    int rc = 0;
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) {
            if (errno) rc = -1;
            break;
        }
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        if (ds_remove_at(fd, entry->d_name, dev, depth + 1) != 0) { rc = -1; break; }
    }
    if (rc == 0 && (fstatat(dirfd, name, &opened, AT_SYMLINK_NOFOLLOW) != 0 ||
                    opened.st_dev != st.st_dev || opened.st_ino != st.st_ino)) rc = -1;
    if (closedir(dir) != 0) rc = -1;
    return rc == 0 ? unlinkat(dirfd, name, AT_REMOVEDIR) : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_purge_tree(const uint8_t *root_buf, int32_t root_len,
                      const uint8_t *rel_buf, int32_t rel_len, int64_t expected_dev_id) {
    char root[PATH_MAX], rel[PATH_MAX];
    if (expected_dev_id <= 0 || ds_copy_cstr(root_buf, root_len, root, sizeof(root)) != 0 ||
        ds_copy_cstr(rel_buf, rel_len, rel, sizeof(rel)) != 0 ||
        root[0] != '/' || !root[1] || !rel[0] || rel[0] == '/') return -1;
    int fsroot = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fsroot < 0) return -1;
    int fd = ds_open_dir_chain(fsroot, root + 1, 0);
    close(fsroot);
    if (fd < 0) return -1;
    uint64_t expected_dev = (uint64_t)expected_dev_id;
    struct stat st;
    struct statfs fs;
    if (fstat(fd, &st) != 0 || (uint64_t)st.st_dev != expected_dev ||
        fstatfs(fd, &fs) != 0 || fs.f_type != TMPFS_MAGIC) {
        close(fd);
        return -1;
    }
    char *name = rel;
    char *slash = strrchr(rel, '/');
    if (slash) {
        *slash = '\0';
        name = slash + 1;
        int parent = ds_open_dir_chain(fd, rel, expected_dev);
        close(fd);
        if (parent < 0) return -1;
        fd = parent;
    }
    int rc = -1;
    if (name[0] && strcmp(name, ".") != 0 && strcmp(name, "..") != 0) {
        rc = ds_remove_at(fd, name, expected_dev, 0);
    }
    return close(fd) == 0 ? rc : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_flock_acquire(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    int fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK, 0600);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_nlink != 1) {
        close(fd);
        return -1;
    }
    int rc;
    do { rc = flock(fd, LOCK_EX | LOCK_NB); } while (rc != 0 && errno == EINTR);
    if (rc == 0) return fd;
    int result = errno == EWOULDBLOCK ? -2 : -1;
    close(fd);
    return result;
}

MOONBIT_FFI_EXPORT
int32_t ds_flock_release(int32_t fd) {
    int rc;
    do { rc = flock(fd, LOCK_UN); } while (rc != 0 && errno == EINTR);
    return close(fd) == 0 ? rc : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_getrandom_bytes(uint8_t *out_buf, int32_t nbytes) {
    if (nbytes < 0) return -1;
    int32_t pos = 0;
    while (pos < nbytes) {
        ssize_t n = getrandom(out_buf + pos, (size_t)(nbytes - pos), 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        pos += (int32_t)n;
    }
    if (pos == nbytes) return 0;
    int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    while (pos < nbytes) {
        ssize_t n = read(fd, out_buf + pos, (size_t)(nbytes - pos));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        pos += (int32_t)n;
    }
    return close(fd) == 0 && pos == nbytes ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_file_mode(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    struct stat st;
    if (ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0 ||
        lstat(path, &st) != 0) return -1;
    return st.st_mode & 07777;
}

MOONBIT_FFI_EXPORT
int32_t ds_chmod(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
    char path[PATH_MAX];
    if (mode < 0 || mode > 07777 ||
        ds_copy_cstr(path_buf, path_len, path, sizeof(path)) != 0) return -1;
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return -1;
    struct stat st;
    int rc = -1;
    if (fstat(fd, &st) == 0 && (S_ISREG(st.st_mode) || S_ISDIR(st.st_mode)) &&
        fchmod(fd, (mode_t)mode) == 0) rc = fsync(fd);
    return close(fd) == 0 ? rc : -1;
}

MOONBIT_FFI_EXPORT
int32_t ds_getuid(void) { return (int32_t)getuid(); }

MOONBIT_FFI_EXPORT
int32_t ds_geteuid(void) { return (int32_t)geteuid(); }

MOONBIT_FFI_EXPORT
int32_t ds_getpid(void) { return (int32_t)getpid(); }

/* Only exec an explicit executable. In particular, ENOEXEC never starts a shell. */
static void ds_exec_direct(char *const argv[], const char *search) {
    if (strchr(argv[0], '/')) {
        execv(argv[0], argv);
        return;
    }
    for (const char *p = search; *p;) {
        const char *end = strchr(p, ':');
        size_t len = end ? (size_t)(end - p) : strlen(p);
        size_t name_len = strlen(argv[0]);
        if (len > 0 && p[0] == '/' && len + 1 + name_len < PATH_MAX) {
            char file[PATH_MAX];
            memcpy(file, p, len);
            file[len] = '/';
            memcpy(file + len + 1, argv[0], name_len + 1);
            execv(file, argv);
            if (errno != ENOENT && errno != ENOTDIR && errno != EACCES) return;
        }
        if (!end) break;
        p = end + 1;
    }
}

/* Keep pipe and /dev/null descriptors clear of the child stdio targets. */
static int ds_move_above_stdio(int *fd) {
    if (*fd > STDERR_FILENO) return 0;
    int replacement = fcntl(*fd, F_DUPFD_CLOEXEC, STDERR_FILENO + 1);
    if (replacement < 0) return -1;
    close(*fd);
    *fd = replacement;
    return 0;
}

/* Return exit status, or a negative error code. On failure, no partial output is valid. */
MOONBIT_FFI_EXPORT
int32_t ds_run_argv(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *cwd_buf, int32_t cwd_len,
    uint8_t *out_buf, int32_t out_cap,
    uint8_t *err_buf, int32_t err_cap,
    int32_t *lens_out, int32_t timeout_ms
) {
    lens_out[0] = lens_out[1] = 0;
    char cwd[PATH_MAX];
    if (argv_len <= 0 || timeout_ms <= 0 || out_cap < 0 || err_cap < 0 ||
        ds_copy_cstr(cwd_buf, cwd_len, cwd, sizeof(cwd)) != 0) return -2;

    char *copy = malloc((size_t)argv_len);
    if (!copy) return -1;
    memcpy(copy, argv_buf, (size_t)argv_len);
    char *argv[256];
    int argc = 0, pos = 0;
    while (pos < argv_len) {
        if (argc == 255) { free(copy); return -2; }
        char *end = memchr(copy + pos, 0, (size_t)(argv_len - pos));
        if (!end) { free(copy); return -2; }
        argv[argc++] = copy + pos;
        pos = (int)(end - copy) + 1;
    }
    argv[argc] = NULL;
    if (argv[0][0] == '\0' || strlen(argv[0]) >= PATH_MAX) { free(copy); return -2; }
    const char *search = getenv("PATH");
    if (!search) search = "/usr/bin:/bin";

    int32_t result = -1;
    int out_pipe[2] = {-1, -1}, err_pipe[2] = {-1, -1};
    int devnull = -1;
    pid_t pid = -1;
    if (pipe2(out_pipe, O_CLOEXEC) < 0 || pipe2(err_pipe, O_CLOEXEC) < 0) goto done;
    if (fcntl(out_pipe[0], F_SETFL, O_NONBLOCK) < 0 ||
        fcntl(err_pipe[0], F_SETFL, O_NONBLOCK) < 0) goto done;
    devnull = open("/dev/null", O_RDONLY | O_CLOEXEC);
    if (devnull < 0 || ds_move_above_stdio(&devnull) != 0) goto done;
    for (int i = 0; i < 2; i++) {
        if (ds_move_above_stdio(&out_pipe[i]) != 0 ||
            ds_move_above_stdio(&err_pipe[i]) != 0) goto done;
    }
    int64_t start = ds_clock_monotonic_ms();
    if (start < 0) goto done;
    int64_t deadline = start + timeout_ms;

    pid = fork();
    if (pid < 0) goto done;
    if (pid == 0) {
        if (setpgid(0, 0) < 0 || dup2(devnull, STDIN_FILENO) < 0 ||
            dup2(out_pipe[1], STDOUT_FILENO) < 0 || dup2(err_pipe[1], STDERR_FILENO) < 0) _exit(126);
        close(devnull);
        close(out_pipe[0]);
        close(out_pipe[1]);
        close(err_pipe[0]);
        close(err_pipe[1]);
        if (cwd[0] && chdir(cwd) != 0) _exit(126);
        ds_exec_direct(argv, search);
        _exit(127);
    }

    /* Both sides attempt setpgid so a timeout also stops descendants holding pipes. */
    (void)setpgid(pid, pid);
    close(devnull); devnull = -1;
    close(out_pipe[1]); out_pipe[1] = -1;
    close(err_pipe[1]); err_pipe[1] = -1;
    struct pollfd streams[2] = {{out_pipe[0], POLLIN, 0}, {err_pipe[0], POLLIN, 0}};
    int *fds[2] = {&out_pipe[0], &err_pipe[0]};
    const int32_t caps[2] = {out_cap, err_cap};
    uint8_t *buffers[2] = {out_buf, err_buf};
    int32_t lengths[2] = {0, 0};
    for (;;) {
        int both_closed = streams[0].fd < 0 && streams[1].fd < 0;
        if (both_closed) {
            int status;
            pid_t waited = waitpid(pid, &status, WNOHANG);
            if (waited == pid) {
                pid = -1;
                if (WIFEXITED(status)) result = WEXITSTATUS(status);
                else if (WIFSIGNALED(status)) result = 128 + WTERMSIG(status);
                else result = -5;
                lens_out[0] = lengths[0];
                lens_out[1] = lengths[1];
                goto done;
            }
            if (waited < 0 && errno != EINTR) {
                if (errno == ECHILD) pid = -1;
                result = -5;
                goto done;
            }
        }
        int64_t now = ds_clock_monotonic_ms();
        if (now < 0) goto done;
        if (now >= deadline) { result = -3; goto done; }
        int wait_ms = (int)(deadline - now);
        if (both_closed && wait_ms > 10) wait_ms = 10;
        int ready = poll(streams, 2, wait_ms);
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 0) goto done;
        for (int i = 0; i < 2; i++) {
            if (!streams[i].revents) continue;
            uint8_t chunk[8192];
            ssize_t n = read(streams[i].fd, chunk, sizeof(chunk));
            if (n < 0 && (errno == EINTR || errno == EAGAIN)) continue;
            if (n < 0) goto done;
            if (n == 0) {
                close(streams[i].fd);
                streams[i].fd = *fds[i] = -1;
            } else {
                if (n > caps[i] - lengths[i]) { result = -4; goto done; }
                memcpy(buffers[i] + lengths[i], chunk, (size_t)n);
                lengths[i] += (int32_t)n;
            }
        }
    }

done:
    if (pid > 0) {
        (void)kill(-pid, SIGKILL);
        (void)kill(pid, SIGKILL);
        pid_t waited;
        do { waited = waitpid(pid, NULL, 0); } while (waited < 0 && errno == EINTR);
        if (waited < 0) result = -5;
    }
    if (devnull >= 0) close(devnull);
    for (int i = 0; i < 2; i++) {
        if (out_pipe[i] >= 0) close(out_pipe[i]);
        if (err_pipe[i] >= 0) close(err_pipe[i]);
    }
    free(copy);
    return result;
}
