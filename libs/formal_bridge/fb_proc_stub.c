#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <fcntl.h>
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

static int64_t fb_monotonic_ms(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return 0;
  }
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000L);
}

static char *fb_copy_cstr(const uint8_t *buf, int32_t len) {
  if (len < 0) return NULL;
  char *out = (char *)malloc((size_t)len + 1);
  if (!out) return NULL;
  if (len > 0 && buf != NULL) {
    memcpy(out, buf, (size_t)len);
  }
  out[len] = '\0';
  return out;
}

int32_t fb_file_is_exec(const uint8_t *path_buf, int32_t path_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path || path[0] == '\0') {
    free(path);
    return 0;
  }
  if (strchr(path, '/') != NULL) {
    struct stat st;
    int ok = (stat(path, &st) == 0 && S_ISREG(st.st_mode) && access(path, X_OK) == 0) ? 1 : 0;
    free(path);
    return ok;
  }
  const char *env_path = getenv("PATH");
  if (!env_path || env_path[0] == '\0') {
    free(path);
    return 0;
  }
  size_t name_len = strlen(path);
  const char *p = env_path;
  while (*p != '\0') {
    const char *colon = strchr(p, ':');
    size_t dir_len = colon ? (size_t)(colon - p) : strlen(p);
    if (dir_len > 0) {
      char *cand = (char *)malloc(dir_len + 1 + name_len + 1);
      if (cand) {
        memcpy(cand, p, dir_len);
        cand[dir_len] = '/';
        memcpy(cand + dir_len + 1, path, name_len + 1);
        struct stat st;
        int ok = (stat(cand, &st) == 0 && S_ISREG(st.st_mode) && access(cand, X_OK) == 0);
        free(cand);
        if (ok) {
          free(path);
          return 1;
        }
      }
    }
    if (!colon) break;
    p = colon + 1;
  }
  free(path);
  return 0;
}

int32_t fb_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path || path[0] == '\0') {
    free(path);
    return -1;
  }
  size_t n = strlen(path);
  for (size_t i = 1; i < n; i++) {
    if (path[i] == '/') {
      path[i] = '\0';
      if (mkdir(path, 0755) != 0 && errno != EEXIST) {
        free(path);
        return -1;
      }
      path[i] = '/';
    }
  }
  if (mkdir(path, 0755) != 0 && errno != EEXIST) {
    free(path);
    return -1;
  }
  free(path);
  return 0;
}

int32_t fb_write_file(
    const uint8_t *path_buf,
    int32_t path_len,
    const uint8_t *data_buf,
    int32_t data_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path || data_len < 0) {
    free(path);
    return -1;
  }
  int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  free(path);
  if (fd < 0) {
    return -1;
  }
  int32_t written = 0;
  while (written < data_len) {
    ssize_t n = write(fd, data_buf + written, (size_t)(data_len - written));
    if (n < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    written += (int32_t)n;
  }
  if (close(fd) != 0) {
    return -1;
  }
  return 0;
}

int32_t fb_read_file(
    const uint8_t *path_buf,
    int32_t path_len,
    uint8_t *out_buf,
    int32_t out_cap) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path || out_cap < 0) {
    free(path);
    return -1;
  }
  int fd = open(path, O_RDONLY);
  free(path);
  if (fd < 0) {
    return -1;
  }
  int32_t total = 0;
  while (total < out_cap) {
    ssize_t n = read(fd, out_buf + total, (size_t)(out_cap - total));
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

int32_t fb_unlink(const uint8_t *path_buf, int32_t path_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path) return -1;
  int rc = unlink(path);
  free(path);
  return (rc == 0 || errno == ENOENT) ? 0 : -1;
}

int32_t fb_rmdir(const uint8_t *path_buf, int32_t path_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path) return -1;
  int rc = rmdir(path);
  free(path);
  return (rc == 0 || errno == ENOENT) ? 0 : -1;
}

int32_t fb_getpid(void) {
  return (int32_t)getpid();
}

int32_t fb_file_exists(const uint8_t *path_buf, int32_t path_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path || path[0] == '\0') {
    free(path);
    return 0;
  }
  struct stat st;
  int ok = (stat(path, &st) == 0 && S_ISREG(st.st_mode)) ? 1 : 0;
  free(path);
  return ok;
}

void fb_exit(int32_t code) {
  fflush(stdout);
  fflush(stderr);
  exit((int)code);
}

int32_t fb_write_stderr(const uint8_t *buf, int32_t len) {
  if (!buf || len <= 0) return 0;
  int32_t written = 0;
  while (written < len) {
    ssize_t n = write(STDERR_FILENO, buf + written, (size_t)(len - written));
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    written += (int32_t)n;
  }
  return written;
}

int32_t fb_utc_iso8601(uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap < 21) return -1;
  time_t now = time(NULL);
  struct tm utc;
  if (gmtime_r(&now, &utc) == NULL) {
    return -1;
  }
  int n = snprintf(
      (char *)out_buf,
      (size_t)out_cap,
      "%04d-%02d-%02dT%02d:%02d:%02dZ",
      utc.tm_year + 1900,
      utc.tm_mon + 1,
      utc.tm_mday,
      utc.tm_hour,
      utc.tm_min,
      utc.tm_sec);
  return (n > 0 && n < out_cap) ? (int32_t)n : -1;
}

static void fb_set_nonblock(int fd) {
  int flags = fcntl(fd, F_GETFL, 0);
  if (flags >= 0) {
    (void)fcntl(fd, F_SETFL, flags | O_NONBLOCK);
  }
}

/*
 * Executes argv[0..argc-1] packed as NUL-terminated UTF-8 strings inside argv_blob.
 * Never invokes a shell. Captures stdout and stderr into caller-supplied buffers
 * with wall-clock timeout enforcement.
 * out_meta layout (length >= 5):
 *   out_meta[0] = exit_code (-1 if signaled or exec failed)
 *   out_meta[1] = stdout_bytes_captured
 *   out_meta[2] = stderr_bytes_captured
 *   out_meta[3] = timed_out (1 if timed out, 0 otherwise)
 *   out_meta[4] = exec_errno (0 on success, errno from child execvp failure)
 */
int32_t fb_exec_argv(
    const uint8_t *argv_blob,
    int32_t argv_len,
    int32_t argc,
    int64_t timeout_ms,
    uint8_t *stdout_buf,
    int32_t stdout_cap,
    uint8_t *stderr_buf,
    int32_t stderr_cap,
    int64_t *out_meta) {
  if (!argv_blob || argv_len <= 0 || argc <= 0 || !out_meta) {
    return -1;
  }
  out_meta[0] = -1;
  out_meta[1] = 0;
  out_meta[2] = 0;
  out_meta[3] = 0;
  out_meta[4] = 0;

  char *blob_copy = (char *)malloc((size_t)argv_len + 1);
  char **argv = (char **)calloc((size_t)argc + 1, sizeof(char *));
  if (!blob_copy || !argv) {
    free(blob_copy);
    free(argv);
    return -1;
  }
  memcpy(blob_copy, argv_blob, (size_t)argv_len);
  blob_copy[argv_len] = '\0';

  int32_t offset = 0;
  for (int32_t i = 0; i < argc; i++) {
    if (offset >= argv_len) {
      free(blob_copy);
      free(argv);
      return -1;
    }
    argv[i] = blob_copy + offset;
    size_t slen = strlen(argv[i]);
    offset += (int32_t)slen + 1;
  }
  argv[argc] = NULL;

  int out_pipe[2] = { -1, -1 };
  int err_pipe[2] = { -1, -1 };
  int exec_pipe[2] = { -1, -1 };
  if (pipe(out_pipe) != 0 || pipe(err_pipe) != 0 || pipe(exec_pipe) != 0) {
    if (out_pipe[0] >= 0) { close(out_pipe[0]); close(out_pipe[1]); }
    if (err_pipe[0] >= 0) { close(err_pipe[0]); close(err_pipe[1]); }
    if (exec_pipe[0] >= 0) { close(exec_pipe[0]); close(exec_pipe[1]); }
    free(blob_copy);
    free(argv);
    return -1;
  }
  (void)fcntl(exec_pipe[1], F_SETFD, FD_CLOEXEC);

  pid_t pid = fork();
  if (pid < 0) {
    close(out_pipe[0]); close(out_pipe[1]);
    close(err_pipe[0]); close(err_pipe[1]);
    close(exec_pipe[0]); close(exec_pipe[1]);
    free(blob_copy);
    free(argv);
    return -1;
  }

  if (pid == 0) {
    (void)setpgid(0, 0);
    int devnull = open("/dev/null", O_RDONLY);
    if (devnull >= 0) {
      (void)dup2(devnull, STDIN_FILENO);
      close(devnull);
    }
    (void)dup2(out_pipe[1], STDOUT_FILENO);
    (void)dup2(err_pipe[1], STDERR_FILENO);
    close(out_pipe[0]); close(out_pipe[1]);
    close(err_pipe[0]); close(err_pipe[1]);
    close(exec_pipe[0]);

    execvp(argv[0], argv);
    int err = errno;
    ssize_t ignored = write(exec_pipe[1], &err, sizeof(err));
    (void)ignored;
    close(exec_pipe[1]);
    _exit(127);
  }

  close(out_pipe[1]);
  close(err_pipe[1]);
  close(exec_pipe[1]);
  fb_set_nonblock(out_pipe[0]);
  fb_set_nonblock(err_pipe[0]);

  int64_t deadline = (timeout_ms > 0) ? (fb_monotonic_ms() + timeout_ms) : 0;
  int out_open = 1;
  int err_open = 1;
  int32_t out_len = 0;
  int32_t err_len = 0;
  int timed_out = 0;
  uint8_t drain[1024];

  while (out_open || err_open) {
    struct pollfd pfds[2];
    nfds_t nfds = 0;
    int out_idx = -1;
    int err_idx = -1;
    if (out_open) {
      out_idx = (int)nfds;
      pfds[nfds].fd = out_pipe[0];
      pfds[nfds].events = POLLIN | POLLHUP;
      pfds[nfds].revents = 0;
      nfds++;
    }
    if (err_open) {
      err_idx = (int)nfds;
      pfds[nfds].fd = err_pipe[0];
      pfds[nfds].events = POLLIN | POLLHUP;
      pfds[nfds].revents = 0;
      nfds++;
    }

    int poll_timeout = 100;
    if (deadline > 0) {
      int64_t rem = deadline - fb_monotonic_ms();
      if (rem <= 0) {
        timed_out = 1;
        (void)kill(-pid, SIGKILL);
        (void)kill(pid, SIGKILL);
        break;
      }
      if (rem < poll_timeout) {
        poll_timeout = (int)rem;
      }
    }

    int prc = poll(pfds, nfds, poll_timeout);
    if (prc < 0) {
      if (errno == EINTR) continue;
      break;
    }

    if (out_idx >= 0 && (pfds[out_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        ssize_t n = read(out_pipe[0], drain, sizeof(drain));
        if (n > 0) {
          if (stdout_buf && out_len < stdout_cap) {
            int32_t copy_n = (int32_t)n;
            if (out_len + copy_n > stdout_cap) {
              copy_n = stdout_cap - out_len;
            }
            memcpy(stdout_buf + out_len, drain, (size_t)copy_n);
            out_len += copy_n;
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

    if (err_idx >= 0 && (pfds[err_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        ssize_t n = read(err_pipe[0], drain, sizeof(drain));
        if (n > 0) {
          if (stderr_buf && err_len < stderr_cap) {
            int32_t copy_n = (int32_t)n;
            if (err_len + copy_n > stderr_cap) {
              copy_n = stderr_cap - err_len;
            }
            memcpy(stderr_buf + err_len, drain, (size_t)copy_n);
            err_len += copy_n;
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
  }

  close(out_pipe[0]);
  close(err_pipe[0]);

  int exec_err = 0;
  ssize_t er_n = read(exec_pipe[0], &exec_err, sizeof(exec_err));
  if (er_n != (ssize_t)sizeof(exec_err)) {
    exec_err = 0;
  }
  close(exec_pipe[0]);

  int status = 0;
  while (waitpid(pid, &status, 0) < 0) {
    if (errno == EINTR) continue;
    status = 0;
    break;
  }

  int64_t exit_code = -1;
  if (exec_err == 0) {
    if (WIFEXITED(status)) {
      exit_code = (int64_t)WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
      exit_code = -(int64_t)WTERMSIG(status);
    }
  }

  out_meta[0] = exit_code;
  out_meta[1] = (int64_t)out_len;
  out_meta[2] = (int64_t)err_len;
  out_meta[3] = (int64_t)timed_out;
  out_meta[4] = (int64_t)exec_err;

  free(blob_copy);
  free(argv);
  return 0;
}

int32_t fb_getenv(
    const uint8_t *name_buf,
    int32_t name_len,
    uint8_t *out_buf,
    int32_t out_cap) {
  if (!name_buf || name_len <= 0 || !out_buf || out_cap <= 0) {
    return 0;
  }
  char *name = fb_copy_cstr(name_buf, name_len);
  if (!name) return 0;
  const char *val = getenv(name);
  free(name);
  if (!val || val[0] == '\0') return 0;
  size_t len = strlen(val);
  if (len > (size_t)out_cap) len = (size_t)out_cap;
  memcpy(out_buf, val, len);
  return (int32_t)len;
}

int32_t fb_dir_is_writable(const uint8_t *path_buf, int32_t path_len) {
  char *path = fb_copy_cstr(path_buf, path_len);
  if (!path || path[0] == '\0') {
    free(path);
    return 0;
  }
  struct stat st;
  int ok = (stat(path, &st) == 0 && S_ISDIR(st.st_mode) && access(path, W_OK | X_OK) == 0) ? 1 : 0;
  free(path);
  return ok;
}
