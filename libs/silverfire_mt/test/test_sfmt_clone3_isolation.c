/*
 * Live Linux Process-Ownership & Isolation Fixture (`SFC-015`, `SFC-016`, `SFC-031`, `SFC-038`).
 *
 * Proves live on the host kernel:
 *   (a) Atomic `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal = 0)` + `execveat`
 *       preserves exclusive non-SIGCHLD exit ownership across `execveat`, delivers
 *       an owned `O_CLOEXEC` `pidfd` on creation even for immediately-exiting workers,
 *       restores an empty signal mask and default signal dispositions, closes all
 *       inherited FDs above FD 3, survives ephemeral creating-thread exit (no
 *       `PR_SET_PDEATHSIG`), and cleans up cleanly on exec failure (`ENOEXEC`).
 *   (b) Competing `waitpid(-1, ..., 0)` AND competing `waitpid(-1, ..., __WALL)`
 *       host reapers CANNOT steal the admitted worker (`ECHILD`), while negative
 *       controls prove LIVE that (i) plain `clone3(CLONE_PIDFD, exit_signal = 0)`
 *       WITHOUT `CLONE_AUTOREAP` loses exclusive ownership across `execveat`
 *       (whereas in mainline Linux `kernel/signal.c:do_notify_parent()` also
 *       forces `exit_signal` to `SIGCHLD` when `tsk->parent_exec_id != parent->self_exec_id`),
 *       and (ii) `SIGCHLD`-class launch (matching glibc 2.43 `pidfd_spawn`) is
 *       stolen by `waitpid(-1, 0)` and `CLONE_AUTOREAP` (`(1ULL << 34)`) rejects
 *       `exit_signal = SIGCHLD` with `EINVAL`.
 *   (c) `SIGCHLD = SIG_IGN` and `SA_NOCLDWAIT` do NOT defeat worker exit ownership:
 *       `PIDFD_GET_INFO(PIDFD_INFO_EXIT)` preserves exact exit status and
 *       `sfmt_kill_and_reap_pidfds_tracked` confirms exit cleanly.
 *   (d) `pidfd_send_signal` terminates hung `SIGTERM`-ignoring workers cleanly
 *       (`RETRYABLE_STILL_RUNNING` -> `SIGKILL` -> `CONFIRMED_EXITED`), foreign
 *       `self_pidfd` fails closed with `OWNERSHIP_LOST` (`-ECHILD`) BEFORE sending
 *       any signal, and 32-worker PID churn leaks zero FDs and signals zero
 *       unrelated processes.
 *   (e) Real Linux `seccomp(SECCOMP_SET_MODE_FILTER)` BPF filters returning
 *       `ENOSYS`, `EPERM`, and `EINVAL` from `SYS_clone3` (plus simulated hooks)
 *       yield distinct typed refusals (`SFMT_SPAWN_FAIL_CLONE3_ENOSYS`,
 *       `SFMT_SPAWN_FAIL_CLONE3_EPERM`, `SFMT_SPAWN_FAIL_CLONE3_EINVAL`) with
 *       zero unisolated fallback and zero leaked FDs.
 */
#define _GNU_SOURCE
#define SFMT_TEST_INJECT_UNIDENTIFIED_FSTAT 1

#include "../csrc/sfmt_pool.c"

#include <assert.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <pthread.h>
#include <stddef.h>
#include <sys/prctl.h>
#include <sys/utsname.h>

#if defined(__aarch64__)
#define SFMT_SECCOMP_ARCH AUDIT_ARCH_AARCH64
#elif defined(__x86_64__)
#define SFMT_SECCOMP_ARCH AUDIT_ARCH_X86_64
#else
#error "Unsupported Linux architecture for seccomp BPF fixture"
#endif

static int write_all_nb(int fd, const uint8_t *buf, int len) {
  int off = 0;
  int32_t fds[1] = {fd}, want[1] = {2}, rev[1] = {0};
  while (off < len) {
    int32_t n = sfmt_nb_write(fd, buf, len, off, len - off);
    if (n > 0) {
      off += n;
    } else if (n == 0) {
      if (sfmt_poll_fds(fds, want, rev, 1, sfmt_monotonic_ms() + 5000) <= 0) {
        return -1;
      }
    } else {
      return -1;
    }
  }
  return 0;
}

static int read_all_nb(int fd, uint8_t *buf, int len, int64_t deadline_ms) {
  int off = 0;
  int32_t fds[1] = {fd}, want[1] = {1}, rev[1] = {0};
  while (off < len) {
    int32_t n = sfmt_nb_read(fd, buf, len, off, len - off);
    if (n > 0) {
      off += n;
    } else if (n == 0) {
      int32_t rc = deadline_ms > 0
                       ? sfmt_poll_fds(fds, want, rev, 1, deadline_ms)
                       : sfmt_worker_wait_fd(fd, 1);
      if (rc == 0) return -3;
      if (rc < 0) return -1;
    } else {
      return n;
    }
  }
  return 0;
}

/* Mock worker entry invoked when argv[1] == "--sfmt-fd". */
static int run_mock_worker(int fd, int wid, int ppid) {
  /* wid == 30: verify ALL inherited catchable signal dispositions (including
   * SIG_IGN which Linux preserves across execveat unless reset pre-exec!) were
   * reset to SIG_DFL BEFORE sfmt_worker_bootstrap touches SIGPIPE. */
  if (wid == 30) {
    const int check_sigs[] = {
        SIGHUP, SIGINT, SIGPIPE, SIGALRM, SIGTERM, SIGUSR1, SIGUSR2, SIGCHLD,
        SIGRTMIN,
    };
    for (size_t i = 0; i < sizeof(check_sigs) / sizeof(check_sigs[0]); i++) {
      struct sigaction cur_sa;
      memset(&cur_sa, 0, sizeof(cur_sa));
      if (sigaction(check_sigs[i], NULL, &cur_sa) != 0) _exit(31);
      if (cur_sa.sa_handler != SIG_DFL) _exit(32 + (int)i);
    }
  }
  int32_t my_pid = sfmt_worker_bootstrap(ppid);
  struct rlimit rl;
  if (getrlimit(RLIMIT_CORE, &rl) != 0 || rl.rlim_cur != 0) _exit(11);
  if (sfmt_count_open_fds() != 4) _exit(12);

  /* Verify empty signal mask at exec. */
  sigset_t cur;
  sigemptyset(&cur);
  if (sigprocmask(SIG_SETMASK, NULL, &cur) != 0) _exit(13);
  if (sigismember(&cur, SIGTERM) || sigismember(&cur, SIGINT) ||
      sigismember(&cur, SIGUSR1) || sigismember(&cur, SIGUSR2) ||
      sigismember(&cur, SIGHUP) || sigismember(&cur, SIGCHLD)) {
    _exit(14);
  }

  /* wid == 10 or 30: immediate exit(0). */
  if (wid == 10 || wid == 30) {
    _exit(0);
  }
  /* wid == 11: immediate exit(42) (tests exact exit status preservation). */
  if (wid == 11) {
    _exit(42);
  }
  /* wid == 20: ignore SIGTERM and hang until SIGKILL via pidfd_send_signal. */
  if (wid == 20) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = SIG_IGN;
    sigemptyset(&sa.sa_mask);
    (void)sigaction(SIGTERM, &sa, NULL);
    uint8_t ready[4] = {0xDE, 0xAD, 0xBE, 0xEF};
    (void)write_all_nb(fd, ready, 4);
    for (;;) {
      struct timespec sl = {1, 0};
      (void)nanosleep(&sl, NULL);
    }
  }

  /* Default: send (wid, pid, pgid) and wait for EOF. */
  int32_t info[3] = {wid, my_pid, (int32_t)getpgrp()};
  if (write_all_nb(fd, (const uint8_t *)info, (int)sizeof(info)) != 0) _exit(15);
  uint8_t tmp[8];
  int rc = read_all_nb(fd, tmp, 8, 0);
  if (rc == -2) _exit(0);
  _exit(0);
}

typedef struct {
  int32_t exec_fd;
  const uint8_t *bin_u8;
  int32_t bin_len;
  int32_t fd;
  int32_t pid;
  int32_t pidfd;
  int32_t rc;
} thread_spawn_ctx_t;

static void *ephemeral_thread_spawn(void *arg) {
  thread_spawn_ctx_t *c = (thread_spawn_ctx_t *)arg;
  c->rc = sfmt_spawn_worker_fd(
      c->exec_fd, c->bin_u8, c->bin_len, 7, 0, &c->fd, &c->pid, &c->pidfd);
  return NULL;
}

static int install_clone3_seccomp_errno(uint16_t ret_errno) {
  struct sock_filter filter[] = {
      /* Load arch */
      BPF_STMT(BPF_LD | BPF_W | BPF_ABS, (uint32_t)offsetof(struct seccomp_data, arch)),
      BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SFMT_SECCOMP_ARCH, 1, 0),
      BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
      /* Load syscall nr */
      BPF_STMT(BPF_LD | BPF_W | BPF_ABS, (uint32_t)offsetof(struct seccomp_data, nr)),
      BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, (uint32_t)SYS_clone3, 0, 1),
      BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | (uint32_t)ret_errno),
      BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
  };
  struct sock_fprog prog = {
      .len = (unsigned short)(sizeof(filter) / sizeof(filter[0])),
      .filter = filter,
  };
  if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0) return -1;
  if (prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &prog) != 0) return -1;
  return 0;
}

static void run_seccomp_subtest(
    const char *label, int32_t exec_fd, const uint8_t *bin_u8, int32_t bin_len,
    uint16_t inject_err, int32_t expected_fail_class) {
  /* Use a dedicated isolated child via clone3(CLONE_PIDFD, exit_signal=0) to
   * install an irreversible seccomp BPF filter without tainting the test parent. */
  struct clone_args cl;
  memset(&cl, 0, sizeof(cl));
  int cpfd = -1;
  cl.flags = CLONE_PIDFD | CLONE_AUTOREAP;
  cl.pidfd = (uint64_t)(uintptr_t)&cpfd;
  cl.exit_signal = 0ULL;
  long cpid = syscall(SYS_clone3, &cl, sizeof(cl));
  assert(cpid >= 0);
  if (cpid == 0) {
    if (install_clone3_seccomp_errno(inject_err) != 0) _exit(91);
    int32_t fd_before = sfmt_count_open_fds();
    int32_t fd = -1, pid = -1, pidfd = -1;
    int32_t rc = sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 0, 0, &fd, &pid, &pidfd);
    if (rc != -(int32_t)inject_err) _exit(92);
    if (sfmt_last_spawn_failure_class() != expected_fail_class) _exit(93);
    if (fd != -1 || pid != -1 || pidfd != -1) _exit(94);
    if (sfmt_count_open_fds() != fd_before) _exit(95);
    _exit(0);
  }
  struct pollfd pf = {.fd = cpfd, .events = POLLIN, .revents = 0};
  assert(poll(&pf, 1, 5000) == 1);
  int32_t exit_code = -1;
  assert(sfmt_pidfd_exit_status(cpfd, &exit_code) == 1);
  assert(WIFEXITED(exit_code) && WEXITSTATUS(exit_code) == 0);
  close(cpfd);
  printf("FIXTURE_E_SECCOMP_%s_PASS (rc=-%u, class=%d, zero_fallback, zero_fd_leak)\n",
         label, (unsigned)inject_err, expected_fail_class);
}

static int install_close_range_seccomp_filter(
    uint16_t close_range_err, int block_getdents, uint16_t getdents_err) {
  struct sock_filter filter[] = {
      /* Load arch */
      BPF_STMT(BPF_LD | BPF_W | BPF_ABS, (uint32_t)offsetof(struct seccomp_data, arch)),
      BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SFMT_SECCOMP_ARCH, 1, 0),
      BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
      /* Load syscall nr */
      BPF_STMT(BPF_LD | BPF_W | BPF_ABS, (uint32_t)offsetof(struct seccomp_data, nr)),
      BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, (uint32_t)SYS_close_range, 0, 1),
      BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | (uint32_t)close_range_err),
      BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, (uint32_t)SYS_getdents64, 0, 1),
      BPF_STMT(BPF_RET | BPF_K,
               block_getdents ? (SECCOMP_RET_ERRNO | (uint32_t)getdents_err)
                              : SECCOMP_RET_ALLOW),
      BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
  };
  struct sock_fprog prog = {
      .len = (unsigned short)(sizeof(filter) / sizeof(filter[0])),
      .filter = filter,
  };
  if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0) return -1;
  if (prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &prog) != 0) return -1;
  return 0;
}

static void run_procfs_fd_fallback_subtests(
    int32_t exec_fd, const uint8_t *bin_u8, int32_t bin_len) {
  /* (1) Positive fallback: SYS_close_range returns ENOSYS; child walks /proc/self/fd
   * via SYS_openat/SYS_getdents64 (testing high FD > 65536 when RLIMIT_NOFILE allows)
   * and still reaches worker with sfmt_count_open_fds() == 4! */
  {
    struct clone_args cl;
    memset(&cl, 0, sizeof(cl));
    int cpfd = -1;
    cl.flags = CLONE_PIDFD | CLONE_AUTOREAP;
    cl.pidfd = (uint64_t)(uintptr_t)&cpfd;
    cl.exit_signal = 0ULL;
    long cpid = syscall(SYS_clone3, &cl, sizeof(cl));
    assert(cpid >= 0);
    if (cpid == 0) {
      int p[2] = {-1, -1};
      if (pipe(p) != 0) _exit(81);
      int high_fd = -1;
      struct rlimit rl;
      if (getrlimit(RLIMIT_NOFILE, &rl) == 0 && rl.rlim_cur > 70010) {
        high_fd = dup2(p[0], 70000);
        if (high_fd != 70000) _exit(82);
      }
      if (install_close_range_seccomp_filter((uint16_t)ENOSYS, 0, 0) != 0) _exit(83);
      int32_t wf = -1, wp = -1, wpfd = -1, disp = 0;
      if (sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 10, 0, &wf, &wp, &wpfd) != 0) _exit(84);
      struct pollfd pf = {.fd = wpfd, .events = POLLIN, .revents = 0};
      if (poll(&pf, 1, 5000) != 1) _exit(85);
      int32_t ec = -1;
      if (sfmt_pidfd_exit_status(wpfd, &ec) != 1) _exit(86);
      if (!WIFEXITED(ec) || WEXITSTATUS(ec) != 0) _exit(87);
      (void)sfmt_close_fd(wf);
      if (sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) != 1) _exit(88);
      if (disp != SFMT_REAP_CONFIRMED_EXITED || wpfd != -1) _exit(89);
      if (high_fd >= 0) close(high_fd);
      close(p[0]);
      close(p[1]);
      _exit(0);
    }
    struct pollfd pf = {.fd = cpfd, .events = POLLIN, .revents = 0};
    assert(poll(&pf, 1, 5000) == 1);
    int32_t ec = -1;
    assert(sfmt_pidfd_exit_status(cpfd, &ec) == 1);
    assert(WIFEXITED(ec) && WEXITSTATUS(ec) == 0);
    close(cpfd);
  }

  /* (2) Negative fail-closed: SYS_close_range -> ENOSYS AND SYS_getdents64 -> EACCES;
   * child CANNOT guarantee full descriptor closure, so launch MUST fail closed! */
  {
    struct clone_args cl;
    memset(&cl, 0, sizeof(cl));
    int cpfd = -1;
    cl.flags = CLONE_PIDFD | CLONE_AUTOREAP;
    cl.pidfd = (uint64_t)(uintptr_t)&cpfd;
    cl.exit_signal = 0ULL;
    long cpid = syscall(SYS_clone3, &cl, sizeof(cl));
    assert(cpid >= 0);
    if (cpid == 0) {
      if (install_close_range_seccomp_filter((uint16_t)ENOSYS, 1, (uint16_t)EACCES) != 0) _exit(91);
      int32_t wf = -1, wp = -1, wpfd = -1;
      int32_t rc = sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 10, 0, &wf, &wp, &wpfd);
      if (rc != -EACCES) _exit(92);
      if (sfmt_last_spawn_failure_class() != SFMT_SPAWN_FAIL_EXEC) _exit(93);
      if (wf != -1 || wp != -1 || wpfd != -1) _exit(94);
      _exit(0);
    }
    struct pollfd pf = {.fd = cpfd, .events = POLLIN, .revents = 0};
    assert(poll(&pf, 1, 5000) == 1);
    int32_t ec = -1;
    assert(sfmt_pidfd_exit_status(cpfd, &ec) == 1);
    assert(WIFEXITED(ec) && WEXITSTATUS(ec) == 0);
    close(cpfd);
  }
  printf("FIXTURE_F2_PROCFS_FD_FALLBACK_PASS (close_range=ENOSYS->procfs_cloexec_ok, getdents64=EACCES->fail_closed)\n");
}

typedef struct {
  int32_t grace_ms;
  int32_t flags;
  int32_t rc;
  int32_t reaped;
  int32_t still_running;
  int32_t ownership_lost;
} quarantine_drain_ctx_t;

static void *quarantine_drain_thread(void *arg) {
  quarantine_drain_ctx_t *ctx = (quarantine_drain_ctx_t *)arg;
  ctx->rc = sfmt_reap_quarantined_spawn_pidfds_detailed(
      ctx->grace_ms, ctx->flags,
      &ctx->reaped, &ctx->still_running, &ctx->ownership_lost);
  return NULL;
}

int main(int argc, char **argv) {
  if (argc >= 7 && strcmp(argv[1], "--sfmt-fd") == 0) {
    return run_mock_worker(atoi(argv[2]), atoi(argv[4]), atoi(argv[6]));
  }

  struct utsname uts;
  assert(uname(&uts) == 0);
  printf("LIVE_KERNEL: %s %s %s\n", uts.sysname, uts.release, uts.machine);

  char self_path[SFMT_MAX_PATH];
  ssize_t slen = readlink("/proc/self/exe", self_path, sizeof(self_path) - 1);
  assert(slen > 0 && slen < SFMT_MAX_PATH);
  self_path[slen] = '\0';
  const uint8_t *bin_u8 = (const uint8_t *)self_path;
  int32_t bin_len = (int32_t)slen;

  int32_t fd_base = sfmt_count_open_fds();
  assert(fd_base > 0);

  /* Deliberate non-CLOEXEC leaky pipe in parent: child MUST close it at execveat. */
  int leak_pipe[2] = {-1, -1};
  assert(pipe(leak_pipe) == 0);

  int32_t exec_fd = sfmt_open_exec_fd(bin_u8, bin_len);
  assert(exec_fd >= 0);

  /* -------------------------------------------------------------------------
   * (a) Immediate exit + signal mask hygiene + exec failure + ephemeral thread
   * ------------------------------------------------------------------------- */
  {
    /* Block SIGTERM + SIGUSR1 in parent; child must see an empty signal mask. */
    sigset_t blk, old_blk;
    sigemptyset(&blk);
    sigaddset(&blk, SIGTERM);
    sigaddset(&blk, SIGUSR1);
    assert(sigprocmask(SIG_BLOCK, &blk, &old_blk) == 0);

    int32_t wf = -1, wp = -1, wpfd = -1;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 11, 0, &wf, &wp, &wpfd) == 0);
    assert(sigprocmask(SIG_SETMASK, &old_blk, NULL) == 0);
    assert(wpfd >= 0 && (fcntl(wpfd, F_GETFD) & FD_CLOEXEC) != 0);

    struct pollfd pf = {.fd = wpfd, .events = POLLIN, .revents = 0};
    assert(poll(&pf, 1, 5000) == 1);
    int32_t exit_code = 0;
    assert(sfmt_pidfd_exit_status(wpfd, &exit_code) == 1);
    assert(WIFEXITED(exit_code) && WEXITSTATUS(exit_code) == 42);

    assert(sfmt_close_fd(wf) == 0);
    int32_t disp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) == 1);
    assert(disp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);
    assert(sfmt_pid_is_alive(wp) == 0);

    /* Exec failure (non-ELF executable) -> exact -ENOEXEC, zero zombies, zero leaked FDs. */
    char bad_bin[128];
    snprintf(bad_bin, sizeof(bad_bin), "/tmp/sfmt_bad_exec_%d", (int)getpid());
    int bfd = open(bad_bin, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0700);
    assert(bfd >= 0);
    const char *garbage = "NOT_AN_ELF_BINARY_PAYLOAD";
    assert(write(bfd, garbage, strlen(garbage)) == (ssize_t)strlen(garbage));
    close(bfd);
    int32_t bad_efd = sfmt_open_exec_fd((const uint8_t *)bad_bin, (int32_t)strlen(bad_bin));
    assert(bad_efd >= 0);
    assert(unlink(bad_bin) == 0);
    int32_t bf = -1, bp = -1, bpfd = -1;
    int32_t brc = sfmt_spawn_worker_fd(
        bad_efd, (const uint8_t *)bad_bin, (int32_t)strlen(bad_bin), 0, 0, &bf, &bp, &bpfd);
    assert(brc == -ENOEXEC);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_EXEC);
    assert(bf == -1 && bp == -1 && bpfd == -1);
    assert(sfmt_close_fd(bad_efd) == 0);

    /* Ephemeral creating thread exit MUST NOT kill worker (no PR_SET_PDEATHSIG). */
    thread_spawn_ctx_t tctx = {exec_fd, bin_u8, bin_len, -1, -1, -1, -1};
    pthread_t th;
    assert(pthread_create(&th, NULL, ephemeral_thread_spawn, &tctx) == 0);
    assert(pthread_join(th, NULL) == 0);
    assert(tctx.rc == 0 && tctx.fd >= 0 && tctx.pid > 0 && tctx.pidfd >= 0);
    struct timespec settle = {0, 20000000};
    (void)nanosleep(&settle, NULL);
    int32_t info[3] = {0, 0, 0};
    assert(read_all_nb(tctx.fd, (uint8_t *)info, (int)sizeof(info), sfmt_monotonic_ms() + 5000) == 0);
    assert(info[0] == 7 && info[1] == tctx.pid && info[2] == tctx.pid);
    assert(sfmt_close_fd(tctx.fd) == 0);
    int32_t tdisp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&tctx.pidfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &tdisp) == 1);
    assert(tdisp == SFMT_REAP_CONFIRMED_EXITED && tctx.pidfd == -1);

    printf("FIXTURE_A_ATOMIC_CLONE3_EXEC_PASS (immediate_exit=42, empty_sigmask, fd_count=4, ENOEXEC_clean, thread_exit_safe)\n");
  }

  /* -------------------------------------------------------------------------
   * (b) Competing waitpid(-1, 0) AND waitpid(-1, __WALL) CANNOT steal worker
   *     + LIVE negative controls proving why plain exit_signal=0 without
   *       CLONE_AUTOREAP and SIGCHLD-class pidfd_spawn FAIL across execveat!
   * ------------------------------------------------------------------------- */
  {
    int32_t wf = -1, wp = -1, wpfd = -1;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 10, 0, &wf, &wp, &wpfd) == 0);
    struct pollfd pf = {.fd = wpfd, .events = POLLIN, .revents = 0};
    assert(poll(&pf, 1, 5000) == 1);

    /* Competing ordinary waitpid(-1, 0) AND competing waitpid(-1, __WALL) MUST fail ECHILD! */
    int st = 0;
    errno = 0;
    assert(waitpid(-1, &st, WNOHANG) == -1 && errno == ECHILD);
    errno = 0;
    assert(waitpid(-1, &st, WNOHANG | __WALL) == -1 && errno == ECHILD);

    /* Owner retains exact exit status via pidfd! */
    int32_t exit_code = -1;
    assert(sfmt_pidfd_exit_status(wpfd, &exit_code) == 1);
    assert(WIFEXITED(exit_code) && WEXITSTATUS(exit_code) == 0);
    assert(sfmt_close_fd(wf) == 0);
    int32_t disp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) == 1);
    assert(disp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);
    assert(sfmt_pid_is_alive(wp) == 0);

    /* NEGATIVE CONTROL B-NEG1: Plain clone3(CLONE_PIDFD, exit_signal=0) WITHOUT
     * CLONE_AUTOREAP loses exclusive parent exit ownership across execveat
     * (empirically on Linux 7.2/7.3; mainline kernel/signal.c:do_notify_parent()
     * also forces SIGCHLD when tsk->parent_exec_id != parent->self_exec_id), so
     * waitpid(-1, 0) STEALS it and waitid(P_PIDFD, ..., WEXITED|WNOHANG|__WALL)
     * hits ECHILD! */
    {
      int true_fd = open("/bin/true", O_RDONLY | O_CLOEXEC);
      assert(true_fd >= 0);
      struct clone_args plain_cl;
      memset(&plain_cl, 0, sizeof(plain_cl));
      int plain_pfd = -1;
      plain_cl.flags = CLONE_PIDFD;
      plain_cl.pidfd = (uint64_t)(uintptr_t)&plain_pfd;
      plain_cl.exit_signal = 0ULL;
      long plain_pid = syscall(SYS_clone3, &plain_cl, sizeof(plain_cl));
      assert(plain_pid >= 0);
      if (plain_pid == 0) {
        char *a[] = {"/bin/true", NULL};
        char *e[] = {"LC_ALL=C", NULL};
        (void)syscall(SYS_execveat, true_fd, "", a, e, AT_EMPTY_PATH);
        (void)syscall(SYS_exit_group, 126);
      }
      close(true_fd);
      struct pollfd ppf = {.fd = plain_pfd, .events = POLLIN, .revents = 0};
      assert(poll(&ppf, 1, 5000) == 1);
      int pst = 0;
      pid_t stolen = waitpid(-1, &pst, WNOHANG);
      assert(stolen == (pid_t)plain_pid); /* Stolen by ordinary reaper after exec! */
      siginfo_t psi;
      memset(&psi, 0, sizeof(psi));
      errno = 0;
      assert(waitid(P_PIDFD, (id_t)plain_pfd, &psi, WEXITED | WNOHANG | __WALL) == -1 && errno == ECHILD);
      close(plain_pfd);
    }

    /* NEGATIVE CONTROL B-NEG2: Kernel ABI enforces exit_signal == 0 when
     * CLONE_AUTOREAP is set (passing exit_signal = SIGCHLD returns EINVAL). */
    {
      struct clone_args bad_cl;
      memset(&bad_cl, 0, sizeof(bad_cl));
      int dummy_pfd = -1;
      bad_cl.flags = CLONE_PIDFD | CLONE_AUTOREAP;
      bad_cl.pidfd = (uint64_t)(uintptr_t)&dummy_pfd;
      bad_cl.exit_signal = (uint64_t)SIGCHLD;
      errno = 0;
      long bad_rc = syscall(SYS_clone3, &bad_cl, sizeof(bad_cl));
      assert(bad_rc == -1 && errno == EINVAL);
    }

    printf("FIXTURE_B_COMPETING_REAPER_BLOCKED_PASS (waitpid(-1,0)=ECHILD, waitpid(-1,__WALL)=ECHILD, B-NEG1+B-NEG2 verified)\n");
  }

  /* -------------------------------------------------------------------------
   * (c) SIGCHLD = SIG_IGN and SA_NOCLDWAIT do NOT break worker exit ownership
   * ------------------------------------------------------------------------- */
  {
    struct sigaction sa_ign, sa_nocld, sa_old;
    memset(&sa_ign, 0, sizeof(sa_ign));
    sa_ign.sa_handler = SIG_IGN;
    sigemptyset(&sa_ign.sa_mask);
    assert(sigaction(SIGCHLD, &sa_ign, &sa_old) == 0);

    int32_t wf = -1, wp = -1, wpfd = -1, disp = 0;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 11, 0, &wf, &wp, &wpfd) == 0);
    struct pollfd pf = {.fd = wpfd, .events = POLLIN, .revents = 0};
    assert(poll(&pf, 1, 5000) == 1);
    int32_t exit_code = 0;
    assert(sfmt_pidfd_exit_status(wpfd, &exit_code) == 1);
    assert(WIFEXITED(exit_code) && WEXITSTATUS(exit_code) == 42);
    assert(sfmt_close_fd(wf) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) == 1);
    assert(disp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);

    memset(&sa_nocld, 0, sizeof(sa_nocld));
    sa_nocld.sa_handler = SIG_DFL;
    sa_nocld.sa_flags = SA_NOCLDWAIT;
    sigemptyset(&sa_nocld.sa_mask);
    assert(sigaction(SIGCHLD, &sa_nocld, NULL) == 0);

    wf = -1; wp = -1; wpfd = -1; disp = 0;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 11, 0, &wf, &wp, &wpfd) == 0);
    pf.fd = wpfd; pf.revents = 0;
    assert(poll(&pf, 1, 5000) == 1);
    exit_code = 0;
    assert(sfmt_pidfd_exit_status(wpfd, &exit_code) == 1);
    assert(WIFEXITED(exit_code) && WEXITSTATUS(exit_code) == 42);
    assert(sfmt_close_fd(wf) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) == 1);
    assert(disp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);

    assert(sigaction(SIGCHLD, &sa_old, NULL) == 0);
    printf("FIXTURE_C_SIGCHLD_IGN_AND_NOCLDWAIT_PASS (exact exit_status=42 preserved under both SIG_IGN and SA_NOCLDWAIT)\n");
  }

  /* -------------------------------------------------------------------------
   * (d) pidfd_send_signal termination, foreign self_pidfd protection & PID churn
   * ------------------------------------------------------------------------- */
  {
    /* Hung SIGTERM-ignoring worker: flags=0 stays RETRYABLE, flags=ALLOW_SIGKILL confirms exit. */
    int32_t wf = -1, wp = -1, wpfd = -1, disp = 0;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 20, 0, &wf, &wp, &wpfd) == 0);
    uint8_t ready[4] = {0};
    assert(read_all_nb(wf, ready, 4, sfmt_monotonic_ms() + 5000) == 0);
    assert(ready[0] == 0xDE && ready[3] == 0xEF);
    assert(sfmt_close_fd(wf) == 0);

    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 10, 0, &disp) == -EAGAIN);
    assert(disp == SFMT_REAP_RETRYABLE_STILL_RUNNING && wpfd >= 0);

    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) == 1);
    assert(disp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);
    assert(sfmt_pid_is_alive(wp) == 0);

    /* Foreign live self_pidfd MUST return -ECHILD / OWNERSHIP_LOST with ZERO signals sent. */
    int32_t self_pfd = (int32_t)syscall(SYS_pidfd_open, getpid(), 0U);
    assert(self_pfd >= 0);
    int32_t sdisp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&self_pfd, 1, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, &sdisp) == -ECHILD);
    assert(sdisp == SFMT_REAP_OWNERSHIP_LOST && self_pfd == SFMT_PIDFD_LOST);

    /* 32-worker PID churn: spawn, signal via pidfd_send_signal, confirm exit, zero leaks. */
    for (int i = 0; i < 32; i++) {
      int32_t cf = -1, cp = -1, cpfd = -1, cdisp = 0;
      assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 0, 0, &cf, &cp, &cpfd) == 0);
      assert(sfmt_signal_pidfd(cpfd, SIGKILL) == 0);
      assert(sfmt_close_fd(cf) == 0);
      assert(sfmt_kill_and_reap_pidfds_tracked(&cpfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &cdisp) == 1);
      assert(cdisp == SFMT_REAP_CONFIRMED_EXITED && cpfd == -1);
      assert(sfmt_pid_is_alive(cp) == 0);
    }
    printf("FIXTURE_D_PIDFD_SIGNAL_AND_CHURN_PASS (SIGTERM->RETRYABLE->SIGKILL->EXITED, self_pidfd safe, 32-worker churn clean)\n");
  }

  /* -------------------------------------------------------------------------
   * (e) Live seccomp ENOSYS / EPERM / EINVAL + classifier checks (SFC-016)
   * ------------------------------------------------------------------------- */
  {
    assert(sfmt_classify_clone3_errno(0) == SFMT_SPAWN_FAIL_NONE);
    assert(sfmt_classify_clone3_errno(ENOSYS) == SFMT_SPAWN_FAIL_CLONE3_ENOSYS);
    assert(sfmt_classify_clone3_errno(-ENOSYS) == SFMT_SPAWN_FAIL_CLONE3_ENOSYS);
    assert(sfmt_classify_clone3_errno(EPERM) == SFMT_SPAWN_FAIL_CLONE3_EPERM);
    assert(sfmt_classify_clone3_errno(EINVAL) == SFMT_SPAWN_FAIL_CLONE3_EINVAL);
    assert(sfmt_classify_clone3_errno(ENOMEM) == SFMT_SPAWN_FAIL_CLONE3_OTHER);
    /* SFC-016: INT32_MIN negation UB safety */
    assert(sfmt_classify_clone3_errno(INT32_MIN) == SFMT_SPAWN_FAIL_CLONE3_OTHER);
    assert(sfmt_classify_clone3_errno(INT32_MAX) == SFMT_SPAWN_FAIL_CLONE3_OTHER);

    /* Simulated fault injection check. */
    int32_t sf = -1, sp = -1, spfd = -1;
    assert(sfmt_spawn_worker_fd_test_inject_errno(exec_fd, bin_u8, bin_len, 0, 0, ENOSYS, &sf, &sp, &spfd) == -ENOSYS);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_CLONE3_ENOSYS);
    assert(sfmt_spawn_worker_fd_test_inject_errno(exec_fd, bin_u8, bin_len, 0, 0, EPERM, &sf, &sp, &spfd) == -EPERM);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_CLONE3_EPERM);
    assert(sfmt_spawn_worker_fd_test_inject_errno(exec_fd, bin_u8, bin_len, 0, 0, EINVAL, &sf, &sp, &spfd) == -EINVAL);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_CLONE3_EINVAL);

    /* Real Linux kernel seccomp BPF filters returning ENOSYS, EPERM, EINVAL! */
    run_seccomp_subtest("ENOSYS", exec_fd, bin_u8, bin_len, (uint16_t)ENOSYS, SFMT_SPAWN_FAIL_CLONE3_ENOSYS);
    run_seccomp_subtest("EPERM", exec_fd, bin_u8, bin_len, (uint16_t)EPERM, SFMT_SPAWN_FAIL_CLONE3_EPERM);
    run_seccomp_subtest("EINVAL", exec_fd, bin_u8, bin_len, (uint16_t)EINVAL, SFMT_SPAWN_FAIL_CLONE3_EINVAL);
  }

  /* -------------------------------------------------------------------------
   * (f) R4 Hardening:
   *     (1) Inherited catchable signal disposition reset (1..NSIG -> SIG_DFL)
   *     (2) /proc/self/fd fallback on close_range failure + fail-closed control
   *     (3) Foreign exited pidfd st_ino/ppid rejection on ECHILD + FD reuse
   *     (4) Launch deadline + WorkerLost cleanup disposition classification
   * ------------------------------------------------------------------------- */
  {
    /* (f.1) Inherited catchable SIG_IGN dispositions MUST be reset to SIG_DFL
     * via raw SYS_rt_sigaction in pre-exec child (even signals beyond the old 4!). */
    const int test_sigs[] = {SIGHUP, SIGPIPE, SIGALRM, SIGUSR1, SIGUSR2, SIGRTMIN};
    struct sigaction saved_sas[sizeof(test_sigs) / sizeof(test_sigs[0])];
    struct sigaction ign_sa;
    memset(&ign_sa, 0, sizeof(ign_sa));
    ign_sa.sa_handler = SIG_IGN;
    sigemptyset(&ign_sa.sa_mask);
    for (size_t i = 0; i < sizeof(test_sigs) / sizeof(test_sigs[0]); i++) {
      assert(sigaction(test_sigs[i], &ign_sa, &saved_sas[i]) == 0);
    }

    int32_t wf = -1, wp = -1, wpfd = -1, disp = 0;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 30, 0, &wf, &wp, &wpfd) == 0);
    struct pollfd pf = {.fd = wpfd, .events = POLLIN, .revents = 0};
    assert(poll(&pf, 1, 5000) == 1);
    int32_t exit_code = -1;
    assert(sfmt_pidfd_exit_status(wpfd, &exit_code) == 1);
    assert(WIFEXITED(exit_code) && WEXITSTATUS(exit_code) == 0);
    assert(sfmt_close_fd(wf) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &disp) == 1);
    assert(disp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);

    /* Confirm parent dispositions were NOT clobbered and restore them cleanly. */
    for (size_t i = 0; i < sizeof(test_sigs) / sizeof(test_sigs[0]); i++) {
      struct sigaction cur_sa;
      assert(sigaction(test_sigs[i], NULL, &cur_sa) == 0);
      assert(cur_sa.sa_handler == SIG_IGN);
      assert(sigaction(test_sigs[i], &saved_sas[i], NULL) == 0);
    }
    printf("FIXTURE_F1_ALL_CATCHABLE_SIGNALS_RESET_PASS (SIGHUP/SIGPIPE/SIGALRM/SIGUSR1/SIGUSR2/SIGRTMIN->SIG_DFL)\n");

    /* (f.2) /proc/self/fd fallback when close_range returns ENOSYS + fail-closed check. */
    run_procfs_fd_fallback_subtests(exec_fd, bin_u8, bin_len);

    /* (f.3) SFC-038: Pure classifier AND live foreign EXITED pidfd st_ino/ppid rejection. */
    int32_t my_pid = (int32_t)getpid();
    /* ECHILD && has_exit_info MUST require BOTH ino_match != 0 AND info_ppid == self_pid! */
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 1, my_pid, my_pid, 0) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 1, my_pid + 1, my_pid, 1) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 1, 0, my_pid, 1) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 1, my_pid, my_pid, 1) == SFMT_REAP_CONFIRMED_EXITED);
    /* Verified CLONE_AUTOREAP child in EXIT_DEAD -> pidfs_exit() transition
     * (waitid=ECHILD, live PIDFD_INFO_PID with ppid==self_pid, no EXIT yet)
     * MUST remain RETRYABLE_STILL_RUNNING (never prematurely closed as LOST!),
     * whereas unverified ino_match==0 or wrong ppid MUST fail closed! */
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 0, my_pid, my_pid, 1) == SFMT_REAP_RETRYABLE_STILL_RUNNING);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 0, my_pid, my_pid, 0) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, -1, 0, ECHILD, 1, 0, 0, my_pid + 1, my_pid, 1) == SFMT_REAP_OWNERSHIP_LOST);
    /* wait_rc == 0 with ioctl failure MUST fail closed (never send blind SIGKILL!). */
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, 0, 0, 0, 1, -1, 0, my_pid, my_pid, 1) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, 0, 123, 0, 1, 0, 0, my_pid, my_pid, 0) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition_v2(
               5, 0, 123, 0, 1, 0, 0, my_pid + 1, my_pid, 1) == SFMT_REAP_OWNERSHIP_LOST);

    /* Live foreign EXITED pidfd (grandchild process): PIDFD_INFO_EXIT is present and
     * waitid returns ECHILD, yet sfmt_kill_and_reap_pidfds_tracked MUST reject it
     * both directly AND when dup2'd onto a previously-owned worker FD number! */
    int gp_pipe[2] = {-1, -1}, go_pipe[2] = {-1, -1};
    assert(pipe2(gp_pipe, O_CLOEXEC) == 0 && pipe2(go_pipe, O_CLOEXEC) == 0);
    struct clone_args hcl;
    memset(&hcl, 0, sizeof(hcl));
    int hpfd = -1;
    hcl.flags = CLONE_PIDFD | CLONE_AUTOREAP;
    hcl.pidfd = (uint64_t)(uintptr_t)&hpfd;
    hcl.exit_signal = 0ULL;
    long hpid = syscall(SYS_clone3, &hcl, sizeof(hcl));
    assert(hpid >= 0);
    if (hpid == 0) {
      close(gp_pipe[0]);
      close(go_pipe[1]);
      struct clone_args gcl;
      memset(&gcl, 0, sizeof(gcl));
      gcl.exit_signal = (uint64_t)SIGCHLD;
      long gpid = syscall(SYS_clone3, &gcl, sizeof(gcl));
      if (gpid == 0) {
        char b;
        (void)read(go_pipe[0], &b, 1);
        _exit(7);
      }
      int32_t gp32 = (int32_t)gpid;
      (void)write(gp_pipe[1], &gp32, sizeof(gp32));
      int gst = 0;
      (void)waitpid((pid_t)gpid, &gst, 0);
      _exit(0);
    }
    close(gp_pipe[1]);
    close(go_pipe[0]);
    int32_t grand_pid = -1;
    assert(read(gp_pipe[0], &grand_pid, sizeof(grand_pid)) == (ssize_t)sizeof(grand_pid));
    close(gp_pipe[0]);
    assert(grand_pid > 0);
    int32_t foreign_pfd = (int32_t)syscall(SYS_pidfd_open, (pid_t)grand_pid, 0U);
    assert(foreign_pfd >= 0);
    int32_t foreign_pfd_dup = fcntl(foreign_pfd, F_DUPFD_CLOEXEC, 0);
    assert(foreign_pfd_dup >= 0);
    close(go_pipe[1]); /* Release grandchild to exit. */
    struct pollfd fpf = {.fd = foreign_pfd, .events = POLLIN, .revents = 0};
    assert(poll(&fpf, 1, 5000) == 1);
    struct pollfd hpf = {.fd = hpfd, .events = POLLIN, .revents = 0};
    assert(poll(&hpf, 1, 5000) == 1);
    close(hpfd);

    /* Confirm the kernel really reports PIDFD_INFO_EXIT on this foreign pidfd! */
    int32_t f_exit = -1;
    assert(sfmt_pidfd_exit_status(foreign_pfd, &f_exit) == 1);
    assert(WIFEXITED(f_exit) && WEXITSTATUS(f_exit) == 7);

    /* Direct foreign exited pidfd MUST return -ECHILD / OWNERSHIP_LOST! */
    int32_t fdisp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(
               &foreign_pfd, 1, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, &fdisp) == -ECHILD);
    assert(fdisp == SFMT_REAP_OWNERSHIP_LOST && foreign_pfd == SFMT_PIDFD_LOST);

    /* Reused FD-number attack: spawn real worker, let it exit & autoreap, then
     * overwrite its EXACT FD number with foreign_pfd_dup (different st_ino!). */
    int32_t rw_f = -1, rw_p = -1, rw_pfd = -1;
    assert(sfmt_spawn_worker_fd(exec_fd, bin_u8, bin_len, 10, 0, &rw_f, &rw_p, &rw_pfd) == 0);
    struct pollfd rpf = {.fd = rw_pfd, .events = POLLIN, .revents = 0};
    assert(poll(&rpf, 1, 5000) == 1);
    assert(sfmt_close_fd(rw_f) == 0);
    /* Overwrite rw_pfd FD slot directly (bypassing unregister!) with foreign exited pidfd. */
    assert(dup2(foreign_pfd_dup, rw_pfd) == rw_pfd);
    close(foreign_pfd_dup);
    int32_t rdisp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(
               &rw_pfd, 1, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, &rdisp) == -ECHILD);
    assert(rdisp == SFMT_REAP_OWNERSHIP_LOST && rw_pfd == SFMT_PIDFD_LOST);
    printf("FIXTURE_F3_FOREIGN_EXITED_PIDFD_INO_PPID_REJECT_PASS (direct + FD-reuse st_ino mismatch -> OWNERSHIP_LOST)\n");

    /* (f.4) SFC-015: Launch deadline enforcement, pre-reserved lossless
     * quarantine retry/reap, queue-full fail-closed reservation, and concurrent
     * drain preservation (zero dropped/closed unconfirmed live pidfds). */
    int32_t fcls = 0, mq = 0;
    assert(sfmt_classify_launch_cleanup(1, SFMT_REAP_CONFIRMED_EXITED, ENOEXEC, &fcls, &mq) == -ENOEXEC);
    assert(fcls == SFMT_SPAWN_FAIL_EXEC && mq == 0);
    assert(sfmt_classify_launch_cleanup(1, SFMT_REAP_CONFIRMED_EXITED, ETIMEDOUT, &fcls, &mq) == -ETIMEDOUT);
    assert(fcls == SFMT_SPAWN_FAIL_TIMEOUT && mq == 0);
    assert(sfmt_classify_launch_cleanup(-EAGAIN, SFMT_REAP_RETRYABLE_STILL_RUNNING, ETIMEDOUT, &fcls, &mq) == -EAGAIN);
    assert(fcls == SFMT_SPAWN_FAIL_WORKER_LOST && mq == 1);
    assert(sfmt_classify_launch_cleanup(-ECHILD, SFMT_REAP_OWNERSHIP_LOST, ENOEXEC, &fcls, &mq) == -ECHILD);
    assert(fcls == SFMT_SPAWN_FAIL_WORKER_LOST && mq == 0);

    int32_t fd_f4_base = sfmt_count_open_fds();
    int32_t df = -1, dp = -1, dpfd = -1;
    assert(sfmt_spawn_worker_fd_with_deadline(exec_fd, bin_u8, bin_len, 10, 0, -1, &df, &dp, &dpfd) == -EINVAL);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_ARG);
    /* Zero remaining deadline fails closed BEFORE clone3 with -ETIMEDOUT. */
    assert(sfmt_spawn_worker_fd_with_deadline(exec_fd, bin_u8, bin_len, 10, 0, 0, &df, &dp, &dpfd) == -ETIMEDOUT);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_TIMEOUT);
    assert(sfmt_spawn_worker_timed(bin_u8, bin_len, 10, 0, 0, &df, &dp, &dpfd) == -ETIMEDOUT);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_TIMEOUT);
    assert(sfmt_count_open_fds() == fd_f4_base);

    /* Real pre-exec stall bounded by short configured deadline (NOT 5000ms). */
    int64_t t_stall0 = sfmt_monotonic_ms();
    assert(sfmt_spawn_worker_fd_test_launch_stall(
               exec_fd, bin_u8, bin_len, 10, 0, 60, 800,
               SFMT_REAP_FLAG_ALLOW_SIGKILL, &df, &dp, &dpfd) == -ETIMEDOUT);
    int64_t t_stall1 = sfmt_monotonic_ms();
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_TIMEOUT);
    assert(df == -1 && dp == -1 && dpfd == -1);
    assert((t_stall1 - t_stall0) >= 45 && (t_stall1 - t_stall0) < 450);
    assert(sfmt_quarantined_spawn_pidfd_count() == 0);
    assert(sfmt_count_open_fds() == fd_f4_base);

    /* Successful timed launch confirms exit and leaves empty quarantine. */
    assert(sfmt_spawn_worker_fd_with_deadline(exec_fd, bin_u8, bin_len, 10, 0, 5000, &df, &dp, &dpfd) == 0);
    struct pollfd dpf = {.fd = dpfd, .events = POLLIN, .revents = 0};
    assert(poll(&dpf, 1, 5000) == 1);
    assert(sfmt_close_fd(df) == 0);
    int32_t ddisp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&dpfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &ddisp) == 1);
    assert(ddisp == SFMT_REAP_CONFIRMED_EXITED && dpfd == -1);
    assert(sfmt_quarantined_spawn_pidfd_count() == 0);
    assert(sfmt_count_open_fds() == fd_f4_base);

    /* Real retained pidfd quarantine retry -> eventual confirmed reap. */
    assert(sfmt_spawn_worker_fd_test_launch_stall(
               exec_fd, bin_u8, bin_len, 10, 0, 15, 5000,
               0 /* graceful-only -> RETRYABLE_STILL_RUNNING */,
               &df, &dp, &dpfd) == -EAGAIN);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_WORKER_LOST);
    assert(df == -1 && dp == -1 && dpfd == -1);
    assert(sfmt_quarantined_spawn_pidfd_count() == 1);
    assert(sfmt_count_open_fds() == fd_f4_base + 1);

    int32_t q_reaped = -1, q_still = -1, q_lost = -1;
    assert(sfmt_reap_quarantined_spawn_pidfds_detailed(
               5, 0, &q_reaped, &q_still, &q_lost) == -EAGAIN);
    assert(q_reaped == 0 && q_still == 1 && q_lost == 0);
    assert(sfmt_quarantined_spawn_pidfd_count() == 1);
    assert(sfmt_count_open_fds() == fd_f4_base + 1);

    assert(sfmt_reap_quarantined_spawn_pidfds_detailed(
               0, SFMT_REAP_FLAG_ALLOW_SIGKILL, &q_reaped, &q_still, &q_lost) == 1);
    assert(q_reaped == 1 && q_still == 0 && q_lost == 0);
    assert(sfmt_quarantined_spawn_pidfd_count() == 0);
    assert(sfmt_count_open_fds() == fd_f4_base);

    /* Concurrent drain + full-queue (64/64) fail-closed pre-launch reservation:
     * fill 32 slots, start a concurrent drain holding those 32 slots in DRAINING,
     * concurrently fill the remaining 32 slots to 64/64, verify a 65th launch
     * fails closed BEFORE clone3 with -ENOSPC, join drain, and confirm all 64
     * pidfds remain intact and eventually reap 64/64 with zero FD leaks. */
    const int32_t half_cap = SFMT_MAX_POLL_FDS / 2;
    for (int32_t i = 0; i < half_cap; i++) {
      assert(sfmt_spawn_worker_fd_test_launch_stall(
                 exec_fd, bin_u8, bin_len, 10, 0, 2, 8000, 0,
                 &df, &dp, &dpfd) == -EAGAIN);
      assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_WORKER_LOST);
    }
    assert(sfmt_quarantined_spawn_pidfd_count() == half_cap);
    assert(sfmt_count_open_fds() == fd_f4_base + half_cap);

    quarantine_drain_ctx_t dctx;
    memset(&dctx, 0, sizeof(dctx));
    dctx.grace_ms = 250;
    dctx.flags = 0;
    pthread_t drain_th;
    assert(pthread_create(&drain_th, NULL, quarantine_drain_thread, &dctx) == 0);
    struct timespec brief = {0, 15000000}; /* 15 ms so drain marks slots DRAINING */
    (void)nanosleep(&brief, NULL);

    for (int32_t i = half_cap; i < SFMT_MAX_POLL_FDS; i++) {
      assert(sfmt_spawn_worker_fd_test_launch_stall(
                 exec_fd, bin_u8, bin_len, 10, 0, 2, 8000, 0,
                 &df, &dp, &dpfd) == -EAGAIN);
      assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_WORKER_LOST);
    }
    assert(sfmt_quarantined_spawn_pidfd_count() == SFMT_MAX_POLL_FDS);

    /* 65th launch MUST refuse fail-closed BEFORE clone3 while queue is full! */
    assert(sfmt_spawn_worker_fd_with_deadline(
               exec_fd, bin_u8, bin_len, 10, 0, 5000, &df, &dp, &dpfd) == -ENOSPC);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_WORKER_LOST);
    assert(df == -1 && dp == -1 && dpfd == -1);
    assert(sfmt_quarantined_spawn_pidfd_count() == SFMT_MAX_POLL_FDS);

    assert(pthread_join(drain_th, NULL) == 0);
    assert(dctx.rc == -EAGAIN && dctx.reaped == 0 &&
           dctx.still_running == half_cap && dctx.ownership_lost == 0);
    assert(sfmt_quarantined_spawn_pidfd_count() == SFMT_MAX_POLL_FDS);
    assert(sfmt_count_open_fds() == fd_f4_base + SFMT_MAX_POLL_FDS);

    /* Steady-state 64/64 full refusal check: zero unconfirmed pidfd closes/drops. */
    assert(sfmt_spawn_worker_fd_with_deadline(
               exec_fd, bin_u8, bin_len, 10, 0, 5000, &df, &dp, &dpfd) == -ENOSPC);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_WORKER_LOST);
    assert(sfmt_quarantined_spawn_pidfd_count() == SFMT_MAX_POLL_FDS);
    assert(sfmt_count_open_fds() == fd_f4_base + SFMT_MAX_POLL_FDS);

    /* Final SIGKILL drain reaps all 64/64 cleanly with zero leaked FDs! */
    assert(sfmt_reap_quarantined_spawn_pidfds_detailed(
               0, SFMT_REAP_FLAG_ALLOW_SIGKILL, &q_reaped, &q_still, &q_lost) == SFMT_MAX_POLL_FDS);
    assert(q_reaped == SFMT_MAX_POLL_FDS && q_still == 0 && q_lost == 0);
    assert(sfmt_quarantined_spawn_pidfd_count() == 0);
    assert(sfmt_count_open_fds() == fd_f4_base);
    printf("FIXTURE_F4_LAUNCH_DEADLINE_AND_LOSSLESS_QUARANTINE_PASS (pre-exec timeout + retry/reap + 64/64 full fail-closed + concurrent drain verified)\n");
  }

  /* =========================================================================
   * FIXTURE F5 (R2-2 bounded fix): Unidentified startup quarantine retention
   *
   * When spawn-time fstat(pidfd) fails after clone3(), the pidfd MUST stay in
   * a dedicated unidentified quarantine state (`identity_missing = 1`) and
   * MUST NEVER be closed or dropped as OWNERSHIP_LOST while the child is still
   * alive (both when retry fstat still fails and when retry fstat recovers).
   * ========================================================================= */
  {
    int fd_f5_base = sfmt_count_open_fds();
    int32_t self_pid = (int32_t)getpid();
    int32_t q_reaped = -1, q_still = -1, q_lost = -1;

    /* Helper: spawn a live CLONE_PIDFD|CLONE_AUTOREAP child ignoring SIGTERM,
     * with NO identity record installed yet, simulating initial fstat failure. */
    for (int mode = 0; mode < 2; mode++) {
      int hold_pipe[2] = {-1, -1};
      int ready_pipe[2] = {-1, -1};
      assert(pipe2(hold_pipe, O_CLOEXEC) == 0);
      assert(pipe2(ready_pipe, O_CLOEXEC) == 0);
      int32_t q_slot = sfmt_quarantine_reserve_slot();
      int32_t id_slot = sfmt_reserve_pidfd_identity_slot(self_pid);
      assert(q_slot >= 0 && id_slot >= 0);

      struct clone_args ca;
      memset(&ca, 0, sizeof(ca));
      int raw_pfd = -1;
      ca.flags = CLONE_PIDFD | CLONE_AUTOREAP;
      ca.pidfd = (uint64_t)(uintptr_t)&raw_pfd;
      ca.exit_signal = 0ULL;
      long ch = syscall(SYS_clone3, &ca, sizeof(ca));
      if (ch == 0) {
        signal(SIGTERM, SIG_IGN);
        close(hold_pipe[1]);
        close(ready_pipe[0]);
        uint8_t b = 1;
        (void)write(ready_pipe[1], &b, 1);
        close(ready_pipe[1]);
        uint8_t dummy = 0;
        while (read(hold_pipe[0], &dummy, 1) < 0 && errno == EINTR) {}
        _exit(0);
      }
      assert(ch > 0 && raw_pfd >= 0);
      close(hold_pipe[0]);
      close(ready_pipe[1]);
      uint8_t rdy = 0;
      assert(read(ready_pipe[0], &rdy, 1) == 1 && rdy == 1);
      close(ready_pipe[0]);

      /* Queue WITHOUT calling sfmt_commit_pidfd_identity_slot! */
      sfmt_quarantine_commit_unidentified_slot(
          q_slot, raw_pfd, self_pid, (int32_t)ch, id_slot);
      assert(sfmt_quarantined_spawn_pidfd_count() == 1);

      /* mode==0: retry fstat STILL fails; mode==1: retry fstat recovers identity. */
      g_sfmt_test_fail_unidentified_fstat = (mode == 0) ? 1 : 0;

      /* Drain without SIGKILL while child traps SIGTERM: MUST retain, NOT drop/close! */
      int32_t rc1 = sfmt_reap_quarantined_spawn_pidfds_detailed(
          10, 0, &q_reaped, &q_still, &q_lost);
      assert(rc1 == -EAGAIN);
      assert(q_reaped == 0 && q_still == 1 && q_lost == 0);
      assert(sfmt_quarantined_spawn_pidfd_count() == 1);
      assert(fcntl(raw_pfd, F_GETFD) != -1);

      /* Now allow SIGKILL drain: MUST confirm exit cleanly with 0 ownership_lost! */
      int32_t rc2 = sfmt_reap_quarantined_spawn_pidfds_detailed(
          0, SFMT_REAP_FLAG_ALLOW_SIGKILL, &q_reaped, &q_still, &q_lost);
      assert(rc2 == 1);
      assert(q_reaped == 1 && q_still == 0 && q_lost == 0);
      assert(sfmt_quarantined_spawn_pidfd_count() == 0);
      close(hold_pipe[1]);
      assert(sfmt_count_open_fds() == fd_f5_base);
    }

    /* End-to-end startup branch: initial fstat failure inside sfmt_spawn_worker_fd_with_deadline */
    g_sfmt_test_fail_unidentified_fstat = 1;
    int32_t f5_fd = -1, f5_pid = -1, f5_pfd = -1;
    int32_t spawn_rc = sfmt_spawn_worker_fd_with_deadline(
        exec_fd, bin_u8, bin_len, 10, 0, 5000, &f5_fd, &f5_pid, &f5_pfd);
    assert(spawn_rc == -EIO);
    assert(sfmt_last_spawn_failure_class() == SFMT_SPAWN_FAIL_WORKER_LOST);
    assert(f5_fd == -1 && f5_pid == -1 && f5_pfd == -1);
    assert(sfmt_quarantined_spawn_pidfd_count() == 1);
    int32_t rc3 = sfmt_reap_quarantined_spawn_pidfds_detailed(
        20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &q_reaped, &q_still, &q_lost);
    assert(rc3 == 1 && q_reaped == 1 && q_still == 0 && q_lost == 0);
    assert(sfmt_quarantined_spawn_pidfd_count() == 0);
    g_sfmt_test_fail_unidentified_fstat = 0;
    assert(sfmt_count_open_fds() == fd_f5_base);
    printf("FIXTURE_F5_UNIDENTIFIED_STARTUP_QUARANTINE_RETAIN_AND_REAP_PASS (missing-fstat retain + identity-recovery + end-to-end spawn failure verified)\n");
  }

  assert(sfmt_close_fd(exec_fd) == 0);
  close(leak_pipe[0]);
  close(leak_pipe[1]);
  assert(sfmt_count_open_fds() == fd_base);
  printf("ALL_CLONE3_ISOLATION_FIXTURES_PASS (fd_count=%d)\n", fd_base);
  return 0;
}
