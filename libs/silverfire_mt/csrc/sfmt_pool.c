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
 *     In mainline Linux, `kernel/signal.c:do_notify_parent()` forces
 *     `exit_signal` to `SIGCHLD` when `tsk->parent_exec_id != parent->self_exec_id`
 *     (when the parent exec'd), and without `CLONE_AUTOREAP` a plain
 *     `clone3(CLONE_PIDFD, exit_signal = 0)` child that calls `execveat` is
 *     empirically reaped by competing host `waitpid(-1, 0)` / `waitpid(-1, __WALL)`
 *     reapers. `CLONE_AUTOREAP` (`(1ULL << 34)`, enforcing `exit_signal = 0` in
 *     the kernel ABI — passing `SIGCHLD` returns `EINVAL` — verified empirically
 *     on Linux 7.2/7.3) survives `execveat` and prevents competing host
 *     `waitpid(-1, 0)` and `waitpid(-1, __WALL)` reapers (as well as
 *     `SIGCHLD = SIG_IGN` and `SA_NOCLDWAIT`) from stealing the worker's exit
 *     status before `PIDFD_GET_INFO(PIDFD_INFO_EXIT)`, leaving zero zombies.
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
#include <stddef.h>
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
#error "linux/sched.h lacks CLONE_AUTOREAP; refusing unverified fallback bit definition (SFC-015, M5)"
#elif (CLONE_AUTOREAP) != (1ULL << 34)
#error "linux/sched.h defines CLONE_AUTOREAP with a conflicting bit value (expected 1ULL << 34)"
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
    !defined(SYS_execveat) || !defined(CLONE_PIDFD) || \
    !defined(SYS_rt_sigaction) || !defined(SYS_rt_sigprocmask) || \
    !defined(SYS_openat) || !defined(SYS_getdents64) || \
    !defined(SYS_fcntl) || !defined(SYS_close) || !defined(SYS_nanosleep)
#error "silverfire_mt requires Linux SO_DOMAIN, SO_PEERCRED, clone3(CLONE_PIDFD|CLONE_AUTOREAP), execveat, pidfd_send_signal, rt_sigaction, rt_sigprocmask, openat, getdents64 (SFC-015, SFC-031, SFC-038)"
#endif

/* Raw Linux kernel ABI layout for SYS_rt_sigaction on 64-bit Linux (aarch64/x86_64). */
typedef struct {
  void (*k_sa_handler)(int);
  unsigned long k_sa_flags;
  void (*k_sa_restorer)(void);
  uint64_t k_sa_mask;
} sfmt_kernel_sigaction_t;

/* Raw Linux kernel ABI layout for SYS_getdents64. */
struct sfmt_linux_dirent64 {
  uint64_t d_ino;
  int64_t d_off;
  uint16_t d_reclen;
  uint8_t d_type;
  char d_name[];
};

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
 *   - Combines `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)`,
 *     `ioctl(pidfd, PIDFD_GET_INFO, ...)` (`PIDFD_INFO_EXIT`, `PIDFD_INFO_PID`),
 *     AND spawn-recorded `pidfs` identity verification (`ino_match`: `fstat(pidfd)`
 *     `(st_dev, st_ino)` + `owner_pid == self_pid`).
 *   - Production spawns exclusively use `CLONE_PIDFD | CLONE_AUTOREAP` (`autoreap_mode = 1`,
 *     zero non-autoreap fallback).
 *   - EVERY `CONFIRMED_EXITED` and `RETRYABLE_STILL_RUNNING` path (including
 *     `ECHILD && has_exit_info` and `wait_rc == 0`) requires BOTH `ino_match != 0`
 *     AND `info_ppid == self_pid` (`info_ppid > 0 && self_pid > 0`), and any
 *     `wait_rc == 0` with `info_rc != 0` fails closed with `OWNERSHIP_LOST`
 *     BEFORE any signal is sent!
 */
static int32_t sfmt_classify_pidfd_reap_disposition_v2(
    int32_t pidfd, int32_t wait_rc, int32_t exited_pid, int32_t wait_errno,
    int32_t autoreap_mode, int32_t info_rc, int32_t has_exit_info,
    int32_t info_ppid, int32_t self_pid, int32_t ino_match) {
  if (pidfd < 0 || self_pid <= 0 || ino_match == 0 ||
      info_ppid <= 0 || info_ppid != self_pid) {
    return SFMT_REAP_OWNERSHIP_LOST;
  }
  int32_t base = sfmt_classify_pidfd_reap_disposition(
      pidfd, wait_rc, exited_pid, wait_errno);
  if (base == SFMT_REAP_CONFIRMED_EXITED) {
    return SFMT_REAP_CONFIRMED_EXITED;
  }
  if (wait_rc == 0) {
    if (info_rc != 0) {
      return SFMT_REAP_OWNERSHIP_LOST;
    }
    if (autoreap_mode != 0 && has_exit_info != 0) {
      return SFMT_REAP_CONFIRMED_EXITED;
    }
    return SFMT_REAP_RETRYABLE_STILL_RUNNING;
  }
  if (wait_errno == ECHILD && autoreap_mode != 0 && info_rc == 0) {
    if (has_exit_info != 0) {
      return SFMT_REAP_CONFIRMED_EXITED;
    }
    /* On Linux CLONE_AUTOREAP, a child entering exit_notify() transitions to
     * EXIT_DEAD (waitid -> ECHILD) microseconds before release_task()->pidfs_exit()
     * populates PIDFD_INFO_EXIT, while PIDFD_GET_INFO still reports live
     * PIDFD_INFO_PID with pinfo.ppid == self_pid on the verified pidfs inode. */
    return SFMT_REAP_RETRYABLE_STILL_RUNNING;
  }
  return base;
}

/*
 * Pure launch-failure teardown classifier (`SFC-015`/`SFC-038`):
 * Preserves ownership and surfaces `SFMT_SPAWN_FAIL_WORKER_LOST` whenever early
 * launch teardown fails to confirm child quiescence (`RETRYABLE_STILL_RUNNING`
 * or `OWNERSHIP_LOST`), instead of silently discarding the tracked cleanup result.
 */
static int32_t sfmt_classify_launch_cleanup(
    int32_t reap_rc, int32_t fail_disp, int32_t primary_err,
    int32_t *out_fail_class, int32_t *out_must_quarantine) {
  if (reap_rc == 1 && fail_disp == SFMT_REAP_CONFIRMED_EXITED) {
    int32_t eff_err = primary_err > 0 ? primary_err : ENOEXEC;
    if (out_fail_class) {
      *out_fail_class = (eff_err == ETIMEDOUT) ? SFMT_SPAWN_FAIL_TIMEOUT
                                               : SFMT_SPAWN_FAIL_EXEC;
    }
    if (out_must_quarantine) *out_must_quarantine = 0;
    return -eff_err;
  }
  if (out_fail_class) *out_fail_class = SFMT_SPAWN_FAIL_WORKER_LOST;
  if (fail_disp == SFMT_REAP_RETRYABLE_STILL_RUNNING) {
    if (out_must_quarantine) *out_must_quarantine = 1;
    return -EAGAIN;
  }
  if (out_must_quarantine) *out_must_quarantine = 0;
  return -ECHILD;
}

/*
 * Typed `clone3` errno classifier (`SFC-016`): casts to `int64_t` before
 * negation so `INT32_MIN` never triggers signed overflow UB.
 */
int32_t sfmt_classify_clone3_errno(int32_t err) {
  int64_t e64 = (int64_t)err;
  if (e64 < 0) e64 = -e64;
  if (e64 == 0) return SFMT_SPAWN_FAIL_NONE;
  if (e64 == (int64_t)ENOSYS) return SFMT_SPAWN_FAIL_CLONE3_ENOSYS;
  if (e64 == (int64_t)EPERM) return SFMT_SPAWN_FAIL_CLONE3_EPERM;
  if (e64 == (int64_t)EINVAL) return SFMT_SPAWN_FAIL_CLONE3_EINVAL;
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
static _Thread_local int32_t g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_NONE;

/*
 * Spawn-time `pidfd` identity table (`SFC-038`) and pre-reserved lossless
 * launch-teardown quarantine (`SFC-015`). Protected by an atomic spinlock so
 * multithreaded hosts can spawn/reap workers concurrently without libc pthread
 * mutex dependencies.
 *
 * Slot state machines guarantee two strict invariants:
 *   1. Every `clone3` launch pre-reserves BOTH a quarantine slot (`RESERVED`)
 *      and an identity slot (`RESERVED`) BEFORE invoking `SYS_clone3`. If either
 *      table is full, launch fails closed with `-ENOSPC` before creating a child,
 *      so an unconfirmed live `pidfd` is NEVER dropped or closed.
 *   2. `sfmt_reap_quarantined_spawn_pidfds*` marks `OCCUPIED` slots `DRAINING`
 *      without releasing capacity while reaping outside the spinlock. Any slot
 *      reporting `RETRYABLE_STILL_RUNNING` transitions back `DRAINING -> OCCUPIED`
 *      in its own held slot, immune to concurrent enqueues or full-queue pressure.
 */
enum {
  SFMT_IDSLOT_FREE = 0,
  SFMT_IDSLOT_ACTIVE = 1,
  SFMT_IDSLOT_RESERVED = 2
};

enum {
  SFMT_QSLOT_FREE = 0,
  SFMT_QSLOT_RESERVED = 1,
  SFMT_QSLOT_OCCUPIED = 2,
  SFMT_QSLOT_DRAINING = 3
};

typedef struct {
  int32_t active;
  int32_t fd;
  int32_t owner_pid;
  int32_t child_pid;
  uint64_t st_dev;
  uint64_t st_ino;
} sfmt_pidfd_identity_t;

typedef struct {
  int32_t state;
  int32_t pidfd;
  int32_t identity_missing;
  int32_t owner_pid;
  int32_t child_pid;
  int32_t id_slot;
} sfmt_quarantine_slot_t;

static sfmt_pidfd_identity_t g_sfmt_pidfd_identities[SFMT_MAX_TRACKED_PIDFDS];
static sfmt_quarantine_slot_t g_sfmt_quarantine_slots[SFMT_MAX_POLL_FDS];
static volatile int g_sfmt_table_lock = 0;

SFMT_PARENT_SEC static void sfmt_table_lock(void) {
  while (__atomic_test_and_set(&g_sfmt_table_lock, __ATOMIC_ACQUIRE)) {
  }
}

SFMT_PARENT_SEC static void sfmt_table_unlock(void) {
  __atomic_clear(&g_sfmt_table_lock, __ATOMIC_RELEASE);
}

SFMT_PARENT_SEC static int32_t sfmt_reserve_pidfd_identity_slot(int32_t owner_pid) {
  if (owner_pid <= 0) return -EINVAL;
  sfmt_table_lock();
  int32_t slot = -1;
  for (int32_t i = 0; i < SFMT_MAX_TRACKED_PIDFDS; i++) {
    if (g_sfmt_pidfd_identities[i].active == SFMT_IDSLOT_FREE) {
      slot = i;
      break;
    }
  }
  if (slot < 0) {
    /* Reclaim any ACTIVE slot from a prior process or closed/reused FD.
     * Never touch RESERVED slots owned by concurrent in-flight spawns. */
    for (int32_t i = 0; i < SFMT_MAX_TRACKED_PIDFDS; i++) {
      if (g_sfmt_pidfd_identities[i].active != SFMT_IDSLOT_ACTIVE) continue;
      if (g_sfmt_pidfd_identities[i].owner_pid != owner_pid) {
        slot = i;
        break;
      }
      struct stat cur_st;
      if (fstat(g_sfmt_pidfd_identities[i].fd, &cur_st) != 0 ||
          (uint64_t)cur_st.st_dev != g_sfmt_pidfd_identities[i].st_dev ||
          (uint64_t)cur_st.st_ino != g_sfmt_pidfd_identities[i].st_ino) {
        slot = i;
        break;
      }
    }
  }
  if (slot < 0) {
    sfmt_table_unlock();
    return -ENOSPC;
  }
  g_sfmt_pidfd_identities[slot].active = SFMT_IDSLOT_RESERVED;
  g_sfmt_pidfd_identities[slot].fd = -1;
  g_sfmt_pidfd_identities[slot].owner_pid = owner_pid;
  g_sfmt_pidfd_identities[slot].child_pid = 0;
  g_sfmt_pidfd_identities[slot].st_dev = 0ULL;
  g_sfmt_pidfd_identities[slot].st_ino = 0ULL;
  sfmt_table_unlock();
  return slot;
}

SFMT_PARENT_SEC static void sfmt_commit_pidfd_identity_slot(
    int32_t slot, int32_t fd, int32_t child_pid, int32_t owner_pid,
    uint64_t st_dev, uint64_t st_ino) {
  if (slot < 0 || slot >= SFMT_MAX_TRACKED_PIDFDS || fd < 0 ||
      child_pid <= 0 || owner_pid <= 0 || st_ino == 0ULL) {
    return;
  }
  sfmt_table_lock();
  /* Clear any stale ACTIVE entry on the same reused FD number. */
  for (int32_t i = 0; i < SFMT_MAX_TRACKED_PIDFDS; i++) {
    if (i != slot &&
        g_sfmt_pidfd_identities[i].active == SFMT_IDSLOT_ACTIVE &&
        g_sfmt_pidfd_identities[i].fd == fd) {
      g_sfmt_pidfd_identities[i].active = SFMT_IDSLOT_FREE;
      g_sfmt_pidfd_identities[i].fd = -1;
      g_sfmt_pidfd_identities[i].owner_pid = 0;
      g_sfmt_pidfd_identities[i].child_pid = 0;
      g_sfmt_pidfd_identities[i].st_dev = 0ULL;
      g_sfmt_pidfd_identities[i].st_ino = 0ULL;
    }
  }
  g_sfmt_pidfd_identities[slot].active = SFMT_IDSLOT_ACTIVE;
  g_sfmt_pidfd_identities[slot].fd = fd;
  g_sfmt_pidfd_identities[slot].owner_pid = owner_pid;
  g_sfmt_pidfd_identities[slot].child_pid = child_pid;
  g_sfmt_pidfd_identities[slot].st_dev = st_dev;
  g_sfmt_pidfd_identities[slot].st_ino = st_ino;
  sfmt_table_unlock();
}

SFMT_PARENT_SEC static void sfmt_release_pidfd_identity_slot(int32_t slot) {
  if (slot < 0 || slot >= SFMT_MAX_TRACKED_PIDFDS) return;
  sfmt_table_lock();
  if (g_sfmt_pidfd_identities[slot].active == SFMT_IDSLOT_RESERVED) {
    g_sfmt_pidfd_identities[slot].active = SFMT_IDSLOT_FREE;
    g_sfmt_pidfd_identities[slot].fd = -1;
    g_sfmt_pidfd_identities[slot].owner_pid = 0;
    g_sfmt_pidfd_identities[slot].child_pid = 0;
    g_sfmt_pidfd_identities[slot].st_dev = 0ULL;
    g_sfmt_pidfd_identities[slot].st_ino = 0ULL;
  }
  sfmt_table_unlock();
}

SFMT_PARENT_SEC static int32_t sfmt_verify_pidfd_identity(
    int32_t fd, int32_t self_pid, int32_t *out_recorded_ppid) {
  if (out_recorded_ppid) *out_recorded_ppid = 0;
  if (fd < 0 || self_pid <= 0) return 0;
  struct stat st;
  if (fstat(fd, &st) != 0 || st.st_ino == 0) return 0;
  int32_t matched = 0;
  sfmt_table_lock();
  for (int32_t i = 0; i < SFMT_MAX_TRACKED_PIDFDS; i++) {
    if (g_sfmt_pidfd_identities[i].active == SFMT_IDSLOT_ACTIVE &&
        g_sfmt_pidfd_identities[i].fd == fd &&
        g_sfmt_pidfd_identities[i].owner_pid == self_pid &&
        g_sfmt_pidfd_identities[i].st_dev == (uint64_t)st.st_dev &&
        g_sfmt_pidfd_identities[i].st_ino == (uint64_t)st.st_ino) {
      matched = 1;
      if (out_recorded_ppid) {
        *out_recorded_ppid = g_sfmt_pidfd_identities[i].owner_pid;
      }
      break;
    }
  }
  sfmt_table_unlock();
  return matched;
}

SFMT_PARENT_SEC static void sfmt_unregister_pidfd_identity(int32_t fd) {
  if (fd < 0) return;
  sfmt_table_lock();
  for (int32_t i = 0; i < SFMT_MAX_TRACKED_PIDFDS; i++) {
    if (g_sfmt_pidfd_identities[i].active == SFMT_IDSLOT_ACTIVE &&
        g_sfmt_pidfd_identities[i].fd == fd) {
      g_sfmt_pidfd_identities[i].active = SFMT_IDSLOT_FREE;
      g_sfmt_pidfd_identities[i].fd = -1;
      g_sfmt_pidfd_identities[i].owner_pid = 0;
      g_sfmt_pidfd_identities[i].child_pid = 0;
      g_sfmt_pidfd_identities[i].st_dev = 0ULL;
      g_sfmt_pidfd_identities[i].st_ino = 0ULL;
    }
  }
  sfmt_table_unlock();
}

SFMT_PARENT_SEC static int32_t sfmt_quarantine_reserve_slot(void) {
  sfmt_table_lock();
  int32_t slot = -1;
  for (int32_t i = 0; i < SFMT_MAX_POLL_FDS; i++) {
    if (g_sfmt_quarantine_slots[i].state == SFMT_QSLOT_FREE) {
      g_sfmt_quarantine_slots[i].state = SFMT_QSLOT_RESERVED;
      g_sfmt_quarantine_slots[i].pidfd = -1;
      g_sfmt_quarantine_slots[i].identity_missing = 0;
      g_sfmt_quarantine_slots[i].owner_pid = 0;
      g_sfmt_quarantine_slots[i].child_pid = 0;
      g_sfmt_quarantine_slots[i].id_slot = -1;
      slot = i;
      break;
    }
  }
  sfmt_table_unlock();
  return slot >= 0 ? slot : -ENOSPC;
}

SFMT_PARENT_SEC static void sfmt_quarantine_commit_slot(int32_t slot, int32_t pidfd) {
  if (slot < 0 || slot >= SFMT_MAX_POLL_FDS || pidfd < 0) return;
  sfmt_table_lock();
  if (g_sfmt_quarantine_slots[slot].state == SFMT_QSLOT_RESERVED) {
    g_sfmt_quarantine_slots[slot].pidfd = pidfd;
    g_sfmt_quarantine_slots[slot].identity_missing = 0;
    g_sfmt_quarantine_slots[slot].owner_pid = 0;
    g_sfmt_quarantine_slots[slot].child_pid = 0;
    g_sfmt_quarantine_slots[slot].id_slot = -1;
    g_sfmt_quarantine_slots[slot].state = SFMT_QSLOT_OCCUPIED;
  }
  sfmt_table_unlock();
}

SFMT_PARENT_SEC static void sfmt_quarantine_commit_unidentified_slot(
    int32_t slot, int32_t pidfd, int32_t owner_pid, int32_t child_pid,
    int32_t id_slot) {
  if (slot < 0 || slot >= SFMT_MAX_POLL_FDS || pidfd < 0) return;
  sfmt_table_lock();
  if (g_sfmt_quarantine_slots[slot].state == SFMT_QSLOT_RESERVED) {
    g_sfmt_quarantine_slots[slot].pidfd = pidfd;
    g_sfmt_quarantine_slots[slot].identity_missing = 1;
    g_sfmt_quarantine_slots[slot].owner_pid = owner_pid;
    g_sfmt_quarantine_slots[slot].child_pid = child_pid;
    g_sfmt_quarantine_slots[slot].id_slot = id_slot;
    g_sfmt_quarantine_slots[slot].state = SFMT_QSLOT_OCCUPIED;
  }
  sfmt_table_unlock();
}

SFMT_PARENT_SEC static void sfmt_quarantine_release_slot(int32_t slot) {
  if (slot < 0 || slot >= SFMT_MAX_POLL_FDS) return;
  sfmt_table_lock();
  if (g_sfmt_quarantine_slots[slot].state == SFMT_QSLOT_RESERVED) {
    g_sfmt_quarantine_slots[slot].pidfd = -1;
    g_sfmt_quarantine_slots[slot].identity_missing = 0;
    g_sfmt_quarantine_slots[slot].owner_pid = 0;
    g_sfmt_quarantine_slots[slot].child_pid = 0;
    g_sfmt_quarantine_slots[slot].id_slot = -1;
    g_sfmt_quarantine_slots[slot].state = SFMT_QSLOT_FREE;
  }
  sfmt_table_unlock();
}

SFMT_PARENT_SEC int32_t sfmt_quarantined_spawn_pidfd_count(void) {
  int32_t n = 0;
  sfmt_table_lock();
  for (int32_t i = 0; i < SFMT_MAX_POLL_FDS; i++) {
    if (g_sfmt_quarantine_slots[i].state == SFMT_QSLOT_OCCUPIED ||
        g_sfmt_quarantine_slots[i].state == SFMT_QSLOT_DRAINING) {
      n++;
    }
  }
  sfmt_table_unlock();
  return n;
}

#ifdef SFMT_TEST_INJECT_UNIDENTIFIED_FSTAT
static volatile int g_sfmt_test_fail_unidentified_fstat = 0;
#endif

SFMT_PARENT_SEC static int32_t sfmt_probe_unidentified_fstat(
    int32_t fd, struct stat *st) {
#ifdef SFMT_TEST_INJECT_UNIDENTIFIED_FSTAT
  if (g_sfmt_test_fail_unidentified_fstat != 0) {
    errno = EIO;
    return -1;
  }
#endif
  return fstat(fd, st);
}

SFMT_PARENT_SEC static int32_t sfmt_drain_unidentified_pidfd(
    int32_t pidfd, int32_t owner_pid, int32_t self_pid,
    int32_t grace_ms, int32_t flags) {
  /* Unidentified descriptors were returned directly by our own clone3() call
   * and never escaped startup quarantine; if initial fstat() failed AND retry
   * fstat() still cannot capture an identity record, NEVER drop/close the fd
   * as OWNERSHIP_LOST while the child may still be running. Confirm exit via
   * waitid(P_PIDFD, WEXITED|WNOHANG) or PIDFD_INFO_EXIT, or retain for retry. */
  if (pidfd < 0 || self_pid <= 0 || owner_pid != self_pid) {
    return SFMT_REAP_RETRYABLE_STILL_RUNNING;
  }
  siginfo_t si;
  struct pidfd_info pinfo;
  int wrc = -1;
  int irc = -1;

  do {
    memset(&si, 0, sizeof(si));
    wrc = waitid(P_PIDFD, (id_t)pidfd, &si, WEXITED | WNOHANG | __WALL);
  } while (wrc < 0 && errno == EINTR);
  do {
    memset(&pinfo, 0, sizeof(pinfo));
    pinfo.mask = PIDFD_INFO_EXIT | PIDFD_INFO_PID;
    irc = ioctl(pidfd, PIDFD_GET_INFO, &pinfo);
  } while (irc < 0 && errno == EINTR);
  if ((wrc == 0 && si.si_pid > 0) ||
      (irc == 0 && (pinfo.mask & PIDFD_INFO_EXIT) != 0)) {
    return SFMT_REAP_CONFIRMED_EXITED;
  }

  /* Send SIGTERM (or SIGKILL if allowed and grace_ms == 0) directly via the
   * clone3-owned pidfd and poll briefly for confirmed exit. */
  int sig = ((flags & SFMT_REAP_FLAG_ALLOW_SIGKILL) && grace_ms <= 0)
                ? SIGKILL
                : SIGTERM;
  (void)syscall(SYS_pidfd_send_signal, pidfd, sig, NULL, 0U);

  int64_t deadline = sfmt_monotonic_ms();
  int64_t wait_ms = grace_ms > 0 ? grace_ms : 25;
  int64_t end_ms = (deadline >= 0) ? (deadline + wait_ms) : -1;
  int sent_kill = (sig == SIGKILL) ? 1 : 0;

  for (;;) {
    do {
      memset(&si, 0, sizeof(si));
      wrc = waitid(P_PIDFD, (id_t)pidfd, &si, WEXITED | WNOHANG | __WALL);
    } while (wrc < 0 && errno == EINTR);
    do {
      memset(&pinfo, 0, sizeof(pinfo));
      pinfo.mask = PIDFD_INFO_EXIT | PIDFD_INFO_PID;
      irc = ioctl(pidfd, PIDFD_GET_INFO, &pinfo);
    } while (irc < 0 && errno == EINTR);
    if ((wrc == 0 && si.si_pid > 0) ||
        (irc == 0 && (pinfo.mask & PIDFD_INFO_EXIT) != 0)) {
      return SFMT_REAP_CONFIRMED_EXITED;
    }
    int64_t now_ms = sfmt_monotonic_ms();
    if (end_ms < 0 || now_ms < 0 || now_ms >= end_ms) {
      if (!sent_kill && (flags & SFMT_REAP_FLAG_ALLOW_SIGKILL)) {
        (void)syscall(SYS_pidfd_send_signal, pidfd, SIGKILL, NULL, 0U);
        sent_kill = 1;
        end_ms = (now_ms >= 0) ? (now_ms + 50) : -1;
        continue;
      }
      break;
    }
    struct timespec sl = {0, 2000000}; /* 2 ms */
    (void)nanosleep(&sl, NULL);
  }
  return SFMT_REAP_RETRYABLE_STILL_RUNNING;
}

SFMT_PARENT_SEC int32_t sfmt_reap_quarantined_spawn_pidfds_detailed(
    int32_t grace_ms, int32_t flags,
    int32_t *out_reaped, int32_t *out_still_running, int32_t *out_ownership_lost) {
  int32_t local_pfds[SFMT_MAX_POLL_FDS];
  int32_t slot_indices[SFMT_MAX_POLL_FDS];
  int32_t disp[SFMT_MAX_POLL_FDS];
  int32_t count = 0;

  int32_t unid_slots[SFMT_MAX_POLL_FDS];
  int32_t unid_pfds[SFMT_MAX_POLL_FDS];
  int32_t unid_owners[SFMT_MAX_POLL_FDS];
  int32_t unid_children[SFMT_MAX_POLL_FDS];
  int32_t unid_id_slots[SFMT_MAX_POLL_FDS];
  int32_t unid_count = 0;

  int32_t draining_elsewhere = 0;
  int32_t self_pid = (int32_t)getpid();

  /* Transition OCCUPIED -> DRAINING without releasing capacity so concurrent
   * spawns can never steal slots needed to re-insert still-running pidfds. */
  sfmt_table_lock();
  for (int32_t i = 0; i < SFMT_MAX_POLL_FDS; i++) {
    if (g_sfmt_quarantine_slots[i].state == SFMT_QSLOT_OCCUPIED &&
        g_sfmt_quarantine_slots[i].pidfd >= 0) {
      g_sfmt_quarantine_slots[i].state = SFMT_QSLOT_DRAINING;
      if (g_sfmt_quarantine_slots[i].identity_missing != 0) {
        unid_slots[unid_count] = i;
        unid_pfds[unid_count] = g_sfmt_quarantine_slots[i].pidfd;
        unid_owners[unid_count] = g_sfmt_quarantine_slots[i].owner_pid;
        unid_children[unid_count] = g_sfmt_quarantine_slots[i].child_pid;
        unid_id_slots[unid_count] = g_sfmt_quarantine_slots[i].id_slot;
        unid_count++;
      } else {
        slot_indices[count] = i;
        local_pfds[count] = g_sfmt_quarantine_slots[i].pidfd;
        count++;
      }
    } else if (g_sfmt_quarantine_slots[i].state == SFMT_QSLOT_DRAINING) {
      draining_elsewhere++;
    }
  }
  sfmt_table_unlock();

  if (count == 0 && unid_count == 0) {
    if (out_reaped) *out_reaped = 0;
    if (out_still_running) *out_still_running = draining_elsewhere;
    if (out_ownership_lost) *out_ownership_lost = 0;
    return draining_elsewhere > 0 ? -EAGAIN : 0;
  }

  /* Attempt spawn-identity recovery for any unidentified quarantine entries.
   * Recovered entries join the verified tracked reap pass; entries whose fstat
   * still fails are drained via direct exit confirmation without ever closing
   * an unconfirmed live descriptor as OWNERSHIP_LOST. */
  int32_t unid_reaped = 0;
  int32_t unid_still = 0;
  for (int32_t u = 0; u < unid_count; u++) {
    int32_t idx = unid_slots[u];
    int32_t pfd = unid_pfds[u];
    int32_t own = unid_owners[u];
    int32_t ch = unid_children[u];
    int32_t ids = unid_id_slots[u];
    struct stat st;
    if (own == self_pid && ch > 0 && ids >= 0 &&
        sfmt_probe_unidentified_fstat(pfd, &st) == 0 && st.st_ino != 0) {
      sfmt_commit_pidfd_identity_slot(
          ids, pfd, ch, self_pid, (uint64_t)st.st_dev, (uint64_t)st.st_ino);
      sfmt_table_lock();
      g_sfmt_quarantine_slots[idx].identity_missing = 0;
      g_sfmt_quarantine_slots[idx].id_slot = -1;
      sfmt_table_unlock();
      slot_indices[count] = idx;
      local_pfds[count] = pfd;
      count++;
      continue;
    }
    int32_t ud = sfmt_drain_unidentified_pidfd(pfd, own, self_pid, grace_ms, flags);
    if (ud == SFMT_REAP_CONFIRMED_EXITED) {
      (void)close(pfd);
      if (ids >= 0) {
        sfmt_release_pidfd_identity_slot(ids);
      }
      sfmt_table_lock();
      g_sfmt_quarantine_slots[idx].pidfd = -1;
      g_sfmt_quarantine_slots[idx].identity_missing = 0;
      g_sfmt_quarantine_slots[idx].owner_pid = 0;
      g_sfmt_quarantine_slots[idx].child_pid = 0;
      g_sfmt_quarantine_slots[idx].id_slot = -1;
      g_sfmt_quarantine_slots[idx].state = SFMT_QSLOT_FREE;
      sfmt_table_unlock();
      unid_reaped++;
    } else {
      sfmt_table_lock();
      g_sfmt_quarantine_slots[idx].pidfd = pfd;
      g_sfmt_quarantine_slots[idx].identity_missing = 1;
      g_sfmt_quarantine_slots[idx].owner_pid = own;
      g_sfmt_quarantine_slots[idx].child_pid = ch;
      g_sfmt_quarantine_slots[idx].id_slot = ids;
      g_sfmt_quarantine_slots[idx].state = SFMT_QSLOT_OCCUPIED;
      sfmt_table_unlock();
      unid_still++;
    }
  }

  int32_t rc = 0;
  int32_t reaped_n = unid_reaped;
  int32_t still_n = unid_still;
  int32_t lost_n = 0;
  if (count > 0) {
    rc = sfmt_kill_and_reap_pidfds_tracked(
        local_pfds, count, grace_ms, flags, disp);
    /* Return any still-running pidfd into its own held DRAINING slot; release
     * only slots whose exit or terminal ownership-loss was confirmed. */
    sfmt_table_lock();
    for (int32_t k = 0; k < count; k++) {
      int32_t idx = slot_indices[k];
      if (disp[k] == SFMT_REAP_RETRYABLE_STILL_RUNNING && local_pfds[k] >= 0) {
        g_sfmt_quarantine_slots[idx].pidfd = local_pfds[k];
        g_sfmt_quarantine_slots[idx].identity_missing = 0;
        g_sfmt_quarantine_slots[idx].id_slot = -1;
        g_sfmt_quarantine_slots[idx].state = SFMT_QSLOT_OCCUPIED;
        still_n++;
      } else {
        if (disp[k] == SFMT_REAP_CONFIRMED_EXITED) {
          reaped_n++;
        } else {
          lost_n++;
        }
        g_sfmt_quarantine_slots[idx].pidfd = -1;
        g_sfmt_quarantine_slots[idx].identity_missing = 0;
        g_sfmt_quarantine_slots[idx].owner_pid = 0;
        g_sfmt_quarantine_slots[idx].child_pid = 0;
        g_sfmt_quarantine_slots[idx].id_slot = -1;
        g_sfmt_quarantine_slots[idx].state = SFMT_QSLOT_FREE;
      }
    }
    sfmt_table_unlock();
  }

  if (out_reaped) *out_reaped = reaped_n;
  if (out_still_running) *out_still_running = still_n + draining_elsewhere;
  if (out_ownership_lost) *out_ownership_lost = lost_n;
  if (lost_n > 0) {
    return rc < 0 ? rc : -ECHILD;
  }
  if (still_n + draining_elsewhere > 0) {
    return -EAGAIN;
  }
  return reaped_n;
}

SFMT_PARENT_SEC int32_t sfmt_reap_quarantined_spawn_pidfds(
    int32_t grace_ms, int32_t flags) {
  return sfmt_reap_quarantined_spawn_pidfds_detailed(
      grace_ms, flags, NULL, NULL, NULL);
}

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
int32_t sfmt_close_fd(int32_t fd) {
  if (fd >= 0) {
    sfmt_unregister_pidfd_identity(fd);
    return close(fd) != 0 ? -1 : 0;
  }
  return 0;
}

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
  int irc = -1;
  int ierr = 0;
  for (int attempt = 0; attempt < 50; attempt++) {
    memset(&info, 0, sizeof(info));
    info.mask = PIDFD_INFO_EXIT | PIDFD_INFO_PID;
    irc = ioctl(pidfd, PIDFD_GET_INFO, &info);
    if (irc == 0) break;
    ierr = errno ? errno : EIO;
    if (ierr == EINTR) continue;
    if (ierr == ESRCH) {
      /* On Linux CLONE_AUTOREAP, a few-microsecond window exists between
       * exit_notify() (POLLIN wakeup) and release_task()->pidfs_exit()
       * populating PIDFD_INFO_EXIT, during which PIDFD_GET_INFO returns ESRCH. */
      struct pollfd pf = {.fd = pidfd, .events = POLLIN, .revents = 0};
      if (poll(&pf, 1, 0) > 0 && (pf.revents & (POLLIN | POLLHUP)) != 0) {
        struct timespec sl = {0, 100000}; /* 100 us */
        (void)nanosleep(&sl, NULL);
        continue;
      }
    }
    return -ierr;
  }
  if (irc != 0) {
    return -(ierr ? ierr : EIO);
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

/*
 * Pure decimal FD parser for the raw-syscall child pre-exec `/proc/self/fd`
 * walker (zero libc calls, zero malloc, zero locks).
 */
SFMT_PARENT_SEC static int sfmt_parse_nonneg_fd_raw(const char *s, int *out_fd) {
  if (!s || s[0] == '\0' || !out_fd) return -1;
  int val = 0;
  for (size_t i = 0; s[i] != '\0'; i++) {
    char c = s[i];
    if (c < '0' || c > '9') return -1;
    int d = (int)(c - '0');
    if (val > (INT_MAX - d) / 10) return -1;
    val = val * 10 + d;
  }
  *out_fd = val;
  return 0;
}

/*
 * Raw-syscall fallback when `close_range(CLOSE_RANGE_CLOEXEC)` fails (`SFC-014`):
 * Walks `/proc/self/fd` via `SYS_openat` + `SYS_getdents64` (NO hardcoded
 * 65,536 FD cap!) and sets `FD_CLOEXEC` via `SYS_fcntl` on EVERY non-IPC
 * descriptor > 2 (`fd != SFMT_WORKER_FD`). Fails closed via
 * `sfmt_child_report_and_exit` if `/proc/self/fd` cannot be walked or any
 * descriptor cannot be verified CLOEXEC.
 */
SFMT_PARENT_SEC static void sfmt_child_cloexec_via_procfs(int err_pipe_wr) {
  _Static_assert(offsetof(struct sfmt_linux_dirent64, d_reclen) == 16 &&
                     offsetof(struct sfmt_linux_dirent64, d_name) == 19,
                 "linux_dirent64 ABI offsets");
  long dir_fd = syscall(SYS_openat, AT_FDCWD, "/proc/self/fd",
                        O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0);
  if (dir_fd < 0) {
    sfmt_child_report_and_exit(err_pipe_wr, errno ? errno : ENOENT);
  }
  uint8_t dents_buf[4096];
  for (;;) {
    long nread = syscall(SYS_getdents64, (int)dir_fd, dents_buf, sizeof(dents_buf));
    if (nread < 0) {
      if (errno == EINTR) continue;
      int saved = errno ? errno : EIO;
      (void)syscall(SYS_close, (int)dir_fd);
      sfmt_child_report_and_exit(err_pipe_wr, saved);
    }
    if (nread == 0) break;
    long pos = 0;
    while (pos < nread) {
      if (nread - pos < 20) {
        (void)syscall(SYS_close, (int)dir_fd);
        sfmt_child_report_and_exit(err_pipe_wr, EIO);
      }
      uint16_t reclen = sfmt_read_u16_le(dents_buf + pos + 16);
      if (reclen < 20 || pos + (long)reclen > nread) {
        (void)syscall(SYS_close, (int)dir_fd);
        sfmt_child_report_and_exit(err_pipe_wr, EIO);
      }
      const char *name = (const char *)(dents_buf + pos + 19);
      /* Skip "." and ".."; every other entry in /proc/self/fd MUST be a decimal FD. */
      if (!(name[0] == '.' &&
            (name[1] == '\0' || (name[1] == '.' && name[2] == '\0')))) {
        int fd = -1;
        if (sfmt_parse_nonneg_fd_raw(name, &fd) != 0) {
          (void)syscall(SYS_close, (int)dir_fd);
          sfmt_child_report_and_exit(err_pipe_wr, EIO);
        }
        if (fd > 2 && fd != SFMT_WORKER_FD && fd != (int)dir_fd) {
          if (syscall(SYS_fcntl, fd, F_SETFD, FD_CLOEXEC) != 0) {
            int saved = errno ? errno : EBADF;
            (void)syscall(SYS_close, (int)dir_fd);
            sfmt_child_report_and_exit(err_pipe_wr, saved);
          }
        }
      }
      pos += (long)reclen;
    }
  }
  (void)syscall(SYS_close, (int)dir_fd);
}

SFMT_PARENT_SEC static int32_t sfmt_spawn_worker_fd_core(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t injected_clone3_errno, int32_t exec_timeout_ms,
    int32_t test_pre_exec_delay_ms, int32_t launch_reap_flags,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  char path[SFMT_MAX_PATH], wid_buf[32], ppid_buf[32], fd_buf[16];
  char *envp[2], *argv[8];
  struct stat st;
  int sv[2] = {-1, -1}, err_pipe[2] = {-1, -1};
  int devnull_in = -1, devnull_out = -1, dup_exec = -1;
  int pidfd = -1;
  int32_t q_slot = -1;
  int32_t id_slot = -1;
  int32_t rc = -EIO;

  g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_NONE;

  if (exec_fd < 0 || !out_fd || !out_pid || !out_pidfd || worker_id < 0 ||
      exec_timeout_ms < 0 || test_pre_exec_delay_ms < 0 ||
      test_pre_exec_delay_ms > 10000) {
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
   * production paths always pass `injected_clone3_errno == 0`). */
  if (injected_clone3_errno > 0) {
    g_sfmt_last_spawn_fail_class = sfmt_classify_clone3_errno(injected_clone3_errno);
    return -injected_clone3_errno;
  }

  /* Fail-closed zero remaining startup budget BEFORE touching clone3 or FDs. */
  if (exec_timeout_ms == 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_TIMEOUT;
    return -ETIMEDOUT;
  }

  int64_t start_ms = sfmt_monotonic_ms();
  if (start_ms <= 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_CLONE3_OTHER;
    return -EIO;
  }
  int64_t deadline_ms = start_ms + (int64_t)exec_timeout_ms;

  /* Pre-reserve BOTH a quarantine slot and a pidfs identity slot BEFORE clone3
   * so launch fails closed with `-ENOSPC` if capacity is exhausted, guaranteeing
   * an unconfirmed live pidfd is NEVER dropped or closed post-clone3. */
  int32_t self_pid = (int32_t)getpid();
  q_slot = sfmt_quarantine_reserve_slot();
  if (q_slot < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_WORKER_LOST;
    return -ENOSPC;
  }
  id_slot = sfmt_reserve_pidfd_identity_slot(self_pid);
  if (id_slot < 0) {
    sfmt_quarantine_release_slot(q_slot);
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_WORKER_LOST;
    return -ENOSPC;
  }

  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, sv) != 0) {
    rc = -(errno ? errno : EIO);
    goto fail;
  }
  if (pipe2(err_pipe, O_CLOEXEC) != 0) {
    rc = -(errno ? errno : EMFILE);
    goto fail;
  }
  if (fcntl(err_pipe[0], F_SETFL, O_NONBLOCK) != 0) {
    rc = -(errno ? errno : EIO);
    goto fail;
  }
  do { devnull_in = open("/dev/null", O_RDONLY | O_CLOEXEC); } while (devnull_in < 0 && errno == EINTR);
  if (devnull_in < 0) { rc = -(errno ? errno : ENOENT); goto fail; }
  do { devnull_out = open("/dev/null", O_WRONLY | O_CLOEXEC); } while (devnull_out < 0 && errno == EINTR);
  if (devnull_out < 0) { rc = -(errno ? errno : ENOENT); goto fail; }

  /* Stage every child-needed FD at >= SFMT_MIN_STAGE_FD (5) with FD_CLOEXEC
   * so child dup3(src, 0..3, 0) never collides and close_range(4, ~0U, CLOEXEC)
   * (or the `/proc/self/fd` fallback) closes all staged + leaked parent FDs at execveat. */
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

  /* Prepare all child arguments and raw kernel signal structures completely
   * in the parent BEFORE clone3 (zero malloc/stdio/libc in pre-exec child). */
  snprintf(fd_buf, sizeof(fd_buf), "%d", SFMT_WORKER_FD);
  snprintf(wid_buf, sizeof(wid_buf), "%d", worker_id);
  snprintf(ppid_buf, sizeof(ppid_buf), "%d", (int)self_pid);
  argv[0] = path; argv[1] = "--sfmt-fd"; argv[2] = fd_buf;
  argv[3] = "--worker-id"; argv[4] = wid_buf;
  argv[5] = "--ppid"; argv[6] = ppid_buf; argv[7] = NULL;
  envp[0] = "LC_ALL=C"; envp[1] = NULL;

  struct timespec child_delay;
  child_delay.tv_sec = (time_t)(test_pre_exec_delay_ms / 1000);
  child_delay.tv_nsec = (long)(test_pre_exec_delay_ms % 1000) * 1000000L;

  pid_t pgid_target = pgid_hint > 0 ? (pid_t)pgid_hint : (pid_t)0;
  sigset_t all_sigs, saved_mask;
  sigfillset(&all_sigs);
  sigemptyset(&saved_mask);

  sfmt_kernel_sigaction_t def_ksa;
  memset(&def_ksa, 0, sizeof(def_ksa));
  def_ksa.k_sa_handler = SIG_DFL;
  const uint64_t empty_kset = 0ULL;
  const int max_catchable_sig = (NSIG > 65) ? 64 : (NSIG - 1);

  /* Atomic Linux clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal = 0).
   * Separate address space (no CLONE_VM / CLONE_FILES / CLONE_SIGHAND).
   * Parent signal mask acquisition via pthread_sigmask is MANDATORY (`SFC-015`):
   * fail launch closed if masking fails so no host handler can run in the
   * child pre-exec window. */
  struct clone_args cl_args;
  memset(&cl_args, 0, sizeof(cl_args));
  cl_args.flags = CLONE_PIDFD | CLONE_AUTOREAP;
  cl_args.pidfd = (uint64_t)(uintptr_t)&pidfd;
  cl_args.exit_signal = 0ULL;

  int mask_err = pthread_sigmask(SIG_SETMASK, &all_sigs, &saved_mask);
  if (mask_err != 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_CLONE3_OTHER;
    rc = -(mask_err > 0 ? mask_err : EIO);
    goto fail;
  }

  long child = syscall(SYS_clone3, &cl_args, sizeof(cl_args));
  int clone_errno = (child < 0) ? errno : 0;

  if (child == 0) {
    /* Minimal raw-syscall-ONLY child pre-exec window (`SFC-014`/`SFC-015`):
     * ZERO libc locks, ZERO malloc, ZERO stdio, ZERO libc sigaction/sigprocmask,
     * ZERO exit() (all errors report via SYS_write + SYS_exit_group). */
    if (syscall(SYS_setpgid, 0, pgid_target) != 0) {
      sfmt_child_report_and_exit(err_pipe[1], errno ? errno : EPERM);
    }
    /* Reset ALL catchable signal dispositions (1..NSIG-1, skipping SIGKILL/SIGSTOP)
     * to SIG_DFL via raw SYS_rt_sigaction BEFORE unmasking, checking every status. */
    for (int sig = 1; sig <= max_catchable_sig; sig++) {
      if (sig == SIGKILL || sig == SIGSTOP) continue;
      if (syscall(SYS_rt_sigaction, sig, &def_ksa, NULL, sizeof(def_ksa.k_sa_mask)) != 0) {
        sfmt_child_report_and_exit(err_pipe[1], errno ? errno : EINVAL);
      }
    }
    /* Test-only pre-exec stall injection (always 0 in production callers).
     * Runs before unmasking so SIGKILL terminates immediately while SIGTERM is
     * deferred, enabling deterministic timeout and quarantine-retry fixtures. */
    if (test_pre_exec_delay_ms > 0) {
      (void)syscall(SYS_nanosleep, &child_delay, NULL);
    }
    if (syscall(SYS_rt_sigprocmask, SIG_SETMASK, &empty_kset, NULL,
                sizeof(empty_kset)) != 0) {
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
      /* Fallback: walk /proc/self/fd via SYS_openat/SYS_getdents64 with NO 65536 cap;
       * fails launch closed if complete descriptor closure cannot be guaranteed. */
      sfmt_child_cloexec_via_procfs(err_pipe[1]);
    }
    (void)syscall(SYS_execveat, use_exec_fd, "", argv, envp, AT_EMPTY_PATH);
    sfmt_child_report_and_exit(err_pipe[1], errno ? errno : ENOEXEC);
  }

  /* Parent path: immediately restore host signal mask and drop child-only FDs. */
  int unmask_err = pthread_sigmask(SIG_SETMASK, &saved_mask, NULL);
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
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_WORKER_LOST;
    rc = -EIO;
    goto fail;
  }

  /* Commit spawn-time pidfs identity (`st_dev`, `st_ino`, `self_pid`, `child`)
   * into the pre-reserved identity slot immediately so every reap pass
   * (including quarantine retries) verifies both `st_ino` and `ppid` (`SFC-038`). */
  struct stat pfd_st;
  if (sfmt_probe_unidentified_fstat(pidfd, &pfd_st) != 0 || pfd_st.st_ino == 0) {
    int saved = errno ? errno : EIO;
    (void)syscall(SYS_pidfd_send_signal, pidfd, SIGKILL, NULL, 0U);
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_WORKER_LOST;
    sfmt_quarantine_commit_unidentified_slot(
        q_slot, pidfd, self_pid, (int32_t)child, id_slot);
    q_slot = -1;
    id_slot = -1;
    pidfd = -1;
    rc = -saved;
    goto fail;
  }
  sfmt_commit_pidfd_identity_slot(
      id_slot, pidfd, (int32_t)child, self_pid,
      (uint64_t)pfd_st.st_dev, (uint64_t)pfd_st.st_ino);
  id_slot = -1;

  if (fcntl(pidfd, F_SETFD, FD_CLOEXEC) != 0) {
    int saved = errno ? errno : EIO;
    int32_t fail_disp = 0;
    int32_t reap_rc = sfmt_kill_and_reap_pidfds_tracked(
        &pidfd, 1, 0, launch_reap_flags, &fail_disp);
    int32_t fail_class = SFMT_SPAWN_FAIL_EXEC;
    int32_t must_quarantine = 0;
    rc = sfmt_classify_launch_cleanup(
        reap_rc, fail_disp, saved, &fail_class, &must_quarantine);
    g_sfmt_last_spawn_fail_class = fail_class;
    if (must_quarantine && pidfd >= 0) {
      sfmt_quarantine_commit_slot(q_slot, pidfd);
      q_slot = -1;
      pidfd = -1;
    }
    goto fail;
  }

  /* Observe BOTH the non-blocking O_CLOEXEC error pipe AND `pidfd` under the
   * strict `CLOCK_MONOTONIC` deadline (`SFC-015`): EOF with 0 bytes confirms
   * `execveat` succeeded; any error bytes, timeout, pipe error, or parent
   * signal-mask restoration failure runs tracked teardown preserving ownership. */
  int32_t child_err = 0;
  size_t got = 0;
  uint8_t *ebuf = (uint8_t *)&child_err;
  int pipe_eof = 0;
  int timed_out = 0;
  int pipe_io_err = 0;
  int child_exited_no_eof = 0;

  if (unmask_err != 0) {
    pipe_io_err = unmask_err > 0 ? unmask_err : EIO;
  } else {
    while (got < sizeof(child_err) && !pipe_eof && !timed_out &&
           pipe_io_err == 0 && !child_exited_no_eof) {
      while (got < sizeof(child_err)) {
        ssize_t n = read(err_pipe[0], ebuf + got, sizeof(child_err) - got);
        if (n > 0) {
          got += (size_t)n;
        } else if (n == 0) {
          pipe_eof = 1;
          break;
        } else if (errno == EINTR) {
          continue;
        } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
          break;
        } else {
          pipe_io_err = errno ? errno : EIO;
          break;
        }
      }
      if (got >= sizeof(child_err) || pipe_eof || pipe_io_err != 0) break;

      int64_t now_ms = sfmt_monotonic_ms();
      if (now_ms <= 0) {
        pipe_io_err = EIO;
        break;
      }
      int64_t rem_ms = deadline_ms - now_ms;
      if (rem_ms <= 0) {
        timed_out = 1;
        break;
      }

      struct pollfd pfds[2];
      pfds[0].fd = err_pipe[0];
      pfds[0].events = POLLIN;
      pfds[0].revents = 0;
      pfds[1].fd = pidfd;
      pfds[1].events = POLLIN;
      pfds[1].revents = 0;

      int prc = poll(pfds, 2, rem_ms > INT_MAX ? INT_MAX : (int)rem_ms);
      if (prc < 0) {
        if (errno == EINTR) continue;
        pipe_io_err = errno ? errno : EIO;
        break;
      }
      if (prc == 0) {
        timed_out = 1;
        break;
      }

      while (got < sizeof(child_err)) {
        ssize_t n = read(err_pipe[0], ebuf + got, sizeof(child_err) - got);
        if (n > 0) {
          got += (size_t)n;
        } else if (n == 0) {
          pipe_eof = 1;
          break;
        } else if (errno == EINTR) {
          continue;
        } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
          break;
        } else {
          pipe_io_err = errno ? errno : EIO;
          break;
        }
      }
      if (got >= sizeof(child_err) || pipe_eof || pipe_io_err != 0) break;

      if ((pfds[1].revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) != 0) {
        child_exited_no_eof = 1;
        break;
      }
    }
  }
  close(err_pipe[0]); err_pipe[0] = -1;

  if (got > 0 || timed_out || pipe_io_err != 0 || child_exited_no_eof) {
    /* Child failed or stalled before/at execveat. Confirm exit strictly through
     * owned pidfd; NEVER discard reap status or close an unconfirmed live pidfd! */
    int32_t primary_err = (got > 0 && child_err > 0)
                              ? child_err
                              : (timed_out ? ETIMEDOUT
                                           : (pipe_io_err ? pipe_io_err : ENOEXEC));
    int32_t reap_grace_ms = timed_out ? 0 : 20;
    int32_t fail_disp = 0;
    int32_t reap_rc = sfmt_kill_and_reap_pidfds_tracked(
        &pidfd, 1, reap_grace_ms, launch_reap_flags, &fail_disp);
    int32_t fail_class = SFMT_SPAWN_FAIL_EXEC;
    int32_t must_quarantine = 0;
    rc = sfmt_classify_launch_cleanup(
        reap_rc, fail_disp, primary_err, &fail_class, &must_quarantine);
    g_sfmt_last_spawn_fail_class = fail_class;
    if (must_quarantine && pidfd >= 0) {
      /* Pre-reserved q_slot is guaranteed available: lossless ownership transfer. */
      sfmt_quarantine_commit_slot(q_slot, pidfd);
      q_slot = -1;
      pidfd = -1;
    }
    goto fail;
  }

  sfmt_quarantine_release_slot(q_slot);
  q_slot = -1;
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
  if (pidfd >= 0 && q_slot >= 0) {
    /* Lossless invariant: NEVER close an unconfirmed live pidfd. */
    sfmt_quarantine_commit_slot(q_slot, pidfd);
    q_slot = -1;
    pidfd = -1;
  }
  if (q_slot >= 0) sfmt_quarantine_release_slot(q_slot);
  if (id_slot >= 0) sfmt_release_pidfd_identity_slot(id_slot);
  return rc;
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd_with_deadline(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t exec_timeout_ms,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  return sfmt_spawn_worker_fd_core(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, 0, exec_timeout_ms,
      0, SFMT_REAP_FLAG_ALLOW_SIGKILL, out_fd, out_pid, out_pidfd);
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  return sfmt_spawn_worker_fd_core(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, 0,
      SFMT_SPAWN_EXEC_TIMEOUT_MS, 0, SFMT_REAP_FLAG_ALLOW_SIGKILL,
      out_fd, out_pid, out_pidfd);
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd_test_inject_errno(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t sim_clone3_errno,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  int32_t eff = sim_clone3_errno > 0 ? sim_clone3_errno : EINVAL;
  return sfmt_spawn_worker_fd_core(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, eff,
      SFMT_SPAWN_EXEC_TIMEOUT_MS, 0, SFMT_REAP_FLAG_ALLOW_SIGKILL,
      out_fd, out_pid, out_pidfd);
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_fd_test_launch_stall(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t exec_timeout_ms,
    int32_t pre_exec_delay_ms, int32_t launch_reap_flags,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  return sfmt_spawn_worker_fd_core(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, 0, exec_timeout_ms,
      pre_exec_delay_ms, launch_reap_flags, out_fd, out_pid, out_pidfd);
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker_timed(
    const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t exec_timeout_ms,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  if (!out_fd || !out_pid || !out_pidfd || worker_id < 0 || exec_timeout_ms < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return -EINVAL;
  }
  *out_fd = -1; *out_pid = -1; *out_pidfd = -1;
  if (exec_timeout_ms == 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_TIMEOUT;
    return -ETIMEDOUT;
  }
  int32_t exec_fd = sfmt_open_exec_fd(bin_path, bin_len);
  if (exec_fd < 0) {
    g_sfmt_last_spawn_fail_class = SFMT_SPAWN_FAIL_ARG;
    return exec_fd;
  }
  int32_t rc = sfmt_spawn_worker_fd_with_deadline(
      exec_fd, bin_path, bin_len, worker_id, pgid_hint, exec_timeout_ms,
      out_fd, out_pid, out_pidfd);
  close(exec_fd);
  return rc;
}

SFMT_PARENT_SEC int32_t sfmt_spawn_worker(
    const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd) {
  return sfmt_spawn_worker_timed(
      bin_path, bin_len, worker_id, pgid_hint, SFMT_SPAWN_EXEC_TIMEOUT_MS,
      out_fd, out_pid, out_pidfd);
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
 * spawn-recorded `fstat(pidfd)` (`st_dev`/`st_ino`) identity verification,
 * `waitid(P_PIDFD, pidfd, &si, WEXITED | WNOHANG | __WALL)`, and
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
    int32_t recorded_ppid = 0;
    int32_t ino_match =
        sfmt_verify_pidfd_identity(pidfds[i], self_pid, &recorded_ppid);

    siginfo_t si;
    int wrc = -1;
    int werr = 0;
    struct pidfd_info pinfo;
    int irc = -1;
    for (int probe = 0; probe < 50; probe++) {
      do {
        memset(&si, 0, sizeof(si));
        wrc = waitid(P_PIDFD, (id_t)pidfds[i], &si, WEXITED | WNOHANG | __WALL);
      } while (wrc < 0 && errno == EINTR);
      werr = (wrc < 0) ? errno : 0;

      do {
        memset(&pinfo, 0, sizeof(pinfo));
        pinfo.mask = PIDFD_INFO_EXIT | PIDFD_INFO_PID;
        irc = ioctl(pidfds[i], PIDFD_GET_INFO, &pinfo);
      } while (irc < 0 && errno == EINTR);

      if (irc == 0) {
        /* Wait briefly when a verified CLONE_AUTOREAP child is in the
         * EXIT_DEAD -> pidfs_exit() transition (waitid=ECHILD, live
         * PIDFD_INFO_PID with ppid==self_pid, PIDFD_INFO_EXIT not yet set). */
        if (ino_match != 0 && wrc < 0 && werr == ECHILD &&
            (pinfo.mask & PIDFD_INFO_EXIT) == 0 &&
            (pinfo.mask & PIDFD_INFO_PID) != 0 &&
            (int32_t)pinfo.ppid == self_pid) {
          struct timespec sl = {0, 100000}; /* 100 us */
          (void)nanosleep(&sl, NULL);
          continue;
        }
        break;
      }
      /* Transient Linux CLONE_AUTOREAP exit_notify()->pidfs_exit() ESRCH window
       * ONLY for an already-verified spawn-owned pidfs inode (`ino_match != 0`). */
      if (ino_match != 0 && errno == ESRCH) {
        struct timespec sl = {0, 100000}; /* 100 us */
        (void)nanosleep(&sl, NULL);
        continue;
      }
      break;
    }
    int32_t has_exit = (irc == 0 && (pinfo.mask & PIDFD_INFO_EXIT) != 0) ? 1 : 0;
    int32_t info_ppid = 0;
    if (irc == 0 && (pinfo.mask & PIDFD_INFO_PID) != 0) {
      info_ppid = (int32_t)pinfo.ppid;
    } else if (irc == 0 && has_exit != 0 && ino_match != 0) {
      /* On Linux CLONE_AUTOREAP, once the task exits its task_struct is reaped
       * and PIDFD_INFO_PID is cleared while PIDFD_INFO_EXIT persists on the
       * immutable pidfs inode verified by ino_match == 1 above. */
      info_ppid = recorded_ppid;
    }

    int32_t next_d = sfmt_classify_pidfd_reap_disposition_v2(
        pidfds[i], wrc, (int32_t)si.si_pid, werr,
        1 /* autoreap_mode */, irc, has_exit, info_ppid, self_pid, ino_match);
    if (next_d == SFMT_REAP_CONFIRMED_EXITED) {
      sfmt_unregister_pidfd_identity(pidfds[i]);
      (void)close(pidfds[i]);
      pidfds[i] = -1;
      disp[i] = SFMT_REAP_CONFIRMED_EXITED;
      (*reaped)++;
      (*remaining)--;
    } else if (next_d == SFMT_REAP_OWNERSHIP_LOST) {
      sfmt_unregister_pidfd_identity(pidfds[i]);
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
