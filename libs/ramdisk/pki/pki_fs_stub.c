/*
 * POSIX native filesystem, OS identity, entropy, and exclusive bootstrap flock stub
 * for Dreamscape PKI durable authority persistence (`libs/ramdisk/pki/`).
 * Pure POSIX C11; zero OpenSSL, zero Python, zero external library dependencies.
 */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define DS_PKI_MAX_PATH 1024

static uint64_t g_tmp_seq = 0;

static int copy_cpath(const uint8_t *buf, int32_t len, char out[DS_PKI_MAX_PATH]) {
  if (!buf || len <= 0 || len >= DS_PKI_MAX_PATH) {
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

int64_t ds_pki_geteuid(void) {
  return (int64_t)geteuid();
}

int64_t ds_pki_getpid(void) {
  return (int64_t)getpid();
}

int32_t ds_pki_getrandom(uint8_t *out_buf, int32_t len) {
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

int32_t ds_pki_mkdir_p(const uint8_t *path_buf, int32_t path_len, int32_t mode) {
  char path[DS_PKI_MAX_PATH];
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

static int fsync_parent_dir(const char *target_path) {
  char dir_path[DS_PKI_MAX_PATH];
  const char *slash = strrchr(target_path, '/');
  if (!slash) {
    strcpy(dir_path, ".");
  } else if (slash == target_path) {
    strcpy(dir_path, "/");
  } else {
    size_t dlen = (size_t)(slash - target_path);
    if (dlen >= DS_PKI_MAX_PATH) {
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

int32_t ds_pki_atomic_write_file(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data,
    int32_t data_len) {
  if (!data && data_len != 0) {
    return -1;
  }
  if (data_len < 0) {
    return -1;
  }
  char target[DS_PKI_MAX_PATH];
  if (copy_cpath(path_buf, path_len, target) != 0) {
    return -1;
  }
  /* Refuse overwriting a symlink target. */
  struct stat st;
  if (lstat(target, &st) == 0 && S_ISLNK(st.st_mode)) {
    return -1;
  }
  char tmp_path[DS_PKI_MAX_PATH];
  g_tmp_seq++;
  int written_name = snprintf(
      tmp_path,
      sizeof(tmp_path),
      "%s.tmp.%ld.%llu",
      target,
      (long)getpid(),
      (unsigned long long)g_tmp_seq);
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

/*
 * Read regular file without following symlinks.
 * Returns >=0 byte count on success, -3 if ENOENT, -2 if file exceeds cap, -1 on other error/symlink.
 */
int32_t ds_pki_read_file(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
  char path[DS_PKI_MAX_PATH];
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

/*
 * Acquire non-blocking exclusive POSIX flock on lock_path.
 * Returns fd >= 0 on success, -2 if lock already held (EWOULDBLOCK), -1 on error.
 */
int32_t ds_pki_acquire_flock(const uint8_t *path_buf, int32_t path_len) {
  char path[DS_PKI_MAX_PATH];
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

int32_t ds_pki_release_flock(int32_t fd) {
  if (fd < 0) {
    return -1;
  }
  int rc1 = flock(fd, LOCK_UN);
  int rc2 = close(fd);
  return (rc1 == 0 && rc2 == 0) ? 0 : -1;
}

static int64_t monotonic_ms_now(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return 0;
  }
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000L);
}

/*
 * Acquire exclusive POSIX flock on lock_path with monotonic timeout (`timeout_ms`).
 * - timeout_ms <= 0: true blocking `flock(fd, LOCK_EX)` (loops on EINTR).
 * - timeout_ms > 0: non-blocking retries with short sleeps until acquired or deadline expires.
 * Returns fd >= 0 on success, -2 on timeout, -1 on error.
 */
int32_t ds_pki_acquire_flock_blocking(
    const uint8_t *path_buf,
    int32_t path_len,
    int32_t timeout_ms) {
  char path[DS_PKI_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  int fd = open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
  if (fd < 0) {
    return -1;
  }
  if (timeout_ms <= 0) {
    while (flock(fd, LOCK_EX) != 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      return -1;
    }
    return fd;
  }
  int64_t deadline = monotonic_ms_now() + (int64_t)timeout_ms;
  int sleep_ms = 5;
  for (;;) {
    if (flock(fd, LOCK_EX | LOCK_NB) == 0) {
      return fd;
    }
    int err = errno;
    if (err == EINTR) {
      continue;
    }
    if (err != EWOULDBLOCK && err != EAGAIN) {
      close(fd);
      return -1;
    }
    int64_t now = monotonic_ms_now();
    if (now >= deadline) {
      close(fd);
      return -2;
    }
    int64_t rem = deadline - now;
    int wait_ms = sleep_ms;
    if ((int64_t)wait_ms > rem) {
      wait_ms = (int)rem;
    }
    if (wait_ms < 1) {
      wait_ms = 1;
    }
    struct timespec req;
    req.tv_sec = wait_ms / 1000;
    req.tv_nsec = (long)(wait_ms % 1000) * 1000000L;
    nanosleep(&req, NULL);
    if (sleep_ms < 25) {
      sleep_ms += 5;
    }
  }
}

/*
 * Execute an external vault signer executable directly via fork() + execv() (NO shell).
 * `argv_packed` contains `argc` NUL-terminated UTF-8 strings concatenated back-to-back.
 * `argv[0]` MUST be an absolute path starting with `/`.
 * Stdin bytes are delivered over an AF_UNIX socketpair with MSG_NOSIGNAL so early child exit
 * never triggers SIGPIPE; stdout is read up to `stdout_cap` bytes; child is always reaped.
 * `out_meta[0]` = stdout byte length, `out_meta[1]` = exit code (or 128 + signal).
 * Returns: 0 on completion, -3 on execv failure, -2 if stdout exceeded cap, -1 on OS error.
 */
int32_t ds_pki_exec_vault_cmd(
    const uint8_t *argv_packed,
    int32_t argv_packed_len,
    int32_t argc,
    const uint8_t *stdin_buf,
    int32_t stdin_len,
    uint8_t *stdout_buf,
    int32_t stdout_cap,
    int32_t *out_meta) {
  if (!argv_packed || argv_packed_len <= 0 || argc < 1 || argc > 64 || !out_meta) {
    return -1;
  }
  if (stdin_len < 0 || (!stdin_buf && stdin_len > 0)) {
    return -1;
  }
  if (stdout_cap <= 0 || !stdout_buf) {
    return -1;
  }
  out_meta[0] = 0;
  out_meta[1] = -1;

  char *packed_copy = (char *)malloc((size_t)argv_packed_len + 1);
  if (!packed_copy) {
    return -1;
  }
  memcpy(packed_copy, argv_packed, (size_t)argv_packed_len);
  packed_copy[argv_packed_len] = '\0';

  char *argv[65];
  int32_t pos = 0;
  for (int32_t i = 0; i < argc; i++) {
    if (pos >= argv_packed_len) {
      free(packed_copy);
      return -1;
    }
    argv[i] = packed_copy + pos;
    while (pos < argv_packed_len && packed_copy[pos] != '\0') {
      pos++;
    }
    if (pos >= argv_packed_len) {
      free(packed_copy);
      return -1;
    }
    pos++; /* skip NUL terminator */
  }
  argv[argc] = NULL;
  if (argv[0][0] != '/') {
    free(packed_copy);
    return -1;
  }

  int stdin_sv[2] = {-1, -1};
  int out_pipe[2] = {-1, -1};
  int err_pipe[2] = {-1, -1};
  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, stdin_sv) != 0) {
    free(packed_copy);
    return -1;
  }
  if (pipe(out_pipe) != 0) {
    close(stdin_sv[0]);
    close(stdin_sv[1]);
    free(packed_copy);
    return -1;
  }
  if (pipe(err_pipe) != 0) {
    close(stdin_sv[0]);
    close(stdin_sv[1]);
    close(out_pipe[0]);
    close(out_pipe[1]);
    free(packed_copy);
    return -1;
  }
  fcntl(out_pipe[0], F_SETFD, FD_CLOEXEC);
  fcntl(out_pipe[1], F_SETFD, FD_CLOEXEC);
  fcntl(err_pipe[0], F_SETFD, FD_CLOEXEC);
  fcntl(err_pipe[1], F_SETFD, FD_CLOEXEC);

  pid_t pid = fork();
  if (pid < 0) {
    close(stdin_sv[0]);
    close(stdin_sv[1]);
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);
    free(packed_copy);
    return -1;
  }
  if (pid == 0) {
    close(stdin_sv[0]);
    close(out_pipe[0]);
    close(err_pipe[0]);
    if (dup2(stdin_sv[1], STDIN_FILENO) < 0 || dup2(out_pipe[1], STDOUT_FILENO) < 0) {
      int e = errno;
      ssize_t ign = write(err_pipe[1], &e, sizeof(e));
      (void)ign;
      _exit(127);
    }
    int devnull = open("/dev/null", O_WRONLY);
    if (devnull >= 0) {
      dup2(devnull, STDERR_FILENO);
      close(devnull);
    }
    close(stdin_sv[1]);
    close(out_pipe[1]);
    execv(argv[0], argv);
    int e = errno;
    ssize_t ign = write(err_pipe[1], &e, sizeof(e));
    (void)ign;
    _exit(127);
  }

  /* Parent */
  close(stdin_sv[1]);
  close(out_pipe[1]);
  close(err_pipe[1]);
  free(packed_copy);

  int32_t sent = 0;
  while (sent < stdin_len) {
    ssize_t w = send(stdin_sv[0], stdin_buf + sent, (size_t)(stdin_len - sent), MSG_NOSIGNAL);
    if (w < 0) {
      if (errno == EINTR) {
        continue;
      }
      break; /* Child may exit early (e.g. VaultLocked exit 75) without reading stdin */
    }
    if (w == 0) {
      break;
    }
    sent += (int32_t)w;
  }
  shutdown(stdin_sv[0], SHUT_WR);
  close(stdin_sv[0]);

  int32_t total_out = 0;
  int overflowed = 0;
  for (;;) {
    if (total_out < stdout_cap) {
      ssize_t r = read(out_pipe[0], stdout_buf + total_out, (size_t)(stdout_cap - total_out));
      if (r < 0) {
        if (errno == EINTR) {
          continue;
        }
        break;
      }
      if (r == 0) {
        break;
      }
      total_out += (int32_t)r;
    } else {
      uint8_t sink[256];
      ssize_t r = read(out_pipe[0], sink, sizeof(sink));
      if (r < 0) {
        if (errno == EINTR) {
          continue;
        }
        break;
      }
      if (r == 0) {
        break;
      }
      overflowed = 1;
    }
  }
  close(out_pipe[0]);

  int exec_errno = 0;
  ssize_t er = read(err_pipe[0], &exec_errno, sizeof(exec_errno));
  close(err_pipe[0]);

  int status = 0;
  while (waitpid(pid, &status, 0) < 0) {
    if (errno == EINTR) {
      continue;
    }
    return -1;
  }

  if (er == (ssize_t)sizeof(exec_errno) && exec_errno != 0) {
    out_meta[0] = 0;
    out_meta[1] = 127;
    return -3;
  }
  out_meta[0] = total_out;
  if (WIFEXITED(status)) {
    out_meta[1] = WEXITSTATUS(status);
  } else if (WIFSIGNALED(status)) {
    out_meta[1] = 128 + WTERMSIG(status);
  } else {
    out_meta[1] = -1;
  }
  return overflowed ? -2 : 0;
}

static int is_safe_pki_test_path(const char *path) {
  const char *p1 = "/tmp/selune-v030-pki-persist-";
  const char *p2 = "/tmp/selune-v030-pki-vault-";
  if (strstr(path, "..") != NULL) {
    return 0;
  }
  return strncmp(path, p1, strlen(p1)) == 0 || strncmp(path, p2, strlen(p2)) == 0;
}

/*
 * Write an executable (0700) helper script strictly under `/tmp/selune-v030-pki-vault-*` for tests.
 */
int32_t ds_pki_write_test_script(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data,
    int32_t data_len) {
  char path[DS_PKI_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0 || !is_safe_pki_test_path(path)) {
    return -1;
  }
  int rc = ds_pki_atomic_write_file(path_buf, path_len, data, data_len);
  if (rc != 0) {
    return -1;
  }
  return chmod(path, 0700) == 0 ? 0 : -1;
}

int32_t ds_pki_unlink_test_file(const uint8_t *path_buf, int32_t path_len) {
  char path[DS_PKI_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0 || !is_safe_pki_test_path(path)) {
    return -1;
  }
  if (unlink(path) != 0 && errno != ENOENT) {
    return -1;
  }
  return 0;
}

/*
 * Remove a test-only directory strictly under `/tmp/selune-v030-pki-persist-` or `/tmp/selune-v030-pki-vault-`.
 * Refuses any path outside those exact prefixes as a hard safety guard.
 */
int32_t ds_pki_cleanup_test_dir(const uint8_t *path_buf, int32_t path_len) {
  char path[DS_PKI_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  if (!is_safe_pki_test_path(path)) {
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
    char child[DS_PKI_MAX_PATH];
    int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
    if (n > 0 && (size_t)n < sizeof(child)) {
      unlink(child);
    }
  }
  closedir(d);
  return rmdir(path) == 0 ? 0 : -1;
}
