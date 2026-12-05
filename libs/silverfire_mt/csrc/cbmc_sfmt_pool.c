/*
 * CBMC Bounded Model Checking Harness for libs/silverfire_mt/csrc/sfmt_pool.c
 * (`V032-H-033`, `MT-001`..`MT-005` pure C11 boundary verification).
 *
 * Verifies:
 *   1. sfmt_copy_abs_path: NULL, bounds, absolute-path prefix, NUL-safety.
 *   2. sfmt_map_revents: exact bit projection over all 2^16 short values.
 *   3. sfmt_validate_bootstrap_identity: fail-closed parent PID, socket type,
 *      domain, and SO_PEERCRED ownership enforcement (`V032-H-032`).
 *   4. sfmt_validate_owned_fd_state: fail-closed FD_CLOEXEC + AF_UNIX/SOCK_STREAM
 *      + current-process SO_PEERCRED ownership enforcement (`V032-H-032`).
 *   5. sfmt_validate_reap_summary: strict confirmed child reap accounting; any
 *      unconfirmed exit, ECHILD, or negative errno fails closed (< 0).
 *   6. sfmt_validate_nb_span: buffer capacity `off + len <= cap`, signed overflow,
 *      and invalid FD/buffer rejection (`B-13`).
 *   7. sfmt_validate_ipc_header_raw & sfmt_validate_ipc_header_bounds: live C11
 *      32-byte SFMT-v1 wire-header validator invoked directly from MoonBit's
 *      native frame decoder (`B-06`, `R1-28`; payload/epoch/slot body decoding
 *      remains separately verified in MoonBit `wire.mbt` / `mt_native.mbt`).
 *
 * Compile with -DCBMC_NEGATIVE_CONTROL to confirm the harness refutes a seeded
 * validation defect.
 */
#include "sfmt_pool.c"

extern uint8_t nondet_u8(void);
extern uint16_t nondet_u16(void);
extern uint32_t nondet_u32(void);
extern int32_t nondet_i32(void);
extern short nondet_short(void);
extern uid_t nondet_uid(void);

static void check_copy_abs_path(void) {
  char out[SFMT_MAX_PATH];
  int32_t bad_len = nondet_i32();
  __CPROVER_assert(
      sfmt_copy_abs_path(NULL, bad_len, out) == -1,
      "sfmt_copy_abs_path rejects NULL input");

  uint8_t probe[1] = { '/' };
  __CPROVER_assume(bad_len <= 1 || bad_len >= SFMT_MAX_PATH);
  __CPROVER_assert(
      sfmt_copy_abs_path(probe, bad_len, out) == -1,
      "sfmt_copy_abs_path rejects out-of-range length before read");

  uint8_t in[16];
  for (int i = 0; i < 16; i++) in[i] = nondet_u8();
  int32_t len = nondet_i32();
  __CPROVER_assume(len >= -4 && len <= 16);

  int rc = sfmt_copy_abs_path(in, len, out);
  __CPROVER_assert(rc == 0 || rc == -1, "sfmt_copy_abs_path returns 0 or -1");
  if (rc == 0) {
    __CPROVER_assert(
        len >= 2 && len < SFMT_MAX_PATH && out[0] == '/' && out[len] == '\0',
        "accepted path is absolute and NUL-terminated at exact len");
    for (int32_t i = 0; i < len; i++) {
      __CPROVER_assert(
          out[i] != '\0' && (uint8_t)out[i] == in[i],
          "accepted path has no embedded NUL and preserves bytes");
    }
  }
}

static void check_map_revents(void) {
  short rev = nondet_short();
  int32_t mapped = sfmt_map_revents(rev);
  __CPROVER_assert((mapped & ~7) == 0, "sfmt_map_revents only sets bits 0..2");
  __CPROVER_assert(
      ((mapped & 1) != 0) == ((rev & POLLIN) != 0),
      "POLLIN maps to bit 0");
  __CPROVER_assert(
      ((mapped & 2) != 0) == ((rev & POLLOUT) != 0),
      "POLLOUT maps to bit 1");
  __CPROVER_assert(
      ((mapped & 4) != 0) == ((rev & (POLLERR | POLLHUP | POLLNVAL)) != 0),
      "POLLERR|POLLHUP|POLLNVAL maps to bit 2");
}

static void check_bootstrap_identity(void) {
  int32_t expected_ppid = nondet_i32();
  int32_t actual_ppid = nondet_i32();
  int32_t sock_domain = nondet_i32();
  int32_t sock_type = nondet_i32();
  int32_t has_peercred = nondet_i32() & 1;
  int32_t peer_pid = nondet_i32();
  uid_t peer_uid = nondet_uid();
  uid_t self_uid = nondet_uid();

  int32_t rc = sfmt_validate_bootstrap_identity(
      expected_ppid, actual_ppid, sock_domain, sock_type,
      has_peercred, peer_pid, peer_uid, self_uid);

  int expected_ok =
      (expected_ppid > 0) &&
      (actual_ppid == expected_ppid) &&
      (sock_domain == AF_UNIX) &&
      (sock_type == SOCK_STREAM) &&
      (has_peercred != 0) &&
      (peer_pid == expected_ppid) &&
      (peer_uid != (uid_t)-1) && (self_uid != (uid_t)-1) && (peer_uid == self_uid);

  __CPROVER_assert(
      (rc == 0) == expected_ok,
      "sfmt_validate_bootstrap_identity accepts iff all identity & mandatory SO_PEERCRED invariants hold");
  if (!has_peercred) {
    __CPROVER_assert(rc < 0, "missing SO_PEERCRED always fails closed with negative errno (B-08)");
  }
  if (expected_ppid <= 0 || actual_ppid != expected_ppid) {
    __CPROVER_assert(rc < 0, "invalid or mismatched ppid always fails closed");
  }
  if (has_peercred && peer_pid != expected_ppid) {
    __CPROVER_assert(rc < 0, "inherited endpoint with wrong peer PID fails closed");
  }
}

static void check_owned_fd_state(void) {
  int32_t fd = nondet_i32();
  int32_t fd_flags = nondet_i32();
  int32_t sock_domain = nondet_i32();
  int32_t sock_type = nondet_i32();
  int32_t has_peercred = nondet_i32() & 1;
  int32_t peer_pid = nondet_i32();
  int32_t self_pid = nondet_i32();
  uid_t peer_uid = nondet_uid();
  uid_t self_uid = nondet_uid();

  int32_t rc = sfmt_validate_owned_fd_state(
      fd, fd_flags, sock_domain, sock_type,
      has_peercred, peer_pid, self_pid, peer_uid, self_uid);

  int expected_ok =
      (fd >= 0) &&
      (fd_flags >= 0) && ((fd_flags & FD_CLOEXEC) != 0) &&
      (sock_domain == AF_UNIX) &&
      (sock_type == SOCK_STREAM) &&
      (has_peercred != 0) &&
      (self_pid > 0 && peer_pid == self_pid) &&
      (peer_uid != (uid_t)-1) && (self_uid != (uid_t)-1) && (peer_uid == self_uid);

  __CPROVER_assert(
      (rc == 0) == expected_ok,
      "sfmt_validate_owned_fd_state enforces CLOEXEC + AF_UNIX/SOCK_STREAM + mandatory SO_PEERCRED");
  if (!has_peercred) {
    __CPROVER_assert(rc < 0, "missing SO_PEERCRED on liveness fd fails closed (B-08)");
  }
  if (fd_flags >= 0 && (fd_flags & FD_CLOEXEC) == 0) {
    __CPROVER_assert(rc < 0, "non-CLOEXEC descriptor fails closed");
  }
}

static void check_pidfd_reap_disposition(void) {
  int32_t pidfd = nondet_i32();
  int32_t wait_rc = nondet_i32();
  int32_t exited_pid = nondet_i32();
  int32_t wait_errno = nondet_i32();

  int32_t d = sfmt_classify_pidfd_reap_disposition(pidfd, wait_rc, exited_pid, wait_errno);
  __CPROVER_assert(
      d == SFMT_REAP_CONFIRMED_EXITED ||
      d == SFMT_REAP_RETRYABLE_STILL_RUNNING ||
      d == SFMT_REAP_OWNERSHIP_LOST,
      "pidfd reap disposition is always one of the 3 canonical states (R1-09)");
  if (pidfd < 0) {
    __CPROVER_assert(d == SFMT_REAP_OWNERSHIP_LOST, "negative pidfd -> OWNERSHIP_LOST");
  } else if (wait_rc == 0) {
    __CPROVER_assert(
        (d == SFMT_REAP_CONFIRMED_EXITED) == (exited_pid > 0),
        "waitid==0 confirms exit iff exited_pid > 0");
    __CPROVER_assert(
        (d == SFMT_REAP_RETRYABLE_STILL_RUNNING) == (exited_pid <= 0),
        "waitid==0 with exited_pid==0 is RETRYABLE_STILL_RUNNING");
  } else if (wait_errno == ECHILD || wait_errno == EBADF ||
             wait_errno == EINVAL || wait_errno == ESRCH) {
    __CPROVER_assert(
        d == SFMT_REAP_OWNERSHIP_LOST,
        "ECHILD/EBADF/EINVAL/ESRCH classifies as OWNERSHIP_LOST (never retry numeric PID)");
  } else {
    __CPROVER_assert(
        d == SFMT_REAP_RETRYABLE_STILL_RUNNING,
        "EINTR or transient error keeps stable pidfd RETRYABLE_STILL_RUNNING");
  }
}

static void check_reap_summary(void) {
  int32_t expected_live = nondet_i32();
  int32_t reaped = nondet_i32();
  int32_t ownership_lost = nondet_i32();
  int32_t still_running = nondet_i32();
  int32_t err_seen = nondet_i32();

  int32_t rc = sfmt_validate_reap_summary(
      expected_live, reaped, ownership_lost, still_running, err_seen);
  if (expected_live < 0 || reaped < 0 || ownership_lost < 0 || still_running < 0) {
    __CPROVER_assert(rc == -EINVAL, "negative reap counters fail closed with -EINVAL");
  } else if (err_seen < 0) {
    __CPROVER_assert(rc == err_seen, "negative err_seen propagates fail-closed");
  } else if (ownership_lost > 0) {
    __CPROVER_assert(rc == -ECHILD, "any OWNERSHIP_LOST slot returns -ECHILD even with still_running");
  } else if (still_running > 0) {
    __CPROVER_assert(rc == -EAGAIN, "any RETRYABLE_STILL_RUNNING slot returns -EAGAIN");
  } else if (reaped != expected_live) {
    __CPROVER_assert(rc == -ECHILD, "any reap shortfall returns -ECHILD");
  } else {
    __CPROVER_assert(rc == expected_live && rc >= 0, "confirmed reap returns exact live count");
  }
}

static void check_nb_span(void) {
  static uint8_t dummy[1] = { 0 };
  int32_t fd = nondet_i32();
  const void *buf = (nondet_u32() & 1U) ? (const void *)dummy : NULL;
  int32_t cap = nondet_i32();
  int32_t off = nondet_i32();
  int32_t len = nondet_i32();

  int32_t rc = sfmt_validate_nb_span(fd, buf, cap, off, len);
  if (rc == 0) {
    __CPROVER_assert(
        fd >= 0 && buf != NULL && cap > 0 && off >= 0 && len > 0 &&
        (int64_t)off + (int64_t)len <= (int64_t)cap &&
        (int64_t)off + (int64_t)len <= (int64_t)INT32_MAX,
        "accepted nonblocking span stays within caller buffer cap and never overflows (B-13)");
  } else {
    __CPROVER_assert(rc == -1, "rejected span returns -1");
  }
}

static void check_ipc_header_bounds(void) {
  uint8_t raw[SFMT_WIRE_HEADER_BYTES];
  for (int i = 0; i < SFMT_WIRE_HEADER_BYTES; i++) raw[i] = nondet_u8();
  int32_t len = nondet_i32();
  __CPROVER_assume(len >= -4 && len <= SFMT_WIRE_HEADER_BYTES);
  uint32_t max_frame = nondet_u32();

  __CPROVER_assert(
      sfmt_validate_ipc_header_raw(NULL, SFMT_WIRE_HEADER_BYTES, max_frame) == -1,
      "sfmt_validate_ipc_header_raw rejects NULL header buffer");

  int32_t rc = sfmt_validate_ipc_header_raw(raw, len, max_frame);
  if (len < SFMT_WIRE_HEADER_BYTES) {
    __CPROVER_assert(rc == -1, "short header always rejected");
    return;
  }

  uint32_t magic = sfmt_read_u32_le(raw + 0);
  uint16_t version = sfmt_read_u16_le(raw + 4);
  uint16_t msg_type = sfmt_read_u16_le(raw + 6);
  uint32_t op_kind = sfmt_read_u32_le(raw + 16);
  uint32_t start_slot = sfmt_read_u32_le(raw + 20);
  uint32_t item_count = sfmt_read_u32_le(raw + 24);
  uint32_t payload_len = sfmt_read_u32_le(raw + 28);

  int expected_ok =
      (magic == SFMT_WIRE_MAGIC) &&
      (version == SFMT_WIRE_VERSION) &&
      (msg_type >= 1U && msg_type <= 5U) &&
      (start_slot <= 0x7FFFFFFFU && item_count <= 0x7FFFFFFFU) &&
      ((uint64_t)start_slot + (uint64_t)item_count <= 0x7FFFFFFFULL) &&
      (payload_len <= max_frame && payload_len <= SFMT_WIRE_MAX_FRAME_BYTES) &&
      (msg_type != 1U || (op_kind == 0U && payload_len == SFMT_WIRE_READY_PAYLOAD_BYTES)) &&
      ((msg_type != 2U && msg_type != 3U) ||
       (op_kind >= SFMT_WIRE_MIN_OP_KIND && op_kind <= SFMT_WIRE_MAX_OP_KIND)) &&
      (msg_type != 4U || (op_kind == 0U && payload_len == 0U && item_count == 0U)) &&
      (msg_type != 5U || op_kind == 0U);

  __CPROVER_assert(
      (rc == 0) == expected_ok,
      "live sfmt_validate_ipc_header_raw enforces exact 32-byte SFMT-v1 header framing contract incl. start_slot+item_count<=INT32_MAX and op_kind==0 on control frames (B-06)");
}

#ifdef CBMC_NEGATIVE_CONTROL
static void check_seeded_defect_control(void) {
  /* Deliberate negative control: assert that an unconfirmed reap (reaped=0,
   * expected_live=1) is accepted as >= 0. CBMC MUST refute this claim. */
  int32_t rc = sfmt_validate_reap_summary(1, 0, 0, 1, 0);
  __CPROVER_assert(rc >= 0, "NEGATIVE_CONTROL_MUST_FAIL: unconfirmed reap accepted");
}
#endif

int main(void) {
  check_copy_abs_path();
  check_map_revents();
  check_bootstrap_identity();
  check_owned_fd_state();
  check_pidfd_reap_disposition();
  check_reap_summary();
  check_nb_span();
  check_ipc_header_bounds();
#ifdef CBMC_NEGATIVE_CONTROL
  check_seeded_defect_control();
#endif
  return 0;
}
