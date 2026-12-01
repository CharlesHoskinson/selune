/*
 * Portable C11 high-resolution cycle timer, hardware-feature (uname / aarch64
 * HWCAP_DIT / PSTATE.DIT / x86_64 rdtsc / POSIX CLOCK_MONOTONIC_RAW) probe,
 * CPU affinity pinning, compiler black-box barrier, and atomic receipt writer
 * for hoskinson/silverfire_ct/native_runner (`native` target only).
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

#define SF_CT_MAX_PATH 1024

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

/* Counter frequency in Hz (`cntfrq_el0` on aarch64, 0 on unknown rdtsc, 1e9 on monotonic ns). */
MOONBIT_FFI_EXPORT
uint64_t sf_ct_read_timer_freq(void) {
#if defined(__aarch64__)
  uint64_t freq = 0;
  __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(freq));
  return freq;
#elif defined(__x86_64__) || defined(_M_X64)
  return 0ULL;
#else
  return 1000000000ULL;
#endif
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
  char tmp_path[SF_CT_MAX_PATH];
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
