/*
 * Real C11 ABI bridge for Wycheproof / verification-precedence native tests
 * (`R1-16`, `V032-H-009`).
 *
 * Compiles the real exported Silverfire C11 ABI client (`ffi/c/src/silverfire_client.c`)
 * directly and dispatches every C ABI row of `receipts/verification-precedence-v032.json`
 * through `sf_context_open`, `sf_ecdsa_verify`, `sf_ecdsa_verify_cip49`, and
 * `sf_context_close` against a freshly built `selune_mcw_crypto.exe` worker process over
 * real SFMT v1 AF_UNIX socketpairs.
 *
 * Zero outcome inference; zero hardcoded user or scratch paths; zero raw fork().
 */

#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

#include <moonbit.h>
#include "../../../ffi/c/src/silverfire_client.c"

#include <limits.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static sf_context_t *g_wp_c_abi_ctx = NULL;

static int wp_path_is_exec(const char *p) {
  struct stat st;
  if (!p || p[0] == '\0') return 0;
  if (stat(p, &st) != 0) return 0;
  if (!S_ISREG(st.st_mode)) return 0;
  return access(p, X_OK) == 0;
}

static int wp_path_exists(const char *p) {
  struct stat st;
  if (!p || p[0] == '\0') return 0;
  return stat(p, &st) == 0;
}

static int wp_copy_str_to_out(const char *src, uint8_t *out, int32_t cap) {
  if (!src || !out || cap <= 0) return -1;
  size_t len = strlen(src);
  if (len == 0 || len > (size_t)cap) return -1;
  memcpy(out, src, len);
  return (int32_t)len;
}

static int wp_build_selune_mcw_crypto(const char *mt_dir, const char *target_dir) {
  char moon_bin[PATH_MAX];
  int use_path_lookup = 1;
  const char *home = getenv("HOME");
  if (home && home[0] == '/') {
    int n = snprintf(moon_bin, sizeof(moon_bin), "%s/.moon/bin/moon", home);
    if (n > 0 && (size_t)n < sizeof(moon_bin) && wp_path_is_exec(moon_bin)) {
      use_path_lookup = 0;
    }
  }

  posix_spawn_file_actions_t actions;
  if (posix_spawn_file_actions_init(&actions) != 0) {
    return -1;
  }
  if (posix_spawn_file_actions_addchdir_np(&actions, mt_dir) != 0) {
    posix_spawn_file_actions_destroy(&actions);
    return -1;
  }
  (void)posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0);
  (void)posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
  (void)posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);

  char *argv[9];
  argv[0] = use_path_lookup ? "moon" : moon_bin;
  argv[1] = "build";
  argv[2] = "--release";
  argv[3] = "--target";
  argv[4] = "native";
  argv[5] = "--target-dir";
  argv[6] = (char *)target_dir;
  argv[7] = "cmd/selune_mcw_crypto";
  argv[8] = NULL;

  pid_t pid = -1;
  int rc = use_path_lookup
      ? posix_spawnp(&pid, "moon", &actions, NULL, argv, environ)
      : posix_spawn(&pid, moon_bin, &actions, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&actions);
  if (rc != 0 || pid <= 0) {
    return -1;
  }
  int status = 0;
  while (waitpid(pid, &status, 0) < 0) {
    if (errno != EINTR) return -1;
  }
  if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
    return -1;
  }
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_c_abi_version(void) {
  return (int32_t)sf_abi_version();
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_c_abi_layout_ok(void) {
  sf_abi_layout_info_t local = sf_abi_layout_local();
  return sf_abi_layout_check(&local) == SF_OK ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_c_abi_resolve_or_build_worker(uint8_t *out_buf, int32_t out_cap) {
  const char *env_bin = getenv("SELUNE_CRYPTO_MCW_BIN");
  if (!env_bin || !*env_bin) env_bin = getenv("SELUNE_MCW_BIN");
  if (env_bin && env_bin[0] == '/' && wp_path_is_exec(env_bin)) {
    return wp_copy_str_to_out(env_bin, out_buf, out_cap);
  }

  char cwd[PATH_MAX];
  if (!getcwd(cwd, sizeof(cwd))) {
    return -1;
  }

  const char *rel_mt_dirs[4] = {
    "libs/silverfire_mt_crypto",
    "../silverfire_mt_crypto",
    "../../libs/silverfire_mt_crypto",
    "../../../libs/silverfire_mt_crypto"
  };

  char mt_dir[PATH_MAX];
  mt_dir[0] = '\0';
  for (int i = 0; i < 4; i++) {
    char probe_dir[PATH_MAX];
    char probe_pkg[PATH_MAX];
    int n1 = snprintf(probe_dir, sizeof(probe_dir), "%s/%s", cwd, rel_mt_dirs[i]);
    if (n1 <= 0 || (size_t)n1 >= sizeof(probe_dir)) continue;
    int n2 = snprintf(probe_pkg, sizeof(probe_pkg), "%s/cmd/selune_mcw_crypto/moon.pkg", probe_dir);
    if (n2 <= 0 || (size_t)n2 >= sizeof(probe_pkg)) continue;
    if (wp_path_exists(probe_pkg)) {
      if (!realpath(probe_dir, mt_dir)) {
        snprintf(mt_dir, sizeof(mt_dir), "%s", probe_dir);
      }
      break;
    }
  }
  if (mt_dir[0] == '\0') {
    return -2;
  }

  const char *tmp_base = getenv("TMPDIR");
  if (!tmp_base || tmp_base[0] != '/' || !wp_path_exists(tmp_base)) {
    tmp_base = "/tmp";
  }

  /* Per-checkout deterministic tag derived from mt_dir length + FNV-1a hash so
     concurrent checkouts/worktrees never collide on stale binaries. */
  uint64_t h = 14695981039346656037ULL;
  for (const unsigned char *p = (const unsigned char *)mt_dir; *p; p++) {
    h ^= (uint64_t)(*p);
    h *= 1099511628211ULL;
  }

  char target_dir[PATH_MAX];
  int nt = snprintf(
      target_dir,
      sizeof(target_dir),
      "%s/selune-mcw-c-abi-%016llx",
      tmp_base,
      (unsigned long long)h);
  if (nt <= 0 || (size_t)nt >= sizeof(target_dir)) {
    return -3;
  }

  /* Always run incremental moon build so worker binary is bound to current worktree source. */
  if (wp_build_selune_mcw_crypto(mt_dir, target_dir) != 0) {
    return -4;
  }

  char exe_path[PATH_MAX];
  int ne = snprintf(
      exe_path,
      sizeof(exe_path),
      "%s/native/release/build/hoskinson/silverfire_mt_crypto/cmd/selune_mcw_crypto/selune_mcw_crypto.exe",
      target_dir);
  if (ne <= 0 || (size_t)ne >= sizeof(exe_path)) {
    return -5;
  }
  if (!wp_path_is_exec(exe_path)) {
    return -6;
  }
  return wp_copy_str_to_out(exe_path, out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_get_artifact_store_dir(uint8_t *out_buf, int32_t out_cap) {
  const char *store = getenv("SELUNE_ARTIFACT_STORE");
  if (!store || store[0] == '\0') {
    return 0;
  }
  struct stat st;
  if (stat(store, &st) != 0 || !S_ISDIR(st.st_mode)) {
    return -1;
  }
  return wp_copy_str_to_out(store, out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_c_abi_open(const uint8_t *worker_path, int32_t worker_path_len) {
  if (g_wp_c_abi_ctx != NULL) {
    (void)sf_context_close(g_wp_c_abi_ctx);
    g_wp_c_abi_ctx = NULL;
  }
  if (!worker_path || worker_path_len <= 0 || worker_path_len >= PATH_MAX) {
    return (int32_t)SF_ERR_BAD_ARG;
  }
  char path_z[PATH_MAX];
  memcpy(path_z, worker_path, (size_t)worker_path_len);
  path_z[worker_path_len] = '\0';

  sf_context_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.struct_size = (uint32_t)sizeof(cfg);
  cfg.abi_version = SF_ABI_VERSION;
  cfg.flags = 0U;
  cfg.default_deadline_ms = 15000U;
  cfg.max_frame_bytes = SF_MAX_FRAME_BYTES;
  cfg.worker_bin_path = path_z;

  sf_status_t st = sf_context_open(&cfg, &g_wp_c_abi_ctx);
  if (st != SF_OK) {
    g_wp_c_abi_ctx = NULL;
  }
  return (int32_t)st;
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_c_abi_close(void) {
  if (g_wp_c_abi_ctx == NULL) {
    return (int32_t)SF_OK;
  }
  sf_status_t st = sf_context_close(g_wp_c_abi_ctx);
  g_wp_c_abi_ctx = NULL;
  return (int32_t)st;
}

MOONBIT_FFI_EXPORT
int32_t wp_sf_c_abi_verify(
    int32_t profile_id,
    const uint8_t *pk,
    int32_t pk_len,
    const uint8_t *dig,
    int32_t dig_len,
    const uint8_t *sig,
    int32_t sig_len) {
  if (g_wp_c_abi_ctx == NULL || pk_len < 0 || dig_len < 0 || sig_len < 0) {
    return -1002;
  }
  sf_bytes_view_t k = { pk_len > 0 ? pk : NULL, (size_t)pk_len };
  sf_bytes_view_t d = { dig_len > 0 ? dig : NULL, (size_t)dig_len };
  sf_bytes_view_t s = { sig_len > 0 ? sig : NULL, (size_t)sig_len };
  sf_verify_outcome_t out_outcome = SF_VERIFY_MALFORMED_INPUT;

  sf_status_t st = sf_ecdsa_verify(
      g_wp_c_abi_ctx,
      (sf_profile_t)profile_id,
      k,
      d,
      s,
      &out_outcome);
  if (st != SF_OK) {
    return -(1000 + (int32_t)(-st));
  }

  /* For fixed-width 33/32/64 CIP-49 inputs, cross-verify against sf_ecdsa_verify_cip49 too. */
  if ((sf_profile_t)profile_id == SF_PROFILE_SECP256K1_CIP49 &&
      pk_len == 33 && dig_len == 32 && sig_len == 64) {
    sf_verify_outcome_t cip49_out = SF_VERIFY_MALFORMED_INPUT;
    sf_status_t st2 = sf_ecdsa_verify_cip49(
        g_wp_c_abi_ctx,
        pk,
        dig,
        sig,
        &cip49_out);
    if (st2 != SF_OK) {
      return -(2000 + (int32_t)(-st2));
    }
    if (cip49_out != out_outcome) {
      return -2999;
    }
  }
  return (int32_t)out_outcome;
}
