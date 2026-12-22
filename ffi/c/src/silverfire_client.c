#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

#include "silverfire.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#ifdef __linux__
#include <sys/syscall.h>
#endif
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static inline int sf_cancel_disable(void) {
#ifdef PTHREAD_CANCEL_DISABLE
  int old_state = PTHREAD_CANCEL_ENABLE;
  (void)pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &old_state);
  return old_state;
#else
  return 0;
#endif
}

static inline void sf_cancel_restore(int old_state) {
#ifdef PTHREAD_CANCEL_DISABLE
  (void)pthread_setcancelstate(old_state, NULL);
#else
  (void)old_state;
#endif
}

static inline int sf_slot_is_forked(const _Atomic pid_t *owner_pid) {
  pid_t owner = atomic_load_explicit(owner_pid, memory_order_acquire);
  return (owner != (pid_t)0 && owner != getpid());
}

/* ========================================================================= */
/* SFMT v1 Wire Constants (Exact 1:1 Match with libs/silverfire_mt/wire.mbt) */
/* ========================================================================= */

#define SFMT_MAGIC_U32          0x53464D54U
#define SFMT_VERSION_U16        1U
#define SFMT_HEADER_BYTES       32U
#define SFMT_READY_PAYLOAD_LEN  72U
#define SFMT_WORKER_FD          3
#define SFMT_EXEC_STAGE_FD      4

#define SFMT_MSG_READY          1U
#define SFMT_MSG_CHUNK_REQ      2U
#define SFMT_MSG_CHUNK_RESP     3U
#define SFMT_MSG_SHUTDOWN       4U
#define SFMT_MSG_ERROR          5U

#define SFMT_OP_SHA256                  1U
#define SFMT_OP_ED25519_VERIFY          2U
#define SFMT_OP_ECDSA_SECP256K1_CIP49   3U
#define SFMT_OP_ECDSA_SECP256K1_DER     4U
#define SFMT_OP_ECDSA_P256_DER          5U

#define SFMT_VERDICT_OK                 0U
#define SFMT_VERDICT_INVALID_SIG        1U
#define SFMT_VERDICT_MALFORMED_CRYPTO   2U
#define SFMT_VERDICT_INVALID_ITEM       251U

#define SF_MAX_PATH_LEN         1024U
#define SF_HANDLE_SLOTS         64U
#define SF_SHUTDOWN_GRACE_MS    200

#define SF_H_UNUSED             0U
#define SF_H_LIVE               1U
#define SF_H_CLOSING            2U
#define SF_H_CLOSED             3U

#define SF_ACTIVE_CAPS (SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL)

/* ========================================================================= */
/* Minimal Internal FIPS 180-4 SHA-256 (Handshake Pins & Canonical Receipts) */
/* ========================================================================= */

typedef struct {
  uint32_t state[8];
  uint64_t total_bits;
  uint8_t buf[64];
  size_t buf_len;
} sf_sha256_ctx_t;

static const uint32_t g_sha256_k[64] = {
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U,
  0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
  0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
  0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU,
  0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
  0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
  0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U,
  0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U,
  0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U
};

static uint32_t sf_rotr32(uint32_t x, uint32_t n) {
  return (x >> n) | (x << (32U - n));
}

static void sf_sha256_init(sf_sha256_ctx_t *c) {
  c->state[0] = 0x6a09e667U;
  c->state[1] = 0xbb67ae85U;
  c->state[2] = 0x3c6ef372U;
  c->state[3] = 0xa54ff53aU;
  c->state[4] = 0x510e527fU;
  c->state[5] = 0x9b05688cU;
  c->state[6] = 0x1f83d9abU;
  c->state[7] = 0x5be0cd19U;
  c->total_bits = 0ULL;
  c->buf_len = 0U;
}

static void sf_sha256_compress(sf_sha256_ctx_t *c, const uint8_t block[64]) {
  uint32_t w[64];
  for (int i = 0; i < 16; i++) {
    w[i] = ((uint32_t)block[i * 4] << 24) |
           ((uint32_t)block[i * 4 + 1] << 16) |
           ((uint32_t)block[i * 4 + 2] << 8) |
           (uint32_t)block[i * 4 + 3];
  }
  for (int i = 16; i < 64; i++) {
    uint32_t s0 = sf_rotr32(w[i - 15], 7U) ^ sf_rotr32(w[i - 15], 18U) ^ (w[i - 15] >> 3);
    uint32_t s1 = sf_rotr32(w[i - 2], 17U) ^ sf_rotr32(w[i - 2], 19U) ^ (w[i - 2] >> 10);
    w[i] = w[i - 16] + s0 + w[i - 7] + s1;
  }
  uint32_t a = c->state[0], b = c->state[1], cc = c->state[2], d = c->state[3];
  uint32_t e = c->state[4], f = c->state[5], g = c->state[6], h = c->state[7];
  for (int i = 0; i < 64; i++) {
    uint32_t s1 = sf_rotr32(e, 6U) ^ sf_rotr32(e, 11U) ^ sf_rotr32(e, 25U);
    uint32_t ch = (e & f) ^ ((~e) & g);
    uint32_t t1 = h + s1 + ch + g_sha256_k[i] + w[i];
    uint32_t s0 = sf_rotr32(a, 2U) ^ sf_rotr32(a, 13U) ^ sf_rotr32(a, 22U);
    uint32_t maj = (a & b) ^ (a & cc) ^ (b & cc);
    uint32_t t2 = s0 + maj;
    h = g; g = f; f = e; e = d + t1;
    d = cc; cc = b; b = a; a = t1 + t2;
  }
  c->state[0] += a; c->state[1] += b; c->state[2] += cc; c->state[3] += d;
  c->state[4] += e; c->state[5] += f; c->state[6] += g; c->state[7] += h;
}

static void sf_sha256_update(sf_sha256_ctx_t *c, const uint8_t *data, size_t len) {
  if (len == 0U) return;
  c->total_bits += (uint64_t)len * 8ULL;
  size_t off = 0U;
  if (c->buf_len > 0U) {
    size_t need = 64U - c->buf_len;
    size_t take = len < need ? len : need;
    memcpy(c->buf + c->buf_len, data, take);
    c->buf_len += take;
    off += take;
    if (c->buf_len == 64U) {
      sf_sha256_compress(c, c->buf);
      c->buf_len = 0U;
    }
  }
  while (len - off >= 64U) {
    sf_sha256_compress(c, data + off);
    off += 64U;
  }
  if (off < len) {
    c->buf_len = len - off;
    memcpy(c->buf, data + off, c->buf_len);
  }
}

static void sf_sha256_final(sf_sha256_ctx_t *c, uint8_t out[32]) {
  c->buf[c->buf_len++] = 0x80U;
  if (c->buf_len > 56U) {
    memset(c->buf + c->buf_len, 0, 64U - c->buf_len);
    sf_sha256_compress(c, c->buf);
    c->buf_len = 0U;
  }
  memset(c->buf + c->buf_len, 0, 56U - c->buf_len);
  for (int i = 0; i < 8; i++) {
    c->buf[56 + i] = (uint8_t)((c->total_bits >> (56 - i * 8)) & 0xFFULL);
  }
  sf_sha256_compress(c, c->buf);
  for (int i = 0; i < 8; i++) {
    out[i * 4]     = (uint8_t)((c->state[i] >> 24) & 0xFFU);
    out[i * 4 + 1] = (uint8_t)((c->state[i] >> 16) & 0xFFU);
    out[i * 4 + 2] = (uint8_t)((c->state[i] >> 8) & 0xFFU);
    out[i * 4 + 3] = (uint8_t)(c->state[i] & 0xFFU);
  }
}

/* Open the worker executable ONCE (`O_RDONLY | O_CLOEXEC`) and stream-hash its
 * exact inode bytes via EINTR-safe pread(), keeping the FD open for FD-pinned
 * spawn (`sf_spawn_and_handshake_worker_fd`) with zero path TOCTOU. */
static sf_status_t sf_open_and_hash_worker_fd(
    const char *path, int *out_fd, uint8_t out32[32]) {
  if (!path || path[0] != '/' || !out_fd || !out32) return SF_ERR_BAD_ARG;
  *out_fd = -1;
  int fd;
  do {
    fd = open(path, O_RDONLY | O_CLOEXEC);
  } while (fd < 0 && errno == EINTR);
  if (fd < 0) return SF_ERR_SPAWN_FAILED;

  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size <= 0 ||
      (st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) {
    close(fd);
    return SF_ERR_SPAWN_FAILED;
  }

  sf_sha256_ctx_t c;
  sf_sha256_init(&c);
  uint8_t buf[16384];
  off_t off = 0;
  size_t total = 0U;
  for (;;) {
    ssize_t n = pread(fd, buf, sizeof(buf), off);
    if (n > 0) {
      sf_sha256_update(&c, buf, (size_t)n);
      off += (off_t)n;
      total += (size_t)n;
      continue;
    }
    if (n == 0) break;
    if (errno == EINTR) continue;
    close(fd);
    return SF_ERR_SPAWN_FAILED;
  }
  if (total == 0U) {
    close(fd);
    return SF_ERR_SPAWN_FAILED;
  }
  sf_sha256_final(&c, out32);
  *out_fd = fd;
  return SF_OK;
}

/* ========================================================================= */
/* Little-Endian Framing, Monotonic Time, and Constant-Time Equality         */
/* ========================================================================= */

static void sf_put_u16_le(uint8_t *dst, uint16_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
}

static void sf_put_u32_le(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
  dst[2] = (uint8_t)((v >> 16) & 0xFFU);
  dst[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void sf_put_u64_le(uint8_t *dst, uint64_t v) {
  for (int i = 0; i < 8; i++) {
    dst[i] = (uint8_t)((v >> (i * 8)) & 0xFFULL);
  }
}

static uint16_t sf_get_u16_le(const uint8_t *src) {
  return (uint16_t)((uint16_t)src[0] | ((uint16_t)src[1] << 8));
}

static uint32_t sf_get_u32_le(const uint8_t *src) {
  return (uint32_t)src[0] |
         ((uint32_t)src[1] << 8) |
         ((uint32_t)src[2] << 16) |
         ((uint32_t)src[3] << 24);
}

static uint64_t sf_get_u64_le(const uint8_t *src) {
  uint64_t acc = 0ULL;
  for (int i = 0; i < 8; i++) {
    acc |= ((uint64_t)src[i]) << (i * 8);
  }
  return acc;
}

static int sf_ct_eq32(const uint8_t a[32], const uint8_t b[32]) {
  uint8_t diff = 0U;
  for (int i = 0; i < 32; i++) {
    diff |= (uint8_t)(a[i] ^ b[i]);
  }
  return diff == 0U;
}

static int sf_is_zero32(const uint8_t a[32]) {
  uint8_t acc = 0U;
  for (int i = 0; i < 32; i++) {
    acc |= a[i];
  }
  return acc == 0U;
}

static int64_t sf_monotonic_ms(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
  return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000);
}

static int sf_valid_bytes_view(sf_bytes_view_t v) {
  return (v.len == 0U) || (v.data != NULL);
}

static uint32_t sf_profile_to_op(sf_profile_t p) {
  switch (p) {
    case SF_PROFILE_SECP256K1_CIP49:       return SFMT_OP_ECDSA_SECP256K1_CIP49;
    case SF_PROFILE_SECP256K1_BITCOIN_DER: return SFMT_OP_ECDSA_SECP256K1_DER;
    case SF_PROFILE_P256_DER:              return SFMT_OP_ECDSA_P256_DER;
    default:                               return 0U;
  }
}

static int sf_verdict_code_to_outcome(uint32_t code, sf_verify_outcome_t *out) {
  if (code == SFMT_VERDICT_OK) {
    *out = SF_VERIFY_VALID;
    return 0;
  }
  if (code == SFMT_VERDICT_INVALID_SIG) {
    *out = SF_VERIFY_INVALID_SIGNATURE;
    return 0;
  }
  if (code == SFMT_VERDICT_MALFORMED_CRYPTO || code == SFMT_VERDICT_INVALID_ITEM) {
    *out = SF_VERIFY_MALFORMED_INPUT;
    return 0;
  }
  return -1;
}

/* ========================================================================= */
/* Process Management & Nonblocking SFMT v1 Wire I/O                         */
/* ========================================================================= */

typedef struct {
  int fd;
  pid_t pid;
  int pidfd;
  uint32_t worker_id;
  uint8_t build_digest[32];
  uint8_t table_digest[32];
} sf_worker_t;

static int sf_open_pidfd(pid_t child) {
#if defined(__linux__) && defined(SYS_pidfd_open) && defined(SYS_pidfd_send_signal)
  if (child <= 0) return -1;
  int pfd = (int)syscall(SYS_pidfd_open, child, 0U);
  if (pfd >= 0) {
    int flags = fcntl(pfd, F_GETFD);
    if (flags >= 0 && (flags & FD_CLOEXEC) == 0) {
      (void)fcntl(pfd, F_SETFD, flags | FD_CLOEXEC);
    }
  }
  return pfd;
#else
  (void)child;
  return -1;
#endif
}

static void sf_worker_close_pidfd(sf_worker_t *w) {
  if (w && w->pidfd >= 0) {
    close(w->pidfd);
    w->pidfd = -1;
  }
}

static void sf_worker_send_signal(const sf_worker_t *w, int sig) {
  if (!w || w->pid <= 0) return;
#if defined(__linux__) && defined(SYS_pidfd_open) && defined(SYS_pidfd_send_signal)
  if (w->pidfd >= 0) {
    (void)syscall(SYS_pidfd_send_signal, w->pidfd, sig, NULL, 0U);
    return;
  }
#endif
  (void)kill(w->pid, sig);
}

/* Context-owned persistent supervisor thread so Linux PR_SET_PDEATHSIG binds
 * spawned workers to the context's lifetime rather than the calling thread. */
typedef struct sf_supervisor {
  pthread_mutex_t req_mu;
  pthread_mutex_t mu;
  pthread_cond_t job_cv;
  pthread_cond_t done_cv;
  pthread_t thread;
  int stop;
  int has_job;
  const char *spawn_path;
  const posix_spawn_file_actions_t *spawn_fa;
  const posix_spawnattr_t *spawn_attr;
  char *const *spawn_argv;
  char *const *spawn_envp;
  int result_rc;
  pid_t result_pid;
  int result_pidfd;
} sf_supervisor_t;

static void *sf_supervisor_thread_main(void *arg) {
  sf_supervisor_t *sup = (sf_supervisor_t *)arg;
  (void)sf_cancel_disable();
  pthread_mutex_lock(&sup->mu);
  for (;;) {
    while (!sup->has_job && !sup->stop) {
      pthread_cond_wait(&sup->job_cv, &sup->mu);
    }
    if (sup->stop && !sup->has_job) {
      break;
    }
    pid_t child = -1;
    int rc = posix_spawn(
        &child, sup->spawn_path, sup->spawn_fa, sup->spawn_attr,
        sup->spawn_argv, sup->spawn_envp);
    int pfd = (rc == 0 && child > 0) ? sf_open_pidfd(child) : -1;
    sup->result_rc = rc;
    sup->result_pid = (rc == 0) ? child : -1;
    sup->result_pidfd = pfd;
    sup->has_job = 0;
    pthread_cond_signal(&sup->done_cv);
  }
  pthread_mutex_unlock(&sup->mu);
  return NULL;
}

static sf_supervisor_t *sf_supervisor_create(void) {
  sf_supervisor_t *sup = (sf_supervisor_t *)calloc(1U, sizeof(*sup));
  if (!sup) return NULL;
  sup->result_pid = -1;
  sup->result_pidfd = -1;
  if (pthread_mutex_init(&sup->req_mu, NULL) != 0) {
    free(sup);
    return NULL;
  }
  if (pthread_mutex_init(&sup->mu, NULL) != 0) {
    pthread_mutex_destroy(&sup->req_mu);
    free(sup);
    return NULL;
  }
  if (pthread_cond_init(&sup->job_cv, NULL) != 0) {
    pthread_mutex_destroy(&sup->mu);
    pthread_mutex_destroy(&sup->req_mu);
    free(sup);
    return NULL;
  }
  if (pthread_cond_init(&sup->done_cv, NULL) != 0) {
    pthread_cond_destroy(&sup->job_cv);
    pthread_mutex_destroy(&sup->mu);
    pthread_mutex_destroy(&sup->req_mu);
    free(sup);
    return NULL;
  }
  if (pthread_create(&sup->thread, NULL, sf_supervisor_thread_main, sup) != 0) {
    pthread_cond_destroy(&sup->done_cv);
    pthread_cond_destroy(&sup->job_cv);
    pthread_mutex_destroy(&sup->mu);
    pthread_mutex_destroy(&sup->req_mu);
    free(sup);
    return NULL;
  }
  return sup;
}

static void sf_supervisor_destroy(sf_supervisor_t *sup) {
  if (!sup) return;
  pthread_mutex_lock(&sup->mu);
  sup->stop = 1;
  pthread_cond_signal(&sup->job_cv);
  pthread_mutex_unlock(&sup->mu);
  (void)pthread_join(sup->thread, NULL);
  pthread_cond_destroy(&sup->done_cv);
  pthread_cond_destroy(&sup->job_cv);
  pthread_mutex_destroy(&sup->mu);
  pthread_mutex_destroy(&sup->req_mu);
  free(sup);
}

static int sf_supervisor_posix_spawn(
    sf_supervisor_t *sup,
    const char *path,
    const posix_spawn_file_actions_t *fa,
    const posix_spawnattr_t *attr,
    char *const argv[],
    char *const envp[],
    pid_t *out_pid,
    int *out_pidfd) {
  *out_pid = -1;
  *out_pidfd = -1;
  if (!sup) {
    pid_t child = -1;
    int rc = posix_spawn(&child, path, fa, attr, argv, envp);
    if (rc == 0 && child > 0) {
      *out_pid = child;
      *out_pidfd = sf_open_pidfd(child);
    }
    return rc;
  }
  pthread_mutex_lock(&sup->req_mu);
  pthread_mutex_lock(&sup->mu);
  if (sup->stop) {
    pthread_mutex_unlock(&sup->mu);
    pthread_mutex_unlock(&sup->req_mu);
    return ESHUTDOWN;
  }
  sup->spawn_path = path;
  sup->spawn_fa = fa;
  sup->spawn_attr = attr;
  sup->spawn_argv = argv;
  sup->spawn_envp = envp;
  sup->result_rc = -1;
  sup->result_pid = -1;
  sup->result_pidfd = -1;
  sup->has_job = 1;
  pthread_cond_signal(&sup->job_cv);
  while (sup->has_job) {
    pthread_cond_wait(&sup->done_cv, &sup->mu);
  }
  int rc = sup->result_rc;
  *out_pid = sup->result_pid;
  *out_pidfd = sup->result_pidfd;
  pthread_mutex_unlock(&sup->mu);
  pthread_mutex_unlock(&sup->req_mu);
  return rc;
}

typedef struct {
  uint16_t version;
  uint16_t msg_type;
  uint64_t epoch;
  uint32_t op_kind;
  uint32_t start_slot;
  uint32_t item_count;
  uint32_t payload_len;
} sf_sfmt_hdr_t;

static void sf_encode_hdr(
    uint8_t dst[SFMT_HEADER_BYTES],
    uint16_t msg_type,
    uint64_t epoch,
    uint32_t op_kind,
    uint32_t start_slot,
    uint32_t item_count,
    uint32_t payload_len) {
  sf_put_u32_le(dst + 0, SFMT_MAGIC_U32);
  sf_put_u16_le(dst + 4, SFMT_VERSION_U16);
  sf_put_u16_le(dst + 6, msg_type);
  sf_put_u64_le(dst + 8, epoch);
  sf_put_u32_le(dst + 16, op_kind);
  sf_put_u32_le(dst + 20, start_slot);
  sf_put_u32_le(dst + 24, item_count);
  sf_put_u32_le(dst + 28, payload_len);
}

static int sf_decode_hdr(
    const uint8_t raw[SFMT_HEADER_BYTES],
    uint32_t max_frame_bytes,
    sf_sfmt_hdr_t *out) {
  uint32_t magic = sf_get_u32_le(raw + 0);
  uint16_t version = sf_get_u16_le(raw + 4);
  uint16_t msg_type = sf_get_u16_le(raw + 6);
  uint32_t plen = sf_get_u32_le(raw + 28);
  if (magic != SFMT_MAGIC_U32 || version != SFMT_VERSION_U16) return -1;
  if (msg_type < SFMT_MSG_READY || msg_type > SFMT_MSG_ERROR) return -1;
  if (plen > max_frame_bytes || plen > SF_MAX_FRAME_BYTES) return -1;
  out->version = version;
  out->msg_type = msg_type;
  out->epoch = sf_get_u64_le(raw + 8);
  out->op_kind = sf_get_u32_le(raw + 16);
  out->start_slot = sf_get_u32_le(raw + 20);
  out->item_count = sf_get_u32_le(raw + 24);
  out->payload_len = plen;
  return 0;
}

static ssize_t sf_socket_send(int fd, const uint8_t *buf, size_t len) {
#ifdef MSG_NOSIGNAL
  return send(fd, buf, len, MSG_NOSIGNAL);
#else
  return send(fd, buf, len, 0);
#endif
}

static sf_status_t sf_write_all_deadline(
    int fd, const uint8_t *buf, size_t len, int64_t abs_deadline_ms) {
  size_t off = 0U;
  while (off < len) {
    ssize_t n = sf_socket_send(fd, buf + off, len - off);
    if (n > 0) {
      off += (size_t)n;
      continue;
    }
    if (n < 0 && errno == EINTR) continue;
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      int64_t rem = abs_deadline_ms - sf_monotonic_ms();
      if (rem <= 0) return SF_ERR_DEADLINE;
      struct pollfd pfd;
      pfd.fd = fd;
      pfd.events = POLLOUT;
      pfd.revents = 0;
      int rc = poll(&pfd, 1U, rem > INT_MAX ? INT_MAX : (int)rem);
      if (rc < 0) {
        if (errno == EINTR) continue;
        return SF_ERR_WORKER_FAULT;
      }
      if (rc == 0) return SF_ERR_DEADLINE;
      if (pfd.revents & (POLLERR | POLLHUP | POLLNVAL)) return SF_ERR_WORKER_FAULT;
      continue;
    }
    return SF_ERR_WORKER_FAULT;
  }
  return SF_OK;
}

static sf_status_t sf_read_exact_deadline(
    int fd, uint8_t *buf, size_t len, int64_t abs_deadline_ms) {
  size_t off = 0U;
  while (off < len) {
    ssize_t n = read(fd, buf + off, len - off);
    if (n > 0) {
      off += (size_t)n;
      continue;
    }
    if (n == 0) return SF_ERR_WORKER_FAULT; /* EOF */
    if (errno == EINTR) continue;
    if (errno == EAGAIN || errno == EWOULDBLOCK) {
      int64_t rem = abs_deadline_ms - sf_monotonic_ms();
      if (rem <= 0) return SF_ERR_DEADLINE;
      struct pollfd pfd;
      pfd.fd = fd;
      pfd.events = POLLIN;
      pfd.revents = 0;
      int rc = poll(&pfd, 1U, rem > INT_MAX ? INT_MAX : (int)rem);
      if (rc < 0) {
        if (errno == EINTR) continue;
        return SF_ERR_WORKER_FAULT;
      }
      if (rc == 0) return SF_ERR_DEADLINE;
      if (pfd.revents & POLLIN) continue;
      if (pfd.revents & (POLLERR | POLLHUP | POLLNVAL)) return SF_ERR_WORKER_FAULT;
      continue;
    }
    return SF_ERR_WORKER_FAULT;
  }
  return SF_OK;
}

static int sf_reap_one_nonblock(
    sf_worker_t *w, int *done_flag, uint32_t *remaining, int *reap_err) {
  if (*done_flag) return 1;
  for (;;) {
    int wstatus = 0;
    pid_t r = waitpid(w->pid, &wstatus, WNOHANG);
    if (r == w->pid) {
      *done_flag = 1;
      w->pid = -1;
      sf_worker_close_pidfd(w);
      (*remaining)--;
      return 1;
    }
    if (r == 0) {
      return 0; /* Confirmed still running; safe to signal. */
    }
    if (errno == EINTR) continue;
    if (errno == ECHILD) {
      /* Already reaped / stolen child: clear PID & pidfd so subsequent
       * signals can never target a reused PID. */
      *done_flag = 1;
      w->pid = -1;
      sf_worker_close_pidfd(w);
      (*remaining)--;
      *reap_err = -1;
      return 1;
    }
    /* Unexpected waitpid error (e.g. EINVAL): leave PID & pidfd intact for retry reap. */
    return -1;
  }
}

static void sf_reap_nonblock_pass(
    sf_worker_t *workers, int *done, uint32_t count,
    uint32_t *remaining, int *reap_err) {
  for (uint32_t i = 0U; i < count; i++) {
    if (!done[i]) {
      (void)sf_reap_one_nonblock(&workers[i], &done[i], remaining, reap_err);
    }
  }
}

static int sf_kill_and_reap_workers(
    sf_worker_t *workers, uint32_t count, pid_t pgid, int graceful_shutdown) {
  int done[SF_MAX_WORKERS];
  uint32_t remaining = 0U;
  uint8_t shut_hdr[SFMT_HEADER_BYTES];
  int reap_err = 0;
  (void)pgid;

  if (count == 0U) return 0;
  if (count > SF_MAX_WORKERS) count = SF_MAX_WORKERS;

  sf_encode_hdr(shut_hdr, SFMT_MSG_SHUTDOWN, 0ULL, 0U, 0U, 0U, 0U);
  for (uint32_t i = 0U; i < count; i++) {
    if (workers[i].fd >= 0) {
      if (graceful_shutdown) {
        ssize_t n;
        do {
          n = sf_socket_send(workers[i].fd, shut_hdr, SFMT_HEADER_BYTES);
        } while (n < 0 && errno == EINTR);
      }
      close(workers[i].fd);
      workers[i].fd = -1;
    }
    done[i] = (workers[i].pid <= 0);
    if (done[i]) {
      sf_worker_close_pidfd(&workers[i]);
    } else {
      remaining++;
    }
  }
  if (remaining == 0U) return 0;

  /* Reap already-exited workers before delivering any signal. */
  sf_reap_nonblock_pass(workers, done, count, &remaining, &reap_err);
  if (remaining == 0U) return reap_err;

  if (!graceful_shutdown) {
    for (uint32_t i = 0U; i < count; i++) {
      if (done[i]) continue;
      /* ALWAYS check waitpid(WNOHANG) immediately before signaling; skip if reaped/ECHILD. */
      int rr = sf_reap_one_nonblock(&workers[i], &done[i], &remaining, &reap_err);
      if (rr == 0 || (rr < 0 && workers[i].pidfd >= 0)) {
        sf_worker_send_signal(&workers[i], SIGTERM);
      }
    }
  }

  int64_t grace_end = sf_monotonic_ms() + SF_SHUTDOWN_GRACE_MS;
  while (remaining > 0U) {
    sf_reap_nonblock_pass(workers, done, count, &remaining, &reap_err);
    if (remaining == 0U || sf_monotonic_ms() >= grace_end) break;
    struct timespec sl;
    sl.tv_sec = 0;
    sl.tv_nsec = 1000000L;
    (void)nanosleep(&sl, NULL);
  }

  if (remaining > 0U) {
    for (uint32_t i = 0U; i < count; i++) {
      if (done[i]) continue;
      /* ALWAYS check waitpid(WNOHANG) immediately before SIGKILL; skip if reaped/ECHILD. */
      int rr = sf_reap_one_nonblock(&workers[i], &done[i], &remaining, &reap_err);
      if (rr == 0 || (rr < 0 && workers[i].pidfd >= 0)) {
        sf_worker_send_signal(&workers[i], SIGKILL);
      }
    }
    for (uint32_t i = 0U; i < count; i++) {
      if (done[i]) continue;
      for (;;) {
        int wstatus = 0;
        pid_t w = waitpid(workers[i].pid, &wstatus, 0);
        if (w == workers[i].pid) {
          done[i] = 1;
          workers[i].pid = -1;
          sf_worker_close_pidfd(&workers[i]);
          break;
        }
        if (w < 0 && errno == EINTR) continue;
        if (w < 0 && errno == ECHILD) {
          done[i] = 1;
          workers[i].pid = -1;
          sf_worker_close_pidfd(&workers[i]);
          reap_err = -1;
          break;
        }
        reap_err = -1;
        break;
      }
    }
  }
  return reap_err;
}

static sf_status_t sf_spawn_and_handshake_worker_fd(
    sf_supervisor_t *sup,
    int exec_fd,
    const char *worker_bin,
    uint32_t worker_id,
    pid_t pgid_hint,
    const uint8_t expected_build_digest[32],
    const uint8_t expected_table_digest[32],
    uint32_t max_frame_bytes,
    uint32_t deadline_ms,
    sf_worker_t *out_worker) {
  struct stat st;
  struct sigaction chld_act;
  int sv[2] = {-1, -1};
  int dup_exec = -1;
  posix_spawn_file_actions_t fa;
  posix_spawnattr_t attr;
  sigset_t empty_mask, def_sigs;
  int fa_init = 0, attr_init = 0;
  char path_copy[SF_MAX_PATH_LEN];
  char fd_buf[16], wid_buf[32], ppid_buf[32];
  char *argv[9];
  char *envp[2];
  pid_t child = -1;
  int child_pidfd = -1;
  sf_status_t status = SF_ERR_SPAWN_FAILED;

  memset(out_worker, 0, sizeof(*out_worker));
  out_worker->fd = -1;
  out_worker->pid = -1;
  out_worker->pidfd = -1;
  out_worker->worker_id = worker_id;

  if (exec_fd < 0 || !worker_bin) {
    return SF_ERR_BAD_ARG;
  }
  /* Audit 09 F7: Refuse spawn if host ignores SIGCHLD or sets SA_NOCLDWAIT
   * (prevents kernel auto-reap / ECHILD / PID reuse hazard matching sfmt_pool.c). */
  if (sigaction(SIGCHLD, NULL, &chld_act) == 0 &&
      (chld_act.sa_handler == SIG_IGN || (chld_act.sa_flags & SA_NOCLDWAIT))) {
    return SF_ERR_SPAWN_FAILED;
  }

  size_t plen = strlen(worker_bin);
  if (plen <= 1U || plen >= SF_MAX_PATH_LEN || worker_bin[0] != '/') {
    return SF_ERR_BAD_ARG;
  }
  memcpy(path_copy, worker_bin, plen + 1U);

  if (fstat(exec_fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size <= 0 ||
      (st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) {
    return SF_ERR_SPAWN_FAILED;
  }
  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, sv) != 0) {
    return SF_ERR_SPAWN_FAILED;
  }
#ifdef __linux__
  const int min_stage_fd = SFMT_EXEC_STAGE_FD + 1;
#else
  const int min_stage_fd = SFMT_WORKER_FD + 1;
#endif
  if (sv[1] < min_stage_fd) {
    int moved = fcntl(sv[1], F_DUPFD_CLOEXEC, min_stage_fd);
    if (moved < 0) {
      close(sv[0]);
      close(sv[1]);
      return SF_ERR_SPAWN_FAILED;
    }
    close(sv[1]);
    sv[1] = moved;
  }
#ifdef __linux__
  int use_exec_fd = exec_fd;
  if (use_exec_fd < min_stage_fd) {
    dup_exec = fcntl(exec_fd, F_DUPFD_CLOEXEC, min_stage_fd);
    if (dup_exec < 0) {
      goto spawn_fail;
    }
    use_exec_fd = dup_exec;
  }
  char proc_src[64], proc_stage[64];
  snprintf(proc_src, sizeof(proc_src), "/proc/self/fd/%d", use_exec_fd);
  snprintf(proc_stage, sizeof(proc_stage), "/proc/self/fd/%d", SFMT_EXEC_STAGE_FD);
#endif

  if (posix_spawn_file_actions_init(&fa) != 0) goto spawn_fail;
  fa_init = 1;
  if (posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0) != 0 ||
      posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0) != 0 ||
      posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0) != 0 ||
      posix_spawn_file_actions_adddup2(&fa, sv[1], SFMT_WORKER_FD) != 0 ||
#ifdef __linux__
      /* Finding #20: Stage the verified executable inode onto FD 4 with O_CLOEXEC,
       * close every inherited FD >= 5, and execute `/proc/self/fd/4` — eliminating
       * hash/exec path TOCTOU with zero leaked FDs. */
      posix_spawn_file_actions_addopen(&fa, SFMT_EXEC_STAGE_FD, proc_src, O_RDONLY | O_CLOEXEC, 0) != 0 ||
      posix_spawn_file_actions_addclosefrom_np(&fa, SFMT_EXEC_STAGE_FD + 1) != 0
#else
      posix_spawn_file_actions_addclosefrom_np(&fa, SFMT_WORKER_FD + 1) != 0
#endif
  ) {
    goto spawn_fail;
  }
  if (posix_spawnattr_init(&attr) != 0) goto spawn_fail;
  attr_init = 1;
  /* Audit 09 F7: Clear inherited signal mask and reset SIGTERM/SIGINT/SIGPIPE/SIGCHLD
   * to SIG_DFL in the spawned worker (matching libs/silverfire_mt/csrc/sfmt_pool.c). */
  sigemptyset(&empty_mask);
  sigemptyset(&def_sigs);
  sigaddset(&def_sigs, SIGTERM);
  sigaddset(&def_sigs, SIGINT);
  sigaddset(&def_sigs, SIGPIPE);
  sigaddset(&def_sigs, SIGCHLD);
  if (posix_spawnattr_setflags(
          &attr, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF) != 0 ||
      posix_spawnattr_setpgroup(&attr, pgid_hint > 0 ? pgid_hint : 0) != 0 ||
      posix_spawnattr_setsigmask(&attr, &empty_mask) != 0 ||
      posix_spawnattr_setsigdefault(&attr, &def_sigs) != 0) {
    goto spawn_fail;
  }

  snprintf(fd_buf, sizeof(fd_buf), "%d", SFMT_WORKER_FD);
  snprintf(wid_buf, sizeof(wid_buf), "%u", worker_id);
  snprintf(ppid_buf, sizeof(ppid_buf), "%d", (int)getpid());
  argv[0] = path_copy;
  argv[1] = "--sfmt-fd";
  argv[2] = fd_buf;
  argv[3] = "--worker-id";
  argv[4] = wid_buf;
  argv[5] = "--ppid";
  argv[6] = ppid_buf;
  /* The core-only worker cannot attest the ECDSA tables. */
  argv[7] = "--crypto-ready";
  argv[8] = NULL;
  envp[0] = "LC_ALL=C";
  envp[1] = NULL;

#ifdef __linux__
  if (sf_supervisor_posix_spawn(
          sup, proc_stage, &fa, &attr, argv, envp, &child, &child_pidfd) != 0) {
    goto spawn_fail;
  }
#else
  if (sf_supervisor_posix_spawn(
          sup, path_copy, &fa, &attr, argv, envp, &child, &child_pidfd) != 0) {
    goto spawn_fail;
  }
#endif

  posix_spawnattr_destroy(&attr);
  posix_spawn_file_actions_destroy(&fa);
  if (dup_exec >= 0) {
    close(dup_exec);
    dup_exec = -1;
  }
  close(sv[1]);
  sv[1] = -1;

  out_worker->fd = sv[0];
  out_worker->pid = child;
  out_worker->pidfd = child_pidfd;
  sv[0] = -1;
  child_pidfd = -1;

  /* Read and verify 32B READY header + 72B READY payload. */
  int64_t abs_deadline = sf_monotonic_ms() + (int64_t)(deadline_ms > 0U ? deadline_ms : SF_DEFAULT_DEADLINE_MS);
  uint8_t hdr_raw[SFMT_HEADER_BYTES];
  uint8_t ready_raw[SFMT_READY_PAYLOAD_LEN];
  sf_sfmt_hdr_t hdr;

  status = sf_read_exact_deadline(out_worker->fd, hdr_raw, SFMT_HEADER_BYTES, abs_deadline);
  if (status != SF_OK) {
    int reap_err = sf_kill_and_reap_workers(out_worker, 1U, pgid_hint > 0 ? pgid_hint : child, 0);
    if (reap_err != 0) return SF_ERR_WORKER_FAULT;
    return status == SF_ERR_DEADLINE ? SF_ERR_DEADLINE : SF_ERR_HANDSHAKE_MISMATCH;
  }
  if (sf_decode_hdr(hdr_raw, max_frame_bytes, &hdr) != 0 ||
      hdr.msg_type != SFMT_MSG_READY ||
      hdr.payload_len != SFMT_READY_PAYLOAD_LEN) {
    int reap_err = sf_kill_and_reap_workers(out_worker, 1U, pgid_hint > 0 ? pgid_hint : child, 0);
    return reap_err == 0 ? SF_ERR_HANDSHAKE_MISMATCH : SF_ERR_WORKER_FAULT;
  }
  status = sf_read_exact_deadline(out_worker->fd, ready_raw, SFMT_READY_PAYLOAD_LEN, abs_deadline);
  if (status != SF_OK) {
    int reap_err = sf_kill_and_reap_workers(out_worker, 1U, pgid_hint > 0 ? pgid_hint : child, 0);
    if (reap_err != 0) return SF_ERR_WORKER_FAULT;
    return status == SF_ERR_DEADLINE ? SF_ERR_DEADLINE : SF_ERR_HANDSHAKE_MISMATCH;
  }

  uint32_t r_wid = sf_get_u32_le(ready_raw + 0);
  uint32_t r_pid = sf_get_u32_le(ready_raw + 4);
  if (r_wid != worker_id || r_pid != (uint32_t)child) {
    int reap_err = sf_kill_and_reap_workers(out_worker, 1U, pgid_hint > 0 ? pgid_hint : child, 0);
    return reap_err == 0 ? SF_ERR_HANDSHAKE_MISMATCH : SF_ERR_WORKER_FAULT;
  }
  memcpy(out_worker->build_digest, ready_raw + 8, 32U);
  memcpy(out_worker->table_digest, ready_raw + 40, 32U);

  if (!sf_ct_eq32(out_worker->build_digest, expected_build_digest) ||
      !sf_ct_eq32(out_worker->table_digest, expected_table_digest)) {
    int reap_err = sf_kill_and_reap_workers(out_worker, 1U, pgid_hint > 0 ? pgid_hint : child, 0);
    return reap_err == 0 ? SF_ERR_HANDSHAKE_MISMATCH : SF_ERR_WORKER_FAULT;
  }
  return SF_OK;

spawn_fail:
  if (attr_init) posix_spawnattr_destroy(&attr);
  if (fa_init) posix_spawn_file_actions_destroy(&fa);
  if (child_pidfd >= 0) close(child_pidfd);
  if (dup_exec >= 0) close(dup_exec);
  if (sv[0] >= 0) close(sv[0]);
  if (sv[1] >= 0) close(sv[1]);
  return SF_ERR_SPAWN_FAILED;
}

/* ========================================================================= */
/* Handle Tables & Process-Wide One-Time Initialization                      */
/* ========================================================================= */

struct sf_context {
  pthread_mutex_t state_mu;
  pthread_cond_t drain_cv;
  pthread_mutex_t io_mu;
  _Atomic pid_t owner_pid;
  uint32_t state;
  uint32_t in_flight;
  uint32_t open_pools;
  uint64_t generation;
  uint64_t next_epoch;
  uint32_t default_deadline_ms;
  uint32_t max_frame_bytes;
  char worker_bin[SF_MAX_PATH_LEN];
  uint8_t expected_build_digest[32];
  uint8_t expected_table_digest[32];
  sf_supervisor_t *supervisor;
  sf_worker_t worker;
  int worker_faulted;
};

struct sf_mt_pool {
  pthread_mutex_t state_mu;
  pthread_cond_t drain_cv;
  pthread_mutex_t batch_mu;
  _Atomic pid_t owner_pid;
  uint32_t state;
  uint32_t in_flight;
  uint64_t generation;
  uint64_t next_epoch;
  sf_context_t *parent_ctx;
  uint64_t parent_gen;
  uint32_t workers_count;
  uint32_t chunk_size;
  uint32_t deadline_ms;
  uint32_t max_frame_bytes;
  char worker_bin[SF_MAX_PATH_LEN];
  uint8_t expected_build_digest[32];
  uint8_t expected_table_digest[32];
  pid_t pgid;
  sf_worker_t workers[SF_MAX_WORKERS];
  int workers_alive;
  int cancel_pipe[2];
  int active_batch_running;
  uint64_t active_batch_id;
  int cancel_requested;
};

struct sf_signer {
  uint32_t reserved;
};

static pthread_once_t g_sf_once = PTHREAD_ONCE_INIT;
static pthread_mutex_t g_table_mu = PTHREAD_MUTEX_INITIALIZER;
static sf_context_t g_ctx_slots[SF_HANDLE_SLOTS];
static sf_mt_pool_t g_pool_slots[SF_HANDLE_SLOTS];
static uint64_t g_next_gen = 1ULL;
static uint8_t g_builtin_table_digest[32];

#define SF_HANDLE_TAG_MAGIC 0x5346U
#define SF_HANDLE_KIND_CTX  1U
#define SF_HANDLE_KIND_POOL 2U
#define SF_HANDLE_MAX_GEN   0xFFFFFFFFFFULL

_Static_assert(sizeof(uintptr_t) >= 8, "64-bit pointer width required for tagged handles");
_Static_assert(SF_HANDLE_SLOTS == 64U, "handle slot index fits in 6 bits");

static void sf_atfork_prepare(void) {
  pthread_mutex_lock(&g_table_mu);
}

static void sf_atfork_parent(void) {
  pthread_mutex_unlock(&g_table_mu);
}

static void sf_atfork_child(void) {
  pthread_mutex_unlock(&g_table_mu);
}

static void sf_global_init(void) {
  /* Canonical KAT-verified warmed public-table digest matching
   * libs/silverfire_mt_crypto/adapter.mbt::verify_crypto_public_tables_and_digest()
   * (aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974). */
  static const uint8_t table_prefix[] =
      "silverfire_mt:public-tables:v3:k1+p256-kat-verified:";
  static const uint8_t k1_pub[33] = {
      0x02U, 0x79U, 0xbeU, 0x66U, 0x7eU, 0xf9U, 0xdcU, 0xbbU,
      0xacU, 0x55U, 0xa0U, 0x62U, 0x95U, 0xceU, 0x87U, 0x0bU,
      0x07U, 0x02U, 0x9bU, 0xfcU, 0xdbU, 0x2dU, 0xceU, 0x28U,
      0xd9U, 0x59U, 0xf2U, 0x81U, 0x5bU, 0x16U, 0xf8U, 0x17U,
      0x98U
  };
  static const uint8_t p256_pub[33] = {
      0x03U, 0x60U, 0xfeU, 0xd4U, 0xbaU, 0x25U, 0x5aU, 0x9dU,
      0x31U, 0xc9U, 0x61U, 0xebU, 0x74U, 0xc6U, 0x35U, 0x6dU,
      0x68U, 0xc0U, 0x49U, 0xb8U, 0x92U, 0x3bU, 0x61U, 0xfaU,
      0x6cU, 0xe6U, 0x69U, 0x62U, 0x2eU, 0x60U, 0xf2U, 0x9fU,
      0xb6U
  };
  static const uint8_t kat_verdicts[6] = { 1U, 1U, 1U, 0U, 0U, 0U };
  sf_sha256_ctx_t tc;
  sf_sha256_init(&tc);
  sf_sha256_update(&tc, table_prefix, sizeof(table_prefix) - 1U);
  sf_sha256_update(&tc, k1_pub, sizeof(k1_pub));
  sf_sha256_update(&tc, p256_pub, sizeof(p256_pub));
  sf_sha256_update(&tc, kat_verdicts, sizeof(kat_verdicts));
  sf_sha256_final(&tc, g_builtin_table_digest);

  for (uint32_t i = 0U; i < SF_HANDLE_SLOTS; i++) {
    memset(&g_ctx_slots[i], 0, sizeof(g_ctx_slots[i]));
    pthread_mutex_init(&g_ctx_slots[i].state_mu, NULL);
    pthread_cond_init(&g_ctx_slots[i].drain_cv, NULL);
    pthread_mutex_init(&g_ctx_slots[i].io_mu, NULL);
    atomic_init(&g_ctx_slots[i].owner_pid, (pid_t)0);
    g_ctx_slots[i].state = SF_H_UNUSED;
    g_ctx_slots[i].worker.fd = -1;
    g_ctx_slots[i].worker.pid = -1;
    g_ctx_slots[i].worker.pidfd = -1;

    memset(&g_pool_slots[i], 0, sizeof(g_pool_slots[i]));
    pthread_mutex_init(&g_pool_slots[i].state_mu, NULL);
    pthread_cond_init(&g_pool_slots[i].drain_cv, NULL);
    pthread_mutex_init(&g_pool_slots[i].batch_mu, NULL);
    atomic_init(&g_pool_slots[i].owner_pid, (pid_t)0);
    g_pool_slots[i].state = SF_H_UNUSED;
    g_pool_slots[i].cancel_pipe[0] = -1;
    g_pool_slots[i].cancel_pipe[1] = -1;
    for (uint32_t w = 0U; w < SF_MAX_WORKERS; w++) {
      g_pool_slots[i].workers[w].fd = -1;
      g_pool_slots[i].workers[w].pid = -1;
      g_pool_slots[i].workers[w].pidfd = -1;
    }
  }
  (void)pthread_atfork(sf_atfork_prepare, sf_atfork_parent, sf_atfork_child);
}

static void sf_ensure_init(void) {
  (void)pthread_once(&g_sf_once, sf_global_init);
}

static uintptr_t sf_encode_handle_token(uint32_t kind, uint32_t slot_idx, uint64_t gen) {
  return (uintptr_t)(((gen & SF_HANDLE_MAX_GEN) << 24) |
                     ((uint64_t)SF_HANDLE_TAG_MAGIC << 8) |
                     (((uint64_t)kind & 0x3ULL) << 6) |
                     ((uint64_t)slot_idx & 0x3FULL));
}

static int sf_decode_handle_token(
    const void *handle, uint32_t expected_kind, uint32_t *out_idx, uint64_t *out_gen) {
  if (!handle) return 0;
  uint64_t v = (uint64_t)(uintptr_t)handle;
  uint32_t idx = (uint32_t)(v & 0x3FULL);
  uint32_t kind = (uint32_t)((v >> 6) & 0x3ULL);
  uint32_t magic = (uint32_t)((v >> 8) & 0xFFFFULL);
  uint64_t gen = (v >> 24) & SF_HANDLE_MAX_GEN;
  if (magic != SF_HANDLE_TAG_MAGIC || kind != expected_kind ||
      idx >= SF_HANDLE_SLOTS || gen == 0ULL) {
    return 0;
  }
  *out_idx = idx;
  *out_gen = gen;
  return 1;
}

static int sf_is_valid_ctx_slot(const sf_context_t *ctx) {
  if (!ctx) return 0;
  uintptr_t base = (uintptr_t)&g_ctx_slots[0];
  uintptr_t end = (uintptr_t)&g_ctx_slots[SF_HANDLE_SLOTS];
  uintptr_t p = (uintptr_t)ctx;
  if (p < base || p >= end) return 0;
  return ((p - base) % sizeof(sf_context_t)) == 0U;
}

static sf_status_t sf_ctx_acquire(
    sf_context_t *handle, sf_context_t **out_slot, uint64_t *out_gen) {
  sf_ensure_init();
  uint32_t idx = 0U;
  uint64_t gen = 0ULL;
  if (!sf_decode_handle_token(handle, SF_HANDLE_KIND_CTX, &idx, &gen)) {
    return SF_ERR_BAD_ARG;
  }
  sf_context_t *slot = &g_ctx_slots[idx];
  /* Fork guard: reject parent-owned handles before touching any lock or socket. */
  if (sf_slot_is_forked(&slot->owner_pid)) {
    return SF_ERR_FORKED;
  }
  pthread_mutex_lock(&slot->state_mu);
  if (sf_slot_is_forked(&slot->owner_pid)) {
    pthread_mutex_unlock(&slot->state_mu);
    return SF_ERR_FORKED;
  }
  if (slot->state != SF_H_LIVE || slot->generation != gen) {
    pthread_mutex_unlock(&slot->state_mu);
    return SF_ERR_CLOSED;
  }
  slot->in_flight++;
  pthread_mutex_unlock(&slot->state_mu);
  *out_slot = slot;
  if (out_gen) *out_gen = gen;
  return SF_OK;
}

static void sf_ctx_release(sf_context_t *ctx) {
  pthread_mutex_lock(&ctx->state_mu);
  if (ctx->in_flight > 0U) ctx->in_flight--;
  if (ctx->in_flight == 0U && ctx->open_pools == 0U) {
    pthread_cond_broadcast(&ctx->drain_cv);
  }
  pthread_mutex_unlock(&ctx->state_mu);
}

static sf_status_t sf_pool_acquire(sf_mt_pool_t *handle, sf_mt_pool_t **out_slot) {
  sf_ensure_init();
  uint32_t idx = 0U;
  uint64_t gen = 0ULL;
  if (!sf_decode_handle_token(handle, SF_HANDLE_KIND_POOL, &idx, &gen)) {
    return SF_ERR_BAD_ARG;
  }
  sf_mt_pool_t *slot = &g_pool_slots[idx];
  /* Fork guard: reject parent-owned handles before touching any lock or socket. */
  if (sf_slot_is_forked(&slot->owner_pid)) {
    return SF_ERR_FORKED;
  }
  pthread_mutex_lock(&slot->state_mu);
  if (sf_slot_is_forked(&slot->owner_pid)) {
    pthread_mutex_unlock(&slot->state_mu);
    return SF_ERR_FORKED;
  }
  if (slot->state != SF_H_LIVE || slot->generation != gen) {
    pthread_mutex_unlock(&slot->state_mu);
    return SF_ERR_CLOSED;
  }
  slot->in_flight++;
  pthread_mutex_unlock(&slot->state_mu);
  *out_slot = slot;
  return SF_OK;
}

static void sf_pool_release(sf_mt_pool_t *pool) {
  pthread_mutex_lock(&pool->state_mu);
  if (pool->in_flight > 0U) pool->in_flight--;
  if (pool->in_flight == 0U) {
    pthread_cond_broadcast(&pool->drain_cv);
  }
  pthread_mutex_unlock(&pool->state_mu);
}

/* ========================================================================= */
/* Single-Item Context Worker RPC Helper                                     */
/* ========================================================================= */

static sf_status_t sf_encoded_triple_len(
    sf_bytes_view_t key,
    sf_bytes_view_t input,
    sf_bytes_view_t sig,
    uint32_t max_frame_bytes,
    size_t *out_len) {
  if (!sf_valid_bytes_view(key) || !sf_valid_bytes_view(input) || !sf_valid_bytes_view(sig)) {
    return SF_ERR_BAD_ARG;
  }
  /* Reserve 4 bytes for the per-item chunk frame length prefix (D3-10). */
  if (max_frame_bytes < 16U) {
    return SF_ERR_BAD_ARG;
  }
  size_t limit = (size_t)max_frame_bytes - 4U;
  size_t total = 12U;
  if (key.len > limit - total) return SF_ERR_BAD_ARG;
  total += key.len;
  if (input.len > limit - total) return SF_ERR_BAD_ARG;
  total += input.len;
  if (sig.len > limit - total) return SF_ERR_BAD_ARG;
  total += sig.len;
  *out_len = total;
  return SF_OK;
}

static void sf_write_encoded_triple(
    uint8_t *dst,
    sf_bytes_view_t key,
    sf_bytes_view_t input,
    sf_bytes_view_t sig) {
  size_t pos = 0U;
  sf_put_u32_le(dst + pos, (uint32_t)key.len); pos += 4U;
  if (key.len > 0U) { memcpy(dst + pos, key.data, key.len); pos += key.len; }
  sf_put_u32_le(dst + pos, (uint32_t)input.len); pos += 4U;
  if (input.len > 0U) { memcpy(dst + pos, input.data, input.len); pos += input.len; }
  sf_put_u32_le(dst + pos, (uint32_t)sig.len); pos += 4U;
  if (sig.len > 0U) { memcpy(dst + pos, sig.data, sig.len); }
}

static sf_status_t sf_encode_verify_triple_alloc(
    sf_bytes_view_t key,
    sf_bytes_view_t input,
    sf_bytes_view_t sig,
    uint32_t max_frame_bytes,
    uint8_t **out_buf,
    size_t *out_len) {
  size_t total = 0U;
  sf_status_t st = sf_encoded_triple_len(key, input, sig, max_frame_bytes, &total);
  if (st != SF_OK) return st;

  uint8_t *buf = (uint8_t *)malloc(total);
  if (!buf) return SF_ERR_WORKER_FAULT;
  sf_write_encoded_triple(buf, key, input, sig);
  *out_buf = buf;
  *out_len = total;
  return SF_OK;
}

static sf_status_t sf_ctx_run_single_item(
    sf_context_t *ctx,
    uint32_t op_kind,
    const uint8_t *item_data,
    size_t item_len,
    uint32_t *out_code,
    uint8_t **out_payload,
    size_t *out_payload_len) {
  *out_code = 0U;
  *out_payload = NULL;
  *out_payload_len = 0U;

  if (sf_slot_is_forked(&ctx->owner_pid)) {
    return SF_ERR_FORKED;
  }

  /* Overflow-free length bound (closes CR-05 / D3-01 on SIZE_MAX). */
  if (ctx->max_frame_bytes < 4U || item_len > (size_t)(ctx->max_frame_bytes - 4U)) {
    return SF_ERR_BAD_ARG;
  }

  size_t payload_len = 4U + item_len;
  size_t frame_len = SFMT_HEADER_BYTES + payload_len;
  uint8_t *req = (uint8_t *)malloc(frame_len);
  if (!req) return SF_ERR_WORKER_FAULT;

  pthread_mutex_lock(&ctx->io_mu);
  if (ctx->worker_faulted || ctx->worker.fd < 0) {
    pthread_mutex_unlock(&ctx->io_mu);
    free(req);
    return SF_ERR_WORKER_FAULT;
  }

  uint64_t epoch = ++ctx->next_epoch;
  sf_encode_hdr(req, SFMT_MSG_CHUNK_REQ, epoch, op_kind, 0U, 1U, (uint32_t)payload_len);
  sf_put_u32_le(req + SFMT_HEADER_BYTES, (uint32_t)item_len);
  if (item_len > 0U) {
    memcpy(req + SFMT_HEADER_BYTES + 4U, item_data, item_len);
  }

  int64_t abs_deadline = sf_monotonic_ms() + (int64_t)ctx->default_deadline_ms;
  sf_status_t st = sf_write_all_deadline(ctx->worker.fd, req, frame_len, abs_deadline);
  free(req);
  if (st != SF_OK) {
    ctx->worker_faulted = 1;
    int reap_err = sf_kill_and_reap_workers(&ctx->worker, 1U, ctx->worker.pid, 0);
    pthread_mutex_unlock(&ctx->io_mu);
    return reap_err == 0 ? st : SF_ERR_WORKER_FAULT;
  }

  uint8_t resp_hdr_raw[SFMT_HEADER_BYTES];
  sf_sfmt_hdr_t resp_hdr;
  st = sf_read_exact_deadline(ctx->worker.fd, resp_hdr_raw, SFMT_HEADER_BYTES, abs_deadline);
  if (st != SF_OK) {
    ctx->worker_faulted = 1;
    int reap_err = sf_kill_and_reap_workers(&ctx->worker, 1U, ctx->worker.pid, 0);
    pthread_mutex_unlock(&ctx->io_mu);
    return reap_err == 0 ? st : SF_ERR_WORKER_FAULT;
  }
  if (sf_decode_hdr(resp_hdr_raw, ctx->max_frame_bytes, &resp_hdr) != 0 ||
      resp_hdr.msg_type != SFMT_MSG_CHUNK_RESP ||
      resp_hdr.epoch != epoch ||
      resp_hdr.op_kind != op_kind ||
      resp_hdr.start_slot != 0U ||
      resp_hdr.item_count != 1U ||
      resp_hdr.payload_len < 5U) {
    ctx->worker_faulted = 1;
    (void)sf_kill_and_reap_workers(&ctx->worker, 1U, ctx->worker.pid, 0);
    pthread_mutex_unlock(&ctx->io_mu);
    return SF_ERR_WORKER_FAULT;
  }

  uint8_t *resp_body = (uint8_t *)malloc(resp_hdr.payload_len);
  if (!resp_body) {
    ctx->worker_faulted = 1;
    (void)sf_kill_and_reap_workers(&ctx->worker, 1U, ctx->worker.pid, 0);
    pthread_mutex_unlock(&ctx->io_mu);
    return SF_ERR_WORKER_FAULT;
  }
  st = sf_read_exact_deadline(ctx->worker.fd, resp_body, resp_hdr.payload_len, abs_deadline);
  if (st != SF_OK) {
    free(resp_body);
    ctx->worker_faulted = 1;
    int reap_err = sf_kill_and_reap_workers(&ctx->worker, 1U, ctx->worker.pid, 0);
    pthread_mutex_unlock(&ctx->io_mu);
    return reap_err == 0 ? st : SF_ERR_WORKER_FAULT;
  }
  pthread_mutex_unlock(&ctx->io_mu);

  uint32_t code = (uint32_t)resp_body[0];
  uint32_t dlen = sf_get_u32_le(resp_body + 1);
  if (5U + dlen != resp_hdr.payload_len) {
    free(resp_body);
    return SF_ERR_WORKER_FAULT;
  }

  uint8_t *detail = NULL;
  if (dlen > 0U) {
    detail = (uint8_t *)malloc(dlen);
    if (!detail) {
      free(resp_body);
      return SF_ERR_WORKER_FAULT;
    }
    memcpy(detail, resp_body + 5U, dlen);
  }
  free(resp_body);
  *out_code = code;
  *out_payload = detail;
  *out_payload_len = dlen;
  return SF_OK;
}

/* ========================================================================= */
/* Pool Worker Spawn & Close Helpers                                         */
/* ========================================================================= */

static sf_status_t sf_pool_spawn_workers_locked(sf_mt_pool_t *pool) {
  int exec_fd = -1;
  uint8_t parent_build[32];
  sf_status_t hash_st = sf_open_and_hash_worker_fd(pool->worker_bin, &exec_fd, parent_build);
  if (hash_st != SF_OK) {
    pool->pgid = 0;
    pool->workers_alive = 0;
    return hash_st;
  }
  /* Finding #20: Verify parent-computed SHA-256 of the opened executable FD BEFORE
   * spawning any worker, defeating both path TOCTOU and self-attestation spoofing. */
  if (!sf_ct_eq32(parent_build, pool->expected_build_digest)) {
    close(exec_fd);
    pool->pgid = 0;
    pool->workers_alive = 0;
    return SF_ERR_HANDSHAKE_MISMATCH;
  }

  sf_supervisor_t *sup = pool->parent_ctx ? pool->parent_ctx->supervisor : NULL;
  pool->pgid = 0;
  for (uint32_t i = 0U; i < pool->workers_count; i++) {
    sf_status_t st = sf_spawn_and_handshake_worker_fd(
        sup,
        exec_fd,
        pool->worker_bin,
        i,
        pool->pgid,
        pool->expected_build_digest,
        pool->expected_table_digest,
        pool->max_frame_bytes,
        pool->deadline_ms,
        &pool->workers[i]);
    if (st != SF_OK) {
      close(exec_fd);
      int reap_err = sf_kill_and_reap_workers(pool->workers, i, pool->pgid, 0);
      if (reap_err == 0) {
        pool->pgid = 0;
        pool->workers_alive = 0;
        return st;
      }
      pool->workers_alive = 1;
      return SF_ERR_WORKER_FAULT;
    }
    if (i == 0U) {
      pool->pgid = pool->workers[0].pid;
    }
  }
  close(exec_fd);
  pool->workers_alive = 1;
  return SF_OK;
}

static void sf_pool_wake_cancel_pipe(sf_mt_pool_t *pool) {
  if (pool->cancel_pipe[1] >= 0) {
    uint8_t b = 1U;
    ssize_t n;
    do {
      n = sf_socket_send(pool->cancel_pipe[1], &b, 1U);
    } while (n < 0 && errno == EINTR);
  }
}

static void sf_pool_drain_cancel_pipe(sf_mt_pool_t *pool) {
  if (pool->cancel_pipe[0] < 0) return;
  uint8_t tmp[32];
  for (;;) {
    ssize_t n = read(pool->cancel_pipe[0], tmp, sizeof(tmp));
    if (n < 0 && errno == EINTR) continue;
    if (n <= 0) break;
  }
}

static sf_status_t sf_pool_close_impl(sf_mt_pool_t *pool, uint64_t expected_gen) {
  if (sf_slot_is_forked(&pool->owner_pid)) {
    return SF_ERR_FORKED;
  }
  pthread_mutex_lock(&pool->state_mu);
  if (sf_slot_is_forked(&pool->owner_pid)) {
    pthread_mutex_unlock(&pool->state_mu);
    return SF_ERR_FORKED;
  }
  if (pool->state != SF_H_LIVE || pool->generation != expected_gen) {
    pthread_mutex_unlock(&pool->state_mu);
    return SF_ERR_CLOSED;
  }
  pool->state = SF_H_CLOSING;
  pool->cancel_requested = 1;
  sf_pool_wake_cancel_pipe(pool);
  while (pool->in_flight > 0U) {
    pthread_cond_wait(&pool->drain_cv, &pool->state_mu);
  }
  pthread_mutex_unlock(&pool->state_mu);

  int reap_err = 0;
  pthread_mutex_lock(&pool->batch_mu);
  if (pool->workers_alive) {
    reap_err = sf_kill_and_reap_workers(pool->workers, pool->workers_count, pool->pgid, 1);
    if (reap_err == 0) {
      pool->workers_alive = 0;
    }
  }
  int cp0 = pool->cancel_pipe[0];
  int cp1 = pool->cancel_pipe[1];
  pthread_mutex_unlock(&pool->batch_mu);

  if (cp0 >= 0) close(cp0);
  if (cp1 >= 0) close(cp1);

  /* Protect pool->parent_ctx / parent_gen / cancel_pipe strictly under pool->state_mu (D3-12). */
  pthread_mutex_lock(&pool->state_mu);
  pool->cancel_pipe[0] = -1;
  pool->cancel_pipe[1] = -1;
  sf_context_t *parent = pool->parent_ctx;
  uint64_t parent_gen = pool->parent_gen;
  pool->parent_ctx = NULL;
  pool->parent_gen = 0ULL;
  pool->state = SF_H_CLOSED;
  pthread_mutex_unlock(&pool->state_mu);

  if (parent && sf_is_valid_ctx_slot(parent)) {
    pthread_mutex_lock(&parent->state_mu);
    if (parent->generation == parent_gen && parent->open_pools > 0U) {
      parent->open_pools--;
      if (parent->in_flight == 0U && parent->open_pools == 0U) {
        pthread_cond_broadcast(&parent->drain_cv);
      }
    }
    pthread_mutex_unlock(&parent->state_mu);
  }
  return reap_err == 0 ? SF_OK : SF_ERR_WORKER_FAULT;
}

/* ========================================================================= */
/* Exported C11 API Functions (17 Core + Runtime Layout Probe)               */
/* ========================================================================= */

SF_API uint32_t sf_abi_version(void) {
  return SF_ABI_VERSION;
}

SF_API sf_status_t sf_abi_layout_check(const sf_abi_layout_info_t *layout) {
  if (!layout) return SF_ERR_BAD_ARG;
  if (layout->struct_size != (uint32_t)sizeof(sf_abi_layout_info_t) ||
      layout->abi_version != SF_ABI_VERSION) {
    return SF_ERR_BAD_ABI;
  }
  sf_abi_layout_info_t expected = sf_abi_layout_local();
  if (memcmp(layout, &expected, sizeof(expected)) != 0) {
    return SF_ERR_BAD_ABI;
  }
  return SF_OK;
}

static sf_status_t sf_context_open_impl(
    const sf_context_config_t *config,
    sf_context_t **out_ctx) {
  sf_ensure_init();
  if (!out_ctx) return SF_ERR_BAD_ARG;
  *out_ctx = NULL;
  if (!config) return SF_ERR_BAD_ARG;

  if (config->struct_size != (uint32_t)sizeof(sf_context_config_t)) {
    return SF_ERR_BAD_ABI;
  }
  if ((config->abi_version >> 16) != SF_ABI_MAJOR ||
      (config->abi_version & 0xFFFFU) > SF_ABI_MINOR) {
    return SF_ERR_BAD_ABI;
  }
  if (config->flags != 0U || config->reserved0 != 0U) {
    return SF_ERR_BAD_ARG;
  }
  if (!config->worker_bin_path || config->worker_bin_path[0] != '/') {
    return SF_ERR_BAD_ARG;
  }
  size_t path_len = strlen(config->worker_bin_path);
  if (path_len <= 1U || path_len >= SF_MAX_PATH_LEN) {
    return SF_ERR_BAD_ARG;
  }
  uint32_t max_frame = config->max_frame_bytes == 0U
                           ? SF_MAX_FRAME_BYTES
                           : config->max_frame_bytes;
  if (max_frame < 256U || max_frame > SF_MAX_FRAME_BYTES) {
    return SF_ERR_BAD_ARG;
  }
  uint32_t deadline_ms = config->default_deadline_ms == 0U
                             ? SF_DEFAULT_DEADLINE_MS
                             : config->default_deadline_ms;

  uint8_t exp_build[32];
  uint8_t exp_table[32];
  uint8_t parent_build[32];
  int exec_fd = -1;
  /* Finding #20: Open the pinned worker binary ONCE (`O_RDONLY | O_CLOEXEC`),
   * compute its SHA-256 directly from the opened FD, verify any configured
   * `expected_build_digest` BEFORE spawning, and execute from that exact FD! */
  sf_status_t hash_st = sf_open_and_hash_worker_fd(
      config->worker_bin_path, &exec_fd, parent_build);
  if (hash_st != SF_OK) {
    return hash_st;
  }
  if (sf_is_zero32(config->expected_build_digest)) {
    memcpy(exp_build, parent_build, 32U);
  } else {
    if (!sf_ct_eq32(parent_build, config->expected_build_digest)) {
      close(exec_fd);
      return SF_ERR_HANDSHAKE_MISMATCH;
    }
    memcpy(exp_build, config->expected_build_digest, 32U);
  }
  if (sf_is_zero32(config->expected_table_digest)) {
    memcpy(exp_table, g_builtin_table_digest, 32U);
  } else {
    memcpy(exp_table, config->expected_table_digest, 32U);
  }

  /* Start context-owned supervisor thread so Linux PR_SET_PDEATHSIG binds
   * workers to this context rather than the caller's spawning thread. */
  sf_supervisor_t *sup = sf_supervisor_create();
  if (!sup) {
    close(exec_fd);
    return SF_ERR_SPAWN_FAILED;
  }

  /* Spawn and verify the context's dedicated verify-only worker directly from exec_fd. */
  sf_worker_t worker;
  sf_status_t st = sf_spawn_and_handshake_worker_fd(
      sup, exec_fd, config->worker_bin_path, 0U, 0, exp_build, exp_table, max_frame, deadline_ms, &worker);
  close(exec_fd);
  if (st != SF_OK) {
    sf_supervisor_destroy(sup);
    return st;
  }

  /* Allocate a handle table slot (prefer UNUSED so CLOSED tombstones stay intact). */
  sf_context_t *slot = NULL;
  uint32_t slot_idx = 0U;
  uint64_t slot_gen = 0ULL;
  pid_t self_pid = getpid();
  pthread_mutex_lock(&g_table_mu);
  if (g_next_gen <= SF_HANDLE_MAX_GEN) {
    for (uint32_t pass = 0U; pass < 2U && !slot; pass++) {
      uint32_t want = (pass == 0U) ? SF_H_UNUSED : SF_H_CLOSED;
      for (uint32_t i = 0U; i < SF_HANDLE_SLOTS; i++) {
        /* Never lock or reuse a parent-owned slot inherited across fork(). */
        pid_t s_owner = atomic_load_explicit(&g_ctx_slots[i].owner_pid, memory_order_acquire);
        if (s_owner != (pid_t)0 && s_owner != self_pid) {
          continue;
        }
        pthread_mutex_lock(&g_ctx_slots[i].state_mu);
        if (g_ctx_slots[i].state == want &&
            g_ctx_slots[i].in_flight == 0U &&
            g_ctx_slots[i].open_pools == 0U &&
            g_ctx_slots[i].worker.pid <= 0) {
          slot = &g_ctx_slots[i];
          slot_idx = i;
          slot_gen = g_next_gen++;
          atomic_store_explicit(&slot->owner_pid, self_pid, memory_order_release);
          slot->state = SF_H_LIVE;
          slot->generation = slot_gen;
          slot->next_epoch = 0ULL;
          slot->in_flight = 0U;
          slot->open_pools = 0U;
          slot->default_deadline_ms = deadline_ms;
          slot->max_frame_bytes = max_frame;
          memcpy(slot->worker_bin, config->worker_bin_path, path_len + 1U);
          memcpy(slot->expected_build_digest, exp_build, 32U);
          memcpy(slot->expected_table_digest, exp_table, 32U);
          slot->supervisor = sup;
          slot->worker = worker;
          slot->worker_faulted = 0;
          pthread_mutex_unlock(&slot->state_mu);
          break;
        }
        pthread_mutex_unlock(&g_ctx_slots[i].state_mu);
      }
    }
  }
  pthread_mutex_unlock(&g_table_mu);

  if (!slot) {
    (void)sf_kill_and_reap_workers(&worker, 1U, worker.pid, 1);
    sf_supervisor_destroy(sup);
    return SF_ERR_WORKER_FAULT;
  }

  *out_ctx = (sf_context_t *)sf_encode_handle_token(SF_HANDLE_KIND_CTX, slot_idx, slot_gen);
  return SF_OK;
}

SF_API sf_status_t sf_context_open(
    const sf_context_config_t *config,
    sf_context_t **out_ctx) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_context_open_impl(config, out_ctx);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_context_close_impl(sf_context_t *ctx_handle) {
  sf_ensure_init();
  uint32_t idx = 0U;
  uint64_t my_gen = 0ULL;
  if (!sf_decode_handle_token(ctx_handle, SF_HANDLE_KIND_CTX, &idx, &my_gen)) {
    return SF_ERR_BAD_ARG;
  }
  sf_context_t *ctx = &g_ctx_slots[idx];

  /* Fork guard: never touch parent locks, sockets, supervisor, or PIDs in a child. */
  if (sf_slot_is_forked(&ctx->owner_pid)) {
    return SF_ERR_FORKED;
  }

  pthread_mutex_lock(&ctx->state_mu);
  if (sf_slot_is_forked(&ctx->owner_pid)) {
    pthread_mutex_unlock(&ctx->state_mu);
    return SF_ERR_FORKED;
  }
  if (ctx->state != SF_H_LIVE || ctx->generation != my_gen) {
    pthread_mutex_unlock(&ctx->state_mu);
    return SF_ERR_CLOSED;
  }
  ctx->state = SF_H_CLOSING;
  pthread_mutex_unlock(&ctx->state_mu);

  /* Close any child pools still attached to this context so close never deadlocks.
   * Propagate any child-pool worker reap error out of sf_context_close (MED-02). */
  sf_status_t child_err = SF_OK;
  for (uint32_t i = 0U; i < SF_HANDLE_SLOTS; i++) {
    sf_mt_pool_t *p = &g_pool_slots[i];
    if (sf_slot_is_forked(&p->owner_pid)) {
      continue;
    }
    int match = 0;
    uint64_t pgen = 0ULL;
    pthread_mutex_lock(&p->state_mu);
    if (p->state == SF_H_LIVE && p->parent_ctx == ctx && p->parent_gen == my_gen) {
      match = 1;
      pgen = p->generation;
    }
    pthread_mutex_unlock(&p->state_mu);
    if (match) {
      sf_status_t pst = sf_pool_close_impl(p, pgen);
      if (pst != SF_OK && pst != SF_ERR_CLOSED && child_err == SF_OK) {
        child_err = pst;
      }
    }
  }

  pthread_mutex_lock(&ctx->state_mu);
  while (ctx->in_flight > 0U || ctx->open_pools > 0U) {
    pthread_cond_wait(&ctx->drain_cv, &ctx->state_mu);
  }
  pthread_mutex_unlock(&ctx->state_mu);

  pthread_mutex_lock(&ctx->io_mu);
  int reap_err = sf_kill_and_reap_workers(&ctx->worker, 1U, ctx->worker.pid, 1);
  ctx->worker_faulted = 1;
  sf_supervisor_t *sup = ctx->supervisor;
  ctx->supervisor = NULL;
  pthread_mutex_unlock(&ctx->io_mu);

  sf_supervisor_destroy(sup);

  pthread_mutex_lock(&ctx->state_mu);
  ctx->state = SF_H_CLOSED;
  pthread_mutex_unlock(&ctx->state_mu);
  if (reap_err != 0) return SF_ERR_WORKER_FAULT;
  return child_err;
}

SF_API sf_status_t sf_context_close(sf_context_t *ctx_handle) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_context_close_impl(ctx_handle);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_capabilities_impl(sf_context_t *ctx_handle, uint64_t *out_bits) {
  if (!out_bits) return SF_ERR_BAD_ARG;
  *out_bits = 0ULL;
  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) return st;
  *out_bits = SF_ACTIVE_CAPS;
  sf_ctx_release(ctx);
  return SF_OK;
}

SF_API sf_status_t sf_capabilities(sf_context_t *ctx_handle, uint64_t *out_bits) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_capabilities_impl(ctx_handle, out_bits);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_get_build_info_impl(
    sf_context_t *ctx_handle,
    sf_build_info_t *out_info) {
  if (!out_info) return SF_ERR_BAD_ARG;
  if (out_info->struct_size != (uint32_t)sizeof(sf_build_info_t) ||
      (out_info->abi_version >> 16) != SF_ABI_MAJOR) {
    return SF_ERR_BAD_ABI;
  }
  memset(out_info, 0, sizeof(*out_info));
  out_info->struct_size = (uint32_t)sizeof(sf_build_info_t);
  out_info->abi_version = SF_ABI_VERSION;

  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) return st;

  out_info->capabilities = SF_ACTIVE_CAPS;
  pthread_mutex_lock(&ctx->io_mu);
  memcpy(out_info->build_digest, ctx->worker.build_digest, 32U);
  memcpy(out_info->table_digest, ctx->worker.table_digest, 32U);
  pthread_mutex_unlock(&ctx->io_mu);
  snprintf(out_info->version_str, sizeof(out_info->version_str), "0.3.0");
#if defined(__aarch64__)
  snprintf(out_info->target_str, sizeof(out_info->target_str), "linux-aarch64");
#elif defined(__x86_64__)
  snprintf(out_info->target_str, sizeof(out_info->target_str), "linux-x86_64");
#else
  snprintf(out_info->target_str, sizeof(out_info->target_str), "linux-unknown");
#endif
  snprintf(out_info->protocol_str, sizeof(out_info->protocol_str), "SFMT-v1-hdr32");

  sf_ctx_release(ctx);
  return SF_OK;
}

SF_API sf_status_t sf_get_build_info(
    sf_context_t *ctx_handle,
    sf_build_info_t *out_info) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_get_build_info_impl(ctx_handle, out_info);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_sha256_impl(
    sf_context_t *ctx_handle,
    sf_bytes_view_t message,
    uint8_t out32[32]) {
  if (!out32) return SF_ERR_BAD_ARG;
  memset(out32, 0, 32U);
  if (!sf_valid_bytes_view(message)) return SF_ERR_BAD_ARG;

  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) return st;

  if (ctx->max_frame_bytes < 4U || message.len > (size_t)(ctx->max_frame_bytes - 4U)) {
    sf_ctx_release(ctx);
    return SF_ERR_BAD_ARG;
  }

  uint32_t code = 0U;
  uint8_t *payload = NULL;
  size_t payload_len = 0U;
  st = sf_ctx_run_single_item(
      ctx, SFMT_OP_SHA256, message.data, message.len, &code, &payload, &payload_len);
  if (st == SF_OK) {
    if (code != SFMT_VERDICT_OK || payload_len != 32U || !payload) {
      st = SF_ERR_WORKER_FAULT;
    } else {
      memcpy(out32, payload, 32U);
    }
  }
  free(payload);
  sf_ctx_release(ctx);
  return st;
}

SF_API sf_status_t sf_sha256(
    sf_context_t *ctx_handle,
    sf_bytes_view_t message,
    uint8_t out32[32]) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_sha256_impl(ctx_handle, message, out32);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_hmac_sha256_impl(
    sf_context_t *ctx_handle,
    sf_bytes_view_t key_ref,
    sf_bytes_view_t message,
    uint8_t out32[32]) {
  if (!out32) return SF_ERR_BAD_ARG;
  memset(out32, 0, 32U);
  if (!sf_valid_bytes_view(key_ref) || !sf_valid_bytes_view(message)) {
    return SF_ERR_BAD_ARG;
  }
  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) return st;
  sf_ctx_release(ctx);
  return SF_ERR_UNSUPPORTED;
}

SF_API sf_status_t sf_hmac_sha256(
    sf_context_t *ctx_handle,
    sf_bytes_view_t key_ref,
    sf_bytes_view_t message,
    uint8_t out32[32]) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_hmac_sha256_impl(ctx_handle, key_ref, message, out32);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_ecdsa_verify_impl(
    sf_context_t *ctx_handle,
    sf_profile_t profile,
    sf_bytes_view_t key,
    sf_bytes_view_t input,
    sf_bytes_view_t signature,
    sf_verify_outcome_t *out_outcome) {
  if (!out_outcome) return SF_ERR_BAD_ARG;
  *out_outcome = SF_VERIFY_MALFORMED_INPUT;
  uint32_t op = sf_profile_to_op(profile);
  if (op == 0U) return SF_ERR_BAD_ARG;

  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) return st;

  uint8_t *item = NULL;
  size_t item_len = 0U;
  st = sf_encode_verify_triple_alloc(key, input, signature, ctx->max_frame_bytes, &item, &item_len);
  if (st != SF_OK) {
    sf_ctx_release(ctx);
    return st;
  }

  uint32_t code = 0U;
  uint8_t *payload = NULL;
  size_t payload_len = 0U;
  st = sf_ctx_run_single_item(ctx, op, item, item_len, &code, &payload, &payload_len);
  free(item);
  free(payload);
  if (st == SF_OK) {
    sf_verify_outcome_t outcome = SF_VERIFY_MALFORMED_INPUT;
    if (sf_verdict_code_to_outcome(code, &outcome) != 0) {
      st = SF_ERR_WORKER_FAULT;
    } else {
      *out_outcome = outcome;
    }
  }
  sf_ctx_release(ctx);
  return st;
}

SF_API sf_status_t sf_ecdsa_verify(
    sf_context_t *ctx_handle,
    sf_profile_t profile,
    sf_bytes_view_t key,
    sf_bytes_view_t input,
    sf_bytes_view_t signature,
    sf_verify_outcome_t *out_outcome) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_ecdsa_verify_impl(ctx_handle, profile, key, input, signature, out_outcome);
  sf_cancel_restore(old_cancel);
  return st;
}

SF_API sf_status_t sf_ecdsa_verify_cip49(
    sf_context_t *ctx_handle,
    const uint8_t key33[33],
    const uint8_t digest32[32],
    const uint8_t sig64[64],
    sf_verify_outcome_t *out_outcome) {
  if (!out_outcome) return SF_ERR_BAD_ARG;
  *out_outcome = SF_VERIFY_MALFORMED_INPUT;
  if (!key33 || !digest32 || !sig64) return SF_ERR_BAD_ARG;
  sf_bytes_view_t k = { key33, 33U };
  sf_bytes_view_t d = { digest32, 32U };
  sf_bytes_view_t s = { sig64, 64U };
  return sf_ecdsa_verify(ctx_handle, SF_PROFILE_SECP256K1_CIP49, k, d, s, out_outcome);
}

/* ========================================================================= */
/* Persistent Parallel Multicore Worker Pool (`sf_mt_pool_*`)                */
/* ========================================================================= */

static sf_status_t sf_mt_pool_open_impl(
    sf_context_t *ctx_handle,
    const sf_mt_pool_limits_t *limits,
    sf_mt_pool_t **out_pool) {
  if (!out_pool) return SF_ERR_BAD_ARG;
  *out_pool = NULL;
  if (!limits) return SF_ERR_BAD_ARG;

  if (limits->struct_size != (uint32_t)sizeof(sf_mt_pool_limits_t) ||
      (limits->abi_version >> 16) != SF_ABI_MAJOR ||
      (limits->abi_version & 0xFFFFU) > SF_ABI_MINOR) {
    return SF_ERR_BAD_ABI;
  }
  if (limits->flags != 0U ||
      limits->workers < 1U ||
      limits->workers > SF_MAX_WORKERS) {
    return SF_ERR_BAD_ARG;
  }
  uint32_t chunk_size = limits->chunk_size == 0U
                            ? SF_DEFAULT_CHUNK_SIZE
                            : limits->chunk_size;
  if (chunk_size < 1U || chunk_size > SF_MAX_CHUNK_SIZE) {
    return SF_ERR_BAD_ARG;
  }

  sf_context_t *ctx = NULL;
  uint64_t parent_gen = 0ULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, &parent_gen);
  if (st != SF_OK) return st;

  uint32_t deadline_ms = limits->deadline_ms == 0U
                             ? ctx->default_deadline_ms
                             : limits->deadline_ms;

  /* Use AF_UNIX socketpair so cancel wakeups use send(..., MSG_NOSIGNAL) with zero SIGPIPE. */
  int cpipe[2] = {-1, -1};
  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0, cpipe) != 0) {
    sf_ctx_release(ctx);
    return SF_ERR_SPAWN_FAILED;
  }

  /* Reserve a pool slot (exclusive CLOSING state during worker spawn). */
  sf_mt_pool_t *pool = NULL;
  uint32_t pool_idx = 0U;
  uint64_t pool_gen = 0ULL;
  pid_t self_pid = getpid();
  pthread_mutex_lock(&g_table_mu);
  if (g_next_gen <= SF_HANDLE_MAX_GEN) {
    for (uint32_t pass = 0U; pass < 2U && !pool; pass++) {
      uint32_t want = (pass == 0U) ? SF_H_UNUSED : SF_H_CLOSED;
      for (uint32_t i = 0U; i < SF_HANDLE_SLOTS; i++) {
        /* Never lock or reuse a parent-owned pool slot inherited across fork(). */
        pid_t s_owner = atomic_load_explicit(&g_pool_slots[i].owner_pid, memory_order_acquire);
        if (s_owner != (pid_t)0 && s_owner != self_pid) {
          continue;
        }
        pthread_mutex_lock(&g_pool_slots[i].state_mu);
        if (g_pool_slots[i].state == want &&
            g_pool_slots[i].in_flight == 0U &&
            !g_pool_slots[i].workers_alive) {
          pool = &g_pool_slots[i];
          pool_idx = i;
          pool_gen = g_next_gen++;
          atomic_store_explicit(&pool->owner_pid, self_pid, memory_order_release);
          pool->state = SF_H_CLOSING; /* Hold exclusive during worker spawn */
          pool->generation = pool_gen;
          pool->next_epoch = 0ULL;
          pool->in_flight = 0U;
          pool->parent_ctx = ctx;
          pool->parent_gen = parent_gen;
          pool->workers_count = limits->workers;
          pool->chunk_size = chunk_size;
          pool->deadline_ms = deadline_ms;
          pool->max_frame_bytes = ctx->max_frame_bytes;
          memcpy(pool->worker_bin, ctx->worker_bin, sizeof(pool->worker_bin));
          memcpy(pool->expected_build_digest, ctx->expected_build_digest, 32U);
          memcpy(pool->expected_table_digest, ctx->expected_table_digest, 32U);
          pool->pgid = 0;
          pool->workers_alive = 0;
          pool->cancel_pipe[0] = cpipe[0];
          pool->cancel_pipe[1] = cpipe[1];
          pool->active_batch_running = 0;
          pool->active_batch_id = 0ULL;
          pool->cancel_requested = 0;
          for (uint32_t w = 0U; w < SF_MAX_WORKERS; w++) {
            pool->workers[w].fd = -1;
            pool->workers[w].pid = -1;
            pool->workers[w].pidfd = -1;
          }
          pthread_mutex_unlock(&pool->state_mu);
          break;
        }
        pthread_mutex_unlock(&g_pool_slots[i].state_mu);
      }
    }
  }
  pthread_mutex_unlock(&g_table_mu);

  if (!pool) {
    close(cpipe[0]);
    close(cpipe[1]);
    sf_ctx_release(ctx);
    return SF_ERR_WORKER_FAULT;
  }

  st = sf_pool_spawn_workers_locked(pool);
  if (st != SF_OK) {
    close(pool->cancel_pipe[0]);
    close(pool->cancel_pipe[1]);
    pthread_mutex_lock(&pool->state_mu);
    pool->cancel_pipe[0] = -1;
    pool->cancel_pipe[1] = -1;
    pool->parent_ctx = NULL;
    pool->parent_gen = 0ULL;
    pool->state = SF_H_CLOSED;
    pthread_mutex_unlock(&pool->state_mu);
    sf_ctx_release(ctx);
    return st;
  }

  /* Phase 1 (SOL-04 / D3-02): Register child pool ONLY if parent is still LIVE. */
  int parent_live = 0;
  pthread_mutex_lock(&ctx->state_mu);
  if (ctx->state == SF_H_LIVE && ctx->generation == parent_gen) {
    ctx->open_pools++;
    parent_live = 1;
  }
  pthread_mutex_unlock(&ctx->state_mu);

  if (!parent_live) {
    int reap_err = sf_kill_and_reap_workers(pool->workers, pool->workers_count, pool->pgid, 0);
    if (reap_err == 0) {
      pool->workers_alive = 0;
    }
    close(pool->cancel_pipe[0]);
    close(pool->cancel_pipe[1]);
    pthread_mutex_lock(&pool->state_mu);
    pool->cancel_pipe[0] = -1;
    pool->cancel_pipe[1] = -1;
    pool->parent_ctx = NULL;
    pool->parent_gen = 0ULL;
    pool->state = SF_H_CLOSED;
    pthread_mutex_unlock(&pool->state_mu);
    sf_ctx_release(ctx);
    return reap_err == 0 ? SF_ERR_CLOSED : SF_ERR_WORKER_FAULT;
  }

  /* Publish pool LIVE so any subsequent sf_context_close scan observes it. */
  pthread_mutex_lock(&pool->state_mu);
  pool->state = SF_H_LIVE;
  pthread_mutex_unlock(&pool->state_mu);

  /* Phase 2: Re-check parent state after LIVE publication; if sf_context_close
   * raced between Phase 1 and LIVE publication, close pool idempotently now! */
  pthread_mutex_lock(&ctx->state_mu);
  int raced_close = (ctx->state != SF_H_LIVE || ctx->generation != parent_gen);
  pthread_mutex_unlock(&ctx->state_mu);

  if (raced_close) {
    sf_status_t cst = sf_pool_close_impl(pool, pool_gen);
    sf_ctx_release(ctx);
    return (cst != SF_OK && cst != SF_ERR_CLOSED) ? cst : SF_ERR_CLOSED;
  }

  sf_ctx_release(ctx);
  *out_pool = (sf_mt_pool_t *)sf_encode_handle_token(SF_HANDLE_KIND_POOL, pool_idx, pool_gen);
  return SF_OK;
}

SF_API sf_status_t sf_mt_pool_open(
    sf_context_t *ctx_handle,
    const sf_mt_pool_limits_t *limits,
    sf_mt_pool_t **out_pool) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_mt_pool_open_impl(ctx_handle, limits, out_pool);
  sf_cancel_restore(old_cancel);
  return st;
}

typedef struct {
  uint32_t start_slot;
  uint32_t count;
  uint32_t op_kind;
} sf_chunk_desc_t;

typedef struct {
  int busy;
  uint32_t cur_start;
  uint32_t cur_count;
  uint32_t cur_op;
  uint8_t *req_buf;
  size_t req_len;
  size_t req_sent;
  uint8_t resp_hdr[SFMT_HEADER_BYTES];
  size_t resp_hdr_got;
  sf_sfmt_hdr_t parsed_hdr;
  int hdr_done;
  uint8_t *resp_body;
  size_t resp_body_got;
} sf_worker_io_t;

static void sf_worker_io_reset(sf_worker_io_t *io) {
  free(io->req_buf);
  free(io->resp_body);
  memset(io, 0, sizeof(*io));
}

static sf_status_t sf_build_chunk_req_frame(
    uint64_t epoch,
    const sf_chunk_desc_t *ch,
    const sf_mt_verify_item_t *items,
    uint32_t max_frame_bytes,
    uint8_t **out_buf,
    size_t *out_len) {
  size_t plen = 0U;
  for (uint32_t i = 0U; i < ch->count; i++) {
    const sf_mt_verify_item_t *it = &items[ch->start_slot + i];
    size_t ilen = 0U;
    sf_status_t len_st = sf_encoded_triple_len(
        it->pubkey, it->input, it->signature, max_frame_bytes, &ilen);
    if (len_st != SF_OK) return len_st;
    if ((size_t)max_frame_bytes < plen ||
        (size_t)max_frame_bytes - plen < 4U ||
        ilen > (size_t)max_frame_bytes - plen - 4U) {
      return SF_ERR_BAD_ARG;
    }
    plen += 4U + ilen;
  }
  size_t total = SFMT_HEADER_BYTES + plen;
  uint8_t *buf = (uint8_t *)malloc(total);
  if (!buf) return SF_ERR_WORKER_FAULT;
  sf_encode_hdr(buf, SFMT_MSG_CHUNK_REQ, epoch, ch->op_kind, ch->start_slot, ch->count, (uint32_t)plen);
  size_t pos = SFMT_HEADER_BYTES;
  for (uint32_t i = 0U; i < ch->count; i++) {
    const sf_mt_verify_item_t *it = &items[ch->start_slot + i];
    size_t ilen = 12U + it->pubkey.len + it->input.len + it->signature.len;
    sf_put_u32_le(buf + pos, (uint32_t)ilen);
    pos += 4U;
    sf_write_encoded_triple(buf + pos, it->pubkey, it->input, it->signature);
    pos += ilen;
  }
  *out_buf = buf;
  *out_len = total;
  return SF_OK;
}

static void sf_compute_canonical_receipt_digest(
    uint32_t op_kind,
    size_t item_count,
    const int32_t *slot_codes,
    uint8_t *const *slot_payloads,
    const size_t *slot_lens,
    uint8_t out32[32]) {
  static const uint8_t prefix[16] = "SFMT-RECEIPT-V1";
  sf_sha256_ctx_t c;
  uint8_t tmp[4];

  sf_sha256_init(&c);
  sf_sha256_update(&c, prefix, 16U); /* includes trailing NUL matching ops.mbt */
  sf_put_u32_le(tmp, op_kind);
  sf_sha256_update(&c, tmp, 4U);
  sf_put_u32_le(tmp, (uint32_t)item_count);
  sf_sha256_update(&c, tmp, 4U);

  for (size_t i = 0U; i < item_count; i++) {
    sf_put_u32_le(tmp, (uint32_t)i);
    sf_sha256_update(&c, tmp, 4U);
    sf_put_u32_le(tmp, (uint32_t)slot_codes[i]);
    sf_sha256_update(&c, tmp, 4U);
    sf_put_u32_le(tmp, (uint32_t)slot_lens[i]);
    sf_sha256_update(&c, tmp, 4U);
    if (slot_lens[i] > 0U && slot_payloads[i] != NULL) {
      sf_sha256_update(&c, slot_payloads[i], slot_lens[i]);
    }
  }
  sf_sha256_final(&c, out32);
}

static sf_status_t sf_mt_verify_batch_impl(
    sf_mt_pool_t *pool_handle,
    uint64_t batch_id,
    const sf_mt_verify_item_t *items,
    size_t item_count,
    sf_verify_outcome_t *out_outcomes,
    size_t out_outcomes_cap,
    sf_mt_batch_receipt_t *out_receipt) {
  /* Pre-fill ALL caller outcome slots fail-closed before any early return (D3-04). */
  if (out_outcomes != NULL && out_outcomes_cap > 0U) {
    for (size_t i = 0U; i < out_outcomes_cap; i++) {
      out_outcomes[i] = SF_VERIFY_MALFORMED_INPUT;
    }
  }
  if (!out_receipt) return SF_ERR_BAD_ARG;
  if (out_receipt->struct_size != (uint32_t)sizeof(sf_mt_batch_receipt_t) ||
      (out_receipt->abi_version >> 16) != SF_ABI_MAJOR) {
    return SF_ERR_BAD_ABI;
  }
  /* Reset receipt fail-closed before any early return (D3-04). */
  memset(out_receipt, 0, sizeof(*out_receipt));
  out_receipt->struct_size = (uint32_t)sizeof(sf_mt_batch_receipt_t);
  out_receipt->abi_version = SF_ABI_VERSION;
  out_receipt->first_error_slot = (item_count > 0U) ? 0 : -1;

  if (item_count > SF_MAX_BATCH_ITEMS) return SF_ERR_BAD_ARG;
  if (item_count > 0U && (!items || !out_outcomes)) return SF_ERR_BAD_ARG;
  if (out_outcomes_cap < item_count) return SF_ERR_BUFFER_TOO_SMALL;

  sf_mt_pool_t *pool = NULL;
  sf_status_t st = sf_pool_acquire(pool_handle, &pool);
  if (st != SF_OK) return st;

  /* Zero-allocation validation & hard aggregate byte budget check BEFORE
   * acquiring pool->batch_mu or allocating any staging buffers. */
  int homogeneous = 1;
  uint32_t first_op = 0U;
  if (item_count > 0U) {
    size_t aggregate_bytes = 0U;
    for (size_t i = 0U; i < item_count; i++) {
      if (items[i].reserved0 != 0U) {
        sf_pool_release(pool);
        return SF_ERR_BAD_ARG;
      }
      uint32_t op = sf_profile_to_op(items[i].profile);
      if (op == 0U) {
        sf_pool_release(pool);
        return SF_ERR_BAD_ARG;
      }
      if (i == 0U) {
        first_op = op;
      } else if (op != first_op) {
        homogeneous = 0;
      }
      size_t triple_len = 0U;
      st = sf_encoded_triple_len(
          items[i].pubkey, items[i].input, items[i].signature,
          pool->max_frame_bytes, &triple_len);
      if (st != SF_OK) {
        sf_pool_release(pool);
        return st;
      }
      size_t wire_item_bytes = 4U + triple_len;
      if (wire_item_bytes > (size_t)SF_MAX_AGGREGATE_BATCH_BYTES - aggregate_bytes) {
        sf_pool_release(pool);
        return SF_ERR_BAD_ARG;
      }
      aggregate_bytes += wire_item_bytes;
    }
  }

  /* Serialize batch admission on this pool so concurrent submitters cannot
   * multiply retained staging memory; encode bounded chunks on demand below. */
  pthread_mutex_lock(&pool->batch_mu);

  pthread_mutex_lock(&pool->state_mu);
  if (pool->state != SF_H_LIVE) {
    pthread_mutex_unlock(&pool->state_mu);
    pthread_mutex_unlock(&pool->batch_mu);
    sf_pool_release(pool);
    return SF_ERR_CLOSED;
  }
  sf_pool_drain_cancel_pipe(pool);
  pool->active_batch_running = 1;
  pool->active_batch_id = batch_id;
  pool->cancel_requested = 0;
  uint64_t epoch = ++pool->next_epoch;
  pthread_mutex_unlock(&pool->state_mu);

  if (item_count == 0U) {
    uint8_t dig[32];
    sf_compute_canonical_receipt_digest(0U, 0U, NULL, NULL, NULL, dig);
    out_receipt->struct_size = (uint32_t)sizeof(sf_mt_batch_receipt_t);
    out_receipt->abi_version = SF_ABI_VERSION;
    out_receipt->batch_id = batch_id;
    out_receipt->epoch = epoch;
    out_receipt->workers_used = pool->workers_count;
    out_receipt->chunk_size = pool->chunk_size;
    out_receipt->item_count = 0U;
    out_receipt->first_error_slot = -1;
    memcpy(out_receipt->canonical_digest, dig, 32U);

    pthread_mutex_lock(&pool->state_mu);
    pool->active_batch_running = 0;
    pthread_mutex_unlock(&pool->state_mu);
    pthread_mutex_unlock(&pool->batch_mu);
    sf_pool_release(pool);
    return SF_OK;
  }

  /* MED-02: If workers remain in unconfirmed faulted state (workers_alive == 1
   * with closed fds from a prior waitpid error), retry reaping before allowing respawn. */
  if (pool->workers_alive) {
    for (uint32_t w = 0U; w < pool->workers_count; w++) {
      if (pool->workers[w].fd < 0) {
        int retry_reap = sf_kill_and_reap_workers(
            pool->workers, pool->workers_count, pool->pgid, 0);
        if (retry_reap != 0) {
          pthread_mutex_lock(&pool->state_mu);
          pool->active_batch_running = 0;
          pthread_mutex_unlock(&pool->state_mu);
          pthread_mutex_unlock(&pool->batch_mu);
          sf_pool_release(pool);
          return SF_ERR_WORKER_FAULT;
        }
        pool->workers_alive = 0;
        break;
      }
    }
  }

  if (!pool->workers_alive) {
    st = sf_pool_spawn_workers_locked(pool);
    if (st != SF_OK) {
      pthread_mutex_lock(&pool->state_mu);
      pool->active_batch_running = 0;
      pthread_mutex_unlock(&pool->state_mu);
      pthread_mutex_unlock(&pool->batch_mu);
      sf_pool_release(pool);
      return st;
    }
  }

  /* Build chunk descriptors (bounded by chunk_size, max_frame_bytes, and uniform op). */
  sf_chunk_desc_t *chunks = (sf_chunk_desc_t *)calloc(item_count, sizeof(sf_chunk_desc_t));
  int32_t *slot_codes = (int32_t *)malloc(item_count * sizeof(int32_t));
  sf_verify_outcome_t *slot_outcomes = (sf_verify_outcome_t *)calloc(item_count, sizeof(sf_verify_outcome_t));
  uint8_t **slot_payloads = (uint8_t **)calloc(item_count, sizeof(uint8_t *));
  size_t *slot_lens = (size_t *)calloc(item_count, sizeof(size_t));
  sf_worker_io_t wio[SF_MAX_WORKERS];
  memset(wio, 0, sizeof(wio));

  if (!chunks || !slot_codes || !slot_outcomes || !slot_payloads || !slot_lens) {
    st = SF_ERR_WORKER_FAULT;
    goto batch_cleanup;
  }
  for (size_t i = 0U; i < item_count; i++) {
    slot_codes[i] = -1; /* poison sentinel */
  }

  size_t num_chunks = 0U;
  size_t cursor = 0U;
  while (cursor < item_count) {
    uint32_t op = sf_profile_to_op(items[cursor].profile);
    uint32_t cnt = 0U;
    size_t acc_bytes = 0U;
    while (cursor + cnt < item_count &&
           cnt < pool->chunk_size &&
           sf_profile_to_op(items[cursor + cnt].profile) == op) {
      const sf_mt_verify_item_t *it = &items[cursor + cnt];
      size_t triple_len = 12U + it->pubkey.len + it->input.len + it->signature.len;
      size_t need = 4U + triple_len;
      if (cnt > 0U && need > (size_t)pool->max_frame_bytes - acc_bytes) break;
      acc_bytes += need;
      cnt++;
    }
    chunks[num_chunks].start_slot = (uint32_t)cursor;
    chunks[num_chunks].count = cnt;
    chunks[num_chunks].op_kind = op;
    num_chunks++;
    cursor += cnt;
  }

  /* Parallel nonblocking poll() loop across all W workers + cancel wakeup pipe. */
  size_t next_chunk = 0U;
  size_t completed_chunks = 0U;
  int64_t abs_deadline = sf_monotonic_ms() + (int64_t)pool->deadline_ms;
  uint32_t wcount = pool->workers_count;
  st = SF_OK;

  while (completed_chunks < num_chunks && st == SF_OK) {
    /* Check cancellation before dispatching new chunks. */
    pthread_mutex_lock(&pool->state_mu);
    int cancelled = pool->cancel_requested || (pool->state != SF_H_LIVE);
    pthread_mutex_unlock(&pool->state_mu);
    if (cancelled) {
      st = SF_ERR_CANCELLED;
      break;
    }

    /* Lease pending chunks to all idle workers (streamed bounded <= max_frame_bytes). */
    for (uint32_t w = 0U; w < wcount && next_chunk < num_chunks; w++) {
      if (wio[w].busy) continue;
      const sf_chunk_desc_t *ch = &chunks[next_chunk];
      st = sf_build_chunk_req_frame(
          epoch, ch, items, pool->max_frame_bytes,
          &wio[w].req_buf, &wio[w].req_len);
      if (st != SF_OK) break;
      wio[w].busy = 1;
      wio[w].cur_start = ch->start_slot;
      wio[w].cur_count = ch->count;
      wio[w].cur_op = ch->op_kind;
      wio[w].req_sent = 0U;
      wio[w].resp_hdr_got = 0U;
      wio[w].hdr_done = 0;
      wio[w].resp_body = NULL;
      wio[w].resp_body_got = 0U;
      next_chunk++;
    }
    if (st != SF_OK) break;

    struct pollfd pfds[SF_MAX_WORKERS + 1];
    uint32_t pfd_worker[SF_MAX_WORKERS + 1];
    nfds_t nfds = 0U;

    pfds[nfds].fd = pool->cancel_pipe[0];
    pfds[nfds].events = POLLIN;
    pfds[nfds].revents = 0;
    pfd_worker[nfds] = UINT32_MAX;
    nfds++;

    for (uint32_t w = 0U; w < wcount; w++) {
      if (!wio[w].busy) continue;
      pfds[nfds].fd = pool->workers[w].fd;
      pfds[nfds].events = (wio[w].req_sent < wio[w].req_len) ? POLLOUT : POLLIN;
      pfds[nfds].revents = 0;
      pfd_worker[nfds] = w;
      nfds++;
    }

    int64_t rem = abs_deadline - sf_monotonic_ms();
    if (rem <= 0) {
      st = SF_ERR_DEADLINE;
      break;
    }
    int prc = poll(pfds, nfds, rem > INT_MAX ? INT_MAX : (int)rem);
    if (prc < 0) {
      if (errno == EINTR) continue;
      st = SF_ERR_WORKER_FAULT;
      break;
    }
    if (prc == 0) {
      st = SF_ERR_DEADLINE;
      break;
    }

    if (pfds[0].revents & POLLIN) {
      sf_pool_drain_cancel_pipe(pool);
      st = SF_ERR_CANCELLED;
      break;
    }

    for (nfds_t idx = 1U; idx < nfds && st == SF_OK; idx++) {
      uint32_t w = pfd_worker[idx];
      short rev = pfds[idx].revents;
      if (rev == 0) continue;

      /* Flush request bytes while writing. */
      if (wio[w].req_sent < wio[w].req_len) {
        if (rev & (POLLERR | POLLHUP | POLLNVAL)) {
          st = SF_ERR_WORKER_FAULT;
          break;
        }
        if (rev & POLLOUT) {
          for (;;) {
            ssize_t n = sf_socket_send(
                pool->workers[w].fd,
                wio[w].req_buf + wio[w].req_sent,
                wio[w].req_len - wio[w].req_sent);
            if (n > 0) {
              wio[w].req_sent += (size_t)n;
              if (wio[w].req_sent == wio[w].req_len) {
                free(wio[w].req_buf);
                wio[w].req_buf = NULL;
                break;
              }
            } else if (n < 0 && errno == EINTR) {
              continue;
            } else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
              break;
            } else {
              st = SF_ERR_WORKER_FAULT;
              break;
            }
          }
        }
        continue;
      }

      /* Read response header + body. */
      if (rev & POLLIN) {
        while (!wio[w].hdr_done) {
          ssize_t n = read(
              pool->workers[w].fd,
              wio[w].resp_hdr + wio[w].resp_hdr_got,
              SFMT_HEADER_BYTES - wio[w].resp_hdr_got);
          if (n > 0) {
            wio[w].resp_hdr_got += (size_t)n;
            if (wio[w].resp_hdr_got == SFMT_HEADER_BYTES) {
              if (sf_decode_hdr(wio[w].resp_hdr, pool->max_frame_bytes, &wio[w].parsed_hdr) != 0 ||
                  wio[w].parsed_hdr.msg_type != SFMT_MSG_CHUNK_RESP ||
                  wio[w].parsed_hdr.epoch != epoch ||
                  wio[w].parsed_hdr.op_kind != wio[w].cur_op ||
                  wio[w].parsed_hdr.start_slot != wio[w].cur_start ||
                  wio[w].parsed_hdr.item_count != wio[w].cur_count) {
                st = SF_ERR_WORKER_FAULT;
                break;
              }
              wio[w].hdr_done = 1;
              if (wio[w].parsed_hdr.payload_len > 0U) {
                wio[w].resp_body = (uint8_t *)malloc(wio[w].parsed_hdr.payload_len);
                if (!wio[w].resp_body) {
                  st = SF_ERR_WORKER_FAULT;
                  break;
                }
              }
            }
          } else if (n == 0) {
            st = SF_ERR_WORKER_FAULT;
            break;
          } else if (errno == EINTR) {
            continue;
          } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
            break;
          } else {
            st = SF_ERR_WORKER_FAULT;
            break;
          }
        }

        if (st == SF_OK && wio[w].hdr_done) {
          while (wio[w].resp_body_got < wio[w].parsed_hdr.payload_len) {
            ssize_t n = read(
                pool->workers[w].fd,
                wio[w].resp_body + wio[w].resp_body_got,
                wio[w].parsed_hdr.payload_len - wio[w].resp_body_got);
            if (n > 0) {
              wio[w].resp_body_got += (size_t)n;
            } else if (n == 0) {
              st = SF_ERR_WORKER_FAULT;
              break;
            } else if (errno == EINTR) {
              continue;
            } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
              break;
            } else {
              st = SF_ERR_WORKER_FAULT;
              break;
            }
          }
          if (st == SF_OK && wio[w].resp_body_got == wio[w].parsed_hdr.payload_len) {
            /* Parse exact item_count verdicts and place into poison slot table. */
            size_t pos = 0U;
            size_t total_body = wio[w].parsed_hdr.payload_len;
            for (uint32_t j = 0U; j < wio[w].cur_count; j++) {
              if (total_body - pos < 5U) { st = SF_ERR_WORKER_FAULT; break; }
              uint32_t vcode = (uint32_t)wio[w].resp_body[pos];
              uint32_t dlen = sf_get_u32_le(wio[w].resp_body + pos + 1U);
              pos += 5U;
              if (dlen > total_body - pos) { st = SF_ERR_WORKER_FAULT; break; }
              size_t slot = (size_t)wio[w].cur_start + j;
              if (slot >= item_count || slot_codes[slot] != -1) {
                st = SF_ERR_WORKER_FAULT;
                break;
              }
              sf_verify_outcome_t outcome = SF_VERIFY_MALFORMED_INPUT;
              if (sf_verdict_code_to_outcome(vcode, &outcome) != 0) {
                st = SF_ERR_WORKER_FAULT;
                break;
              }
              uint8_t *p_copy = NULL;
              if (dlen > 0U) {
                p_copy = (uint8_t *)malloc(dlen);
                if (!p_copy) { st = SF_ERR_WORKER_FAULT; break; }
                memcpy(p_copy, wio[w].resp_body + pos, dlen);
              }
              pos += dlen;
              slot_codes[slot] = (int32_t)vcode;
              slot_outcomes[slot] = outcome;
              slot_payloads[slot] = p_copy;
              slot_lens[slot] = dlen;
            }
            if (st == SF_OK && pos != total_body) {
              st = SF_ERR_WORKER_FAULT;
            }
            sf_worker_io_reset(&wio[w]);
            if (st == SF_OK) {
              completed_chunks++;
            }
          }
        }
      } else if (rev & (POLLERR | POLLHUP | POLLNVAL)) {
        st = SF_ERR_WORKER_FAULT;
      }
    }
  }

  /* On fault/timeout/cancel, confirm worker quiescence (kill + waitpid reap) BEFORE returning!
   * MED-02: preserve workers_alive=1 and surface SF_ERR_WORKER_FAULT if waitpid fails. */
  if (st != SF_OK) {
    int reap_err = sf_kill_and_reap_workers(pool->workers, pool->workers_count, pool->pgid, 0);
    if (reap_err == 0) {
      pool->workers_alive = 0;
    } else {
      st = SF_ERR_WORKER_FAULT;
    }
    goto batch_cleanup;
  }

  /* Strict sequential slot-order merge 0..N-1 (fail-closed on any unpopulated poison slot). */
  int32_t first_err = -1;
  for (size_t i = 0U; i < item_count; i++) {
    if (slot_codes[i] < 0) {
      st = SF_ERR_WORKER_FAULT;
      goto batch_cleanup;
    }
    if (first_err == -1 && slot_outcomes[i] != SF_VERIFY_VALID) {
      first_err = (int32_t)i;
    }
  }

  uint8_t canonical_digest[32];
  sf_compute_canonical_receipt_digest(
      homogeneous ? first_op : 0U,
      item_count,
      slot_codes,
      slot_payloads,
      slot_lens,
      canonical_digest);

  /* Atomic publication to caller buffers ONLY after complete verification! */
  for (size_t i = 0U; i < item_count; i++) {
    out_outcomes[i] = slot_outcomes[i];
  }
  out_receipt->struct_size = (uint32_t)sizeof(sf_mt_batch_receipt_t);
  out_receipt->abi_version = SF_ABI_VERSION;
  out_receipt->batch_id = batch_id;
  out_receipt->epoch = epoch;
  out_receipt->workers_used = pool->workers_count;
  out_receipt->chunk_size = pool->chunk_size;
  out_receipt->item_count = (uint32_t)item_count;
  out_receipt->first_error_slot = first_err;
  memcpy(out_receipt->canonical_digest, canonical_digest, 32U);

batch_cleanup:
  for (uint32_t w = 0U; w < SF_MAX_WORKERS; w++) {
    sf_worker_io_reset(&wio[w]);
  }
  if (slot_payloads) {
    for (size_t i = 0U; i < item_count; i++) free(slot_payloads[i]);
  }
  free(slot_payloads);
  free(slot_lens);
  free(slot_outcomes);
  free(slot_codes);
  free(chunks);

  pthread_mutex_lock(&pool->state_mu);
  pool->active_batch_running = 0;
  pthread_mutex_unlock(&pool->state_mu);
  pthread_mutex_unlock(&pool->batch_mu);
  sf_pool_release(pool);
  return st;
}

SF_API sf_status_t sf_mt_verify_batch(
    sf_mt_pool_t *pool_handle,
    uint64_t batch_id,
    const sf_mt_verify_item_t *items,
    size_t item_count,
    sf_verify_outcome_t *out_outcomes,
    size_t out_outcomes_cap,
    sf_mt_batch_receipt_t *out_receipt) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_mt_verify_batch_impl(
      pool_handle, batch_id, items, item_count, out_outcomes, out_outcomes_cap, out_receipt);
  sf_cancel_restore(old_cancel);
  return st;
}

static sf_status_t sf_mt_pool_cancel_impl(sf_mt_pool_t *pool_handle, uint64_t batch_id) {
  sf_ensure_init();
  uint32_t idx = 0U;
  uint64_t gen = 0ULL;
  if (!sf_decode_handle_token(pool_handle, SF_HANDLE_KIND_POOL, &idx, &gen)) {
    return SF_ERR_BAD_ARG;
  }
  sf_mt_pool_t *pool = &g_pool_slots[idx];
  if (sf_slot_is_forked(&pool->owner_pid)) {
    return SF_ERR_FORKED;
  }
  pthread_mutex_lock(&pool->state_mu);
  if (sf_slot_is_forked(&pool->owner_pid)) {
    pthread_mutex_unlock(&pool->state_mu);
    return SF_ERR_FORKED;
  }
  if (pool->state != SF_H_LIVE || pool->generation != gen) {
    pthread_mutex_unlock(&pool->state_mu);
    return SF_ERR_CLOSED;
  }
  if (pool->active_batch_running && (batch_id == 0ULL || pool->active_batch_id == batch_id)) {
    pool->cancel_requested = 1;
    sf_pool_wake_cancel_pipe(pool);
  }
  pthread_mutex_unlock(&pool->state_mu);
  return SF_OK;
}

SF_API sf_status_t sf_mt_pool_cancel(sf_mt_pool_t *pool_handle, uint64_t batch_id) {
  int old_cancel = sf_cancel_disable();
  sf_status_t st = sf_mt_pool_cancel_impl(pool_handle, batch_id);
  sf_cancel_restore(old_cancel);
  return st;
}

SF_API sf_status_t sf_mt_pool_close(sf_mt_pool_t *pool_handle) {
  int old_cancel = sf_cancel_disable();
  sf_ensure_init();
  uint32_t idx = 0U;
  uint64_t gen = 0ULL;
  sf_status_t st;
  if (!sf_decode_handle_token(pool_handle, SF_HANDLE_KIND_POOL, &idx, &gen)) {
    st = SF_ERR_BAD_ARG;
  } else {
    st = sf_pool_close_impl(&g_pool_slots[idx], gen);
  }
  sf_cancel_restore(old_cancel);
  return st;
}

/* ========================================================================= */
/* Custody Signer & Receipt APIs (Gated SF_ERR_UNSUPPORTED in v1.0 Public)   */
/* ========================================================================= */

SF_API sf_status_t sf_signer_open(
    sf_context_t *ctx_handle,
    sf_bytes_view_t key_ref,
    sf_bytes_view_t purpose,
    sf_signer_t **out_signer) {
  int old_cancel = sf_cancel_disable();
  if (!out_signer) { sf_cancel_restore(old_cancel); return SF_ERR_BAD_ARG; }
  *out_signer = NULL;
  if (!sf_valid_bytes_view(key_ref) || !sf_valid_bytes_view(purpose)) {
    sf_cancel_restore(old_cancel);
    return SF_ERR_BAD_ARG;
  }
  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) {
    sf_cancel_restore(old_cancel);
    return st;
  }
  sf_ctx_release(ctx);
  sf_cancel_restore(old_cancel);
  return SF_ERR_UNSUPPORTED;
}

SF_API sf_status_t sf_signer_sign_transcript(
    sf_signer_t *signer,
    sf_bytes_view_t op_id,
    sf_bytes_view_t transcript,
    sf_bytes_mut_t *out_sig,
    sf_bytes_mut_t *out_receipt) {
  (void)signer;
  if (!sf_valid_bytes_view(op_id) || !sf_valid_bytes_view(transcript) ||
      !out_sig || !out_receipt) {
    return SF_ERR_BAD_ARG;
  }
  out_sig->out_len = 0U;
  out_receipt->out_len = 0U;
  return SF_ERR_UNSUPPORTED;
}

SF_API sf_status_t sf_signer_close(sf_signer_t *signer) {
  (void)signer;
  return SF_ERR_UNSUPPORTED;
}

SF_API sf_status_t sf_receipt_read(
    sf_context_t *ctx_handle,
    sf_bytes_view_t receipt_or_op_id,
    sf_bytes_mut_t *out_receipt) {
  int old_cancel = sf_cancel_disable();
  if (!sf_valid_bytes_view(receipt_or_op_id) || !out_receipt) {
    sf_cancel_restore(old_cancel);
    return SF_ERR_BAD_ARG;
  }
  out_receipt->out_len = 0U;
  sf_context_t *ctx = NULL;
  sf_status_t st = sf_ctx_acquire(ctx_handle, &ctx, NULL);
  if (st != SF_OK) {
    sf_cancel_restore(old_cancel);
    return st;
  }
  sf_ctx_release(ctx);
  sf_cancel_restore(old_cancel);
  return SF_ERR_UNSUPPORTED;
}
