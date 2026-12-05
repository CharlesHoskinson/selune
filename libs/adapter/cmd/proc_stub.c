#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif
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
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static int64_t monotonic_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

static void kill_pg(pid_t pid, int *status_out, int *reaped_out) {
  kill(-pid, SIGTERM);
  kill(pid, SIGTERM);
  for (int i = 0; i < 4; i++) {
    pid_t wp = waitpid(pid, status_out, WNOHANG);
    if (wp == pid) {
      *reaped_out = 1;
      kill(-pid, SIGKILL);
      return;
    }
    struct timespec grace = {0, 5000000L};
    nanosleep(&grace, NULL);
  }
  kill(-pid, SIGKILL);
  kill(pid, SIGKILL);
}

/*
 * Safe synchronous POSIX execvp with strict timeout, process-group kill,
 * exact ENOENT detection, and stdout/stderr capture.
 *
 * out_meta: int64_t[6] ->
 *   [0] exit_code
 *   [1] timed_out (0/1)
 *   [2] stdout_len
 *   [3] stderr_len
 *   [4] duration_ms
 *   [5] missing_tool (0/1)
 */
int32_t adapter_proc_exec(
    const uint8_t *argv_blob,
    int32_t argv_len,
    int32_t argc,
    const uint8_t *cwd_blob,
    int32_t cwd_len,
    int64_t timeout_ms,
    uint8_t *stdout_buf,
    int32_t stdout_cap,
    uint8_t *stderr_buf,
    int32_t stderr_cap,
    int64_t *out_meta) {
  for (int i = 0; i < 6; i++) out_meta[i] = 0;
  out_meta[0] = -1;

  if (argc <= 0 || argv_len <= 0) return -1;

  char **argv = (char **)calloc((size_t)argc + 1, sizeof(char *));
  if (!argv) return -2;

  int32_t pos = 0;
  for (int32_t i = 0; i < argc; i++) {
    if (pos >= argv_len) {
      free(argv);
      return -3;
    }
    argv[i] = (char *)(argv_blob + pos);
    while (pos < argv_len && argv_blob[pos] != 0) pos++;
    if (pos >= argv_len) {
      free(argv);
      return -3;
    }
    pos++;
  }
  argv[argc] = NULL;

  int out_pipe[2] = {-1, -1};
  int err_pipe[2] = {-1, -1};
  int exec_pipe[2] = {-1, -1};
  if (pipe(out_pipe) != 0) {
    free(argv);
    return -4;
  }
  if (pipe(err_pipe) != 0) {
    close(out_pipe[0]);
    close(out_pipe[1]);
    free(argv);
    return -5;
  }
  if (pipe(exec_pipe) != 0) {
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);
    free(argv);
    return -6;
  }
  fcntl(exec_pipe[1], F_SETFD, FD_CLOEXEC);

  int64_t start_ms = monotonic_ms();
  pid_t pid = fork();
  if (pid < 0) {
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);
    close(exec_pipe[0]);
    close(exec_pipe[1]);
    free(argv);
    return -7;
  }

  if (pid == 0) {
    setpgid(0, 0);
    dup2(out_pipe[1], STDOUT_FILENO);
    dup2(err_pipe[1], STDERR_FILENO);
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);
    close(exec_pipe[0]);

    int devnull = open("/dev/null", O_RDONLY);
    if (devnull >= 0) {
      dup2(devnull, STDIN_FILENO);
      close(devnull);
    }

    if (cwd_len > 0 && cwd_blob[0] != 0) {
      if (chdir((const char *)cwd_blob) != 0) {
        int e = errno;
        ssize_t _w = write(exec_pipe[1], &e, sizeof(e));
        (void)_w;
        _exit(126);
      }
    }

    execvp(argv[0], argv);
    int e = errno;
    ssize_t _w = write(exec_pipe[1], &e, sizeof(e));
    (void)_w;
    _exit(e == ENOENT ? 127 : 126);
  }

  setpgid(pid, pid);
  close(out_pipe[1]);
  close(err_pipe[1]);
  close(exec_pipe[1]);

  fcntl(out_pipe[0], F_SETFL, O_NONBLOCK);
  fcntl(err_pipe[0], F_SETFL, O_NONBLOCK);

  int32_t out_len = 0;
  int32_t err_len = 0;
  int out_open = 1;
  int err_open = 1;
  int timed_out = 0;
  int reaped = 0;
  int status = 0;
  int64_t deadline = timeout_ms > 0 ? start_ms + timeout_ms : 0;

  while (out_open || err_open) {
    int wait_ms = 50;
    if (deadline > 0) {
      int64_t rem = deadline - monotonic_ms();
      if (rem <= 0) {
        timed_out = 1;
        kill_pg(pid, &status, &reaped);
        break;
      }
      if (rem < wait_ms) wait_ms = (int)rem;
    }

    struct pollfd fds[2];
    nfds_t nfds = 0;
    if (out_open) {
      fds[nfds].fd = out_pipe[0];
      fds[nfds].events = POLLIN | POLLHUP;
      fds[nfds].revents = 0;
      nfds++;
    }
    if (err_open) {
      fds[nfds].fd = err_pipe[0];
      fds[nfds].events = POLLIN | POLLHUP;
      fds[nfds].revents = 0;
      nfds++;
    }

    int pr = poll(fds, nfds, wait_ms);
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }

    if (out_open) {
      uint8_t tmp[4096];
      for (;;) {
        ssize_t n = read(out_pipe[0], tmp, sizeof(tmp));
        if (n > 0) {
          int32_t copy = (int32_t)n;
          if (out_len + copy > stdout_cap) copy = stdout_cap - out_len;
          if (copy > 0) {
            memcpy(stdout_buf + out_len, tmp, (size_t)copy);
            out_len += copy;
          }
        } else if (n == 0) {
          out_open = 0;
          break;
        } else {
          if (errno == EAGAIN || errno == EWOULDBLOCK) break;
          out_open = 0;
          break;
        }
      }
    }

    if (err_open) {
      uint8_t tmp[4096];
      for (;;) {
        ssize_t n = read(err_pipe[0], tmp, sizeof(tmp));
        if (n > 0) {
          int32_t copy = (int32_t)n;
          if (err_len + copy > stderr_cap) copy = stderr_cap - err_len;
          if (copy > 0) {
            memcpy(stderr_buf + err_len, tmp, (size_t)copy);
            err_len += copy;
          }
        } else if (n == 0) {
          err_open = 0;
          break;
        } else {
          if (errno == EAGAIN || errno == EWOULDBLOCK) break;
          err_open = 0;
          break;
        }
      }
    }

    if (!reaped) {
      pid_t wp = waitpid(pid, &status, WNOHANG);
      if (wp == pid) reaped = 1;
    }
  }

  close(out_pipe[0]);
  close(err_pipe[0]);

  int exec_err = 0;
  ssize_t er = read(exec_pipe[0], &exec_err, sizeof(exec_err));
  close(exec_pipe[0]);

  while (!reaped) {
    if (deadline > 0 && monotonic_ms() >= deadline) {
      timed_out = 1;
      kill_pg(pid, &status, &reaped);
      if (reaped) break;
    }
    pid_t wp = waitpid(pid, &status, WNOHANG);
    if (wp == pid) {
      reaped = 1;
      break;
    }
    if (wp < 0) {
      if (errno == EINTR) continue;
      break;
    }
    struct timespec ts = {0, 5000000L};
    nanosleep(&ts, NULL);
  }

  if (timed_out && !reaped) {
    waitpid(pid, &status, 0);
  }

  int64_t dur = monotonic_ms() - start_ms;
  if (dur < 1) dur = 1;

  int exit_code = -1;
  if (timed_out) {
    exit_code = 124;
  } else if (WIFEXITED(status)) {
    exit_code = WEXITSTATUS(status);
  } else if (WIFSIGNALED(status)) {
    exit_code = 128 + WTERMSIG(status);
  }

  out_meta[0] = (int64_t)exit_code;
  out_meta[1] = timed_out ? 1 : 0;
  out_meta[2] = (int64_t)out_len;
  out_meta[3] = (int64_t)err_len;
  out_meta[4] = dur;
  out_meta[5] = (er == (ssize_t)sizeof(exec_err) && exec_err == ENOENT) ? 1 : 0;

  free(argv);
  return 0;
}

int32_t adapter_proc_realpath(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap) {
  char *in = (char *)malloc((size_t)path_len + 1);
  if (!in) return -1;
  memcpy(in, path_buf, (size_t)path_len);
  in[path_len] = '\0';
  char resolved[PATH_MAX];
  char *r = realpath(in, resolved);
  free(in);
  if (!r) return -1;
  size_t len = strlen(resolved);
  if ((int32_t)len > out_cap) return -2;
  memcpy(out_buf, resolved, len);
  return (int32_t)len;
}

int32_t adapter_proc_which(
    const uint8_t *bin_buf,
    int32_t bin_len,
    uint8_t *out_buf,
    int32_t out_cap) {
  if (bin_len <= 0) return -1;
  char *bin = (char *)malloc((size_t)bin_len + 1);
  if (!bin) return -1;
  memcpy(bin, bin_buf, (size_t)bin_len);
  bin[bin_len] = '\0';

  if (strchr(bin, '/') != NULL) {
    struct stat st;
    if (stat(bin, &st) == 0 && S_ISREG(st.st_mode) && access(bin, X_OK) == 0) {
      size_t len = strlen(bin);
      if ((int32_t)len <= out_cap) {
        memcpy(out_buf, bin, len);
        free(bin);
        return (int32_t)len;
      }
    }
    free(bin);
    return -1;
  }

  const char *path_env = getenv("PATH");
  if (!path_env) path_env = "/usr/bin:/bin";
  char *paths = strdup(path_env);
  if (!paths) {
    free(bin);
    return -1;
  }
  char *saveptr = NULL;
  char *dir = strtok_r(paths, ":", &saveptr);
  while (dir != NULL) {
    char cand[PATH_MAX];
    int n = snprintf(cand, sizeof(cand), "%s/%s", dir, bin);
    if (n > 0 && n < (int)sizeof(cand)) {
      struct stat st;
      if (stat(cand, &st) == 0 && S_ISREG(st.st_mode) && access(cand, X_OK) == 0) {
        if (n <= out_cap) {
          memcpy(out_buf, cand, (size_t)n);
          free(paths);
          free(bin);
          return (int32_t)n;
        }
      }
    }
    dir = strtok_r(NULL, ":", &saveptr);
  }
  free(paths);
  free(bin);
  return -1;
}

int32_t adapter_proc_mkdtemp(
    const uint8_t *prefix_buf,
    int32_t prefix_len,
    uint8_t *out_buf,
    int32_t out_cap) {
  char tmpl[PATH_MAX];
  if (prefix_len + 7 >= (int32_t)sizeof(tmpl)) return -1;
  memcpy(tmpl, prefix_buf, (size_t)prefix_len);
  memcpy(tmpl + prefix_len, "XXXXXX", 7);
  char *res = mkdtemp(tmpl);
  if (!res) return -1;
  size_t len = strlen(res);
  if ((int32_t)len > out_cap) return -2;
  memcpy(out_buf, res, len);
  return (int32_t)len;
}

static int rm_rf_rec(const char *path) {
  struct stat st;
  if (lstat(path, &st) != 0) return 0;
  if (!S_ISDIR(st.st_mode)) return unlink(path);
  DIR *d = opendir(path);
  if (!d) return rmdir(path);
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    char child[PATH_MAX];
    int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
    if (n > 0 && n < (int)sizeof(child)) {
      rm_rf_rec(child);
    }
  }
  closedir(d);
  return rmdir(path);
}

int32_t adapter_proc_rm_rf(const uint8_t *path_buf, int32_t path_len) {
  if (path_len <= 0) return -1;
  char *p = (char *)malloc((size_t)path_len + 1);
  if (!p) return -1;
  memcpy(p, path_buf, (size_t)path_len);
  p[path_len] = '\0';
  int rc = rm_rf_rec(p);
  free(p);
  return rc;
}
