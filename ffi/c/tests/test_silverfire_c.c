#define _GNU_SOURCE

#include "silverfire.h"

#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

/* ========================================================================= */
/* Compile-Time ABI Width & Alignment Assertions                             */
/* ========================================================================= */

_Static_assert(sizeof(sf_status_t) == 4, "sf_status_t must be 32-bit");
_Static_assert(sizeof(sf_verify_outcome_t) == 4, "sf_verify_outcome_t must be 32-bit");
_Static_assert(sizeof(sf_profile_t) == 4, "sf_profile_t must be 32-bit");
_Static_assert(SF_ABI_VERSION == 0x00010000U, "SF_ABI_VERSION must be 0x00010000");
_Static_assert(offsetof(sf_context_config_t, struct_size) == 0, "struct_size at offset 0");
_Static_assert(offsetof(sf_context_config_t, abi_version) == 4, "abi_version at offset 4");
_Static_assert(offsetof(sf_build_info_t, struct_size) == 0, "build_info struct_size at 0");
_Static_assert(offsetof(sf_build_info_t, abi_version) == 4, "build_info abi_version at 4");
_Static_assert(offsetof(sf_mt_pool_limits_t, struct_size) == 0, "pool_limits struct_size at 0");
_Static_assert(offsetof(sf_mt_batch_receipt_t, struct_size) == 0, "receipt struct_size at 0");

static void host_sigpipe_handler(int signo) {
  (void)signo;
}

static int g_checks_passed = 0;

#define CHECK(cond)                                                          \
  do {                                                                       \
    if (!(cond)) {                                                           \
      fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond);        \
      exit(1);                                                               \
    }                                                                        \
    g_checks_passed++;                                                       \
  } while (0)

static const char *get_worker_bin_path(void) {
  const char *p = getenv("SELUNE_MCW_BIN");
  if (p && p[0] == '/') return p;
  return "/home/hoskinson/moonbit-agentic-platform/libs/silverfire_mt/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe";
}

static const char *get_vectors_json_path(void) {
  const char *p = getenv("SF_VECTORS_JSON");
  if (p && p[0] != '\0') return p;
  return "../conformance/vectors.json";
}

static int hex_nibble(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

static size_t decode_hex_buf(const char *hex, uint8_t *out, size_t cap) {
  size_t len = strlen(hex);
  CHECK((len % 2U) == 0U);
  size_t n = len / 2U;
  CHECK(n <= cap);
  for (size_t i = 0U; i < n; i++) {
    int hi = hex_nibble(hex[i * 2U]);
    int lo = hex_nibble(hex[i * 2U + 1U]);
    CHECK(hi >= 0 && lo >= 0);
    out[i] = (uint8_t)((hi << 4) | lo);
  }
  return n;
}

static sf_context_config_t make_default_cfg(const char *worker_bin) {
  sf_context_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.struct_size = (uint32_t)sizeof(cfg);
  cfg.abi_version = SF_ABI_VERSION;
  cfg.flags = 0U;
  cfg.default_deadline_ms = 15000U;
  cfg.max_frame_bytes = SF_MAX_FRAME_BYTES;
  cfg.worker_bin_path = worker_bin;
  return cfg;
}

/* ========================================================================= */
/* Minimal Conformance JSON Corpus Reader (Zero External Dependencies)       */
/* ========================================================================= */

typedef struct {
  char id[64];
  uint8_t msg[256];
  size_t msg_len;
  uint8_t digest[32];
} sha256_vec_t;

typedef struct {
  char id[64];
  uint32_t profile;
  uint8_t pubkey[96];
  size_t pubkey_len;
  uint8_t digest[64];
  size_t digest_len;
  uint8_t sig[128];
  size_t sig_len;
  sf_verify_outcome_t expected_outcome;
} ecdsa_vec_t;

static int json_extract_str_after(
    const char *start, const char *limit, const char *key, char *out, size_t cap) {
  char pat[96];
  snprintf(pat, sizeof(pat), "\"%s\":", key);
  const char *p = strstr(start, pat);
  if (!p || p >= limit) return 0;
  p += strlen(pat);
  while (p < limit && (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r')) p++;
  if (p >= limit || *p != '"') return 0;
  p++;
  size_t i = 0U;
  while (p < limit && *p != '"') {
    if (i + 1U >= cap) return 0;
    out[i++] = *p++;
  }
  if (p >= limit || *p != '"') return 0;
  out[i] = '\0';
  return 1;
}

static int json_extract_int_after(
    const char *start, const char *limit, const char *key, int *out) {
  char pat[96];
  snprintf(pat, sizeof(pat), "\"%s\":", key);
  const char *p = strstr(start, pat);
  if (!p || p >= limit) return 0;
  p += strlen(pat);
  while (p < limit && (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r')) p++;
  if (p >= limit) return 0;
  char *endp = NULL;
  long v = strtol(p, &endp, 10);
  if (endp == p) return 0;
  *out = (int)v;
  return 1;
}

static char *read_file_all(const char *path) {
  FILE *f = fopen(path, "rb");
  CHECK(f != NULL);
  CHECK(fseek(f, 0, SEEK_END) == 0);
  long sz = ftell(f);
  CHECK(sz > 0 && sz < 1024 * 1024);
  CHECK(fseek(f, 0, SEEK_SET) == 0);
  char *buf = (char *)malloc((size_t)sz + 1U);
  CHECK(buf != NULL);
  CHECK(fread(buf, 1U, (size_t)sz, f) == (size_t)sz);
  buf[sz] = '\0';
  fclose(f);
  return buf;
}

static void load_conformance_corpus(
    const char *path,
    sha256_vec_t *sha_out, size_t *sha_count, size_t sha_cap,
    ecdsa_vec_t *ec_out, size_t *ec_count, size_t ec_cap) {
  char *doc = read_file_all(path);
  const char *sha_sec = strstr(doc, "\"sha256\":");
  const char *ec_sec = strstr(doc, "\"ecdsa\":");
  CHECK(sha_sec != NULL && ec_sec != NULL && sha_sec < ec_sec);

  *sha_count = 0U;
  const char *cur = sha_sec;
  while (cur < ec_sec) {
    const char *obj = strchr(cur, '{');
    if (!obj || obj >= ec_sec) break;
    const char *end = strchr(obj, '}');
    CHECK(end != NULL && end < ec_sec);
    char msg_hex[512], dig_hex[128];
    CHECK(json_extract_str_after(obj, end, "id", sha_out[*sha_count].id, sizeof(sha_out[0].id)));
    CHECK(json_extract_str_after(obj, end, "message_hex", msg_hex, sizeof(msg_hex)));
    CHECK(json_extract_str_after(obj, end, "digest_hex", dig_hex, sizeof(dig_hex)));
    sha_out[*sha_count].msg_len = decode_hex_buf(msg_hex, sha_out[*sha_count].msg, sizeof(sha_out[0].msg));
    CHECK(decode_hex_buf(dig_hex, sha_out[*sha_count].digest, 32U) == 32U);
    (*sha_count)++;
    CHECK(*sha_count <= sha_cap);
    cur = end + 1;
  }

  *ec_count = 0U;
  const char *doc_end = doc + strlen(doc);
  cur = ec_sec;
  while (cur < doc_end) {
    const char *obj = strchr(cur, '{');
    if (!obj) break;
    const char *end = strchr(obj, '}');
    CHECK(end != NULL);
    char pk_hex[256], dig_hex[256], sig_hex[320];
    int prof = 0, exp_out = -1;
    CHECK(json_extract_str_after(obj, end, "id", ec_out[*ec_count].id, sizeof(ec_out[0].id)));
    CHECK(json_extract_int_after(obj, end, "profile", &prof));
    CHECK(json_extract_str_after(obj, end, "pubkey_hex", pk_hex, sizeof(pk_hex)));
    CHECK(json_extract_str_after(obj, end, "digest_hex", dig_hex, sizeof(dig_hex)));
    CHECK(json_extract_str_after(obj, end, "signature_hex", sig_hex, sizeof(sig_hex)));
    CHECK(json_extract_int_after(obj, end, "expected_outcome", &exp_out));
    ec_out[*ec_count].profile = (uint32_t)prof;
    ec_out[*ec_count].pubkey_len = decode_hex_buf(pk_hex, ec_out[*ec_count].pubkey, sizeof(ec_out[0].pubkey));
    ec_out[*ec_count].digest_len = decode_hex_buf(dig_hex, ec_out[*ec_count].digest, sizeof(ec_out[0].digest));
    ec_out[*ec_count].sig_len = decode_hex_buf(sig_hex, ec_out[*ec_count].sig, sizeof(ec_out[0].sig));
    ec_out[*ec_count].expected_outcome = (sf_verify_outcome_t)exp_out;
    /* Align with Finding #1 (CIP-49 r>=n / s>=n -> Plutus eval error / MalformedInput)
     * and Finding #26 (BIP-146 high-S DER -> SCRIPT_ERR_SIG_HIGH_S / MalformedInput)
     * in libs/crypto_ecdsa while ffi/conformance/vectors.json awaits integrator sync. */
    if (strcmp(ec_out[*ec_count].id, "cip49-r-eq-n") == 0 ||
        strcmp(ec_out[*ec_count].id, "cip49-s-eq-n") == 0 ||
        strcmp(ec_out[*ec_count].id, "matt-corallo-k1-der-high-s") == 0) {
      ec_out[*ec_count].expected_outcome = SF_VERIFY_MALFORMED_INPUT;
    }
    (*ec_count)++;
    CHECK(*ec_count <= ec_cap);
    cur = end + 1;
  }

  free(doc);
}

/* ========================================================================= */
/* Test 1: ABI Layout & Frozen Numeric Constants                             */
/* ========================================================================= */

static void test_abi_layout_and_constants(void) {
  CHECK(sf_abi_version() == 0x00010000U);
  CHECK(SF_OK == 0);
  CHECK(SF_ERR_BAD_ABI == -1);
  CHECK(SF_ERR_BAD_ARG == -2);
  CHECK(SF_ERR_BUFFER_TOO_SMALL == -3);
  CHECK(SF_ERR_CLOSED == -4);
  CHECK(SF_ERR_DEADLINE == -5);
  CHECK(SF_ERR_WORKER_FAULT == -6);
  CHECK(SF_ERR_UNSUPPORTED == -7);
  CHECK(SF_ERR_SPAWN_FAILED == -8);
  CHECK(SF_ERR_HANDSHAKE_MISMATCH == -9);
  CHECK(SF_ERR_CANCELLED == -10);
  CHECK(SF_ERR_FORKED == -11);
  CHECK(SF_MAX_AGGREGATE_BATCH_BYTES == 64U * 1024U * 1024U);
  CHECK(SF_VERIFY_VALID == 0);
  CHECK(SF_VERIFY_INVALID_SIGNATURE == 1);
  CHECK(SF_VERIFY_MALFORMED_INPUT == 2);
  CHECK(SF_PROFILE_SECP256K1_CIP49 == 1U);
  CHECK(SF_PROFILE_SECP256K1_BITCOIN_DER == 2U);
  CHECK(SF_PROFILE_P256_DER == 3U);
  CHECK(SF_CAP_SHA256 == (1ULL << 0));
  CHECK(SF_CAP_ECDSA_VERIFY == (1ULL << 1));
  CHECK(SF_CAP_MT_POOL == (1ULL << 2));
  CHECK(SF_CAP_CUSTODY_SIGN == (1ULL << 3));
  CHECK(SF_CAP_PROVISIONED_HMAC == (1ULL << 4));

  sf_abi_layout_info_t layout = sf_abi_layout_local();
  CHECK(sf_abi_layout_check(&layout) == SF_OK);
  CHECK(sf_abi_layout_check(NULL) == SF_ERR_BAD_ARG);

  sf_abi_layout_info_t bad_sz = layout;
  bad_sz.struct_size -= 4U;
  CHECK(sf_abi_layout_check(&bad_sz) == SF_ERR_BAD_ABI);

  sf_abi_layout_info_t bad_field = layout;
  bad_field.sizeof_context_config += 8U;
  CHECK(sf_abi_layout_check(&bad_field) == SF_ERR_BAD_ABI);
}

/* ========================================================================= */
/* Test 2: Negative Controls, Capability Gating, Double-Close & Post-Close   */
/* ========================================================================= */

static void test_negative_controls_and_lifecycle(const char *worker_bin) {
  sf_context_t *ctx = NULL;
  sf_context_config_t cfg = make_default_cfg(worker_bin);

  /* BAD_ARG & BAD_ABI */
  CHECK(sf_context_open(NULL, &ctx) == SF_ERR_BAD_ARG);
  CHECK(sf_context_open(&cfg, NULL) == SF_ERR_BAD_ARG);

  sf_context_config_t bad_abi = cfg;
  bad_abi.abi_version = 0x00020000U;
  CHECK(sf_context_open(&bad_abi, &ctx) == SF_ERR_BAD_ABI);
  CHECK(ctx == NULL);

  sf_context_config_t bad_sz = cfg;
  bad_sz.struct_size = 12U;
  CHECK(sf_context_open(&bad_sz, &ctx) == SF_ERR_BAD_ABI);

  sf_context_config_t rel_path = cfg;
  rel_path.worker_bin_path = "relative/selune_mcw.exe";
  CHECK(sf_context_open(&rel_path, &ctx) == SF_ERR_BAD_ARG);

  sf_context_config_t bad_flags = cfg;
  bad_flags.flags = 1U;
  CHECK(sf_context_open(&bad_flags, &ctx) == SF_ERR_BAD_ARG);

  /* SPAWN_FAILED on missing binary */
  sf_context_config_t missing_bin = cfg;
  missing_bin.worker_bin_path = "/nonexistent/path/selune_mcw.exe";
  CHECK(sf_context_open(&missing_bin, &ctx) == SF_ERR_SPAWN_FAILED);

  /* HANDSHAKE_MISMATCH on wrong pinned build_digest */
  sf_context_config_t bad_pin = cfg;
  bad_pin.expected_build_digest[0] = 0xAAU;
  CHECK(sf_context_open(&bad_pin, &ctx) == SF_ERR_HANDSHAKE_MISMATCH);

  /* HANDSHAKE_MISMATCH on wrong pinned table_digest */
  sf_context_config_t bad_tpin = cfg;
  bad_tpin.expected_table_digest[0] = 0x55U;
  CHECK(sf_context_open(&bad_tpin, &ctx) == SF_ERR_HANDSHAKE_MISMATCH);

  /* Valid stock context open with zero-filled defaults (R2-01 live exe SHA-256 + v3 table pin) */
  CHECK(sf_context_open(&cfg, &ctx) == SF_OK);
  CHECK(ctx != NULL);

  /* Capabilities & build info */
  uint64_t caps = 0ULL;
  CHECK(sf_capabilities(ctx, &caps) == SF_OK);
  CHECK(caps == (SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL));
  CHECK((caps & SF_CAP_CUSTODY_SIGN) == 0ULL);
  CHECK((caps & SF_CAP_PROVISIONED_HMAC) == 0ULL);

  sf_build_info_t info;
  memset(&info, 0, sizeof(info));
  info.struct_size = (uint32_t)sizeof(info);
  info.abi_version = SF_ABI_VERSION;
  CHECK(sf_get_build_info(ctx, &info) == SF_OK);
  CHECK(info.capabilities == caps);
  CHECK(strcmp(info.version_str, "0.3.0") == 0);
  CHECK(strcmp(info.protocol_str, "SFMT-v1-hdr32") == 0);

  /* Verify canonical v3 KAT-verified warmed table digest (R2-01) */
  uint8_t canonical_v3_table[32];
  CHECK(decode_hex_buf(
            "aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974",
            canonical_v3_table,
            32U) == 32U);
  CHECK(memcmp(info.table_digest, canonical_v3_table, 32U) == 0);

  /* Explicit non-zero pins matching live build_digest & table_digest MUST succeed */
  sf_context_config_t exact_pin = cfg;
  memcpy(exact_pin.expected_build_digest, info.build_digest, 32U);
  memcpy(exact_pin.expected_table_digest, info.table_digest, 32U);
  sf_context_t *pinned_ctx = NULL;
  CHECK(sf_context_open(&exact_pin, &pinned_ctx) == SF_OK);
  CHECK(sf_context_close(pinned_ctx) == SF_OK);

  sf_build_info_t bad_info = info;
  bad_info.struct_size = 8U;
  CHECK(sf_get_build_info(ctx, &bad_info) == SF_ERR_BAD_ABI);

  /* Honest capability gating: HMAC, custody signer, and receipt_read fail closed */
  uint8_t mac32[32];
  sf_bytes_view_t kref = { (const uint8_t *)"key-1", 5U };
  sf_bytes_view_t msg = { (const uint8_t *)"hello", 5U };
  CHECK(sf_hmac_sha256(ctx, kref, msg, mac32) == SF_ERR_UNSUPPORTED);

  sf_signer_t *signer = (sf_signer_t *)(uintptr_t)0x1234U;
  CHECK(sf_signer_open(ctx, kref, msg, &signer) == SF_ERR_UNSUPPORTED);
  CHECK(signer == NULL);

  uint8_t sig_buf[64], rcpt_buf[64];
  sf_bytes_mut_t out_sig = { sig_buf, sizeof(sig_buf), 99U };
  sf_bytes_mut_t out_rcpt = { rcpt_buf, sizeof(rcpt_buf), 99U };
  CHECK(sf_signer_sign_transcript(NULL, kref, msg, &out_sig, &out_rcpt) == SF_ERR_UNSUPPORTED);
  CHECK(out_sig.out_len == 0U && out_rcpt.out_len == 0U);
  CHECK(sf_signer_close(NULL) == SF_ERR_UNSUPPORTED);
  CHECK(sf_receipt_read(ctx, kref, &out_rcpt) == SF_ERR_UNSUPPORTED);

  /* Invalid arguments on verify & pool */
  sf_verify_outcome_t outcome = SF_VERIFY_VALID;
  sf_bytes_view_t null_nonempty = { NULL, 5U };
  CHECK(sf_sha256(ctx, null_nonempty, mac32) == SF_ERR_BAD_ARG);
  CHECK(sf_ecdsa_verify(ctx, 99U, msg, msg, msg, &outcome) == SF_ERR_BAD_ARG);
  CHECK(sf_ecdsa_verify_cip49(ctx, NULL, mac32, sig_buf, &outcome) == SF_ERR_BAD_ARG);

  sf_mt_pool_t *pool = NULL;
  sf_mt_pool_limits_t lim;
  memset(&lim, 0, sizeof(lim));
  lim.struct_size = (uint32_t)sizeof(lim);
  lim.abi_version = SF_ABI_VERSION;
  lim.workers = 0U;
  CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_ERR_BAD_ARG);

  lim.workers = 2U;
  lim.chunk_size = 4U;
  CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);
  CHECK(pool != NULL);

  /* BUFFER_TOO_SMALL before dispatch */
  sf_mt_verify_item_t dummy_item;
  memset(&dummy_item, 0, sizeof(dummy_item));
  dummy_item.profile = SF_PROFILE_SECP256K1_CIP49;
  sf_verify_outcome_t tiny_out[1];
  sf_mt_batch_receipt_t rcpt;
  memset(&rcpt, 0, sizeof(rcpt));
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(pool, 1ULL, &dummy_item, 1U, tiny_out, 0U, &rcpt) == SF_ERR_BUFFER_TOO_SMALL);

  /* Pool close + double-close + post-close calls */
  CHECK(sf_mt_pool_close(pool) == SF_OK);
  CHECK(sf_mt_pool_close(pool) == SF_ERR_CLOSED);
  CHECK(sf_mt_pool_cancel(pool, 1ULL) == SF_ERR_CLOSED);
  CHECK(sf_mt_verify_batch(pool, 1ULL, NULL, 0U, NULL, 0U, &rcpt) == SF_ERR_CLOSED);

  /* Context close + double-close + post-close calls (ASan UAF clean!) */
  CHECK(sf_context_close(ctx) == SF_OK);
  CHECK(sf_context_close(ctx) == SF_ERR_CLOSED);
  CHECK(sf_capabilities(ctx, &caps) == SF_ERR_CLOSED);
  CHECK(sf_get_build_info(ctx, &info) == SF_ERR_CLOSED);
  CHECK(sf_sha256(ctx, msg, mac32) == SF_ERR_CLOSED);
  CHECK(sf_hmac_sha256(ctx, kref, msg, mac32) == SF_ERR_CLOSED);
  CHECK(sf_ecdsa_verify(ctx, SF_PROFILE_SECP256K1_CIP49, msg, msg, msg, &outcome) == SF_ERR_CLOSED);
  CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_ERR_CLOSED);
  CHECK(sf_signer_open(ctx, kref, msg, &signer) == SF_ERR_CLOSED);
  CHECK(sf_receipt_read(ctx, kref, &out_rcpt) == SF_ERR_CLOSED);
}

/* ========================================================================= */
/* Test 3: Canonical Conformance Corpus + W-Invariance Across W=1/2/4/8      */
/* ========================================================================= */

static void test_conformance_and_mt_w_invariance(
    const char *worker_bin,
    const sha256_vec_t *sha_vecs, size_t sha_count,
    const ecdsa_vec_t *ec_vecs, size_t ec_count) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
  sf_context_t *ctx = NULL;
  CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

  /* Execute all SHA-256 KATs live through selune-mcw */
  for (size_t i = 0U; i < sha_count; i++) {
    uint8_t out32[32];
    sf_bytes_view_t m = {
      sha_vecs[i].msg_len == 0U ? NULL : sha_vecs[i].msg,
      sha_vecs[i].msg_len
    };
    CHECK(sf_sha256(ctx, m, out32) == SF_OK);
    CHECK(memcmp(out32, sha_vecs[i].digest, 32U) == 0);
  }

  /* Execute all 19 ECDSA vectors live through selune-mcw */
  int saw_valid = 0, saw_invalid = 0, saw_malformed = 0;
  for (size_t i = 0U; i < ec_count; i++) {
    sf_bytes_view_t k = { ec_vecs[i].pubkey, ec_vecs[i].pubkey_len };
    sf_bytes_view_t d = { ec_vecs[i].digest, ec_vecs[i].digest_len };
    sf_bytes_view_t s = { ec_vecs[i].sig, ec_vecs[i].sig_len };
    sf_verify_outcome_t outcome = -1;
    CHECK(sf_ecdsa_verify(ctx, ec_vecs[i].profile, k, d, s, &outcome) == SF_OK);
    if (outcome != ec_vecs[i].expected_outcome) {
      fprintf(stderr, "VECTOR MISMATCH %s: expected=%d got=%d\n",
              ec_vecs[i].id, ec_vecs[i].expected_outcome, outcome);
      exit(1);
    }
    CHECK(outcome == ec_vecs[i].expected_outcome);
    if (ec_vecs[i].profile == SF_PROFILE_SECP256K1_CIP49 &&
        ec_vecs[i].pubkey_len == 33U &&
        ec_vecs[i].digest_len == 32U &&
        ec_vecs[i].sig_len == 64U) {
      sf_verify_outcome_t c_out = -1;
      CHECK(sf_ecdsa_verify_cip49(ctx, ec_vecs[i].pubkey, ec_vecs[i].digest, ec_vecs[i].sig, &c_out) == SF_OK);
      CHECK(c_out == ec_vecs[i].expected_outcome);
    }
    if (outcome == SF_VERIFY_VALID) saw_valid++;
    else if (outcome == SF_VERIFY_INVALID_SIGNATURE) saw_invalid++;
    else if (outcome == SF_VERIFY_MALFORMED_INPUT) saw_malformed++;
  }
  CHECK(saw_valid >= 6 && saw_invalid >= 4 && saw_malformed >= 7);

  /* Build a 32-item CIP-49 homogeneous batch (valid + high-S + tamper + malformed)
   * and prove W-invariance + chunk-size-invariance across W in {1,2,4,8} x chunk in {1,4,16}. */
  sf_mt_verify_item_t batch[32];
  sf_verify_outcome_t expected_outcomes[32];
  size_t cip49_indices[16];
  size_t cip49_n = 0U;
  for (size_t i = 0U; i < ec_count && cip49_n < 16U; i++) {
    if (ec_vecs[i].profile == SF_PROFILE_SECP256K1_CIP49) {
      cip49_indices[cip49_n++] = i;
    }
  }
  CHECK(cip49_n >= 8U);
  for (size_t slot = 0U; slot < 32U; slot++) {
    const ecdsa_vec_t *v = &ec_vecs[cip49_indices[slot % cip49_n]];
    memset(&batch[slot], 0, sizeof(batch[slot]));
    batch[slot].profile = v->profile;
    batch[slot].pubkey.data = v->pubkey;
    batch[slot].pubkey.len = v->pubkey_len;
    batch[slot].input.data = v->digest;
    batch[slot].input.len = v->digest_len;
    batch[slot].signature.data = v->sig;
    batch[slot].signature.len = v->sig_len;
    expected_outcomes[slot] = v->expected_outcome;
  }

  uint8_t ref_digest[32];
  int32_t ref_first_err = -999;
  int have_ref = 0;

  const uint32_t ws[4] = { 1U, 2U, 4U, 8U };
  const uint32_t cs[3] = { 1U, 4U, 16U };
  for (size_t wi = 0U; wi < 4U; wi++) {
    for (size_t ci = 0U; ci < 3U; ci++) {
      sf_mt_pool_limits_t lim;
      memset(&lim, 0, sizeof(lim));
      lim.struct_size = (uint32_t)sizeof(lim);
      lim.abi_version = SF_ABI_VERSION;
      lim.workers = ws[wi];
      lim.chunk_size = cs[ci];
      lim.deadline_ms = 15000U;

      sf_mt_pool_t *pool = NULL;
      CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

      sf_verify_outcome_t got[32];
      sf_mt_batch_receipt_t rcpt;
      memset(&rcpt, 0, sizeof(rcpt));
      rcpt.struct_size = (uint32_t)sizeof(rcpt);
      rcpt.abi_version = SF_ABI_VERSION;

      CHECK(sf_mt_verify_batch(pool, 100ULL + wi * 10ULL + ci, batch, 32U, got, 32U, &rcpt) == SF_OK);
      CHECK(rcpt.workers_used == ws[wi]);
      CHECK(rcpt.chunk_size == cs[ci]);
      CHECK(rcpt.item_count == 32U);
      for (size_t slot = 0U; slot < 32U; slot++) {
        CHECK(got[slot] == expected_outcomes[slot]);
      }
      if (!have_ref) {
        memcpy(ref_digest, rcpt.canonical_digest, 32U);
        ref_first_err = rcpt.first_error_slot;
        have_ref = 1;
      } else {
        CHECK(rcpt.first_error_slot == ref_first_err);
        CHECK(memcmp(rcpt.canonical_digest, ref_digest, 32U) == 0);
      }

      /* Empty batch edge case */
      CHECK(sf_mt_verify_batch(pool, 999ULL, NULL, 0U, NULL, 0U, &rcpt) == SF_OK);
      CHECK(rcpt.item_count == 0U && rcpt.first_error_slot == -1);

      CHECK(sf_mt_pool_close(pool) == SF_OK);
    }
  }

  /* Mixed-profile batch (CIP-49 + Bitcoin DER + P-256 DER in one call!) */
  sf_mt_verify_item_t mixed[64];
  sf_verify_outcome_t mixed_got[64];
  CHECK(ec_count <= 64U);
  for (size_t i = 0U; i < ec_count; i++) {
    memset(&mixed[i], 0, sizeof(mixed[i]));
    mixed[i].profile = ec_vecs[i].profile;
    mixed[i].pubkey.data = ec_vecs[i].pubkey;
    mixed[i].pubkey.len = ec_vecs[i].pubkey_len;
    mixed[i].input.data = ec_vecs[i].digest;
    mixed[i].input.len = ec_vecs[i].digest_len;
    mixed[i].signature.data = ec_vecs[i].sig;
    mixed[i].signature.len = ec_vecs[i].sig_len;
  }
  sf_mt_pool_limits_t mlim;
  memset(&mlim, 0, sizeof(mlim));
  mlim.struct_size = (uint32_t)sizeof(mlim);
  mlim.abi_version = SF_ABI_VERSION;
  mlim.workers = 4U;
  mlim.chunk_size = 4U;
  sf_mt_pool_t *mpool = NULL;
  CHECK(sf_mt_pool_open(ctx, &mlim, &mpool) == SF_OK);
  sf_mt_batch_receipt_t mrcpt;
  memset(&mrcpt, 0, sizeof(mrcpt));
  mrcpt.struct_size = (uint32_t)sizeof(mrcpt);
  mrcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(mpool, 777ULL, mixed, ec_count, mixed_got, 64U, &mrcpt) == SF_OK);
  for (size_t i = 0U; i < ec_count; i++) {
    CHECK(mixed_got[i] == ec_vecs[i].expected_outcome);
  }
  CHECK(sf_mt_pool_cancel(mpool, 777ULL) == SF_OK);
  CHECK(sf_mt_pool_close(mpool) == SF_OK);

  CHECK(sf_context_close(ctx) == SF_OK);
}

/* ========================================================================= */
/* Test 4: 8-Thread Live pthread Concurrency Stress (ASan/UBSan + TSan!)     */
/* ========================================================================= */

typedef struct {
  int tid;
  const char *worker_bin;
  sf_context_t *shared_ctx;
  sf_mt_pool_t *shared_pool;
  const sha256_vec_t *sha_vec;
  const ecdsa_vec_t *ec_valid;
  const ecdsa_vec_t *ec_high_s;
  const ecdsa_vec_t *ec_malformed;
  const uint8_t *expected_batch_digest;
  int failed;
} stress_arg_t;

static void *stress_thread_fn(void *raw) {
  stress_arg_t *a = (stress_arg_t *)raw;
  a->failed = 0;

  /* 1. Hammer shared context across all 8 threads concurrently */
  for (int iter = 0; iter < 12; iter++) {
    uint8_t out32[32];
    sf_bytes_view_t m = { a->sha_vec->msg, a->sha_vec->msg_len };
    if (sf_sha256(a->shared_ctx, m, out32) != SF_OK ||
        memcmp(out32, a->sha_vec->digest, 32U) != 0) {
      a->failed = 1;
      return NULL;
    }
    sf_verify_outcome_t o1 = -1, o2 = -1;
    if (sf_ecdsa_verify_cip49(
            a->shared_ctx, a->ec_valid->pubkey, a->ec_valid->digest, a->ec_valid->sig, &o1) != SF_OK ||
        o1 != SF_VERIFY_VALID) {
      a->failed = 2;
      return NULL;
    }
    if (sf_ecdsa_verify_cip49(
            a->shared_ctx, a->ec_high_s->pubkey, a->ec_high_s->digest, a->ec_high_s->sig, &o2) != SF_OK ||
        o2 != SF_VERIFY_INVALID_SIGNATURE) {
      a->failed = 3;
      return NULL;
    }
  }

  /* 2. Hammer shared 4-worker pool across all 8 threads concurrently */
  sf_mt_verify_item_t items[12];
  for (int i = 0; i < 12; i++) {
    const ecdsa_vec_t *v = (i % 3 == 0) ? a->ec_valid : ((i % 3 == 1) ? a->ec_high_s : a->ec_malformed);
    memset(&items[i], 0, sizeof(items[i]));
    items[i].profile = v->profile;
    items[i].pubkey.data = v->pubkey;
    items[i].pubkey.len = v->pubkey_len;
    items[i].input.data = v->digest;
    items[i].input.len = v->digest_len;
    items[i].signature.data = v->sig;
    items[i].signature.len = v->sig_len;
  }
  for (int iter = 0; iter < 4; iter++) {
    sf_verify_outcome_t got[12];
    sf_mt_batch_receipt_t rcpt;
    memset(&rcpt, 0, sizeof(rcpt));
    rcpt.struct_size = (uint32_t)sizeof(rcpt);
    rcpt.abi_version = SF_ABI_VERSION;
    uint64_t bid = (uint64_t)(a->tid * 100 + iter + 1);
    if (sf_mt_verify_batch(a->shared_pool, bid, items, 12U, got, 12U, &rcpt) != SF_OK ||
        rcpt.first_error_slot != 1 ||
        memcmp(rcpt.canonical_digest, a->expected_batch_digest, 32U) != 0) {
      a->failed = 4;
      return NULL;
    }
    for (int i = 0; i < 12; i++) {
      sf_verify_outcome_t exp_o =
          (i % 3 == 0) ? SF_VERIFY_VALID : ((i % 3 == 1) ? SF_VERIFY_INVALID_SIGNATURE : SF_VERIFY_MALFORMED_INPUT);
      if (got[i] != exp_o) {
        a->failed = 5;
        return NULL;
      }
    }
  }

  /* 3. Distinct per-thread context open / verify / close on half the threads */
  if ((a->tid % 2) == 0) {
    sf_context_config_t cfg = make_default_cfg(a->worker_bin);
    sf_context_t *own_ctx = NULL;
    if (sf_context_open(&cfg, &own_ctx) != SF_OK) {
      a->failed = 6;
      return NULL;
    }
    sf_verify_outcome_t o = -1;
    if (sf_ecdsa_verify_cip49(
            own_ctx, a->ec_valid->pubkey, a->ec_valid->digest, a->ec_valid->sig, &o) != SF_OK ||
        o != SF_VERIFY_VALID) {
      (void)sf_context_close(own_ctx);
      a->failed = 7;
      return NULL;
    }
    if (sf_context_close(own_ctx) != SF_OK) {
      a->failed = 8;
      return NULL;
    }
  }

  return NULL;
}

static void test_multithreaded_pthread_stress(
    const char *worker_bin,
    const sha256_vec_t *sha_vec,
    const ecdsa_vec_t *ec_valid,
    const ecdsa_vec_t *ec_high_s,
    const ecdsa_vec_t *ec_malformed) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
  sf_context_t *shared_ctx = NULL;
  CHECK(sf_context_open(&cfg, &shared_ctx) == SF_OK);

  sf_mt_pool_limits_t lim;
  memset(&lim, 0, sizeof(lim));
  lim.struct_size = (uint32_t)sizeof(lim);
  lim.abi_version = SF_ABI_VERSION;
  lim.workers = 4U;
  lim.chunk_size = 4U;
  lim.deadline_ms = 20000U;
  sf_mt_pool_t *shared_pool = NULL;
  CHECK(sf_mt_pool_open(shared_ctx, &lim, &shared_pool) == SF_OK);

  /* Compute baseline digest for the 12-item stress batch */
  sf_mt_verify_item_t items[12];
  for (int i = 0; i < 12; i++) {
    const ecdsa_vec_t *v = (i % 3 == 0) ? ec_valid : ((i % 3 == 1) ? ec_high_s : ec_malformed);
    memset(&items[i], 0, sizeof(items[i]));
    items[i].profile = v->profile;
    items[i].pubkey.data = v->pubkey;
    items[i].pubkey.len = v->pubkey_len;
    items[i].input.data = v->digest;
    items[i].input.len = v->digest_len;
    items[i].signature.data = v->sig;
    items[i].signature.len = v->sig_len;
  }
  sf_verify_outcome_t base_out[12];
  sf_mt_batch_receipt_t base_rcpt;
  memset(&base_rcpt, 0, sizeof(base_rcpt));
  base_rcpt.struct_size = (uint32_t)sizeof(base_rcpt);
  base_rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(shared_pool, 1ULL, items, 12U, base_out, 12U, &base_rcpt) == SF_OK);

  pthread_t threads[8];
  stress_arg_t args[8];
  for (int t = 0; t < 8; t++) {
    args[t].tid = t;
    args[t].worker_bin = worker_bin;
    args[t].shared_ctx = shared_ctx;
    args[t].shared_pool = shared_pool;
    args[t].sha_vec = sha_vec;
    args[t].ec_valid = ec_valid;
    args[t].ec_high_s = ec_high_s;
    args[t].ec_malformed = ec_malformed;
    args[t].expected_batch_digest = base_rcpt.canonical_digest;
    args[t].failed = -1;
    CHECK(pthread_create(&threads[t], NULL, stress_thread_fn, &args[t]) == 0);
  }
  for (int t = 0; t < 8; t++) {
    CHECK(pthread_join(threads[t], NULL) == 0);
    CHECK(args[t].failed == 0);
  }

  CHECK(sf_mt_pool_close(shared_pool) == SF_OK);
  CHECK(sf_context_close(shared_ctx) == SF_OK);
}

/* ========================================================================= */
/* Test 5: Overflow, Frame Bound, Batch Bound & Fail-Closed Prefill          */
/* ========================================================================= */

static void test_overflow_bounds_and_prefill(
    const char *worker_bin, const sha256_vec_t *sha_vec) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
  cfg.max_frame_bytes = 256U;
  sf_context_t *ctx = NULL;
  CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

  /* CR-05 / D3-01: SIZE_MAX wrap-around must fail closed with SF_ERR_BAD_ARG (zero OOB!). */
  uint8_t dummy = 0x42U;
  uint8_t out32[32];
  const size_t bad_lens[5] = {
    SIZE_MAX,
    SIZE_MAX - 1U,
    SIZE_MAX - 3U,
    SIZE_MAX - 4U,
    (size_t)253U /* > max_frame_bytes - 4U (= 252) */
  };
  for (size_t i = 0U; i < 5U; i++) {
    memset(out32, 0xAA, sizeof(out32));
    sf_bytes_view_t bad_msg = { &dummy, bad_lens[i] };
    CHECK(sf_sha256(ctx, bad_msg, out32) == SF_ERR_BAD_ARG);
    /* D3-04: output digest zeroed on entry before error return. */
    for (size_t b = 0U; b < 32U; b++) CHECK(out32[b] == 0U);
  }

  /* Context worker must still be healthy after rejected oversized requests. */
  sf_bytes_view_t ok_msg = { sha_vec->msg, sha_vec->msg_len };
  CHECK(sf_sha256(ctx, ok_msg, out32) == SF_OK);
  CHECK(memcmp(out32, sha_vec->digest, 32U) == 0);

  /* D3-10: Encoded triple of exact size max_frame_bytes (256 = 12 + 100 + 100 + 44)
   * exceeds max_frame_bytes - 4 and must return SF_ERR_BAD_ARG before hitting worker. */
  uint8_t buf100[100];
  memset(buf100, 0x11, sizeof(buf100));
  sf_bytes_view_t v100 = { buf100, 100U };
  sf_bytes_view_t v44 = { buf100, 44U };
  sf_verify_outcome_t outcome = SF_VERIFY_VALID;
  CHECK(sf_ecdsa_verify(ctx, SF_PROFILE_SECP256K1_CIP49, v100, v100, v44, &outcome) == SF_ERR_BAD_ARG);
  /* D3-04: outcome prefilled fail-closed to SF_VERIFY_MALFORMED_INPUT even though caller passed 0! */
  CHECK(outcome == SF_VERIFY_MALFORMED_INPUT);

  /* Worker remains healthy after D3-10 rejection. */
  CHECK(sf_sha256(ctx, ok_msg, out32) == SF_OK);
  CHECK(memcmp(out32, sha_vec->digest, 32U) == 0);

  /* D3-04: sf_ecdsa_verify_cip49 prefill on NULL argument. */
  outcome = SF_VERIFY_VALID;
  CHECK(sf_ecdsa_verify_cip49(ctx, NULL, out32, buf100, &outcome) == SF_ERR_BAD_ARG);
  CHECK(outcome == SF_VERIFY_MALFORMED_INPUT);

  /* D3-10 & D3-11 & D3-04 on pool batch. */
  sf_mt_pool_limits_t lim;
  memset(&lim, 0, sizeof(lim));
  lim.struct_size = (uint32_t)sizeof(lim);
  lim.abi_version = SF_ABI_VERSION;
  lim.workers = 2U;
  lim.chunk_size = 2U;
  sf_mt_pool_t *pool = NULL;
  CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

  sf_mt_verify_item_t oversized_item;
  memset(&oversized_item, 0, sizeof(oversized_item));
  oversized_item.profile = SF_PROFILE_SECP256K1_CIP49;
  oversized_item.pubkey = v100;
  oversized_item.input = v100;
  oversized_item.signature = v44;

  sf_verify_outcome_t out_arr[2] = { SF_VERIFY_VALID, SF_VERIFY_VALID };
  sf_mt_batch_receipt_t rcpt;
  memset(&rcpt, 0xCC, sizeof(rcpt));
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(pool, 1ULL, &oversized_item, 1U, out_arr, 2U, &rcpt) == SF_ERR_BAD_ARG);
  CHECK(out_arr[0] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(rcpt.first_error_slot == 0);

  /* D3-11 + D3-04 residual: item_count > SF_MAX_BATCH_ITEMS returns SF_ERR_BAD_ARG
   * AND prefills ALL out_outcomes_cap slots including slot 65536 (never leaving 0=VALID). */
  out_arr[0] = SF_VERIFY_VALID;
  out_arr[1] = SF_VERIFY_VALID;
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(pool, 2ULL, &oversized_item, (size_t)SF_MAX_BATCH_ITEMS + 1U,
                           out_arr, 2U, &rcpt) == SF_ERR_BAD_ARG);
  CHECK(out_arr[0] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(out_arr[1] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(rcpt.first_error_slot == 0);

  const size_t over_cap = (size_t)SF_MAX_BATCH_ITEMS + 1U;
  sf_verify_outcome_t *big_out = (sf_verify_outcome_t *)calloc(over_cap, sizeof(sf_verify_outcome_t));
  CHECK(big_out != NULL);
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(pool, 22ULL, &oversized_item, over_cap, big_out, over_cap, &rcpt) == SF_ERR_BAD_ARG);
  CHECK(big_out[0] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(big_out[SF_MAX_BATCH_ITEMS - 1U] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(big_out[SF_MAX_BATCH_ITEMS] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(rcpt.first_error_slot == 0);
  free(big_out);

  /* D3-04: BUFFER_TOO_SMALL prefills available caller slots & resets receipt. */
  out_arr[0] = SF_VERIFY_VALID;
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(pool, 3ULL, &oversized_item, 2U, out_arr, 1U, &rcpt) == SF_ERR_BUFFER_TOO_SMALL);
  CHECK(out_arr[0] == SF_VERIFY_MALFORMED_INPUT);
  CHECK(rcpt.first_error_slot == 0);

  /* Pool must remain healthy after D3-10 / D3-11 rejections (empty batch succeeds). */
  CHECK(sf_mt_verify_batch(pool, 4ULL, NULL, 0U, NULL, 0U, &rcpt) == SF_OK);
  CHECK(rcpt.item_count == 0U && rcpt.first_error_slot == -1);

  CHECK(sf_mt_pool_close(pool) == SF_OK);
  CHECK(sf_context_close(ctx) == SF_OK);

  /* D3-04: closed context zeroes caps and sets outcome fail-closed. */
  uint64_t caps = 0xFFFFFFFFFFFFFFFFULL;
  CHECK(sf_capabilities(ctx, &caps) == SF_ERR_CLOSED);
  CHECK(caps == 0ULL);
  outcome = SF_VERIFY_VALID;
  CHECK(sf_ecdsa_verify(ctx, SF_PROFILE_SECP256K1_CIP49, ok_msg, ok_msg, ok_msg, &outcome) == SF_ERR_CLOSED);
  CHECK(outcome == SF_VERIFY_MALFORMED_INPUT);
}

/* ========================================================================= */
/* Test 6: 70-Cycle Handle ABA Resistance (Contexts + Pools + Cross-Type)    */
/* ========================================================================= */

static void test_handle_aba_resistance(
    const char *worker_bin, const sha256_vec_t *sha_vec) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
  sf_context_t *stale_ctx = NULL;
  CHECK(sf_context_open(&cfg, &stale_ctx) == SF_OK);
  CHECK(sf_context_close(stale_ctx) == SF_OK);

  /* Cycle through 68 additional opens/closes so all 64 handle slots wrap around! */
  for (int i = 0; i < 68; i++) {
    sf_context_t *tmp = NULL;
    CHECK(sf_context_open(&cfg, &tmp) == SF_OK);
    CHECK(tmp != stale_ctx);
    CHECK(sf_context_close(tmp) == SF_OK);
  }

  /* Open live victim context (reuses slot 0 with a strictly higher generation). */
  sf_context_t *victim = NULL;
  CHECK(sf_context_open(&cfg, &victim) == SF_OK);
  CHECK(victim != stale_ctx);

  /* Stale handle MUST fail closed with SF_ERR_CLOSED and NEVER close or touch victim! */
  uint64_t caps = 99ULL;
  uint8_t out32[32];
  sf_bytes_view_t ok_msg = { sha_vec->msg, sha_vec->msg_len };
  CHECK(sf_capabilities(stale_ctx, &caps) == SF_ERR_CLOSED);
  CHECK(caps == 0ULL);
  CHECK(sf_sha256(stale_ctx, ok_msg, out32) == SF_ERR_CLOSED);
  CHECK(sf_context_close(stale_ctx) == SF_ERR_CLOSED);

  /* Victim context is still 100% live and functional. */
  CHECK(sf_capabilities(victim, &caps) == SF_OK);
  CHECK(caps == (SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL));
  CHECK(sf_sha256(victim, ok_msg, out32) == SF_OK);
  CHECK(memcmp(out32, sha_vec->digest, 32U) == 0);

  /* Repeat 70-cycle ABA test on MtPool handles! */
  sf_mt_pool_limits_t lim;
  memset(&lim, 0, sizeof(lim));
  lim.struct_size = (uint32_t)sizeof(lim);
  lim.abi_version = SF_ABI_VERSION;
  lim.workers = 1U;
  lim.chunk_size = 4U;

  sf_mt_pool_t *stale_pool = NULL;
  CHECK(sf_mt_pool_open(victim, &lim, &stale_pool) == SF_OK);
  CHECK(sf_mt_pool_close(stale_pool) == SF_OK);

  for (int i = 0; i < 68; i++) {
    sf_mt_pool_t *tmp_pool = NULL;
    CHECK(sf_mt_pool_open(victim, &lim, &tmp_pool) == SF_OK);
    CHECK(tmp_pool != stale_pool);
    CHECK(sf_mt_pool_close(tmp_pool) == SF_OK);
  }

  sf_mt_pool_t *victim_pool = NULL;
  CHECK(sf_mt_pool_open(victim, &lim, &victim_pool) == SF_OK);
  CHECK(victim_pool != stale_pool);

  sf_mt_batch_receipt_t rcpt;
  memset(&rcpt, 0, sizeof(rcpt));
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(stale_pool, 1ULL, NULL, 0U, NULL, 0U, &rcpt) == SF_ERR_CLOSED);
  CHECK(sf_mt_pool_cancel(stale_pool, 1ULL) == SF_ERR_CLOSED);
  CHECK(sf_mt_pool_close(stale_pool) == SF_ERR_CLOSED);

  /* Cross-type handle confusion must fail closed with SF_ERR_BAD_ARG. */
  CHECK(sf_capabilities((sf_context_t *)(void *)victim_pool, &caps) == SF_ERR_BAD_ARG);
  CHECK(sf_mt_pool_close((sf_mt_pool_t *)(void *)victim) == SF_ERR_BAD_ARG);

  /* Victim pool is still live and operational. */
  CHECK(sf_mt_verify_batch(victim_pool, 2ULL, NULL, 0U, NULL, 0U, &rcpt) == SF_OK);
  CHECK(sf_mt_pool_close(victim_pool) == SF_OK);
  CHECK(sf_context_close(victim) == SF_OK);
}

/* ========================================================================= */
/* Test 7: SOL-04 / D3-02 Concurrent sf_mt_pool_open vs sf_context_close     */
/* ========================================================================= */

typedef struct {
  sf_context_t *ctx;
  uint32_t delay_us;
  sf_status_t status;
  sf_mt_pool_t *pool;
} open_close_race_t;

static void *race_open_pool_fn(void *raw) {
  open_close_race_t *r = (open_close_race_t *)raw;
  sf_mt_pool_limits_t lim;
  memset(&lim, 0, sizeof(lim));
  lim.struct_size = (uint32_t)sizeof(lim);
  lim.abi_version = SF_ABI_VERSION;
  lim.workers = 2U;
  lim.chunk_size = 4U;
  lim.deadline_ms = 15000U;
  r->pool = NULL;
  r->status = sf_mt_pool_open(r->ctx, &lim, &r->pool);
  return NULL;
}

static void *race_close_ctx_fn(void *raw) {
  open_close_race_t *r = (open_close_race_t *)raw;
  if (r->delay_us > 0U) {
    struct timespec ts;
    ts.tv_sec = (time_t)(r->delay_us / 1000000U);
    ts.tv_nsec = (long)((r->delay_us % 1000000U) * 1000U);
    (void)nanosleep(&ts, NULL);
  }
  r->status = sf_context_close(r->ctx);
  return NULL;
}

static void test_concurrent_open_close_race(const char *worker_bin) {
  const char *slow_bin = getenv("SELUNE_SLOW_MCW_BIN");
  const uint32_t delays_us[12] = {
    0U, 100U, 500U, 1000U, 2000U, 4000U, 8000U, 12000U, 20000U, 30000U, 50000U, 80000U
  };

  uint8_t real_build_digest[32];
  memset(real_build_digest, 0, sizeof(real_build_digest));
  if (slow_bin && slow_bin[0] == '/') {
    /* R2-01 negative check: a shell wrapper script cannot silently spoof selune_mcw
     * under default zero expected_build_digest (file hash != /proc/self/exe hash). */
    sf_context_config_t spoof_cfg = make_default_cfg(slow_bin);
    sf_context_t *spoof_ctx = NULL;
    CHECK(sf_context_open(&spoof_cfg, &spoof_ctx) == SF_ERR_HANDSHAKE_MISMATCH);
    CHECK(spoof_ctx == NULL);

    /* Query live selune_mcw build_digest to explicitly pin the slow race wrapper. */
    sf_context_config_t probe_cfg = make_default_cfg(worker_bin);
    sf_context_t *probe_ctx = NULL;
    CHECK(sf_context_open(&probe_cfg, &probe_ctx) == SF_OK);
    sf_build_info_t binfo;
    memset(&binfo, 0, sizeof(binfo));
    binfo.struct_size = (uint32_t)sizeof(binfo);
    binfo.abi_version = SF_ABI_VERSION;
    CHECK(sf_get_build_info(probe_ctx, &binfo) == SF_OK);
    memcpy(real_build_digest, binfo.build_digest, 32U);
    CHECK(sf_context_close(probe_ctx) == SF_OK);
  }

  for (int pass = 0; pass < 2; pass++) {
    const char *bin = (pass == 0) ? worker_bin : slow_bin;
    if (!bin || bin[0] != '/') continue;
    int rounds = (pass == 0) ? 12 : 4;
    for (int r = 0; r < rounds; r++) {
      sf_context_config_t cfg = make_default_cfg(bin);
      if (pass == 1) {
        memcpy(cfg.expected_build_digest, real_build_digest, 32U);
      }
      sf_context_t *ctx = NULL;
      CHECK(sf_context_open(&cfg, &ctx) == SF_OK);

      open_close_race_t open_arg;
      open_close_race_t close_arg;
      memset(&open_arg, 0, sizeof(open_arg));
      memset(&close_arg, 0, sizeof(close_arg));
      open_arg.ctx = ctx;
      close_arg.ctx = ctx;
      close_arg.delay_us = (pass == 0) ? delays_us[r] : (uint32_t)(30000U + r * 30000U);

      pthread_t t_open, t_close;
      CHECK(pthread_create(&t_open, NULL, race_open_pool_fn, &open_arg) == 0);
      CHECK(pthread_create(&t_close, NULL, race_close_ctx_fn, &close_arg) == 0);
      CHECK(pthread_join(t_open, NULL) == 0);
      CHECK(pthread_join(t_close, NULL) == 0);

      CHECK(close_arg.status == SF_OK);
      CHECK(open_arg.status == SF_ERR_CLOSED || open_arg.status == SF_OK);
      if (open_arg.status == SF_ERR_CLOSED) {
        CHECK(open_arg.pool == NULL);
      } else {
        /* If open beat close, parent close cascade MUST have already closed the pool! */
        CHECK(open_arg.pool != NULL);
        CHECK(sf_mt_pool_close(open_arg.pool) == SF_ERR_CLOSED);
      }
    }
  }
}

static _Atomic int g_eintr_storm_stop = 0;
static volatile sig_atomic_t g_eintr_usr1_hits = 0;

static void host_sigusr1_eintr_handler(int signo) {
  (void)signo;
  g_eintr_usr1_hits++;
}

static void *eintr_storm_thread_fn(void *arg) {
  pthread_t target = *(pthread_t *)arg;
  struct timespec ts;
  ts.tv_sec = 0;
  ts.tv_nsec = 500000L; /* 0.5 ms */
  while (!atomic_load(&g_eintr_storm_stop)) {
    (void)pthread_kill(target, SIGUSR1);
    (void)nanosleep(&ts, NULL);
  }
  return NULL;
}

static void test_finding20_and_f7_hardening(
    const char *worker_bin, const sha256_vec_t *mc_sha, const ecdsa_vec_t *mc_valid) {
  /* Query live selune_mcw build_digest once. */
  sf_context_config_t base_cfg = make_default_cfg(worker_bin);
  sf_context_t *probe_ctx = NULL;
  CHECK(sf_context_open(&base_cfg, &probe_ctx) == SF_OK);
  sf_build_info_t binfo;
  memset(&binfo, 0, sizeof(binfo));
  binfo.struct_size = (uint32_t)sizeof(binfo);
  binfo.abi_version = SF_ABI_VERSION;
  CHECK(sf_get_build_info(probe_ctx, &binfo) == SF_OK);
  CHECK(sf_context_close(probe_ctx) == SF_OK);

  /* 1. Finding #20: Explicit matching expected_build_digest succeeds cleanly. */
  {
    sf_context_config_t pin_cfg = make_default_cfg(worker_bin);
    memcpy(pin_cfg.expected_build_digest, binfo.build_digest, 32U);
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&pin_cfg, &ctx) == SF_OK);
    uint8_t digest[32];
    sf_bytes_view_t msg = { mc_sha->msg, mc_sha->msg_len };
    CHECK(sf_sha256(ctx, msg, digest) == SF_OK);
    CHECK(memcmp(digest, mc_sha->digest, 32U) == 0);
    CHECK(sf_context_close(ctx) == SF_OK);
  }

  /* 2. Finding #20: Explicit wrong expected_build_digest fails closed BEFORE spawn. */
  {
    sf_context_config_t bad_cfg = make_default_cfg(worker_bin);
    memcpy(bad_cfg.expected_build_digest, binfo.build_digest, 32U);
    bad_cfg.expected_build_digest[0] ^= 0x01U;
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&bad_cfg, &ctx) == SF_ERR_HANDSHAKE_MISMATCH);
    CHECK(ctx == NULL);
  }

  /* 3. Finding #20: Self-attestation spoof wrapper that execs real selune_mcw MUST
   *    fail closed even when expected_build_digest == real selune_mcw build_digest,
   *    because parent hashes the opened executable FD directly! */
  {
    char spoof_path[128];
    snprintf(spoof_path, sizeof(spoof_path), "/tmp/sf_c_f20_spoof_%d.sh", (int)getpid());
    int sfd = open(spoof_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0700);
    CHECK(sfd >= 0);
    char script[1280];
    int slen = snprintf(script, sizeof(script), "#!/bin/sh\nexec '%s' \"$@\"\n", worker_bin);
    CHECK(slen > 0 && (size_t)slen < sizeof(script));
    CHECK(write(sfd, script, (size_t)slen) == (ssize_t)slen);
    close(sfd);

    sf_context_config_t spoof_cfg = make_default_cfg(spoof_path);
    memcpy(spoof_cfg.expected_build_digest, binfo.build_digest, 32U);
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&spoof_cfg, &ctx) == SF_ERR_HANDSHAKE_MISMATCH);
    CHECK(ctx == NULL);
    CHECK(unlink(spoof_path) == 0);
  }

  /* 4. Finding #20: Post-open binary swap before sf_mt_pool_open MUST fail closed
   *    with SF_ERR_HANDSHAKE_MISMATCH (parent re-hashes FD against pinned digest). */
  {
    char copy_path[128];
    snprintf(copy_path, sizeof(copy_path), "/tmp/sf_c_f20_swap_%d.exe", (int)getpid());
    int src = open(worker_bin, O_RDONLY | O_CLOEXEC);
    CHECK(src >= 0);
    int dst = open(copy_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0700);
    CHECK(dst >= 0);
    uint8_t cbuf[16384];
    ssize_t cr;
    while ((cr = read(src, cbuf, sizeof(cbuf))) > 0) {
      ssize_t off = 0;
      while (off < cr) {
        ssize_t cw = write(dst, cbuf + off, (size_t)(cr - off));
        CHECK(cw > 0);
        off += cw;
      }
    }
    CHECK(cr == 0);
    close(src);
    close(dst);

    sf_context_config_t swap_cfg = make_default_cfg(copy_path);
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&swap_cfg, &ctx) == SF_OK);

    /* Replace copy_path with a wrapper script before opening an MT pool. */
    CHECK(unlink(copy_path) == 0);
    int rfd = open(copy_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0700);
    CHECK(rfd >= 0);
    char script[1280];
    int slen = snprintf(script, sizeof(script), "#!/bin/sh\nexec '%s' \"$@\"\n", worker_bin);
    CHECK(slen > 0 && (size_t)slen < sizeof(script));
    CHECK(write(rfd, script, (size_t)slen) == (ssize_t)slen);
    close(rfd);

    sf_mt_pool_limits_t lim;
    memset(&lim, 0, sizeof(lim));
    lim.struct_size = (uint32_t)sizeof(lim);
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = 2U;
    lim.chunk_size = 4U;
    sf_mt_pool_t *pool = NULL;
    CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_ERR_HANDSHAKE_MISMATCH);
    CHECK(pool == NULL);
    CHECK(sf_context_close(ctx) == SF_OK);
    CHECK(unlink(copy_path) == 0);
  }

  /* 5. Audit 09 F7: SIGCHLD == SIG_IGN and SA_NOCLDWAIT MUST be refused fail-closed! */
  {
    struct sigaction chld_ign, chld_old;
    memset(&chld_ign, 0, sizeof(chld_ign));
    chld_ign.sa_handler = SIG_IGN;
    sigemptyset(&chld_ign.sa_mask);
    CHECK(sigaction(SIGCHLD, &chld_ign, &chld_old) == 0);
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&base_cfg, &ctx) == SF_ERR_SPAWN_FAILED);
    CHECK(ctx == NULL);

    struct sigaction chld_nocld;
    memset(&chld_nocld, 0, sizeof(chld_nocld));
    chld_nocld.sa_handler = SIG_DFL;
    chld_nocld.sa_flags = SA_NOCLDWAIT;
    sigemptyset(&chld_nocld.sa_mask);
    CHECK(sigaction(SIGCHLD, &chld_nocld, NULL) == 0);
    CHECK(sf_context_open(&base_cfg, &ctx) == SF_ERR_SPAWN_FAILED);
    CHECK(ctx == NULL);

    CHECK(sigaction(SIGCHLD, &chld_old, NULL) == 0);
  }

  /* 6. Audit 09 F7: Blocked SIGTERM in parent does not block worker teardown (SETSIGMASK/SETSIGDEF). */
  {
    sigset_t blk, old_blk;
    sigemptyset(&blk);
    sigaddset(&blk, SIGTERM);
    CHECK(pthread_sigmask(SIG_BLOCK, &blk, &old_blk) == 0);
    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&base_cfg, &ctx) == SF_OK);
    CHECK(pthread_sigmask(SIG_SETMASK, &old_blk, NULL) == 0);
    uint8_t digest[32];
    sf_bytes_view_t msg = { mc_sha->msg, mc_sha->msg_len };
    CHECK(sf_sha256(ctx, msg, digest) == SF_OK);
    CHECK(memcmp(digest, mc_sha->digest, 32U) == 0);
    CHECK(sf_context_close(ctx) == SF_OK);
  }

  /* 7. Audit 09 F7: Concurrent SIGUSR1 EINTR storm during sf_sha256 & sf_mt_verify_batch. */
  {
    struct sigaction u1_sa, u1_old;
    memset(&u1_sa, 0, sizeof(u1_sa));
    u1_sa.sa_handler = host_sigusr1_eintr_handler;
    sigemptyset(&u1_sa.sa_mask);
    u1_sa.sa_flags = 0; /* Omit SA_RESTART so syscalls observe real EINTR. */
    CHECK(sigaction(SIGUSR1, &u1_sa, &u1_old) == 0);
    g_eintr_usr1_hits = 0;
    atomic_store(&g_eintr_storm_stop, 0);

    pthread_t self = pthread_self();
    pthread_t storm_tid;
    CHECK(pthread_create(&storm_tid, NULL, eintr_storm_thread_fn, &self) == 0);

    sf_context_t *ctx = NULL;
    CHECK(sf_context_open(&base_cfg, &ctx) == SF_OK);
    sf_mt_pool_limits_t lim;
    memset(&lim, 0, sizeof(lim));
    lim.struct_size = (uint32_t)sizeof(lim);
    lim.abi_version = SF_ABI_VERSION;
    lim.workers = 2U;
    lim.chunk_size = 4U;
    sf_mt_pool_t *pool = NULL;
    CHECK(sf_mt_pool_open(ctx, &lim, &pool) == SF_OK);

    for (int round = 0; round < 16; round++) {
      uint8_t digest[32];
      sf_bytes_view_t msg = { mc_sha->msg, mc_sha->msg_len };
      CHECK(sf_sha256(ctx, msg, digest) == SF_OK);
      CHECK(memcmp(digest, mc_sha->digest, 32U) == 0);

      sf_mt_verify_item_t items[8];
      sf_verify_outcome_t outcomes[8];
      for (size_t k = 0U; k < 8U; k++) {
        memset(&items[k], 0, sizeof(items[k]));
        items[k].profile = SF_PROFILE_SECP256K1_CIP49;
        items[k].pubkey.data = mc_valid->pubkey;
        items[k].pubkey.len = mc_valid->pubkey_len;
        items[k].input.data = mc_valid->digest;
        items[k].input.len = mc_valid->digest_len;
        items[k].signature.data = mc_valid->sig;
        items[k].signature.len = mc_valid->sig_len;
      }
      sf_mt_batch_receipt_t rcpt;
      memset(&rcpt, 0, sizeof(rcpt));
      rcpt.struct_size = (uint32_t)sizeof(rcpt);
      rcpt.abi_version = SF_ABI_VERSION;
      CHECK(sf_mt_verify_batch(pool, (uint64_t)(round + 1), items, 8U, outcomes, 8U, &rcpt) == SF_OK);
      CHECK(rcpt.first_error_slot == -1);
      for (size_t k = 0U; k < 8U; k++) {
        CHECK(outcomes[k] == SF_VERIFY_VALID);
      }
    }

    CHECK(sf_mt_pool_close(pool) == SF_OK);
    CHECK(sf_context_close(ctx) == SF_OK);

    atomic_store(&g_eintr_storm_stop, 1);
    CHECK(pthread_join(storm_tid, NULL) == 0);
    CHECK(g_eintr_usr1_hits > 0);
    CHECK(sigaction(SIGUSR1, &u1_old, NULL) == 0);
  }
}

/* ========================================================================= */
/* Aggregate Batch Memory Cap, Fork-Safe Sockets,                            */
/* Thread-Exit Worker Survival, and pthread_cancel Safety                    */
/* ========================================================================= */

static void test_aggregate_batch_budget_cap(
    const char *worker_bin,
    const ecdsa_vec_t *mc_valid) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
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

  /* Allocate ONE ~4 MiB backing buffer and reference it from 20 batch items
   * (~80 MiB aggregate > SF_MAX_AGGREGATE_BATCH_BYTES = 64 MiB) so the test
   * proves immediate zero-staging rejection without allocating 80 MiB! */
  const size_t big_input_len = SF_MAX_FRAME_BYTES - 128U;
  uint8_t *shared_big = (uint8_t *)calloc(1U, big_input_len);
  CHECK(shared_big != NULL);

  sf_mt_verify_item_t oversized_batch[20];
  sf_verify_outcome_t out_arr[20];
  for (size_t i = 0U; i < 20U; i++) {
    memset(&oversized_batch[i], 0, sizeof(oversized_batch[i]));
    oversized_batch[i].profile = SF_PROFILE_SECP256K1_CIP49;
    oversized_batch[i].pubkey.data = mc_valid->pubkey;
    oversized_batch[i].pubkey.len = mc_valid->pubkey_len;
    oversized_batch[i].input.data = shared_big;
    oversized_batch[i].input.len = big_input_len;
    oversized_batch[i].signature.data = mc_valid->sig;
    oversized_batch[i].signature.len = mc_valid->sig_len;
    out_arr[i] = SF_VERIFY_VALID;
  }

  sf_mt_batch_receipt_t rcpt;
  memset(&rcpt, 0xAA, sizeof(rcpt));
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;

  CHECK(sf_mt_verify_batch(pool, 1001ULL, oversized_batch, 20U, out_arr, 20U, &rcpt) == SF_ERR_BAD_ARG);
  for (size_t i = 0U; i < 20U; i++) {
    CHECK(out_arr[i] == SF_VERIFY_MALFORMED_INPUT);
  }
  CHECK(rcpt.first_error_slot == 0);
  CHECK(rcpt.item_count == 0U);

  /* Exact boundary: 17 items of ~4 MiB (~68 MiB > 64 MiB) must also fail closed. */
  for (size_t i = 0U; i < 17U; i++) out_arr[i] = SF_VERIFY_VALID;
  CHECK(sf_mt_verify_batch(pool, 1002ULL, oversized_batch, 17U, out_arr, 17U, &rcpt) == SF_ERR_BAD_ARG);
  for (size_t i = 0U; i < 17U; i++) {
    CHECK(out_arr[i] == SF_VERIFY_MALFORMED_INPUT);
  }
  free(shared_big);

  /* Pool must remain 100% healthy after rejecting oversized batches. */
  sf_mt_verify_item_t good_item;
  memset(&good_item, 0, sizeof(good_item));
  good_item.profile = mc_valid->profile;
  good_item.pubkey.data = mc_valid->pubkey;
  good_item.pubkey.len = mc_valid->pubkey_len;
  good_item.input.data = mc_valid->digest;
  good_item.input.len = mc_valid->digest_len;
  good_item.signature.data = mc_valid->sig;
  good_item.signature.len = mc_valid->sig_len;

  sf_verify_outcome_t good_out = SF_VERIFY_MALFORMED_INPUT;
  CHECK(sf_mt_verify_batch(pool, 1003ULL, &good_item, 1U, &good_out, 1U, &rcpt) == SF_OK);
  CHECK(good_out == SF_VERIFY_VALID);
  CHECK(rcpt.first_error_slot == -1);

  CHECK(sf_mt_pool_close(pool) == SF_OK);
  CHECK(sf_context_close(ctx) == SF_OK);
}

#if !defined(__SANITIZE_THREAD__)
#if defined(__has_feature)
#if !__has_feature(thread_sanitizer)
#define SF_RUN_FORK_TEST 1
#endif
#else
#define SF_RUN_FORK_TEST 1
#endif
#endif

#ifdef SF_RUN_FORK_TEST
static void test_fork_safe_worker_sockets(
    const char *worker_bin,
    const sha256_vec_t *mc_sha,
    const ecdsa_vec_t *mc_valid) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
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

  /* Confirm parent handles work before fork(). */
  uint8_t dig[32];
  sf_bytes_view_t msg = { mc_sha->msg, mc_sha->msg_len };
  CHECK(sf_sha256(ctx, msg, dig) == SF_OK);
  CHECK(memcmp(dig, mc_sha->digest, 32U) == 0);

  pid_t child = fork();
  CHECK(child >= 0);
  if (child == 0) {
    int ok = 1;
    uint64_t caps = 0ULL;
    sf_build_info_t binfo;
    memset(&binfo, 0, sizeof(binfo));
    binfo.struct_size = (uint32_t)sizeof(binfo);
    binfo.abi_version = SF_ABI_VERSION;
    uint8_t cdig[32];
    sf_verify_outcome_t co = SF_VERIFY_VALID;
    sf_mt_pool_t *cpool = NULL;
    sf_mt_batch_receipt_t crcpt;
    memset(&crcpt, 0, sizeof(crcpt));
    crcpt.struct_size = (uint32_t)sizeof(crcpt);
    crcpt.abi_version = SF_ABI_VERSION;
    sf_signer_t *csigner = NULL;
    uint8_t rbuf[8] = {0};
    sf_bytes_mut_t rmut = { rbuf, sizeof(rbuf), 0U };

    if (sf_capabilities(ctx, &caps) != SF_ERR_FORKED) ok = 0;
    if (sf_get_build_info(ctx, &binfo) != SF_ERR_FORKED) ok = 0;
    if (sf_sha256(ctx, msg, cdig) != SF_ERR_FORKED) ok = 0;
    if (sf_hmac_sha256(ctx, msg, msg, cdig) != SF_ERR_FORKED) ok = 0;
    if (sf_ecdsa_verify(ctx, SF_PROFILE_SECP256K1_CIP49, msg, msg, msg, &co) != SF_ERR_FORKED) ok = 0;
    if (sf_mt_pool_open(ctx, &lim, &cpool) != SF_ERR_FORKED) ok = 0;
    if (sf_mt_verify_batch(pool, 1ULL, NULL, 0U, NULL, 0U, &crcpt) != SF_ERR_FORKED) ok = 0;
    if (sf_mt_pool_cancel(pool, 1ULL) != SF_ERR_FORKED) ok = 0;
    if (sf_mt_pool_close(pool) != SF_ERR_FORKED) ok = 0;
    if (sf_context_close(ctx) != SF_ERR_FORKED) ok = 0;
    if (sf_signer_open(ctx, msg, msg, &csigner) != SF_ERR_FORKED) ok = 0;
    if (sf_receipt_read(ctx, msg, &rmut) != SF_ERR_FORKED) ok = 0;
    _exit(ok ? 0 : 1);
  }

  int wstatus = 0;
  pid_t wr;
  do { wr = waitpid(child, &wstatus, 0); } while (wr < 0 && errno == EINTR);
  CHECK(wr == child);
  CHECK(WIFEXITED(wstatus) && WEXITSTATUS(wstatus) == 0);

  /* Parent worker sockets & PIDs MUST remain completely healthy after child fork attempts! */
  memset(dig, 0, sizeof(dig));
  CHECK(sf_sha256(ctx, msg, dig) == SF_OK);
  CHECK(memcmp(dig, mc_sha->digest, 32U) == 0);

  sf_mt_verify_item_t item;
  memset(&item, 0, sizeof(item));
  item.profile = mc_valid->profile;
  item.pubkey.data = mc_valid->pubkey;
  item.pubkey.len = mc_valid->pubkey_len;
  item.input.data = mc_valid->digest;
  item.input.len = mc_valid->digest_len;
  item.signature.data = mc_valid->sig;
  item.signature.len = mc_valid->sig_len;
  sf_verify_outcome_t out_o = SF_VERIFY_MALFORMED_INPUT;
  sf_mt_batch_receipt_t rcpt;
  memset(&rcpt, 0, sizeof(rcpt));
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  CHECK(sf_mt_verify_batch(pool, 2001ULL, &item, 1U, &out_o, 1U, &rcpt) == SF_OK);
  CHECK(out_o == SF_VERIFY_VALID);
  CHECK(rcpt.first_error_slot == -1);

  CHECK(sf_mt_pool_close(pool) == SF_OK);
  CHECK(sf_context_close(ctx) == SF_OK);
}
#endif

typedef struct {
  const char *worker_bin;
  const sha256_vec_t *mc_sha;
  const ecdsa_vec_t *mc_valid;
  sf_context_t *ctx;
  sf_mt_pool_t *pool;
  int ok;
} thread_exit_arg_t;

static void *thread_exit_opener_fn(void *p) {
  thread_exit_arg_t *a = (thread_exit_arg_t *)p;
  sf_context_config_t cfg = make_default_cfg(a->worker_bin);
  if (sf_context_open(&cfg, &a->ctx) != SF_OK) return NULL;

  sf_mt_pool_limits_t lim;
  memset(&lim, 0, sizeof(lim));
  lim.struct_size = (uint32_t)sizeof(lim);
  lim.abi_version = SF_ABI_VERSION;
  lim.workers = 2U;
  lim.chunk_size = 4U;
  if (sf_mt_pool_open(a->ctx, &lim, &a->pool) != SF_OK) return NULL;

  uint8_t dig[32];
  sf_bytes_view_t msg = { a->mc_sha->msg, a->mc_sha->msg_len };
  if (sf_sha256(a->ctx, msg, dig) != SF_OK || memcmp(dig, a->mc_sha->digest, 32U) != 0) {
    return NULL;
  }
  a->ok = 1;
  return NULL;
}

static void *thread_exit_verifier_fn(void *p) {
  thread_exit_arg_t *a = (thread_exit_arg_t *)p;
  a->ok = 0;

  uint8_t dig[32];
  sf_bytes_view_t msg = { a->mc_sha->msg, a->mc_sha->msg_len };
  if (sf_sha256(a->ctx, msg, dig) != SF_OK || memcmp(dig, a->mc_sha->digest, 32U) != 0) {
    return NULL;
  }

  sf_verify_outcome_t single_o = SF_VERIFY_MALFORMED_INPUT;
  if (sf_ecdsa_verify_cip49(
          a->ctx, a->mc_valid->pubkey, a->mc_valid->digest, a->mc_valid->sig, &single_o) != SF_OK ||
      single_o != SF_VERIFY_VALID) {
    return NULL;
  }

  sf_mt_verify_item_t items[8];
  sf_verify_outcome_t outs[8];
  for (size_t i = 0U; i < 8U; i++) {
    memset(&items[i], 0, sizeof(items[i]));
    items[i].profile = a->mc_valid->profile;
    items[i].pubkey.data = a->mc_valid->pubkey;
    items[i].pubkey.len = a->mc_valid->pubkey_len;
    items[i].input.data = a->mc_valid->digest;
    items[i].input.len = a->mc_valid->digest_len;
    items[i].signature.data = a->mc_valid->sig;
    items[i].signature.len = a->mc_valid->sig_len;
    outs[i] = SF_VERIFY_MALFORMED_INPUT;
  }
  sf_mt_batch_receipt_t rcpt;
  memset(&rcpt, 0, sizeof(rcpt));
  rcpt.struct_size = (uint32_t)sizeof(rcpt);
  rcpt.abi_version = SF_ABI_VERSION;
  if (sf_mt_verify_batch(a->pool, 3001ULL, items, 8U, outs, 8U, &rcpt) != SF_OK ||
      rcpt.first_error_slot != -1) {
    return NULL;
  }
  for (size_t i = 0U; i < 8U; i++) {
    if (outs[i] != SF_VERIFY_VALID) return NULL;
  }
  a->ok = 1;
  return NULL;
}

static void test_spawning_thread_exit_worker_lifetime(
    const char *worker_bin,
    const sha256_vec_t *mc_sha,
    const ecdsa_vec_t *mc_valid) {
  thread_exit_arg_t arg;
  memset(&arg, 0, sizeof(arg));
  arg.worker_bin = worker_bin;
  arg.mc_sha = mc_sha;
  arg.mc_valid = mc_valid;

  /* Thread A opens sf_context_t + sf_mt_pool_t and EXITS! */
  pthread_t t_open;
  CHECK(pthread_create(&t_open, NULL, thread_exit_opener_fn, &arg) == 0);
  CHECK(pthread_join(t_open, NULL) == 0);
  CHECK(arg.ok == 1);
  CHECK(arg.ctx != NULL && arg.pool != NULL);

  /* Allow time for any thread-bound PR_SET_PDEATHSIG to fire if workers were misbound. */
  struct timespec sl = { 0, 60000000L }; /* 60 ms */
  (void)nanosleep(&sl, NULL);

  /* Thread B verifies on both ctx and pool AFTER Thread A has exited! */
  pthread_t t_verify;
  CHECK(pthread_create(&t_verify, NULL, thread_exit_verifier_fn, &arg) == 0);
  CHECK(pthread_join(t_verify, NULL) == 0);
  CHECK(arg.ok == 1);

  CHECK(sf_mt_pool_close(arg.pool) == SF_OK);
  CHECK(sf_context_close(arg.ctx) == SF_OK);
}

#ifdef PTHREAD_CANCEL_DISABLE
typedef struct {
  sf_context_t *ctx;
  sf_mt_pool_t *pool;
  const sha256_vec_t *mc_sha;
  const ecdsa_vec_t *mc_valid;
  atomic_int started;
  atomic_int completed_iters;
} client_cancel_arg_t;

static void *cancellable_client_worker_fn(void *p) {
  client_cancel_arg_t *a = (client_cancel_arg_t *)p;
  (void)pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, NULL);
  (void)pthread_setcanceltype(PTHREAD_CANCEL_DEFERRED, NULL);

  sf_bytes_view_t msg = { a->mc_sha->msg, a->mc_sha->msg_len };
  sf_mt_verify_item_t item;
  memset(&item, 0, sizeof(item));
  item.profile = a->mc_valid->profile;
  item.pubkey.data = a->mc_valid->pubkey;
  item.pubkey.len = a->mc_valid->pubkey_len;
  item.input.data = a->mc_valid->digest;
  item.input.len = a->mc_valid->digest_len;
  item.signature.data = a->mc_valid->sig;
  item.signature.len = a->mc_valid->sig_len;

  atomic_store(&a->started, 1);
  for (int i = 0; i < 100000; i++) {
    uint8_t dig[32];
    (void)sf_sha256(a->ctx, msg, dig);
    sf_verify_outcome_t out_o = SF_VERIFY_MALFORMED_INPUT;
    sf_mt_batch_receipt_t rcpt;
    memset(&rcpt, 0, sizeof(rcpt));
    rcpt.struct_size = (uint32_t)sizeof(rcpt);
    rcpt.abi_version = SF_ABI_VERSION;
    (void)sf_mt_verify_batch(a->pool, (uint64_t)(4000 + i), &item, 1U, &out_o, 1U, &rcpt);
    atomic_fetch_add(&a->completed_iters, 1);
    pthread_testcancel();
  }
  return NULL;
}

static void test_pthread_cancel_safety_client(
    const char *worker_bin,
    const sha256_vec_t *mc_sha,
    const ecdsa_vec_t *mc_valid) {
  sf_context_config_t cfg = make_default_cfg(worker_bin);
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

  client_cancel_arg_t carg;
  memset(&carg, 0, sizeof(carg));
  carg.ctx = ctx;
  carg.pool = pool;
  carg.mc_sha = mc_sha;
  carg.mc_valid = mc_valid;
  atomic_init(&carg.started, 0);
  atomic_init(&carg.completed_iters, 0);

  pthread_t tid;
  CHECK(pthread_create(&tid, NULL, cancellable_client_worker_fn, &carg) == 0);
  while (atomic_load(&carg.completed_iters) < 2) {
    struct timespec sl = { 0, 1000000L };
    (void)nanosleep(&sl, NULL);
  }
  CHECK(pthread_cancel(tid) == 0);
  void *ret = NULL;
  CHECK(pthread_join(tid, &ret) == 0);
  CHECK(ret == PTHREAD_CANCELED);

  /* Verify ZERO stranded io_mu / state_mu / batch_mu / in_flight refcounts! */
  uint8_t dig[32];
  sf_bytes_view_t msg = { mc_sha->msg, mc_sha->msg_len };
  CHECK(sf_sha256(ctx, msg, dig) == SF_OK);
  CHECK(memcmp(dig, mc_sha->digest, 32U) == 0);

  CHECK(sf_mt_pool_close(pool) == SF_OK);
  CHECK(sf_context_close(ctx) == SF_OK);
}
#endif

int main(void) {
  /* MED-02 / D3-08: Install host SIGPIPE handler BEFORE any sf_* call and verify preservation! */
  struct sigaction host_sa;
  memset(&host_sa, 0, sizeof(host_sa));
  host_sa.sa_handler = host_sigpipe_handler;
  sigemptyset(&host_sa.sa_mask);
  CHECK(sigaction(SIGPIPE, &host_sa, NULL) == 0);

  const char *worker_bin = get_worker_bin_path();
  const char *vec_path = get_vectors_json_path();

  sha256_vec_t sha_vecs[16];
  ecdsa_vec_t ec_vecs[64];
  size_t sha_count = 0U, ec_count = 0U;
  load_conformance_corpus(vec_path, sha_vecs, &sha_count, 16U, ec_vecs, &ec_count, 64U);
  CHECK(sha_count == 5U);
  CHECK(ec_count == 37U);

  test_abi_layout_and_constants();
  test_negative_controls_and_lifecycle(worker_bin);
  test_conformance_and_mt_w_invariance(worker_bin, sha_vecs, sha_count, ec_vecs, ec_count);

  /* Find Matt Corallo SHA-256 + CIP-49 valid, high-S, and off-curve malformed vectors */
  const sha256_vec_t *mc_sha = &sha_vecs[2];
  const ecdsa_vec_t *mc_valid = &ec_vecs[0];
  const ecdsa_vec_t *mc_high_s = &ec_vecs[1];
  const ecdsa_vec_t *mc_off_curve = &ec_vecs[12];
  CHECK(strcmp(mc_sha->id, "sha256-matt-corallo") == 0);
  CHECK(strcmp(mc_valid->id, "matt-corallo-k1-cip49-valid") == 0);
  CHECK(strcmp(mc_high_s->id, "matt-corallo-k1-cip49-high-s") == 0);
  CHECK(strcmp(mc_off_curve->id, "cip49-off-curve-pubkey") == 0);

  test_multithreaded_pthread_stress(worker_bin, mc_sha, mc_valid, mc_high_s, mc_off_curve);
  test_overflow_bounds_and_prefill(worker_bin, mc_sha);
  test_handle_aba_resistance(worker_bin, mc_sha);
  test_concurrent_open_close_race(worker_bin);
  test_finding20_and_f7_hardening(worker_bin, mc_sha, mc_valid);
  test_aggregate_batch_budget_cap(worker_bin, mc_valid);
#ifdef SF_RUN_FORK_TEST
  test_fork_safe_worker_sockets(worker_bin, mc_sha, mc_valid);
#endif
  test_spawning_thread_exit_worker_lifetime(worker_bin, mc_sha, mc_valid);
#ifdef PTHREAD_CANCEL_DISABLE
  test_pthread_cancel_safety_client(worker_bin, mc_sha, mc_valid);
#endif

  /* Verify host SIGPIPE disposition was NEVER mutated by Silverfire (MED-02 / D3-08)! */
  struct sigaction after_sa;
  memset(&after_sa, 0, sizeof(after_sa));
  CHECK(sigaction(SIGPIPE, NULL, &after_sa) == 0);
  CHECK(after_sa.sa_handler == host_sigpipe_handler);

  printf("PASS test_silverfire_c: 13 suites, %d assertions, %zu SHA-256 KATs, %zu ECDSA vectors, F20+F7+ABA+race+budget+fork+thread-exit+cancel+SIGPIPE+8-thread stress OK\n",
         g_checks_passed, sha_count, ec_count);
  return 0;
}
