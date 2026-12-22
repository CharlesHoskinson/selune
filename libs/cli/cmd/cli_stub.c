#define _GNU_SOURCE
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE 1
#endif
#include <sqlite3.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static int64_t cli_monotonic_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

int64_t mbt_cli_now_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

int64_t mbt_cli_now_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}

int32_t mbt_cli_getuid(void) { return (int32_t)getuid(); }
int32_t mbt_cli_getgid(void) { return (int32_t)getgid(); }
int32_t mbt_cli_getpid(void) { return (int32_t)getpid(); }

void mbt_cli_exit(int32_t code) {
  fflush(stdout);
  fflush(stderr);
  _exit(code);
}

int32_t mbt_cli_write_stdout(const uint8_t *buf, int32_t len) {
  int32_t off = 0;
  while (off < len) {
    ssize_t n = write(STDOUT_FILENO, buf + off, (size_t)(len - off));
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    off += (int32_t)n;
  }
  return 0;
}

int32_t mbt_cli_write_stderr(const uint8_t *buf, int32_t len) {
  int32_t off = 0;
  while (off < len) {
    ssize_t n = write(STDERR_FILENO, buf + off, (size_t)(len - off));
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    off += (int32_t)n;
  }
  return 0;
}

int32_t mbt_cli_mkdir_p(const uint8_t *path_cstr) {
  const char *src = (const char *)path_cstr;
  if (!src || !*src) return -1;
  char tmp[PATH_MAX];
  size_t len = strlen(src);
  if (len >= sizeof(tmp)) return -1;
  memcpy(tmp, src, len + 1);
  while (len > 1 && tmp[len - 1] == '/') {
    tmp[--len] = '\0';
  }
  for (char *p = tmp + 1; *p; p++) {
    if (*p == '/') {
      *p = '\0';
      if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
        return -1;
      }
      *p = '/';
    }
  }
  if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
    struct stat st;
    if (stat(tmp, &st) == 0 && S_ISDIR(st.st_mode)) return 0;
    return -1;
  }
  return 0;
}

static int rmtree_impl(const char *path) {
  struct stat st;
  if (lstat(path, &st) != 0) {
    return (errno == ENOENT) ? 0 : -1;
  }
  if (!S_ISDIR(st.st_mode)) {
    return unlink(path);
  }
  DIR *d = opendir(path);
  if (!d) {
    chmod(path, 0700);
    d = opendir(path);
    if (!d) return -1;
  }
  struct dirent *ent;
  int rc = 0;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    char child[PATH_MAX];
    int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
    if (n < 0 || (size_t)n >= sizeof(child)) {
      rc = -1;
      continue;
    }
    if (rmtree_impl(child) != 0) rc = -1;
  }
  closedir(d);
  if (rmdir(path) != 0) rc = -1;
  return rc;
}

int32_t mbt_cli_rmtree(const uint8_t *path_cstr) {
  const char *p = (const char *)path_cstr;
  if (!p || !*p || strcmp(p, "/") == 0) return -1;
  return rmtree_impl(p);
}

/* Returns: 0 = not found, 1 = regular file, 2 = directory, 3 = symlink, 4 = other */
int32_t mbt_cli_lstat_kind(const uint8_t *path_cstr) {
  struct stat st;
  if (lstat((const char *)path_cstr, &st) != 0) return 0;
  if (S_ISLNK(st.st_mode)) return 3;
  if (S_ISREG(st.st_mode)) return 1;
  if (S_ISDIR(st.st_mode)) return 2;
  return 4;
}

/* Returns: 1 if regular file with user-exec bit set (via lstat), 0 otherwise */
int32_t mbt_cli_is_exec(const uint8_t *path_cstr) {
  struct stat st;
  if (lstat((const char *)path_cstr, &st) != 0) return 0;
  return (S_ISREG(st.st_mode) && (st.st_mode & S_IXUSR)) ? 1 : 0;
}

/* Returns: 1 if path follows to a regular file executable by current user (access X_OK), 0 otherwise */
int32_t mbt_cli_is_exec_follow(const uint8_t *path_cstr) {
  if (!path_cstr || !*path_cstr) return 0;
  struct stat st;
  if (stat((const char *)path_cstr, &st) != 0) return 0;
  if (!S_ISREG(st.st_mode)) return 0;
  return (access((const char *)path_cstr, X_OK) == 0) ? 1 : 0;
}

/* Returns: 1 if path is a non-symlink regular file owned by euid, not group/world-writable, and executable (X_OK) */
int32_t mbt_cli_is_owned_exec_file(const uint8_t *path_cstr) {
  if (!path_cstr || !*path_cstr) return 0;
  struct stat st;
  if (lstat((const char *)path_cstr, &st) != 0) return 0;
  if (!S_ISREG(st.st_mode)) return 0;
  if (st.st_uid != geteuid()) return 0;
  if ((st.st_mode & (S_IWGRP | S_IWOTH)) != 0) return 0;
  return (access((const char *)path_cstr, X_OK) == 0) ? 1 : 0;
}

/* Returns: 1 if path follows to an existing directory writable & searchable by current user, 0 otherwise */
int32_t mbt_cli_is_writable_dir(const uint8_t *path_cstr) {
  if (!path_cstr || !*path_cstr) return 0;
  struct stat st;
  if (stat((const char *)path_cstr, &st) != 0) return 0;
  if (!S_ISDIR(st.st_mode)) return 0;
  return (access((const char *)path_cstr, W_OK | X_OK) == 0) ? 1 : 0;
}

int32_t mbt_cli_setenv(const uint8_t *key_cstr, const uint8_t *val_cstr) {
  if (!key_cstr || !*key_cstr || !val_cstr) return -1;
  return setenv((const char *)key_cstr, (const char *)val_cstr, 1);
}

int32_t mbt_cli_unsetenv(const uint8_t *key_cstr) {
  if (!key_cstr || !*key_cstr) return -1;
  return unsetenv((const char *)key_cstr);
}

int32_t mbt_cli_chmod(const uint8_t *path_cstr, int32_t mode) {
  return chmod((const char *)path_cstr, (mode_t)mode);
}

int32_t mbt_cli_readlink(const uint8_t *path_cstr, uint8_t *out_buf, int32_t out_cap) {
  if (out_cap <= 0) return -1;
  ssize_t n = readlink((const char *)path_cstr, (char *)out_buf, (size_t)out_cap);
  if (n < 0) return -1;
  return (int32_t)n;
}

int32_t mbt_cli_symlink(const uint8_t *target_cstr, const uint8_t *linkpath_cstr) {
  return symlink((const char *)target_cstr, (const char *)linkpath_cstr);
}

int32_t mbt_cli_unlink(const uint8_t *path_cstr) {
  if (unlink((const char *)path_cstr) == 0) return 0;
  return (errno == ENOENT) ? 0 : -1;
}

int32_t mbt_cli_rename(const uint8_t *src_cstr, const uint8_t *dst_cstr) {
  return rename((const char *)src_cstr, (const char *)dst_cstr);
}

int32_t mbt_cli_realpath(const uint8_t *path_cstr, uint8_t *out_buf, int32_t out_cap) {
  char resolved[PATH_MAX];
  if (!realpath((const char *)path_cstr, resolved)) return -1;
  size_t len = strlen(resolved);
  if ((int32_t)len > out_cap) return -1;
  memcpy(out_buf, resolved, len);
  return (int32_t)len;
}

int32_t mbt_cli_mkdtemp(const uint8_t *dir_cstr, const uint8_t *prefix_cstr, uint8_t *out_buf, int32_t out_cap) {
  char tmpl[PATH_MAX];
  int n = snprintf(tmpl, sizeof(tmpl), "%s/%sXXXXXX", (const char *)dir_cstr, (const char *)prefix_cstr);
  if (n < 0 || (size_t)n >= sizeof(tmpl)) return -1;
  if (!mkdtemp(tmpl)) return -1;
  size_t len = strlen(tmpl);
  if ((int32_t)len > out_cap) return -1;
  memcpy(out_buf, tmpl, len);
  return (int32_t)len;
}

int32_t mbt_cli_write_atomic(const uint8_t *path_cstr, const uint8_t *data, int32_t len) {
  const char *dst = (const char *)path_cstr;
  const char *slash = strrchr(dst, '/');
  char tmpl[PATH_MAX];
  if (slash) {
    size_t dlen = (size_t)(slash - dst);
    if (dlen == 0) dlen = 1;
    if (dlen + 20 >= sizeof(tmpl)) return -1;
    memcpy(tmpl, dst, dlen);
    tmpl[dlen] = '\0';
    mbt_cli_mkdir_p((const uint8_t *)tmpl);
    snprintf(tmpl + dlen, sizeof(tmpl) - dlen, "/.tmp-cli-XXXXXX");
  } else {
    snprintf(tmpl, sizeof(tmpl), ".tmp-cli-XXXXXX");
  }
  int fd = mkstemp(tmpl);
  if (fd < 0) return -1;
  int32_t off = 0;
  while (off < len) {
    ssize_t w = write(fd, data + off, (size_t)(len - off));
    if (w < 0) {
      if (errno == EINTR) continue;
      close(fd);
      unlink(tmpl);
      return -1;
    }
    off += (int32_t)w;
  }
  fsync(fd);
  if (close(fd) != 0) {
    unlink(tmpl);
    return -1;
  }
  if (rename(tmpl, dst) != 0) {
    unlink(tmpl);
    return -1;
  }
  return 0;
}

int32_t mbt_cli_append_file(const uint8_t *path_cstr, const uint8_t *data, int32_t len) {
  const char *dst = (const char *)path_cstr;
  const char *slash = strrchr(dst, '/');
  if (slash && slash > dst) {
    char dir[PATH_MAX];
    size_t dlen = (size_t)(slash - dst);
    if (dlen < sizeof(dir)) {
      memcpy(dir, dst, dlen);
      dir[dlen] = '\0';
      mbt_cli_mkdir_p((const uint8_t *)dir);
    }
  }
  int fd = open(dst, O_WRONLY | O_CREAT | O_APPEND, 0644);
  if (fd < 0) return -1;
  int32_t off = 0;
  while (off < len) {
    ssize_t w = write(fd, data + off, (size_t)(len - off));
    if (w < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    off += (int32_t)w;
  }
  close(fd);
  return 0;
}

/* Search PATH for an executable binary. Returns length written or -1 if not found. */
int32_t mbt_cli_which(const uint8_t *name_cstr, uint8_t *out_buf, int32_t out_cap) {
  const char *name = (const char *)name_cstr;
  if (!name || !*name) return -1;
  if (strchr(name, '/')) {
    if (access(name, X_OK) == 0) {
      size_t len = strlen(name);
      if ((int32_t)len <= out_cap) {
        memcpy(out_buf, name, len);
        return (int32_t)len;
      }
    }
    return -1;
  }
  const char *path_env = getenv("PATH");
  if (!path_env) path_env = "/usr/bin:/bin";
  const char *p = path_env;
  while (*p) {
    const char *colon = strchr(p, ':');
    size_t seg_len = colon ? (size_t)(colon - p) : strlen(p);
    char cand[PATH_MAX];
    if (seg_len == 0) {
      snprintf(cand, sizeof(cand), "./%s", name);
    } else if (seg_len + 1 + strlen(name) + 1 < sizeof(cand)) {
      memcpy(cand, p, seg_len);
      cand[seg_len] = '/';
      strcpy(cand + seg_len + 1, name);
    } else {
      cand[0] = '\0';
    }
    if (cand[0] && access(cand, X_OK) == 0) {
      struct stat st;
      if (stat(cand, &st) == 0 && S_ISREG(st.st_mode)) {
        size_t len = strlen(cand);
        if ((int32_t)len <= out_cap) {
          memcpy(out_buf, cand, len);
          return (int32_t)len;
        }
      }
    }
    if (!colon) break;
    p = colon + 1;
  }
  return -1;
}

/* Reads RLIMIT_AS hard & RLIMIT_NPROC hard into out[0], out[1]. -1 represents RLIM_INFINITY. */
int32_t mbt_cli_get_rlimits(int64_t *out) {
  struct rlimit rl_as, rl_np;
  if (getrlimit(RLIMIT_AS, &rl_as) != 0) return -1;
  if (getrlimit(RLIMIT_NPROC, &rl_np) != 0) return -1;
  out[0] = (rl_as.rlim_max == RLIM_INFINITY) ? -1LL : (int64_t)rl_as.rlim_max;
  out[1] = (rl_np.rlim_max == RLIM_INFINITY) ? -1LL : (int64_t)rl_np.rlim_max;
  return 0;
}

/* Read entire file into newly sized buffer; first query size with mbt_cli_file_size */
int64_t mbt_cli_file_size(const uint8_t *path_cstr) {
  struct stat st;
  if (stat((const char *)path_cstr, &st) != 0) return -1LL;
  return (int64_t)st.st_size;
}

int32_t mbt_cli_read_file(const uint8_t *path_cstr, uint8_t *out_buf, int32_t cap) {
  int fd = open((const char *)path_cstr, O_RDONLY);
  if (fd < 0) return -1;
  int32_t total = 0;
  while (total < cap) {
    ssize_t n = read(fd, out_buf + total, (size_t)(cap - total));
    if (n < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    if (n == 0) break;
    total += (int32_t)n;
  }
  close(fd);
  return total;
}

static void cli_kill_pgrp(pid_t pid, int *status_out, int *reaped_out) {
  kill(-pid, SIGKILL);
  kill(pid, SIGKILL);
  for (int i = 0; i < 20; i++) {
    pid_t wp = waitpid(pid, status_out, WNOHANG);
    if (wp == pid) {
      *reaped_out = 1;
      return;
    }
    struct timespec ts = {0, 10000000L}; /* 10ms */
    nanosleep(&ts, NULL);
  }
}

/*
 * Full POSIX process executor with stdin, bounded stdout/stderr, truncation flags,
 * optional RLIMIT_AS/RLIMIT_NPROC inside child, and process-group SIGKILL on timeout.
 *
 * out_meta[6]:
 *   [0] = exit_code
 *   [1] = timed_out (0/1)
 *   [2] = stdout_len
 *   [3] = stderr_len
 *   [4] = stdout_truncated (0/1)
 *   [5] = stderr_truncated (0/1)
 */
int32_t mbt_cli_exec(
    const uint8_t *argv_blob,
    int32_t argv_len,
    int32_t argc,
    const uint8_t *cwd_blob,
    int32_t cwd_len,
    const uint8_t *env_blob,
    int32_t env_len,
    int32_t envc,
    const uint8_t *stdin_blob,
    int32_t stdin_len,
    int64_t timeout_ms,
    int64_t rlimit_as_bytes,
    int64_t rlimit_nproc,
    uint8_t *stdout_buf,
    int32_t stdout_cap,
    uint8_t *stderr_buf,
    int32_t stderr_cap,
    int64_t *out_meta) {
  if (argc <= 0 || argv_len <= 0 || !out_meta) return -1;

  char **argv = (char **)calloc((size_t)(argc + 1), sizeof(char *));
  if (!argv) return -2;
  int32_t pos = 0;
  for (int32_t i = 0; i < argc; i++) {
    if (pos >= argv_len) { free(argv); return -3; }
    argv[i] = (char *)(argv_blob + pos);
    while (pos < argv_len && argv_blob[pos] != 0) pos++;
    if (pos >= argv_len) { free(argv); return -4; }
    pos++;
  }
  argv[argc] = NULL;

  int in_pipe[2] = {-1, -1};
  int out_pipe[2] = {-1, -1};
  int err_pipe[2] = {-1, -1};
  if (stdin_len > 0 && pipe(in_pipe) != 0) { free(argv); return -5; }
  if (pipe(out_pipe) != 0) {
    if (in_pipe[0] >= 0) { close(in_pipe[0]); close(in_pipe[1]); }
    free(argv);
    return -5;
  }
  if (pipe(err_pipe) != 0) {
    if (in_pipe[0] >= 0) { close(in_pipe[0]); close(in_pipe[1]); }
    close(out_pipe[0]); close(out_pipe[1]);
    free(argv);
    return -6;
  }

  pid_t pid = fork();
  if (pid < 0) {
    if (in_pipe[0] >= 0) { close(in_pipe[0]); close(in_pipe[1]); }
    close(out_pipe[0]); close(out_pipe[1]);
    close(err_pipe[0]); close(err_pipe[1]);
    free(argv);
    return -7;
  }

  if (pid == 0) {
    setsid();
    if (in_pipe[0] >= 0) {
      dup2(in_pipe[0], STDIN_FILENO);
      close(in_pipe[0]);
      close(in_pipe[1]);
    } else {
      int devnull = open("/dev/null", O_RDONLY);
      if (devnull >= 0) { dup2(devnull, STDIN_FILENO); close(devnull); }
    }
    dup2(out_pipe[1], STDOUT_FILENO);
    dup2(err_pipe[1], STDERR_FILENO);
    close(out_pipe[0]); close(out_pipe[1]);
    close(err_pipe[0]); close(err_pipe[1]);

    if (cwd_len > 0 && cwd_blob[0] != 0) {
      if (chdir((const char *)cwd_blob) != 0) _exit(126);
    }
    if (envc > 0 && env_len > 0) {
      int32_t epos = 0;
      for (int32_t i = 0; i < envc && epos < env_len; i++) {
        const char *entry = (const char *)(env_blob + epos);
        const char *eq = strchr(entry, '=');
        if (eq && eq > entry) {
          size_t klen = (size_t)(eq - entry);
          char *k = (char *)malloc(klen + 1);
          if (k) {
            memcpy(k, entry, klen);
            k[klen] = '\0';
            setenv(k, eq + 1, 1);
            free(k);
          }
        }
        while (epos < env_len && env_blob[epos] != 0) epos++;
        epos++;
      }
    }
    if (rlimit_as_bytes > 0) {
      struct rlimit rl;
      rl.rlim_cur = (rlim_t)rlimit_as_bytes;
      rl.rlim_max = (rlim_t)rlimit_as_bytes;
      if (setrlimit(RLIMIT_AS, &rl) != 0) _exit(125);
    }
    if (rlimit_nproc > 0) {
      struct rlimit rl;
      rl.rlim_cur = (rlim_t)rlimit_nproc;
      rl.rlim_max = (rlim_t)rlimit_nproc;
      if (setrlimit(RLIMIT_NPROC, &rl) != 0) _exit(125);
    }
    execvp(argv[0], argv);
    _exit(127);
  }

  free(argv);
  if (in_pipe[0] >= 0) close(in_pipe[0]);
  close(out_pipe[1]);
  close(err_pipe[1]);

  if (in_pipe[1] >= 0) {
    int f = fcntl(in_pipe[1], F_GETFL, 0);
    if (f >= 0) fcntl(in_pipe[1], F_SETFL, f | O_NONBLOCK);
  }
  int f1 = fcntl(out_pipe[0], F_GETFL, 0);
  if (f1 >= 0) fcntl(out_pipe[0], F_SETFL, f1 | O_NONBLOCK);
  int f2 = fcntl(err_pipe[0], F_GETFL, 0);
  if (f2 >= 0) fcntl(err_pipe[0], F_SETFL, f2 | O_NONBLOCK);

  int32_t in_off = 0;
  int32_t out_len = 0, err_len = 0;
  int out_trunc = 0, err_trunc = 0;
  int in_open = (in_pipe[1] >= 0);
  int out_open = 1, err_open = 1;
  int timed_out = 0;
  int reaped = 0;
  int status = 0;
  int64_t deadline = (timeout_ms > 0) ? (cli_monotonic_ms() + timeout_ms) : 0;
  uint8_t drain[4096];

  while (in_open || out_open || err_open) {
    int wait_ms = 50;
    if (deadline > 0) {
      int64_t rem = deadline - cli_monotonic_ms();
      if (rem <= 0) {
        timed_out = 1;
        cli_kill_pgrp(pid, &status, &reaped);
        break;
      }
      if (rem < wait_ms) wait_ms = (int)rem;
    }
    struct pollfd fds[3];
    nfds_t nfds = 0;
    int in_idx = -1, out_idx = -1, err_idx = -1;
    if (in_open) {
      in_idx = (int)nfds;
      fds[nfds].fd = in_pipe[1];
      fds[nfds].events = POLLOUT;
      fds[nfds].revents = 0;
      nfds++;
    }
    if (out_open) {
      out_idx = (int)nfds;
      fds[nfds].fd = out_pipe[0];
      fds[nfds].events = POLLIN;
      fds[nfds].revents = 0;
      nfds++;
    }
    if (err_open) {
      err_idx = (int)nfds;
      fds[nfds].fd = err_pipe[0];
      fds[nfds].events = POLLIN;
      fds[nfds].revents = 0;
      nfds++;
    }
    int pr = poll(fds, nfds, wait_ms);
    if (pr < 0 && errno == EINTR) continue;

    if (in_idx >= 0 && (fds[in_idx].revents & (POLLOUT | POLLERR | POLLHUP))) {
      ssize_t w = write(in_pipe[1], stdin_blob + in_off, (size_t)(stdin_len - in_off));
      if (w > 0) {
        in_off += (int32_t)w;
        if (in_off >= stdin_len) {
          close(in_pipe[1]);
          in_pipe[1] = -1;
          in_open = 0;
        }
      } else if (w < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) {
        close(in_pipe[1]);
        in_pipe[1] = -1;
        in_open = 0;
      }
    }
    if (out_idx >= 0 && (fds[out_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        ssize_t n;
        if (out_len < stdout_cap) {
          n = read(out_pipe[0], stdout_buf + out_len, (size_t)(stdout_cap - out_len));
          if (n > 0) { out_len += (int32_t)n; continue; }
        } else {
          n = read(out_pipe[0], drain, sizeof(drain));
          if (n > 0) { out_trunc = 1; continue; }
        }
        if (n == 0) { out_open = 0; break; }
        if (errno == EAGAIN || errno == EWOULDBLOCK) break;
        if (errno == EINTR) continue;
        out_open = 0;
        break;
      }
    }
    if (err_idx >= 0 && (fds[err_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        ssize_t n;
        if (err_len < stderr_cap) {
          n = read(err_pipe[0], stderr_buf + err_len, (size_t)(stderr_cap - err_len));
          if (n > 0) { err_len += (int32_t)n; continue; }
        } else {
          n = read(err_pipe[0], drain, sizeof(drain));
          if (n > 0) { err_trunc = 1; continue; }
        }
        if (n == 0) { err_open = 0; break; }
        if (errno == EAGAIN || errno == EWOULDBLOCK) break;
        if (errno == EINTR) continue;
        err_open = 0;
        break;
      }
    }
    if (!reaped) {
      pid_t wp = waitpid(pid, &status, WNOHANG);
      if (wp == pid) reaped = 1;
    }
  }

  if (in_pipe[1] >= 0) close(in_pipe[1]);
  close(out_pipe[0]);
  close(err_pipe[0]);

  if (!reaped) {
    if (deadline > 0 && !timed_out) {
      while (!reaped) {
        pid_t wp = waitpid(pid, &status, WNOHANG);
        if (wp == pid) { reaped = 1; break; }
        if (cli_monotonic_ms() >= deadline) {
          timed_out = 1;
          cli_kill_pgrp(pid, &status, &reaped);
          break;
        }
        struct timespec ts = {0, 10000000L};
        nanosleep(&ts, NULL);
      }
    }
    if (!reaped) {
      while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    }
  }

  int exit_code = 0;
  if (timed_out) {
    exit_code = 124;
  } else if (WIFEXITED(status)) {
    exit_code = WEXITSTATUS(status);
  } else if (WIFSIGNALED(status)) {
    exit_code = 128 + WTERMSIG(status);
  }
  out_meta[0] = (int64_t)exit_code;
  out_meta[1] = (int64_t)timed_out;
  out_meta[2] = (int64_t)out_len;
  out_meta[3] = (int64_t)err_len;
  out_meta[4] = (int64_t)out_trunc;
  out_meta[5] = (int64_t)err_trunc;
  return 0;
}

/* ---------- SQLite3 Handle-Table FFI (Gap 13: D1-D5 primary store) ---------- */

#define CLI_SQL_MAX_DBS 64
#define CLI_SQL_MAX_STMTS 256

static sqlite3 *g_cli_dbs[CLI_SQL_MAX_DBS];
static char g_cli_db_err[CLI_SQL_MAX_DBS][1024];
static char g_cli_db_paths[CLI_SQL_MAX_DBS][PATH_MAX];
static char g_cli_db_tmpdirs[CLI_SQL_MAX_DBS][PATH_MAX];
static unsigned char *g_cli_db_mem_bufs[CLI_SQL_MAX_DBS];
static int g_cli_db_lock_fds[CLI_SQL_MAX_DBS];
static int g_cli_db_is_rw[CLI_SQL_MAX_DBS];
static sqlite3_stmt *g_cli_stmts[CLI_SQL_MAX_STMTS];
static int g_cli_stmt_db[CLI_SQL_MAX_STMTS];

static void cli_sql_record_err(int db_id, const char *msg) {
  if (db_id < 0 || db_id >= CLI_SQL_MAX_DBS) return;
  if (!msg) msg = "";
  snprintf(g_cli_db_err[db_id], sizeof(g_cli_db_err[db_id]), "%s", msg);
}

static int cli_flock_retry(int fd, int op) {
  int rc;
  do {
    rc = flock(fd, op);
  } while (rc < 0 && errno == EINTR);
  return rc;
}

static int cli_pread_all(int fd, unsigned char *buf, size_t len, off_t off) {
  size_t done = 0;
  while (done < len) {
    ssize_t r = pread(fd, buf + done, len - done, off + (off_t)done);
    if (r < 0) {
      if (errno == EINTR) continue;
      return 0;
    }
    if (r == 0) return 0;
    done += (size_t)r;
  }
  return 1;
}

static int cli_write_all_fd(int fd, const unsigned char *buf, size_t len) {
  size_t done = 0;
  while (done < len) {
    ssize_t w = write(fd, buf + done, len - done);
    if (w < 0) {
      if (errno == EINTR) continue;
      return 0;
    }
    done += (size_t)w;
  }
  return 1;
}

static int cli_copy_fd_to_new_file(int src_fd, size_t total, const char *dst_path) {
  int dst_fd = open(dst_path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
  if (dst_fd < 0) return 0;
  unsigned char chunk[65536];
  size_t off = 0;
  int ok = 1;
  while (off < total) {
    size_t want = total - off;
    if (want > sizeof(chunk)) want = sizeof(chunk);
    if (!cli_pread_all(src_fd, chunk, want, (off_t)off) ||
        !cli_write_all_fd(dst_fd, chunk, want)) {
      ok = 0;
      break;
    }
    off += want;
  }
  if (close(dst_fd) != 0) ok = 0;
  return ok;
}

static void cli_cleanup_ro_tmpdir(const char *tmpdir) {
  if (!tmpdir || tmpdir[0] == '\0') return;
  static const char *suffixes[] = {
    "/snap.sqlite",
    "/snap.sqlite-wal",
    "/snap.sqlite-shm",
    "/snap.sqlite-journal"
  };
  char p[PATH_MAX + 32];
  for (size_t i = 0; i < sizeof(suffixes) / sizeof(suffixes[0]); i++) {
    if (snprintf(p, sizeof(p), "%s%s", tmpdir, suffixes[i]) < (int)sizeof(p)) {
      unlink(p);
    }
  }
  rmdir(tmpdir);
}

static int cli_quick_check_ok(sqlite3 *db) {
  sqlite3_stmt *st = NULL;
  if (sqlite3_prepare_v2(db, "PRAGMA quick_check(1);", -1, &st, NULL) != SQLITE_OK || !st) {
    return 0;
  }
  int ok = 0;
  if (sqlite3_step(st) == SQLITE_ROW) {
    const unsigned char *txt = sqlite3_column_text(st, 0);
    if (txt && strcmp((const char *)txt, "ok") == 0) {
      ok = 1;
    }
  }
  sqlite3_finalize(st);
  return ok;
}

static int cli_stat_same(const struct stat *a, const struct stat *b) {
#if defined(__APPLE__)
    /* Darwin spells it st_mtimespec (POSIX st_mtim is glibc-only). */
    return a->st_ino == b->st_ino &&
           a->st_size == b->st_size &&
           a->st_mtimespec.tv_sec == b->st_mtimespec.tv_sec &&
           a->st_mtimespec.tv_nsec == b->st_mtimespec.tv_nsec;
#else
    return a->st_ino == b->st_ino &&
           a->st_size == b->st_size &&
           a->st_mtim.tv_sec == b->st_mtim.tv_sec &&
           a->st_mtim.tv_nsec == b->st_mtim.tv_nsec;
#endif
}

int32_t mbt_cli_sql_open(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  int32_t n = path_len < 0 ? 0 : path_len;
  if ((size_t)n >= sizeof(path)) n = (int32_t)(sizeof(path) - 1);
  if (n > 0) memcpy(path, path_buf, (size_t)n);
  path[n] = '\0';
  int slot = -1;
  for (int i = 0; i < CLI_SQL_MAX_DBS; i++) {
    if (g_cli_dbs[i] == NULL) {
      slot = i;
      break;
    }
  }
  if (slot < 0) return -1;
  sqlite3 *db = NULL;
  int rc = sqlite3_open_v2(
    path,
    &db,
    SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
    NULL
  );
  if (rc != SQLITE_OK || !db) {
    if (db) sqlite3_close(db);
    return -1;
  }
  int lock_fd = open(path, O_RDONLY | O_CLOEXEC);
  if (lock_fd < 0) {
    sqlite3_close(db);
    return -1;
  }
  sqlite3_busy_timeout(db, 5000);
  g_cli_dbs[slot] = db;
  g_cli_db_err[slot][0] = '\0';
  snprintf(g_cli_db_paths[slot], sizeof(g_cli_db_paths[slot]), "%s", path);
  g_cli_db_tmpdirs[slot][0] = '\0';
  g_cli_db_mem_bufs[slot] = NULL;
  g_cli_db_lock_fds[slot] = lock_fd;
  g_cli_db_is_rw[slot] = 1;
  return slot;
}

int32_t mbt_cli_sql_open_ro(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  int32_t n = path_len < 0 ? 0 : path_len;
  if ((size_t)n >= sizeof(path)) n = (int32_t)(sizeof(path) - 1);
  if (n > 0) memcpy(path, path_buf, (size_t)n);
  path[n] = '\0';
  int slot = -1;
  for (int i = 0; i < CLI_SQL_MAX_DBS; i++) {
    if (g_cli_dbs[i] == NULL) {
      slot = i;
      break;
    }
  }
  if (slot < 0) return -1;

  // Never call sqlite3_open_v2 on the live `.agentic/` DB path in read-only mode
  // and never use `immutable=1` on a mutable file on disk. Instead, capture an
  // integrity-checked point-in-time snapshot into private `:memory:` (when no
  // non-empty `-wal` exists) or a private 0700 scratch copy under TMPDIR (when
  // an active `-wal` exists). This guarantees BOTH:
  //   1. ZERO filesystem writes/sidecars inside `.agentic/` (P1 #4), and
  //   2. Full snapshot isolation immune to concurrent republish/checkpoint (P1 #2).
  char wal_path[PATH_MAX + 8];
  int wal_path_ok = (snprintf(wal_path, sizeof(wal_path), "%s-wal", path) < (int)sizeof(wal_path));

  for (int attempt = 0; attempt < 8; attempt++) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    if (cli_flock_retry(fd, LOCK_SH) != 0) {
      close(fd);
      return -1;
    }

    struct stat st1, st2, wal1, wal2;
    if (fstat(fd, &st1) != 0 || !S_ISREG(st1.st_mode) ||
        st1.st_size < 100 || st1.st_size > (off_t)(512LL * 1024 * 1024)) {
      (void)cli_flock_retry(fd, LOCK_UN);
      close(fd);
      return -1;
    }

    int has_wal1 = (wal_path_ok && stat(wal_path, &wal1) == 0 && wal1.st_size > 0);
    if (!has_wal1) {
      size_t db_sz = (size_t)st1.st_size;
      unsigned char *buf = (unsigned char *)sqlite3_malloc64((sqlite3_uint64)db_sz);
      if (!buf) {
        (void)cli_flock_retry(fd, LOCK_UN);
        close(fd);
        return -1;
      }
      int read_ok = cli_pread_all(fd, buf, db_sz, 0) &&
                    memcmp(buf, "SQLite format 3\0", 16) == 0;
      unsigned char hdr2[100];
      int stable = read_ok &&
                   fstat(fd, &st2) == 0 &&
                   cli_stat_same(&st1, &st2) &&
                   cli_pread_all(fd, hdr2, sizeof(hdr2), 0) &&
                   memcmp(buf, hdr2, sizeof(hdr2)) == 0 &&
                   !(wal_path_ok && stat(wal_path, &wal2) == 0 && wal2.st_size > 0);
      (void)cli_flock_retry(fd, LOCK_UN);
      close(fd);

      if (!stable) {
        sqlite3_free(buf);
        struct timespec ts = { 0, 5000000L };
        nanosleep(&ts, NULL);
        continue;
      }

      // Patch WAL journal-format bytes (18..19) ONLY in our private RAM snapshot
      // so SQLite's `:memory:` memdb reads it cleanly without WAL sidecars.
      if (buf[18] == 2 && buf[19] == 2) {
        buf[18] = 1;
        buf[19] = 1;
      }

      sqlite3 *db = NULL;
      int rc = sqlite3_open_v2(
        ":memory:",
        &db,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
        NULL
      );
      if (rc != SQLITE_OK || !db) {
        sqlite3_free(buf);
        if (db) sqlite3_close(db);
        return -1;
      }
      rc = sqlite3_deserialize(
        db,
        "main",
        buf,
        (sqlite3_int64)db_sz,
        (sqlite3_int64)db_sz,
        SQLITE_DESERIALIZE_READONLY
      );
      if (rc != SQLITE_OK || !cli_quick_check_ok(db)) {
        sqlite3_close(db);
        sqlite3_free(buf);
        struct timespec ts = { 0, 5000000L };
        nanosleep(&ts, NULL);
        continue;
      }
      sqlite3_busy_timeout(db, 5000);
      sqlite3_exec(db, "PRAGMA query_only = ON;", NULL, NULL, NULL);
      g_cli_dbs[slot] = db;
      g_cli_db_err[slot][0] = '\0';
      g_cli_db_paths[slot][0] = '\0';
      g_cli_db_tmpdirs[slot][0] = '\0';
      g_cli_db_mem_bufs[slot] = buf;
      g_cli_db_lock_fds[slot] = -1;
      g_cli_db_is_rw[slot] = 0;
      return slot;
    } else {
      const char *tmp_base = getenv("TMPDIR");
      if (!tmp_base || tmp_base[0] == '\0' || !mbt_cli_is_writable_dir((const uint8_t *)tmp_base)) {
        tmp_base = "/tmp";
      }
      char tdir[PATH_MAX];
      if (snprintf(tdir, sizeof(tdir), "%s/selune-ro-XXXXXX", tmp_base) >= (int)sizeof(tdir) ||
          !mkdtemp(tdir)) {
        (void)cli_flock_retry(fd, LOCK_UN);
        close(fd);
        return -1;
      }
      char snap_db[PATH_MAX + 32];
      char snap_wal[PATH_MAX + 32];
      int paths_ok =
        snprintf(snap_db, sizeof(snap_db), "%s/snap.sqlite", tdir) < (int)sizeof(snap_db) &&
        snprintf(snap_wal, sizeof(snap_wal), "%s/snap.sqlite-wal", tdir) < (int)sizeof(snap_wal);

      int wal_fd = paths_ok ? open(wal_path, O_RDONLY | O_CLOEXEC) : -1;
      unsigned char wal_hdr1[32], wal_hdr2[32];
      int wal_hdr_ok = wal_fd >= 0 && wal1.st_size >= 32 &&
                       cli_pread_all(wal_fd, wal_hdr1, sizeof(wal_hdr1), 0);
      int copy_ok = wal_hdr_ok &&
                    cli_copy_fd_to_new_file(fd, (size_t)st1.st_size, snap_db) &&
                    cli_copy_fd_to_new_file(wal_fd, (size_t)wal1.st_size, snap_wal);
      int stable = copy_ok &&
                   fstat(fd, &st2) == 0 && cli_stat_same(&st1, &st2) &&
                   stat(wal_path, &wal2) == 0 && cli_stat_same(&wal1, &wal2) &&
                   cli_pread_all(wal_fd, wal_hdr2, sizeof(wal_hdr2), 0) &&
                   memcmp(wal_hdr1, wal_hdr2, sizeof(wal_hdr1)) == 0;
      if (wal_fd >= 0) close(wal_fd);
      (void)cli_flock_retry(fd, LOCK_UN);
      close(fd);

      if (!stable) {
        cli_cleanup_ro_tmpdir(tdir);
        struct timespec ts = { 0, 5000000L };
        nanosleep(&ts, NULL);
        continue;
      }

      sqlite3 *db = NULL;
      int rc = sqlite3_open_v2(
        snap_db,
        &db,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
        NULL
      );
      if (rc != SQLITE_OK || !db || !cli_quick_check_ok(db)) {
        if (db) sqlite3_close(db);
        cli_cleanup_ro_tmpdir(tdir);
        struct timespec ts = { 0, 5000000L };
        nanosleep(&ts, NULL);
        continue;
      }
      sqlite3_busy_timeout(db, 5000);
      sqlite3_exec(db, "PRAGMA query_only = ON;", NULL, NULL, NULL);
      g_cli_dbs[slot] = db;
      g_cli_db_err[slot][0] = '\0';
      g_cli_db_paths[slot][0] = '\0';
      snprintf(g_cli_db_tmpdirs[slot], sizeof(g_cli_db_tmpdirs[slot]), "%s", tdir);
      g_cli_db_mem_bufs[slot] = NULL;
      g_cli_db_lock_fds[slot] = -1;
      g_cli_db_is_rw[slot] = 0;
      return slot;
    }
  }
  return -1;
}

int32_t mbt_cli_sql_close(int32_t db_id) {
  if (db_id < 0 || db_id >= CLI_SQL_MAX_DBS || !g_cli_dbs[db_id]) return -1;
  int lock_fd = -1;
  if (g_cli_db_is_rw[db_id]) {
    lock_fd = g_cli_db_lock_fds[db_id];
    if (lock_fd < 0 || cli_flock_retry(lock_fd, LOCK_EX) != 0) {
      cli_sql_record_err(db_id, "failed to acquire exclusive flock before RW close");
      return SQLITE_BUSY;
    }
  }
  for (int i = 0; i < CLI_SQL_MAX_STMTS; i++) {
    if (g_cli_stmts[i] && g_cli_stmt_db[i] == db_id) {
      sqlite3_finalize(g_cli_stmts[i]);
      g_cli_stmts[i] = NULL;
      g_cli_stmt_db[i] = -1;
    }
  }
  int rc = sqlite3_close(g_cli_dbs[db_id]);
  if (lock_fd >= 0) {
    (void)cli_flock_retry(lock_fd, LOCK_UN);
    close(lock_fd);
  }
  if (g_cli_db_tmpdirs[db_id][0] != '\0') {
    cli_cleanup_ro_tmpdir(g_cli_db_tmpdirs[db_id]);
  }
  if (g_cli_db_mem_bufs[db_id] != NULL) {
    sqlite3_free(g_cli_db_mem_bufs[db_id]);
    g_cli_db_mem_bufs[db_id] = NULL;
  }
  g_cli_dbs[db_id] = NULL;
  g_cli_db_err[db_id][0] = '\0';
  g_cli_db_paths[db_id][0] = '\0';
  g_cli_db_tmpdirs[db_id][0] = '\0';
  g_cli_db_lock_fds[db_id] = -1;
  g_cli_db_is_rw[db_id] = 0;
  return rc;
}

int32_t mbt_cli_sql_exec(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
  if (db_id < 0 || db_id >= CLI_SQL_MAX_DBS || !g_cli_dbs[db_id]) return SQLITE_MISUSE;
  size_t len = sql_len < 0 ? 0 : (size_t)sql_len;
  char *sql = (char *)malloc(len + 1);
  if (!sql) return SQLITE_NOMEM;
  if (len > 0) memcpy(sql, sql_buf, len);
  sql[len] = '\0';
  char *errmsg = NULL;
  int rc = sqlite3_exec(g_cli_dbs[db_id], sql, NULL, NULL, &errmsg);
  free(sql);
  if (errmsg) {
    cli_sql_record_err(db_id, errmsg);
    sqlite3_free(errmsg);
  } else if (rc != SQLITE_OK) {
    cli_sql_record_err(db_id, sqlite3_errmsg(g_cli_dbs[db_id]));
  } else {
    g_cli_db_err[db_id][0] = '\0';
  }
  return rc;
}

int32_t mbt_cli_sql_errmsg(int32_t db_id, uint8_t *out_buf, int32_t out_cap) {
  if (db_id < 0 || db_id >= CLI_SQL_MAX_DBS) return 0;
  const char *msg = g_cli_db_err[db_id];
  if (!msg[0] && g_cli_dbs[db_id]) {
    msg = sqlite3_errmsg(g_cli_dbs[db_id]);
  }
  if (!msg) return 0;
  int32_t len = (int32_t)strlen(msg);
  if (len > out_cap) len = out_cap;
  if (len > 0) memcpy(out_buf, msg, (size_t)len);
  return len;
}

int32_t mbt_cli_sql_changes(int32_t db_id) {
  if (db_id < 0 || db_id >= CLI_SQL_MAX_DBS || !g_cli_dbs[db_id]) return 0;
  return sqlite3_changes(g_cli_dbs[db_id]);
}

int32_t mbt_cli_sql_prepare(int32_t db_id, const uint8_t *sql_buf, int32_t sql_len) {
  if (db_id < 0 || db_id >= CLI_SQL_MAX_DBS || !g_cli_dbs[db_id]) return -SQLITE_MISUSE;
  int slot = -1;
  for (int i = 0; i < CLI_SQL_MAX_STMTS; i++) {
    if (g_cli_stmts[i] == NULL) {
      slot = i;
      break;
    }
  }
  if (slot < 0) return -SQLITE_NOMEM;
  sqlite3_stmt *stmt = NULL;
  int rc = sqlite3_prepare_v2(
    g_cli_dbs[db_id],
    (const char *)sql_buf,
    sql_len,
    &stmt,
    NULL
  );
  if (rc != SQLITE_OK || !stmt) {
    cli_sql_record_err(db_id, sqlite3_errmsg(g_cli_dbs[db_id]));
    if (stmt) sqlite3_finalize(stmt);
    return -(rc > 0 ? rc : 1);
  }
  g_cli_stmts[slot] = stmt;
  g_cli_stmt_db[slot] = db_id;
  return slot;
}

int32_t mbt_cli_sql_bind_text(
  int32_t stmt_id,
  int32_t idx,
  const uint8_t *val_buf,
  int32_t val_len
) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return SQLITE_MISUSE;
  return sqlite3_bind_text(
    g_cli_stmts[stmt_id],
    idx,
    (const char *)val_buf,
    val_len,
    SQLITE_TRANSIENT
  );
}

int32_t mbt_cli_sql_bind_int64(int32_t stmt_id, int32_t idx, int64_t val) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return SQLITE_MISUSE;
  return sqlite3_bind_int64(g_cli_stmts[stmt_id], idx, (sqlite3_int64)val);
}

int32_t mbt_cli_sql_bind_null(int32_t stmt_id, int32_t idx) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return SQLITE_MISUSE;
  return sqlite3_bind_null(g_cli_stmts[stmt_id], idx);
}

int32_t mbt_cli_sql_step(int32_t stmt_id) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return SQLITE_MISUSE;
  int rc = sqlite3_step(g_cli_stmts[stmt_id]);
  if (rc != SQLITE_ROW && rc != SQLITE_DONE) {
    int db_id = g_cli_stmt_db[stmt_id];
    if (db_id >= 0 && db_id < CLI_SQL_MAX_DBS && g_cli_dbs[db_id]) {
      cli_sql_record_err(db_id, sqlite3_errmsg(g_cli_dbs[db_id]));
    }
  }
  return rc;
}

int32_t mbt_cli_sql_col_type(int32_t stmt_id, int32_t col) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return SQLITE_NULL;
  return sqlite3_column_type(g_cli_stmts[stmt_id], col);
}

int32_t mbt_cli_sql_col_bytes(int32_t stmt_id, int32_t col) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return -1;
  if (sqlite3_column_type(g_cli_stmts[stmt_id], col) == SQLITE_NULL) return -1;
  (void)sqlite3_column_text(g_cli_stmts[stmt_id], col);
  return sqlite3_column_bytes(g_cli_stmts[stmt_id], col);
}

int32_t mbt_cli_sql_col_text(
  int32_t stmt_id,
  int32_t col,
  uint8_t *out_buf,
  int32_t out_cap
) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return -1;
  if (sqlite3_column_type(g_cli_stmts[stmt_id], col) == SQLITE_NULL) return -1;
  const unsigned char *txt = sqlite3_column_text(g_cli_stmts[stmt_id], col);
  int32_t n = sqlite3_column_bytes(g_cli_stmts[stmt_id], col);
  if (!txt || n <= 0) return 0;
  if (n > out_cap) n = out_cap;
  memcpy(out_buf, txt, (size_t)n);
  return n;
}

int64_t mbt_cli_sql_col_int64(int32_t stmt_id, int32_t col) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return 0;
  return (int64_t)sqlite3_column_int64(g_cli_stmts[stmt_id], col);
}

int32_t mbt_cli_sql_finalize(int32_t stmt_id) {
  if (stmt_id < 0 || stmt_id >= CLI_SQL_MAX_STMTS || !g_cli_stmts[stmt_id]) return SQLITE_OK;
  int rc = sqlite3_finalize(g_cli_stmts[stmt_id]);
  g_cli_stmts[stmt_id] = NULL;
  g_cli_stmt_db[stmt_id] = -1;
  return rc;
}

// A competing pre-tool hook must not deliver the same warnings twice.
int mbt_cli_watch_lock(const char *path) {
  int fd = open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600);
  if (fd >= 0 && cli_flock_retry(fd, LOCK_EX | LOCK_NB) != 0) {
    close(fd);
    return -1;
  }
  return fd;
}

void mbt_cli_watch_unlock(int fd) {
  close(fd);
}
