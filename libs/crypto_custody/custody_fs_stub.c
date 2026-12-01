/*
 * POSIX C11 durable filesystem & OS entropy stub for hoskinson/agentic_crypto_custody
 * (`native` target only). Implements atomic write-fsync-rename-dirfsync, symlink-safe
 * reads, exclusive directory flock, and getrandom(2) lineage entropy.
 */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#define CUSTODY_FS_MAX_PATH 1024
#define CUSTODY_FS_MAX_FILE (16 * 1024 * 1024)

static uint64_t g_custody_tmp_seq = 0;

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

static int fsync_parent_dir(const char *target_path) {
  char dir_path[CUSTODY_FS_MAX_PATH];
  const char *slash = strrchr(target_path, '/');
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
  int dfd = open(dir_path, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
  if (dfd < 0) {
    return -1;
  }
  int rc = fsync(dfd);
  close(dfd);
  return rc == 0 ? 0 : -1;
}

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

MOONBIT_FFI_EXPORT
int32_t custody_fs_mkdir_p(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  size_t n = strlen(path);
  for (size_t i = 1; i < n; i++) {
    if (path[i] == '/') {
      path[i] = '\0';
      if (mkdir(path, (mode_t)mode) != 0 && errno != EEXIST) {
        return -1;
      }
      path[i] = '/';
    }
  }
  if (mkdir(path, (mode_t)mode) != 0 && errno != EEXIST) {
    return -1;
  }
  struct stat st;
  if (lstat(path, &st) != 0 || !S_ISDIR(st.st_mode)) {
    return -1;
  }
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t custody_fs_atomic_write(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data,
    int32_t data_len) {
  if (!data && data_len != 0) {
    return -1;
  }
  if (data_len < 0 || data_len > CUSTODY_FS_MAX_FILE) {
    return -1;
  }
  char target[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, target) != 0) {
    return -1;
  }
  struct stat st;
  if (lstat(target, &st) == 0 && S_ISLNK(st.st_mode)) {
    return -1;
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
    return -1;
  }
  int fd = open(tmp_path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
  if (fd < 0) {
    return -1;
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
      return -1;
    }
    off += (int32_t)w;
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
  if (rename(tmp_path, target) != 0) {
    unlink(tmp_path);
    return -1;
  }
  if (fsync_parent_dir(target) != 0) {
    return -1;
  }
  return 0;
}

/* Returns >=0 file size, -3 on ENOENT, -2 if > CUSTODY_FS_MAX_FILE, -1 on symlink/error. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_file_size(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  struct stat st;
  if (lstat(path, &st) != 0) {
    if (errno == ENOENT) {
      return -3;
    }
    return -1;
  }
  if (!S_ISREG(st.st_mode)) {
    return -1;
  }
  if (st.st_size < 0 || st.st_size > (off_t)CUSTODY_FS_MAX_FILE) {
    return -2;
  }
  return (int32_t)st.st_size;
}

/* Returns >=0 bytes read, -3 on ENOENT, -2 if file exceeds cap, -1 on symlink/error. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_read_file(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t cap) {
  if (!out_buf || cap < 0) {
    return -1;
  }
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    if (errno == ENOENT) {
      return -3;
    }
    return -1;
  }
  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
    close(fd);
    return -1;
  }
  if (st.st_size < 0 || st.st_size > (off_t)cap) {
    close(fd);
    return -2;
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
      return -1;
    }
    if (r == 0) {
      break;
    }
    off += (int32_t)r;
  }
  close(fd);
  if (off != target_len) {
    return -1;
  }
  return off;
}

MOONBIT_FFI_EXPORT
int32_t custody_fs_acquire_flock(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  int fd = open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
  if (fd < 0) {
    return -1;
  }
  if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
    int err = errno;
    close(fd);
    if (err == EWOULDBLOCK || err == EAGAIN) {
      return -2;
    }
    return -1;
  }
  return fd;
}

MOONBIT_FFI_EXPORT
int32_t custody_fs_release_flock(int32_t fd) {
  if (fd < 0) {
    return -1;
  }
  int rc1 = flock(fd, LOCK_UN);
  int rc2 = close(fd);
  return (rc1 == 0 && rc2 == 0) ? 0 : -1;
}

/*
 * Remove stale crash-interrupted temp files matching `journal.v3.tmp.*`
 * inside `dir_path` (called ONLY after exclusive flock is held on custody.lock).
 * Refuses symlinks; fsyncs directory if any stale temp was removed.
 */
MOONBIT_FFI_EXPORT
int32_t custody_fs_clean_stale_temps(const uint8_t *path_buf, int32_t path_len) {
  char dir[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, dir) != 0) {
    return -1;
  }
  DIR *d = opendir(dir);
  if (!d) {
    return -1;
  }
  const char *tmp_prefix = "journal.v3.tmp.";
  size_t plen = strlen(tmp_prefix);
  int removed = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strncmp(ent->d_name, tmp_prefix, plen) != 0) {
      continue;
    }
    char child[CUSTODY_FS_MAX_PATH];
    int n = snprintf(child, sizeof(child), "%s/%s", dir, ent->d_name);
    if (n <= 0 || (size_t)n >= sizeof(child)) {
      closedir(d);
      return -1;
    }
    struct stat st;
    if (lstat(child, &st) != 0) {
      if (errno == ENOENT) {
        continue;
      }
      closedir(d);
      return -1;
    }
    if (S_ISLNK(st.st_mode) || !S_ISREG(st.st_mode)) {
      closedir(d);
      return -1;
    }
    if (unlink(child) != 0 && errno != ENOENT) {
      closedir(d);
      return -1;
    }
    removed++;
  }
  closedir(d);
  if (removed > 0) {
    int dfd = open(dir, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (dfd < 0) {
      return -1;
    }
    int rc = fsync(dfd);
    close(dfd);
    if (rc != 0) {
      return -1;
    }
  }
  return removed;
}

/* Strictly scoped test cleanup restricted to `/tmp/selune-v030-custody-` with zero `..`. */
MOONBIT_FFI_EXPORT
int32_t custody_fs_cleanup_test_dir(const uint8_t *path_buf, int32_t path_len) {
  char path[CUSTODY_FS_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  const char *prefix = "/tmp/selune-v030-custody-";
  size_t plen = strlen(prefix);
  if (strncmp(path, prefix, plen) != 0 || strstr(path, "..") != NULL) {
    return -1;
  }
  DIR *d = opendir(path);
  if (!d) {
    return errno == ENOENT ? 0 : -1;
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
  return rmdir(path) == 0 ? 0 : -1;
}
