/*
 * Deterministic white-box fault-injection test for MED-02 (reap/close error
 * propagation and preservation of unconfirmed worker state on unexpected
 * waitpid() failures).
 *
 * Uses compile-time waitpid redirection in this test translation unit ONLY;
 * zero test hooks exist in libsilverfire.a / libsilverfire.so.1.
 */

#define _GNU_SOURCE

#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static pid_t g_fault_pid = -1;
static int g_fault_all = 0;
static pid_t g_echild_pid = -1;
static int g_waitpid_wnohang_calls = 0;
static int g_kill_calls_on_watched = 0;
static pid_t g_watched_pid = -1;

static pid_t sf_test_waitpid(pid_t pid, int *status, int options) {
  if ((options & WNOHANG) != 0 && (g_watched_pid <= 0 || pid == g_watched_pid)) {
    g_waitpid_wnohang_calls++;
  }
  if (g_echild_pid > 0 && pid == g_echild_pid) {
    errno = ECHILD;
    return -1;
  }
  if (g_fault_all || (g_fault_pid > 0 && pid == g_fault_pid)) {
    errno = EINVAL;
    return -1;
  }
  return waitpid(pid, status, options);
}

static int sf_test_kill(pid_t pid, int sig) {
  if (g_watched_pid > 0 && (pid == g_watched_pid || pid == -g_watched_pid)) {
    g_kill_calls_on_watched++;
  }
  return kill(pid, sig);
}

#define waitpid sf_test_waitpid
#define kill sf_test_kill
#include "../src/silverfire_client.c"
#undef kill
#undef waitpid

static int g_reap_checks = 0;

#define CHECK(cond)                                                          \
  do {                                                                       \
    if (!(cond)) {                                                           \
      fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond);        \
      exit(1);                                                               \
    }                                                                        \
    g_reap_checks++;                                                         \
  } while (0)

static const char *get_worker_bin_path(void) {
  const char *p = getenv("SELUNE_MCW_BIN");
  if (p && p[0] == '/') return p;
  return "/home/hoskinson/moonbit-agentic-platform/libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe";
}

static sf_context_config_t make_cfg(const char *bin) {
  sf_context_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.struct_size = (uint32_t)sizeof(cfg);
  cfg.abi_version = SF_ABI_VERSION;
  cfg.default_deadline_ms = 15000U;
  cfg.max_frame_bytes = SF_MAX_FRAME_BYTES;
  cfg.worker_bin_path = bin;
  return cfg;
}

static void reap_residual_pids(sf_mt_pool_t *slot) {
  g_fault_all = 0;
  g_fault_pid = -1;
  g_echild_pid = -1;
  for (uint32_t i = 0U; i < slot->workers_count; i++) {
    if (slot->workers[i].pid > 0) {
      int wst = 0;
      (void)kill(slot->workers[i].pid, SIGKILL);
      while (waitpid(slot->workers[i].pid, &wst, 0) < 0 && errno == EINTR) {}
      slot->workers[i].pid = -1;
    }
    if (slot->workers[i].pidfd >= 0) {
      close(slot->workers[i].pidfd);
      slot->workers[i].pidfd = -1;
    }
  }
  slot->workers_alive = 0;
}

int main(void) {
  const char *bin = get_worker_bin_path();
  sf_context_config_t cfg = make_cfg(bin);

  /* 1. sf_mt_pool_close MUST propagate waitpid failure as SF_ERR_WORKER_FAULT
   *    AND preserve workers_alive = 1 + unreaped PID! */
  {
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

    sf_mt_pool_limits_t lim;
    memset(&lim, 0, sizeof(lim));
    lim.struct_size = (uint32_t)sizeof(lim);
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = 2U;
    lim.chunk_size = 4U;

    sf_mt_pool_t *pool = NULL;
    CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

    uint32_t pidx = 0U;
    uint64_t pgen = 0ULL;
    CHECK(sf_decode_handle_token(pool, SF_HANDLE_KIND_POOL, &pidx, &pgen));
    sf_mt_pool_t *pslot = &g_pool_slots[pidx];
    pid_t target_pid = pslot->workers[0].pid;
    CHECK(target_pid > 0);

    g_fault_pid = target_pid;
    CHECK(sf_mt_pool_close(pool) == SF_ERR_WORKER_FAULT);
    CHECK(pslot->workers_alive == 1);
    CHECK(pslot->workers[0].pid == target_pid);
    CHECK(pslot->workers[1].pid == -1);

    reap_residual_pids(pslot);
    CHECK(sf_context_close(ctx) == SF_OK);
  }

  /* 2. sf_context_close MUST propagate child-pool close reap errors (even when
   *    the parent context's own worker reaps cleanly)! */
  {
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

    sf_mt_pool_limits_t lim;
    memset(&lim, 0, sizeof(lim));
    lim.struct_size = (uint32_t)sizeof(lim);
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = 1U;
    lim.chunk_size = 4U;

    sf_mt_pool_t *pool = NULL;
    CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

    uint32_t pidx = 0U;
    uint64_t pgen = 0ULL;
    CHECK(sf_decode_handle_token(pool, SF_HANDLE_KIND_POOL, &pidx, &pgen));
    sf_mt_pool_t *pslot = &g_pool_slots[pidx];
    pid_t child_pool_pid = pslot->workers[0].pid;
    CHECK(child_pool_pid > 0);

    /* Inject EINVAL ONLY on the child pool's worker PID; ctx->worker reaps cleanly! */
    g_fault_pid = child_pool_pid;
    CHECK(sf_context_close(ctx) == SF_ERR_WORKER_FAULT);
    CHECK(pslot->workers_alive == 1);
    CHECK(pslot->workers[0].pid == child_pool_pid);

    reap_residual_pids(pslot);
  }

  /* 3. sf_mt_verify_batch fault reap failure MUST preserve workers_alive = 1,
   *    surface SF_ERR_WORKER_FAULT, refuse respawn while waitpid fails, and
   *    recover cleanly once waitpid succeeds again! */
  {
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

    sf_mt_pool_limits_t lim;
    memset(&lim, 0, sizeof(lim));
    lim.struct_size = (uint32_t)sizeof(lim);
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = 1U;
    lim.chunk_size = 2U;

    sf_mt_pool_t *pool = NULL;
    CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

    uint32_t pidx = 0U;
    uint64_t pgen = 0ULL;
    CHECK(sf_decode_handle_token(pool, SF_HANDLE_KIND_POOL, &pidx, &pgen));
    sf_mt_pool_t *pslot = &g_pool_slots[pidx];
    pid_t worker_pid = pslot->workers[0].pid;
    CHECK(worker_pid > 0);

    /* Kill worker so the batch hits EOF/POLLHUP, while waitpid returns EINVAL! */
    g_fault_pid = worker_pid;
    CHECK(kill(worker_pid, SIGKILL) == 0);

    sf_mt_verify_item_t item;
    memset(&item, 0, sizeof(item));
    item.profile = SF_PROFILE_SECP256K1_CIP49;
    uint8_t dummy[4] = { 1U, 2U, 3U, 4U };
    item.pubkey.data = dummy;
    item.pubkey.len = 4U;
    item.input.data = dummy;
    item.input.len = 4U;
    item.signature.data = dummy;
    item.signature.len = 4U;

    sf_verify_outcome_t out_o = SF_VERIFY_VALID;
    sf_mt_batch_receipt_t rcpt;
    memset(&rcpt, 0, sizeof(rcpt));
    rcpt.struct_size = (uint32_t)sizeof(rcpt);
    rcpt.abi_version = SF_ABI_VERSION;

    CHECK(sf_mt_verify_batch(pool, 1ULL, &item, 1U, &out_o, 1U, &rcpt) == SF_ERR_WORKER_FAULT);
    CHECK(out_o == SF_VERIFY_MALFORMED_INPUT);
    CHECK(pslot->workers_alive == 1);
    CHECK(pslot->workers[0].pid == worker_pid);
    CHECK(pslot->workers[0].fd == -1);

    /* Next batch while waitpid still faults MUST NOT respawn over unconfirmed PID! */
    out_o = SF_VERIFY_VALID;
    CHECK(sf_mt_verify_batch(pool, 2ULL, &item, 1U, &out_o, 1U, &rcpt) == SF_ERR_WORKER_FAULT);
    CHECK(out_o == SF_VERIFY_MALFORMED_INPUT);
    CHECK(pslot->workers_alive == 1);
    CHECK(pslot->workers[0].pid == worker_pid);

    /* Clear waitpid fault: retry reap confirms quiescence, respawns fresh worker, and succeeds! */
    g_fault_pid = -1;
    out_o = SF_VERIFY_VALID;
    CHECK(sf_mt_verify_batch(pool, 3ULL, &item, 1U, &out_o, 1U, &rcpt) == SF_OK);
    CHECK(out_o == SF_VERIFY_MALFORMED_INPUT);
    CHECK(pslot->workers_alive == 1);
    CHECK(pslot->workers[0].pid > 0 && pslot->workers[0].pid != worker_pid);

    CHECK(sf_mt_pool_close(pool) == SF_OK);
    CHECK(sf_context_close(ctx) == SF_OK);
  }

  /* 4. PID-reuse guard: waitpid(WNOHANG) MUST run before any signal, and if a
   *    worker was already reaped (ECHILD) or already exited, ZERO kill() calls
   *    are issued and both pid & pidfd are cleared. */
  {
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

    sf_mt_pool_limits_t lim;
    memset(&lim, 0, sizeof(lim));
    lim.struct_size = (uint32_t)sizeof(lim);
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = 1U;
    lim.chunk_size = 2U;

    sf_mt_pool_t *pool = NULL;
    CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

    uint32_t pidx = 0U;
    uint64_t pgen = 0ULL;
    CHECK(sf_decode_handle_token(pool, SF_HANDLE_KIND_POOL, &pidx, &pgen));
    sf_mt_pool_t *pslot = &g_pool_slots[pidx];
    pid_t stolen_pid = pslot->workers[0].pid;
    CHECK(stolen_pid > 0);

    /* Simulate a host reaper killing and reaping the worker independently before teardown. */
    CHECK(kill(stolen_pid, SIGKILL) == 0);
    int wst = 0;
    while (waitpid(stolen_pid, &wst, 0) < 0 && errno == EINTR) {}

    /* Now fault teardown runs: waitpid(WNOHANG) observes ECHILD and MUST NOT call kill()! */
    g_watched_pid = stolen_pid;
    g_waitpid_wnohang_calls = 0;
    g_kill_calls_on_watched = 0;

    sf_mt_verify_item_t item;
    memset(&item, 0, sizeof(item));
    item.profile = SF_PROFILE_SECP256K1_CIP49;
    uint8_t dummy[4] = { 1U, 2U, 3U, 4U };
    item.pubkey.data = dummy; item.pubkey.len = 4U;
    item.input.data = dummy; item.input.len = 4U;
    item.signature.data = dummy; item.signature.len = 4U;

    sf_verify_outcome_t out_o = SF_VERIFY_VALID;
    sf_mt_batch_receipt_t rcpt;
    memset(&rcpt, 0, sizeof(rcpt));
    rcpt.struct_size = (uint32_t)sizeof(rcpt);
    rcpt.abi_version = SF_ABI_VERSION;

    CHECK(sf_mt_verify_batch(pool, 99ULL, &item, 1U, &out_o, 1U, &rcpt) == SF_ERR_WORKER_FAULT);
    CHECK(g_waitpid_wnohang_calls >= 1);
    CHECK(g_kill_calls_on_watched == 0);
    CHECK(pslot->workers[0].pid == -1);
    CHECK(pslot->workers[0].pidfd == -1);
    g_watched_pid = -1;

    CHECK(sf_mt_pool_close(pool) == SF_OK);
    CHECK(sf_context_close(ctx) == SF_OK);
  }

  printf("PASS test_reap_fault: 4 reap/PID-reuse fault-propagation suites, %d assertions OK\n", g_reap_checks);
  return 0;
}
