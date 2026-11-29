#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static int64_t monotonic_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

/*
 * Terminate an entire child process group cleanly: SIGTERM -> short grace poll -> SIGKILL.
 * Ensures grandchildren spawned by the child are killed too (P1-06 / C13).
 */
static void kill_process_group(pid_t pid, int *status_out, int *reaped_out) {
  kill(-pid, SIGTERM);
  kill(pid, SIGTERM);
  for (int i = 0; i < 4; i++) {
    pid_t wp = waitpid(pid, status_out, WNOHANG);
    if (wp == pid) {
      *reaped_out = 1;
      /* Still SIGKILL any stray grandchildren in the process group. */
      kill(-pid, SIGKILL);
      return;
    }
    struct timespec grace = {0, 5000000L}; /* 5ms */
    nanosleep(&grace, NULL);
  }
  kill(-pid, SIGKILL);
  kill(pid, SIGKILL);
}

/*
 * Safe synchronous POSIX execvp with timeout and stdout/stderr capture.
 * Zero shell invocation (no command injection).
 *
 * argv_blob: NUL-separated strings of length argv_len, count = argc (>= 1)
 * cwd_blob:  NUL-terminated path (or empty string if cwd_len == 0)
 * env_blob:  NUL-separated "KEY=VAL" pairs, count = envc
 * out_meta:  int64_t[5] -> [exit_code, timed_out(0/1), stdout_len, stderr_len, duration_ms]
 */
int32_t mbt_host_exec(
    const uint8_t *argv_blob,
    int32_t argv_len,
    int32_t argc,
    const uint8_t *cwd_blob,
    int32_t cwd_len,
    const uint8_t *env_blob,
    int32_t env_len,
    int32_t envc,
    int64_t timeout_ms,
    uint8_t *stdout_buf,
    int32_t stdout_cap,
    uint8_t *stderr_buf,
    int32_t stderr_cap,
    int64_t *out_meta) {
  out_meta[0] = -1;
  out_meta[1] = 0;
  out_meta[2] = 0;
  out_meta[3] = 0;
  out_meta[4] = 0;

  if (argc <= 0 || argv_len <= 0) {
    return -1;
  }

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

  int64_t start_ms = monotonic_ms();
  pid_t pid = fork();
  if (pid < 0) {
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);
    free(argv);
    return -6;
  }

  if (pid == 0) {
    /* Put child into its own process group so timeout kills the entire tree (P1-06 / C13). */
    setpgid(0, 0);

    /* Child process */
    dup2(out_pipe[1], STDOUT_FILENO);
    dup2(err_pipe[1], STDERR_FILENO);
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);

    int devnull = open("/dev/null", O_RDONLY);
    if (devnull >= 0) {
      dup2(devnull, STDIN_FILENO);
      close(devnull);
    }

    if (cwd_len > 0 && cwd_blob[0] != 0) {
      if (chdir((const char *)cwd_blob) != 0) {
        _exit(126);
      }
    }

    int32_t epos = 0;
    for (int32_t i = 0; i < envc && epos < env_len; i++) {
      const char *kv = (const char *)(env_blob + epos);
      const char *eq = strchr(kv, '=');
      if (eq != NULL) {
        size_t klen = (size_t)(eq - kv);
        char *key = (char *)malloc(klen + 1);
        if (key) {
          memcpy(key, kv, klen);
          key[klen] = '\0';
          setenv(key, eq + 1, 1);
          free(key);
        }
      }
      while (epos < env_len && env_blob[epos] != 0) epos++;
      epos++;
    }

    execvp(argv[0], argv);
    _exit(127);
  }

  /* Parent process: mirror setpgid(pid, pid) to avoid parent/child race. */
  setpgid(pid, pid);
  close(out_pipe[1]);
  close(err_pipe[1]);
  fcntl(out_pipe[0], F_SETFL, O_NONBLOCK);
  fcntl(err_pipe[0], F_SETFL, O_NONBLOCK);

  int32_t out_n = 0;
  int32_t err_n = 0;
  int out_open = 1;
  int err_open = 1;
  int timed_out = 0;
  int status = 0;
  int reaped = 0;
  int64_t deadline = timeout_ms > 0 ? (start_ms + timeout_ms) : 0;

  while (out_open || err_open) {
    struct pollfd pfds[2];
    nfds_t nfds = 0;
    int out_idx = -1, err_idx = -1;
    if (out_open) {
      out_idx = (int)nfds;
      pfds[nfds].fd = out_pipe[0];
      pfds[nfds].events = POLLIN | POLLHUP;
      nfds++;
    }
    if (err_open) {
      err_idx = (int)nfds;
      pfds[nfds].fd = err_pipe[0];
      pfds[nfds].events = POLLIN | POLLHUP;
      nfds++;
    }

    int poll_ms = 20;
    if (deadline > 0) {
      int64_t rem = deadline - monotonic_ms();
      if (rem <= 0) {
        timed_out = 1;
        kill_process_group(pid, &status, &reaped);
        break;
      }
      if (rem < poll_ms) poll_ms = (int)rem;
    }

    int pr = poll(pfds, nfds, poll_ms);
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }

    uint8_t sink[1024];
    if (out_idx >= 0 && (pfds[out_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        ssize_t n;
        if (out_n < stdout_cap) {
          n = read(out_pipe[0], stdout_buf + out_n, (size_t)(stdout_cap - out_n));
        } else {
          n = read(out_pipe[0], sink, sizeof(sink));
        }
        if (n > 0) {
          if (out_n < stdout_cap) {
            out_n += (int32_t)n;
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
        ssize_t n;
        if (err_n < stderr_cap) {
          n = read(err_pipe[0], stderr_buf + err_n, (size_t)(stderr_cap - err_n));
        } else {
          n = read(err_pipe[0], sink, sizeof(sink));
        }
        if (n > 0) {
          if (err_n < stderr_cap) {
            err_n += (int32_t)n;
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

  /*
   * Track the deadline THROUGH child exit even after stdout/stderr pipes close!
   * Prevents a child that closes its pipes and keeps running from hanging waitpid (P1-06 / C13).
   */
  while (!reaped) {
    pid_t wp = waitpid(pid, &status, WNOHANG);
    if (wp == pid) {
      reaped = 1;
      break;
    }
    if (wp < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (!timed_out && deadline > 0 && monotonic_ms() >= deadline) {
      timed_out = 1;
      kill_process_group(pid, &status, &reaped);
      if (reaped) break;
    }
    if (timed_out) {
      /* Process group already SIGKILLed; block briefly to reap zombie. */
      while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
      reaped = 1;
      break;
    }
    struct timespec nap = {0, 5000000L}; /* 5ms */
    nanosleep(&nap, NULL);
  }
  /* Always ensure any lingering grandchildren in the child's process group are cleaned up on timeout. */
  if (timed_out) {
    kill(-pid, SIGKILL);
  }
  free(argv);

  int exit_code = -1;
  if (WIFEXITED(status)) {
    exit_code = WEXITSTATUS(status);
  } else if (WIFSIGNALED(status)) {
    exit_code = 128 + WTERMSIG(status);
  }

  int64_t duration_ms = monotonic_ms() - start_ms;
  if (duration_ms < 0) {
    duration_ms = 0;
  }

  out_meta[0] = (int64_t)exit_code;
  out_meta[1] = (int64_t)timed_out;
  out_meta[2] = (int64_t)out_n;
  out_meta[3] = (int64_t)err_n;
  out_meta[4] = duration_ms;
  return 0;
}

/*
 * Terminate an external child process group cleanly: SIGTERM -> grace -> SIGKILL.
 * Refuses to signal invalid PGIDs or the caller's own process group.
 */
int32_t mbt_host_kill_pg(int32_t pgid) {
  if (pgid <= 1 || pgid == (int32_t)getpgrp()) {
    return -1;
  }
  if (kill(-(pid_t)pgid, SIGTERM) != 0 && errno == ESRCH) {
    return 0;
  }
  for (int i = 0; i < 4; i++) {
    if (kill(-(pid_t)pgid, 0) != 0 && errno == ESRCH) {
      return 0;
    }
    struct timespec grace = {0, 5000000L}; /* 5ms */
    nanosleep(&grace, NULL);
  }
  kill(-(pid_t)pgid, SIGKILL);
  return 0;
}

int32_t mbt_host_has_setsid(void) {
  return access("/usr/bin/setsid", X_OK) == 0 ? 1 : 0;
}
