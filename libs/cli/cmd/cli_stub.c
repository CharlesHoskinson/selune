#define _GNU_SOURCE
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
