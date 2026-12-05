/*
 * Benchmark-only host metadata and live `nm --defined-only` audit helper for
 * `libs/silverfire_mt/cmd/sfmt_bench/` (NEVER linked into `selune_mcw`).
 * Uses posix_spawn + O_CLOEXEC pipes (single-threaded, zero raw cloning).
 */
#define _GNU_SOURCE

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static int sfmt_bench_contains_ci(const char *hay, const char *needle) {
  size_t nlen = strlen(needle);
  if (nlen == 0) return 0;
  for (const char *p = hay; *p != '\0'; p++) {
    size_t i = 0;
    while (i < nlen && p[i] != '\0' &&
           tolower((unsigned char)p[i]) == tolower((unsigned char)needle[i])) {
      i++;
    }
    if (i == nlen) return 1;
  }
  return 0;
}

static void sfmt_bench_classify_line(const char *line, int32_t out_stats[5]) {
  /* nm --defined-only format: "<addr> <type> <symbol>" or "<type> <symbol>" */
  const char *p = line;
  const char *toks[4] = {0, 0, 0, 0};
  int ntok = 0;
  while (*p != '\0' && ntok < 4) {
    while (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n') p++;
    if (*p == '\0') break;
    toks[ntok++] = p;
    while (*p != '\0' && *p != ' ' && *p != '\t' && *p != '\r' && *p != '\n') p++;
  }
  if (ntok < 2) return;
  /* Symbol name is the last token on the line (token 2 for 3-col, token 1 for 2-col). */
  const char *sym_start = toks[ntok - 1];
  char sym[1024];
  size_t len = 0;
  while (sym_start[len] != '\0' && sym_start[len] != ' ' &&
         sym_start[len] != '\t' && sym_start[len] != '\r' &&
         sym_start[len] != '\n' && len + 1 < sizeof(sym)) {
    sym[len] = sym_start[len];
    len++;
  }
  sym[len] = '\0';
  if (len == 0) return;

  out_stats[1]++; /* defined_symbol_count */
  if (sfmt_bench_contains_ci(sym, "verify")) {
    out_stats[2]++; /* verify_symbol_count */
  }
  static const char *const kForbidden[] = {
    "ecdsacustodysigner",
    "secretscalar",
    "sign_prehashed",
    "sign_raw_",
    "sfj_sign",
    "sign_core",
    "sign_schnorr",
    "mbcrypto_secret",
    "derive__k",
    "ed25519__sign",
    "rfc6979",
    "custody",
    "comb_table",
    "ct_comb",
    "vault",
    "arm_dit",
    "dit_enter",
    "dit_leave",
    "dit_posture",
    "scalar_mul_base_ct",
  };
  for (size_t i = 0; i < sizeof(kForbidden) / sizeof(kForbidden[0]); i++) {
    if (sfmt_bench_contains_ci(sym, kForbidden[i])) {
      out_stats[3]++; /* forbidden_secret_matches */
      break;
    }
  }
  if (sfmt_bench_contains_ci(sym, "sign")) {
    /* Exclude only R2's benign 30-bit signed-integer limb helpers in crypto_field
     * and exact v0.4.0 POSIX pidfd signal helpers (`sfmt_signal_pidfd`, `sfmt_raise_self_signal`). */
    int is_benign_signed30 =
        sfmt_bench_contains_ci(sym, "agentic__crypto__field") &&
        sfmt_bench_contains_ci(sym, "signed30__");
    int is_benign_sfmt_signal =
        strcmp(sym, "sfmt_signal_pidfd") == 0 ||
        strcmp(sym, "sfmt_raise_self_signal") == 0;
    if (!is_benign_signed30 && !is_benign_sfmt_signal) {
      out_stats[4]++; /* literal_sign_matches */
    }
  }
}

/*
 * Writes "<hostname>|<machine>|<sysname>-<release>|<ncpu>" into out.
 * Returns byte length (>0) on success, or negative errno on failure.
 */
int32_t sfmt_bench_host_info(uint8_t *out, int32_t cap) {
  if (!out || cap <= 16) return -EINVAL;
  char host[256];
  memset(host, 0, sizeof(host));
  if (gethostname(host, sizeof(host) - 1) != 0) {
    return -(errno ? errno : EIO);
  }
  host[sizeof(host) - 1] = '\0';
  struct utsname u;
  memset(&u, 0, sizeof(u));
  if (uname(&u) != 0) {
    return -(errno ? errno : EIO);
  }
  long ncpu = sysconf(_SC_NPROCESSORS_ONLN);
  if (ncpu <= 0) return -EIO;
  int n = snprintf((char *)out, (size_t)cap, "%s|%s|%s-%s|%ld",
                   host, u.machine, u.sysname, u.release, ncpu);
  if (n <= 0 || n >= cap) return -ENOSPC;
  return (int32_t)n;
}

/*
 * Runs `/usr/bin/nm --defined-only <bin_path>` via posix_spawn and scans all
 * defined symbols in-stream.
 * out_stats[0] = nm exit code (-1 if killed/non-exit)
 * out_stats[1] = defined_symbol_count
 * out_stats[2] = verify_symbol_count
 * out_stats[3] = forbidden_secret_matches
 * out_stats[4] = literal_sign_matches
 * Returns 0 iff exit_code == 0, defined_symbol_count > 0, verify_symbol_count > 0,
 * forbidden_secret_matches == 0, and literal_sign_matches == 0.
 */
int32_t sfmt_bench_nm_scan(
    const uint8_t *bin_path, int32_t bin_len, int32_t *out_stats) {
  if (!bin_path || bin_len <= 1 || bin_len >= 1024 || bin_path[0] != '/' || !out_stats) {
    return -EINVAL;
  }
  for (int i = 0; i < 5; i++) out_stats[i] = 0;
  out_stats[0] = -1;

  char path[1024];
  for (int32_t i = 0; i < bin_len; i++) {
    if (bin_path[i] == 0) return -EINVAL;
    path[i] = (char)bin_path[i];
  }
  path[bin_len] = '\0';

  const char *nm_bin = "/usr/bin/nm";
  if (access(nm_bin, X_OK) != 0) {
    nm_bin = "/bin/nm";
    if (access(nm_bin, X_OK) != 0) return -ENOENT;
  }

  int pfd[2] = {-1, -1};
  if (pipe2(pfd, O_CLOEXEC) != 0) return -(errno ? errno : EIO);

  posix_spawn_file_actions_t fa;
  posix_spawnattr_t attr;
  if (posix_spawn_file_actions_init(&fa) != 0) {
    close(pfd[0]); close(pfd[1]); return -ENOMEM;
  }
  if (posix_spawnattr_init(&attr) != 0) {
    posix_spawn_file_actions_destroy(&fa);
    close(pfd[0]); close(pfd[1]); return -ENOMEM;
  }
  sigset_t empty_mask, def_mask;
  sigemptyset(&empty_mask);
  sigemptyset(&def_mask);
  sigaddset(&def_mask, SIGTERM);
  sigaddset(&def_mask, SIGINT);
  sigaddset(&def_mask, SIGPIPE);
  sigaddset(&def_mask, SIGCHLD);

  int rc = posix_spawn_file_actions_adddup2(&fa, pfd[1], STDOUT_FILENO);
  if (rc == 0) rc = posix_spawn_file_actions_addclose(&fa, pfd[0]);
  if (rc == 0) rc = posix_spawn_file_actions_addclose(&fa, pfd[1]);
  if (rc == 0) rc = posix_spawnattr_setsigmask(&attr, &empty_mask);
  if (rc == 0) rc = posix_spawnattr_setsigdefault(&attr, &def_mask);
  if (rc == 0) rc = posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF);

  char *argv[4] = {(char *)nm_bin, (char *)"--defined-only", path, NULL};
  pid_t child = -1;
  if (rc == 0) rc = posix_spawn(&child, nm_bin, &fa, &attr, argv, environ);
  posix_spawnattr_destroy(&attr);
  posix_spawn_file_actions_destroy(&fa);
  close(pfd[1]);
  if (rc != 0) {
    close(pfd[0]);
    return -rc;
  }

  char rbuf[4096];
  char line[2048];
  size_t llen = 0;
  for (;;) {
    ssize_t n = read(pfd[0], rbuf, sizeof(rbuf));
    if (n < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (n == 0) break;
    for (ssize_t i = 0; i < n; i++) {
      char c = rbuf[i];
      if (c == '\n') {
        line[llen] = '\0';
        sfmt_bench_classify_line(line, out_stats);
        llen = 0;
      } else if (llen + 1 < sizeof(line)) {
        line[llen++] = c;
      }
    }
  }
  if (llen > 0) {
    line[llen] = '\0';
    sfmt_bench_classify_line(line, out_stats);
  }
  close(pfd[0]);

  int status = 0;
  pid_t w;
  do { w = waitpid(child, &status, 0); } while (w < 0 && errno == EINTR);
  if (w != child) return -EIO;
  if (!WIFEXITED(status)) return -EIO;
  out_stats[0] = WEXITSTATUS(status);
  if (out_stats[0] != 0) return -2;
  if (out_stats[1] <= 0 || out_stats[2] <= 0) return -3;
  if (out_stats[3] != 0 || out_stats[4] != 0) return -4;
  return 0;
}
