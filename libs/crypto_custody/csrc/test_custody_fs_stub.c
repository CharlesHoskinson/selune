/*
 * Standalone C11 ASan/UBSan verification harness for `libs/crypto_custody/custody_fs_stub.c`
 * (`B-03`, `B-20`):
 *  - Verifies canonical return-code table (`CUSTODY_FS_OK` .. `CUSTODY_FS_ERR_WAL_SIZE == -8`).
 *  - Verifies negative `data_len` / `cap` return `CUSTODY_FS_ERR_IO` (-1), NOT `CUSTODY_FS_ERR_TOO_LARGE` (-6).
 *  - Verifies `custody_fs_wal_append_at` distinguishes `CUSTODY_FS_ERR_WAL_SIZE` (-8) from `CUSTODY_FS_ERR_IDENTITY` (-4).
 *  - Verifies `close_lock_entry_dups` safely handles aliased `anchor_dir_fd == dir_fd` without double-close.
 */
#include "custody_fs_stub.c"

#include <assert.h>

static int g_checks = 0;

#define CHECK(cond, msg)                                                       \
  do {                                                                         \
    g_checks++;                                                                \
    if (!(cond)) {                                                             \
      fprintf(stderr, "FAIL: %s (line %d)\n", (msg), __LINE__);                \
      exit(1);                                                                 \
    }                                                                          \
  } while (0)

int main(void) {
  /* 1. Canonical return-code enum parity (`B-03`) */
  CHECK(custody_fs_rc_code(0) == CUSTODY_FS_OK && CUSTODY_FS_OK == 0, "rc 0 OK");
  CHECK(custody_fs_rc_code(1) == CUSTODY_FS_ERR_IO && CUSTODY_FS_ERR_IO == -1, "rc 1 IO");
  CHECK(custody_fs_rc_code(2) == CUSTODY_FS_ERR_AMBIGUOUS && CUSTODY_FS_ERR_AMBIGUOUS == -2, "rc 2 AMBIGUOUS");
  CHECK(custody_fs_rc_code(3) == CUSTODY_FS_ERR_NOT_FOUND && CUSTODY_FS_ERR_NOT_FOUND == -3, "rc 3 NOT_FOUND");
  CHECK(custody_fs_rc_code(4) == CUSTODY_FS_ERR_IDENTITY && CUSTODY_FS_ERR_IDENTITY == -4, "rc 4 IDENTITY");
  CHECK(custody_fs_rc_code(5) == CUSTODY_FS_ERR_FORK && CUSTODY_FS_ERR_FORK == -5, "rc 5 FORK");
  CHECK(custody_fs_rc_code(6) == CUSTODY_FS_ERR_TOO_LARGE && CUSTODY_FS_ERR_TOO_LARGE == -6, "rc 6 TOO_LARGE");
  CHECK(custody_fs_rc_code(7) == CUSTODY_FS_ERR_LOCKED && CUSTODY_FS_ERR_LOCKED == -7, "rc 7 LOCKED");
  CHECK(custody_fs_rc_code(8) == CUSTODY_FS_ERR_WAL_SIZE && CUSTODY_FS_ERR_WAL_SIZE == -8, "rc 8 WAL_SIZE");
  CHECK(custody_fs_rc_code(9) == -999, "rc out-of-range");

  /* 2. Double-close guard on `close_lock_entry_dups` when `anchor_dir_fd == dir_fd` (`B-03`) */
  {
    int pfd[2] = {-1, -1};
    CHECK(pipe(pfd) == 0, "pipe created for double-close test");
    custody_lock_entry_t aliased;
    memset(&aliased, 0, sizeof(aliased));
    aliased.dir_fd = pfd[0];
    aliased.anchor_dir_fd = pfd[0];
    close_lock_entry_dups(&aliased);
    CHECK(aliased.dir_fd == -1 && aliased.anchor_dir_fd == -1, "aliased fds cleared");
    /* Verify pfd[0] is closed exactly once (subsequent close returns EBADF). */
    errno = 0;
    CHECK(close(pfd[0]) == -1 && errno == EBADF, "aliased fd closed once");
    CHECK(close(pfd[1]) == 0, "pipe write end closed");
  }

  /* 3. Negative lengths/caps MUST return `CUSTODY_FS_ERR_IO` (-1), NOT `CUSTODY_FS_ERR_TOO_LARGE` (-6) */
  char dir[256];
  snprintf(dir, sizeof(dir), "/tmp/selune-v030-custody-c-b03-%ld", (long)getpid());
  char lock_path[320];
  char wal_path[320];
  char journal_path[320];
  snprintf(lock_path, sizeof(lock_path), "%s/custody.lock", dir);
  snprintf(wal_path, sizeof(wal_path), "%s/wal.v3", dir);
  snprintf(journal_path, sizeof(journal_path), "%s/journal.v3", dir);

  (void)custody_fs_cleanup_test_dir((const uint8_t *)dir, (int32_t)strlen(dir));
  CHECK(custody_fs_mkdir_p((const uint8_t *)dir, (int32_t)strlen(dir), 0700) == 0, "mkdir_p");

  int32_t lock_fd = custody_fs_acquire_flock(
      (const uint8_t *)lock_path, (int32_t)strlen(lock_path));
  CHECK(lock_fd >= 0, "acquire_flock");

  const uint8_t dummy_data[8] = {1, 2, 3, 4, 5, 6, 7, 8};
  uint8_t out_buf[16];
  int32_t actual_sz = -1;
  CHECK(
      custody_fs_atomic_write(
          (const uint8_t *)journal_path, (int32_t)strlen(journal_path), dummy_data, -5) ==
          CUSTODY_FS_ERR_IO,
      "atomic_write negative data_len -> ERR_IO");
  CHECK(
      custody_fs_atomic_write(
          (const uint8_t *)journal_path, (int32_t)strlen(journal_path), dummy_data, CUSTODY_FS_MAX_FILE + 1) ==
          CUSTODY_FS_ERR_TOO_LARGE,
      "atomic_write oversize data_len -> ERR_TOO_LARGE");
  CHECK(
      custody_fs_atomic_write_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          (const uint8_t *)"journal.v3", 10,
          (const uint8_t *)journal_path, (int32_t)strlen(journal_path),
          0,
          (const uint8_t *)dir, (int32_t)strlen(dir),
          dummy_data, -1) == CUSTODY_FS_ERR_IO,
      "atomic_write_at negative data_len -> ERR_IO");
  CHECK(
      custody_fs_atomic_write_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          (const uint8_t *)"journal.v3", 10,
          (const uint8_t *)journal_path, (int32_t)strlen(journal_path),
          0,
          (const uint8_t *)dir, (int32_t)strlen(dir),
          dummy_data, CUSTODY_FS_MAX_FILE + 1) == CUSTODY_FS_ERR_TOO_LARGE,
      "atomic_write_at oversize data_len -> ERR_TOO_LARGE");
  CHECK(
      custody_fs_read_file_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          (const uint8_t *)"journal.v3", 10,
          0,
          (const uint8_t *)dir, (int32_t)strlen(dir),
          out_buf, -3, &actual_sz) == CUSTODY_FS_ERR_IO,
      "read_file_at negative cap -> ERR_IO");
  CHECK(
      custody_fs_read_file_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          (const uint8_t *)"journal.v3", 10,
          0,
          (const uint8_t *)dir, (int32_t)strlen(dir),
          out_buf, CUSTODY_FS_MAX_FILE + 1, &actual_sz) == CUSTODY_FS_ERR_TOO_LARGE,
      "read_file_at oversize cap -> ERR_TOO_LARGE");

  /* 4. `custody_fs_wal_append_at` returns `-8` (`CUSTODY_FS_ERR_WAL_SIZE`) on length mismatch */
  int64_t wal_stat[8];
  int32_t wal_fd = custody_fs_wal_open_at(
      lock_fd,
      (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
      (const uint8_t *)dir, (int32_t)strlen(dir),
      (const uint8_t *)wal_path, (int32_t)strlen(wal_path),
      wal_stat);
  CHECK(wal_fd >= 0 && wal_stat[3] == 0, "wal_open_at empty");
  CHECK(
      custody_fs_wal_append_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          wal_fd,
          (const uint8_t *)wal_path, (int32_t)strlen(wal_path),
          dummy_data, -4, 0, wal_stat) == CUSTODY_FS_ERR_IO,
      "wal_append_at negative data_len -> ERR_IO");
  CHECK(
      custody_fs_wal_append_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          wal_fd,
          (const uint8_t *)wal_path, (int32_t)strlen(wal_path),
          dummy_data, 8, 99, wal_stat) == CUSTODY_FS_ERR_WAL_SIZE,
      "wal_append_at expected_wal_size mismatch -> ERR_WAL_SIZE (-8)");
  CHECK(
      custody_fs_wal_append_at(
          lock_fd,
          (const uint8_t *)lock_path, (int32_t)strlen(lock_path),
          (const uint8_t *)dir, (int32_t)strlen(dir),
          wal_fd,
          (const uint8_t *)wal_path, (int32_t)strlen(wal_path),
          dummy_data, 8, 0, wal_stat) == CUSTODY_FS_OK &&
          wal_stat[3] == 8,
      "wal_append_at valid append");

  CHECK(custody_fs_wal_close(wal_fd) == CUSTODY_FS_OK, "wal_close");
  CHECK(custody_fs_release_flock(lock_fd) == CUSTODY_FS_OK, "release_flock");
  CHECK(
      custody_fs_cleanup_test_dir((const uint8_t *)dir, (int32_t)strlen(dir)) ==
          CUSTODY_FS_OK,
      "cleanup_test_dir");

  printf("PASS test_custody_fs_stub (%d checks)\n", g_checks);
  return 0;
}
