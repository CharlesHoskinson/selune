/*
 * Portable C11 high-resolution cycle timer, honest tick-step / frequency
 * calibration, hardware-feature (uname / aarch64 HWCAP_DIT / PSTATE.DIT /
 * x86_64 rdtsc / POSIX CLOCK_MONOTONIC_RAW) probe, CPU affinity pinning,
 * compiler black-box barrier, FIPS 180-4 file SHA-256, pinned-path `objdump -d --`
 * execution (fork+execv, no PATH lookup, no shell), and atomic receipt writer for
 * hoskinson/silverfire_ct/native_runner (`native` target only).
 */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif

#include <moonbit.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#if defined(__linux__)
#include <sched.h>
#include <sys/auxv.h>
#include <sys/syscall.h>
#if defined(__aarch64__)
#include <asm/hwcap.h>
#ifndef HWCAP_DIT
#define HWCAP_DIT (1UL << 24)
#endif
#endif
#endif

#define SF_CT_MAX_PATH 1024
#define SF_CT_MAX_OBJDUMP_BYTES (64U * 1024U * 1024U)

/* Monotonic raw nanosecond clock (immune to NTP slew adjustments). */
MOONBIT_FFI_EXPORT
uint64_t sf_ct_now_ns(void) {
  struct timespec ts;
#if defined(CLOCK_MONOTONIC_RAW)
  if (clock_gettime(CLOCK_MONOTONIC_RAW, &ts) != 0) {
    clock_gettime(CLOCK_MONOTONIC, &ts);
  }
#else
  clock_gettime(CLOCK_MONOTONIC, &ts);
#endif
  return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

/*
 * Timer source identifier:
 *   1 -> aarch64:cntvct_el0
 *   2 -> x86_64:rdtsc
 *   3 -> posix:clock_monotonic_raw
 */
MOONBIT_FFI_EXPORT
int32_t sf_ct_timer_source_id(void) {
#if defined(__aarch64__)
  return 1;
#elif defined(__x86_64__) || defined(_M_X64)
  return 2;
#else
  return 3;
#endif
}

/*
 * Serialized high-resolution cycle/counter read:
 * - aarch64: `isb; mrs %0, cntvct_el0; isb`
 * - x86_64:  `lfence; rdtsc; lfence`
 * - fallback: `clock_gettime(CLOCK_MONOTONIC_RAW)`
 */
MOONBIT_FFI_EXPORT
uint64_t sf_ct_read_cycle_counter(void) {
#if defined(__aarch64__)
  uint64_t val = 0;
  __asm__ volatile(
    "isb\n\t"
    "mrs %0, cntvct_el0\n\t"
    "isb"
    : "=r"(val)
    :
    : "memory"
  );
  return val;
#elif defined(__x86_64__) || defined(_M_X64)
  uint32_t lo = 0;
  uint32_t hi = 0;
  __asm__ volatile(
    "lfence\n\t"
    "rdtsc\n\t"
    "lfence"
    : "=a"(lo), "=d"(hi)
    :
    : "memory"
  );
  return ((uint64_t)hi << 32) | (uint64_t)lo;
#else
  return sf_ct_now_ns();
#endif
}

static uint64_t sf_gcd_u64(uint64_t a, uint64_t b) {
  while (b != 0ULL) {
    uint64_t t = a % b;
    a = b;
    b = t;
  }
  return a;
}

/*
 * Nominal counter frequency in Hz:
 * - aarch64: hardware `cntfrq_el0` register (architectural counter frequency).
 * - x86_64:  empirically calibrated against `CLOCK_MONOTONIC_RAW` over ~10 ms
 *            (never hardcoded to 1 GHz and never left as 0).
 * - POSIX:   derived from `clock_getres`, never blindly hardcoded.
 */
MOONBIT_FFI_EXPORT
uint64_t sf_ct_read_timer_freq(void) {
#if defined(__aarch64__)
  uint64_t freq = 0;
  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(freq));
  return freq;
#elif defined(__x86_64__) || defined(_M_X64)
  uint64_t ns0 = sf_ct_now_ns();
  uint64_t c0 = sf_ct_read_cycle_counter();
  struct timespec req;
  req.tv_sec = 0;
  req.tv_nsec = 10000000L; /* 10 ms calibration window */
  nanosleep(&req, NULL);
  uint64_t c1 = sf_ct_read_cycle_counter();
  uint64_t ns1 = sf_ct_now_ns();
  if (ns1 > ns0 && c1 > c0) {
    uint64_t dc = c1 - c0;
    uint64_t dns = ns1 - ns0;
    return (uint64_t)(((__uint128_t)dc * 1000000000ULL) / dns);
  }
  return 0ULL;
#else
  struct timespec res;
#if defined(CLOCK_MONOTONIC_RAW)
  if (clock_getres(CLOCK_MONOTONIC_RAW, &res) != 0) {
    if (clock_getres(CLOCK_MONOTONIC, &res) != 0) {
      return 0ULL;
    }
  }
#else
  if (clock_getres(CLOCK_MONOTONIC, &res) != 0) {
    return 0ULL;
  }
#endif
  uint64_t step_ns = (uint64_t)res.tv_sec * 1000000000ULL + (uint64_t)res.tv_nsec;
  if (step_ns == 0ULL) {
    return 0ULL;
  }
  return 1000000000ULL / step_ns;
#endif
}

/*
 * Empirically measure the true hardware timer quantization quantum (in raw
 * counter ticks) by sampling up to 4096 nonzero consecutive counter transitions
 * and taking their GCD (e.g. returns 16 on ARMv9.2 Cortex-X925 where cntfrq_el0
 * is 1 GHz but cntvct_el0 steps every 16 ticks = 16 ns / 62.5 MHz).
 */
MOONBIT_FFI_EXPORT
uint64_t sf_ct_measure_timer_tick_step(void) {
  uint64_t gcd_step = 0ULL;
  uint64_t min_step = 0ULL;
  uint64_t deadline = sf_ct_now_ns() + 20000000ULL; /* 20 ms upper bound */
  uint64_t prev = sf_ct_read_cycle_counter();
  int transitions = 0;
  while (transitions < 4096) {
    uint64_t cur = sf_ct_read_cycle_counter();
    if (cur > prev) {
      uint64_t d = cur - prev;
      if (min_step == 0ULL || d < min_step) {
        min_step = d;
      }
      gcd_step = (gcd_step == 0ULL) ? d : sf_gcd_u64(gcd_step, d);
      prev = cur;
      transitions++;
      if (gcd_step == 1ULL && transitions >= 256) {
        break;
      }
    } else if (cur < prev) {
      prev = cur;
    }
    if ((transitions & 63) == 0 && sf_ct_now_ns() > deadline) {
      break;
    }
  }
  return (gcd_step > 0ULL) ? gcd_step : min_step;
}

/* Returns 1 if hardware advertises ARMv8.4 DIT in AT_HWCAP, 0 otherwise. */
MOONBIT_FFI_EXPORT
int32_t sf_ct_has_hwcap_dit(void) {
#if defined(__linux__) && defined(__aarch64__)
  unsigned long hwcap = getauxval(AT_HWCAP);
  return (hwcap & HWCAP_DIT) != 0UL ? 1 : 0;
#else
  return 0;
#endif
}

/*
 * Honestly reads live PSTATE.DIT bit (bit 24 of system register S3_3_C4_C2_5)
 * without mutating processor state.
 * Returns: 1 (enabled), 0 (disabled), or -1 (unsupported).
 */
MOONBIT_FFI_EXPORT
int32_t sf_ct_read_pstate_dit(void) {
#if defined(__linux__) && defined(__aarch64__)
  if (sf_ct_has_hwcap_dit() == 0) {
    return -1;
  }
  uint64_t dit_reg = 0;
  __asm__ volatile("mrs %0, S3_3_C4_C2_5" : "=r"(dit_reg));
  return (int32_t)((dit_reg >> 24) & 1ULL);
#else
  return -1;
#endif
}

/* Compiler black-box barrier preventing dead-code elimination of timed workloads. */
MOONBIT_FFI_EXPORT
uint64_t sf_ct_black_box_u64(uint64_t v) {
#if defined(__GNUC__) || defined(__clang__)
  __asm__ volatile("" : "+r"(v) : : "memory");
  return v;
#else
  volatile uint64_t sink = v;
  return sink;
#endif
}

static int32_t sf_copy_cstr(const char *src, uint8_t *out_buf, int32_t cap) {
  if (!src || !out_buf || cap <= 0) {
    return -1;
  }
  size_t len = strlen(src);
  if (len > (size_t)cap) {
    len = (size_t)cap;
  }
  memcpy(out_buf, src, len);
  return (int32_t)len;
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_uname_machine(uint8_t *out_buf, int32_t cap) {
  struct utsname u;
  if (uname(&u) != 0) {
    return -1;
  }
  return sf_copy_cstr(u.machine, out_buf, cap);
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_uname_release(uint8_t *out_buf, int32_t cap) {
  struct utsname u;
  if (uname(&u) != 0) {
    return -1;
  }
  return sf_copy_cstr(u.release, out_buf, cap);
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_uname_nodename(uint8_t *out_buf, int32_t cap) {
  struct utsname u;
  if (uname(&u) != 0) {
    return -1;
  }
  return sf_copy_cstr(u.nodename, out_buf, cap);
}

/* Extracts the first `Features : ...` or `flags : ...` line from `/proc/cpuinfo`. */
MOONBIT_FFI_EXPORT
int32_t sf_ct_cpuinfo_features(uint8_t *out_buf, int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
  int cpuinfo_fd = open("/proc/cpuinfo", O_RDONLY | O_CLOEXEC);
  if (cpuinfo_fd < 0) {
    return 0;
  }
  FILE *fp = fdopen(cpuinfo_fd, "r");
  if (!fp) {
    close(cpuinfo_fd);
    return 0;
  }
  char line[1024];
  int32_t written = 0;
  while (fgets(line, sizeof(line), fp) != NULL) {
    if (strncmp(line, "Features", 8) == 0 || strncmp(line, "flags", 5) == 0) {
      char *colon = strchr(line, ':');
      if (colon) {
        colon++;
        while (*colon == ' ' || *colon == '\t') {
          colon++;
        }
        size_t len = strlen(colon);
        while (len > 0 && (colon[len - 1] == '\n' || colon[len - 1] == '\r' || colon[len - 1] == ' ')) {
          len--;
        }
        if (len > (size_t)cap) {
          len = (size_t)cap;
        }
        memcpy(out_buf, colon, len);
        written = (int32_t)len;
        break;
      }
    }
  }
  fclose(fp);
  return written;
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_current_cpu(void) {
#if defined(__linux__)
  int cpu = sched_getcpu();
  return cpu >= 0 ? (int32_t)cpu : -1;
#else
  return -1;
#endif
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_pin_cpu(int32_t cpu_id) {
#if defined(__linux__)
  if (cpu_id < 0 || cpu_id >= CPU_SETSIZE) {
    return -1;
  }
  cpu_set_t set;
  CPU_ZERO(&set);
  CPU_SET((size_t)cpu_id, &set);
  return sched_setaffinity(0, sizeof(set), &set) == 0 ? 0 : -1;
#else
  (void)cpu_id;
  return -1;
#endif
}

static int sf_copy_cpath(const uint8_t *buf, int32_t len, char out[SF_CT_MAX_PATH]) {
  if (!buf || len <= 0 || len >= SF_CT_MAX_PATH) {
    return -1;
  }
  for (int32_t i = 0; i < len; i++) {
    if (buf[i] == 0) {
      return -1;
    }
    out[i] = (char)buf[i];
  }
  out[len] = '\0';
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_resolve_self_exe(uint8_t *out_buf, int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
#if defined(__linux__)
  char resolved[SF_CT_MAX_PATH];
  ssize_t n = readlink("/proc/self/exe", resolved, sizeof(resolved) - 1);
  if (n <= 0 || (size_t)n >= sizeof(resolved)) {
    return -1;
  }
  resolved[n] = '\0';
  return sf_copy_cstr(resolved, out_buf, cap);
#else
  return -1;
#endif
}

/* =========================================================================
 * FIPS 180-4 SHA-256 streaming helper for live binary digest verification
 * ========================================================================= */

typedef struct {
  uint32_t h[8];
  uint64_t total_bytes;
  uint8_t buf[64];
  size_t buf_len;
} sf_sha256_ctx_t;

static const uint32_t SF_SHA256_K[64] = {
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

static inline uint32_t sf_rotr32(uint32_t x, uint32_t n) {
  return (x >> n) | (x << (32U - n));
}

static void sf_sha256_compress(sf_sha256_ctx_t *ctx, const uint8_t block[64]) {
  uint32_t w[64];
  for (int i = 0; i < 16; i++) {
    int j = i * 4;
    w[i] = ((uint32_t)block[j] << 24) |
           ((uint32_t)block[j + 1] << 16) |
           ((uint32_t)block[j + 2] << 8) |
           (uint32_t)block[j + 3];
  }
  for (int i = 16; i < 64; i++) {
    uint32_t s0 = sf_rotr32(w[i - 15], 7U) ^ sf_rotr32(w[i - 15], 18U) ^ (w[i - 15] >> 3);
    uint32_t s1 = sf_rotr32(w[i - 2], 17U) ^ sf_rotr32(w[i - 2], 19U) ^ (w[i - 2] >> 10);
    w[i] = w[i - 16] + s0 + w[i - 7] + s1;
  }
  uint32_t a = ctx->h[0], b = ctx->h[1], c = ctx->h[2], d = ctx->h[3];
  uint32_t e = ctx->h[4], f = ctx->h[5], g = ctx->h[6], h = ctx->h[7];
  for (int i = 0; i < 64; i++) {
    uint32_t S1 = sf_rotr32(e, 6U) ^ sf_rotr32(e, 11U) ^ sf_rotr32(e, 25U);
    uint32_t ch = (e & f) ^ ((~e) & g);
    uint32_t temp1 = h + S1 + ch + SF_SHA256_K[i] + w[i];
    uint32_t S0 = sf_rotr32(a, 2U) ^ sf_rotr32(a, 13U) ^ sf_rotr32(a, 22U);
    uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
    uint32_t temp2 = S0 + maj;
    h = g; g = f; f = e; e = d + temp1;
    d = c; c = b; b = a; a = temp1 + temp2;
  }
  ctx->h[0] += a; ctx->h[1] += b; ctx->h[2] += c; ctx->h[3] += d;
  ctx->h[4] += e; ctx->h[5] += f; ctx->h[6] += g; ctx->h[7] += h;
}

static void sf_sha256_init(sf_sha256_ctx_t *ctx) {
  ctx->h[0] = 0x6a09e667U; ctx->h[1] = 0xbb67ae85U;
  ctx->h[2] = 0x3c6ef372U; ctx->h[3] = 0xa54ff53aU;
  ctx->h[4] = 0x510e527fU; ctx->h[5] = 0x9b05688cU;
  ctx->h[6] = 0x1f83d9abU; ctx->h[7] = 0x5be0cd19U;
  ctx->total_bytes = 0ULL;
  ctx->buf_len = 0U;
}

static void sf_sha256_update(sf_sha256_ctx_t *ctx, const uint8_t *data, size_t len) {
  ctx->total_bytes += (uint64_t)len;
  size_t off = 0U;
  if (ctx->buf_len > 0U) {
    size_t need = 64U - ctx->buf_len;
    size_t take = len < need ? len : need;
    memcpy(ctx->buf + ctx->buf_len, data, take);
    ctx->buf_len += take;
    off += take;
    if (ctx->buf_len == 64U) {
      sf_sha256_compress(ctx, ctx->buf);
      ctx->buf_len = 0U;
    }
  }
  while (off + 64U <= len) {
    sf_sha256_compress(ctx, data + off);
    off += 64U;
  }
  if (off < len) {
    size_t rem = len - off;
    memcpy(ctx->buf, data + off, rem);
    ctx->buf_len = rem;
  }
}

static void sf_sha256_final_hex(sf_sha256_ctx_t *ctx, uint8_t out_hex[64]) {
  static const char HEX[] = "0123456789abcdef";
  uint64_t total_bits = ctx->total_bytes * 8ULL;
  ctx->buf[ctx->buf_len++] = 0x80U;
  if (ctx->buf_len > 56U) {
    memset(ctx->buf + ctx->buf_len, 0, 64U - ctx->buf_len);
    sf_sha256_compress(ctx, ctx->buf);
    ctx->buf_len = 0U;
  }
  memset(ctx->buf + ctx->buf_len, 0, 56U - ctx->buf_len);
  for (int i = 0; i < 8; i++) {
    ctx->buf[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xffULL);
  }
  sf_sha256_compress(ctx, ctx->buf);
  for (int i = 0; i < 8; i++) {
    uint32_t v = ctx->h[i];
    out_hex[i * 8 + 0] = (uint8_t)HEX[(v >> 28) & 0xfU];
    out_hex[i * 8 + 1] = (uint8_t)HEX[(v >> 24) & 0xfU];
    out_hex[i * 8 + 2] = (uint8_t)HEX[(v >> 20) & 0xfU];
    out_hex[i * 8 + 3] = (uint8_t)HEX[(v >> 16) & 0xfU];
    out_hex[i * 8 + 4] = (uint8_t)HEX[(v >> 12) & 0xfU];
    out_hex[i * 8 + 5] = (uint8_t)HEX[(v >> 8) & 0xfU];
    out_hex[i * 8 + 6] = (uint8_t)HEX[(v >> 4) & 0xfU];
    out_hex[i * 8 + 7] = (uint8_t)HEX[v & 0xfU];
  }
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_sha256_file(
  const uint8_t *path_buf,
  int32_t path_len,
  uint8_t *out_hex,
  int32_t out_cap
) {
  char path[SF_CT_MAX_PATH];
  if (sf_copy_cpath(path_buf, path_len, path) != 0 || !out_hex || out_cap < 64) {
    return -1;
  }
  int fd = open(path, O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    return -1;
  }
  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
    close(fd);
    return -1;
  }
  sf_sha256_ctx_t ctx;
  sf_sha256_init(&ctx);
  uint8_t io_buf[16384];
  for (;;) {
    ssize_t r = read(fd, io_buf, sizeof(io_buf));
    if (r < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      return -1;
    }
    if (r == 0) {
      break;
    }
    sf_sha256_update(&ctx, io_buf, (size_t)r);
  }
  if (close(fd) != 0) {
    return -1;
  }
  sf_sha256_final_hex(&ctx, out_hex);
  return 64;
}

static int sf_pipe_cloexec(int pipefd[2]) {
#if defined(__linux__) && defined(O_CLOEXEC)
  return pipe2(pipefd, O_CLOEXEC);
#else
  if (pipe(pipefd) != 0) {
    return -1;
  }
  if (fcntl(pipefd[0], F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(pipefd[1], F_SETFD, FD_CLOEXEC) != 0) {
    close(pipefd[0]);
    close(pipefd[1]);
    return -1;
  }
  return 0;
#endif
}

static int sf_dup2_clear_cloexec(int oldfd, int newfd) {
  /* A2-15: `dup2(fd, fd)` is a POSIX no-op that preserves `FD_CLOEXEC`.
   * Explicitly clear descriptor flags when oldfd == newfd so std streams
   * survive `execv`. */
  if (oldfd == newfd) {
    return fcntl(newfd, F_SETFD, 0) == 0 ? newfd : -1;
  }
  return dup2(oldfd, newfd);
}

#if defined(__linux__) && defined(SYS_getdents64)
static int sf_close_via_proc_self_fd(void) {
  int dirfd = open("/proc/self/fd", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
  if (dirfd < 0) {
    return -1;
  }
  /* Async-signal-safe post-fork enumeration of `/proc/self/fd` (`A2-16`):
   * collect open FDs >= 3 in a stack batch and close them across bounded passes
   * so kernel directory reindexing cannot skip high FDs. */
  char buf[4096];
  int batch[256];
  for (int pass = 0; pass < 32; pass++) {
    if (pass > 0 && lseek(dirfd, 0, SEEK_SET) < 0) {
      close(dirfd);
      return -1;
    }
    int closed_in_pass = 0;
    for (;;) {
      long nread = syscall(SYS_getdents64, dirfd, buf, sizeof(buf));
      if (nread < 0) {
        if (errno == EINTR) {
          continue;
        }
        close(dirfd);
        return -1;
      }
      if (nread == 0) {
        break;
      }
      int bcount = 0;
      long pos = 0;
      while (pos + 19L <= nread) {
        uint16_t reclen = 0U;
        memcpy(&reclen, buf + pos + 16, sizeof(reclen));
        if (reclen < 19U || pos + (long)reclen > nread) {
          close(dirfd);
          return -1;
        }
        const char *name = buf + pos + 19;
        size_t max_name = (size_t)reclen - 19U;
        long val = 0;
        int valid = 0;
        for (size_t k = 0U; k < max_name && name[k] != '\0'; k++) {
          if (name[k] < '0' || name[k] > '9') {
            valid = 0;
            break;
          }
          if (val > 214748364L) {
            valid = 0;
            break;
          }
          val = val * 10L + (long)(name[k] - '0');
          valid = 1;
        }
        if (valid && val >= 3L && (int)val != dirfd) {
          if (bcount < 256) {
            batch[bcount++] = (int)val;
          } else {
            (void)close((int)val);
            closed_in_pass++;
          }
        }
        pos += (long)reclen;
      }
      for (int i = 0; i < bcount; i++) {
        (void)close(batch[i]);
        closed_in_pass++;
      }
    }
    if (closed_in_pass == 0) {
      break;
    }
  }
  close(dirfd);
  return 0;
}
#endif

static void sf_close_extra_fds(void) {
#if defined(__linux__) && defined(SYS_close_range)
  if (syscall(SYS_close_range, 3U, ~0U, 0U) == 0) {
    return;
  }
#endif
#if defined(__linux__) && defined(SYS_getdents64)
  if (sf_close_via_proc_self_fd() == 0) {
    return;
  }
#endif
  /* A2-16: When neither `close_range` nor `/proc/self/fd` is available,
   * clamp fallback scan to 65536 (never 4096) so high descriptors do not leak. */
  long max_fd = sysconf(_SC_OPEN_MAX);
  if (max_fd < 3L || max_fd > 65536L) {
    max_fd = 65536L;
  }
  for (int fd = 3; fd < (int)max_fd; fd++) {
    (void)close(fd);
  }
}

static int sf_check_exec_regular(const char *candidate, char out[SF_CT_MAX_PATH]) {
  if (!candidate || candidate[0] != '/') {
    return -1;
  }
  char resolved[PATH_MAX];
  if (realpath(candidate, resolved) == NULL) {
    return -1;
  }
  size_t rlen = strlen(resolved);
  if (rlen == 0U || rlen >= SF_CT_MAX_PATH) {
    return -1;
  }
  struct stat st;
  if (stat(resolved, &st) != 0 || !S_ISREG(st.st_mode)) {
    return -1;
  }
  if (access(resolved, X_OK) != 0) {
    return -1;
  }
  memcpy(out, resolved, rlen + 1U);
  return 0;
}

/*
 * Resolve `objdump` to a canonical absolute pinned path without consulting `PATH`
 * (`A2-09`). If `SELUNE_CT_GATE_OBJDUMP` is set, it MUST itself be an absolute path
 * to an executable regular file (otherwise fail closed without falling back).
 */
static int sf_resolve_pinned_objdump(char out[SF_CT_MAX_PATH]) {
  const char *env_override = getenv("SELUNE_CT_GATE_OBJDUMP");
  if (env_override != NULL && env_override[0] != '\0') {
    return sf_check_exec_regular(env_override, out);
  }
  static const char *const k_trusted_objdump_paths[] = {
    "/usr/bin/objdump",
    "/bin/objdump",
    "/usr/local/bin/objdump",
  };
  for (size_t i = 0U;
       i < sizeof(k_trusted_objdump_paths) / sizeof(k_trusted_objdump_paths[0]);
       i++) {
    if (sf_check_exec_regular(k_trusted_objdump_paths[i], out) == 0) {
      return 0;
    }
  }
  return -1;
}

static int sf_execv_capture_stdout(
  const char *abs_exe,
  char *const argv[],
  size_t max_bytes,
  uint8_t **out_buf,
  size_t *out_len
) {
  if (!abs_exe || abs_exe[0] != '/' || !argv || !out_buf || !out_len || max_bytes == 0U) {
    return -1;
  }
  *out_buf = NULL;
  *out_len = 0U;
  int pipefd[2];
  if (sf_pipe_cloexec(pipefd) != 0) {
    return -1;
  }
  pid_t pid = fork();
  if (pid < 0) {
    close(pipefd[0]);
    close(pipefd[1]);
    return -1;
  }
  if (pid == 0) {
    close(pipefd[0]);
    if (sf_dup2_clear_cloexec(pipefd[1], STDOUT_FILENO) < 0) {
      _exit(126);
    }
    if (pipefd[1] != STDOUT_FILENO) {
      close(pipefd[1]);
    }
    int devnull = open("/dev/null", O_RDWR | O_CLOEXEC);
    if (devnull < 0) {
      _exit(126);
    }
    if (sf_dup2_clear_cloexec(devnull, STDIN_FILENO) < 0 ||
        sf_dup2_clear_cloexec(devnull, STDERR_FILENO) < 0) {
      _exit(126);
    }
    if (devnull != STDIN_FILENO && devnull != STDOUT_FILENO && devnull != STDERR_FILENO) {
      close(devnull);
    }
    sf_close_extra_fds();
    execv(abs_exe, argv);
    _exit(127);
  }
  close(pipefd[1]);
  size_t cap = max_bytes < 262144U ? max_bytes : 262144U;
  if (cap < 4096U) {
    cap = 4096U;
  }
  size_t total = 0U;
  uint8_t *buf = (uint8_t *)malloc(cap);
  int read_err = (buf == NULL);
  while (!read_err) {
    if (total == cap) {
      if (cap >= max_bytes) {
        read_err = 1;
        break;
      }
      size_t next_cap = cap * 2U;
      if (next_cap > max_bytes) {
        next_cap = max_bytes;
      }
      uint8_t *grown = (uint8_t *)realloc(buf, next_cap);
      if (!grown) {
        read_err = 1;
        break;
      }
      buf = grown;
      cap = next_cap;
    }
    ssize_t r = read(pipefd[0], buf + total, cap - total);
    if (r < 0) {
      if (errno == EINTR) {
        continue;
      }
      read_err = 1;
      break;
    }
    if (r == 0) {
      break;
    }
    total += (size_t)r;
  }
  close(pipefd[0]);
  int status = 0;
  while (waitpid(pid, &status, 0) < 0) {
    if (errno != EINTR) {
      read_err = 1;
      break;
    }
  }
  if (read_err || !WIFEXITED(status) || WEXITSTATUS(status) != 0 || total == 0U) {
    free(buf);
    return -1;
  }
  *out_buf = buf;
  *out_len = total;
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_resolve_objdump_path(uint8_t *out_buf, int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
  char objdump_abs[SF_CT_MAX_PATH];
  if (sf_resolve_pinned_objdump(objdump_abs) != 0) {
    return -1;
  }
  return sf_copy_cstr(objdump_abs, out_buf, cap);
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_objdump_version(uint8_t *out_buf, int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
  char objdump_abs[SF_CT_MAX_PATH];
  if (sf_resolve_pinned_objdump(objdump_abs) != 0) {
    return -1;
  }
  char *const argv[] = { objdump_abs, (char *)"--version", NULL };
  uint8_t *buf = NULL;
  size_t total = 0U;
  if (sf_execv_capture_stdout(objdump_abs, argv, 65536U, &buf, &total) != 0) {
    return -1;
  }
  size_t line_len = 0U;
  while (line_len < total && buf[line_len] != '\n' && buf[line_len] != '\r') {
    line_len++;
  }
  while (line_len > 0U && (buf[line_len - 1U] == ' ' || buf[line_len - 1U] == '\t')) {
    line_len--;
  }
  if (line_len == 0U) {
    free(buf);
    return -1;
  }
  if (line_len > (size_t)cap) {
    line_len = (size_t)cap;
  }
  memcpy(out_buf, buf, line_len);
  free(buf);
  return (int32_t)line_len;
}

/*
 * Safely execute `<pinned_objdump> -d -- <binary_path>` via fork()+execv()
 * (no PATH lookup, no shell) with strict O_CLOEXEC pipe creation, `dup2(fd, fd)`
 * FD_CLOEXEC clearing (`A2-15`), and child FD hygiene (`A2-16`), returning the
 * captured disassembly bytes as an owned MoonBit `Bytes` (`V032-H-006`, `A2-09`).
 * Returns empty `Bytes` if the target file is invalid or pinned `objdump` fails.
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t sf_ct_run_objdump_disasm(
  const uint8_t *path_buf,
  int32_t path_len
) {
  char path[SF_CT_MAX_PATH];
  if (sf_copy_cpath(path_buf, path_len, path) != 0) {
    return moonbit_make_bytes(0, 0);
  }
  struct stat st;
  if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) {
    return moonbit_make_bytes(0, 0);
  }
  char objdump_abs[SF_CT_MAX_PATH];
  if (sf_resolve_pinned_objdump(objdump_abs) != 0) {
    return moonbit_make_bytes(0, 0);
  }
  char *const argv[] = { objdump_abs, (char *)"-d", (char *)"--", path, NULL };
  uint8_t *buf = NULL;
  size_t total = 0U;
  if (sf_execv_capture_stdout(objdump_abs, argv, SF_CT_MAX_OBJDUMP_BYTES, &buf, &total) != 0) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)total);
  memcpy(out, buf, total);
  free(buf);
  return out;
}

static int sf_fsync_parent_dir(const char *path) {
  char dir[SF_CT_MAX_PATH];
  const char *slash = strrchr(path, '/');
  if (!slash) {
    dir[0] = '.';
    dir[1] = '\0';
  } else if (slash == path) {
    dir[0] = '/';
    dir[1] = '\0';
  } else {
    size_t dlen = (size_t)(slash - path);
    if (dlen >= sizeof(dir)) {
      return -1;
    }
    memcpy(dir, path, dlen);
    dir[dlen] = '\0';
  }
  int dfd = open(dir, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
  if (dfd < 0) {
    return -1;
  }
  int rc = fsync(dfd);
  int saved = errno;
  int crc = close(dfd);
  if (rc != 0 && saved != EINVAL && saved != EROFS && saved != EBADF) {
    return -1;
  }
  if (crc != 0) {
    return -1;
  }
  return 0;
}

static int32_t sf_ct_write_file_atomic_at_tmp_c(
  const char *path,
  const char *tmp_path,
  const uint8_t *data_buf,
  int32_t data_len
) {
  if (!path || path[0] == '\0' || !tmp_path || tmp_path[0] == '\0' ||
      strcmp(path, tmp_path) == 0 || data_len < 0) {
    return -1;
  }
  if (data_len > 0 && !data_buf) {
    return -1;
  }
  /* Strictly exclusive creation (O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC):
   * any colliding temporary name or symlink fails closed without modifying
   * either the colliding temp entry or the destination receipt (`V032-H-006`). */
  int fd = open(
    tmp_path,
    O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
    0644
  );
  if (fd < 0) {
    return -1;
  }
  int32_t off = 0;
  while (off < data_len) {
    ssize_t w = write(fd, data_buf + off, (size_t)(data_len - off));
    if (w < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      unlink(tmp_path);
      return -1;
    }
    if (w == 0) {
      close(fd);
      unlink(tmp_path);
      return -1;
    }
    off += (int32_t)w;
  }
  if (fsync(fd) != 0) {
    close(fd);
    unlink(tmp_path);
    return -1;
  }
  if (close(fd) != 0) {
    unlink(tmp_path);
    return -1;
  }
  if (rename(tmp_path, path) != 0) {
    unlink(tmp_path);
    return -1;
  }
  if (sf_fsync_parent_dir(path) != 0) {
    return -1;
  }
  return 0;
}

static _Atomic uint64_t g_sf_ct_tmp_seq = 0ULL;

MOONBIT_FFI_EXPORT
int32_t sf_ct_write_file_atomic_with_tmp(
  const uint8_t *path_buf,
  int32_t path_len,
  const uint8_t *tmp_buf,
  int32_t tmp_len,
  const uint8_t *data_buf,
  int32_t data_len
) {
  char path[SF_CT_MAX_PATH];
  char tmp_path[SF_CT_MAX_PATH];
  if (sf_copy_cpath(path_buf, path_len, path) != 0 ||
      sf_copy_cpath(tmp_buf, tmp_len, tmp_path) != 0) {
    return -1;
  }
  return sf_ct_write_file_atomic_at_tmp_c(path, tmp_path, data_buf, data_len);
}

MOONBIT_FFI_EXPORT
int32_t sf_ct_write_file_atomic(
  const uint8_t *path_buf,
  int32_t path_len,
  const uint8_t *data_buf,
  int32_t data_len
) {
  char path[SF_CT_MAX_PATH];
  if (sf_copy_cpath(path_buf, path_len, path) != 0 || data_len < 0) {
    return -1;
  }
  if (data_len > 0 && !data_buf) {
    return -1;
  }
  uint64_t seq = atomic_fetch_add_explicit(&g_sf_ct_tmp_seq, 1ULL, memory_order_relaxed) + 1ULL;
  uint64_t ts = sf_ct_now_ns();
  char tmp_path[SF_CT_MAX_PATH];
  int n = snprintf(
    tmp_path,
    sizeof(tmp_path),
    "%s.tmp.%ld.%llu.%llu",
    path,
    (long)getpid(),
    (unsigned long long)seq,
    (unsigned long long)ts
  );
  if (n <= 0 || (size_t)n >= sizeof(tmp_path)) {
    return -1;
  }
  return sf_ct_write_file_atomic_at_tmp_c(path, tmp_path, data_buf, data_len);
}
