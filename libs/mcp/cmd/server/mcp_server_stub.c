#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif

#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <netdb.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/prctl.h>
#endif

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int64_t srv_mono_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

static char *copy_cstr(const uint8_t *blob, int32_t len) {
  if (len < 0) return NULL;
  char *s = (char *)malloc((size_t)len + 1);
  if (!s) return NULL;
  if (len > 0) memcpy(s, blob, (size_t)len);
  s[len] = '\0';
  return s;
}

static char **parse_nul_vec(const uint8_t *blob, int32_t blob_len, int32_t count) {
  if (count <= 0 || blob_len <= 0) return NULL;
  char **vec = (char **)calloc((size_t)count + 1, sizeof(char *));
  if (!vec) return NULL;
  int32_t pos = 0;
  for (int32_t i = 0; i < count; i++) {
    if (pos >= blob_len) { free(vec); return NULL; }
    vec[i] = (char *)(blob + pos);
    while (pos < blob_len && blob[pos] != 0) pos++;
    if (pos >= blob_len) { free(vec); return NULL; }
    pos++;
  }
  vec[count] = NULL;
  return vec;
}

int32_t mbt_mcp_srv_init(void) {
  signal(SIGPIPE, SIG_IGN);
  return (int32_t)getpid();
}

int64_t mbt_mcp_srv_now_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

int32_t mbt_mcp_srv_random_hex(uint8_t *out, int32_t hex_len) {
  if (!out || hex_len <= 0) return 0;
  static const char HEX[] = "0123456789abcdef";
  static uint64_t seq = 0;
  int32_t nbytes = (hex_len + 1) / 2;
  uint8_t raw[64];
  if (nbytes > (int32_t)sizeof(raw)) nbytes = (int32_t)sizeof(raw);
  int got = 0;
  int fd = open("/dev/urandom", O_RDONLY);
  if (fd >= 0) {
    while (got < nbytes) {
      ssize_t r = read(fd, raw + got, (size_t)(nbytes - got));
      if (r <= 0) break;
      got += (int)r;
    }
    close(fd);
  }
  uint64_t st = (uint64_t)srv_mono_ms() ^ ((uint64_t)getpid() << 32) ^ (++seq * 0x9e3779b97f4a7c15ULL);
  for (int i = got; i < nbytes; i++) {
    st ^= st >> 12; st ^= st << 25; st ^= st >> 27;
    raw[i] = (uint8_t)((st * 0x2545F4914F6CDD1DULL) >> 56);
  }
  int32_t written = 0;
  for (int i = 0; i < nbytes && written < hex_len; i++) {
    out[written++] = (uint8_t)HEX[(raw[i] >> 4) & 0xF];
    if (written < hex_len) out[written++] = (uint8_t)HEX[raw[i] & 0xF];
  }
  return written;
}

int32_t mbt_mcp_srv_read_stdin_line_chunk(uint8_t *buf, int32_t cap, int32_t *out_len) {
  *out_len = 0;
  if (!buf || cap <= 0) return -1;
  int32_t n = 0;
  while (n < cap) {
    int c = fgetc(stdin);
    if (c == EOF) {
      if (ferror(stdin)) return -1;
      *out_len = n;
      return n > 0 ? 1 : 0;
    }
    if (c == '\n') {
      *out_len = n;
      return 1;
    }
    buf[n++] = (uint8_t)c;
  }
  *out_len = n;
  return 2;
}

int32_t mbt_mcp_srv_write_fd(int32_t fd, const uint8_t *data, int32_t len) {
  int32_t off = 0;
  while (off < len) {
    ssize_t w = write(fd, data + off, (size_t)(len - off));
    if (w < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    if (w == 0) return -1;
    off += (int32_t)w;
  }
  return 0;
}

int32_t mbt_mcp_srv_tcp_listen(
    const uint8_t *host_blob, int32_t host_len, int32_t port, int32_t *out_port) {
  *out_port = 0;
  if (port < 0 || port > 65535) return -1;
  char *host = copy_cstr(host_blob, host_len);
  if (!host) return -1;
  const char *bind_host = (strcmp(host, "localhost") == 0) ? "127.0.0.1" : host;
  char port_str[16];
  snprintf(port_str, sizeof(port_str), "%d", (int)port);

  struct addrinfo hints, *res = NULL;
  memset(&hints, 0, sizeof(hints));
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_flags = AI_PASSIVE;
  if (getaddrinfo(bind_host[0] ? bind_host : NULL, port_str, &hints, &res) != 0 || !res) {
    free(host);
    return -2;
  }
  int fd = -1;
  for (struct addrinfo *ai = res; ai != NULL; ai = ai->ai_next) {
    int s = socket(ai->ai_family, ai->ai_socktype, ai->ai_protocol);
    if (s < 0) continue;
    int one = 1;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    if (bind(s, ai->ai_addr, ai->ai_addrlen) == 0 && listen(s, 128) == 0) {
      struct sockaddr_storage ss;
      socklen_t slen = sizeof(ss);
      if (getsockname(s, (struct sockaddr *)&ss, &slen) == 0) {
        if (ss.ss_family == AF_INET) {
          *out_port = (int32_t)ntohs(((struct sockaddr_in *)&ss)->sin_port);
        } else if (ss.ss_family == AF_INET6) {
          *out_port = (int32_t)ntohs(((struct sockaddr_in6 *)&ss)->sin6_port);
        }
      }
      fd = s;
      break;
    }
    close(s);
  }
  freeaddrinfo(res);
  free(host);
  return fd >= 0 ? fd : -3;
}

int32_t mbt_mcp_srv_tcp_accept(int32_t listen_fd) {
  for (;;) {
    int cfd = accept(listen_fd, NULL, NULL);
    if (cfd < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    struct timeval tv = {30, 0};
    setsockopt(cfd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(cfd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
    return cfd;
  }
}

int32_t mbt_mcp_srv_tcp_read(int32_t fd, uint8_t *buf, int32_t cap) {
  for (;;) {
    ssize_t r = read(fd, buf, (size_t)cap);
    if (r < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    return (int32_t)r;
  }
}

int32_t mbt_mcp_srv_tcp_close(int32_t fd) {
  if (fd >= 0) {
    shutdown(fd, SHUT_WR);
    /* Graceful lingering drain (RFC 7230 §6.6) so early 401/403/406/413
     * responses are never wiped by a Linux TCP RST from unread request data. */
    uint8_t sink[4096];
    int64_t deadline = srv_mono_ms() + 100;
    size_t drained = 0;
    while (drained < 524288 && srv_mono_ms() < deadline) {
      struct pollfd pfd = {fd, POLLIN, 0};
      int pr = poll(&pfd, 1, 25);
      if (pr <= 0) break;
      ssize_t r = read(fd, sink, sizeof(sink));
      if (r <= 0) break;
      drained += (size_t)r;
    }
    close(fd);
  }
  return 0;
}

int32_t mbt_mcp_srv_exec(
    const uint8_t *argv_blob, int32_t argv_len, int32_t argc,
    const uint8_t *cwd_blob, int32_t cwd_len,
    const uint8_t *env_blob, int32_t env_len, int32_t envc,
    int32_t clear_env, int64_t timeout_ms,
    uint8_t *stdout_buf, int32_t stdout_cap,
    uint8_t *stderr_buf, int32_t stderr_cap,
    int64_t *out_meta) {
  out_meta[0] = -1; out_meta[1] = 0; out_meta[2] = 0; out_meta[3] = 0;
  char **argv = parse_nul_vec(argv_blob, argv_len, argc);
  if (!argv) return -1;
  char **envp = (clear_env && envc > 0) ? parse_nul_vec(env_blob, env_len, envc) : NULL;
  int out_p[2] = {-1, -1}, err_p[2] = {-1, -1};
  if (pipe(out_p) != 0 || pipe(err_p) != 0) {
    if (out_p[0] >= 0) { close(out_p[0]); close(out_p[1]); }
    free(envp); free(argv); return -2;
  }
  pid_t parent_pid = getpid();
  pid_t pid = fork();
  if (pid < 0) {
    close(out_p[0]); close(out_p[1]); close(err_p[0]); close(err_p[1]);
    free(envp); free(argv); return -3;
  }
  if (pid == 0) {
    setsid();
#ifdef __linux__
    prctl(PR_SET_PDEATHSIG, SIGTERM);
    if (getppid() != parent_pid) _exit(143);
#else
    (void)parent_pid;
#endif
    int devnull = open("/dev/null", O_RDONLY);
    if (devnull >= 0) { dup2(devnull, STDIN_FILENO); close(devnull); }
    dup2(out_p[1], STDOUT_FILENO);
    dup2(err_p[1], STDERR_FILENO);
    close(out_p[0]); close(out_p[1]); close(err_p[0]); close(err_p[1]);
    if (cwd_len > 0 && cwd_blob[0] != 0) {
      char *cwd = copy_cstr(cwd_blob, cwd_len);
      if (!cwd || chdir(cwd) != 0) _exit(126);
      free(cwd);
    }
    if (clear_env) {
      char *empty_env[1] = {NULL};
      execve(argv[0], argv, envp ? envp : empty_env);
      _exit(127);
    }
    int32_t epos = 0;
    for (int32_t i = 0; i < envc && epos < env_len; i++) {
      const char *e = (const char *)(env_blob + epos);
      const char *eq = strchr(e, '=');
      if (eq) {
        size_t kl = (size_t)(eq - e);
        char *k = (char *)malloc(kl + 1);
        if (k) { memcpy(k, e, kl); k[kl] = '\0'; setenv(k, eq + 1, 1); free(k); }
      }
      while (epos < env_len && env_blob[epos] != 0) epos++;
      epos++;
    }
    execvp(argv[0], argv);
    _exit(127);
  }
  close(out_p[1]); close(err_p[1]);
  fcntl(out_p[0], F_SETFL, O_NONBLOCK);
  fcntl(err_p[0], F_SETFL, O_NONBLOCK);
  int64_t deadline = srv_mono_ms() + (timeout_ms > 0 ? timeout_ms : 120000);
  int32_t out_n = 0, err_n = 0, timed_out = 0;
  uint8_t sink[4096];
  while (out_p[0] >= 0 || err_p[0] >= 0) {
    int64_t rem = deadline - srv_mono_ms();
    if (rem <= 0) { timed_out = 1; break; }
    struct pollfd fds[2];
    int nfds = 0, oi = -1, ei = -1;
    if (out_p[0] >= 0) { oi = nfds; fds[nfds].fd = out_p[0]; fds[nfds].events = POLLIN; fds[nfds].revents = 0; nfds++; }
    if (err_p[0] >= 0) { ei = nfds; fds[nfds].fd = err_p[0]; fds[nfds].events = POLLIN; fds[nfds].revents = 0; nfds++; }
    int pr = poll(fds, (nfds_t)nfds, (int)(rem > 200 ? 200 : rem));
    if (pr < 0 && errno == EINTR) continue;
    if (pr < 0) break;
    if (oi >= 0 && (fds[oi].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        int32_t room = stdout_cap - out_n;
        ssize_t r = room > 0 ? read(out_p[0], stdout_buf + out_n, (size_t)room) : read(out_p[0], sink, sizeof(sink));
        if (r > 0) { if (room > 0) out_n += (int32_t)r; }
        else if (r == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) { close(out_p[0]); out_p[0] = -1; break; }
        else break;
      }
    }
    if (ei >= 0 && (fds[ei].revents & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        int32_t room = stderr_cap - err_n;
        ssize_t r = room > 0 ? read(err_p[0], stderr_buf + err_n, (size_t)room) : read(err_p[0], sink, sizeof(sink));
        if (r > 0) { if (room > 0) err_n += (int32_t)r; }
        else if (r == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) { close(err_p[0]); err_p[0] = -1; break; }
        else break;
      }
    }
  }
  if (out_p[0] >= 0) close(out_p[0]);
  if (err_p[0] >= 0) close(err_p[0]);
  int st = 0;
  if (timed_out) {
    kill(-pid, SIGKILL); kill(pid, SIGKILL);
    waitpid(pid, &st, 0);
  } else {
    while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
  }
  free(envp); free(argv);
  out_meta[0] = (!timed_out && WIFEXITED(st)) ? (int64_t)WEXITSTATUS(st) : -1;
  out_meta[1] = out_n; out_meta[2] = err_n; out_meta[3] = timed_out;
  return 0;
}

int32_t mbt_mcp_srv_realpath(const uint8_t *p, int32_t plen, uint8_t *out, int32_t cap) {
  char *s = copy_cstr(p, plen);
  if (!s) return -1;
  char resolved[PATH_MAX];
  char *r = realpath(s, resolved);
  free(s);
  if (!r) return -1;
  int32_t n = (int32_t)strlen(r);
  if (n > cap) return -2;
  memcpy(out, r, (size_t)n);
  return n;
}

int32_t mbt_mcp_srv_getcwd(uint8_t *out, int32_t cap) {
  char buf[PATH_MAX];
  if (!getcwd(buf, sizeof(buf))) return -1;
  int32_t n = (int32_t)strlen(buf);
  if (n > cap) return -2;
  memcpy(out, buf, (size_t)n);
  return n;
}

int32_t mbt_mcp_srv_self_exe(uint8_t *out, int32_t cap) {
  char buf[PATH_MAX];
  ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
  if (n <= 0 || n > cap) return -1;
  memcpy(out, buf, (size_t)n);
  return (int32_t)n;
}

int32_t mbt_mcp_srv_path_exists(const uint8_t *p, int32_t plen) {
  char *s = copy_cstr(p, plen);
  if (!s) return 0;
  struct stat st;
  int ok = (stat(s, &st) == 0) ? 1 : 0;
  free(s);
  return ok;
}

int32_t mbt_mcp_srv_is_writable_dir(const uint8_t *p, int32_t plen) {
  char *s = copy_cstr(p, plen);
  if (!s) return 0;
  struct stat st;
  int ok = (stat(s, &st) == 0 && S_ISDIR(st.st_mode) && access(s, W_OK | X_OK) == 0) ? 1 : 0;
  free(s);
  return ok;
}

int32_t mbt_mcp_srv_mkdir_p(const uint8_t *p, int32_t plen, int32_t mode) {
  char *s = copy_cstr(p, plen);
  if (!s) return -1;
  size_t len = strlen(s);
  for (size_t i = 1; i <= len; i++) {
    if (s[i] == '/' || s[i] == '\0') {
      char saved = s[i];
      s[i] = '\0';
      if (s[0] != '\0' && mkdir(s, (mode_t)mode) != 0 && errno != EEXIST) {
        free(s); return -1;
      }
      s[i] = saved;
    }
  }
  free(s);
  return 0;
}

int32_t mbt_mcp_srv_mkdtemp(const uint8_t *tmpl, int32_t tlen, uint8_t *out, int32_t cap) {
  char *s = copy_cstr(tmpl, tlen);
  if (!s) return -1;
  char *r = mkdtemp(s);
  if (!r) { free(s); return -1; }
  int32_t n = (int32_t)strlen(r);
  if (n > cap) { free(s); return -2; }
  memcpy(out, r, (size_t)n);
  free(s);
  return n;
}

int32_t mbt_mcp_srv_write_file_mode(
    const uint8_t *p, int32_t plen, const uint8_t *data, int32_t dlen, int32_t mode) {
  char *s = copy_cstr(p, plen);
  if (!s) return -1;
  int fd = open(s, O_WRONLY | O_CREAT | O_TRUNC, (mode_t)mode);
  free(s);
  if (fd < 0) return -1;
  int rc = mbt_mcp_srv_write_fd(fd, data, dlen);
  close(fd);
  return rc;
}

int32_t mbt_mcp_srv_rename(const uint8_t *a, int32_t alen, const uint8_t *b, int32_t blen) {
  char *sa = copy_cstr(a, alen);
  char *sb = copy_cstr(b, blen);
  if (!sa || !sb) { free(sa); free(sb); return -1; }
  int rc = rename(sa, sb);
  free(sa); free(sb);
  return rc == 0 ? 0 : -1;
}

int32_t mbt_mcp_srv_unlink(const uint8_t *p, int32_t plen) {
  char *s = copy_cstr(p, plen);
  if (!s) return -1;
  int rc = unlink(s);
  free(s);
  return rc == 0 ? 0 : -1;
}

static int rmtree_rec(const char *path) {
  struct stat st;
  if (lstat(path, &st) != 0) return errno == ENOENT ? 0 : -1;
  if (!S_ISDIR(st.st_mode)) return unlink(path) == 0 ? 0 : -1;
  DIR *d = opendir(path);
  if (!d) return -1;
  struct dirent *de;
  while ((de = readdir(d)) != NULL) {
    if (strcmp(de->d_name, ".") == 0 || strcmp(de->d_name, "..") == 0) continue;
    char child[PATH_MAX];
    snprintf(child, sizeof(child), "%s/%s", path, de->d_name);
    rmtree_rec(child);
  }
  closedir(d);
  return rmdir(path) == 0 ? 0 : -1;
}

int32_t mbt_mcp_srv_rmtree(const uint8_t *p, int32_t plen) {
  char *s = copy_cstr(p, plen);
  if (!s) return -1;
  int rc = rmtree_rec(s);
  free(s);
  return rc;
}
