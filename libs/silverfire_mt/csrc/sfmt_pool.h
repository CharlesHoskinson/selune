/*
 * Public C11 interface and constants for hoskinson/silverfire_mt's Linux
 * worker process-ownership layer (`SFC-015`, `SFC-016`, `SFC-031`, `SFC-038`).
 *
 * Admitted Linux launch contract (Owner Decision #8):
 *   - Atomic worker creation via raw `syscall(SYS_clone3, ...)` with
 *     `flags = CLONE_PIDFD | CLONE_AUTOREAP` and `exit_signal = 0`, followed
 *     immediately by `execveat(exec_fd, "", argv, envp, AT_EMPTY_PATH)` on the
 *     parent-hashed executable descriptor (zero path TOCTOU, zero child runtime
 *     execution under `CAG-27`).
 *   - glibc 2.43 `pidfd_spawn` is explicitly rejected because it sets
 *     `exit_signal = SIGCHLD`, exposing workers to ordinary `waitpid(-1, 0)`
 *     reapers and `SIGCHLD = SIG_IGN` / `SA_NOCLDWAIT` autoreaping.
 *   - Plain `clone3(CLONE_PIDFD, exit_signal = 0)` without `CLONE_AUTOREAP` is
 *     insufficient for exclusive parent exit ownership: in mainline Linux,
 *     `kernel/signal.c:do_notify_parent()` forces `exit_signal` to `SIGCHLD`
 *     when `tsk->parent_exec_id != parent->self_exec_id` (when the parent
 *     exec'd), and a plain non-autoreap child after `execveat` is empirically
 *     reaped by competing host `waitpid(-1, 0)` / `waitpid(-1, __WALL)` calls.
 *     `CLONE_AUTOREAP` (`(1ULL << 34)`, enforcing `exit_signal = 0` in the
 *     kernel ABI, verified empirically on Linux 7.2/7.3) survives `execveat`
 *     and prevents competing host `waitpid(-1, 0)` and `waitpid(-1, __WALL)`
 *     reapers (as well as `SIGCHLD = SIG_IGN` and `SA_NOCLDWAIT`) from stealing
 *     the worker's exit status before `PIDFD_GET_INFO(PIDFD_INFO_EXIT)`.
 *   - Exclusive worker signaling via `pidfd_send_signal`; zero numeric-PID
 *     `kill()`, `killpg()`, or `waitpid()` calls anywhere in `sfmt_pool.o`.
 */
#ifndef SFMT_POOL_H
#define SFMT_POOL_H

#include <stdint.h>

#ifndef SFMT_MAX_PATH
#define SFMT_MAX_PATH 1024
#endif
#ifndef SFMT_MAX_POLL_FDS
#define SFMT_MAX_POLL_FDS 64
#endif
#ifndef SFMT_MAX_TRACKED_PIDFDS
#define SFMT_MAX_TRACKED_PIDFDS 256
#endif
#ifndef SFMT_SPAWN_EXEC_TIMEOUT_MS
#define SFMT_SPAWN_EXEC_TIMEOUT_MS 5000
#endif
#ifndef SFMT_WORKER_FD
#define SFMT_WORKER_FD 3
#endif
#ifndef SFMT_EXEC_STAGE_FD
#define SFMT_EXEC_STAGE_FD 4
#endif
#ifndef SFMT_MIN_STAGE_FD
#define SFMT_MIN_STAGE_FD 5
#endif
#ifndef SFMT_WIRE_MAGIC
#define SFMT_WIRE_MAGIC 0x53464D54U
#endif
#ifndef SFMT_WIRE_VERSION
#define SFMT_WIRE_VERSION 1U
#endif
#ifndef SFMT_WIRE_HEADER_BYTES
#define SFMT_WIRE_HEADER_BYTES 32
#endif
#ifndef SFMT_WIRE_MAX_FRAME_BYTES
#define SFMT_WIRE_MAX_FRAME_BYTES 4194304U
#endif
#ifndef SFMT_WIRE_READY_PAYLOAD_BYTES
#define SFMT_WIRE_READY_PAYLOAD_BYTES 72U
#endif
#ifndef SFMT_WIRE_MIN_OP_KIND
#define SFMT_WIRE_MIN_OP_KIND 1U
#endif
#ifndef SFMT_WIRE_MAX_OP_KIND
#define SFMT_WIRE_MAX_OP_KIND 8U
#endif

/* Canonical per-worker pidfd reap dispositions (`R1-09`, `SFC-038`). */
#ifndef SFMT_REAP_CONFIRMED_EXITED
#define SFMT_REAP_CONFIRMED_EXITED        1
#endif
#ifndef SFMT_REAP_RETRYABLE_STILL_RUNNING
#define SFMT_REAP_RETRYABLE_STILL_RUNNING 2
#endif
#ifndef SFMT_REAP_OWNERSHIP_LOST
#define SFMT_REAP_OWNERSHIP_LOST          3
#endif
#ifndef SFMT_REAP_FLAG_ALLOW_SIGKILL
#define SFMT_REAP_FLAG_ALLOW_SIGKILL      1
#endif
#ifndef SFMT_PIDFD_LOST
#define SFMT_PIDFD_LOST                   (-2)
#endif

/* Typed `clone3` / route-availability failure classes (`SFC-016`). */
#ifndef SFMT_SPAWN_FAIL_NONE
#define SFMT_SPAWN_FAIL_NONE              0
#endif
#ifndef SFMT_SPAWN_FAIL_CLONE3_ENOSYS
#define SFMT_SPAWN_FAIL_CLONE3_ENOSYS     1
#endif
#ifndef SFMT_SPAWN_FAIL_CLONE3_EPERM
#define SFMT_SPAWN_FAIL_CLONE3_EPERM      2
#endif
#ifndef SFMT_SPAWN_FAIL_CLONE3_EINVAL
#define SFMT_SPAWN_FAIL_CLONE3_EINVAL     3
#endif
#ifndef SFMT_SPAWN_FAIL_CLONE3_OTHER
#define SFMT_SPAWN_FAIL_CLONE3_OTHER      4
#endif
#ifndef SFMT_SPAWN_FAIL_EXEC
#define SFMT_SPAWN_FAIL_EXEC              5
#endif
#ifndef SFMT_SPAWN_FAIL_ARG
#define SFMT_SPAWN_FAIL_ARG               6
#endif
#ifndef SFMT_SPAWN_FAIL_WORKER_LOST
#define SFMT_SPAWN_FAIL_WORKER_LOST       7
#endif
#ifndef SFMT_SPAWN_FAIL_TIMEOUT
#define SFMT_SPAWN_FAIL_TIMEOUT           8
#endif

#ifdef __cplusplus
extern "C" {
#endif

int32_t sfmt_validate_ipc_header_raw(
    const uint8_t *hdr, int32_t len, uint32_t max_frame_bytes);
int32_t sfmt_classify_clone3_errno(int32_t err);
int32_t sfmt_last_spawn_failure_class(void);

int64_t sfmt_monotonic_ms(void);
int64_t sfmt_monotonic_us(void);
int32_t sfmt_install_eintr_trap(void);
int32_t sfmt_eintr_trap_hits(void);
int32_t sfmt_getpid(void);
int32_t sfmt_close_fd(int32_t fd);
int32_t sfmt_pid_is_alive(int32_t pid);
int32_t sfmt_signal_pidfd(int32_t pidfd, int32_t sig);
int32_t sfmt_raise_self_signal(int32_t sig);
int32_t sfmt_pidfd_exit_status(int32_t pidfd, int32_t *out_exit_code);

int32_t sfmt_worker_bootstrap(int32_t expected_ppid);
int32_t sfmt_validate_owned_liveness_fd(int32_t fd);
int32_t sfmt_open_exec_fd(const uint8_t *bin_path, int32_t bin_len);
int32_t sfmt_read_fd_chunk(
    int32_t fd, int64_t offset, uint8_t *out_buf, int32_t cap);
int32_t sfmt_read_file_chunk(
    const uint8_t *path_bytes, int32_t path_len, int64_t offset,
    uint8_t *out_buf, int32_t cap);

int32_t sfmt_spawn_worker_fd(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd);
int32_t sfmt_spawn_worker_fd_with_deadline(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t exec_timeout_ms,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd);
int32_t sfmt_spawn_worker_fd_test_inject_errno(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t sim_clone3_errno,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd);
int32_t sfmt_spawn_worker_fd_test_launch_stall(
    int32_t exec_fd, const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t exec_timeout_ms,
    int32_t pre_exec_delay_ms, int32_t launch_reap_flags,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd);
int32_t sfmt_spawn_worker(
    const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd);
int32_t sfmt_spawn_worker_timed(
    const uint8_t *bin_path, int32_t bin_len, int32_t worker_id,
    int32_t pgid_hint, int32_t exec_timeout_ms,
    int32_t *out_fd, int32_t *out_pid, int32_t *out_pidfd);
int32_t sfmt_reap_quarantined_spawn_pidfds(int32_t grace_ms, int32_t flags);
int32_t sfmt_reap_quarantined_spawn_pidfds_detailed(
    int32_t grace_ms, int32_t flags,
    int32_t *out_reaped, int32_t *out_still_running, int32_t *out_ownership_lost);
int32_t sfmt_quarantined_spawn_pidfd_count(void);

int32_t sfmt_poll_fds(
    const int32_t *fds, const int32_t *want_mask, int32_t *revents_out,
    int32_t count, int64_t abs_deadline_ms);
int32_t sfmt_worker_wait_fd(int32_t fd, int32_t want_mask);
int32_t sfmt_nb_write(
    int32_t fd, const uint8_t *buf, int32_t cap, int32_t off, int32_t len);
int32_t sfmt_nb_read(
    int32_t fd, uint8_t *buf, int32_t cap, int32_t off, int32_t len);

int32_t sfmt_kill_and_reap_pidfds_tracked(
    int32_t *pidfds, int32_t count, int32_t grace_ms, int32_t flags,
    int32_t *out_disposition);
int32_t sfmt_count_open_fds(void);
int32_t sfmt_getenv_worker_bin(uint8_t *out, int32_t cap);

#ifdef __cplusplus
}
#endif

#endif /* SFMT_POOL_H */
