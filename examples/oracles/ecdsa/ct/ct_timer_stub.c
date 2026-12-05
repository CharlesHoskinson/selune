/*
 * Native timing, honest tick-step / frequency calibration, hardware-feature
 * (uname / aarch64 DIT / cntvct_el0 / x86_64 rdtsc), CPU pinning, compiler
 * optimization barrier, FIPS 180-4 SHA-256, safe `objdump -d` execution
 * (fork+execvp, no shell), file reading, and atomic file-write C stub for
 * hoskinson/ecdsa_ct_harness (`native` target only).
 */
#define _GNU_SOURCE
#define _POSIX_C_SOURCE 200809L

#include <moonbit.h>
#define MBCRYPTO_ENABLE_SFJ_CT 1
#include "../../../../libs/crypto_ffi/csrc/mbcrypto.c"
#include <errno.h>
#include <fcntl.h>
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

#if defined(__linux__)
#include <sched.h>
#include <sys/auxv.h>
#if defined(__aarch64__)
#include <asm/hwcap.h>
#ifndef HWCAP_DIT
#define HWCAP_DIT (1UL << 24)
#endif
#endif
#endif

#define CT_STUB_MAX_PATH 1024
#define CT_STUB_MAX_OBJDUMP_BYTES (64U * 1024U * 1024U)
#define CT_STUB_MAX_READ_FILE_BYTES (1024U * 1024U)

/* Monotonic raw nanosecond clock (immune to NTP slew adjustments). */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_now_ns(void) {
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
int32_t ct_stub_timer_source_id(void) {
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
uint64_t ct_stub_read_cntvct(void) {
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
  return ct_stub_now_ns();
#endif
}

static uint64_t ct_gcd_u64(uint64_t a, uint64_t b) {
  while (b != 0ULL) {
    uint64_t t = a % b;
    a = b;
    b = t;
  }
  return a;
}

/*
 * Nominal counter frequency in Hz:
 * - aarch64: hardware `cntfrq_el0`
 * - x86_64:  calibrated against `CLOCK_MONOTONIC_RAW` over ~10 ms
 * - POSIX:   derived from `clock_getres` (never hardcoded to 1 GHz)
 */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_read_cntfrq(void) {
#if defined(__aarch64__)
  uint64_t freq = 0;
  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(freq));
  return freq;
#elif defined(__x86_64__) || defined(_M_X64)
  uint64_t ns0 = ct_stub_now_ns();
  uint64_t c0 = ct_stub_read_cntvct();
  struct timespec req;
  req.tv_sec = 0;
  req.tv_nsec = 10000000L;
  nanosleep(&req, NULL);
  uint64_t c1 = ct_stub_read_cntvct();
  uint64_t ns1 = ct_stub_now_ns();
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
 * Empirically measure the hardware timer tick quantization step (in raw ticks)
 * by taking the GCD over up to 4096 nonzero consecutive counter transitions.
 * On ARMv9.2 Cortex-X925 (`cntfrq_el0 = 1 GHz`), this measures 16 ticks
 * (~16 ns / 62.5 MHz effective resolution).
 */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_measure_tick_step(void) {
  uint64_t gcd_step = 0ULL;
  uint64_t min_step = 0ULL;
  uint64_t deadline = ct_stub_now_ns() + 20000000ULL;
  uint64_t prev = ct_stub_read_cntvct();
  int transitions = 0;
  while (transitions < 4096) {
    uint64_t cur = ct_stub_read_cntvct();
    if (cur > prev) {
      uint64_t d = cur - prev;
      if (min_step == 0ULL || d < min_step) {
        min_step = d;
      }
      gcd_step = (gcd_step == 0ULL) ? d : ct_gcd_u64(gcd_step, d);
      prev = cur;
      transitions++;
      if (gcd_step == 1ULL && transitions >= 256) {
        break;
      }
    } else if (cur < prev) {
      prev = cur;
    }
    if ((transitions & 63) == 0 && ct_stub_now_ns() > deadline) {
      break;
    }
  }
  return (gcd_step > 0ULL) ? gcd_step : min_step;
}

/* Returns 1 if hardware advertises ARMv8.4 DIT in AT_HWCAP, 0 otherwise. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_has_hwcap_dit(void) {
#if defined(__linux__) && defined(__aarch64__)
  unsigned long hwcap = getauxval(AT_HWCAP);
  return (hwcap & HWCAP_DIT) != 0UL ? 1 : 0;
#else
  return 0;
#endif
}

/*
 * Honestly reads live PSTATE.DIT bit (bit 24 of system register S3_3_C4_C2_5)
 * WITHOUT modifying it.
 */
MOONBIT_FFI_EXPORT
int32_t ct_stub_read_pstate_dit(void) {
#if defined(__linux__) && defined(__aarch64__)
  if (ct_stub_has_hwcap_dit() == 0) {
    return -1;
  }
  uint64_t dit_reg = 0;
  __asm__ volatile("mrs %0, S3_3_C4_C2_5" : "=r"(dit_reg));
  return (int32_t)((dit_reg >> 24) & 1ULL);
#else
  return -1;
#endif
}

static int32_t copy_cstr_to_buf(const char *src, uint8_t *out_buf, int32_t cap) {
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
int32_t ct_stub_uname_machine(uint8_t *out_buf, int32_t cap) {
  struct utsname u;
  if (uname(&u) != 0) {
    return -1;
  }
  return copy_cstr_to_buf(u.machine, out_buf, cap);
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_uname_release(uint8_t *out_buf, int32_t cap) {
  struct utsname u;
  if (uname(&u) != 0) {
    return -1;
  }
  return copy_cstr_to_buf(u.release, out_buf, cap);
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_uname_nodename(uint8_t *out_buf, int32_t cap) {
  struct utsname u;
  if (uname(&u) != 0) {
    return -1;
  }
  return copy_cstr_to_buf(u.nodename, out_buf, cap);
}

/* Extracts the first `Features : ...` line from `/proc/cpuinfo` on Linux. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_cpuinfo_features(uint8_t *out_buf, int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
  FILE *fp = fopen("/proc/cpuinfo", "r");
  if (!fp) {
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

/* Compiler barrier preventing dead-code elimination of timed computations. */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_black_box_u64(uint64_t v) {
  __asm__ volatile("" : "+r"(v) : : "memory");
  return v;
}

/* Returns current CPU core ID, or -1 if unavailable. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_current_cpu(void) {
#if defined(__linux__)
  int cpu = sched_getcpu();
  return cpu >= 0 ? (int32_t)cpu : -1;
#else
  return -1;
#endif
}

/* Pins current thread to a single CPU core ID to avoid big.LITTLE migration jitter. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_pin_cpu(int32_t cpu_id) {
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

static int copy_cpath(const uint8_t *buf, int32_t len, char out[CT_STUB_MAX_PATH]) {
  if (!buf || len <= 0 || len >= CT_STUB_MAX_PATH) {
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
int32_t ct_stub_resolve_self_exe(uint8_t *out_buf, int32_t cap) {
  if (!out_buf || cap <= 0) {
    return -1;
  }
#if defined(__linux__)
  char resolved[CT_STUB_MAX_PATH];
  ssize_t n = readlink("/proc/self/exe", resolved, sizeof(resolved) - 1);
  if (n <= 0 || (size_t)n >= sizeof(resolved)) {
    return -1;
  }
  resolved[n] = '\0';
  return copy_cstr_to_buf(resolved, out_buf, cap);
#else
  return -1;
#endif
}

/* Reads a small regular file (<= 1 MiB) into an owned MoonBit `Bytes`. */
MOONBIT_FFI_EXPORT
moonbit_bytes_t ct_stub_read_file_bytes(
  const uint8_t *path_buf,
  int32_t path_len
) {
  char path[CT_STUB_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return moonbit_make_bytes(0, 0);
  }
  int fd = open(path, O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    return moonbit_make_bytes(0, 0);
  }
  struct stat st;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size < 0 ||
      (uint64_t)st.st_size > CT_STUB_MAX_READ_FILE_BYTES) {
    close(fd);
    return moonbit_make_bytes(0, 0);
  }
  size_t sz = (size_t)st.st_size;
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)sz);
  size_t off = 0U;
  while (off < sz) {
    ssize_t r = read(fd, out + off, sz - off);
    if (r < 0) {
      if (errno == EINTR) {
        continue;
      }
      close(fd);
      return moonbit_make_bytes(0, 0);
    }
    if (r == 0) {
      break;
    }
    off += (size_t)r;
  }
  close(fd);
  if (off != sz) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

/*
 * Safely execute `objdump -d <binary_path>` via fork()+execvp() (no shell)
 * and return the captured disassembly bytes as an owned MoonBit `Bytes`.
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t ct_stub_run_objdump_disasm(
  const uint8_t *path_buf,
  int32_t path_len
) {
  char path[CT_STUB_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return moonbit_make_bytes(0, 0);
  }
  struct stat st;
  if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) {
    return moonbit_make_bytes(0, 0);
  }
  int pipefd[2];
  if (pipe(pipefd) != 0) {
    return moonbit_make_bytes(0, 0);
  }
  pid_t pid = fork();
  if (pid < 0) {
    close(pipefd[0]);
    close(pipefd[1]);
    return moonbit_make_bytes(0, 0);
  }
  if (pid == 0) {
    close(pipefd[0]);
    if (dup2(pipefd[1], STDOUT_FILENO) < 0) {
      _exit(126);
    }
    close(pipefd[1]);
    int devnull = open("/dev/null", O_WRONLY);
    if (devnull >= 0) {
      dup2(devnull, STDERR_FILENO);
      close(devnull);
    }
    char *const argv[] = { (char *)"objdump", (char *)"-d", path, NULL };
    execvp("objdump", argv);
    _exit(127);
  }
  close(pipefd[1]);
  size_t cap = 262144U;
  size_t total = 0U;
  uint8_t *buf = (uint8_t *)malloc(cap);
  int read_err = (buf == NULL);
  while (!read_err) {
    if (total == cap) {
      if (cap >= CT_STUB_MAX_OBJDUMP_BYTES) {
        read_err = 1;
        break;
      }
      size_t next_cap = cap * 2U;
      if (next_cap > CT_STUB_MAX_OBJDUMP_BYTES) {
        next_cap = CT_STUB_MAX_OBJDUMP_BYTES;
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
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw((int32_t)total);
  memcpy(out, buf, total);
  free(buf);
  return out;
}

/* Writes a receipt file cleanly with fsync + atomic rename in its parent dir. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_write_file_atomic(
  const uint8_t *path_buf,
  int32_t path_len,
  const uint8_t *data_buf,
  int32_t data_len
) {
  char path[CT_STUB_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0 || data_len < 0) {
    return -1;
  }
  if (data_len > 0 && !data_buf) {
    return -1;
  }
  char tmp_path[CT_STUB_MAX_PATH];
  int n = snprintf(tmp_path, sizeof(tmp_path), "%s.tmp.%ld", path, (long)getpid());
  if (n <= 0 || (size_t)n >= sizeof(tmp_path)) {
    return -1;
  }
  int fd = open(tmp_path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0644);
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
  return 0;
}

/* =========================================================================
 * FIPS 180-4 SHA-256 streaming implementation for tool-computed source and
 * target binary digests (CR-06c).
 * ========================================================================= */

typedef struct {
  uint32_t h[8];
  uint64_t total_bytes;
  uint8_t buf[64];
  size_t buf_len;
} ct_sha256_ctx_t;

static const uint32_t CT_SHA256_K[64] = {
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

static inline uint32_t ct_rotr32(uint32_t x, uint32_t n) {
  return (x >> n) | (x << (32U - n));
}

static void ct_sha256_compress(ct_sha256_ctx_t *ctx, const uint8_t block[64]) {
  uint32_t w[64];
  for (int i = 0; i < 16; i++) {
    int j = i * 4;
    w[i] = ((uint32_t)block[j] << 24) |
           ((uint32_t)block[j + 1] << 16) |
           ((uint32_t)block[j + 2] << 8) |
           (uint32_t)block[j + 3];
  }
  for (int i = 16; i < 64; i++) {
    uint32_t s0 = ct_rotr32(w[i - 15], 7U) ^ ct_rotr32(w[i - 15], 18U) ^ (w[i - 15] >> 3);
    uint32_t s1 = ct_rotr32(w[i - 2], 17U) ^ ct_rotr32(w[i - 2], 19U) ^ (w[i - 2] >> 10);
    w[i] = w[i - 16] + s0 + w[i - 7] + s1;
  }

  uint32_t a = ctx->h[0];
  uint32_t b = ctx->h[1];
  uint32_t c = ctx->h[2];
  uint32_t d = ctx->h[3];
  uint32_t e = ctx->h[4];
  uint32_t f = ctx->h[5];
  uint32_t g = ctx->h[6];
  uint32_t h = ctx->h[7];

  for (int i = 0; i < 64; i++) {
    uint32_t S1 = ct_rotr32(e, 6U) ^ ct_rotr32(e, 11U) ^ ct_rotr32(e, 25U);
    uint32_t ch = (e & f) ^ ((~e) & g);
    uint32_t temp1 = h + S1 + ch + CT_SHA256_K[i] + w[i];
    uint32_t S0 = ct_rotr32(a, 2U) ^ ct_rotr32(a, 13U) ^ ct_rotr32(a, 22U);
    uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
    uint32_t temp2 = S0 + maj;

    h = g;
    g = f;
    f = e;
    e = d + temp1;
    d = c;
    c = b;
    b = a;
    a = temp1 + temp2;
  }

  ctx->h[0] += a;
  ctx->h[1] += b;
  ctx->h[2] += c;
  ctx->h[3] += d;
  ctx->h[4] += e;
  ctx->h[5] += f;
  ctx->h[6] += g;
  ctx->h[7] += h;
}

static void ct_sha256_init(ct_sha256_ctx_t *ctx) {
  ctx->h[0] = 0x6a09e667U;
  ctx->h[1] = 0xbb67ae85U;
  ctx->h[2] = 0x3c6ef372U;
  ctx->h[3] = 0xa54ff53aU;
  ctx->h[4] = 0x510e527fU;
  ctx->h[5] = 0x9b05688cU;
  ctx->h[6] = 0x1f83d9abU;
  ctx->h[7] = 0x5be0cd19U;
  ctx->total_bytes = 0ULL;
  ctx->buf_len = 0U;
}

static void ct_sha256_update(ct_sha256_ctx_t *ctx, const uint8_t *data, size_t len) {
  ctx->total_bytes += (uint64_t)len;
  size_t off = 0U;
  if (ctx->buf_len > 0U) {
    size_t need = 64U - ctx->buf_len;
    size_t take = len < need ? len : need;
    memcpy(ctx->buf + ctx->buf_len, data, take);
    ctx->buf_len += take;
    off += take;
    if (ctx->buf_len == 64U) {
      ct_sha256_compress(ctx, ctx->buf);
      ctx->buf_len = 0U;
    }
  }
  while (off + 64U <= len) {
    ct_sha256_compress(ctx, data + off);
    off += 64U;
  }
  if (off < len) {
    size_t rem = len - off;
    memcpy(ctx->buf, data + off, rem);
    ctx->buf_len = rem;
  }
}

static void ct_sha256_final_hex(ct_sha256_ctx_t *ctx, uint8_t out_hex[64]) {
  static const char HEX[] = "0123456789abcdef";
  uint64_t total_bits = ctx->total_bytes * 8ULL;
  ctx->buf[ctx->buf_len++] = 0x80U;
  if (ctx->buf_len > 56U) {
    memset(ctx->buf + ctx->buf_len, 0, 64U - ctx->buf_len);
    ct_sha256_compress(ctx, ctx->buf);
    ctx->buf_len = 0U;
  }
  memset(ctx->buf + ctx->buf_len, 0, 56U - ctx->buf_len);
  for (int i = 0; i < 8; i++) {
    ctx->buf[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xffULL);
  }
  ct_sha256_compress(ctx, ctx->buf);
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

static int32_t ct_sha256_open_path_hex(const char *path, uint8_t *out_hex, int32_t out_cap) {
  if (!path || !out_hex || out_cap < 64) {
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
  ct_sha256_ctx_t ctx;
  ct_sha256_init(&ctx);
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
    ct_sha256_update(&ctx, io_buf, (size_t)r);
  }
  if (close(fd) != 0) {
    return -1;
  }
  ct_sha256_final_hex(&ctx, out_hex);
  return 64;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_file_exists(const uint8_t *path_buf, int32_t path_len) {
  char path[CT_STUB_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return 0;
  }
  struct stat st;
  if (stat(path, &st) != 0) {
    return 0;
  }
  return S_ISREG(st.st_mode) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_sha256_bytes(
  const uint8_t *data_buf,
  int32_t data_len,
  uint8_t *out_hex,
  int32_t out_cap
) {
  if (!out_hex || out_cap < 64 || data_len < 0) {
    return -1;
  }
  if (data_len > 0 && !data_buf) {
    return -1;
  }
  ct_sha256_ctx_t ctx;
  ct_sha256_init(&ctx);
  if (data_len > 0) {
    ct_sha256_update(&ctx, data_buf, (size_t)data_len);
  }
  ct_sha256_final_hex(&ctx, out_hex);
  return 64;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_sha256_file(
  const uint8_t *path_buf,
  int32_t path_len,
  uint8_t *out_hex,
  int32_t out_cap
) {
  char path[CT_STUB_MAX_PATH];
  if (copy_cpath(path_buf, path_len, path) != 0) {
    return -1;
  }
  return ct_sha256_open_path_hex(path, out_hex, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_sha256_self_exe(
  const uint8_t *argv0_buf,
  int32_t argv0_len,
  uint8_t *out_hex,
  int32_t out_cap
) {
#if defined(__linux__)
  (void)argv0_buf;
  (void)argv0_len;
  return ct_sha256_open_path_hex("/proc/self/exe", out_hex, out_cap);
#else
  char path[CT_STUB_MAX_PATH];
  if (copy_cpath(argv0_buf, argv0_len, path) != 0) {
    return -1;
  }
  return ct_sha256_open_path_hex(path, out_hex, out_cap);
#endif
}

/* =========================================================================
 * Direct native bridge to production C guarded-arena RFC 6979 HMAC-DRBG
 * (`libs/crypto_ffi/csrc/mbcrypto.c`) for dudect timing + objdump coverage.
 * ========================================================================= */

MOONBIT_FFI_EXPORT
uint64_t ct_stub_c_vault_alloc_secret(const uint8_t *secret_bytes, int32_t len) {
  if (!secret_bytes || len != 32) {
    return 0ULL;
  }
  mbcrypto_handle_t h = 0ULL;
  int mlocked = 0;
  mbcrypto_status_t st = mbcrypto_secret_alloc_with_flags(
    32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h, &mlocked);
  if (st.code != MBCRYPTO_OK) {
    st = mbcrypto_secret_alloc_with_flags(
      32U, MBCRYPTO_ALLOC_BEST_EFFORT, &h, &mlocked);
    if (st.code != MBCRYPTO_OK) {
      return 0ULL;
    }
  }
  st = mbcrypto_secret_load(h, secret_bytes, 32U);
  if (st.code != MBCRYPTO_OK) {
    mbcrypto_secret_wipe_free(h);
    return 0ULL;
  }
  return h;
}

MOONBIT_FFI_EXPORT
uint64_t ct_stub_c_vault_derive_rfc6979_and_free(
  uint64_t secret_handle,
  const uint8_t *digest32,
  const uint8_t *order_be32
) {
  if (secret_handle == 0ULL || !digest32 || !order_be32) {
    return 0ULL;
  }
  mbcrypto_handle_t k_handle = 0ULL;
  mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k(
    secret_handle,
    digest32,
    order_be32,
    0U,
    MBCRYPTO_ALLOC_BEST_EFFORT,
    &k_handle
  );
  if (st.code != MBCRYPTO_OK || k_handle == 0ULL) {
    return 0ULL;
  }
  (void)mbcrypto_secret_wipe_free(k_handle);
  return k_handle;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_c_vault_free_secret(uint64_t secret_handle) {
  if (secret_handle == 0ULL) {
    return -1;
  }
  mbcrypto_status_t st = mbcrypto_secret_wipe_free(secret_handle);
  return st.code == MBCRYPTO_OK ? 0 : -1;
}

/* =========================================================================
 * Direct native bridge to ECDSA custody vault domain (`MBCRYPTO_DOMAIN_ECDSA_VAULT`)
 * calling `sf_ecdsa_vault_sign_s_rfc6979_ct` for live dudect + objdump coverage (`C9`).
 * ========================================================================= */

MOONBIT_FFI_EXPORT
uint64_t ct_stub_ecdsa_vault_alloc_secret(const uint8_t *secret_bytes, int32_t len) {
  if (!secret_bytes || len != 32) {
    return 0ULL;
  }
  mbcrypto_handle_t h = 0ULL;
  int mlocked = 0;
  mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
    MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h, &mlocked);
  if (st.code != MBCRYPTO_OK) {
    st = mbcrypto_secret_alloc_domain(
      MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_BEST_EFFORT, &h, &mlocked);
    if (st.code != MBCRYPTO_OK) {
      return 0ULL;
    }
  }
  st = mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h, secret_bytes, 32U);
  if (st.code != MBCRYPTO_OK) {
    (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h);
    return 0ULL;
  }
  return h;
}

MOONBIT_FFI_EXPORT
uint64_t ct_stub_ecdsa_vault_sign_s_rfc6979_ct(
  int32_t curve_id,
  uint64_t d_handle,
  const uint8_t *r_be32,
  const uint8_t *digest32,
  int32_t normalize_low_s
) {
  if (d_handle == 0ULL || !r_be32 || !digest32) {
    return 0ULL;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  uint8_t out_s[32];
  int was_high = 0;
  mbcrypto_status_t st = sf_ecdsa_vault_sign_s_rfc6979_ct(
    MBCRYPTO_DOMAIN_ECDSA_VAULT,
    cid,
    d_handle,
    r_be32,
    digest32,
    0U,
    normalize_low_s ? 1 : 0,
    out_s,
    &was_high
  );
  if (st.code != MBCRYPTO_OK) {
    return 0ULL;
  }
  uint64_t acc = (uint64_t)(was_high ? 1ULL : 2ULL);
  for (int i = 0; i < 8; i++) {
    acc ^= ((uint64_t)out_s[i] << (i * 8));
    acc ^= ((uint64_t)out_s[24 + i] << (i * 8));
  }
  return acc | 1ULL;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_sfj_vault_ct_available(void) {
  return sfj_vault_ct_available();
}

MOONBIT_FFI_EXPORT
uint64_t ct_stub_ecdsa_vault_sign_attempt_rfc6979_ct(
  int32_t curve_id,
  uint64_t d_handle,
  const uint8_t *digest32,
  int32_t normalize_low_s
) {
  if (d_handle == 0ULL || !digest32 || sfj_vault_ct_available() != 1) {
    return 0ULL;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  uint8_t out_r[32];
  uint8_t out_s[32];
  int was_high = 0;
  mbcrypto_status_t st = sf_ecdsa_vault_sign_attempt_rfc6979_ct(
    MBCRYPTO_DOMAIN_ECDSA_VAULT,
    cid,
    d_handle,
    digest32,
    0U,
    normalize_low_s ? 1 : 0,
    out_r,
    out_s,
    &was_high
  );
  if (st.code != MBCRYPTO_OK) {
    return 0ULL;
  }
  uint64_t acc = (uint64_t)(was_high ? 1ULL : 2ULL);
  for (int i = 0; i < 8; i++) {
    acc ^= ((uint64_t)out_r[i] << (i * 8));
    acc ^= ((uint64_t)out_s[24 + i] << (i * 8));
  }
  return acc | 1ULL;
}

/* Pre-measurement setup helper for SF-02 compliant `sf_ecdsa_vault_sign_s_rfc6979_ct`
 * timing workloads: derives the exact public `r = ([k]G).x mod n` matching
 * `(d_handle, digest32, retry_idx=0)` inside the mlocked vault so every timed call
 * satisfies C04-R01 in-vault `r` verification without exposing `k` or `d`. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_ecdsa_vault_derive_r_rfc6979(
  int32_t curve_id,
  uint64_t d_handle,
  const uint8_t *digest32,
  uint8_t *out_r32
) {
  if (d_handle == 0ULL || !digest32 || !out_r32) {
    return -1;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  uint8_t tmp_s[32];
  int was_high = 0;
  mbcrypto_status_t st = sf_ecdsa_vault_sign_attempt_rfc6979_ct(
    MBCRYPTO_DOMAIN_ECDSA_VAULT,
    cid,
    d_handle,
    digest32,
    0U,
    0,
    out_r32,
    tmp_s,
    &was_high
  );
  mbcrypto_secure_zero(tmp_s, sizeof(tmp_s));
  return st.code == MBCRYPTO_OK ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_ecdsa_vault_handle_alloc(
  int32_t curve_id,
  const uint8_t *secret_bytes,
  int32_t len,
  uint64_t *out_tok_gen
) {
  if (!secret_bytes || len != 32 || !out_tok_gen) {
    return -1;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  uint64_t tok = 0ULL;
  uint64_t gen = 0ULL;
  mbcrypto_status_t st = mbcrypto_vault_handle_alloc_from_bytes(
    cid, secret_bytes, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &tok, &gen);
  if (st.code != MBCRYPTO_OK) {
    st = mbcrypto_vault_handle_alloc_from_bytes(
      cid, secret_bytes, 32U, MBCRYPTO_ALLOC_BEST_EFFORT, &tok, &gen);
    if (st.code != MBCRYPTO_OK) {
      return -1;
    }
  }
  out_tok_gen[0] = tok;
  out_tok_gen[1] = gen;
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_ecdsa_vault_handle_free(
  int32_t curve_id,
  uint64_t d_token,
  uint64_t d_gen
) {
  if (d_token == 0ULL || d_gen == 0ULL) {
    return -1;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  mbcrypto_status_t st = mbcrypto_vault_handle_wipe_and_free(cid, d_token, d_gen);
  return st.code == MBCRYPTO_OK ? 0 : -1;
}

extern void ct_harness_set_force_sw_fallback(int force);
extern int ct_harness_get_force_sw_fallback(void);

MOONBIT_FFI_EXPORT
int32_t ct_stub_set_force_sw_fallback(int32_t force) {
  ct_harness_set_force_sw_fallback(force ? 1 : 0);
  return sfj_vault_ct_available();
}

/* Forced-fallback Step 1 (F-03 / V032-H-017 / A1-01):
 * Disables native hardware acceleration in ct_sfj_dispatch.c, verifies the
 * production in-vault pure-C11 CT fallback (`mbcrypto_vault_handle_sign_attempt_rfc6979_ct`
 * -> `sf_vault_scalar_mul_base_ct_ws`) succeeds cleanly with zero heap egress,
 * then derives the bound single-use RFC 6979 nonce handle for pure-MoonBit CT [k]G
 * differential coverage. Leaves native acceleration disabled until finish/abort restores it. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_ecdsa_vault_fallback_begin_k(
  int32_t curve_id,
  uint64_t d_token,
  uint64_t d_gen,
  const uint8_t *digest32,
  uint64_t *out_k_tok_gen,
  uint64_t *out_k_le4
) {
  if (d_token == 0ULL || d_gen == 0ULL || !digest32 || !out_k_tok_gen || !out_k_le4) {
    return -1;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  if (mbcrypto_curve_order_for_id(cid) == NULL) {
    return -1;
  }
  ct_harness_set_force_sw_fallback(1);
  if (sfj_vault_ct_available() != 0) {
    ct_harness_set_force_sw_fallback(0);
    return -2;
  }
  uint8_t probe_r[32];
  uint8_t probe_s[32];
  int probe_high = 0;
  mbcrypto_status_t probe_st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
    cid, d_token, d_gen, digest32, 0U, 0,
    probe_r, probe_s, &probe_high);
  if (probe_st.code != MBCRYPTO_OK) {
    ct_harness_set_force_sw_fallback(0);
    return -3;
  }

  uint64_t k_tok = 0ULL;
  uint64_t k_gen = 0ULL;
  mbcrypto_status_t st = mbcrypto_vault_handle_derive_rfc6979_k(
    cid, d_token, d_gen, digest32, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_tok, &k_gen);
  if (st.code != MBCRYPTO_OK) {
    st = mbcrypto_vault_handle_derive_rfc6979_k(
      cid, d_token, d_gen, digest32, 0U, MBCRYPTO_ALLOC_BEST_EFFORT, &k_tok, &k_gen);
    if (st.code != MBCRYPTO_OK) {
      ct_harness_set_force_sw_fallback(0);
      return -4;
    }
  }
  st = mbcrypto_vault_handle_read_u64_le4(cid, k_tok, k_gen, out_k_le4);
  if (st.code != MBCRYPTO_OK) {
    mbcrypto_secure_zero(out_k_le4, 4U * sizeof(uint64_t));
    (void)mbcrypto_vault_handle_wipe_and_free(cid, k_tok, k_gen);
    ct_harness_set_force_sw_fallback(0);
    return -5;
  }
  out_k_tok_gen[0] = k_tok;
  out_k_tok_gen[1] = k_gen;
  return 0;
}

/* Forced-fallback Step 3 (F-03):
 * Asserts native hardware acceleration is STILL disabled (sfj_vault_ct_available() == 0),
 * executes the single bound typed-handle vault scalar signer
 * (`mbcrypto_vault_handle_sign_scalar_ct`, which internally runs pure C11 CT
 * `sf_vault_scalar_mul_base_ct_sw` to verify r == ([k]G).x mod n), deterministically
 * wipes & frees k, and restores native hardware acceleration. */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_ecdsa_vault_fallback_finish_sign(
  int32_t curve_id,
  uint64_t d_token,
  uint64_t d_gen,
  uint64_t k_token,
  uint64_t k_gen,
  const uint8_t *r_be32,
  const uint8_t *digest32,
  int32_t normalize_low_s
) {
  uint64_t ret = 0ULL;
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  uint8_t out_s_vh[32];
  int was_high_vh = 0;

  if (d_token == 0ULL || d_gen == 0ULL || k_token == 0ULL || k_gen == 0ULL ||
      !r_be32 || !digest32) {
    goto cleanup;
  }
  if (ct_harness_get_force_sw_fallback() != 1 || sfj_vault_ct_available() != 0) {
    goto cleanup;
  }

  mbcrypto_status_t st = mbcrypto_vault_handle_sign_scalar_ct(
    cid,
    d_token,
    d_gen,
    k_token,
    k_gen,
    r_be32,
    digest32,
    normalize_low_s ? 1 : 0,
    out_s_vh,
    &was_high_vh
  );
  if (st.code != MBCRYPTO_OK) {
    goto cleanup;
  }

  {
    uint64_t acc = (uint64_t)(was_high_vh ? 1ULL : 2ULL);
    for (int i = 0; i < 8; i++) {
      acc ^= ((uint64_t)r_be32[i] << (i * 8));
      acc ^= ((uint64_t)out_s_vh[24 + i] << (i * 8));
    }
    ret = acc | 1ULL;
  }

cleanup:
  mbcrypto_secure_zero(out_s_vh, sizeof(out_s_vh));
  if (k_token != 0ULL && k_gen != 0ULL) {
    (void)mbcrypto_vault_handle_wipe_and_free(cid, k_token, k_gen);
  }
  ct_harness_set_force_sw_fallback(0);
  return ret;
}

MOONBIT_FFI_EXPORT
void ct_stub_ecdsa_vault_fallback_abort(
  int32_t curve_id,
  uint64_t k_token,
  uint64_t k_gen
) {
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  if (k_token != 0ULL && k_gen != 0ULL) {
    (void)mbcrypto_vault_handle_wipe_and_free(cid, k_token, k_gen);
  }
  ct_harness_set_force_sw_fallback(0);
}

/* Pure-C forced-fallback entry (F-03 / V032-H-017 / A1-01):
 * Disables native hardware acceleration throughout the call so the production
 * `mbcrypto_vault_handle_sign_attempt_rfc6979_ct` executes pure C11 CT
 * `sf_vault_scalar_mul_base_ct_ws` strictly inside the mlocked vault workspace
 * with zero stack or heap secret copies. */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_ecdsa_vault_sign_attempt_fallback_ct(
  int32_t curve_id,
  uint64_t d_token,
  uint64_t d_gen,
  const uint8_t *digest32,
  int32_t normalize_low_s
) {
  if (d_token == 0ULL || d_gen == 0ULL || !digest32) {
    return 0ULL;
  }
  uint32_t cid = (curve_id == 1) ? MBCRYPTO_CURVE_SECP256K1 : MBCRYPTO_CURVE_P256;
  uint8_t out_r[32];
  uint8_t out_s[32];
  int was_high = 0;
  ct_harness_set_force_sw_fallback(1);
  if (sfj_vault_ct_available() != 0) {
    ct_harness_set_force_sw_fallback(0);
    return 0ULL;
  }
  mbcrypto_status_t st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
    cid,
    d_token,
    d_gen,
    digest32,
    0U,
    normalize_low_s ? 1 : 0,
    out_r,
    out_s,
    &was_high
  );
  ct_harness_set_force_sw_fallback(0);
  if (st.code != MBCRYPTO_OK) {
    return 0ULL;
  }
  uint64_t acc = (uint64_t)(was_high ? 1ULL : 2ULL);
  for (int i = 0; i < 8; i++) {
    acc ^= ((uint64_t)out_r[i] << (i * 8));
    acc ^= ((uint64_t)out_s[24 + i] << (i * 8));
  }
  return acc | 1ULL;
}

MOONBIT_FFI_EXPORT
int32_t ct_stub_ecdsa_vault_free_secret(uint64_t secret_handle) {
  if (secret_handle == 0ULL) {
    return -1;
  }
  mbcrypto_status_t st = mbcrypto_secret_wipe_free_domain(
    MBCRYPTO_DOMAIN_ECDSA_VAULT, secret_handle);
  return st.code == MBCRYPTO_OK ? 0 : -1;
}

/* Test/statistical-audit helper: derives RFC 6979 nonce via production
 * `mbcrypto_rfc6979_sha256_derive_k`, copies 32 bytes for chi-squared/MSB
 * bias analysis, and immediately wipes & frees the ephemeral nonce slot. */
MOONBIT_FFI_EXPORT
int32_t ct_stub_c_vault_derive_rfc6979_bytes(
  uint64_t secret_handle,
  const uint8_t *digest32,
  const uint8_t *order_be32,
  uint8_t *out_k32
) {
  if (secret_handle == 0ULL || !digest32 || !order_be32 || !out_k32) {
    return -1;
  }
  mbcrypto_handle_t k_handle = 0ULL;
  mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k(
    secret_handle,
    digest32,
    order_be32,
    0U,
    MBCRYPTO_ALLOC_BEST_EFFORT,
    &k_handle
  );
  if (st.code != MBCRYPTO_OK || k_handle == 0ULL) {
    return -1;
  }
  mbcrypto_status_t rd = mbcrypto_secret_read_domain(
    MBCRYPTO_DOMAIN_GENERAL, k_handle, out_k32, 32U);
  (void)mbcrypto_secret_wipe_free(k_handle);
  return rd.code == MBCRYPTO_OK ? 0 : -1;
}
