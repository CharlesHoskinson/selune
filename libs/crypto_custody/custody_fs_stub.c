/*
 * POSIX C11 durable filesystem & OS entropy stub for hoskinson/agentic_crypto_custody
 * (`native` target only). Implements atomic write-fsync-rename-dirfsync, symlink-safe
 * reads, exclusive directory flock, and getrandom(2) lineage entropy.
 */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#if defined(SELUNE_RELEASE_BUILD) && defined(SELUNE_CUSTODY_TEST_HOOKS)
#error "SELUNE_CUSTODY_TEST_HOOKS is forbidden in SELUNE_RELEASE_BUILD"
#endif

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

#define CUSTODY_FS_MAX_PATH 1024
#define CUSTODY_FS_MAX_FILE (16 * 1024 * 1024)
#define CUSTODY_FS_MAX_LOCKS 256
#ifdef SELUNE_CUSTODY_TEST_HOOKS
#define CUSTODY_TEST_PREFIX "/tmp/selune-v030-custody-"
#endif

/*
 * Single canonical return-code enum shared across ALL `custody_fs_*` and `*_at`
 * wrappers (`B-03`). Every negative status code has ONE unambiguous meaning:
 *   0  CUSTODY_FS_OK            success (or >= 0 fd/byte-count/removed-count)
 *  -1  CUSTODY_FS_ERR_IO        generic/definite pre-commit I/O error or invalid arguments (incl. negative len/cap)
 *  -2  CUSTODY_FS_ERR_AMBIGUOUS ambiguous post-rename/post-write sync or rollback failure (caller MUST fence)
 *  -3  CUSTODY_FS_ERR_NOT_FOUND ENOENT (file absent; ONLY returned by size/read queries)
 *  -4  CUSTODY_FS_ERR_IDENTITY  lock/dir/anchor-dir/wal `(st_dev, st_ino)` identity mismatch (ConflictDetected)
 *  -5  CUSTODY_FS_ERR_FORK      called from forked child (`getpid() != owner_pid`) (ForbiddenCapability)
 *  -6  CUSTODY_FS_ERR_TOO_LARGE file/data exceeds `CUSTODY_FS_MAX_FILE`, or read target exceeds caller `cap` (with `*out_actual_size` set when <= `CUSTODY_FS_MAX_FILE`)
 *  -7  CUSTODY_FS_ERR_LOCKED    exclusive flock held by another instance (EWOULDBLOCK/EAGAIN)
 *  -8  CUSTODY_FS_ERR_WAL_SIZE  on-disk or open-fd `wal.v3` byte length differs from `expected_wal_size` (ConflictDetected)
 */
typedef enum {
  CUSTODY_FS_OK = 0,
  CUSTODY_FS_ERR_IO = -1,
  CUSTODY_FS_ERR_AMBIGUOUS = -2,
  CUSTODY_FS_ERR_NOT_FOUND = -3,
  CUSTODY_FS_ERR_IDENTITY = -4,
  CUSTODY_FS_ERR_FORK = -5,
  CUSTODY_FS_ERR_TOO_LARGE = -6,
  CUSTODY_FS_ERR_LOCKED = -7,
  CUSTODY_FS_ERR_WAL_SIZE = -8,
} custody_fs_rc_t;

MOONBIT_FFI_EXPORT
int32_t custody_fs_rc_code(int32_t idx) {
  switch (idx) {
    case 0: return CUSTODY_FS_OK;
    case 1: return CUSTODY_FS_ERR_IO;
    case 2: return CUSTODY_FS_ERR_AMBIGUOUS;
    case 3: return CUSTODY_FS_ERR_NOT_FOUND;
    case 4: return CUSTODY_FS_ERR_IDENTITY;
    case 5: return CUSTODY_FS_ERR_FORK;
    case 6: return CUSTODY_FS_ERR_TOO_LARGE;
    case 7: return CUSTODY_FS_ERR_LOCKED;
    case 8: return CUSTODY_FS_ERR_WAL_SIZE;
    default: return -999;
  }
}

typedef struct {
  int in_use;
  int32_t fd;
  int32_t dir_fd;
  int32_t anchor_dir_fd;
  int anchor_same_dir;
  int anchor_pinned;
  pid_t owner_pid;
  dev_t lock_dev;
  ino_t lock_ino;
  dev_t dir_dev;
  ino_t dir_ino;
  dev_t anchor_dir_dev;
  ino_t anchor_dir_ino;
} custody_lock_entry_t;

static uint64_t g_custody_tmp_seq = 0;
static uint64_t g_custody_mkdir_parent_fsync_count = 0;
static atomic_flag g_custody_locks_spin = ATOMIC_FLAG_INIT;
static custody_lock_entry_t g_custody_locks[CUSTODY_FS_MAX_LOCKS];

#ifdef SELUNE_CUSTODY_TEST_HOOKS
/* Strictly `/tmp/selune-v030-custody-`-scoped fault-injection counters (compiled ONLY with `-DSELUNE_CUSTODY_TEST_HOOKS`, `B-20`). */
static int32_t g_custody_test_fail_post_rename_fsync = 0;
static int32_t g_custody_test_fail_pre_rename_write = 0;
static int32_t g_custody_test_fail_mkdir_parent_fsync = 0;
static int32_t g_custody_test_fail_file_fsync = 0;
static int32_t g_custody_test_fail_anchor_write = 0;
static int32_t g_custody_test_fail_anchor_write_nth = 0;
static int32_t g_custody_test_fail_wal_short_write = 0;
static int32_t g_custody_test_fail_wal_rollback_ftruncate = 0;
static int32_t g_custody_test_fail_wal_rollback_fdatasync = 0;
static int32_t g_custody_test_fail_wal_rollback_verify = 0;
#endif

static int verify_owned_dir_mode(const struct stat *st) {
  if (!st || !S_ISDIR(st->st_mode)) {
    return 0;
  }
  if (st->st_uid != geteuid()) {
    return 0;
  }
  if ((st->st_mode & (S_IWGRP | S_IWOTH)) != 0) {
    return 0;
  }
  return 1;
}

static void close_lock_entry_dups(custody_lock_entry_t *entry) {
  if (!entry) {
    return;
  }
  int32_t d = entry->dir_fd;
  int32_t a = entry->anchor_dir_fd;
  entry->dir_fd = -1;
  entry->anchor_dir_fd = -1;
  if (d >= 0) {
    close(d);
  }
  if (a >= 0 && a != d) {
    close(a);
  }
}

static void locks_spin_lock(void) {
  while (atomic_flag_test_and_set_explicit(&g_custody_locks_spin, memory_order_acquire)) {
  }
}

static void locks_spin_unlock(void) {
  atomic_flag_clear_explicit(&g_custody_locks_spin, memory_order_release);
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
static int is_scoped_test_path(const char *path) {
  size_t plen = strlen(CUSTODY_TEST_PREFIX);
  return path != NULL &&
         strncmp(path, CUSTODY_TEST_PREFIX, plen) == 0 &&
         strstr(path, "..") == NULL;
}
#endif

static int copy_cpath(const uint8_t *buf, int32_t len, char out[CUSTODY_FS_MAX_PATH]) {
  if (!buf || len <= 0 || len >= CUSTODY_FS_MAX_PATH) {
    return -1;
  }
  for (int32_t i = 0; i < len; i++) {
    if (buf[i] == 0) {
      return -1;
    }
    out[i] = (char)buf[i];
  }
  out[len] = '\0';
  return 0;
}

static int extract_parent_dir(const char *target_path, char dir_path[CUSTODY_FS_MAX_PATH]) {
  size_t len = strlen(target_path);
  while (len > 1 && target_path[len - 1] == '/') {
    len--;
  }
  const char *slash = NULL;
  for (size_t i = 0; i < len; i++) {
    if (target_path[i] == '/') {
      slash = target_path + i;
    }
  }
  if (!slash) {
    strcpy(dir_path, ".");
  } else if (slash == target_path) {
    strcpy(dir_path, "/");
  } else {
    size_t dlen = (size_t)(slash - target_path);
    if (dlen >= CUSTODY_FS_MAX_PATH) {
      return -1;
    }
    memcpy(dir_path, target_path, dlen);
    dir_path[dlen] = '\0';
  }
  return 0;
}

static int fsync_dir_path(const char *dir_path) {
  int dfd = open(dir_path, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
  if (dfd < 0) {
    return -1;
  }
  int rc = fsync(dfd);
  int saved_errno = errno;
  close(dfd);
  if (rc != 0) {
    errno = saved_errno;
    return -1;
  }
  return 0;
}

static int fsync_parent_dir(const char *target_path) {
  char dir_path[CUSTODY_FS_MAX_PATH];
  if (extract_parent_dir(target_path, dir_path) != 0) {
    return -1;
  }
  return fsync_dir_path(dir_path);
}

MOONBIT_FFI_EXPORT
uint64_t custody_fs_mkdir_parent_fsync_count(void) {
  return g_custody_mkdir_parent_fsync_count;
}

MOONBIT_FFI_EXPORT
int32_t custody_fs_getpid(void) {
  return (int32_t)getpid();
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_post_rename_fsync(int32_t count) {
  g_custody_test_fail_post_rename_fsync = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_pre_rename_write(int32_t count) {
  g_custody_test_fail_pre_rename_write = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_mkdir_parent_fsync(int32_t count) {
  g_custody_test_fail_mkdir_parent_fsync = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_file_fsync(int32_t count) {
  g_custody_test_fail_file_fsync = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_anchor_write(int32_t count) {
  g_custody_test_fail_anchor_write = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_anchor_write_on_nth(int32_t nth) {
  g_custody_test_fail_anchor_write_nth = nth > 0 ? nth : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_wal_short_write(int32_t count) {
  g_custody_test_fail_wal_short_write = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_wal_rollback_ftruncate(int32_t count) {
  g_custody_test_fail_wal_rollback_ftruncate = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_wal_rollback_fdatasync(int32_t count) {
  g_custody_test_fail_wal_rollback_fdatasync = count > 0 ? count : 0;
}

MOONBIT_FFI_EXPORT
void custody_fs_test_set_fail_wal_rollback_verify(int32_t count) {
  g_custody_test_fail_wal_rollback_verify = count > 0 ? count : 0;
}

static int has_anchor_suffix(const char *path) {
  const char *suf = ".anchor";
  size_t plen = strlen(path);
  size_t slen = strlen(suf);
  return plen >= slen && strcmp(path + plen - slen, suf) == 0;
}
#endif

MOONBIT_FFI_EXPORT
int32_t custody_fs_getrandom(uint8_t *out_buf, int32_t len) {
  if (!out_buf || len <= 0 || len > 4096) {
    return -1;
  }
  int32_t off = 0;
  while (off < len) {
    ssize_t n = getrandom(out_buf + off, (size_t)(len - off), 0);
    if (n < 0) {
      if (errno == EINTR) {
        continue;
      }
      int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
      if (fd < 0) {
        return -1;
      }
      while (off < len) {
        ssize_t r = read(fd, out_buf + off, (size_t)(len - off));
        if (r <= 0) {
          if (r < 0 && errno == EINTR) {
            continue;
          }
          close(fd);
          return -1;
        }
        off += (int32_t)r;
      }
      close(fd);
      return off;
    }
    off += (int32_t)n;
  }
  return off;
}

static int mkdir_and_fsync_parent(const char *path, mode_t mode, int *out_created) {
  if (out_created) {
    *out_created = 0;
  }
  if (mkdir(path, mode) == 0) {
    if (out_created) {
      *out_created = 1;
    }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
    if (g_custody_test_fail_mkdir_parent_fsync > 0 && is_scoped_test_path(path)) {
      g_custody_test_fail_mkdir_parent_fsync--;
      return -1;
    }
#endif
    if (fsync_parent_dir(path) != 0) {
      return -1;
    }
    g_custody_mkdir_parent_fsync_count++;
    return 0;
  }
  if (errno == EEXIST) {
    return 0;
  }
  return -1;
}

MOONBIT_FFI_EXPORT
int32_t custody_fs_mkdir_p(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  size_t n = strlen(path);
  while (n > 1 && path[n - 1] == '/') {
    path[--n] = '\0';
  }
  for (size_t i = 1; i < n; i++) {
    if (path[i] == '/') {
      if (path[i - 1] == '/') {
        continue;
      }
      path[i] = '\0';
      if (mkdir_and_fsync_parent(path, (mode_t)mode, NULL) != 0) {
        return -1;
      }
      path[i] = '/';
    }
  }
  int leaf_created = 0;
  if (mkdir_and_fsync_parent(path, (mode_t)mode, &leaf_created) != 0) {
    return -1;
  }
  struct stat st;
  if (lstat(path, &st) != 0 || !S_ISDIR(st.st_mode)) {
    return -1;
  }
  if (leaf_created) {
    if (fsync_dir_path(path) != 0) {
      return -1;
    }
  }
  return 0;
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
/*
 * Test-only path-based helpers strictly restricted to `/tmp/selune-v030-custody-`
 * and compiled ONLY when `-DSELUNE_CUSTODY_TEST_HOOKS` is explicitly enabled (`B-20`).
 * Production code uses ONLY lock-pinned `dirfd`-anchored `*_at` functions.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_atomic_write(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data,
    int32_t data_len) {
  if (!data && data_len != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (data_len < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (data_len > CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  char target[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, target) != 0 || !is_scoped_test_path(target)) {
    return CUSTODY_FS_ERR_IO;
  }
  if (g_custody_test_fail_anchor_write > 0 && has_anchor_suffix(target)) {
    g_custody_test_fail_anchor_write--;
    return CUSTODY_FS_ERR_IO;
  }
  if (g_custody_test_fail_pre_rename_write > 0 && !has_anchor_suffix(target)) {
    g_custody_test_fail_pre_rename_write--;
    return CUSTODY_FS_ERR_IO;
  }
  struct stat st;
  if (lstat(target, &st) == 0 && S_ISLNK(st.st_mode)) {
    return CUSTODY_FS_ERR_IO;
  }
  char tmp_path[CUSTODY_FS_MAX_PATH];
  g_custody_tmp_seq++;
  int written_name = snprintf(
      tmp_path,
      sizeof(tmp_path),
      "%s.tmp.%ld.%llu",
      target,
      (long)getpid(),
      (unsigned long long)g_custody_tmp_seq);
  if (written_name <= 0 || (size_t)written_name >= sizeof(tmp_path)) {
    return CUSTODY_FS_ERR_IO;
  }
  int fd = open(tmp_path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
  if (fd < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  int32_t off = 0;
  while (off < data_len) {
    ssize_t w = write(fd, data + off, (size_t)(data_len - off));
    if (w < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      unlink(tmp_path);
      return CUSTODY_FS_ERR_IO;
    }
    off += (int32_t)w;
  }
  if (g_custody_test_fail_file_fsync > 0 && !has_anchor_suffix(target)) {
    g_custody_test_fail_file_fsync--;
    close(fd);
    unlink(tmp_path);
    return CUSTODY_FS_ERR_IO;
  }
  if (fsync(fd) != 0) {
    close(fd);
    unlink(tmp_path);
    return CUSTODY_FS_ERR_IO;
  }
  if (close(fd) != 0) {
    unlink(tmp_path);
    return CUSTODY_FS_ERR_IO;
  }
  if (rename(tmp_path, target) != 0) {
    unlink(tmp_path);
    return CUSTODY_FS_ERR_IO;
  }
  if (g_custody_test_fail_post_rename_fsync > 0) {
    g_custody_test_fail_post_rename_fsync--;
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
  if (fsync_parent_dir(target) != 0) {
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
  return CUSTODY_FS_OK;
}

/* Test-only path-based size helper strictly scoped to `/tmp/selune-v030-custody-`. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_file_size(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0 || !is_scoped_test_path(path)) {
    return CUSTODY_FS_ERR_IO;
  }
  struct stat st;
  if (lstat(path, &st) != 0) {
    if (errno == ENOENT) {
      return CUSTODY_FS_ERR_NOT_FOUND;
    }
    return CUSTODY_FS_ERR_IO;
  }
  if (!S_ISREG(st.st_mode)) {
    return CUSTODY_FS_ERR_IO;
  }
  if (st.st_size < 0 || st.st_size > (off_t)CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  return (int32_t)st.st_size;
}

/* Test-only path-based read helper strictly scoped to `/tmp/selune-v030-custody-`. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_read_file(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t cap) {
  if (!out_buf || cap < 0 || cap > CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_IO;
  }
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0 || !is_scoped_test_path(path)) {
    return CUSTODY_FS_ERR_IO;
  }
  int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    if (errno == ENOENT) {
      return CUSTODY_FS_ERR_NOT_FOUND;
    }
    return CUSTODY_FS_ERR_IO;
  }
  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
    close(fd);
    return CUSTODY_FS_ERR_IO;
  }
  if (st.st_size < 0 || st.st_size > (off_t)cap) {
    close(fd);
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  int32_t target_len = (int32_t)st.st_size;
  int32_t off = 0;
  while (off < target_len) {
    ssize_t r = read(fd, out_buf + off, (size_t)(target_len - off));
    if (r < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      return CUSTODY_FS_ERR_IO;
    }
    if (r == 0) {
      break;
    }
    off += (int32_t)r;
  }
  close(fd);
  if (off != target_len) {
    return CUSTODY_FS_ERR_IO;
  }
  return off;
}
#endif /* SELUNE_CUSTODY_TEST_HOOKS */

MOONBIT_FFI_EXPORT
int32_t custody_fs_acquire_flock(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  char dir_path[CUSTODY_FS_MAX_PATH];
  if (extract_parent_dir(path, dir_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  struct stat dir_st;
  if (lstat(dir_path, &dir_st) != 0 || !verify_owned_dir_mode(&dir_st)) {
    return CUSTODY_FS_ERR_IO;
  }
  int dir_fd = open(dir_path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (dir_fd < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  struct stat dir_fd_st;
  if (fstat(dir_fd, &dir_fd_st) != 0 ||
      !verify_owned_dir_mode(&dir_fd_st) ||
      dir_fd_st.st_dev != dir_st.st_dev ||
      dir_fd_st.st_ino != dir_st.st_ino) {
    close(dir_fd);
    return CUSTODY_FS_ERR_IO;
  }
  const char *slash = strrchr(path, '/');
  const char *lock_rel = slash ? slash + 1 : path;
  if (strcmp(lock_rel, "custody.lock") != 0) {
    close(dir_fd);
    return CUSTODY_FS_ERR_IO;
  }
  int fd = openat(dir_fd, lock_rel, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
  if (fd < 0) {
    close(dir_fd);
    return CUSTODY_FS_ERR_IO;
  }
  if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
    int err = errno;
    close(fd);
    close(dir_fd);
    if (err == EWOULDBLOCK || err == EAGAIN) {
      return CUSTODY_FS_ERR_LOCKED;
    }
    return CUSTODY_FS_ERR_IO;
  }
  struct stat lock_st;
  struct stat path_st;
  if (fstat(fd, &lock_st) != 0 ||
      !S_ISREG(lock_st.st_mode) ||
      fstatat(dir_fd, lock_rel, &path_st, AT_SYMLINK_NOFOLLOW) != 0 ||
      !S_ISREG(path_st.st_mode) ||
      lock_st.st_dev != path_st.st_dev ||
      lock_st.st_ino != path_st.st_ino) {
    flock(fd, LOCK_UN);
    close(fd);
    close(dir_fd);
    return CUSTODY_FS_ERR_IO;
  }
  pid_t owner_pid = getpid();
  int slot = -1;
  locks_spin_lock();
  for (int i = 0; i < CUSTODY_FS_MAX_LOCKS; i++) {
    if (g_custody_locks[i].in_use && g_custody_locks[i].fd == fd) {
      slot = i;
      break;
    }
    if (!g_custody_locks[i].in_use && slot < 0) {
      slot = i;
    }
  }
  if (slot >= 0) {
    g_custody_locks[slot].in_use = 1;
    g_custody_locks[slot].fd = fd;
    g_custody_locks[slot].dir_fd = dir_fd;
    g_custody_locks[slot].anchor_dir_fd = -1;
    g_custody_locks[slot].anchor_same_dir = 1;
    g_custody_locks[slot].anchor_pinned = 0;
    g_custody_locks[slot].owner_pid = owner_pid;
    g_custody_locks[slot].lock_dev = lock_st.st_dev;
    g_custody_locks[slot].lock_ino = lock_st.st_ino;
    g_custody_locks[slot].dir_dev = dir_st.st_dev;
    g_custody_locks[slot].dir_ino = dir_st.st_ino;
    g_custody_locks[slot].anchor_dir_dev = dir_st.st_dev;
    g_custody_locks[slot].anchor_dir_ino = dir_st.st_ino;
  }
  locks_spin_unlock();
  if (slot < 0) {
    close(dir_fd);
    flock(fd, LOCK_UN);
    close(fd);
    return CUSTODY_FS_ERR_IO;
  }
  return fd;
}

/*
 * Pins an external anchor directory (`anchor_dir_fd`, `st_dev`, `st_ino`) onto an
 * already-acquired lock slot when `.anchor` lives outside the journal directory.
 * Enforces `O_NOFOLLOW`, `st_uid == geteuid()`, non-group/world-writable mode (`B-12`),
 * and refuses re-pinning to a different `(st_dev, st_ino)` once pinned (`B-11`).
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_pin_anchor_dir(
    int32_t lock_fd,
    const uint8_t *anchor_dir_buf,
    int32_t anchor_dir_len,
    int32_t same_dir) {
  if (lock_fd < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (same_dir != 0) {
    int32_t rc = CUSTODY_FS_ERR_IO;
    locks_spin_lock();
    for (int i = 0; i < CUSTODY_FS_MAX_LOCKS; i++) {
      if (g_custody_locks[i].in_use && g_custody_locks[i].fd == lock_fd) {
        if (getpid() != g_custody_locks[i].owner_pid) {
          rc = CUSTODY_FS_ERR_FORK;
          break;
        }
        if (g_custody_locks[i].anchor_pinned) {
          if (g_custody_locks[i].anchor_same_dir &&
              g_custody_locks[i].anchor_dir_dev == g_custody_locks[i].dir_dev &&
              g_custody_locks[i].anchor_dir_ino == g_custody_locks[i].dir_ino) {
            rc = CUSTODY_FS_OK;
          } else {
            rc = CUSTODY_FS_ERR_IDENTITY;
          }
          break;
        }
        g_custody_locks[i].anchor_dir_fd = -1;
        g_custody_locks[i].anchor_same_dir = 1;
        g_custody_locks[i].anchor_pinned = 1;
        g_custody_locks[i].anchor_dir_dev = g_custody_locks[i].dir_dev;
        g_custody_locks[i].anchor_dir_ino = g_custody_locks[i].dir_ino;
        rc = CUSTODY_FS_OK;
        break;
      }
    }
    locks_spin_unlock();
    return rc;
  }
  char adir[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(anchor_dir_buf, anchor_dir_len, adir) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  struct stat path_st;
  if (lstat(adir, &path_st) != 0 || !verify_owned_dir_mode(&path_st)) {
    return CUSTODY_FS_ERR_IO;
  }
  int afd = open(adir, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (afd < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  struct stat fd_st;
  if (fstat(afd, &fd_st) != 0 ||
      !verify_owned_dir_mode(&fd_st) ||
      fd_st.st_dev != path_st.st_dev ||
      fd_st.st_ino != path_st.st_ino) {
    close(afd);
    return CUSTODY_FS_ERR_IO;
  }
  int32_t rc = CUSTODY_FS_ERR_IO;
  int keep_afd = 0;
  locks_spin_lock();
  for (int i = 0; i < CUSTODY_FS_MAX_LOCKS; i++) {
    if (g_custody_locks[i].in_use && g_custody_locks[i].fd == lock_fd) {
      if (getpid() != g_custody_locks[i].owner_pid) {
        rc = CUSTODY_FS_ERR_FORK;
        break;
      }
      if (g_custody_locks[i].anchor_pinned) {
        if (!g_custody_locks[i].anchor_same_dir &&
            g_custody_locks[i].anchor_dir_dev == fd_st.st_dev &&
            g_custody_locks[i].anchor_dir_ino == fd_st.st_ino) {
          rc = CUSTODY_FS_OK;
        } else {
          rc = CUSTODY_FS_ERR_IDENTITY;
        }
        break;
      }
      g_custody_locks[i].anchor_dir_fd = afd;
      g_custody_locks[i].anchor_same_dir = 0;
      g_custody_locks[i].anchor_pinned = 1;
      g_custody_locks[i].anchor_dir_dev = fd_st.st_dev;
      g_custody_locks[i].anchor_dir_ino = fd_st.st_ino;
      keep_afd = 1;
      rc = CUSTODY_FS_OK;
      break;
    }
  }
  locks_spin_unlock();
  if (!keep_afd) {
    close(afd);
  }
  return rc;
}

/*
 * Fork-safe lock release: records `owner_pid = getpid()` on acquisition; if called
 * from a forked child (`getpid() != owner_pid`), ONLY calls `close(fd)` and NEVER
 * calls `flock(fd, LOCK_UN)` so a child cannot release the parent's shared
 * open-file-description lock.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_release_flock(int32_t fd) {
  if (fd < 0) {
    return -1;
  }
  int found = 0;
  pid_t owner_pid = 0;
  int32_t dir_fd = -1;
  int32_t anchor_dir_fd = -1;
  locks_spin_lock();
  for (int i = 0; i < CUSTODY_FS_MAX_LOCKS; i++) {
    if (g_custody_locks[i].in_use && g_custody_locks[i].fd == fd) {
      found = 1;
      owner_pid = g_custody_locks[i].owner_pid;
      dir_fd = g_custody_locks[i].dir_fd;
      anchor_dir_fd = g_custody_locks[i].anchor_dir_fd;
      g_custody_locks[i].in_use = 0;
      g_custody_locks[i].dir_fd = -1;
      g_custody_locks[i].anchor_dir_fd = -1;
      g_custody_locks[i].anchor_pinned = 0;
      break;
    }
  }
  locks_spin_unlock();
  if (anchor_dir_fd >= 0 && anchor_dir_fd != dir_fd) {
    close(anchor_dir_fd);
  }
  if (dir_fd >= 0) {
    close(dir_fd);
  }
  pid_t cur_pid = getpid();
  if (!found || cur_pid != owner_pid) {
    int rc_close = close(fd);
    return (found && rc_close == 0) ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
  }
  int rc1 = flock(fd, LOCK_UN);
  int rc2 = close(fd);
  return (rc1 == 0 && rc2 == 0) ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
}

/*
 * Verifies that `fd` is owned by the current process (`getpid() == owner_pid`) and
 * that both the lock file descriptor and journal directory still match the exact
 * `(st_dev, st_ino)` bound at lock acquisition time.
 * Duplicates `dir_fd` (and `anchor_dir_fd` if present) under `locks_spin_lock()` via
 * `F_DUPFD_CLOEXEC` (`B-11`) so concurrent release/re-pin cannot close an fd mid-use.
 * If `out_entry != NULL` and return is `CUSTODY_FS_OK`, caller owns the duplicated fds
 * in `*out_entry` and MUST call `close_lock_entry_dups(out_entry)`.
 * Returns canonical `custody_fs_rc_t`:
 *   CUSTODY_FS_OK            (0)
 *   CUSTODY_FS_ERR_IO        (-1)
 *   CUSTODY_FS_ERR_IDENTITY  (-4)
 *   CUSTODY_FS_ERR_FORK      (-5)
 */
static int32_t check_lock_owner_entry_c(
    int32_t fd,
    const char *lock_path,
    const char *dir_path,
    custody_lock_entry_t *out_entry) {
  if (fd < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  custody_lock_entry_t entry;
  memset(&entry, 0, sizeof(entry));
  entry.dir_fd = -1;
  entry.anchor_dir_fd = -1;
  int found = 0;
  int dup_failed = 0;
  locks_spin_lock();
  for (int i = 0; i < CUSTODY_FS_MAX_LOCKS; i++) {
    if (g_custody_locks[i].in_use && g_custody_locks[i].fd == fd) {
      entry = g_custody_locks[i];
      entry.dir_fd = -1;
      entry.anchor_dir_fd = -1;
      if (g_custody_locks[i].dir_fd >= 0) {
        int ddup = fcntl(g_custody_locks[i].dir_fd, F_DUPFD_CLOEXEC, 0);
        if (ddup < 0) {
          dup_failed = 1;
        } else {
          entry.dir_fd = (int32_t)ddup;
        }
      }
      if (!dup_failed && g_custody_locks[i].anchor_dir_fd >= 0) {
        int adup = fcntl(g_custody_locks[i].anchor_dir_fd, F_DUPFD_CLOEXEC, 0);
        if (adup < 0) {
          dup_failed = 1;
        } else {
          entry.anchor_dir_fd = (int32_t)adup;
        }
      }
      found = 1;
      break;
    }
  }
  locks_spin_unlock();
  if (!found || dup_failed || entry.dir_fd < 0) {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_IO;
  }
  if (getpid() != entry.owner_pid) {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_FORK;
  }
  struct stat fd_st;
  struct stat lp_st;
  struct stat dfd_st;
  struct stat dp_st;
  if (fstat(fd, &fd_st) != 0 ||
      !S_ISREG(fd_st.st_mode) ||
      fd_st.st_dev != entry.lock_dev ||
      fd_st.st_ino != entry.lock_ino) {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  if (fstat(entry.dir_fd, &dfd_st) != 0 ||
      !S_ISDIR(dfd_st.st_mode) ||
      dfd_st.st_dev != entry.dir_dev ||
      dfd_st.st_ino != entry.dir_ino) {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  int lp_rc = fstatat(entry.dir_fd, "custody.lock", &lp_st, AT_SYMLINK_NOFOLLOW);
  if (lp_rc != 0 ||
      !S_ISREG(lp_st.st_mode) ||
      lp_st.st_dev != entry.lock_dev ||
      lp_st.st_ino != entry.lock_ino) {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  if (lstat(dir_path, &dp_st) != 0 ||
      !S_ISDIR(dp_st.st_mode) ||
      dp_st.st_dev != entry.dir_dev ||
      dp_st.st_ino != entry.dir_ino) {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  (void)lock_path;
  if (out_entry) {
    *out_entry = entry;
  } else {
    close_lock_entry_dups(&entry);
  }
  return CUSTODY_FS_OK;
}

static int32_t check_lock_owner_c(
    int32_t fd,
    const char *lock_path,
    const char *dir_path,
    custody_lock_entry_t *out_entry) {
  return check_lock_owner_entry_c(fd, lock_path, dir_path, out_entry);
}

static int is_safe_rel_filename(const char *name) {
  if (!name || name[0] == '\0') {
    return 0;
  }
  if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) {
    return 0;
  }
  for (const char *p = name; *p != '\0'; p++) {
    if (*p == '/') {
      return 0;
    }
  }
  return 1;
}

/*
 * Resolves the target directory fd (either journal `dir_fd` or external `anchor_dir_fd`)
 * from duplicated lock fds owned in `*out_owned_entry`. Caller MUST call
 * `close_lock_entry_dups(out_owned_entry)` whenever this returns `CUSTODY_FS_OK`.
 */
static int32_t resolve_target_dir_fd_c(
    int32_t lock_fd,
    const char *lock_path,
    const char *dir_path,
    int32_t is_anchor_target,
    const char *anchor_dir_path,
    custody_lock_entry_t *out_owned_entry,
    int32_t *out_target_dir_fd,
    const char **out_target_dir_path,
    dev_t *out_target_dev,
    ino_t *out_target_ino) {
  custody_lock_entry_t entry;
  int32_t chk = check_lock_owner_entry_c(lock_fd, lock_path, dir_path, &entry);
  if (chk != CUSTODY_FS_OK) {
    return chk;
  }
  if (is_anchor_target && !entry.anchor_same_dir) {
    if (entry.anchor_dir_fd < 0 || !anchor_dir_path || anchor_dir_path[0] == '\0') {
      close_lock_entry_dups(&entry);
      return CUSTODY_FS_ERR_IDENTITY;
    }
    struct stat afd_st;
    struct stat ap_st;
    if (fstat(entry.anchor_dir_fd, &afd_st) != 0 ||
        !S_ISDIR(afd_st.st_mode) ||
        afd_st.st_dev != entry.anchor_dir_dev ||
        afd_st.st_ino != entry.anchor_dir_ino) {
      close_lock_entry_dups(&entry);
      return CUSTODY_FS_ERR_IDENTITY;
    }
    if (lstat(anchor_dir_path, &ap_st) != 0 ||
        !S_ISDIR(ap_st.st_mode) ||
        ap_st.st_dev != entry.anchor_dir_dev ||
        ap_st.st_ino != entry.anchor_dir_ino) {
      close_lock_entry_dups(&entry);
      return CUSTODY_FS_ERR_IDENTITY;
    }
    *out_owned_entry = entry;
    *out_target_dir_fd = entry.anchor_dir_fd;
    *out_target_dir_path = anchor_dir_path;
    *out_target_dev = entry.anchor_dir_dev;
    *out_target_ino = entry.anchor_dir_ino;
    return CUSTODY_FS_OK;
  }
  *out_owned_entry = entry;
  *out_target_dir_fd = entry.dir_fd;
  *out_target_dir_path = dir_path;
  *out_target_dev = entry.dir_dev;
  *out_target_ino = entry.dir_ino;
  return CUSTODY_FS_OK;
}

MOONBIT_FFI_EXPORT
int32_t custody_fs_check_lock_owner(
    int32_t fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len) {
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  return check_lock_owner_c(fd, lock_path, dir_path, NULL);
}

static int fill_stat_fp_at(int dir_fd, const char *rel_or_abs, int64_t out[8]) {
  struct stat st;
  int rc = dir_fd >= 0 ? fstatat(dir_fd, rel_or_abs, &st, AT_SYMLINK_NOFOLLOW)
                       : lstat(rel_or_abs, &st);
  if (rc != 0) {
    if (errno == ENOENT) {
      for (int i = 0; i < 8; i++) {
        out[i] = 0;
      }
      return 0;
    }
    out[0] = -1;
    return -1;
  }
  if (!S_ISREG(st.st_mode)) {
    out[0] = -1;
    return -1;
  }
  out[0] = 1;
  out[1] = (int64_t)st.st_dev;
  out[2] = (int64_t)st.st_ino;
  out[3] = (int64_t)st.st_size;
  out[4] = (int64_t)st.st_mtim.tv_sec;
  out[5] = (int64_t)st.st_mtim.tv_nsec;
  out[6] = (int64_t)st.st_ctim.tv_sec;
  out[7] = (int64_t)st.st_ctim.tv_nsec;
  return 0;
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
static int fill_stat_fp(const char *path, int64_t out[8]) {
  return fill_stat_fp_at(-1, path, out);
}
#endif

static int fill_fstat_fp(int fd, int64_t out[8]) {
  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
    out[0] = -1;
    return -1;
  }
  out[0] = 1;
  out[1] = (int64_t)st.st_dev;
  out[2] = (int64_t)st.st_ino;
  out[3] = (int64_t)st.st_size;
  out[4] = (int64_t)st.st_mtim.tv_sec;
  out[5] = (int64_t)st.st_mtim.tv_nsec;
  out[6] = (int64_t)st.st_ctim.tv_sec;
  out[7] = (int64_t)st.st_ctim.tv_nsec;
  return 0;
}

/*
 * Captures the stat fingerprint bundle for `(journal, anchor, wal)` under the verified
 * exclusive `flock` owner check. `out_stats` MUST have length >= 24.
 * Returns:
 *   0  CUSTODY_FS_OK            valid owner and regular/absent files captured
 *   1  non-regular file / symlink / stat error or `wal_fd` inode mismatch (forces cache miss)
 *  -1  CUSTODY_FS_ERR_IO        invalid args / untracked lock
 *  -4  CUSTODY_FS_ERR_IDENTITY  lock/dir/anchor-dir `(st_dev, st_ino)` mismatch
 *  -5  CUSTODY_FS_ERR_FORK      forked child (`getpid() != owner_pid`)
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_stat_bundle(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    const uint8_t *journal_path_buf,
    int32_t journal_path_len,
    const uint8_t *anchor_path_buf,
    int32_t anchor_path_len,
    const uint8_t *wal_path_buf,
    int32_t wal_path_len,
    int32_t wal_fd,
    int64_t *out_stats) {
  if (!out_stats) {
    return CUSTODY_FS_ERR_IO;
  }
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  char anchor_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0 ||
      copy_cpath(anchor_path_buf, anchor_path_len, anchor_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  custody_lock_entry_t entry;
  int32_t chk = check_lock_owner_entry_c(lock_fd, lock_path, dir_path, &entry);
  if (chk != CUSTODY_FS_OK) {
    return chk;
  }
  int32_t dir_fd = entry.dir_fd;
  int jrc = fill_stat_fp_at(dir_fd, "journal.v3", out_stats);
  int wrc = fill_stat_fp_at(dir_fd, "wal.v3", out_stats + 16);
  (void)journal_path_buf;
  (void)journal_path_len;
  (void)wal_path_buf;
  (void)wal_path_len;
  int arc;
  size_t dlen = strlen(dir_path);
  if (entry.anchor_same_dir &&
      strncmp(anchor_path, dir_path, dlen) == 0 &&
      anchor_path[dlen] == '/' &&
      strchr(anchor_path + dlen + 1, '/') == NULL) {
    arc = fill_stat_fp_at(dir_fd, anchor_path + dlen + 1, out_stats + 8);
  } else if (!entry.anchor_same_dir && entry.anchor_dir_fd >= 0) {
    char adir[CUSTODY_FS_MAX_PATH];
    if (extract_parent_dir(anchor_path, adir) != 0) {
      close_lock_entry_dups(&entry);
      return CUSTODY_FS_ERR_IO;
    }
    struct stat afd_st;
    struct stat ap_st;
    if (fstat(entry.anchor_dir_fd, &afd_st) != 0 ||
        !S_ISDIR(afd_st.st_mode) ||
        afd_st.st_dev != entry.anchor_dir_dev ||
        afd_st.st_ino != entry.anchor_dir_ino ||
        lstat(adir, &ap_st) != 0 ||
        !S_ISDIR(ap_st.st_mode) ||
        ap_st.st_dev != entry.anchor_dir_dev ||
        ap_st.st_ino != entry.anchor_dir_ino) {
      close_lock_entry_dups(&entry);
      return CUSTODY_FS_ERR_IDENTITY;
    }
    const char *slash = strrchr(anchor_path, '/');
    const char *abase = slash ? slash + 1 : anchor_path;
    if (!is_safe_rel_filename(abase)) {
      close_lock_entry_dups(&entry);
      return CUSTODY_FS_ERR_IO;
    }
    arc = fill_stat_fp_at(entry.anchor_dir_fd, abase, out_stats + 8);
  } else {
    close_lock_entry_dups(&entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  close_lock_entry_dups(&entry);
  if (jrc != 0 || arc != 0 || wrc != 0) {
    return 1;
  }
  if (wal_fd >= 0) {
    int64_t wfd_st[8];
    if (fill_fstat_fp(wal_fd, wfd_st) != 0) {
      return 1;
    }
    if (out_stats[16] != 1 ||
        out_stats[17] != wfd_st[1] ||
        out_stats[18] != wfd_st[2] ||
        out_stats[19] != wfd_st[3]) {
      return 1;
    }
  }
  return CUSTODY_FS_OK;
}

/*
 * Fast O(1) cache verification under exclusive `flock`: checks lock owner + PID +
 * lock/dir inodes AND verifies all 24 stat fingerprint fields for `(journal, anchor, wal)`
 * (plus `fstat(wal_fd)` if open).
 * Returns:
 *   0  CUSTODY_FS_OK            owner valid AND exact stat cache HIT
 *   1  owner valid, stat fingerprint CHANGED (cache MISS -> caller must reload fail-closed)
 *  -1/-4/-5 lock/identity/fork canonical errors
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_verify_cache_stat(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    const uint8_t *journal_path_buf,
    int32_t journal_path_len,
    const uint8_t *anchor_path_buf,
    int32_t anchor_path_len,
    const uint8_t *wal_path_buf,
    int32_t wal_path_len,
    int32_t wal_fd,
    const int64_t *expected_stats) {
  if (!expected_stats) {
    return CUSTODY_FS_ERR_IO;
  }
  int64_t cur[24];
  int32_t rc = custody_fs_stat_bundle(
      lock_fd,
      lock_path_buf,
      lock_path_len,
      dir_path_buf,
      dir_path_len,
      journal_path_buf,
      journal_path_len,
      anchor_path_buf,
      anchor_path_len,
      wal_path_buf,
      wal_path_len,
      wal_fd,
      cur);
  if (rc == 1) {
    return 1;
  }
  if (rc != CUSTODY_FS_OK) {
    return rc;
  }
  for (int i = 0; i < 24; i++) {
    if (cur[i] != expected_stats[i]) {
      return 1;
    }
  }
  return CUSTODY_FS_OK;
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
/*
 * Test-only path-based `wal.v3` open/create helper (compiled ONLY with
 * `-DSELUNE_CUSTODY_TEST_HOOKS`, `B-20`). Production uses `custody_fs_wal_open_at`.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_open(
    const uint8_t *wal_path_buf,
    int32_t wal_path_len,
    int64_t *out_wal_stat) {
  if (!out_wal_stat) {
    return CUSTODY_FS_ERR_IO;
  }
  char wal_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(wal_path_buf, wal_path_len, wal_path) != 0 ||
      !is_scoped_test_path(wal_path)) {
    return CUSTODY_FS_ERR_IO;
  }
  if (g_custody_test_fail_pre_rename_write > 0 && is_scoped_test_path(wal_path)) {
    g_custody_test_fail_pre_rename_write--;
    return CUSTODY_FS_ERR_IO;
  }
  int created = 0;
  int fd = open(wal_path, O_RDWR | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0 && errno == ENOENT) {
    fd = open(wal_path, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) {
      return CUSTODY_FS_ERR_IO;
    }
    created = 1;
    if (fsync_parent_dir(wal_path) != 0) {
      close(fd);
      unlink(wal_path);
      return CUSTODY_FS_ERR_IO;
    }
  } else if (fd < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  int64_t path_st[8];
  if (fill_fstat_fp(fd, out_wal_stat) != 0 ||
      fill_stat_fp(wal_path, path_st) != 0 ||
      path_st[0] != 1 ||
      out_wal_stat[1] != path_st[1] ||
      out_wal_stat[2] != path_st[2] ||
      out_wal_stat[3] < 0 ||
      out_wal_stat[3] > (int64_t)CUSTODY_FS_MAX_FILE) {
    close(fd);
    if (created) {
      unlink(wal_path);
    }
    return CUSTODY_FS_ERR_IO;
  }
  return (int32_t)fd;
}
#endif /* SELUNE_CUSTODY_TEST_HOOKS */

/*
 * Safely rolls back a failed pre-commit WAL append back to `old_size`.
 * Returns:
 *  CUSTODY_FS_ERR_IO (-1)        definite pre-commit failure ONLY when either:
 *        (a) `bytes_written == 0` AND `fstat(wal_fd)` verifies regular file with
 *            `st_size == old_size`, OR
 *        (b) `ftruncate(wal_fd, old_size) == 0`, THEN `fdatasync(wal_fd) == 0`,
 *            THEN `fstat(wal_fd)` verifies `S_ISREG` and `st_after.st_size == old_size`.
 *  CUSTODY_FS_ERR_AMBIGUOUS (-2) ambiguous failure (any rollback, sync, or size-verification
 *      step failed; caller MUST fence the sink!).
 */
static int32_t wal_rollback_or_fence(
    int32_t wal_fd,
    const char *wal_path,
    off_t old_size,
    int32_t bytes_written) {
#ifndef SELUNE_CUSTODY_TEST_HOOKS
  (void)wal_path;
#endif
  if (bytes_written == 0) {
    struct stat st_zero;
    if (fstat(wal_fd, &st_zero) == 0 &&
        S_ISREG(st_zero.st_mode) &&
        st_zero.st_size == old_size) {
      return CUSTODY_FS_ERR_IO;
    }
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_wal_rollback_ftruncate > 0 &&
      is_scoped_test_path(wal_path)) {
    g_custody_test_fail_wal_rollback_ftruncate--;
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#endif
  while (ftruncate(wal_fd, old_size) != 0) {
    if (errno == EINTR) {
      continue;
    }
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_wal_rollback_fdatasync > 0 &&
      is_scoped_test_path(wal_path)) {
    g_custody_test_fail_wal_rollback_fdatasync--;
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#endif
  if (fdatasync(wal_fd) != 0) {
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_wal_rollback_verify > 0 &&
      is_scoped_test_path(wal_path)) {
    g_custody_test_fail_wal_rollback_verify--;
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#endif
  struct stat st_after;
  if (fstat(wal_fd, &st_after) != 0 ||
      !S_ISREG(st_after.st_mode) ||
      st_after.st_size != old_size) {
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
  return CUSTODY_FS_ERR_IO;
}

/*
 * Internal WAL append core using `pwrite` + single `fdatasync(wal_fd)` and filling
 * `out_wal_stat[0..7]` with the post-sync stat fingerprint.
 */
static int32_t wal_append_impl(
    int32_t wal_fd,
    const uint8_t *wal_path_buf,
    int32_t wal_path_len,
    const uint8_t *data,
    int32_t data_len,
    int64_t *out_wal_stat) {
  if (wal_fd < 0 || !data || data_len <= 0 || !out_wal_stat) {
    return CUSTODY_FS_ERR_IO;
  }
  if (data_len > CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  char wal_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(wal_path_buf, wal_path_len, wal_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_pre_rename_write > 0 && is_scoped_test_path(wal_path)) {
    g_custody_test_fail_pre_rename_write--;
    return CUSTODY_FS_ERR_IO;
  }
#endif
  struct stat st;
  if (fstat(wal_fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (st.st_size > (off_t)CUSTODY_FS_MAX_FILE - (off_t)data_len) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  off_t old_size = st.st_size;
  int32_t off = 0;
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  int inject_short_write = (g_custody_test_fail_wal_short_write > 0 &&
                            is_scoped_test_path(wal_path));
  if (inject_short_write) {
    g_custody_test_fail_wal_short_write--;
  }
#endif
  while (off < data_len) {
    size_t to_write = (size_t)(data_len - off);
#ifdef SELUNE_CUSTODY_TEST_HOOKS
    if (inject_short_write && off == 0 && data_len > 1) {
      to_write = (size_t)(data_len / 2);
      if (to_write == 0) {
        to_write = 1;
      }
    }
#endif
    ssize_t w = pwrite(
        wal_fd,
        data + off,
        to_write,
        old_size + (off_t)off);
    if (w < 0) {
      if (errno == EINTR) {
        continue;
      }
      return wal_rollback_or_fence(wal_fd, wal_path, old_size, off);
    }
    if (w == 0) {
      return wal_rollback_or_fence(wal_fd, wal_path, old_size, off);
    }
    off += (int32_t)w;
#ifdef SELUNE_CUSTODY_TEST_HOOKS
    if (inject_short_write && off < data_len) {
      return wal_rollback_or_fence(wal_fd, wal_path, old_size, off);
    }
#endif
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_file_fsync > 0 && is_scoped_test_path(wal_path)) {
    g_custody_test_fail_file_fsync--;
    return wal_rollback_or_fence(wal_fd, wal_path, old_size, off);
  }
#endif
  if (fdatasync(wal_fd) != 0) {
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_post_rename_fsync > 0 && is_scoped_test_path(wal_path)) {
    g_custody_test_fail_post_rename_fsync--;
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#endif
  if (fill_fstat_fp(wal_fd, out_wal_stat) != 0) {
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
  return CUSTODY_FS_OK;
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_append(
    int32_t wal_fd,
    const uint8_t *wal_path_buf,
    int32_t wal_path_len,
    const uint8_t *data,
    int32_t data_len,
    int64_t *out_wal_stat) {
  return wal_append_impl(
      wal_fd, wal_path_buf, wal_path_len, data, data_len, out_wal_stat);
}
#endif /* SELUNE_CUSTODY_TEST_HOOKS */

MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_close(int32_t wal_fd) {
  if (wal_fd < 0) {
    return CUSTODY_FS_OK;
  }
  return close(wal_fd) == 0 ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_unlink(const uint8_t *wal_path_buf, int32_t wal_path_len) {
  char wal_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(wal_path_buf, wal_path_len, wal_path) != 0 ||
      !is_scoped_test_path(wal_path)) {
    return CUSTODY_FS_ERR_IO;
  }
  struct stat st;
  if (lstat(wal_path, &st) == 0) {
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode)) {
      return CUSTODY_FS_ERR_IO;
    }
  } else if (errno == ENOENT) {
    return CUSTODY_FS_OK;
  } else {
    return CUSTODY_FS_ERR_IO;
  }
  if (unlink(wal_path) != 0 && errno != ENOENT) {
    return CUSTODY_FS_ERR_IO;
  }
  return fsync_parent_dir(wal_path) == 0 ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
}

/* Strictly scoped test file removal restricted to `/tmp/selune-v030-custody-` with zero `..`. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_remove_test_file(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (!is_scoped_test_path(path)) {
    return CUSTODY_FS_ERR_IO;
  }
  if (unlink(path) != 0 && errno != ENOENT) {
    return CUSTODY_FS_ERR_IO;
  }
  return fsync_parent_dir(path) == 0 ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
}

/* Strictly scoped test cleanup restricted to `/tmp/selune-v030-custody-` with zero `..`. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_cleanup_test_dir(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (!is_scoped_test_path(path)) {
    return CUSTODY_FS_ERR_IO;
  }
  (void)chmod(path, 0700);
  DIR *d = opendir(path);
  if (!d) {
    return errno == ENOENT ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
  }
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) {
      continue;
    }
    char child[CUSTODY_FS_MAX_PATH];
    int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
    if (n > 0 && (size_t)n < sizeof(child)) {
      unlink(child);
    }
  }
  closedir(d);
  return rmdir(path) == 0 ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
}
#endif /* SELUNE_CUSTODY_TEST_HOOKS */

/*
 * Lock-pinned `dirfd`-anchored atomic write (`openat` -> `write` -> `fsync` -> `close`
 * -> `lstat` identity recheck -> `renameat` -> `fsync(dir_fd)`).
 * Returns canonical `custody_fs_rc_t`:
 *   CUSTODY_FS_OK            (0)  committed durably
 *   CUSTODY_FS_ERR_IO        (-1) definite pre-rename I/O failure (target untouched)
 *   CUSTODY_FS_ERR_AMBIGUOUS (-2) ambiguous post-rename `fsync(dir_fd)` failure (caller MUST fence!)
 *   CUSTODY_FS_ERR_IDENTITY  (-4) lock-pinned directory/lock `(st_dev, st_ino)` identity changed
 *   CUSTODY_FS_ERR_FORK      (-5) forked child process (`getpid() != owner_pid`)
 *   CUSTODY_FS_ERR_TOO_LARGE (-6) data_len exceeds `CUSTODY_FS_MAX_FILE`
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_atomic_write_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    const uint8_t *rel_name_buf,
    int32_t rel_name_len,
    const uint8_t *full_path_buf,
    int32_t full_path_len,
    int32_t is_anchor_target,
    const uint8_t *anchor_dir_buf,
    int32_t anchor_dir_len,
    const uint8_t *data,
    int32_t data_len) {
  if (!data && data_len != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (data_len < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (data_len > CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  char rel_name[CUSTODY_FS_MAX_PATH];
  char full_path[CUSTODY_FS_MAX_PATH];
  char anchor_dir[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0 ||
      copy_cpath(rel_name_buf, rel_name_len, rel_name) != 0 ||
      copy_cpath(full_path_buf, full_path_len, full_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
#ifndef SELUNE_CUSTODY_TEST_HOOKS
  (void)full_path;
#endif
  if (!is_safe_rel_filename(rel_name)) {
    return CUSTODY_FS_ERR_IO;
  }
  anchor_dir[0] = '\0';
  if (anchor_dir_len > 0) {
    if (copy_cpath(anchor_dir_buf, anchor_dir_len, anchor_dir) != 0) {
      return CUSTODY_FS_ERR_IO;
    }
  }
  custody_lock_entry_t owned_entry;
  int32_t target_dir_fd = -1;
  const char *target_dir_path = NULL;
  dev_t target_dev = 0;
  ino_t target_ino = 0;
  int32_t rrc = resolve_target_dir_fd_c(
      lock_fd,
      lock_path,
      dir_path,
      is_anchor_target,
      anchor_dir,
      &owned_entry,
      &target_dir_fd,
      &target_dir_path,
      &target_dev,
      &target_ino);
  if (rrc != CUSTODY_FS_OK) {
    return rrc;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (is_scoped_test_path(full_path) && has_anchor_suffix(full_path)) {
    if (g_custody_test_fail_anchor_write_nth > 0) {
      g_custody_test_fail_anchor_write_nth--;
      if (g_custody_test_fail_anchor_write_nth == 0) {
        close_lock_entry_dups(&owned_entry);
        return CUSTODY_FS_ERR_IO;
      }
    }
    if (g_custody_test_fail_anchor_write > 0) {
      g_custody_test_fail_anchor_write--;
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
  }
  if (g_custody_test_fail_pre_rename_write > 0 && is_scoped_test_path(full_path) &&
      !has_anchor_suffix(full_path)) {
    g_custody_test_fail_pre_rename_write--;
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
#endif
  struct stat st;
  if (fstatat(target_dir_fd, rel_name, &st, AT_SYMLINK_NOFOLLOW) == 0 &&
      S_ISLNK(st.st_mode)) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  char tmp_rel[CUSTODY_FS_MAX_PATH];
  g_custody_tmp_seq++;
  int written_name = snprintf(
      tmp_rel,
      sizeof(tmp_rel),
      "%s.tmp.%ld.%llu",
      rel_name,
      (long)getpid(),
      (unsigned long long)g_custody_tmp_seq);
  if (written_name <= 0 || (size_t)written_name >= sizeof(tmp_rel)) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  int fd = openat(
      target_dir_fd,
      tmp_rel,
      O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
      0600);
  if (fd < 0) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  int32_t off = 0;
  while (off < data_len) {
    ssize_t w = write(fd, data + off, (size_t)(data_len - off));
    if (w < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      unlinkat(target_dir_fd, tmp_rel, 0);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
    off += (int32_t)w;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_file_fsync > 0 && is_scoped_test_path(full_path) &&
      !has_anchor_suffix(full_path)) {
    g_custody_test_fail_file_fsync--;
    close(fd);
    unlinkat(target_dir_fd, tmp_rel, 0);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
#endif
  if (fsync(fd) != 0) {
    close(fd);
    unlinkat(target_dir_fd, tmp_rel, 0);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  if (close(fd) != 0) {
    unlinkat(target_dir_fd, tmp_rel, 0);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  /* Re-verify directory identity immediately before renameat. */
  struct stat dp_recheck;
  if (lstat(target_dir_path, &dp_recheck) != 0 ||
      !S_ISDIR(dp_recheck.st_mode) ||
      dp_recheck.st_dev != target_dev ||
      dp_recheck.st_ino != target_ino) {
    unlinkat(target_dir_fd, tmp_rel, 0);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  if (renameat(target_dir_fd, tmp_rel, target_dir_fd, rel_name) != 0) {
    unlinkat(target_dir_fd, tmp_rel, 0);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_post_rename_fsync > 0 && is_scoped_test_path(full_path)) {
    g_custody_test_fail_post_rename_fsync--;
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
#endif
  int fsync_rc = fsync(target_dir_fd);
  close_lock_entry_dups(&owned_entry);
  if (fsync_rc != 0) {
    return CUSTODY_FS_ERR_AMBIGUOUS;
  }
  return CUSTODY_FS_OK;
}

/*
 * Lock-pinned `dirfd`-anchored `wal.v3` open/create (`openat` + `fsync(dir_fd)` on create).
 * Returns fd >= 0 on success, or canonical `CUSTODY_FS_ERR_IO` / `CUSTODY_FS_ERR_IDENTITY`
 * / `CUSTODY_FS_ERR_FORK`.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_open_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    const uint8_t *wal_full_path_buf,
    int32_t wal_full_path_len,
    int64_t *out_wal_stat) {
  if (!out_wal_stat) {
    return CUSTODY_FS_ERR_IO;
  }
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  char wal_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0 ||
      copy_cpath(wal_full_path_buf, wal_full_path_len, wal_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  custody_lock_entry_t owned_entry;
  int32_t chk = check_lock_owner_c(lock_fd, lock_path, dir_path, &owned_entry);
  if (chk != CUSTODY_FS_OK) {
    return chk;
  }
  int32_t dir_fd = owned_entry.dir_fd;
#ifdef SELUNE_CUSTODY_TEST_HOOKS
  if (g_custody_test_fail_pre_rename_write > 0 && is_scoped_test_path(wal_path)) {
    g_custody_test_fail_pre_rename_write--;
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
#else
  (void)wal_path;
#endif
  int created = 0;
  int fd = openat(dir_fd, "wal.v3", O_RDWR | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0 && errno == ENOENT) {
    fd = openat(
        dir_fd,
        "wal.v3",
        O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
        0600);
    if (fd < 0) {
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
    created = 1;
    if (fsync(dir_fd) != 0) {
      close(fd);
      unlinkat(dir_fd, "wal.v3", 0);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
  } else if (fd < 0) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  int64_t path_st[8];
  if (fill_fstat_fp(fd, out_wal_stat) != 0 ||
      fill_stat_fp_at(dir_fd, "wal.v3", path_st) != 0 ||
      path_st[0] != 1 ||
      out_wal_stat[1] != path_st[1] ||
      out_wal_stat[2] != path_st[2] ||
      out_wal_stat[3] < 0 ||
      out_wal_stat[3] > (int64_t)CUSTODY_FS_MAX_FILE) {
    close(fd);
    if (created) {
      unlinkat(dir_fd, "wal.v3", 0);
    }
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  close_lock_entry_dups(&owned_entry);
  return (int32_t)fd;
}

/*
 * Lock-pinned `dirfd`-checked `wal.v3` append: verifies lock owner, directory `(dev, ino)`,
 * `fstatat(dir_fd, "wal.v3") == fstat(wal_fd)`, AND exact prior file length
 * `expected_wal_size` (`R1-05`, `B-03`) before calling `pwrite` + `fdatasync`.
 * Returns canonical `custody_fs_rc_t`:
 *   CUSTODY_FS_OK            (0)  committed
 *   CUSTODY_FS_ERR_IO        (-1) definite pre-commit rollback or invalid args
 *   CUSTODY_FS_ERR_AMBIGUOUS (-2) ambiguous sync/rollback failure (caller MUST fence)
 *   CUSTODY_FS_ERR_IDENTITY  (-4) dir/lock/wal `(st_dev, st_ino)` identity mismatch
 *   CUSTODY_FS_ERR_FORK      (-5) forked child
 *   CUSTODY_FS_ERR_TOO_LARGE (-6) data_len or projected WAL size exceeds `CUSTODY_FS_MAX_FILE`
 *   CUSTODY_FS_ERR_WAL_SIZE  (-8) on-disk or open-fd `wal.v3` byte length != `expected_wal_size`
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_append_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    int32_t wal_fd,
    const uint8_t *wal_full_path_buf,
    int32_t wal_full_path_len,
    const uint8_t *data,
    int32_t data_len,
    int64_t expected_wal_size,
    int64_t *out_wal_stat) {
  if (wal_fd < 0 || !data || data_len <= 0 || expected_wal_size < 0 || !out_wal_stat) {
    return CUSTODY_FS_ERR_IO;
  }
  if (data_len > CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  custody_lock_entry_t owned_entry;
  int32_t chk = check_lock_owner_c(lock_fd, lock_path, dir_path, &owned_entry);
  if (chk != CUSTODY_FS_OK) {
    return chk;
  }
  int32_t dir_fd = owned_entry.dir_fd;
  int64_t dir_wal_st[8];
  int64_t fd_wal_st[8];
  if (fill_stat_fp_at(dir_fd, "wal.v3", dir_wal_st) != 0 ||
      fill_fstat_fp(wal_fd, fd_wal_st) != 0 ||
      dir_wal_st[0] != 1 ||
      dir_wal_st[1] != fd_wal_st[1] ||
      dir_wal_st[2] != fd_wal_st[2]) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  if (dir_wal_st[3] != expected_wal_size ||
      fd_wal_st[3] != expected_wal_size) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_WAL_SIZE;
  }
  close_lock_entry_dups(&owned_entry);
  return wal_append_impl(
      wal_fd, wal_full_path_buf, wal_full_path_len, data, data_len, out_wal_stat);
}

/*
 * Lock-pinned `dirfd`-anchored `wal.v3` unlink (`unlinkat` + `fsync(dir_fd)`).
 * Returns canonical `CUSTODY_FS_OK` / `CUSTODY_FS_ERR_IO` / `CUSTODY_FS_ERR_IDENTITY`
 * / `CUSTODY_FS_ERR_FORK`.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_wal_unlink_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len) {
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  custody_lock_entry_t owned_entry;
  int32_t chk = check_lock_owner_c(lock_fd, lock_path, dir_path, &owned_entry);
  if (chk != CUSTODY_FS_OK) {
    return chk;
  }
  int32_t dir_fd = owned_entry.dir_fd;
  struct stat st;
  if (fstatat(dir_fd, "wal.v3", &st, AT_SYMLINK_NOFOLLOW) == 0) {
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode)) {
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
  } else if (errno == ENOENT) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_OK;
  } else {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  if (unlinkat(dir_fd, "wal.v3", 0) != 0 && errno != ENOENT) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  int fsync_rc = fsync(dir_fd);
  close_lock_entry_dups(&owned_entry);
  return fsync_rc == 0 ? CUSTODY_FS_OK : CUSTODY_FS_ERR_IO;
}

/*
 * Lock-pinned `dirfd`-anchored file size query (`fstatat`).
 * Returns >= 0 size, `CUSTODY_FS_ERR_NOT_FOUND` (-3), `CUSTODY_FS_ERR_IDENTITY` (-4),
 * `CUSTODY_FS_ERR_FORK` (-5), `CUSTODY_FS_ERR_TOO_LARGE` (-6), or `CUSTODY_FS_ERR_IO` (-1).
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_file_size_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    const uint8_t *rel_name_buf,
    int32_t rel_name_len,
    int32_t is_anchor_target,
    const uint8_t *anchor_dir_buf,
    int32_t anchor_dir_len) {
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  char rel_name[CUSTODY_FS_MAX_PATH];
  char anchor_dir[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0 ||
      copy_cpath(rel_name_buf, rel_name_len, rel_name) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (!is_safe_rel_filename(rel_name)) {
    return CUSTODY_FS_ERR_IO;
  }
  anchor_dir[0] = '\0';
  if (anchor_dir_len > 0) {
    if (copy_cpath(anchor_dir_buf, anchor_dir_len, anchor_dir) != 0) {
      return CUSTODY_FS_ERR_IO;
    }
  }
  custody_lock_entry_t owned_entry;
  int32_t target_dir_fd = -1;
  const char *target_dir_path = NULL;
  dev_t target_dev = 0;
  ino_t target_ino = 0;
  int32_t rrc = resolve_target_dir_fd_c(
      lock_fd,
      lock_path,
      dir_path,
      is_anchor_target,
      anchor_dir,
      &owned_entry,
      &target_dir_fd,
      &target_dir_path,
      &target_dev,
      &target_ino);
  if (rrc != CUSTODY_FS_OK) {
    return rrc;
  }
  struct stat st;
  int stat_rc = fstatat(target_dir_fd, rel_name, &st, AT_SYMLINK_NOFOLLOW);
  int saved_errno = errno;
  close_lock_entry_dups(&owned_entry);
  if (stat_rc != 0) {
    if (saved_errno == ENOENT) {
      return CUSTODY_FS_ERR_NOT_FOUND;
    }
    return CUSTODY_FS_ERR_IO;
  }
  if (!S_ISREG(st.st_mode)) {
    return CUSTODY_FS_ERR_IO;
  }
  if (st.st_size < 0 || st.st_size > (off_t)CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  return (int32_t)st.st_size;
}

/*
 * Lock-pinned `dirfd`-anchored single-fd file read (`openat(O_NOFOLLOW | O_CLOEXEC)`).
 * Reads in one fd-based open+fstat+read call (`B-15`) and reports `st.st_size` in
 * `*out_actual_size` when `st.st_size > cap && st.st_size <= CUSTODY_FS_MAX_FILE`.
 * Returns >= 0 bytes read, `CUSTODY_FS_ERR_NOT_FOUND` (-3), `CUSTODY_FS_ERR_IDENTITY` (-4),
 * `CUSTODY_FS_ERR_FORK` (-5), `CUSTODY_FS_ERR_TOO_LARGE` (-6), or `CUSTODY_FS_ERR_IO` (-1).
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_read_file_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    const uint8_t *rel_name_buf,
    int32_t rel_name_len,
    int32_t is_anchor_target,
    const uint8_t *anchor_dir_buf,
    int32_t anchor_dir_len,
    uint8_t *out_buf,
    int32_t cap,
    int32_t *out_actual_size) {
  if (out_actual_size) {
    *out_actual_size = -1;
  }
  if (!out_buf && cap != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (cap < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (cap > CUSTODY_FS_MAX_FILE) {
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  char rel_name[CUSTODY_FS_MAX_PATH];
  char anchor_dir[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0 ||
      copy_cpath(rel_name_buf, rel_name_len, rel_name) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (!is_safe_rel_filename(rel_name)) {
    return CUSTODY_FS_ERR_IO;
  }
  anchor_dir[0] = '\0';
  if (anchor_dir_len > 0) {
    if (copy_cpath(anchor_dir_buf, anchor_dir_len, anchor_dir) != 0) {
      return CUSTODY_FS_ERR_IO;
    }
  }
  custody_lock_entry_t owned_entry;
  int32_t target_dir_fd = -1;
  const char *target_dir_path = NULL;
  dev_t target_dev = 0;
  ino_t target_ino = 0;
  int32_t rrc = resolve_target_dir_fd_c(
      lock_fd,
      lock_path,
      dir_path,
      is_anchor_target,
      anchor_dir,
      &owned_entry,
      &target_dir_fd,
      &target_dir_path,
      &target_dev,
      &target_ino);
  if (rrc != CUSTODY_FS_OK) {
    return rrc;
  }
  int fd = openat(target_dir_fd, rel_name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    int saved_errno = errno;
    close_lock_entry_dups(&owned_entry);
    if (saved_errno == ENOENT) {
      return CUSTODY_FS_ERR_NOT_FOUND;
    }
    return CUSTODY_FS_ERR_IO;
  }
  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
    close(fd);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  if (st.st_size < 0 || st.st_size > (off_t)CUSTODY_FS_MAX_FILE) {
    close(fd);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  if (out_actual_size) {
    *out_actual_size = (int32_t)st.st_size;
  }
  if (st.st_size > (off_t)cap) {
    close(fd);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_TOO_LARGE;
  }
  int32_t target_len = (int32_t)st.st_size;
  int32_t off = 0;
  while (off < target_len) {
    ssize_t r = read(fd, out_buf + off, (size_t)(target_len - off));
    if (r < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
    if (r == 0) {
      break;
    }
    off += (int32_t)r;
  }
  close(fd);
  /* Re-verify directory identity after read to catch mid-read directory swaps (`B-03`). */
  struct stat dp_after;
  if (lstat(target_dir_path, &dp_after) != 0 ||
      !S_ISDIR(dp_after.st_mode) ||
      dp_after.st_dev != target_dev ||
      dp_after.st_ino != target_ino) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IDENTITY;
  }
  close_lock_entry_dups(&owned_entry);
  if (off != target_len) {
    return CUSTODY_FS_ERR_IO;
  }
  return off;
}

/*
 * Lock-pinned `dirfd`-anchored stale temp cleanup (`R1-27`) covering BOTH the journal
 * directory (`is_anchor_target == 0`) AND an external anchor directory (`is_anchor_target != 0`)
 * strictly via pinned `dirfd` (`F_DUPFD_CLOEXEC` + `fdopendir` + `fstatat` + `lstat` recheck
 * + `unlinkat` + `fsync(target_dir_fd)`) using the validated configured `anchor_rel` basename.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_clean_stale_temps_at(
    int32_t lock_fd,
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    int32_t is_anchor_target,
    const uint8_t *anchor_dir_buf,
    int32_t anchor_dir_len,
    const uint8_t *anchor_rel_buf,
    int32_t anchor_rel_len) {
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  char anchor_dir[CUSTODY_FS_MAX_PATH];
  char anchor_rel[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0 ||
      copy_cpath(anchor_rel_buf, anchor_rel_len, anchor_rel) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (!is_safe_rel_filename(anchor_rel)) {
    return CUSTODY_FS_ERR_IO;
  }
  anchor_dir[0] = '\0';
  if (anchor_dir_len > 0) {
    if (copy_cpath(anchor_dir_buf, anchor_dir_len, anchor_dir) != 0) {
      return CUSTODY_FS_ERR_IO;
    }
  }
  char anchor_prefix[CUSTODY_FS_MAX_PATH];
  int pn = snprintf(anchor_prefix, sizeof(anchor_prefix), "%s.tmp.", anchor_rel);
  if (pn <= 0 || (size_t)pn >= sizeof(anchor_prefix)) {
    return CUSTODY_FS_ERR_IO;
  }
  custody_lock_entry_t owned_entry;
  int32_t target_dir_fd = -1;
  const char *target_dir_path = NULL;
  dev_t target_dev = 0;
  ino_t target_ino = 0;
  int32_t rrc = resolve_target_dir_fd_c(
      lock_fd,
      lock_path,
      dir_path,
      is_anchor_target,
      anchor_dir,
      &owned_entry,
      &target_dir_fd,
      &target_dir_path,
      &target_dev,
      &target_ino);
  if (rrc != CUSTODY_FS_OK) {
    return rrc;
  }
  int dup_fd = fcntl(target_dir_fd, F_DUPFD_CLOEXEC, 0);
  if (dup_fd < 0) {
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  DIR *d = fdopendir(dup_fd);
  if (!d) {
    close(dup_fd);
    close_lock_entry_dups(&owned_entry);
    return CUSTODY_FS_ERR_IO;
  }
  rewinddir(d);
  const char *prefixes[3];
  size_t prefix_count = 0;
  if (is_anchor_target != 0) {
    prefixes[prefix_count++] = anchor_prefix;
  } else {
    prefixes[prefix_count++] = "journal.v3.tmp.";
    prefixes[prefix_count++] = "wal.v3.tmp.";
    if (owned_entry.anchor_same_dir) {
      prefixes[prefix_count++] = anchor_prefix;
    }
  }
  int removed = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    int matched = 0;
    for (size_t i = 0; i < prefix_count; i++) {
      if (strncmp(ent->d_name, prefixes[i], strlen(prefixes[i])) == 0) {
        matched = 1;
        break;
      }
    }
    if (!matched) {
      continue;
    }
    /* Re-verify pinned directory identity before unlinking every candidate (`R1-27`). */
    struct stat dp_recheck;
    if (lstat(target_dir_path, &dp_recheck) != 0 ||
        !S_ISDIR(dp_recheck.st_mode) ||
        dp_recheck.st_dev != target_dev ||
        dp_recheck.st_ino != target_ino) {
      closedir(d);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IDENTITY;
    }
    struct stat st;
    if (fstatat(target_dir_fd, ent->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0) {
      if (errno == ENOENT) {
        continue;
      }
      closedir(d);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode)) {
      closedir(d);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
    if (unlinkat(target_dir_fd, ent->d_name, 0) != 0 && errno != ENOENT) {
      closedir(d);
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
    removed++;
  }
  closedir(d);
  if (removed > 0) {
    if (fsync(target_dir_fd) != 0) {
      close_lock_entry_dups(&owned_entry);
      return CUSTODY_FS_ERR_IO;
    }
  }
  close_lock_entry_dups(&owned_entry);
  return removed;
}

#ifdef SELUNE_CUSTODY_TEST_HOOKS
/*
 * Strictly `/tmp/selune-v030-custody-`-scoped fork test harness proving:
 * 1. A forked child calling `custody_fs_check_lock_owner` and ALL `*_at` read/write/
 *    WAL-open/WAL-unlink/cleanup wrappers is rejected with canonical `CUSTODY_FS_ERR_FORK` (-5).
 * 2. A forked child calling `custody_fs_release_flock(parent_lock_fd)` ONLY closes
 *    its inherited fd and NEVER calls `flock(LOCK_UN)`.
 * 3. A subsequent non-blocking exclusive `flock` on the lock file from the child
 *    still fails with `EWOULDBLOCK`/`EAGAIN` because the parent still holds the lock.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_test_fork_child_release_keeps_parent_lock(
    const uint8_t *lock_path_buf,
    int32_t lock_path_len,
    const uint8_t *dir_path_buf,
    int32_t dir_path_len,
    int32_t parent_lock_fd) {
  char lock_path[CUSTODY_FS_MAX_PATH];
  char dir_path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(lock_path_buf, lock_path_len, lock_path) != 0 ||
      copy_cpath(dir_path_buf, dir_path_len, dir_path) != 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (!is_scoped_test_path(lock_path) || !is_scoped_test_path(dir_path)) {
    return CUSTODY_FS_ERR_IO;
  }
  fflush(NULL);
  pid_t child = fork();
  if (child < 0) {
    return CUSTODY_FS_ERR_IO;
  }
  if (child == 0) {
    int32_t chk = custody_fs_check_lock_owner(
        parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len);
    if (chk != CUSTODY_FS_ERR_FORK) {
      _exit(10);
    }
    const uint8_t rel_j[] = "journal.v3";
    const uint8_t rel_a[] = "journal.v3.anchor";
    uint8_t dummy_buf[16];
    int32_t actual_sz = 0;
    int64_t dummy_stat[8];
    if (custody_fs_file_size_at(
            parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len,
            rel_j, 10, 0, dir_path_buf, dir_path_len) != CUSTODY_FS_ERR_FORK) {
      _exit(20);
    }
    if (custody_fs_read_file_at(
            parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len,
            rel_j, 10, 0, dir_path_buf, dir_path_len, dummy_buf, 16, &actual_sz) !=
        CUSTODY_FS_ERR_FORK) {
      _exit(21);
    }
    if (custody_fs_atomic_write_at(
            parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len,
            rel_j, 10, lock_path_buf, lock_path_len, 0, dir_path_buf, dir_path_len,
            rel_j, 10) != CUSTODY_FS_ERR_FORK) {
      _exit(22);
    }
    if (custody_fs_wal_open_at(
            parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len,
            lock_path_buf, lock_path_len, dummy_stat) != CUSTODY_FS_ERR_FORK) {
      _exit(23);
    }
    if (custody_fs_wal_unlink_at(
            parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len) !=
        CUSTODY_FS_ERR_FORK) {
      _exit(24);
    }
    if (custody_fs_clean_stale_temps_at(
            parent_lock_fd, lock_path_buf, lock_path_len, dir_path_buf, dir_path_len,
            0, dir_path_buf, dir_path_len, rel_a, 17) != CUSTODY_FS_ERR_FORK) {
      _exit(25);
    }
    int32_t rel = custody_fs_release_flock(parent_lock_fd);
    if (rel != CUSTODY_FS_OK) {
      _exit(11);
    }
    int fd2 = open(lock_path, O_RDWR | O_NOFOLLOW | O_CLOEXEC);
    if (fd2 < 0) {
      _exit(12);
    }
    if (flock(fd2, LOCK_EX | LOCK_NB) == 0) {
      flock(fd2, LOCK_UN);
      close(fd2);
      _exit(13);
    }
    int err = errno;
    close(fd2);
    if (err != EWOULDBLOCK && err != EAGAIN) {
      _exit(14);
    }
    _exit(0);
  }
  int status = 0;
  pid_t wr = waitpid(child, &status, 0);
  if (wr != child) {
    return CUSTODY_FS_ERR_IO;
  }
  if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
    return CUSTODY_FS_OK;
  }
  return WIFEXITED(status) ? -WEXITSTATUS(status) : CUSTODY_FS_ERR_IO;
}

/* Strictly `/tmp/selune-v030-custody-`-scoped rename helper for directory-identity negative controls. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_test_rename_path(
    const uint8_t *old_buf,
    int32_t old_len,
    const uint8_t *new_buf,
    int32_t new_len) {
  char old_p[CUSTODY_FS_MAX_PATH];
  char new_p[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(old_buf, old_len, old_p) != 0 ||
      copy_cpath(new_buf, new_len, new_p) != 0) {
    return -1;
  }
  if (!is_scoped_test_path(old_p) || !is_scoped_test_path(new_p)) {
    return -1;
  }
  return rename(old_p, new_p) == 0 ? 0 : -1;
}
#endif /* SELUNE_CUSTODY_TEST_HOOKS */

/*
 * Reads `/proc/self/mountinfo` via a streaming POSIX `read()` loop (since `/proc`
 * files report `st_size == 0`) and returns `mount_point|filesystem|mount_source|mount_options`
 * for the longest matching mount prefix of `path_buf` (`V032-H-030`).
 * Returns written byte length (>0) on success, -1 on error/unidentified.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_probe_mount_info(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t cap) {
  if (!path_buf || path_len <= 0 || !out_buf || cap <= 0) {
    return -1;
  }
  char target[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, target) != 0) {
    return -1;
  }
  int fd = open("/proc/self/mountinfo", O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    return -1;
  }
  size_t buf_cap = 65536;
  char *mi = (char *)malloc(buf_cap);
  if (!mi) {
    close(fd);
    return -1;
  }
  size_t total = 0;
  for (;;) {
    if (total + 4096 >= buf_cap) {
      if (buf_cap >= 1048576) {
        break;
      }
      size_t new_cap = buf_cap * 2;
      char *grown = (char *)realloc(mi, new_cap);
      if (!grown) {
        free(mi);
        close(fd);
        return -1;
      }
      mi = grown;
      buf_cap = new_cap;
    }
    ssize_t r = read(fd, mi + total, buf_cap - total - 1);
    if (r < 0) {
      if (errno == EINTR) {
        continue;
      }
      free(mi);
      close(fd);
      return -1;
    }
    if (r == 0) {
      break;
    }
    total += (size_t)r;
  }
  close(fd);
  mi[total] = '\0';

  char best_mp[CUSTODY_FS_MAX_PATH] = "";
  char best_fs[128] = "";
  char best_src[CUSTODY_FS_MAX_PATH] = "";
  char best_opts[CUSTODY_FS_MAX_PATH] = "";
  size_t best_mp_len = 0;

  char *line = mi;
  while (line && *line) {
    char *nl = strchr(line, '\n');
    if (nl) {
      *nl = '\0';
    }
    /* mountinfo fields: id parent major:minor root mount_point mount_opts [opt...] - fstype source super_opts */
    char *toks[64];
    int ntoks = 0;
    char *p = line;
    while (*p && ntoks < 64) {
      while (*p == ' ') p++;
      if (!*p) break;
      toks[ntoks++] = p;
      while (*p && *p != ' ') p++;
      if (*p) *p++ = '\0';
    }
    if (ntoks >= 10) {
      const char *mp = toks[4];
      const char *mopts = toks[5];
      int sep = -1;
      for (int i = 6; i < ntoks; i++) {
        if (strcmp(toks[i], "-") == 0) {
          sep = i;
          break;
        }
      }
      if (sep > 0 && sep + 3 < ntoks) {
        const char *fstype = toks[sep + 1];
        const char *msrc = toks[sep + 2];
        const char *sopts = toks[sep + 3];
        size_t mplen = strlen(mp);
        int match = 0;
        if (mplen == 1 && mp[0] == '/') {
          match = (target[0] == '/');
        } else if (strncmp(target, mp, mplen) == 0 &&
                   (target[mplen] == '\0' || target[mplen] == '/')) {
          match = 1;
        }
        if (match && mplen > best_mp_len) {
          best_mp_len = mplen;
          snprintf(best_mp, sizeof(best_mp), "%s", mp);
          snprintf(best_fs, sizeof(best_fs), "%s", fstype);
          snprintf(best_src, sizeof(best_src), "%s", msrc);
          snprintf(best_opts, sizeof(best_opts), "%s,%s", mopts, sopts);
        }
      }
    }
    if (!nl) {
      break;
    }
    line = nl + 1;
  }
  free(mi);
  if (best_mp_len == 0) {
    return -1;
  }
  int n = snprintf(
      (char *)out_buf,
      (size_t)cap,
      "%s|%s|%s|%s",
      best_mp,
      best_fs,
      best_src,
      best_opts);
  if (n <= 0 || n >= cap) {
    return -1;
  }
  return (int32_t)n;
}
