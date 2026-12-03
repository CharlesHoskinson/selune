/*
 * Minimal C11 POSIX syscall layer for hoskinson/silverfire_mt (<= 350 LOC TCB).
 * Spawns isolated workers via posix_spawn + exec over nonblocking SOCK_CLOEXEC
 * AF_UNIX socketpairs. Single-threaded, no raw unexec'd cloning, MSG_NOSIGNAL
 * socket writes (preserves host SIGPIPE), strict deadlines, strict waitpid reap.
 */
#define _GNU_SOURCE

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define SFMT_MAX_PATH 1024
#define SFMT_MAX_POLL_FDS 64
#define SFMT_WORKER_FD 3
#define SFMT_EXEC_STAGE_FD 4
#define SFMT_WIRE_MAGIC 0x53464D54U
#define SFMT_WIRE_VERSION 1U
#define SFMT_WIRE_HEADER_BYTES 32
#define SFMT_WIRE_MAX_FRAME_BYTES 4194304U
#define SFMT_WIRE_READY_PAYLOAD_BYTES 72U
#define SFMT_WIRE_MIN_OP_KIND 1U
#define SFMT_WIRE_MAX_OP_KIND 8U

/* Canonical per-worker pidfd reap dispositions (`R1-09`). */
#define SFMT_REAP_CONFIRMED_EXITED        1
#define SFMT_REAP_RETRYABLE_STILL_RUNNING 2
#define SFMT_REAP_OWNERSHIP_LOST          3
#define SFMT_REAP_FLAG_ALLOW_SIGKILL      1
#define SFMT_PIDFD_LOST                   (-2)
#if defined(__GNUC__) || defined(__clang__)
#define SFMT_PARENT_SEC __attribute__((section(".text.sfmt_parent")))
#else
#define SFMT_PARENT_SEC
#endif

#if !defined(__linux__) || !defined(SO_DOMAIN) || !defined(SO_PEERCRED) || \
    !defined(SYS_pidfd_open) || !defined(SYS_pidfd_send_signal)
#error "silverfire_mt requires Linux SO_DOMAIN, SO_PEERCRED, pidfd_open, and pidfd_send_signal (B-08, R1-09)"
#endif

static int32_t sfmt_validate_bootstrap_identity(
    int32_t expected_ppid, int32_t actual_ppid, int32_t sock_domain,
    int32_t sock_type, int32_t has_peercred, int32_t peer_pid,
    uid_t peer_uid, uid_t self_uid) {
  if (expected_ppid <= 0 || actual_ppid <= 0) return -EINVAL;
  if (actual_ppid != expected_ppid) return -EPERM;
  if (sock_domain != AF_UNIX || sock_type != SOCK_STREAM) return -ENOTSOCK;
  if (!has_peercred) return -EPERM;
  if (peer_pid <= 0 || peer_pid != expected_ppid) return -EPERM;
  if (peer_uid == (uid_t)-1 || self_uid == (uid_t)-1 || peer_uid != self_uid) {
    return -EACCES;
  }
  return 0;
}

static int32_t sfmt_validate_owned_fd_state(
    int32_t fd, int32_t fd_flags, int32_t sock_domain, int32_t sock_type,
    int32_t has_peercred, int32_t peer_pid, int32_t self_pid,
    uid_t peer_uid, uid_t self_uid) {
  if (fd < 0) return -EBADF;
  if (fd_flags < 0 || (fd_flags & FD_CLOEXEC) == 0) return -EPERM;
  if (sock_domain != AF_UNIX || sock_type != SOCK_STREAM) return -ENOTSOCK;
  if (!has_peercred) return -EPERM;
  if (self_pid <= 0 || peer_pid <= 0 || peer_pid != self_pid) return -EPERM;
  if (peer_uid == (uid_t)-1 || self_uid == (uid_t)-1 || peer_uid != self_uid) {
    return -EACCES;
  }
  return 0;
}

static int32_t sfmt_classify_pidfd_reap_disposition(
    int32_t pidfd, int32_t wait_rc, int32_t exited_pid, int32_t wait_errno) {
  if (pidfd < 0) return SFMT_REAP_OWNERSHIP_LOST;
  if (wait_rc == 0) {
    return exited_pid > 0 ? SFMT_REAP_CONFIRMED_EXITED
                          : SFMT_REAP_RETRYABLE_STILL_RUNNING;
  }
  if (wait_errno == EINTR) return SFMT_REAP_RETRYABLE_STILL_RUNNING;
  if (wait_errno == ECHILD || wait_errno == EBADF ||
      wait_errno == EINVAL || wait_errno == ESRCH) {
    return SFMT_REAP_OWNERSHIP_LOST;
  }
  return SFMT_REAP_RETRYABLE_STILL_RUNNING;
}

static int32_t sfmt_validate_reap_summary(
    int32_t expected_live, int32_t reaped, int32_t ownership_lost,
    int32_t still_running, int32_t err_seen) {
  if (expected_live < 0 || reaped < 0 || ownership_lost < 0 || still_running < 0) {
    return -EINVAL;
  }
  if (err_seen < 0) return err_seen;
  if (ownership_lost > 0) return -ECHILD;
  if (still_running > 0) return -EAGAIN;
  if (reaped != expected_live) return -ECHILD;
  return reaped;
}

static int32_t sfmt_validate_nb_span(
    int32_t fd, const void *buf, int32_t cap, int32_t off, int32_t len) {
  if (fd < 0 || !buf || cap <= 0 || off < 0 || len <= 0) return -1;
  if (off > INT32_MAX - len) return -1;
  if (off + len > cap) return -1;
  return 0;
}

static inline uint16_t sfmt_read_u16_le(const uint8_t *p) {
  return (uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

static inline uint32_t sfmt_read_u32_le(const uint8_t *p) {
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
         ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static int32_t sfmt_validate_ipc_header_bounds(
    uint32_t magic, uint16_t version, uint16_t msg_type, uint32_t op_kind,
    uint32_t start_slot, uint32_t item_count, uint32_t payload_len,
    uint32_t max_frame_bytes) {
  if (magic != SFMT_WIRE_MAGIC || version != SFMT_WIRE_VERSION) return -1;
  if (msg_type < 1U || msg_type > 5U) return -1;
  if (start_slot > 0x7FFFFFFFU || item_count > 0x7FFFFFFFU) return -1;
  if (start_slot > 0x7FFFFFFFU - item_count) return -1;
  if (payload_len > max_frame_bytes || payload_len > SFMT_WIRE_MAX_FRAME_BYTES) return -1;
  if (msg_type == 1U &&
      (op_kind != 0U || payload_len != SFMT_WIRE_READY_PAYLOAD_BYTES)) {
    return -1;
  }
  if ((msg_type == 2U || msg_type == 3U) &&
      (op_kind < SFMT_WIRE_MIN_OP_KIND || op_kind > SFMT_WIRE_MAX_OP_KIND)) {
    return -1;
  }
  if (msg_type == 4U && (op_kind != 0U || payload_len != 0U || item_count != 0U)) {
    return -1;
  }
  if (msg_type == 5U && op_kind != 0U) return -1;
  return 0;
}

/*
 * Live C11 IPC wire-header validator invoked directly from MoonBit's native frame
 * decoder (`decode_header_from_fixed`) on every worker & coordinator read (`B-06`, `R1-28`).
 * Validates the 32-byte little-endian SFMT-v1 framing header (`magic`, `version`,
 * `msg_type`, `op_kind` for CHUNK_REQ/CHUNK_RESP, Int31 `start_slot`/`item_count`,
 * and `payload_len <= max_frame_bytes <= 4 MiB`). Payload body decoding, epoch
 * monotonicity, and per-slot binding remain enforced by MoonBit `wire.mbt`/`mt_native.mbt`.
 */
int32_t sfmt_validate_ipc_header_raw(
    const uint8_t *hdr, int32_t len, uint32_t max_frame_bytes) {
  if (!hdr || len < SFMT_WIRE_HEADER_BYTES) return -1;
  uint32_t magic = sfmt_read_u32_le(hdr + 0);
  uint16_t version = sfmt_read_u16_le(hdr + 4);
  uint16_t msg_type = sfmt_read_u16_le(hdr + 6);
  uint32_t op_kind = sfmt_read_u32_le(hdr + 16);
  uint32_t start_slot = sfmt_read_u32_le(hdr + 20);
  uint32_t item_count = sfmt_read_u32_le(hdr + 24);
  uint32_t payload_len = sfmt_read_u32_le(hdr + 28);
  return sfmt_validate_ipc_header_bounds(
      magic, version, msg_type, op_kind, start_slot, item_count,
      payload_len, max_frame_bytes);
}

static volatile sig_atomic_t g_sfmt_eintr_hits = 0;
SFMT_PARENT_SEC static void sfmt_eintr_handler(int sig) { (void)sig; g_sfmt_eintr_hits++; }

SFMT_PARENT_SEC int64_t sfmt_monotonic_ms(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return -1;
  int64_t ms = (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000);
  return ms > 0 ? ms : 1;
}

SFMT_PARENT_SEC int64_t sfmt_monotonic_us(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return -1;
  int64_t us = (int64_t)ts.tv_sec * 1000000 + (int64_t)(ts.tv_nsec / 1000);
  return us > 0 ? us : 1;
}

SFMT_PARENT_SEC int32_t sfmt_install_eintr_trap(void) {
  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_handler = sfmt_eintr_handler;
  sigemptyset(&sa.sa_mask);
  sa.sa_flags = 0; /* Omit SA_RESTART so poll/recv/send exercise EINTR. */
  g_sfmt_eintr_hits = 0;
  return sigaction(SIGUSR1, &sa, NULL) == 0 ? 0 : -1;
}

SFMT_PARENT_SEC int32_t sfmt_eintr_trap_hits(void) { return (int32_t)g_sfmt_eintr_hits; }
SFMT_PARENT_SEC int32_t sfmt_getpid(void) { return (int32_t)getpid(); }
int32_t sfmt_close_fd(int32_t fd) { return (fd >= 0 && close(fd) != 0) ? -1 : 0; }
SFMT_PARENT_SEC int32_t sfmt_pid_is_alive(int32_t pid) {
  return (pid > 0 && (kill((pid_t)pid, 0) == 0 || errno == EPERM)) ? 1 : 0;
}
SFMT_PARENT_SEC int32_t sfmt_terminate_pid(int32_t pid, int32_t sig) {
  if (pid <= 0 || sig <= 0) return -EINVAL;
  return kill((pid_t)pid, sig) == 0 ? 0 : -(errno ? errno : EIO);
}

int32_t sfmt_worker_bootstrap(int32_t expected_ppid) {
  struct rlimit rl = {0, 0};
  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_handler = SIG_IGN;
  sigemptyset(&sa.sa_mask);
  (void)sigaction(SIGPIPE, &sa, NULL);
  (void)setrlimit(RLIMIT_CORE, &rl);
  /* Do NOT install PR_SET_PDEATHSIG: on Linux it fires when the spawning
   * *thread* exits rather than when the parent process exits, killing live
   * workers owned by a multithreaded host after an opening thread terminates.
   * Worker lifetime relies on SOCK_CLOEXEC AF_UNIX socketpair EOF when the
   * parent process exits (or closes the pool) plus strict startup parent
   * identity & SO_PEERCRED verification on FD 3 (tracking parent TGID, not TID). */
  int sock_type = -1;
  socklen_t sock_type_len = sizeof(sock_type);
  if (getsockopt(SFMT_WORKER_FD, SOL_SOCKET, SO_TYPE, &sock_type, &sock_type_len) != 0) {
    _exit(1);
  }
  int sock_domain = -1;
  socklen_t sock_domain_len = sizeof(sock_domain);
  if (getsockopt(SFMT_WORKER_FD, SOL_SOCKET, SO_DOMAIN, &sock_domain, &sock_domain_len) != 0) {
    _exit(1);
  }
  struct ucred cred;
  socklen_t cred_len = sizeof(cred);
  if (getsockopt(SFMT_WORKER_FD, SOL_SOCKET, SO_PEERCRED, &cred, &cred_len) != 0 ||
      cred_len != sizeof(cred)) {
    _exit(1);
  }
  if (sfmt_validate_bootstrap_identity(
          expected_ppid, (int32_t)getppid(), (int32_t)sock_domain,
          (int32_t)sock_type, 1, (int32_t)cred.pid, cred.uid,
          geteuid()) != 0) {
    _exit(1);
  }
  return (int32_t)getpid();
}

SFMT_PARENT_SEC int32_t sfmt_validate_owned_liveness_fd(int32_t fd) {
  if (fd < 0) return -EBADF;
  int fd_flags = fcntl(fd, F_GETFD);
  if (fd_flags < 0) return -(errno ? errno : EBADF);
  int sock_type = -1;
  socklen_t sock_type_len = sizeof(sock_type);
  if (getsockopt(fd, SOL_SOCKET, SO_TYPE, &sock_type, &sock_type_len) != 0) {
    return -(errno ? errno : ENOTSOCK);
  }
  int sock_domain = -1;
  socklen_t sock_domain_len = sizeof(sock_domain);
  if (getsockopt(fd, SOL_SOCKET, SO_DOMAIN, &sock_domain, &sock_domain_len) != 0) {
    return -(errno ? errno : ENOTSOCK);
  }
  struct ucred cred;
  socklen_t cred_len = sizeof(cred);
  if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &cred, &cred_len) != 0 ||
      cred_len != sizeof(cred)) {
    return -(errno ? errno : EPERM);
  }
  return sfmt_validate_owned_fd_state(
      fd, (int32_t)fd_flags, (int32_t)sock_domain, (int32_t)sock_type,
      1, (int32_t)cred.pid, (int32_t)getpid(), cred.uid, geteuid());
}

static int sfmt_copy_abs_path(const uint8_t *buf, int32_t len, char out[SFMT_MAX_PATH]) {
  if (!buf || len <= 1 || len >= SFMT_MAX_PATH || buf[0] != '/') return -1;
  for (int32_t i = 0; i < len; i++) {
    if (buf[i] == 0) return -1;
    out[i] = (char)buf[i];
  }
  out[len] = '\0';
  return 0;
}

int32_t sfmt_open_exec_fd(const uint8_t *bin_path, int32_t bin_len) {
  char path[SFMT_MAX_PATH];
  struct stat st;
  if (sfmt_copy_abs_path(bin_path, bin_len, path) != 0) return -EINVAL;
  int fd;
  do { fd = open(path, O_RDONLY | O_CLOEXEC); } while (fd < 0 && errno == EINTR);
  if (fd < 0) return -(errno ? errno : ENOENT);
  if (fstat(fd, &st) != 0) {
    int saved = errno;
    close(fd);
    return -(saved ? saved : EIO);
  }
  if (!S_ISREG(st.st_mode) || st.st_size <= 0 ||
      (st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) {
    close(fd);
    return -EACCES;
  }
  return (int32_t)fd;
}

int32_t sfmt_read_fd_chunk(
    int32_t fd, int64_t offset, uint8_t *out_buf, int32_t cap) {
  if (fd < 0 || !out_buf || cap <= 0 || offset < 0) return -EINVAL;
  ssize_t n;
  do { n = pread(fd, out_buf, (size_t)cap, (off_t)offset); } while (n < 0 && errno == EINTR);
  return n < 0 ? -(errno ? errno : EIO) : (int32_t)n;
}

int32_t sfmt_read_file_chunk(
    const uint8_t *path_bytes, int32_t path_len, int64_t offset,
    uint8_t *out_buf, int32_t cap) {
  char path[SFMT_MAX_PATH];
  if (!out_buf || cap <= 0 || offset < 0 || sfmt_copy_abs_path(path_bytes, path_len, path) != 0) {
    return -EINVAL;
  }
  int fd;
  do { fd = open(path, O_RDONLY | O_CLOEXEC); } while (fd < 0 && errno == EINTR);
  if (fd < 0) return -(errno ? errno : ENOENT);
  int32_t n = sfmt_read_fd_chunk((int32_t)fd, offset, out_buf, cap);
  close(fd);
  return n;
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  char path[SFMT_MAX_PATH], wid_buf[32], ppid_buf[32], fd_buf[16];
  char *envp[2], *argv[8];
  struct stat st;
  struct sigaction chld_act;
  int sv[2] = {-1, -1}, dup_exec = -1, fa_init = 0, attr_init = 0, rc = -1;
  posix_spawn_file_actions_t fa;
  posix_spawnattr_t attr;
  sigset_t empty_mask, def_sigs;
  pid_t child = -1;

  if (exec_fd < 0 || !out_fd || !out_pid || !out_pidfd || worker_id < 0) return -EINVAL;
  *out_fd = -1; *out_pid = -1; *out_pidfd = -1;
  /* Refuse spawn if host ignores SIGCHLD / SA_NOCLDWAIT (PID reuse hazard). */
  if (sigaction(SIGCHLD, NULL, &chld_act) == 0 &&
      (chld_act.sa_handler == SIG_IGN || (chld_act.sa_flags & SA_NOCLDWAIT))) {
    return -EPERM;
  }
  if (sfmt_copy_abs_path(bin_path, bin_len, path) != 0) return -EINVAL;
  if (fstat(exec_fd, &st) != 0) return -(errno ? errno : EBADF);
  if (!S_ISREG(st.st_mode) || st.st_size <= 0 ||
      (st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) {
    return -EACCES;
  }
  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, sv) != 0) {
    return -(errno ? errno : EIO);
  }
#ifdef __linux__
  const int min_stage_fd = SFMT_EXEC_STAGE_FD + 1;
#else
  const int min_stage_fd = SFMT_WORKER_FD + 1;
#endif
  if (sv[1] < min_stage_fd) {
    int moved = fcntl(sv[1], F_DUPFD_CLOEXEC, min_stage_fd);
    if (moved < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    close(sv[1]); sv[1] = moved;
  }
#ifdef __linux__
  int use_exec_fd = exec_fd;
  if (use_exec_fd < min_stage_fd) {
    dup_exec = fcntl(exec_fd, F_DUPFD_CLOEXEC, min_stage_fd);
    if (dup_exec < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    use_exec_fd = dup_exec;
  }
  char proc_src[64], proc_stage[64];
  snprintf(proc_src, sizeof(proc_src), "/proc/self/fd/%d", use_exec_fd);
  snprintf(proc_stage, sizeof(proc_stage), "/proc/self/fd/%d", SFMT_EXEC_STAGE_FD);
#endif
  if (posix_spawn_file_actions_init(&fa) != 0) { rc = -ENOMEM; goto fail; }
  fa_init = 1;
  if (posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0) != 0 ||
      posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0) != 0 ||
      posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0) != 0 ||
      posix_spawn_file_actions_adddup2(&fa, sv[1], SFMT_WORKER_FD) != 0 ||
#ifdef __linux__
      /* Stage the pinned executable inode onto FD 4 with O_CLOEXEC, then closefrom(5).
       * Because FDs 0..3 are open, addopen(4, ...) opens directly at FD 4 (preserving
       * O_CLOEXEC), and execve("/proc/self/fd/4") executes the exact hashed inode
       * with zero path TOCTOU and zero leaked FDs! */
      posix_spawn_file_actions_addopen(&fa, SFMT_EXEC_STAGE_FD, proc_src, O_RDONLY | O_CLOEXEC, 0) != 0 ||
      posix_spawn_file_actions_addclosefrom_np(&fa, SFMT_EXEC_STAGE_FD + 1) != 0
#else
      posix_spawn_file_actions_addclosefrom_np(&fa, SFMT_WORKER_FD + 1) != 0
#endif
  ) {
    rc = -EINVAL; goto fail;
  }
  if (posix_spawnattr_init(&attr) != 0) { rc = -ENOMEM; goto fail; }
  attr_init = 1;
  sigemptyset(&empty_mask); sigemptyset(&def_sigs);
  sigaddset(&def_sigs, SIGTERM); sigaddset(&def_sigs, SIGINT);
  sigaddset(&def_sigs, SIGPIPE); sigaddset(&def_sigs, SIGCHLD);
  if (posix_spawnattr_setflags(
          &attr, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF) != 0 ||
      posix_spawnattr_setpgroup(&attr, pgid_hint > 0 ? (pid_t)pgid_hint : 0) != 0 ||
      posix_spawnattr_setsigmask(&attr, &empty_mask) != 0 ||
      posix_spawnattr_setsigdefault(&attr, &def_sigs) != 0) {
    rc = -EINVAL; goto fail;
  }
  snprintf(fd_buf, sizeof(fd_buf), "%d", SFMT_WORKER_FD);
  snprintf(wid_buf, sizeof(wid_buf), "%d", worker_id);
  snprintf(ppid_buf, sizeof(ppid_buf), "%d", (int)getpid());
  argv[0] = path; argv[1] = "--sfmt-fd"; argv[2] = fd_buf;
  argv[3] = "--worker-id"; argv[4] = wid_buf;
  argv[5] = "--ppid"; argv[6] = ppid_buf; argv[7] = NULL;
  envp[0] = "LC_ALL=C"; envp[1] = NULL;

#ifdef __linux__
  rc = posix_spawn(&child, proc_stage, &fa, &attr, argv, envp);
#else
  rc = posix_spawn(&child, path, &fa, &attr, argv, envp);
#endif
  if (rc != 0) { rc = -rc; goto fail; }
  /* R1-09: Immediately bind a stable Linux pidfd to this exact child process
   * instance (`struct pid`) so teardown/retry signals via `pidfd_send_signal`
   * and reaps via `waitid(P_PIDFD, ...)` with ZERO numeric PID reuse risk. */
  int pidfd = (int)syscall(SYS_pidfd_open, child, 0U);
  if (pidfd < 0) {
    int saved = errno ? errno : EIO;
    (void)kill(child, SIGKILL);
    for (;;) {
      int st_tmp = 0;
      pid_t wr = waitpid(child, &st_tmp, 0);
      if (wr == child || (wr < 0 && errno != EINTR)) break;
    }
    rc = -saved;
    goto fail;
  }
  (void)fcntl(pidfd, F_SETFD, FD_CLOEXEC);
  posix_spawnattr_destroy(&attr);
  posix_spawn_file_actions_destroy(&fa);
  if (dup_exec >= 0) close(dup_exec);
  close(sv[1]);
  *out_fd = sv[0]; *out_pid = (int32_t)child; *out_pidfd = (int32_t)pidfd;
  return 0;

fail:
  if (attr_init) posix_spawnattr_destroy(&attr);
  if (fa_init) posix_spawn_file_actions_destroy(&fa);
  if (dup_exec >= 0) close(dup_exec);
  if (sv[0] >= 0) close(sv[0]);
  if (sv[1] >= 0) close(sv[1]);
  return rc;
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker(
    const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  if (!out_fd || !out_pid || !out_pidfd || worker_id < 0) return -EINVAL;
  *out_fd = -1; *out_pid = -1; *out_pidfd = -1;
  struct sigaction chld_act;
  if (sigaction(SIGCHLD, NULL, &chld_act) == 0 &&
      (chld_act.sa_handler == SIG_IGN || (chld_act.sa_flags & SA_NOCLDWAIT))) {
    return -EPERM;
  }
  int32_t exec_fd = sfmt_open_exec_fd(bin_path, bin_len);
  if (exec_fd < 0) return exec_fd;
  int32_t rc = sfmt_spawn_worker_fd(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, out_fd, out_pid, out_pidfd);
  close(exec_fd);
  return rc;
}

static int32_t sfmt_map_revents(short rev) {
  return ((rev & POLLIN) ? 1 : 0) | ((rev & POLLOUT) ? 2 : 0) |
         ((rev & (POLLERR | POLLHUP | POLLNVAL)) ? 4 : 0);
}

SFMT_PARENT_SEC int32_t sfmt_poll_fds(
    const int32_t *fds, const int32_t *want_mask, int32_t *revents_out,
    int32_t count, int64_t abs_deadline_ms) {
  struct pollfd pfds[SFMT_MAX_POLL_FDS];
  if (!fds || !want_mask || !revents_out || count <= 0 || count > SFMT_MAX_POLL_FDS ||
      abs_deadline_ms <= 0) {
    return -EINVAL;
  }
  for (int32_t i = 0; i < count; i++) {
    pfds[i].fd = fds[i];
    pfds[i].events = (short)(((want_mask[i] & 1) ? POLLIN : 0) | ((want_mask[i] & 2) ? POLLOUT : 0));
    pfds[i].revents = 0; revents_out[i] = 0;
  }
  for (;;) {
    int64_t now = sfmt_monotonic_ms();
    if (now <= 0) return -EIO;
    int64_t rem = abs_deadline_ms - now;
    if (rem <= 0) return 0;
    int rc = poll(pfds, (nfds_t)count, rem > INT_MAX ? INT_MAX : (int)rem);
    if (rc < 0) {
      if (errno == EINTR) continue;
      return -(errno ? errno : EIO);
    }
    for (int32_t i = 0; i < count; i++) revents_out[i] = sfmt_map_revents(pfds[i].revents);
    return (int32_t)rc;
  }
}

int32_t sfmt_worker_wait_fd(int32_t fd, int32_t want_mask) {
  struct pollfd pfd;
  if (fd < 0 || (want_mask & 3) == 0) return -EINVAL;
  pfd.fd = fd;
  pfd.events = (short)(((want_mask & 1) ? POLLIN : 0) | ((want_mask & 2) ? POLLOUT : 0));
  for (;;) {
    pfd.revents = 0;
    int rc = poll(&pfd, 1, -1);
    if (rc < 0) { if (errno == EINTR) continue; return -(errno ? errno : EIO); }
    return sfmt_map_revents(pfd.revents);
  }
}

int32_t sfmt_nb_write(int32_t fd, const uint8_t *buf, int32_t cap, int32_t off, int32_t len) {
  if (sfmt_validate_nb_span(fd, buf, cap, off, len) != 0) return -1;
  for (;;) {
    ssize_t n = send(fd, buf + off, (size_t)len, MSG_NOSIGNAL);
    if (n > 0) return (int32_t)n;
    if (n < 0 && errno == EINTR) continue;
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return 0;
    return -1;
  }
}

int32_t sfmt_nb_read(int32_t fd, uint8_t *buf, int32_t cap, int32_t off, int32_t len) {
  if (sfmt_validate_nb_span(fd, buf, cap, off, len) != 0) return -1;
  for (;;) {
    ssize_t n = recv(fd, buf + off, (size_t)len, 0);
    if (n > 0) return (int32_t)n;
    if (n == 0) return -2; /* Clean EOF */
    if (errno == EINTR) continue;
    if (errno == EAGAIN || errno == EWOULDBLOCK) return 0;
    return -1;
  }
}

/*
 * R1-09: Signal ONLY workers whose stable `pidfd` is still owned and running
 * via Linux `pidfd_send_signal` (NEVER signaling by numeric PID or PGID!).
 */
SFMT_PARENT_SEC static void sfmt_signal_pidfds(
    const int32_t *pidfds, const int32_t *disp, int32_t count, int sig) {
  for (int32_t i = 0; i < count; i++) {
    if (disp[i] == SFMT_REAP_RETRYABLE_STILL_RUNNING && pidfds[i] >= 0) {
      (void)syscall(SYS_pidfd_send_signal, pidfds[i], sig, NULL, 0U);
    }
  }
}

SFMT_PARENT_SEC static void sfmt_reap_pidfd_pass(
    int32_t *pidfds, int32_t *disp, int32_t count,
    int32_t *remaining, int32_t *reaped, int32_t *ownership_lost) {
  for (int32_t i = 0; i < count; i++) {
    if (disp[i] != SFMT_REAP_RETRYABLE_STILL_RUNNING) continue;
    if (pidfds[i] < 0) {
      pidfds[i] = SFMT_PIDFD_LOST;
      disp[i] = SFMT_REAP_OWNERSHIP_LOST;
      (*ownership_lost)++;
      (*remaining)--;
      continue;
    }
    siginfo_t si;
    memset(&si, 0, sizeof(si));
    int wrc = waitid(P_PIDFD, (id_t)pidfds[i], &si, WEXITED | WNOHANG);
    int werr = (wrc < 0) ? errno : 0;
    int32_t next_d = sfmt_classify_pidfd_reap_disposition(
        pidfds[i], wrc, (int32_t)si.si_pid, werr);
    if (next_d == SFMT_REAP_CONFIRMED_EXITED) {
      (void)close(pidfds[i]);
      pidfds[i] = -1;
      disp[i] = SFMT_REAP_CONFIRMED_EXITED;
      (*reaped)++;
      (*remaining)--;
    } else if (next_d == SFMT_REAP_OWNERSHIP_LOST) {
      (void)close(pidfds[i]);
      pidfds[i] = SFMT_PIDFD_LOST;
      disp[i] = SFMT_REAP_OWNERSHIP_LOST;
      (*ownership_lost)++;
      (*remaining)--;
    }
  }
}

/*
 * Stable Linux `pidfd` teardown & reap (`R1-09`):
 *  - Probes `waitid(P_PIDFD, pidfds[i], ..., WEXITED | WNOHANG)` FIRST before
 *    sending any signal so ownership-lost slots receive ZERO signals.
 *  - Signals ONLY via `pidfd_send_signal` (SIGTERM, then SIGKILL when
 *    `flags & SFMT_REAP_FLAG_ALLOW_SIGKILL`), NEVER signaling numeric PIDs/PGIDs.
 *  - Distinguishes per-slot dispositions in `out_disposition[i]`:
 *      1 = SFMT_REAP_CONFIRMED_EXITED        (`pidfds[i]` closed and set to -1)
 *      2 = SFMT_REAP_RETRYABLE_STILL_RUNNING (`pidfds[i]` kept open for safe pidfd retry)
 *      3 = SFMT_REAP_OWNERSHIP_LOST          (`pidfds[i]` closed and set to SFMT_PIDFD_LOST (-2); NEVER re-signaled)
 *  - Returns exact confirmed reap count (>= 0) ONLY when every active slot reached
 *    `CONFIRMED_EXITED`; `-ECHILD` if any slot hit `OWNERSHIP_LOST` (preserved across
 *    retries via `SFMT_PIDFD_LOST`); `-EAGAIN` if any slot is `RETRYABLE_STILL_RUNNING`;
 *    `-EINVAL` on invalid args.
 */
SFMT_PARENT_SEC int32_t sfmt_kill_and_reap_pidfds_tracked(
    int32_t *pidfds, int32_t count, int32_t grace_ms, int32_t flags,
    int32_t *out_disposition) {
  int32_t disp[SFMT_MAX_POLL_FDS];
  int32_t remaining = 0, reaped = 0, ownership_lost = 0, expected_live = 0;
  if (!pidfds || !out_disposition || count <= 0 || count > SFMT_MAX_POLL_FDS) {
    return -EINVAL;
  }
  for (int32_t i = 0; i < count; i++) {
    if (pidfds[i] == SFMT_PIDFD_LOST) {
      disp[i] = SFMT_REAP_OWNERSHIP_LOST;
      ownership_lost++;
      expected_live++;
    } else if (pidfds[i] < 0) {
      disp[i] = SFMT_REAP_CONFIRMED_EXITED;
    } else {
      disp[i] = SFMT_REAP_RETRYABLE_STILL_RUNNING;
      remaining++;
      expected_live++;
    }
  }
  if (remaining == 0) {
    for (int32_t i = 0; i < count; i++) out_disposition[i] = disp[i];
    return sfmt_validate_reap_summary(expected_live, reaped, ownership_lost, remaining, 0);
  }
  /* First pass: collect already-exited or already-lost children before any signal. */
  sfmt_reap_pidfd_pass(pidfds, disp, count, &remaining, &reaped, &ownership_lost);
  if (remaining > 0) {
    sfmt_signal_pidfds(pidfds, disp, count, SIGTERM);
    int64_t grace_end = sfmt_monotonic_ms() + (grace_ms > 0 ? grace_ms : 0);
    for (;;) {
      sfmt_reap_pidfd_pass(pidfds, disp, count, &remaining, &reaped, &ownership_lost);
      if (remaining == 0 || sfmt_monotonic_ms() >= grace_end) break;
      struct timespec sl = {0, 1000000};
      (void)nanosleep(&sl, NULL);
    }
  }
  if (remaining > 0 && (flags & SFMT_REAP_FLAG_ALLOW_SIGKILL) != 0) {
    sfmt_signal_pidfds(pidfds, disp, count, SIGKILL);
    int64_t kill_end = sfmt_monotonic_ms() + 500;
    for (;;) {
      sfmt_reap_pidfd_pass(pidfds, disp, count, &remaining, &reaped, &ownership_lost);
      if (remaining == 0 || sfmt_monotonic_ms() >= kill_end) break;
      struct timespec sl = {0, 1000000};
      (void)nanosleep(&sl, NULL);
    }
  }
  for (int32_t i = 0; i < count; i++) {
    out_disposition[i] = disp[i];
  }
  return sfmt_validate_reap_summary(expected_live, reaped, ownership_lost, remaining, 0);
}

SFMT_PARENT_SEC int32_t sfmt_count_open_fds(void) {
  DIR *d = opendir("/proc/self/fd");
  if (!d) return -1;
  int dir_fd = dirfd(d), count = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (ent->d_name[0] != '.' && atoi(ent->d_name) != dir_fd) count++;
  }
  closedir(d);
  return count;
}

SFMT_PARENT_SEC int32_t sfmt_getenv_worker_bin(uint8_t *out, int32_t cap) {
  const char *v = getenv("SELUNE_MCW_BIN");
  if (!v || !out || cap <= 0) return 0;
  size_t len = strlen(v);
  if (len == 0 || len > (size_t)cap) return 0;
  memcpy(out, v, len);
  return (int32_t)len;
}
