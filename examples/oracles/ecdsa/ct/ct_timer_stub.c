/*
 * Native timing, hardware-feature (uname / aarch64 DIT / cntvct_el0), CPU pinning,
 * compiler optimization barrier, and atomic file-write C stub for
 * hoskinson/ecdsa_ct_harness (`native` target only).
 */
#define _GNU_SOURCE
#define _POSIX_C_SOURCE 200809L

#include <moonbit.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/utsname.h>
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
 * Serialized high-resolution cycle/counter read.
 * On aarch64 uses `isb; mrs %0, cntvct_el0; isb` to prevent out-of-order
 * instruction hoisting across the timing boundary.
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
#else
  return ct_stub_now_ns();
#endif
}

/* Counter frequency in Hz (`cntfrq_el0` on aarch64, 1e9 on monotonic ns fallback). */
MOONBIT_FFI_EXPORT
uint64_t ct_stub_read_cntfrq(void) {
#if defined(__aarch64__)
  uint64_t freq = 0;
  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(freq));
  return freq;
#else
  return 1000000000ULL;
#endif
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
 * Returns:
 *   1  -> HWCAP_DIT present AND PSTATE.DIT currently enabled (1)
 *   0  -> HWCAP_DIT present AND PSTATE.DIT currently disabled (0)
 *  -1  -> DIT unsupported on this CPU / OS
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
 * /proc/self/exe binary digests (CR-06c).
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
