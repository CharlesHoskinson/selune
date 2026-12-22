#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif

#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int64_t monotonic_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

int64_t mbt_mcp_monotonic_ms(void) {
  return monotonic_ms();
}

/* ---------- Background process tracking + atexit safety net ---------- */

#define MAX_BG_PIDS 64
static pid_t g_bg_pids[MAX_BG_PIDS];
static int g_atexit_registered = 0;

static void kill_process_group_grace(pid_t pid, int64_t grace_ms, int *status_out, int *reaped_out) {
  if (pid <= 0) return;
  kill(-pid, SIGTERM);
  kill(pid, SIGTERM);
  int64_t deadline = monotonic_ms() + (grace_ms > 0 ? grace_ms : 200);
  while (monotonic_ms() < deadline) {
    int st = 0;
    pid_t wp = waitpid(pid, &st, WNOHANG);
    if (wp == pid) {
      if (status_out) *status_out = st;
      if (reaped_out) *reaped_out = 1;
      kill(-pid, SIGKILL);
      return;
    }
    if (wp < 0 && errno != EINTR) {
      if (reaped_out) *reaped_out = 1;
      return;
    }
    struct timespec nap = {0, 10000000L}; /* 10ms */
    nanosleep(&nap, NULL);
  }
  kill(-pid, SIGKILL);
  kill(pid, SIGKILL);
  int st = 0;
  for (int i = 0; i < 50; i++) {
    pid_t wp = waitpid(pid, &st, WNOHANG);
    if (wp == pid || (wp < 0 && errno != EINTR)) {
      if (status_out) *status_out = st;
      if (reaped_out) *reaped_out = 1;
      return;
    }
    struct timespec nap = {0, 10000000L};
    nanosleep(&nap, NULL);
  }
}

static void cleanup_all_bg_children(void) {
  for (int i = 0; i < MAX_BG_PIDS; i++) {
    pid_t pid = g_bg_pids[i];
    if (pid > 0) {
      g_bg_pids[i] = 0;
      kill_process_group_grace(pid, 500, NULL, NULL);
    }
  }
}

static void track_bg_pid(pid_t pid) {
  if (!g_atexit_registered) {
    atexit(cleanup_all_bg_children);
    g_atexit_registered = 1;
  }
  for (int i = 0; i < MAX_BG_PIDS; i++) {
    if (g_bg_pids[i] == 0) {
      g_bg_pids[i] = pid;
      return;
    }
  }
}

static void untrack_bg_pid(pid_t pid) {
  for (int i = 0; i < MAX_BG_PIDS; i++) {
    if (g_bg_pids[i] == pid) {
      g_bg_pids[i] = 0;
    }
  }
}

/* ---------- Helper: parse NUL-separated strings into char** ---------- */

static char **parse_nul_vec(const uint8_t *blob, int32_t blob_len, int32_t count) {
  if (count <= 0 || blob_len <= 0) return NULL;
  char **vec = (char **)calloc((size_t)count + 1, sizeof(char *));
  if (!vec) return NULL;
  int32_t pos = 0;
  for (int32_t i = 0; i < count; i++) {
    if (pos >= blob_len) {
      free(vec);
      return NULL;
    }
    vec[i] = (char *)(blob + pos);
    while (pos < blob_len && blob[pos] != 0) pos++;
    if (pos >= blob_len) {
      free(vec);
      return NULL;
    }
    pos++;
  }
  vec[count] = NULL;
  return vec;
}

static void apply_env_blob(const uint8_t *env_blob, int32_t env_len, int32_t envc) {
  int32_t epos = 0;
  for (int32_t i = 0; i < envc && epos < env_len; i++) {
    const char *entry = (const char *)(env_blob + epos);
    if (entry[0] == '!' && entry[1] != '\0') {
      unsetenv(entry + 1);
    } else {
      const char *eq = strchr(entry, '=');
      if (eq != NULL) {
        size_t klen = (size_t)(eq - entry);
        char *key = (char *)malloc(klen + 1);
        if (key) {
          memcpy(key, entry, klen);
          key[klen] = '\0';
          setenv(key, eq + 1, 1);
          free(key);
        }
      }
    }
    while (epos < env_len && env_blob[epos] != 0) epos++;
    epos++;
  }
}

static char *copy_cstr(const uint8_t *blob, int32_t len) {
  if (len < 0) return NULL;
  char *s = (char *)malloc((size_t)len + 1);
  if (!s) return NULL;
  if (len > 0) memcpy(s, blob, (size_t)len);
  s[len] = '\0';
  return s;
}

/* ---------- Bidirectional synchronous POSIX exec with stdin/stdout/stderr ---------- */

int32_t mbt_mcp_exec_stdio(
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
  out_meta[5] = 0;
  for (int i = 0; i < 16; i++) out_meta[6 + i] = -1;

  char **argv = parse_nul_vec(argv_blob, argv_len, argc);
  if (!argv) return -1;

  int in_pipe[2] = {-1, -1};
  int out_pipe[2] = {-1, -1};
  int err_pipe[2] = {-1, -1};
  if (stdin_len > 0 && pipe(in_pipe) != 0) {
    free(argv);
    return -2;
  }
  if (pipe(out_pipe) != 0) {
    if (in_pipe[0] >= 0) close(in_pipe[0]);
    if (in_pipe[1] >= 0) close(in_pipe[1]);
    free(argv);
    return -3;
  }
  if (pipe(err_pipe) != 0) {
    if (in_pipe[0] >= 0) close(in_pipe[0]);
    if (in_pipe[1] >= 0) close(in_pipe[1]);
    close(out_pipe[0]);
    close(out_pipe[1]);
    free(argv);
    return -4;
  }

  int64_t start_ms = monotonic_ms();
  pid_t pid = fork();
  if (pid < 0) {
    if (in_pipe[0] >= 0) close(in_pipe[0]);
    if (in_pipe[1] >= 0) close(in_pipe[1]);
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);
    free(argv);
    return -5;
  }

  if (pid == 0) {
    setpgid(0, 0);
    if (stdin_len > 0) {
      dup2(in_pipe[0], STDIN_FILENO);
      close(in_pipe[0]);
      close(in_pipe[1]);
    } else {
      int devnull = open("/dev/null", O_RDONLY);
      if (devnull >= 0) {
        dup2(devnull, STDIN_FILENO);
        close(devnull);
      }
    }
    dup2(out_pipe[1], STDOUT_FILENO);
    dup2(err_pipe[1], STDERR_FILENO);
    close(out_pipe[0]);
    close(out_pipe[1]);
    close(err_pipe[0]);
    close(err_pipe[1]);

    if (cwd_len > 0 && cwd_blob[0] != 0) {
      char *cwd = copy_cstr(cwd_blob, cwd_len);
      if (!cwd || chdir(cwd) != 0) _exit(126);
      free(cwd);
    }
    apply_env_blob(env_blob, env_len, envc);
    execvp(argv[0], argv);
    _exit(127);
  }

  setpgid(pid, pid);
  if (in_pipe[0] >= 0) close(in_pipe[0]);
  close(out_pipe[1]);
  close(err_pipe[1]);

  int in_open = (stdin_len > 0 && in_pipe[1] >= 0) ? 1 : 0;
  if (in_open) fcntl(in_pipe[1], F_SETFL, O_NONBLOCK);
  fcntl(out_pipe[0], F_SETFL, O_NONBLOCK);
  fcntl(err_pipe[0], F_SETFL, O_NONBLOCK);

  int32_t in_pos = 0;
  int32_t out_n = 0;
  int32_t err_n = 0;
  int32_t frame_n = 0;
  int out_open = 1;
  int err_open = 1;
  int timed_out = 0;
  int status = 0;
  int reaped = 0;
  int64_t deadline = timeout_ms > 0 ? (start_ms + timeout_ms) : 0;

  /* Ignore SIGPIPE while writing stdin to a child that may exit early. */
  void (*old_sigpipe)(int) = signal(SIGPIPE, SIG_IGN);

  while (in_open || out_open || err_open) {
    struct pollfd pfds[3];
    nfds_t nfds = 0;
    int in_idx = -1, out_idx = -1, err_idx = -1;
    if (in_open) {
      in_idx = (int)nfds;
      pfds[nfds].fd = in_pipe[1];
      pfds[nfds].events = POLLOUT;
      nfds++;
    }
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
        kill_process_group_grace(pid, 100, &status, &reaped);
        break;
      }
      if (rem < poll_ms) poll_ms = (int)rem;
    }

    int pr = poll(pfds, nfds, poll_ms);
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }

    if (in_idx >= 0 && (pfds[in_idx].revents & (POLLOUT | POLLERR | POLLHUP))) {
      for (;;) {
        if (in_pos >= stdin_len) {
          close(in_pipe[1]);
          in_pipe[1] = -1;
          in_open = 0;
          break;
        }
        ssize_t w = write(in_pipe[1], stdin_blob + in_pos, (size_t)(stdin_len - in_pos));
        if (w > 0) {
          in_pos += (int32_t)w;
          if (in_pos >= stdin_len) {
            close(in_pipe[1]);
            in_pipe[1] = -1;
            in_open = 0;
            break;
          }
        } else if (w < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
          break;
        } else {
          close(in_pipe[1]);
          in_pipe[1] = -1;
          in_open = 0;
          break;
        }
      }
    }

    uint8_t sink[1024];
    if (out_idx >= 0 && (pfds[out_idx].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        int32_t prev_out = out_n;
        ssize_t n = (out_n < stdout_cap)
                        ? read(out_pipe[0], stdout_buf + out_n, (size_t)(stdout_cap - out_n))
                        : read(out_pipe[0], sink, sizeof(sink));
        if (n > 0) {
          int64_t now_rel = monotonic_ms() - start_ms;
          const uint8_t *chunk = (prev_out < stdout_cap) ? (stdout_buf + prev_out) : sink;
          for (ssize_t k = 0; k < n; k++) {
            if (chunk[k] == '\n') {
              if (frame_n < 16) out_meta[6 + frame_n] = now_rel;
              frame_n++;
            }
          }
          if (out_n < stdout_cap) out_n += (int32_t)n;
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
        ssize_t n = (err_n < stderr_cap)
                        ? read(err_pipe[0], stderr_buf + err_n, (size_t)(stderr_cap - err_n))
                        : read(err_pipe[0], sink, sizeof(sink));
        if (n > 0) {
          if (err_n < stderr_cap) err_n += (int32_t)n;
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

  signal(SIGPIPE, old_sigpipe);
  if (in_pipe[1] >= 0) close(in_pipe[1]);
  close(out_pipe[0]);
  close(err_pipe[0]);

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
      kill_process_group_grace(pid, 100, &status, &reaped);
      if (reaped) break;
    }
    if (timed_out) {
      while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
      reaped = 1;
      break;
    }
    struct timespec nap = {0, 5000000L};
    nanosleep(&nap, NULL);
  }
  if (timed_out) kill(-pid, SIGKILL);
  free(argv);

  int exit_code = -1;
  if (WIFEXITED(status)) {
    exit_code = WEXITSTATUS(status);
  } else if (WIFSIGNALED(status)) {
    exit_code = 128 + WTERMSIG(status);
  }

  out_meta[0] = (int64_t)exit_code;
  out_meta[1] = (int64_t)timed_out;
  out_meta[2] = (int64_t)out_n;
  out_meta[3] = (int64_t)err_n;
  out_meta[4] = monotonic_ms() - start_ms;
  out_meta[5] = (int64_t)frame_n;
  return 0;
}

/* ---------- Background server process spawn / stop / status ---------- */

int32_t mbt_mcp_spawn_bg(
    const uint8_t *argv_blob,
    int32_t argv_len,
    int32_t argc,
    const uint8_t *cwd_blob,
    int32_t cwd_len,
    const uint8_t *env_blob,
    int32_t env_len,
    int32_t envc,
    const uint8_t *log_path_blob,
    int32_t log_path_len) {
  char **argv = parse_nul_vec(argv_blob, argv_len, argc);
  if (!argv) return -1;

  char *log_path = (log_path_len > 0) ? copy_cstr(log_path_blob, log_path_len) : NULL;

  pid_t pid = fork();
  if (pid < 0) {
    free(log_path);
    free(argv);
    return -2;
  }

  if (pid == 0) {
    setpgid(0, 0);
    int devnull = open("/dev/null", O_RDONLY);
    if (devnull >= 0) {
      dup2(devnull, STDIN_FILENO);
      close(devnull);
    }
    int logfd = -1;
    if (log_path && log_path[0] != '\0') {
      logfd = open(log_path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    }
    if (logfd < 0) {
      logfd = open("/dev/null", O_WRONLY);
    }
    if (logfd >= 0) {
      dup2(logfd, STDOUT_FILENO);
      dup2(logfd, STDERR_FILENO);
      close(logfd);
    }
    if (cwd_len > 0 && cwd_blob[0] != 0) {
      char *cwd = copy_cstr(cwd_blob, cwd_len);
      if (!cwd || chdir(cwd) != 0) _exit(126);
      free(cwd);
    }
    apply_env_blob(env_blob, env_len, envc);
    execvp(argv[0], argv);
    _exit(127);
  }

  setpgid(pid, pid);
  track_bg_pid(pid);
  free(log_path);
  free(argv);
  return (int32_t)pid;
}

int32_t mbt_mcp_stop_bg(int32_t pid, int64_t grace_ms) {
  if (pid <= 0) return 0;
  untrack_bg_pid((pid_t)pid);
  int status = 0;
  int reaped = 0;
  kill_process_group_grace((pid_t)pid, grace_ms, &status, &reaped);
  return reaped ? 0 : -1;
}

int32_t mbt_mcp_is_alive_bg(int32_t pid) {
  if (pid <= 0) return 0;
  int status = 0;
  pid_t wp = waitpid((pid_t)pid, &status, WNOHANG);
  if (wp == 0) return 1;
  if (wp == (pid_t)pid) untrack_bg_pid((pid_t)pid);
  return 0;
}

/* ---------- Ephemeral TCP loopback port & HTTP/1.1 client ---------- */

int32_t mbt_mcp_free_port(void) {
  int fd = socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) return -1;
  struct sockaddr_in addr;
  memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  addr.sin_port = 0;
  if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
    close(fd);
    return -2;
  }
  socklen_t len = sizeof(addr);
  if (getsockname(fd, (struct sockaddr *)&addr, &len) != 0) {
    close(fd);
    return -3;
  }
  int32_t port = (int32_t)ntohs(addr.sin_port);
  close(fd);
  return port;
}

typedef struct {
  uint8_t *data;
  size_t len;
  size_t cap;
} DynBuf;

static int dynbuf_append(DynBuf *b, const uint8_t *src, size_t n, size_t max_cap) {
  if (n == 0) return 0;
  if (b->len + n > max_cap) return -1;
  if (b->len + n > b->cap) {
    size_t ncap = b->cap == 0 ? 4096 : b->cap;
    while (ncap < b->len + n) ncap *= 2;
    if (ncap > max_cap) ncap = max_cap;
    uint8_t *p = (uint8_t *)realloc(b->data, ncap);
    if (!p) return -1;
    b->data = p;
    b->cap = ncap;
  }
  memcpy(b->data + b->len, src, n);
  b->len += n;
  return 0;
}

static int find_header_end(const uint8_t *data, size_t len, size_t *pos_out) {
  if (len < 4) return 0;
  for (size_t i = 0; i + 3 < len; i++) {
    if (data[i] == '\r' && data[i + 1] == '\n' && data[i + 2] == '\r' && data[i + 3] == '\n') {
      *pos_out = i;
      return 1;
    }
  }
  return 0;
}

static int header_contains_chunked(const uint8_t *hdrs, size_t len) {
  size_t i = 0;
  while (i < len) {
    size_t line_end = i;
    while (line_end < len && hdrs[line_end] != '\n') line_end++;
    size_t line_len = line_end - i;
    if (line_len > 0 && hdrs[i + line_len - 1] == '\r') line_len--;
    if (line_len >= 18 && strncasecmp((const char *)(hdrs + i), "transfer-encoding:", 18) == 0) {
      /* Search case-insensitively for "chunked" in this header line */
      for (size_t j = 18; j + 7 <= line_len; j++) {
        if (strncasecmp((const char *)(hdrs + i + j), "chunked", 7) == 0) {
          return 1;
        }
      }
    }
    i = (line_end < len) ? line_end + 1 : len;
  }
  return 0;
}

static int64_t header_content_length(const uint8_t *hdrs, size_t len) {
  size_t i = 0;
  while (i < len) {
    size_t line_end = i;
    while (line_end < len && hdrs[line_end] != '\n') line_end++;
    size_t line_len = line_end - i;
    if (line_len > 0 && hdrs[i + line_len - 1] == '\r') line_len--;
    if (line_len >= 15 && strncasecmp((const char *)(hdrs + i), "content-length:", 15) == 0) {
      size_t j = 15;
      while (j < line_len && (hdrs[i + j] == ' ' || hdrs[i + j] == '\t')) j++;
      int64_t val = 0;
      int any = 0;
      while (j < line_len && hdrs[i + j] >= '0' && hdrs[i + j] <= '9') {
        val = val * 10 + (hdrs[i + j] - '0');
        any = 1;
        j++;
      }
      if (any) return val;
    }
    i = (line_end < len) ? line_end + 1 : len;
  }
  return -1;
}

static int decode_chunked_body(const uint8_t *raw, size_t raw_len, DynBuf *out, size_t max_cap) {
  size_t pos = 0;
  while (pos < raw_len) {
    size_t line_end = pos;
    while (line_end + 1 < raw_len && !(raw[line_end] == '\r' && raw[line_end + 1] == '\n')) {
      line_end++;
    }
    if (line_end + 1 >= raw_len) return -1;
    /* Parse hex chunk length before optional ';' */
    size_t chunk_len = 0;
    int any = 0;
    for (size_t k = pos; k < line_end; k++) {
      uint8_t c = raw[k];
      if (c == ';' || c == ' ' || c == '\t') break;
      size_t d;
      if (c >= '0' && c <= '9') d = (size_t)(c - '0');
      else if (c >= 'a' && c <= 'f') d = (size_t)(c - 'a' + 10);
      else if (c >= 'A' && c <= 'F') d = (size_t)(c - 'A' + 10);
      else return -1;
      chunk_len = (chunk_len << 4) | d;
      any = 1;
    }
    if (!any) return -1;
    pos = line_end + 2;
    if (chunk_len == 0) {
      return 0;
    }
    if (pos + chunk_len > raw_len) return -1;
    if (dynbuf_append(out, raw + pos, chunk_len, max_cap) != 0) return -1;
    pos += chunk_len;
    if (pos + 1 < raw_len && raw[pos] == '\r' && raw[pos + 1] == '\n') {
      pos += 2;
    }
  }
  return 0;
}

/*
 * Perform an HTTP/1.1 request to 127.0.0.1:<port>.
 * headers_blob: raw CRLF-terminated extra header lines ("Key: Value\r\n..."), may be empty.
 * out_meta: [http_status, hdrs_len, body_len, truncated_flag]
 */
int32_t mbt_mcp_http_request(
    int32_t port,
    const uint8_t *method_blob,
    int32_t method_len,
    const uint8_t *path_blob,
    int32_t path_len,
    const uint8_t *headers_blob,
    int32_t headers_len,
    const uint8_t *body_blob,
    int32_t body_len,
    int64_t timeout_ms,
    uint8_t *resp_hdrs_buf,
    int32_t resp_hdrs_cap,
    uint8_t *resp_body_buf,
    int32_t resp_body_cap,
    int64_t *out_meta) {
  out_meta[0] = 0;
  out_meta[1] = 0;
  out_meta[2] = 0;
  out_meta[3] = 0;

  if (port <= 0 || port > 65535 || method_len <= 0 || path_len <= 0) return -1;

  int fd = socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) return -2;
  fcntl(fd, F_SETFL, O_NONBLOCK);

  struct sockaddr_in addr;
  memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  addr.sin_port = htons((uint16_t)port);

  int64_t deadline = monotonic_ms() + (timeout_ms > 0 ? timeout_ms : 30000);
  int cr = connect(fd, (struct sockaddr *)&addr, sizeof(addr));
  if (cr < 0 && errno != EINPROGRESS) {
    close(fd);
    return -3;
  }
  if (cr < 0) {
    for (;;) {
      int64_t rem = deadline - monotonic_ms();
      if (rem <= 0) {
        close(fd);
        return -4;
      }
      struct pollfd pfd = {fd, POLLOUT, 0};
      int pr = poll(&pfd, 1, (int)(rem > 1000 ? 1000 : rem));
      if (pr < 0) {
        if (errno == EINTR) continue;
        close(fd);
        return -5;
      }
      if (pr > 0) {
        int so_err = 0;
        socklen_t slen = sizeof(so_err);
        if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &so_err, &slen) != 0 || so_err != 0) {
          close(fd);
          return -6;
        }
        break;
      }
    }
  }

  /* Build HTTP/1.1 request head */
  DynBuf req = {NULL, 0, 0};
  const size_t max_req = 16 * 1024 * 1024;
  char head_prefix[256];
  char *method_str = copy_cstr(method_blob, method_len);
  char *path_str = copy_cstr(path_blob, path_len);
  if (!method_str || !path_str) {
    free(method_str);
    free(path_str);
    close(fd);
    return -7;
  }

  int include_cl = (body_len > 0) || (strcasecmp(method_str, "POST") == 0);
  int n;
  if (include_cl) {
    n = snprintf(
        head_prefix,
        sizeof(head_prefix),
        "%s %s HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nConnection: close\r\nContent-Length: %d\r\n",
        method_str,
        path_str,
        (int)port,
        (int)body_len);
  } else {
    n = snprintf(
        head_prefix,
        sizeof(head_prefix),
        "%s %s HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nConnection: close\r\n",
        method_str,
        path_str,
        (int)port);
  }
  free(method_str);
  free(path_str);

  if (n <= 0 || (size_t)n >= sizeof(head_prefix) ||
      dynbuf_append(&req, (const uint8_t *)head_prefix, (size_t)n, max_req) != 0 ||
      dynbuf_append(&req, headers_blob, (size_t)(headers_len > 0 ? headers_len : 0), max_req) != 0 ||
      dynbuf_append(&req, (const uint8_t *)"\r\n", 2, max_req) != 0 ||
      dynbuf_append(&req, body_blob, (size_t)(body_len > 0 ? body_len : 0), max_req) != 0) {
    free(req.data);
    close(fd);
    return -8;
  }

  /* Send request; if peer responds early (e.g. HTTP 413) and resets/closes write side,
   * still proceed to read the response! */
  size_t sent = 0;
  while (sent < req.len) {
    int64_t rem = deadline - monotonic_ms();
    if (rem <= 0) {
      free(req.data);
      close(fd);
      return -9;
    }
    struct pollfd pfd = {fd, POLLOUT, 0};
    int pr = poll(&pfd, 1, (int)(rem > 500 ? 500 : rem));
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (pr == 0) continue;
    ssize_t w = send(fd, req.data + sent, req.len - sent, MSG_NOSIGNAL);
    if (w > 0) {
      sent += (size_t)w;
    } else if (w < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) {
      continue;
    } else {
      /* EPIPE / ECONNRESET: server likely sent early error response (e.g. 413). Read it! */
      break;
    }
  }
  free(req.data);

  /* Read response until EOF or deadline */
  DynBuf raw_resp = {NULL, 0, 0};
  const size_t max_resp = 16 * 1024 * 1024;
  uint8_t tmp[8192];
  for (;;) {
    int64_t rem = deadline - monotonic_ms();
    if (rem <= 0) {
      free(raw_resp.data);
      close(fd);
      return -10;
    }
    struct pollfd pfd = {fd, POLLIN | POLLHUP, 0};
    int pr = poll(&pfd, 1, (int)(rem > 500 ? 500 : rem));
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (pr == 0) continue;
    ssize_t r = recv(fd, tmp, sizeof(tmp), 0);
    if (r > 0) {
      if (dynbuf_append(&raw_resp, tmp, (size_t)r, max_resp) != 0) {
        free(raw_resp.data);
        close(fd);
        return -11;
      }
    } else if (r == 0) {
      break;
    } else {
      if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) continue;
      /* If we already received bytes before ECONNRESET (e.g. after 413), parse them! */
      if (raw_resp.len > 0) break;
      free(raw_resp.data);
      close(fd);
      return -12;
    }
  }
  close(fd);

  size_t hdr_end = 0;
  if (!find_header_end(raw_resp.data, raw_resp.len, &hdr_end)) {
    free(raw_resp.data);
    return -13;
  }

  /* Parse status line: HTTP/1.x <NNN> ... */
  size_t first_crlf = 0;
  while (first_crlf < hdr_end && raw_resp.data[first_crlf] != '\r') first_crlf++;
  const char *sline = (const char *)raw_resp.data;
  const char *sp = (const char *)memchr(sline, ' ', first_crlf);
  if (!sp || (size_t)(sp - sline + 4) > first_crlf) {
    free(raw_resp.data);
    return -14;
  }
  int status_code = 0;
  for (int i = 1; i <= 3; i++) {
    char c = sp[i];
    if (c < '0' || c > '9') {
      free(raw_resp.data);
      return -15;
    }
    status_code = status_code * 10 + (c - '0');
  }

  size_t hdrs_start = (first_crlf + 2 <= hdr_end) ? (first_crlf + 2) : hdr_end;
  size_t hdrs_len = hdr_end - hdrs_start;
  const uint8_t *hdrs_ptr = raw_resp.data + hdrs_start;

  size_t body_start = hdr_end + 4;
  size_t raw_body_len = (body_start <= raw_resp.len) ? (raw_resp.len - body_start) : 0;
  const uint8_t *raw_body_ptr = raw_resp.data + body_start;

  DynBuf decoded = {NULL, 0, 0};
  const uint8_t *final_body = raw_body_ptr;
  size_t final_body_len = raw_body_len;

  if (header_contains_chunked(hdrs_ptr, hdrs_len)) {
    if (decode_chunked_body(raw_body_ptr, raw_body_len, &decoded, max_resp) != 0) {
      free(decoded.data);
      free(raw_resp.data);
      return -16;
    }
    final_body = decoded.data;
    final_body_len = decoded.len;
  } else {
    int64_t cl = header_content_length(hdrs_ptr, hdrs_len);
    if (cl >= 0 && (size_t)cl < final_body_len) {
      final_body_len = (size_t)cl;
    }
  }

  int truncated = 0;
  size_t copy_hdrs = hdrs_len;
  if ((int32_t)copy_hdrs > resp_hdrs_cap) {
    copy_hdrs = (size_t)resp_hdrs_cap;
    truncated = 1;
  }
  if (copy_hdrs > 0) memcpy(resp_hdrs_buf, hdrs_ptr, copy_hdrs);

  size_t copy_body = final_body_len;
  if ((int32_t)copy_body > resp_body_cap) {
    copy_body = (size_t)resp_body_cap;
    truncated = 1;
  }
  if (copy_body > 0 && final_body != NULL) memcpy(resp_body_buf, final_body, copy_body);

  free(decoded.data);
  free(raw_resp.data);

  out_meta[0] = (int64_t)status_code;
  out_meta[1] = (int64_t)copy_hdrs;
  out_meta[2] = (int64_t)copy_body;
  out_meta[3] = (int64_t)truncated;
  return 0;
}

/* ---------- Filesystem & OS utilities ---------- */

int32_t mbt_mcp_sleep_ms(int64_t ms) {
  if (ms <= 0) return 0;
  struct timespec req;
  req.tv_sec = (time_t)(ms / 1000LL);
  req.tv_nsec = (long)((ms % 1000LL) * 1000000LL);
  while (nanosleep(&req, &req) < 0 && errno == EINTR) {}
  return 0;
}

int32_t mbt_mcp_is_dir_writable(const uint8_t *path_blob, int32_t path_len) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return 0;
  struct stat st;
  int ok = (stat(p, &st) == 0 && S_ISDIR(st.st_mode) && access(p, W_OK | X_OK) == 0) ? 1 : 0;
  free(p);
  return ok;
}

int32_t mbt_mcp_path_exists(const uint8_t *path_blob, int32_t path_len) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return 0;
  struct stat st;
  int ok = (lstat(p, &st) == 0) ? 1 : 0;
  free(p);
  return ok;
}

int32_t mbt_mcp_mkdtemp(const uint8_t *tmpl_blob, int32_t tmpl_len, uint8_t *out_buf, int32_t out_cap) {
  char *tmpl = copy_cstr(tmpl_blob, tmpl_len);
  if (!tmpl) return -1;
  char *res = mkdtemp(tmpl);
  if (!res) {
    free(tmpl);
    return -2;
  }
  size_t n = strlen(res);
  if ((int32_t)n > out_cap) {
    rmdir(res);
    free(tmpl);
    return -3;
  }
  memcpy(out_buf, res, n);
  free(tmpl);
  return (int32_t)n;
}

static int mkdir_p_c(const char *path, mode_t mode) {
  if (!path || path[0] == '\0') return -1;
  char tmp[PATH_MAX];
  size_t len = strlen(path);
  if (len >= sizeof(tmp)) return -1;
  memcpy(tmp, path, len + 1);
  if (len > 1 && tmp[len - 1] == '/') tmp[len - 1] = '\0';
  for (char *p = tmp + 1; *p; p++) {
    if (*p == '/') {
      *p = '\0';
      if (mkdir(tmp, mode) != 0 && errno != EEXIST) return -1;
      *p = '/';
    }
  }
  if (mkdir(tmp, mode) != 0 && errno != EEXIST) return -1;
  return 0;
}

int32_t mbt_mcp_mkdir_p(const uint8_t *path_blob, int32_t path_len, int32_t mode) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return -1;
  int rc = mkdir_p_c(p, (mode_t)mode);
  free(p);
  return rc;
}

int32_t mbt_mcp_chmod(const uint8_t *path_blob, int32_t path_len, int32_t mode) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return -1;
  int rc = chmod(p, (mode_t)mode);
  free(p);
  return rc == 0 ? 0 : -1;
}

int32_t mbt_mcp_symlink(
    const uint8_t *target_blob,
    int32_t target_len,
    const uint8_t *link_blob,
    int32_t link_len) {
  char *target = copy_cstr(target_blob, target_len);
  char *linkp = copy_cstr(link_blob, link_len);
  if (!target || !linkp) {
    free(target);
    free(linkp);
    return -1;
  }
  int rc = symlink(target, linkp);
  free(target);
  free(linkp);
  return rc == 0 ? 0 : -1;
}

int32_t mbt_mcp_unlink(const uint8_t *path_blob, int32_t path_len) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return -1;
  int rc = unlink(p);
  int ok = (rc == 0 || errno == ENOENT) ? 0 : -1;
  free(p);
  return ok;
}

/* Safe recursive remove: uses lstat ONLY, NEVER follows symlinks, restores u+rwx on RO dirs. */
static int rmtree_c(const char *path) {
  struct stat st;
  if (lstat(path, &st) != 0) {
    return (errno == ENOENT) ? 0 : -1;
  }
  if (!S_ISDIR(st.st_mode)) {
    return unlink(path) == 0 ? 0 : -1;
  }
  chmod(path, 0700);
  DIR *d = opendir(path);
  if (!d) return -1;
  int rc = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    size_t plen = strlen(path);
    size_t nlen = strlen(ent->d_name);
    char *child = (char *)malloc(plen + 1 + nlen + 1);
    if (!child) {
      rc = -1;
      break;
    }
    memcpy(child, path, plen);
    child[plen] = '/';
    memcpy(child + plen + 1, ent->d_name, nlen + 1);
    if (rmtree_c(child) != 0) rc = -1;
    free(child);
  }
  closedir(d);
  if (rmdir(path) != 0) rc = -1;
  return rc;
}

int32_t mbt_mcp_rmtree(const uint8_t *path_blob, int32_t path_len) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return -1;
  int rc = rmtree_c(p);
  free(p);
  return rc;
}

static int is_ignored_name(const char *name, char **ignores, int32_t ignore_count) {
  for (int32_t i = 0; i < ignore_count; i++) {
    if (strcmp(name, ignores[i]) == 0) return 1;
  }
  return 0;
}

static int copy_file_c(const char *src, const char *dst, mode_t mode) {
  int in_fd = open(src, O_RDONLY);
  if (in_fd < 0) return -1;
  int out_fd = open(dst, O_WRONLY | O_CREAT | O_TRUNC, mode & 0777);
  if (out_fd < 0) {
    close(in_fd);
    return -1;
  }
  uint8_t buf[16384];
  int rc = 0;
  for (;;) {
    ssize_t r = read(in_fd, buf, sizeof(buf));
    if (r == 0) break;
    if (r < 0) {
      if (errno == EINTR) continue;
      rc = -1;
      break;
    }
    ssize_t off = 0;
    while (off < r) {
      ssize_t w = write(out_fd, buf + off, (size_t)(r - off));
      if (w < 0) {
        if (errno == EINTR) continue;
        rc = -1;
        break;
      }
      off += w;
    }
    if (rc != 0) break;
  }
  close(in_fd);
  if (close(out_fd) != 0) rc = -1;
  if (rc == 0) chmod(dst, mode & 0777);
  return rc;
}

static int copytree_c(const char *src, const char *dst, char **ignores, int32_t ignore_count) {
  struct stat st;
  if (lstat(src, &st) != 0) return -1;
  if (!S_ISDIR(st.st_mode)) return -1;
  if (mkdir_p_c(dst, 0755) != 0) return -1;

  DIR *d = opendir(src);
  if (!d) return -1;
  int rc = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
    if (is_ignored_name(ent->d_name, ignores, ignore_count)) continue;

    size_t slen = strlen(src), dlen = strlen(dst), nlen = strlen(ent->d_name);
    char *s_child = (char *)malloc(slen + 1 + nlen + 1);
    char *d_child = (char *)malloc(dlen + 1 + nlen + 1);
    if (!s_child || !d_child) {
      free(s_child);
      free(d_child);
      rc = -1;
      break;
    }
    memcpy(s_child, src, slen);
    s_child[slen] = '/';
    memcpy(s_child + slen + 1, ent->d_name, nlen + 1);
    memcpy(d_child, dst, dlen);
    d_child[dlen] = '/';
    memcpy(d_child + dlen + 1, ent->d_name, nlen + 1);

    struct stat cst;
    if (lstat(s_child, &cst) != 0) {
      rc = -1;
    } else if (S_ISDIR(cst.st_mode)) {
      if (copytree_c(s_child, d_child, ignores, ignore_count) != 0) rc = -1;
    } else if (S_ISLNK(cst.st_mode)) {
      char link_target[PATH_MAX];
      ssize_t lr = readlink(s_child, link_target, sizeof(link_target) - 1);
      if (lr < 0) {
        rc = -1;
      } else {
        link_target[lr] = '\0';
        if (symlink(link_target, d_child) != 0) rc = -1;
      }
    } else if (S_ISREG(cst.st_mode)) {
      if (copy_file_c(s_child, d_child, cst.st_mode) != 0) rc = -1;
    }

    free(s_child);
    free(d_child);
    if (rc != 0) break;
  }
  closedir(d);
  return rc;
}

int32_t mbt_mcp_copytree(
    const uint8_t *src_blob,
    int32_t src_len,
    const uint8_t *dst_blob,
    int32_t dst_len,
    const uint8_t *ignore_blob,
    int32_t ignore_len,
    int32_t ignore_count) {
  char *src = copy_cstr(src_blob, src_len);
  char *dst = copy_cstr(dst_blob, dst_len);
  if (!src || !dst) {
    free(src);
    free(dst);
    return -1;
  }
  char **ignores = NULL;
  if (ignore_count > 0) {
    ignores = parse_nul_vec(ignore_blob, ignore_len, ignore_count);
    if (!ignores) {
      free(src);
      free(dst);
      return -2;
    }
  }
  int rc = copytree_c(src, dst, ignores, ignore_count);
  free(ignores);
  free(src);
  free(dst);
  return rc;
}

int32_t mbt_mcp_realpath(const uint8_t *path_blob, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
  char *p = copy_cstr(path_blob, path_len);
  if (!p) return -1;
  char resolved[PATH_MAX];
  char *r = realpath(p, resolved);
  free(p);
  if (!r) return -2;
  size_t n = strlen(r);
  if ((int32_t)n > out_cap) return -3;
  memcpy(out_buf, r, n);
  return (int32_t)n;
}

int32_t mbt_mcp_self_exe(uint8_t *out_buf, int32_t out_cap) {
  char buf[PATH_MAX];
  ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
  if (n <= 0) return -1;
  if ((int32_t)n > out_cap) return -2;
  memcpy(out_buf, buf, (size_t)n);
  return (int32_t)n;
}

int32_t mbt_mcp_getcwd(uint8_t *out_buf, int32_t out_cap) {
  char buf[PATH_MAX];
  if (!getcwd(buf, sizeof(buf))) return -1;
  size_t n = strlen(buf);
  if ((int32_t)n > out_cap) return -2;
  memcpy(out_buf, buf, n);
  return (int32_t)n;
}
