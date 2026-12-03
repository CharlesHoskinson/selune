/*
 * Standalone C11 ASan + UBSan test harness for csrc/sfmt_pool.c.
 * Exercises ALL 6 original traps plus R1 audit regressions (MED-02, CR-08,
 * D2-07, D2-08, D2-09, D2-12) without raw unexec'd cloning or pthreads.
 */
#define _GNU_SOURCE

#include "sfmt_pool.c"

#include <assert.h>
#include <pthread.h>
#include <stdlib.h>

typedef struct {
  const uint8_t *bin_u8;
  int32_t bin_len;
  int32_t fd;
  int32_t pid;
  int32_t pidfd;
  int32_t rc;
} sfmt_thread_spawn_args_t;

static void *sfmt_spawn_from_ephemeral_thread(void *arg) {
  sfmt_thread_spawn_args_t *a = (sfmt_thread_spawn_args_t *)arg;
  a->rc = sfmt_spawn_worker(a->bin_u8, a->bin_len, 0, 0, &a->fd, &a->pid, &a->pidfd);
  return NULL;
}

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
      if (rc == 0) return -3; /* timeout */
      if (rc < 0) return -1;
    } else {
      return n; /* -2 EOF or -1 err */
    }
  }
  return 0;
}

/* Mock worker entry invoked when argv[1] == "--sfmt-fd". */
static int run_mock_worker(int fd, int wid, int ppid) {
  int32_t my_pid = sfmt_worker_bootstrap(ppid);
  struct rlimit rl;
  if (getrlimit(RLIMIT_CORE, &rl) != 0 || rl.rlim_cur != 0) _exit(11);
  if (sfmt_count_open_fds() != 4) _exit(12);

  /* wid == 93: check SIGTERM is NOT blocked (D2-12(b) SETSIGMASK verification). */
  if (wid == 93) {
    sigset_t cur;
    sigemptyset(&cur);
    if (sigprocmask(SIG_SETMASK, NULL, &cur) != 0) _exit(21);
    uint8_t blocked = sigismember(&cur, SIGTERM) ? 1 : 0;
    (void)write_all_nb(fd, &blocked, 1);
    _exit(0);
  }
  /* wid == 90: ignore SIGTERM and hang forever (Trap 3 quiescence test). */
  if (wid == 90) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = SIG_IGN;
    sigemptyset(&sa.sa_mask);
    (void)sigaction(SIGTERM, &sa, NULL);
    uint8_t ready[4] = {0xAA, 0xBB, 0xCC, 0xDD};
    (void)write_all_nb(fd, ready, 4);
    for (;;) {
      struct timespec sl = {1, 0};
      (void)nanosleep(&sl, NULL);
    }
  }
  /* wid == 91: fire SIGUSR1 storm at parent every 1ms (Trap 4 EINTR test). */
  if (wid == 91) {
    for (int i = 0; i < 60; i++) {
      (void)kill((pid_t)ppid, SIGUSR1);
      struct timespec sl = {0, 1000000};
      (void)nanosleep(&sl, NULL);
    }
    _exit(0);
  }
  /* wid == 92: send truncated half-frame then exit (Trap 4 truncation test). */
  if (wid == 92) {
    uint8_t partial[7] = {0x54, 0x4D, 0x46, 0x53, 0x01, 0x00, 0x03};
    (void)write_all_nb(fd, partial, 7);
    _exit(0);
  }

  uint8_t hdr[8];
  memcpy(hdr, &wid, 4);
  memcpy(hdr + 4, &my_pid, 4);
  if (write_all_nb(fd, hdr, 8) != 0) _exit(13);

  uint8_t buf[64];
  for (;;) {
    int rc = read_all_nb(fd, buf, 16, 0);
    if (rc == -2) _exit(0);
    if (rc != 0) _exit(14);
    if (buf[0] == 0xFF) _exit(0);
    for (int i = 0; i < 16; i++) buf[i] ^= 0x5A;
    if (write_all_nb(fd, buf, 16) != 0) _exit(15);
  }
}

int main(int argc, char **argv) {
  if (argc >= 7 && strcmp(argv[1], "--sfmt-fd") == 0) {
    return run_mock_worker(atoi(argv[2]), atoi(argv[4]), atoi(argv[6]));
  }

  char self_path[SFMT_MAX_PATH];
  ssize_t slen = readlink("/proc/self/exe", self_path, sizeof(self_path) - 1);
  assert(slen > 0 && slen < SFMT_MAX_PATH);
  self_path[slen] = '\0';
  const uint8_t *bin_u8 = (const uint8_t *)self_path;
  int32_t bin_len = (int32_t)slen;

  int32_t fd_base = sfmt_count_open_fds();
  assert(fd_base > 0);

  /* R1 Regression Checks: MED-02, CR-08, D2-07, D2-08, D2-12 */
  {
    /* MED-02: Host SIGPIPE disposition MUST stay SIG_DFL across spawn + broken-pipe write! */
    struct sigaction sp_before, sp_after;
    memset(&sp_before, 0, sizeof(sp_before));
    sp_before.sa_handler = SIG_DFL;
    sigemptyset(&sp_before.sa_mask);
    assert(sigaction(SIGPIPE, &sp_before, NULL) == 0);

    int sv[2] = {-1, -1};
    assert(socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, sv) == 0);
    close(sv[1]); /* Force EPIPE on send(MSG_NOSIGNAL). */
    uint8_t byte = 0x42;
    assert(sfmt_nb_write(sv[0], &byte, 1, 0, 1) == -1);
    /* B-13: sfmt_nb_write / sfmt_nb_read MUST reject off + len > cap before syscall. */
    assert(sfmt_nb_write(sv[0], &byte, 1, 0, 2) == -1);
    assert(sfmt_nb_read(sv[0], &byte, 1, 1, 1) == -1);
    close(sv[0]);
    assert(sigaction(SIGPIPE, NULL, &sp_after) == 0);
    assert(sp_after.sa_handler == SIG_DFL);

    /* CR-08: sfmt_poll_fds MUST reject abs_deadline_ms <= 0 with -EINVAL. */
    int32_t dummy_fd = 0, want = 1, rev = 0;
    assert(sfmt_poll_fds(&dummy_fd, &want, &rev, 1, 0) == -EINVAL);
    assert(sfmt_poll_fds(&dummy_fd, &want, &rev, 1, -5) == -EINVAL);

    /* D2-08: sfmt_kill_and_reap_pidfds_tracked MUST reject count > 64 and count <= 0 with -EINVAL. */
    int32_t big_pidfds[65], big_disp[65];
    for (int i = 0; i < 65; i++) { big_pidfds[i] = -1; big_disp[i] = 0; }
    assert(sfmt_kill_and_reap_pidfds_tracked(big_pidfds, 65, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, big_disp) == -EINVAL);
    assert(sfmt_kill_and_reap_pidfds_tracked(big_pidfds, 0, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, big_disp) == -EINVAL);
    assert(sfmt_kill_and_reap_pidfds_tracked(big_pidfds, 1, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, NULL) == -EINVAL);

    /* R1-09: Non-child pidfd (our own process!) returns -ECHILD + OWNERSHIP_LOST
     * BEFORE sending ANY signal (we survive!) and closes the pidfd cleanly! */
    int32_t self_pidfd = (int32_t)syscall(SYS_pidfd_open, getpid(), 0U);
    assert(self_pidfd >= 0);
    int32_t self_disp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&self_pidfd, 1, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, &self_disp) == -ECHILD);
    assert(self_disp == SFMT_REAP_OWNERSHIP_LOST);
    assert(self_pidfd == SFMT_PIDFD_LOST);

    /* D2-07: Host with SIGCHLD=SIG_IGN is refused fail-closed (-EPERM). */
    struct sigaction chld_ign, chld_old;
    memset(&chld_ign, 0, sizeof(chld_ign));
    chld_ign.sa_handler = SIG_IGN;
    sigemptyset(&chld_ign.sa_mask);
    assert(sigaction(SIGCHLD, &chld_ign, &chld_old) == 0);
    int32_t f_ign = -1, p_ign = -1, pfd_ign = -1;
    assert(sfmt_spawn_worker(bin_u8, bin_len, 0, 0, &f_ign, &p_ign, &pfd_ign) == -EPERM);
    assert(sigaction(SIGCHLD, &chld_old, NULL) == 0);

    /* D2-12(a): Directory path (/tmp) returns exact -EACCES (never stale errno). */
    const uint8_t *tmp_p = (const uint8_t *)"/tmp";
    errno = ECHILD; /* Seed stale errno deliberately! */
    assert(sfmt_spawn_worker(tmp_p, 4, 0, 0, &f_ign, &p_ign, &pfd_ign) == -EACCES);

    /* D2-12(b): Blocked SIGTERM in parent MUST be unblocked in spawned worker. */
    sigset_t blk, old_blk;
    sigemptyset(&blk);
    sigaddset(&blk, SIGTERM);
    assert(sigprocmask(SIG_BLOCK, &blk, &old_blk) == 0);
    int32_t wf = -1, wp = -1, wpfd = -1, wdisp = 0;
    assert(sfmt_spawn_worker(bin_u8, bin_len, 93, 0, &wf, &wp, &wpfd) == 0);
    assert(wpfd >= 0 && (fcntl(wpfd, F_GETFD) & FD_CLOEXEC) != 0);
    assert(sigprocmask(SIG_SETMASK, &old_blk, NULL) == 0);
    uint8_t was_blocked = 1;
    assert(read_all_nb(wf, &was_blocked, 1, sfmt_monotonic_ms() + 5000) == 0);
    assert(was_blocked == 0);
    assert(sfmt_close_fd(wf) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(&wpfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &wdisp) == 1);
    assert(wdisp == SFMT_REAP_CONFIRMED_EXITED && wpfd == -1);

    /* Confirm host SIGPIPE STILL SIG_DFL after spawning. */
    assert(sigaction(SIGPIPE, NULL, &sp_after) == 0);
    assert(sp_after.sa_handler == SIG_DFL);

    /* Read chunk of self exe works cleanly (SOL-06). */
    uint8_t elf_magic[4] = {0, 0, 0, 0};
    assert(sfmt_read_file_chunk(bin_u8, bin_len, 0, elf_magic, 4) == 4);
    assert(elf_magic[0] == 0x7F && elf_magic[1] == 'E' && elf_magic[2] == 'L' && elf_magic[3] == 'F');

    assert(sfmt_count_open_fds() == fd_base);
    printf("C_R1_REGRESSIONS_PASS (MED-02, CR-08, D2-07, D2-08, D2-12, SOL-06, R1-09)\n");
  }

  /* Trap 1 & 2 & 6: 50 spawn/echo/reap lifecycles + verify inherited leaky FD is closed! */
  int leak_pipe[2] = {-1, -1};
  assert(pipe(leak_pipe) == 0); /* Intentionally WITHOUT O_CLOEXEC! */
  for (int r = 0; r < 50; r++) {
    int32_t fds[2] = {-1, -1}, pids[2] = {-1, -1}, pidfds[2] = {-1, -1}, disp[2] = {0, 0}, pgid = 0;
    for (int w = 0; w < 2; w++) {
      assert(sfmt_spawn_worker(bin_u8, bin_len, w, pgid, &fds[w], &pids[w], &pidfds[w]) == 0);
      if (w == 0) pgid = pids[0];
    }
    for (int w = 0; w < 2; w++) {
      uint8_t hdr[8];
      assert(read_all_nb(fds[w], hdr, 8, sfmt_monotonic_ms() + 5000) == 0);
      int32_t got_wid = 0, got_pid = 0;
      memcpy(&got_wid, hdr, 4);
      memcpy(&got_pid, hdr + 4, 4);
      assert(got_wid == w && got_pid == pids[w]);
      uint8_t msg[16], rep[16];
      memset(msg, (int)(r + w + 1), 16);
      assert(write_all_nb(fds[w], msg, 16) == 0);
      assert(read_all_nb(fds[w], rep, 16, sfmt_monotonic_ms() + 5000) == 0);
      for (int k = 0; k < 16; k++) assert(rep[k] == (uint8_t)(msg[k] ^ 0x5A));
      uint8_t bye[16];
      memset(bye, 0xFF, 16);
      (void)write_all_nb(fds[w], bye, 16);
      assert(sfmt_close_fd(fds[w]) == 0);
    }
    assert(sfmt_kill_and_reap_pidfds_tracked(pidfds, 2, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, disp) == 2);
    assert(disp[0] == SFMT_REAP_CONFIRMED_EXITED && disp[1] == SFMT_REAP_CONFIRMED_EXITED);
    assert(pidfds[0] == -1 && pidfds[1] == -1);
    assert(sfmt_pid_is_alive(pids[0]) == 0 && sfmt_pid_is_alive(pids[1]) == 0);
  }
  close(leak_pipe[0]);
  close(leak_pipe[1]);
  assert(sfmt_count_open_fds() == fd_base);
  printf("C_TRAP_1_2_6_PASS (50 cycles, FD_CLOEXEC+closefrom+pidfd verified, fd_count=%d)\n", fd_base);

  /* Trap 3 & R1-09: SIGTERM-ignoring hung workers -> first graceful-only pass returns
   * -EAGAIN + RETRYABLE_STILL_RUNNING with open pidfds; retry with SIGKILL via pidfd_send_signal
   * confirms exit and closes all pidfds cleanly! */
  {
    int32_t fds[4], pids[4], pidfds[4], disp[4], pgid = 0;
    for (int w = 0; w < 4; w++) {
      assert(sfmt_spawn_worker(bin_u8, bin_len, 90, pgid, &fds[w], &pids[w], &pidfds[w]) == 0);
      if (w == 0) pgid = pids[0];
      uint8_t ready[4];
      assert(read_all_nb(fds[w], ready, 4, sfmt_monotonic_ms() + 5000) == 0);
    }
    int32_t want[4] = {1, 1, 1, 1}, rev[4] = {0, 0, 0, 0};
    int64_t t0 = sfmt_monotonic_ms();
    int32_t prc = sfmt_poll_fds(fds, want, rev, 4, t0 + 35);
    assert(prc == 0);
    for (int w = 0; w < 4; w++) assert(sfmt_close_fd(fds[w]) == 0);
    /* Graceful-only probe (flags=0): SIGTERM-ignoring workers stay RETRYABLE_STILL_RUNNING! */
    assert(sfmt_kill_and_reap_pidfds_tracked(pidfds, 4, 10, 0, disp) == -EAGAIN);
    for (int w = 0; w < 4; w++) {
      assert(disp[w] == SFMT_REAP_RETRYABLE_STILL_RUNNING);
      assert(pidfds[w] >= 0);
    }
    /* Retry using retained stable pidfds with SIGKILL escalation! */
    assert(sfmt_kill_and_reap_pidfds_tracked(pidfds, 4, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, disp) == 4);
    for (int w = 0; w < 4; w++) {
      assert(disp[w] == SFMT_REAP_CONFIRMED_EXITED && pidfds[w] == -1);
      assert(sfmt_pid_is_alive(pids[w]) == 0);
    }
    assert(sfmt_count_open_fds() == fd_base);
    printf("C_TRAP_3_PASS (4 SIGTERM-ignoring workers RETRYABLE->pidfd SIGKILL->CONFIRMED_EXITED)\n");
  }

  /* Trap 4: Concurrent SIGUSR1 EINTR storm + truncated frame EOF detection. */
  {
    assert(sfmt_install_eintr_trap() == 0);
    int32_t storm_fd = -1, storm_pid = -1, storm_pidfd = -1;
    assert(sfmt_spawn_worker(bin_u8, bin_len, 91, 0, &storm_fd, &storm_pid, &storm_pidfd) == 0);

    int32_t echo_fd = -1, echo_pid = -1, echo_pidfd = -1;
    assert(sfmt_spawn_worker(bin_u8, bin_len, 0, 0, &echo_fd, &echo_pid, &echo_pidfd) == 0);
    uint8_t hdr[8];
    assert(read_all_nb(echo_fd, hdr, 8, sfmt_monotonic_ms() + 5000) == 0);

    for (int k = 0; k < 40; k++) {
      uint8_t msg[16], rep[16];
      memset(msg, (int)(k + 1), 16);
      assert(write_all_nb(echo_fd, msg, 16) == 0);
      assert(read_all_nb(echo_fd, rep, 16, sfmt_monotonic_ms() + 5000) == 0);
      for (int j = 0; j < 16; j++) assert(rep[j] == (uint8_t)(msg[j] ^ 0x5A));
      struct timespec sl = {0, 1000000};
      (void)nanosleep(&sl, NULL);
    }
    int32_t p_fds[1] = {echo_fd}, p_want[1] = {1}, p_rev[1] = {0};
    int64_t t_p0 = sfmt_monotonic_ms();
    assert(sfmt_poll_fds(p_fds, p_want, p_rev, 1, t_p0 + 30) == 0);
    int64_t t_pdt = sfmt_monotonic_ms() - t_p0;
    assert(t_pdt >= 25 && t_pdt < 500);
    int32_t hits = sfmt_eintr_trap_hits();
    assert(hits > 0);

    assert(sfmt_close_fd(echo_fd) == 0);
    assert(sfmt_close_fd(storm_fd) == 0);
    int32_t p_both[2] = {echo_pidfd, storm_pidfd}, d_both[2] = {0, 0};
    assert(sfmt_kill_and_reap_pidfds_tracked(p_both, 2, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, d_both) == 2);

    int32_t tf_fd = -1, tf_pid = -1, tf_pidfd = -1, tf_disp = 0;
    assert(sfmt_spawn_worker(bin_u8, bin_len, 92, 0, &tf_fd, &tf_pid, &tf_pidfd) == 0);
    uint8_t hbuf[32];
    int trc = read_all_nb(tf_fd, hbuf, 32, sfmt_monotonic_ms() + 5000);
    assert(trc == -2);
    assert(sfmt_close_fd(tf_fd) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(&tf_pidfd, 1, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, &tf_disp) == 1);
    assert(sfmt_count_open_fds() == fd_base);
    printf("C_TRAP_4_PASS (SIGUSR1 EINTR hits=%d, poll_dt=%lldms, mid-header EOF detected)\n",
           hits, (long long)t_pdt);
  }

  /* Trap 5: SIGKILL live worker mid-stream -> EOF/error and clean pidfd reap. */
  {
    int32_t fds[2], pids[2], pidfds[2], disp[2], pgid = 0;
    for (int w = 0; w < 2; w++) {
      assert(sfmt_spawn_worker(bin_u8, bin_len, w, pgid, &fds[w], &pids[w], &pidfds[w]) == 0);
      if (w == 0) pgid = pids[0];
      uint8_t hdr[8];
      assert(read_all_nb(fds[w], hdr, 8, sfmt_monotonic_ms() + 5000) == 0);
    }
    assert(sfmt_terminate_pid(pids[1], SIGKILL) == 0);
    uint8_t buf[16];
    int rc = read_all_nb(fds[1], buf, 16, sfmt_monotonic_ms() + 5000);
    assert(rc == -2 || rc == -1);
    assert(sfmt_close_fd(fds[0]) == 0 && sfmt_close_fd(fds[1]) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(pidfds, 2, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, disp) == 2);
    assert(sfmt_pid_is_alive(pids[0]) == 0 && sfmt_pid_is_alive(pids[1]) == 0);
    assert(sfmt_count_open_fds() == fd_base);
    printf("C_TRAP_5_PASS (SIGKILL mid-stream detected rc=%d, clean pidfd reap)\n", rc);
  }

  /* Finding #20: FD-pinned exec eliminates hash/spawn path TOCTOU!
   * Copy self to a temp executable, open its FD, UNLINK the path, then spawn from FD. */
  {
    char tmp_path[128];
    snprintf(tmp_path, sizeof(tmp_path), "/tmp/sfmt_f20_toctou_%d", (int)getpid());
    int src = open("/proc/self/exe", O_RDONLY | O_CLOEXEC);
    assert(src >= 0);
    int dst = open(tmp_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0700);
    assert(dst >= 0);
    uint8_t cbuf[16384];
    ssize_t cr;
    while ((cr = read(src, cbuf, sizeof(cbuf))) > 0) {
      ssize_t off = 0;
      while (off < cr) {
        ssize_t cw = write(dst, cbuf + off, (size_t)(cr - off));
        assert(cw > 0);
        off += cw;
      }
    }
    assert(cr == 0);
    close(src);
    close(dst);

    const uint8_t *tmp_u8 = (const uint8_t *)tmp_path;
    int32_t tmp_len = (int32_t)strlen(tmp_path);
    int32_t efd = sfmt_open_exec_fd(tmp_u8, tmp_len);
    assert(efd >= 0);
    uint8_t magic[4] = {0, 0, 0, 0};
    assert(sfmt_read_fd_chunk(efd, 0, magic, 4) == 4);
    assert(magic[0] == 0x7F && magic[1] == 'E' && magic[2] == 'L' && magic[3] == 'F');
    /* Unlink path BEFORE spawning: FD-pinned exec MUST still run the pinned inode! */
    assert(unlink(tmp_path) == 0);
    int32_t f20_fd = -1, f20_pid = -1, f20_pidfd = -1, f20_disp = 0;
    assert(sfmt_spawn_worker_fd(efd, tmp_u8, tmp_len, 0, 0, &f20_fd, &f20_pid, &f20_pidfd) == 0);
    assert(sfmt_close_fd(efd) == 0);
    uint8_t hdr[8];
    assert(read_all_nb(f20_fd, hdr, 8, sfmt_monotonic_ms() + 5000) == 0);
    int32_t got_wid = 0, got_pid = 0;
    memcpy(&got_wid, hdr, 4);
    memcpy(&got_pid, hdr + 4, 4);
    assert(got_wid == 0 && got_pid == f20_pid);
    assert(sfmt_close_fd(f20_fd) == 0);
    assert(sfmt_kill_and_reap_pidfds_tracked(&f20_pidfd, 1, 50, SFMT_REAP_FLAG_ALLOW_SIGKILL, &f20_disp) == 1);
    assert(sfmt_count_open_fds() == fd_base);
    printf("C_FINDING_20_FD_EXEC_PASS (unlinked-path TOCTOU eliminated, fd_count=%d)\n", fd_base);
  }

  /* Thread-exit worker survival + socket EOF shutdown:
   * Spawning a worker from a short-lived thread that exits while the parent
   * process lives MUST NOT kill the worker (no Linux PR_SET_PDEATHSIG thread
   * coupling). Closing the parent socket MUST trigger clean EOF exit. */
  {
    sfmt_thread_spawn_args_t args = {bin_u8, bin_len, -1, -1, -1, -1};
    pthread_t tid;
    assert(pthread_create(&tid, NULL, sfmt_spawn_from_ephemeral_thread, &args) == 0);
    assert(pthread_join(tid, NULL) == 0);
    assert(args.rc == 0 && args.fd >= 0 && args.pid > 0 && args.pidfd >= 0);

    /* Wait briefly after the spawning thread has exited; worker must remain alive. */
    struct timespec settle = {0, 25000000};
    (void)nanosleep(&settle, NULL);
    assert(sfmt_pid_is_alive(args.pid) == 1);

    uint8_t hdr[8];
    assert(read_all_nb(args.fd, hdr, 8, sfmt_monotonic_ms() + 5000) == 0);
    int32_t got_wid = 0, got_pid = 0;
    memcpy(&got_wid, hdr, 4);
    memcpy(&got_pid, hdr + 4, 4);
    assert(got_wid == 0 && got_pid == args.pid);

    uint8_t msg[16], rep[16];
    memset(msg, 0x3C, 16);
    assert(write_all_nb(args.fd, msg, 16) == 0);
    assert(read_all_nb(args.fd, rep, 16, sfmt_monotonic_ms() + 5000) == 0);
    for (int k = 0; k < 16; k++) assert(rep[k] == (uint8_t)(msg[k] ^ 0x5A));

    /* Close parent socket without bye frame or signal -> worker exits on EOF. */
    assert(sfmt_close_fd(args.fd) == 0);
    int status = 0;
    pid_t reaped = 0;
    int64_t wait_end = sfmt_monotonic_ms() + 2000;
    while (sfmt_monotonic_ms() < wait_end) {
      reaped = waitpid((pid_t)args.pid, &status, WNOHANG);
      if (reaped == (pid_t)args.pid) break;
      assert(reaped == 0 || (reaped < 0 && errno == EINTR));
      struct timespec sl = {0, 2000000};
      (void)nanosleep(&sl, NULL);
    }
    assert(reaped == (pid_t)args.pid);
    assert(WIFEXITED(status) && WEXITSTATUS(status) == 0);
    /* R1-09: Now that child was already externally reaped by waitpid(), calling
     * sfmt_kill_and_reap_pidfds_tracked on the retained pidfd MUST classify as
     * OWNERSHIP_LOST (-ECHILD), close the pidfd cleanly, mark SFMT_PIDFD_LOST (-2),
     * and NEVER re-signal numeric PID! */
    int32_t lost_disp = 0;
    assert(sfmt_kill_and_reap_pidfds_tracked(&args.pidfd, 1, 10, SFMT_REAP_FLAG_ALLOW_SIGKILL, &lost_disp) == -ECHILD);
    assert(lost_disp == SFMT_REAP_OWNERSHIP_LOST && args.pidfd == SFMT_PIDFD_LOST);
    assert(sfmt_pid_is_alive(args.pid) == 0);
    assert(sfmt_count_open_fds() == fd_base);
    printf("C_THREAD_EXIT_LIFETIME_PASS (worker survived spawning thread exit, EOF + OWNERSHIP_LOST verified)\n");
  }

  /* R1-09 Retry Regression: slot A hits OWNERSHIP_LOST while slot B (SIGTERM-ignoring)
   * stays RETRYABLE_STILL_RUNNING. Call 1 (no SIGKILL) MUST return -ECHILD with
   * disp=[3, 2] and pidfds[0]=SFMT_PIDFD_LOST; Call 2 (retry with SIGKILL) MUST reap B
   * AND STILL return -ECHILD with disp=[3, 1] and pidfds=[SFMT_PIDFD_LOST, -1]! */
  {
    int32_t b_fd = -1, b_pid = -1, b_pidfd = -1;
    assert(sfmt_spawn_worker(bin_u8, bin_len, 90, 0, &b_fd, &b_pid, &b_pidfd) == 0);
    uint8_t ready[4];
    assert(read_all_nb(b_fd, ready, 4, sfmt_monotonic_ms() + 5000) == 0);
    assert(sfmt_close_fd(b_fd) == 0);

    int32_t lost_pfd = (int32_t)syscall(SYS_pidfd_open, getpid(), 0U);
    assert(lost_pfd >= 0);
    int32_t pidfds[2] = {lost_pfd, b_pidfd};
    int32_t disp[2] = {0, 0};

    /* Call 1: no SIGKILL -> slot A OWNERSHIP_LOST, slot B RETRYABLE_STILL_RUNNING -> -ECHILD! */
    assert(sfmt_kill_and_reap_pidfds_tracked(pidfds, 2, 10, 0, disp) == -ECHILD);
    assert(disp[0] == SFMT_REAP_OWNERSHIP_LOST && pidfds[0] == SFMT_PIDFD_LOST);
    assert(disp[1] == SFMT_REAP_RETRYABLE_STILL_RUNNING && pidfds[1] >= 0);

    /* Call 2: retry with SIGKILL -> slot B CONFIRMED_EXITED, slot A STILL OWNERSHIP_LOST -> -ECHILD! */
    assert(sfmt_kill_and_reap_pidfds_tracked(pidfds, 2, 20, SFMT_REAP_FLAG_ALLOW_SIGKILL, disp) == -ECHILD);
    assert(disp[0] == SFMT_REAP_OWNERSHIP_LOST && pidfds[0] == SFMT_PIDFD_LOST);
    assert(disp[1] == SFMT_REAP_CONFIRMED_EXITED && pidfds[1] == -1);
    assert(sfmt_pid_is_alive(b_pid) == 0);
    assert(sfmt_count_open_fds() == fd_base);
    printf("C_R109_RETRY_OWNERSHIP_LOST_PASS (2-call retry preserved -ECHILD & disp=3)\n");
  }

  /* V032-H-032 Negative Controls:
   *  (a) Owned liveness FD validator accepts current-process SOCK_CLOEXEC
   *      AF_UNIX/SOCK_STREAM socketpair and rejects: non-CLOEXEC socket,
   *      pipe (non-socket), and inherited socketpair from a parent process.
   *  (b) Worker bootstrap fails closed when expected_ppid <= 0, mismatched
   *      expected_ppid, or FD 3 is an inherited socketpair from a grandparent. */
  {
    int sv[2] = {-1, -1};
    assert(socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, sv) == 0);
    assert(sfmt_validate_owned_liveness_fd(sv[0]) == 0);
    assert(sfmt_validate_owned_liveness_fd(sv[1]) == 0);

    /* Non-CLOEXEC socketpair must be rejected (-EPERM). */
    int fl = fcntl(sv[0], F_GETFD);
    assert(fl >= 0 && (fl & FD_CLOEXEC) != 0);
    assert(fcntl(sv[0], F_SETFD, fl & ~FD_CLOEXEC) == 0);
    assert(sfmt_validate_owned_liveness_fd(sv[0]) == -EPERM);
    assert(fcntl(sv[0], F_SETFD, fl | FD_CLOEXEC) == 0);
    assert(sfmt_validate_owned_liveness_fd(sv[0]) == 0);

    /* Non-socket pipe must be rejected (-ENOTSOCK). */
    int pfd[2] = {-1, -1};
    assert(pipe2(pfd, O_CLOEXEC) == 0);
    assert(sfmt_validate_owned_liveness_fd(pfd[0]) < 0);
    close(pfd[0]);
    close(pfd[1]);

    /* Inherited socketpair from parent process must fail SO_PEERCRED in child
     * (owned liveness check rejects inherited endpoint, and worker bootstrap
     * rejects expected_ppid <= 0, mismatched ppid, and non-socket FD 3). */
    assert(fcntl(sv[1], F_SETFD, 0) == 0); /* Keep sv[1] open across fork */
    pid_t probe_child = fork();
    assert(probe_child >= 0);
    if (probe_child == 0) {
      /* Child re-enables FD_CLOEXEC on inherited sv[1]; SO_PEERCRED still names parent! */
      if (fcntl(sv[1], F_SETFD, FD_CLOEXEC) != 0) _exit(21);
      if (sfmt_validate_owned_liveness_fd(sv[1]) >= 0) _exit(22);

      /* Spawned grandchild inheriting grandparent sv[1] on FD 3 must fail bootstrap
       * because grandparent SO_PEERCRED != getppid() (child)! */
      pid_t grand = fork();
      if (grand < 0) _exit(23);
      if (grand == 0) {
        if (dup2(sv[1], SFMT_WORKER_FD) != SFMT_WORKER_FD) _exit(24);
        /* Pass child's PID as expected_ppid: getppid() matches, but SO_PEERCRED
         * names grandparent -> sfmt_worker_bootstrap MUST _exit(1)! */
        (void)sfmt_worker_bootstrap((int32_t)getppid());
        _exit(25);
      }
      int gst = 0;
      if (waitpid(grand, &gst, 0) != grand) _exit(26);
      if (!WIFEXITED(gst) || WEXITSTATUS(gst) != 1) _exit(27);

      /* Negative control: expected_ppid == 0 with valid parent socket on FD 3 MUST _exit(1). */
      pid_t zero_ppid = fork();
      if (zero_ppid < 0) _exit(28);
      if (zero_ppid == 0) {
        int csv[2] = {-1, -1};
        if (socketpair(AF_UNIX, SOCK_STREAM, 0, csv) != 0) _exit(29);
        if (dup2(csv[1], SFMT_WORKER_FD) != SFMT_WORKER_FD) _exit(30);
        (void)sfmt_worker_bootstrap(0);
        _exit(31);
      }
      int zst = 0;
      if (waitpid(zero_ppid, &zst, 0) != zero_ppid) _exit(32);
      if (!WIFEXITED(zst) || WEXITSTATUS(zst) != 1) _exit(33);

      /* Negative control: mismatched expected_ppid (getppid()+1) MUST _exit(1). */
      pid_t bad_ppid = fork();
      if (bad_ppid < 0) _exit(34);
      if (bad_ppid == 0) {
        if (dup2(sv[1], SFMT_WORKER_FD) != SFMT_WORKER_FD) _exit(35);
        (void)sfmt_worker_bootstrap((int32_t)getppid() + 1);
        _exit(36);
      }
      int bst = 0;
      if (waitpid(bad_ppid, &bst, 0) != bad_ppid) _exit(37);
      if (!WIFEXITED(bst) || WEXITSTATUS(bst) != 1) _exit(38);

      _exit(0);
    }
    int pst = 0;
    assert(waitpid(probe_child, &pst, 0) == probe_child);
    assert(WIFEXITED(pst) && WEXITSTATUS(pst) == 0);
    close(sv[0]);
    close(sv[1]);

    /* Unconfirmed reap summary, mandatory peercred (B-08), uid_t >= 2^31 (B-14),
     * capacity span (B-13), and live IPC raw header validator (B-06, R1-28). */
    assert(sfmt_validate_reap_summary(2, 1, 0, 0, 0) == -ECHILD);
    assert(sfmt_validate_reap_summary(1, 1, 1, 0, 0) == -ECHILD);
    assert(sfmt_validate_reap_summary(2, 0, 1, 1, 0) == -ECHILD);
    assert(sfmt_validate_reap_summary(1, 0, 0, 1, 0) == -EAGAIN);
    assert(sfmt_validate_reap_summary(1, 1, 0, 0, -EIO) == -EIO);
    assert(sfmt_validate_reap_summary(2, 2, 0, 0, 0) == 2);
    assert(sfmt_classify_pidfd_reap_disposition(-1, 0, 0, 0) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition(5, 0, 123, 0) == SFMT_REAP_CONFIRMED_EXITED);
    assert(sfmt_classify_pidfd_reap_disposition(5, 0, 0, 0) == SFMT_REAP_RETRYABLE_STILL_RUNNING);
    assert(sfmt_classify_pidfd_reap_disposition(5, -1, 0, ECHILD) == SFMT_REAP_OWNERSHIP_LOST);
    assert(sfmt_classify_pidfd_reap_disposition(5, -1, 0, EINTR) == SFMT_REAP_RETRYABLE_STILL_RUNNING);
    assert(sfmt_validate_bootstrap_identity(100, 100, AF_UNIX, SOCK_STREAM, 0, 100, 1000U, 1000U) == -EPERM);
    assert(sfmt_validate_owned_fd_state(3, FD_CLOEXEC, AF_UNIX, SOCK_STREAM, 0, 100, 100, 1000U, 1000U) == -EPERM);
    /* B-14: high uid_t >= 2^31 MUST succeed when matching, never turn negative! */
    uid_t high_uid = (uid_t)0x80000123U;
    assert(sfmt_validate_bootstrap_identity(100, 100, AF_UNIX, SOCK_STREAM, 1, 100, high_uid, high_uid) == 0);
    assert(sfmt_validate_owned_fd_state(3, FD_CLOEXEC, AF_UNIX, SOCK_STREAM, 1, 100, 100, high_uid, high_uid) == 0);
    assert(sfmt_validate_bootstrap_identity(100, 100, AF_UNIX, SOCK_STREAM, 1, 100, high_uid, high_uid + 1U) == -EACCES);

    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 1U, 0U, 0U, 0U, 72U, SFMT_WIRE_MAX_FRAME_BYTES) == 0);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 1U, 1U, 0U, 0U, 72U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 4U, 1U, 0U, 0U, 0U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 5U, 1U, 0U, 0U, 0U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 5U, 0U, 0U, 0U, 16U, SFMT_WIRE_MAX_FRAME_BYTES) == 0);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 1U, 0U, 0U, 0U, 71U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 2U, 0U, 0U, 1U, 64U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 2U, 1U, 0U, 1U, 64U, SFMT_WIRE_MAX_FRAME_BYTES) == 0);
    /* B-06: start_slot + item_count > INT32_MAX overflow MUST fail closed! */
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 2U, 1U, 0x7FFFFFF0U, 0x10U, 64U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    assert(sfmt_validate_ipc_header_bounds(SFMT_WIRE_MAGIC, 1U, 2U, 1U, 0x7FFFFFF0U, 0x0FU, 64U, SFMT_WIRE_MAX_FRAME_BYTES) == 0);
    assert(sfmt_validate_ipc_header_bounds(0U, 1U, 2U, 1U, 0U, 1U, 64U, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    uint8_t raw_hdr[32];
    memset(raw_hdr, 0, sizeof(raw_hdr));
    raw_hdr[0] = 0x54; raw_hdr[1] = 0x4D; raw_hdr[2] = 0x46; raw_hdr[3] = 0x53; /* SFMT LE */
    raw_hdr[4] = 1; /* version = 1 */
    raw_hdr[6] = 1; /* MSG_READY */
    raw_hdr[28] = 72; /* payload_len = 72 */
    assert(sfmt_validate_ipc_header_raw(raw_hdr, 32, SFMT_WIRE_MAX_FRAME_BYTES) == 0);
    assert(sfmt_validate_ipc_header_raw(raw_hdr, 31, SFMT_WIRE_MAX_FRAME_BYTES) == -1);
    raw_hdr[28] = 71;
    assert(sfmt_validate_ipc_header_raw(raw_hdr, 32, SFMT_WIRE_MAX_FRAME_BYTES) == -1);

    assert(sfmt_count_open_fds() == fd_base);
    printf("C_V032_H032_IDENTITY_AND_OWNED_FD_PASS (SO_PEERCRED, inherited FD, ppid<=0, reap summary verified)\n");
  }

  printf("ALL_C_ASAN_UBSAN_TRAPS_PASS\n");
  return 0;
}
