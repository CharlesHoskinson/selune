/*
 * POSIX native atomic fsynced file-backed WAL persistence stub for
 * `libs/crypto_sessions/` (`DurableJournalStore::open_file`).
 * Pure POSIX C11; zero external library dependencies.
 */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#define CSESS_MAX_PATH 1024
#define CSESS_MAX_FILE (16 * 1024 * 1024)

static uint64_t g_csess_tmp_seq = 0;

static int csess_copy_cpath(const uint8_t *buf, int32_t len, char out[CSESS_MAX_PATH]) {
  if (!buf || len <= 0 || len >= CSESS_MAX_PATH) {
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

static int csess_fsync_parent_dir(const char *cpath) {
  char dirbuf[CSESS_MAX_PATH];
  const char *slash = strrchr(cpath, '/');
  if (!slash) {
    strcpy(dirbuf, ".");
  } else if (slash == cpath) {
    strcpy(dirbuf, "/");
  } else {
    size_t dlen = (size_t)(slash - cpath);
    if (dlen >= sizeof(dirbuf)) {
      return -1;
    }
    memcpy(dirbuf, cpath, dlen);
    dirbuf[dlen] = '\0';
  }
  int dfd = open(dirbuf, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
  if (dfd < 0) {
    return -1;
  }
  int rc = fsync(dfd);
  int saved = errno;
  close(dfd);
  if (rc != 0 && saved != EINVAL && saved != EROFS) {
    return -1;
  }
  return 0;
}

int32_t csess_wal_file_size(const uint8_t *path_buf, int32_t path_len) {
  char cpath[CSESS_MAX_PATH];
  if (csess_copy_cpath(path_buf, path_len, cpath) != 0) {
    return -1;
  }
  struct stat st;
  if (stat(cpath, &st) != 0) {
    if (errno == ENOENT) {
      return -2;
    }
    return -1;
  }
  if (!S_ISREG(st.st_mode)) {
    return -1;
  }
  if (st.st_size < 0 || st.st_size > CSESS_MAX_FILE) {
    return -1;
  }
  return (int32_t)st.st_size;
}

int32_t csess_wal_read_file(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap) {
  char cpath[CSESS_MAX_PATH];
  if (csess_copy_cpath(path_buf, path_len, cpath) != 0) {
    return -1;
  }
  if (!out_buf || out_cap < 0 || out_cap > CSESS_MAX_FILE) {
    return -1;
  }
  int fd = open(cpath, O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    if (errno == ENOENT) {
      return -2;
    }
    return -1;
  }
  int32_t total = 0;
  while (total < out_cap) {
    ssize_t n = read(fd, out_buf + total, (size_t)(out_cap - total));
    if (n < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      return -1;
    }
    if (n == 0) {
      break;
    }
    total += (int32_t)n;
  }
  close(fd);
  return total;
}

int32_t csess_wal_atomic_write(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data_buf,
    int32_t data_len) {
  char cpath[CSESS_MAX_PATH];
  if (csess_copy_cpath(path_buf, path_len, cpath) != 0) {
    return -1;
  }
  if (!data_buf || data_len <= 0 || data_len > CSESS_MAX_FILE) {
    return -1;
  }
  char tmp_path[CSESS_MAX_PATH + 64];
  g_csess_tmp_seq++;
  int n = snprintf(
      tmp_path,
      sizeof(tmp_path),
      "%s.tmp.%ld.%llu",
      cpath,
      (long)getpid(),
      (unsigned long long)g_csess_tmp_seq);
  if (n <= 0 || (size_t)n >= sizeof(tmp_path)) {
    return -1;
  }
  int fd = open(tmp_path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
  if (fd < 0) {
    return -1;
  }
  int32_t written = 0;
  while (written < data_len) {
    ssize_t w = write(fd, data_buf + written, (size_t)(data_len - written));
    if (w < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      unlink(tmp_path);
      return -1;
    }
    if (w == 0) {
      close(fd);
      unlink(tmp_path);
      return -1;
    }
    written += (int32_t)w;
  }
  if (fsync(fd) != 0) {
    close(fd);
    unlink(tmp_path);
    return -1;
  }
  if (close(fd) != 0) {
    unlink(tmp_path);
    return -1;
  }
  if (rename(tmp_path, cpath) != 0) {
    unlink(tmp_path);
    return -1;
  }
  if (csess_fsync_parent_dir(cpath) != 0) {
    return -1;
  }
  return 0;
}

int32_t csess_wal_unlink(const uint8_t *path_buf, int32_t path_len) {
  char cpath[CSESS_MAX_PATH];
  if (csess_copy_cpath(path_buf, path_len, cpath) != 0) {
    return -1;
  }
  if (unlink(cpath) != 0 && errno != ENOENT) {
    return -1;
  }
  return 0;
}
