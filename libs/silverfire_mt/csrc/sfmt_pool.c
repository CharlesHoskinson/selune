/*
 * Minimal C11 Linux syscall layer for hoskinson/silverfire_mt.
 *
 * Worker process ownership (`SFC-015`, `SFC-016`, `SFC-031`, `SFC-038`):
 *   - Spawns isolated verify-only workers via raw Linux `syscall(SYS_clone3, ...)`
 *     with `flags = CLONE_PIDFD | CLONE_AUTOREAP` and `exit_signal = 0` in a
 *     separate address space (copy-on-write honoring `MADV_DONTFORK`, immediately
 *     terminated by `execveat(exec_fd, "", argv, envp, AT_EMPTY_PATH)`).
 *   - Why glibc 2.43 `pidfd_spawn` is REJECTED: `pidfd_spawn` hardcodes
 *     `exit_signal = SIGCHLD`, leaving admitted workers exposed to ordinary
 *     host `waitpid(-1, 0)` reapers and `SIGCHLD = SIG_IGN` / `SA_NOCLDWAIT`
 *     autoreaping.
 *   - Why `CLONE_AUTOREAP` is required alongside `CLONE_PIDFD` and `exit_signal = 0`:
 *     On Linux (`fs/exec.c:begin_new_exec()`), `execve`/`execveat` unconditionally
 *     resets a non-autoreap child's `exit_signal` from `0` back to `SIGCHLD`.
 *     `CLONE_AUTOREAP` (which enforces `exit_signal = 0` in the kernel ABI —
 *     passing `SIGCHLD` returns `EINVAL`) survives `execveat`, keeping exit
 *     status exclusively bound to the owned `pidfd` (`PIDFD_GET_INFO` with
 *     `PIDFD_INFO_EXIT`) so neither `waitpid(-1, 0)`, `waitpid(-1, __WALL)`,
 *     `SIGCHLD = SIG_IGN`, nor `SA_NOCLDWAIT` can steal or discard worker exit
 *     ownership, and zero zombie processes are left behind.
 *   - Zero numeric-PID `kill()`, `killpg()`, or `waitpid()` calls anywhere in
 *     this translation unit: all worker signaling uses `pidfd_send_signal` on
 *     the owned `pidfd`, and live child verification uses
 *     `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)` paired with
 *     `ioctl(pidfd, PIDFD_GET_INFO, ...)`.
 *   - Single-threaded, no raw unexec'd cloning (`CAG-27`), no `PR_SET_PDEATHSIG`
 *     (avoids creating-thread-exit hazard), `MSG_NOSIGNAL` socket writes
 *     (preserves host `SIGPIPE`), and strict `CLOCK_MONOTONIC` deadlines.
 */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

#include "sfmt_pool.h"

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
#include <sys/ioctl.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifdef __linux__
#include <linux/close_range.h>
#include <linux/sched.h>
#include <sys/pidfd.h>
#endif

#ifndef CLONE_AUTOREAP
#define CLONE_AUTOREAP (1ULL << 34)
#endif
#ifndef CLOSE_RANGE_CLOEXEC
#define CLOSE_RANGE_CLOEXEC (1U << 2)
#endif
#ifndef __WALL
#define __WALL 0x40000000
#endif

#if defined(__GNUC__) || defined(__clang__)
#define SFMT_PARENT_SEC __attribute__((section(".text.sfmt_parent")))
#else
#define SFMT_PARENT_SEC
#endif

#if !defined(__linux__) || !defined(SO_DOMAIN) || !defined(SO_PEERCRED) || \
    !defined(SYS_clone3) || !defined(SYS_pidfd_send_signal) || \
    !defined(SYS_execveat) || !defined(CLONE_PIDFD)
#error "silverfire_mt requires Linux SO_DOMAIN, SO_PEERCRED, clone3(CLONE_PIDFD), execveat, and pidfd_send_signal (SFC-015, SFC-031, SFC-038)"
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

/*
 * Pure 4-argument reap disposition classifier retained for CBMC parity
 * (`cbmc_sfmt_pool.c`). Live `sfmt_reap_pidfd_pass` uses
 * `sfmt_classify_pidfd_reap_disposition_v2` below to additionally account for
 * `CLONE_AUTOREAP` + `PIDFD_GET_INFO(PIDFD_INFO_EXIT)` exit confirmation.
 */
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

/*
 * Extended pure pidfd reap disposition classifier (`SFC-038`):
 *   - Combines `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)` with
 *     `ioctl(pidfd, PIDFD_GET_INFO, ...)` (`PIDFD_INFO_EXIT`, `PIDFD_INFO_PID`).
 *   - For `CLONE_PIDFD | CLONE_AUTOREAP` children:
 *       * While alive: `waitid` returns `0, exited_pid == 0` and `info.ppid == self_pid`
 *         with `has_exit_info == 0` -> `SFMT_REAP_RETRYABLE_STILL_RUNNING`.
 *       * Once exited: kernel autoreaps into `pidfs` (zero zombie, unstolen by
 *         any competing `waitpid(-1)`), so `waitid` returns `-1/ECHILD` while
 *         `PIDFD_GET_INFO` reports `has_exit_info == 1` -> `SFMT_REAP_CONFIRMED_EXITED`.
 *   - For foreign live pidfds (e.g. `self_pidfd`) or invalid fds:
 *       * `waitid` returns `-1/ECHILD|EBADF|EINVAL` and `has_exit_info == 0`
 *         -> `SFMT_REAP_OWNERSHIP_LOST` BEFORE any signal is sent!
 */
static int32_t sfmt_classify_pidfd_reap_disposition_v2(
    int32_t pidfd, int32_t wait_rc, int32_t exited_pid, int32_t wait_errno,
    int32_t autoreap_mode, int32_t info_rc, int32_t has_exit_info,
    int32_t info_ppid, int32_t self_pid) {
  int32_t base = sfmt_classify_pidfd_reap_disposition(
      pidfd, wait_rc, exited_pid, wait_errno);
  if (pidfd < 0) return SFMT_REAP_OWNERSHIP_LOST;
  if (base == SFMT_REAP_CONFIRMED_EXITED) return SFMT_REAP_CONFIRMED_EXITED;
  if (wait_rc == 0) {
    if (autoreap_mode != 0 && info_rc == 0 && has_exit_info != 0) {
      return SFMT_REAP_CONFIRMED_EXITED;
    }
    if (info_rc == 0 && info_ppid > 0 && self_pid > 0 && info_ppid != self_pid) {
      return SFMT_REAP_OWNERSHIP_LOST;
    }
    return SFMT_REAP_RETRYABLE_STILL_RUNNING;
  }
  if (wait_errno == ECHILD && autoreap_mode != 0 && info_rc == 0 && has_exit_info != 0) {
    return SFMT_REAP_CONFIRMED_EXITED;
  }
  return base;
}

/*
 * Typed `clone3` errno classifier (`SFC-016`): distinguishes kernel absence /
 * seccomp `ENOSYS`, policy denial `EPERM`, and unsupported arguments / ABI
 * `EINVAL` (including kernels lacking `CLONE_AUTOREAP`).
 */
int32_t sfmt_classify_clone3_errno(int32_t err) {
  int32_t e = err < 0 ? -err : err;
  if (e == 0) return SFMT_SPAWN_FAIL_NONE;
  if (e == ENOSYS) return SFMT_SPAWN_FAIL_CLONE3_ENOSYS;
  if (e == EPERM) return SFMT_SPAWN_FAIL_CLONE3_EPERM;
  if (e == EINVAL) return SFMT_SPAWN_FAIL_CLONE3_EINVAL;
  return SFMT_SPAWN_FAIL_CLONE3_OTHER;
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
static int32_t g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_NONE;

SFMT_PARENT_SEC static void sfmt_eintr_handler(int sig) {
  (void)sig;
  g_sfmt_eintr_hits++;
}

SFMT_PARENT_SEC int32_t sfmt_last_spawn_failure_class(void) {
  return g_sfmt_last_spawn_fail_class;
}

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

/*
 * Check whether `/proc/<pid>` still exists without calling numeric-PID `kill(pid, 0)`
 * (`SFC-031`: zero `kill`/`killpg` references in `sfmt_pool.o`).
 */
SFMT_PARENT_SEC int32_t sfmt_pid_is_alive(int32_t pid) {
  if (pid <= 0) return 0;
  char proc_path[64];
  struct stat st;
  int n = snprintf(proc_path, sizeof(proc_path), "/proc/%d", pid);
  if (n <= 0 || n >= (int)sizeof(proc_path)) return 0;
  return stat(proc_path, &st) == 0 ? 1 : 0;
}

/*
 * Signal an admitted worker strictly via its owned `pidfd` (`SFC-031`).
 */
SFMT_PARENT_SEC int32_t sfmt_signal_pidfd(int32_t pidfd, int32_t sig) {
  if (pidfd < 0 || sig <= 0) return -EINVAL;
  return syscall(SYS_pidfd_send_signal, pidfd, sig, NULL, 0U) == 0
             ? 0
             : -(errno ? errno : EIO);
}

/*
 * Self-directed signal helper for EINTR tests without referencing `kill()` (`SFC-031`).
 */
SFMT_PARENT_SEC int32_t sfmt_raise_self_signal(int32_t sig) {
  if (sig <= 0) return -EINVAL;
  pid_t tgid = getpid();
  long tid = syscall(SYS_gettid);
  if (tgid <= 0 || tid <= 0) return -ESRCH;
  return syscall(SYS_tgkill, tgid, (pid_t)tid, sig) == 0
             ? 0
             : -(errno ? errno : EIO);
}

/*
 * Query confirmed wait-style exit status from an owned `pidfd` (`SFC-038`).
 * Returns `1` and writes `*out_exit_code` when `PIDFD_INFO_EXIT` is present,
 * `0` if the process is still running, or `-errno` on failure.
 */
SFMT_PARENT_SEC int32_t sfmt_pidfd_exit_status(int32_t pidfd, int32_t *out_exit_code) {
  if (pidfd < 0 || !out_exit_code) return -EINVAL;
  struct pidfd_info info;
  memset(&info, 0, sizeof(info));
  info.mask = PIDFD_INFO_EXIT | PIDFD_INFO_PID;
  if (ioctl(pidfd, PIDFD_GET_INFO, &info) != 0) {
    return -(errno ? errno : EIO);
  }
  if ((info.mask & PIDFD_INFO_EXIT) != 0) {
    *out_exit_code = info.exit_code;
    return 1;
  }
  *out_exit_code = 0;
  return 0;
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

SFMT_PARENT_SEC static int sfmt_stage_fd_above_min(int fd, int min_fd) {
  if (fd >= min_fd) return fd;
  int moved = fcntl(fd, F_DUPFD_CLOEXEC, min_fd);
  if (moved < 0) return -1;
  return moved;
}

SFMT_PARENT_SEC static void sfmt_child_report_and_exit(int err_pipe_wr, int32_t err_code) {
  int32_t code = err_code > 0 ? err_code : EIO;
  (void)syscall(SYS_write, err_pipe_wr, &code, sizeof(code));
  (void)syscall(SYS_exit_group, 127);
  for (;;) {
    (void)syscall(SYS_exit, 127);
  }
}

SFMT_PARENT_SEC static int32_t sfmt_spawn_worker_fd_core(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t injected_clone3_errno,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  char path[SFMT_MAX_PATH], wid_buf[32], ppid_buf[32], fd_buf[16];
  char *envp[2], *argv[8];
  struct stat st;
  int sv[2] = {-1, -1}, err_pipe[2] = {-1, -1};
  int devnull_in = -1, devnull_out = -1, dup_exec = -1;
  int pidfd = -1;
  int32_t rc = -EIO;

  g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_NONE;

  if (exec_fd < 0 || !out_fd || !out_pid || !out_pidfd || worker_id < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return -EINVAL;
  }
  *out_fd = -1; *out_pid = -1; *out_pidfd = -1;
  if (sfmt_copy_abs_path(bin_path, bin_len, path) != 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return -EINVAL;
  }
  if (fstat(exec_fd, &st) != 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return -(errno ? errno : EBADF);
  }
  if (!S_ISREG(st.st_mode) || st.st_size <= 0 ||
      (st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return -EACCES;
  }

  /* Fail-closed simulated clone3 errno injection (positive test hook only;
   * production `sfmt_spawn_worker_fd` always passes `injected_clone3_errno == 0`). */
  if (injected_clone3_errno > 0) {
    g_sfmt_last_spawn_fail_class = sfmt_classify_clone3_errno(injected_clone3_errno);
    return -injected_clone3_errno;
  }

  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, sv) != 0) {
    rc = -(errno ? errno : EIO);
    goto fail;
  }
  if (pipe2(err_pipe, O_CLOEXEC) != 0) {
    rc = -(errno ? errno : EMFILE);
    goto fail;
  }
  do { devnull_in = open("/dev/null", O_RDONLY | O_CLOEXEC); } while (devnull_in < 0 && errno == EINTR);
  if (devnull_in < 0) { rc = -(errno ? errno : ENOENT); goto fail; }
  do { devnull_out = open("/dev/null", O_WRONLY | O_CLOEXEC); } while (devnull_out < 0 && errno == EINTR);
  if (devnull_out < 0) { rc = -(errno ? errno : ENOENT); goto fail; }

  /* Stage every child-needed FD at >= SFMT_MIN_STAGE_FD (5) with FD_CLOEXEC
   * so child dup3(src, 0..3, 0) never collides and close_range(4, ~0U, CLOEXEC)
   * atomically closes all staged + leaked parent FDs at execveat. */
  if (sv[1] < SFMT_MIN_STAGE_FD) {
    int moved = sfmt_stage_fd_above_min(sv[1], SFMT_MIN_STAGE_FD);
    if (moved < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    close(sv[1]); sv[1] = moved;
  }
  if (err_pipe[1] < SFMT_MIN_STAGE_FD) {
    int moved = sfmt_stage_fd_above_min(err_pipe[1], SFMT_MIN_STAGE_FD);
    if (moved < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    close(err_pipe[1]); err_pipe[1] = moved;
  }
  if (devnull_in < SFMT_MIN_STAGE_FD) {
    int moved = sfmt_stage_fd_above_min(devnull_in, SFMT_MIN_STAGE_FD);
    if (moved < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    close(devnull_in); devnull_in = moved;
  }
  if (devnull_out < SFMT_MIN_STAGE_FD) {
    int moved = sfmt_stage_fd_above_min(devnull_out, SFMT_MIN_STAGE_FD);
    if (moved < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    close(devnull_out); devnull_out = moved;
  }
  int use_exec_fd = exec_fd;
  if (use_exec_fd < SFMT_MIN_STAGE_FD) {
    dup_exec = sfmt_stage_fd_above_min(exec_fd, SFMT_MIN_STAGE_FD);
    if (dup_exec < 0) { rc = -(errno ? errno : EMFILE); goto fail; }
    use_exec_fd = dup_exec;
  }

  /* Prepare all child arguments, signal structures, and fallback FD limit
   * completely in the parent BEFORE clone3 (zero malloc/stdio in child). */
  snprintf(fd_buf, sizeof(fd_buf), "%d", SFMT_WORKER_FD);
  snprintf(wid_buf, sizeof(wid_buf), "%d", worker_id);
  snprintf(ppid_buf, sizeof(ppid_buf), "%d", (int)getpid());
  argv[0] = path; argv[1] = "--sfmt-fd"; argv[2] = fd_buf;
  argv[3] = "--worker-id"; argv[4] = wid_buf;
  argv[5] = "--ppid"; argv[6] = ppid_buf; argv[7] = NULL;
  envp[0] = "LC_ALL=C"; envp[1] = NULL;

  pid_t pgid_target = pgid_hint > 0 ? (pid_t)pgid_hint : (pid_t)0;
  sigset_t all_sigs, saved_mask, empty_mask;
  sigfillset(&all_sigs);
  sigemptyset(&empty_mask);
  struct sigaction def_sa;
  memset(&def_sa, 0, sizeof(def_sa));
  def_sa.sa_handler = SIG_DFL;
  sigemptyset(&def_sa.sa_mask);
  def_sa.sa_flags = 0;

  int max_fd_fallback = 1024;
  struct rlimit nofile_rl;
  if (getrlimit(RLIMIT_NOFILE, &nofile_rl) == 0 && nofile_rl.rlim_cur > 0) {
    if (nofile_rl.rlim_cur > 65536) max_fd_fallback = 65536;
    else if (nofile_rl.rlim_cur > 64) max_fd_fallback = (int)nofile_rl.rlim_cur;
  }

  /* Atomic Linux clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal = 0).
   * Separate address space (no CLONE_VM / CLONE_FILES / CLONE_SIGHAND).
   * Block maskable signals in calling thread across clone3 so no host handler
   * runs in the child pre-exec window; restore immediately in parent. */
  struct clone_args cl_args;
  memset(&cl_args, 0, sizeof(cl_args));
  cl_args.flags = CLONE_PIDFD | CLONE_AUTOREAP;
  cl_args.pidfd = (uint64_t)(uintptr_t)&pidfd;
  cl_args.exit_signal = 0ULL;

  int masked = (sigprocmask(SIG_SETMASK, &all_sigs, &saved_mask) == 0);
  long child = syscall(SYS_clone3, &cl_args, sizeof(cl_args));
  int clone_errno = (child < 0) ? errno : 0;

  if (child == 0) {
    /* Minimal syscall-safe child pre-exec window (NO malloc, NO stdio, NO locks,
     * NO PR_SET_PDEATHSIG, NO MoonBit runtime). */
    if (syscall(SYS_setpgid, 0, pgid_target) != 0) {
      sfmt_child_report_and_exit(err_pipe[1], errno ? errno : EPERM);
    }
    (void)sigaction(SIGTERM, &def_sa, NULL);
    (void)sigaction(SIGINT, &def_sa, NULL);
    (void)sigaction(SIGPIPE, &def_sa, NULL);
    (void)sigaction(SIGCHLD, &def_sa, NULL);
    if (sigprocmask(SIG_SETMASK, &empty_mask, NULL) != 0) {
      sfmt_child_report_and_exit(err_pipe[1], errno ? errno : EINVAL);
    }
    if (syscall(SYS_dup3, devnull_in, 0, 0) != 0 ||
        syscall(SYS_dup3, devnull_out, 1, 0) != 1 ||
        syscall(SYS_dup3, devnull_out, 2, 0) != 2 ||
        syscall(SYS_dup3, sv[1], SFMT_WORKER_FD, 0) != SFMT_WORKER_FD) {
      sfmt_child_report_and_exit(err_pipe[1], errno ? errno : EBADF);
    }
    if (syscall(SYS_close_range, (unsigned int)(SFMT_WORKER_FD + 1), ~0U,
                CLOSE_RANGE_CLOEXEC) != 0) {
      for (int fd = SFMT_WORKER_FD + 1; fd < max_fd_fallback; fd++) {
        if (fd != use_exec_fd && fd != err_pipe[1]) {
          (void)syscall(SYS_close, fd);
        }
      }
    }
    (void)syscall(SYS_execveat, use_exec_fd, "", argv, envp, AT_EMPTY_PATH);
    sfmt_child_report_and_exit(err_pipe[1], errno ? errno : ENOEXEC);
  }

  /* Parent path: immediately restore host signal mask and drop child-only FDs. */
  if (masked) {
    (void)sigprocmask(SIG_SETMASK, &saved_mask, NULL);
  }
  close(devnull_in); devnull_in = -1;
  close(devnull_out); devnull_out = -1;
  close(err_pipe[1]); err_pipe[1] = -1;
  close(sv[1]); sv[1] = -1;
  if (dup_exec >= 0) { close(dup_exec); dup_exec = -1; }

  if (child < 0) {
    int saved = clone_errno ? clone_errno : EIO;
    g_sfmt_last_spawn_fail_class = sfmt_classify_clone3_errno(saved);
    rc = -saved;
    goto fail;
  }

  if (pidfd < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_CLONE3_OTHER;
    rc = -EIO;
    goto fail;
  }
  (void)fcntl(pidfd, F_SETFD, FD_CLOEXEC);

  /* Wait on the O_CLOEXEC error pipe: EOF (0 bytes) confirms execveat succeeded;
   * 4 bytes reports the exact child pre-exec / execveat errno cleanly. */
  int32_t child_err = 0;
  size_t got = 0;
  uint8_t *ebuf = (uint8_t *)&child_err;
  while (got < sizeof(child_err)) {
    ssize_t n = read(err_pipe[0], ebuf + got, sizeof(child_err) - got);
    if (n > 0) {
      got += (size_t)n;
    } else if (n == 0) {
      break;
    } else if (errno == EINTR) {
      continue;
    } else {
      close(err_pipe[0]); err_pipe[0] = -1;
      int32_t fail_disp = 0;
      (void)sfmt_kill_and_reap_pidfds_tracked(
          &pidfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &fail_disp);
      pidfd = -1;
      g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_EXEC;
      rc = -EIO;
      goto fail;
    }
  }
  close(err_pipe[0]); err_pipe[0] = -1;

  if (got > 0) {
    /* Child failed before/at execveat and called exit_group(127). Confirm exit
     * strictly through owned pidfd (zero numeric kill / zero waitpid). */
    int32_t fail_disp = 0;
    (void)sfmt_kill_and_reap_pidfds_tracked(
        &pidfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &fail_disp);
    pidfd = -1;
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_EXEC;
    rc = -(child_err > 0 ? child_err : ENOEXEC);
    goto fail;
  }

  g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_NONE;
  *out_fd = sv[0];
  *out_pid = (int32_t)child;
  *out_pidfd = (int32_t)pidfd;
  return 0;

fail:
  if (dup_exec >= 0) close(dup_exec);
  if (devnull_in >= 0) close(devnull_in);
  if (devnull_out >= 0) close(devnull_out);
  if (err_pipe[0] >= 0) close(err_pipe[0]);
  if (err_pipe[1] >= 0) close(err_pipe[1]);
  if (sv[0] >= 0) close(sv[0]);
  if (sv[1] >= 0) close(sv[1]);
  if (pidfd >= 0) close(pidfd);
  return rc;
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  return sfmt_spawn_worker_fd_core(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, 0,
      out_fd, out_pid, out_pidfd);
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd_test_inject_errno(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t sim_clone3_errno,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  int32_t eff = sim_clone3_errno > 0 ? sim_clone3_errno : EINVAL;
  return sfmt_spawn_worker_fd_core(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, eff,
      out_fd, out_pid, out_pidfd);
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker(
    const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  if (!out_fd || !out_pid || !out_pidfd || worker_id < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return -EINVAL;
  }
  *out_fd = -1; *out_pid = -1; *out_pidfd = -1;
  int32_t exec_fd = sfmt_open_exec_fd(bin_path, bin_len);
  if (exec_fd < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return exec_fd;
  }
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
 * `SFC-031`: Signal ONLY workers whose stable `pidfd` is still owned and running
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

/*
 * `SFC-038`: Confirm worker exit or live ownership strictly via
 * `waitid(P_PIDFD, pidfd, &si, WEXITED | WNOHANG | __WALL)` paired with
 * `ioctl(pidfd, PIDFD_GET_INFO, ...)` (`PIDFD_INFO_EXIT`, `PIDFD_INFO_PID`).
 */
SFMT_PARENT_SEC static void sfmt_reap_pidfd_pass(
    int32_t *pidfds, int32_t *disp, int32_t count,
    int32_t *remaining, int32_t *reaped, int32_t *ownership_lost) {
  int32_t self_pid = (int32_t)getpid();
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
    int wrc = waitid(P_PIDFD, (id_t)pidfds[i], &si, WEXITED | WNOHANG | __WALL);
    int werr = (wrc < 0) ? errno : 0;

    struct pidfd_info pinfo;
    memset(&pinfo, 0, sizeof(pinfo));
    pinfo.mask = PIDFD_INFO_EXIT | PIDFD_INFO_PID;
    int irc = ioctl(pidfds[i], PIDFD_GET_INFO, &pinfo);
    int32_t has_exit = (irc == 0 && (pinfo.mask & PIDFD_INFO_EXIT) != 0) ? 1 : 0;
    int32_t info_ppid = (irc == 0 && (pinfo.mask & PIDFD_INFO_PID) != 0)
                            ? (int32_t)pinfo.ppid
                            : 0;

    int32_t next_d = sfmt_classify_pidfd_reap_disposition_v2(
        pidfds[i], wrc, (int32_t)si.si_pid, werr,
        1 /* autoreap_mode */, irc, has_exit, info_ppid, self_pid);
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
 * Stable Linux `pidfd` teardown & confirmed exit (`R1-09`, `SFC-031`, `SFC-038`):
 *  - Probes `waitid(P_PIDFD, pidfds[i], ..., WEXITED | WNOHANG | __WALL)` and
 *    `PIDFD_GET_INFO` FIRST before sending any signal so ownership-lost slots
 *    receive ZERO signals.
 *  - Signals ONLY via `pidfd_send_signal` (SIGTERM, then SIGKILL when
 *    `flags & SFMT_REAP_FLAG_ALLOW_SIGKILL`), NEVER signaling numeric PIDs/PGIDs.
 *  - Distinguishes per-slot dispositions in `out_disposition[i]`:
 *      1 = SFMT_REAP_CONFIRMED_EXITED        (`pidfds[i]` closed and set to -1)
 *      2 = SFMT_REAP_RETRYABLE_STILL_RUNNING (`pidfds[i]` kept open for safe pidfd retry)
 *      3 = SFMT_REAP_OWNERSHIP_LOST          (`pidfds[i]` closed and set to SFMT_PIDFD_LOST (-2); NEVER re-signaled)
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
