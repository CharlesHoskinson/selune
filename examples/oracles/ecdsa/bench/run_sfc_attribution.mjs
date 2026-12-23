#!/usr/bin/env node
/**
 * Silverfire v0.4.0 — Exclusive Guarded Signing Cost Attribution Harness
 * Requirements: SFC-006, SFC-007, SFC-036, CFP-020
 *
 * Compiles and executes TWO strictly separated native binaries in scratch space
 * (never inside the git working tree):
 *   1. `sfc_prod_e2e`: Clean production-flag ELF (-DSELUNE_RELEASE_BUILD=1,
 *      zero ablation markers, zero test hooks), verified by
 *      `tools/bench/ablation_marker_guard.sh --mode release`. Measures
 *      production end-to-end guarded signing latency, cold mlock/vault
 *      admission in fresh processes, and all SFC-036 production invariants on
 *      the exact measured ELF SHA-256.
 *   2. `sfc_ablation_attr`: CFP-020 marked non-production attribution ELF
 *      embedding `SELUNE_NONPROD_ABLATION_ARTIFACT` + dedicated ELF section
 *      `.selune_nonprod_ablation` + distinct GNU Build-ID, restricted to
 *      pinned synthetic inputs, verified by BOTH:
 *        - `ablation_marker_guard.sh --mode ablation` (PASS), AND
 *        - `ablation_marker_guard.sh --mode release`  (REJECT — live negative control!).
 *      Measures exclusive per-stage costs with zero double counting and
 *      computes explicit unexplained residual `total - sum(exclusive_stages)`.
 *
 * Evidence policy:
 *   - evidence_ceiling: "L0"
 *   - promotes_to_ct: false
 *   - Unmeasured host cells and missed budgets are recorded honestly as "owed".
 */

import crypto from "node:crypto";
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  PREREGISTERED_SFC007_POLICY,
  computeBcaRatioUcb,
  deriveCReferenceBudget,
  summarizeSeries,
} from "./bootstrap_bca.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../../..");
const GUARD_SCRIPT = path.join(REPO_ROOT, "tools/bench/ablation_marker_guard.sh");

function parseArgs(argv) {
  const opts = {
    out: path.join(REPO_ROOT, "receipts/sfc-latency-attribution-baseline-v040.json"),
    scratchDir: os.tmpdir(),
    pairs: 100,
    iters: 120,
    microIters: 4000,
    coldRuns: 15,
    resamples: PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
    seed: PREREGISTERED_SFC007_POLICY.default_seed,
    cpu: null,
    cc: "clang",
    keepArtifacts: false,
    phase: "wave1_baseline_attribution",
  };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--out" && argv[i + 1]) opts.out = path.resolve(argv[++i]);
    else if (a === "--scratch" && argv[i + 1]) opts.scratchDir = path.resolve(argv[++i]);
    else if (a === "--pairs" && argv[i + 1]) opts.pairs = Number.parseInt(argv[++i], 10);
    else if (a === "--iters" && argv[i + 1]) opts.iters = Number.parseInt(argv[++i], 10);
    else if (a === "--micro-iters" && argv[i + 1]) opts.microIters = Number.parseInt(argv[++i], 10);
    else if (a === "--cold-runs" && argv[i + 1]) opts.coldRuns = Number.parseInt(argv[++i], 10);
    else if (a === "--resamples" && argv[i + 1]) opts.resamples = Number.parseInt(argv[++i], 10);
    else if (a === "--seed" && argv[i + 1]) opts.seed = Number.parseInt(argv[++i], 0) >>> 0;
    else if (a === "--cpu" && argv[i + 1]) opts.cpu = Number.parseInt(argv[++i], 10);
    else if (a === "--cc" && argv[i + 1]) opts.cc = argv[++i];
    else if (a === "--phase" && argv[i + 1]) opts.phase = argv[++i];
    else if (a === "--keep-artifacts") opts.keepArtifacts = true;
    else if (a === "-h" || a === "--help") {
      console.log(
        "Usage: node examples/oracles/ecdsa/bench/run_sfc_attribution.mjs " +
          "[--out PATH] [--scratch DIR] [--pairs 100] [--iters 120] " +
          "[--micro-iters 4000] [--cold-runs 15] [--resamples 10000] " +
          "[--seed 0x53464337] [--cpu N] [--cc clang] [--keep-artifacts]"
      );
      process.exit(0);
    }
  }
  return opts;
}

function sha256File(filePath) {
  const h = crypto.createHash("sha256");
  h.update(fs.readFileSync(filePath));
  return h.digest("hex");
}

function sha256String(str) {
  return crypto.createHash("sha256").update(str, "utf8").digest("hex");
}

function execQuiet(cmd, args, opts = {}) {
  return execFileSync(cmd, args, {
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
    ...opts,
  }).trim();
}

function detectHostInfo(requestedCpu) {
  const unameM = execQuiet("uname", ["-m"]);
  const arch = unameM === "aarch64" ? "arm64" : unameM === "x86_64" ? "x86_64" : unameM;
  const kernel = execQuiet("uname", ["-sr"]);
  const hostname = os.hostname();

  let pinnedCpu = requestedCpu;
  let coreModel = "unknown";
  let coreMaxMhz = null;

  try {
    const lscpuOut = execQuiet("lscpu", ["-e=CPU,MODELNAME,MAXMHZ"]);
    const lines = lscpuOut.split(/\r?\n/).slice(1).filter(Boolean);
    const parsed = lines.map((line) => {
      const m = line.trim().match(/^(\d+)\s+(.+?)\s+([0-9.]+|-)$/);
      if (!m) return null;
      return {
        cpu: Number.parseInt(m[1], 10),
        model: m[2].trim(),
        mhz: m[3] === "-" ? 0 : Number.parseFloat(m[3]),
      };
    }).filter(Boolean);

    if (pinnedCpu === null && parsed.length > 0) {
      // Pick the highest-frequency core (e.g., Cortex-X925 CPU 5 on muninn).
      parsed.sort((a, b) => b.mhz - a.mhz || a.cpu - b.cpu);
      pinnedCpu = parsed[0].cpu;
    }
    const chosen = parsed.find((p) => p.cpu === pinnedCpu);
    if (chosen) {
      coreModel = chosen.model;
      coreMaxMhz = chosen.mhz > 0 ? chosen.mhz : null;
    }
  } catch {
    if (pinnedCpu === null) pinnedCpu = 0;
  }

  let hasTaskset = false;
  try {
    execQuiet("which", ["taskset"]);
    hasTaskset = true;
  } catch {
    hasTaskset = false;
  }

  return {
    hostname,
    arch,
    uname_m: unameM,
    kernel,
    pinned_cpu: pinnedCpu,
    pinned_core_model: coreModel,
    pinned_core_max_mhz: coreMaxMhz,
    taskset_available: hasTaskset,
  };
}

function getGitInfo() {
  try {
    const head = execQuiet("git", ["-C", REPO_ROOT, "rev-parse", "HEAD"]);
    const tree = execQuiet("git", ["-C", REPO_ROOT, "rev-parse", "HEAD^{tree}"]);
    const dirty =
      execQuiet("git", ["-C", REPO_ROOT, "status", "--porcelain"]) !== "";
    return { git_head: head, git_tree_sha: tree, git_dirty: dirty };
  } catch {
    return { git_head: "unknown", git_tree_sha: "unknown", git_dirty: true };
  }
}

function readGnuBuildId(elfPath) {
  const out = execQuiet("readelf", ["-n", elfPath]);
  const m = out.match(/Build ID:\s*([0-9a-fA-F]+)/);
  return m ? m[1].toLowerCase() : "";
}

function elfReferencesSymbol(elfPath, symName) {
  const res = spawnSync("nm", ["-u", elfPath], { encoding: "utf8" });
  const text = (res.stdout || "") + "\n" + (res.stderr || "");
  return text.split(/\r?\n/).some((line) => line.trim().endsWith(` ${symName}`) || line.trim() === symName);
}

function runGuardCheck(mode, elfPath, extraArgs = []) {
  const args = ["--mode", mode, "--json", ...extraArgs, elfPath];
  const res = spawnSync(GUARD_SCRIPT, args, { encoding: "utf8" });
  let parsed = null;
  try {
    parsed = JSON.parse((res.stdout || "").trim());
  } catch {
    parsed = { parse_error: true, stdout: res.stdout, stderr: res.stderr };
  }
  return {
    exit_code: res.status ?? 1,
    passed: res.status === 0,
    report: parsed,
  };
}

function runPinned(hostInfo, binPath, args) {
  const cmd = hostInfo.taskset_available ? "taskset" : binPath;
  const fullArgs = hostInfo.taskset_available
    ? ["-c", String(hostInfo.pinned_cpu), binPath, ...args]
    : args;
  const res = spawnSync(cmd, fullArgs, {
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
  });
  if (res.status !== 0) {
    throw new Error(
      `Binary failed (exit=${res.status}): ${binPath} ${args.join(" ")}\nstderr: ${res.stderr}`
    );
  }
  return res.stdout;
}

/**
 * Generate the clean production-flag C source (`sfc_prod_e2e.c`).
 * Zero ablation markers, zero test hooks, links production `mbcrypto_prod.o`
 * and `sfj_ct_*.o`.
 */
function generateProdE2eSource() {
  return String.raw`#define _GNU_SOURCE
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "csrc/mbcrypto.h"
#include "sfj_ct_deps/sf_jasmin_abi.h"

extern SFJ_HIDDEN int sfj_arm_dit_is_active(void);
extern SFJ_HIDDEN int32_t sfj_vault_ct_available(void);
extern SFJ_HIDDEN int32_t sfj_vault_last_dit_posture(void);

static const uint8_t K1_PRIV[32] = {
  0xc9,0xaf,0xa9,0xd8,0x45,0xba,0x75,0x16,0x6b,0x5c,0x21,0x57,0x67,0xb1,0xd6,0x93,
  0x4e,0x50,0xc3,0xdb,0x36,0xe8,0x9b,0x12,0x7b,0x8a,0x62,0x2b,0x12,0x0f,0x67,0x21
};
static const uint8_t K1_PUB_EXPECTED[33] = {
  0x03,0x2c,0x8c,0x31,0xfc,0x9f,0x99,0x0c,0x6b,0x55,0xe3,0x86,0x5a,0x18,0x4a,0x4c,
  0xe5,0x0e,0x09,0x48,0x1f,0x2e,0xae,0xb3,0xe6,0x0e,0xc1,0xce,0xa1,0x3a,0x6a,0xe6,0x45
};
static const uint8_t K1_DIGEST[32] = {
  0xaf,0x2b,0xdb,0xe1,0xaa,0x9b,0x6e,0xc1,0xe2,0xad,0xe1,0xd6,0x94,0xf4,0x1f,0xc7,
  0x1a,0x83,0x1d,0x02,0x68,0xe9,0x89,0x15,0x62,0x11,0x3d,0x8a,0x62,0xad,0xd1,0xbf
};
static const uint8_t K1_EXP_R[32] = {
  0x43,0x23,0x10,0xe3,0x2c,0xb8,0x0e,0xb6,0x50,0x3a,0x26,0xce,0x83,0xcc,0x16,0x5c,
  0x78,0x3b,0x87,0x08,0x45,0xfb,0x8a,0xad,0x6d,0x97,0x08,0x89,0xfc,0xd7,0xa6,0xc8
};
static const uint8_t K1_EXP_S[32] = {
  0x53,0x01,0x28,0xb6,0xb8,0x1c,0x54,0x88,0x74,0xa6,0x30,0x5d,0x93,0xed,0x07,0x1c,
  0xa6,0xe0,0x50,0x74,0xd8,0x58,0x63,0xd4,0x05,0x6c,0xe8,0x9b,0x02,0xbf,0xab,0x69
};

static const uint8_t P256_PRIV[32] = {
  0xc9,0xaf,0xa9,0xd8,0x45,0xba,0x75,0x16,0x6b,0x5c,0x21,0x57,0x67,0xb1,0xd6,0x93,
  0x4e,0x50,0xc3,0xdb,0x36,0xe8,0x9b,0x12,0x7b,0x8a,0x62,0x2b,0x12,0x0f,0x67,0x21
};
static const uint8_t P256_PUB_EXPECTED[33] = {
  0x03,0x60,0xfe,0xd4,0xba,0x25,0x5a,0x9d,0x31,0xc9,0x61,0xeb,0x74,0xc6,0x35,0x6d,
  0x68,0xc0,0x49,0xb8,0x92,0x3b,0x61,0xfa,0x6c,0xe6,0x69,0x62,0x2e,0x60,0xf2,0x9f,0xb6
};
static const uint8_t P256_DIGEST[32] = {
  0x9f,0x86,0xd0,0x81,0x88,0x4c,0x7d,0x65,0x9a,0x2f,0xea,0xa0,0xc5,0x5a,0xd0,0x15,
  0xa3,0xbf,0x4f,0x1b,0x2b,0x0b,0x82,0x2c,0xd1,0x5d,0x6c,0x15,0xb0,0xf0,0x0a,0x08
};
static const uint8_t P256_EXP_R[32] = {
  0xf1,0xab,0xb0,0x23,0x51,0x83,0x51,0xcd,0x71,0xd8,0x81,0x56,0x7b,0x1e,0xa6,0x63,
  0xed,0x3e,0xfc,0xf6,0xc5,0x13,0x2b,0x35,0x4f,0x28,0xd3,0xb0,0xb7,0xd3,0x83,0x67
};
static const uint8_t P256_EXP_S[32] = {
  0x01,0x9f,0x41,0x13,0x74,0x2a,0x2b,0x14,0xbd,0x25,0x92,0x6b,0x49,0xc6,0x49,0x15,
  0x5f,0x26,0x7e,0x60,0xd3,0x81,0x4b,0x4c,0x0c,0xc8,0x42,0x50,0xe4,0x6f,0x00,0x83
};

static inline uint64_t now_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC_RAW, &ts);
  return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static int is_all_zero(const uint8_t *buf, size_t len) {
  uint8_t acc = 0;
  for (size_t i = 0; i < len; ++i) acc |= buf[i];
  return acc == 0;
}

static void print_hex(const uint8_t *buf, size_t len) {
  for (size_t i = 0; i < len; ++i) printf("%02x", buf[i]);
}

static uint32_t xorshift32(uint32_t *st) {
  uint32_t x = *st;
  x ^= x << 13;
  x ^= x >> 17;
  x ^= x << 5;
  *st = x;
  return x;
}

static int run_cold_only(void) {
  uint64_t tok = 0, gen = 0;
  uint8_t r[32], s[32];
  int high_s = 0;
  uint64_t t0 = now_ns();
  mbcrypto_status_t st_alloc = mbcrypto_vault_handle_alloc_from_bytes(
      MBCRYPTO_CURVE_SECP256K1, K1_PRIV, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &tok, &gen);
  uint64_t t1 = now_ns();
  if (st_alloc.code != MBCRYPTO_OK) {
    fprintf(stderr, "cold alloc failed: code=%u detail=%u\n", st_alloc.code, st_alloc.detail);
    return 1;
  }
  mbcrypto_status_t st_sign = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      MBCRYPTO_CURVE_SECP256K1, tok, gen, K1_DIGEST, 0U, 1, r, s, &high_s);
  uint64_t t2 = now_ns();
  if (st_sign.code != MBCRYPTO_OK || memcmp(r, K1_EXP_R, 32U) != 0 || memcmp(s, K1_EXP_S, 32U) != 0) {
    fprintf(stderr, "cold first sign failed or mismatch\n");
    return 1;
  }
  mbcrypto_status_t st_free = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, tok, gen);
  uint64_t t3 = now_ns();
  if (st_free.code != MBCRYPTO_OK) return 1;
  printf("{\"cold_vault_admission_ns\":%" PRIu64 ",\"cold_first_sign_ns\":%" PRIu64 ",\"cold_wipe_free_ns\":%" PRIu64 ",\"cold_total_ns\":%" PRIu64 "}\n",
         t1 - t0, t2 - t1, t3 - t2, t3 - t0);
  return 0;
}

static int run_invariants(void) {
  uint64_t k1_tok = 0, k1_gen = 0, p256_tok = 0, p256_gen = 0;
  mbcrypto_status_t st;

  /* 1. Vault strict mlocked admission + handle isolation */
  st = mbcrypto_vault_handle_alloc_from_bytes(
      MBCRYPTO_CURVE_SECP256K1, K1_PRIV, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k1_tok, &k1_gen);
  int vault_k1_alloc = (st.code == MBCRYPTO_OK && mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen) == 1);
  st = mbcrypto_vault_handle_alloc_from_bytes(
      MBCRYPTO_CURVE_P256, P256_PRIV, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &p256_tok, &p256_gen);
  int vault_p256_alloc = (st.code == MBCRYPTO_OK && mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_P256, p256_tok, p256_gen) == 1);

  uint8_t r_tmp[32], s_tmp[32];
  int high_s = 0;
  mbcrypto_status_t cross_curve_st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      MBCRYPTO_CURVE_P256, k1_tok, k1_gen, P256_DIGEST, 0U, 1, r_tmp, s_tmp, &high_s);
  int cross_curve_rejected = (cross_curve_st.code != MBCRYPTO_OK && is_all_zero(r_tmp, 32U) && is_all_zero(s_tmp, 32U));

  /* 2. Stored-key pubkey derivation + frozen RFC 6979 KAT match */
  uint8_t k1_pub[33], k1_fp[32], p256_pub[33], p256_fp[32];
  mbcrypto_status_t pk1 = mbcrypto_vault_handle_derive_pub_and_fp_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, k1_pub, k1_fp);
  mbcrypto_status_t pp2 = mbcrypto_vault_handle_derive_pub_and_fp_ct(
      MBCRYPTO_CURVE_P256, p256_tok, p256_gen, p256_pub, p256_fp);
  int pub_match = (pk1.code == MBCRYPTO_OK && pp2.code == MBCRYPTO_OK &&
                   memcmp(k1_pub, K1_PUB_EXPECTED, 33U) == 0 &&
                   memcmp(p256_pub, P256_PUB_EXPECTED, 33U) == 0);

  uint64_t wipes_before = mbcrypto_secret_arena_wipe_count();

  /* 3. DIT posture & caller-state preservation */
  int dit_cap = sfj_cpu_has_arm_dit();
  int vault_ct_avail = sfj_vault_ct_available();
  int dit_before0 = sfj_arm_dit_is_active();
  mbcrypto_status_t sk1 = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 0U, 1, r_tmp, s_tmp, &high_s);
  int k1_kat_ok = (sk1.code == MBCRYPTO_OK && memcmp(r_tmp, K1_EXP_R, 32U) == 0 && memcmp(s_tmp, K1_EXP_S, 32U) == 0);
  int dit_posture_k1 = sfj_vault_last_dit_posture();
  int dit_after0 = sfj_arm_dit_is_active();

  mbcrypto_status_t sp2 = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      MBCRYPTO_CURVE_P256, p256_tok, p256_gen, P256_DIGEST, 0U, 1, r_tmp, s_tmp, &high_s);
  int p256_kat_ok = (sp2.code == MBCRYPTO_OK && memcmp(r_tmp, P256_EXP_R, 32U) == 0 && memcmp(s_tmp, P256_EXP_S, 32U) == 0);
  int dit_posture_p256 = sfj_vault_last_dit_posture();
  int dit_after_p256 = sfj_arm_dit_is_active();

  /* Also verify caller DIT=1 preservation on ARM64 */
  int dit_preserve_one_ok = 1;
#if defined(__aarch64__)
  uint64_t outer_saved = sfj_arm_dit_enter();
  int dit_before1 = sfj_arm_dit_is_active();
  mbcrypto_status_t sk1_d1 = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 0U, 1, r_tmp, s_tmp, &high_s);
  int dit_after1 = sfj_arm_dit_is_active();
  sfj_arm_dit_leave(outer_saved);
  int dit_restored_outer = sfj_arm_dit_is_active();
  dit_preserve_one_ok = (sk1_d1.code == MBCRYPTO_OK && dit_before1 == 1 && dit_after1 == 1 && dit_restored_outer == dit_before0);
  int dit_pass = (dit_cap == 1 && vault_ct_avail == 1 &&
                  dit_posture_k1 == SFJ_DIT_ENFORCED && dit_posture_p256 == SFJ_DIT_ENFORCED &&
                  dit_before0 == dit_after0 && dit_before0 == dit_after_p256 && dit_preserve_one_ok);
#else
  int dit_pass = (vault_ct_avail == 1 &&
                  dit_posture_k1 == SFJ_DIT_ASSUMED && dit_posture_p256 == SFJ_DIT_ASSUMED);
#endif

  /* 4. SF-02 r-from-k check (positive + tampered r negative control + k replay reject) */
  uint64_t k_tok = 0, k_gen = 0;
  mbcrypto_status_t dk_ok = mbcrypto_vault_handle_derive_rfc6979_k(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_tok, &k_gen);
  uint8_t s_split[32];
  mbcrypto_status_t split_ok = mbcrypto_vault_handle_sign_scalar_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, k_tok, k_gen, K1_EXP_R, K1_DIGEST, 1, s_split, &high_s);
  int sf02_pos = (dk_ok.code == MBCRYPTO_OK && split_ok.code == MBCRYPTO_OK && memcmp(s_split, K1_EXP_S, 32U) == 0);

  /* Replay consumed k must fail closed */
  mbcrypto_status_t replay_st = mbcrypto_vault_handle_sign_scalar_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, k_tok, k_gen, K1_EXP_R, K1_DIGEST, 1, s_split, &high_s);
  int sf02_replay_rejected = (replay_st.code == MBCRYPTO_ERR_STALE_HANDLE && is_all_zero(s_split, 32U));
  (void)mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k_tok, k_gen);

  /* Tampered r negative control */
  uint64_t k_tok2 = 0, k_gen2 = 0;
  mbcrypto_status_t dk2 = mbcrypto_vault_handle_derive_rfc6979_k(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_tok2, &k_gen2);
  uint8_t r_bad[32];
  memcpy(r_bad, K1_EXP_R, 32U);
  r_bad[31] ^= 0x01U;
  memset(s_split, 0xAA, 32U);
  mbcrypto_status_t bad_r_st = mbcrypto_vault_handle_sign_scalar_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, k_tok2, k_gen2, r_bad, K1_DIGEST, 1, s_split, &high_s);
  int sf02_tamper_rejected = (dk2.code == MBCRYPTO_OK && bad_r_st.code != MBCRYPTO_OK && is_all_zero(s_split, 32U));
  (void)mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k_tok2, k_gen2);
  int sf02_pass = (sf02_pos && sf02_replay_rejected && sf02_tamper_rejected);

  /* 5. CFP-003 fail-closed output withhold on error paths */
  memset(r_tmp, 0xCC, 32U);
  memset(s_tmp, 0xDD, 32U);
  mbcrypto_status_t bad_curve_st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      99U, k1_tok, k1_gen, K1_DIGEST, 0U, 1, r_tmp, s_tmp, &high_s);
  int bad_curve_withheld = (bad_curve_st.code != MBCRYPTO_OK && is_all_zero(r_tmp, 32U) && is_all_zero(s_tmp, 32U));

  memset(r_tmp, 0xCC, 32U);
  memset(s_tmp, 0xDD, 32U);
  mbcrypto_status_t bad_retry_st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
      MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 99U, 1, r_tmp, s_tmp, &high_s);
  int bad_retry_withheld = (bad_retry_st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && is_all_zero(r_tmp, 32U) && is_all_zero(s_tmp, 32U));
  int cfp003_withhold_pass = (bad_curve_withheld && bad_retry_withheld && sf02_tamper_rejected && cross_curve_rejected);

  /* 6. Wipe + volatile readback check */
  uint64_t wipes_after = mbcrypto_secret_arena_wipe_count();
  int ws_pool_mlocked = sfj_arm64_ws_pool_is_mlocked();
  mbcrypto_status_t fk1 = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen);
  mbcrypto_status_t fp2 = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, p256_tok, p256_gen);
  int slots_wiped = (fk1.code == MBCRYPTO_OK && fp2.code == MBCRYPTO_OK &&
                     mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen) == 0 &&
                     mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_P256, p256_tok, p256_gen) == 0 &&
                     mbcrypto_secret_arena_slot_is_wiped_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, k1_tok) == 1 &&
                     mbcrypto_secret_arena_slot_is_wiped_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, p256_tok) == 1);
  int wipe_readback_pass = (wipes_after >= wipes_before + 2ULL && slots_wiped);
  int vault_pass = (vault_k1_alloc && vault_p256_alloc && cross_curve_rejected && ws_pool_mlocked == 1);
  int stored_key_pass = (pub_match && k1_kat_ok && p256_kat_ok);

  printf("{\n");
  printf("  \"vault\": {\"pass\": %s, \"ws_pool_mlocked\": %s, \"cross_curve_rejected\": %s},\n",
         vault_pass ? "true" : "false", ws_pool_mlocked == 1 ? "true" : "false", cross_curve_rejected ? "true" : "false");
  printf("  \"sf02\": {\"pass\": %s, \"positive_split_match\": %s, \"tampered_r_rejected\": %s, \"replay_k_rejected\": %s},\n",
         sf02_pass ? "true" : "false", sf02_pos ? "true" : "false", sf02_tamper_rejected ? "true" : "false", sf02_replay_rejected ? "true" : "false");
  printf("  \"dit\": {\"pass\": %s, \"arm_dit_cap\": %d, \"vault_ct_available\": %d, \"posture_k1\": %d, \"posture_p256\": %d, \"caller_dit0_preserved\": %s, \"caller_dit1_preserved\": %s},\n",
         dit_pass ? "true" : "false", dit_cap, vault_ct_avail, dit_posture_k1, dit_posture_p256,
         (dit_before0 == dit_after0 && dit_before0 == dit_after_p256) ? "true" : "false",
         dit_preserve_one_ok ? "true" : "false");
  printf("  \"wipe_readback\": {\"pass\": %s, \"wipes_before\": %" PRIu64 ", \"wipes_after\": %" PRIu64 ", \"slots_verified_wiped\": %s},\n",
         wipe_readback_pass ? "true" : "false", wipes_before, wipes_after, slots_wiped ? "true" : "false");
  printf("  \"stored_key_verify\": {\"pass\": %s, \"pubkeys_match\": %s, \"k1_kat_match\": %s, \"p256_kat_match\": %s},\n",
         stored_key_pass ? "true" : "false", pub_match ? "true" : "false", k1_kat_ok ? "true" : "false", p256_kat_ok ? "true" : "false");
  printf("  \"cfp003_withhold\": {\"pass\": %s, \"blinding_posture\": \"unblinded_mlocked_comb_v032\", \"blinded_profile_active\": false, \"cfp003_blinded_applicable\": false, \"error_withhold_verified\": %s}\n",
         cfp003_withhold_pass ? "true" : "false", cfp003_withhold_pass ? "true" : "false");
  printf("}\n");

  return (vault_pass && sf02_pass && dit_pass && wipe_readback_pass && stored_key_pass && cfp003_withhold_pass) ? 0 : 1;
}

static int run_e2e(int pairs, int iters, uint32_t seed) {
  uint64_t k1_tok = 0, k1_gen = 0, p256_tok = 0, p256_gen = 0;
  if (mbcrypto_vault_handle_alloc_from_bytes(
          MBCRYPTO_CURVE_SECP256K1, K1_PRIV, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k1_tok, &k1_gen).code != MBCRYPTO_OK) {
    return 1;
  }
  if (mbcrypto_vault_handle_alloc_from_bytes(
          MBCRYPTO_CURVE_P256, P256_PRIV, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &p256_tok, &p256_gen).code != MBCRYPTO_OK) {
    return 1;
  }

  uint8_t r[32], s[32];
  int high_s = 0;
  /* Warmup */
  for (int w = 0; w < 64; ++w) {
    if (mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 0U, 1, r, s, &high_s).code != MBCRYPTO_OK) return 1;
    if (mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p256_tok, p256_gen, P256_DIGEST, 0U, 1, r, s, &high_s).code != MBCRYPTO_OK) return 1;
  }

  double *k1_us = (double *)calloc((size_t)pairs, sizeof(double));
  double *p256_us = (double *)calloc((size_t)pairs, sizeof(double));
  if (!k1_us || !p256_us) return 1;

  uint32_t rng = seed ? seed : 0x53464337U;
  uint8_t k1_last_r[32], k1_last_s[32], p256_last_r[32], p256_last_s[32];
  for (int b = 0; b < pairs; ++b) {
    int k1_first = (xorshift32(&rng) & 1U) == 0U;
    for (int step = 0; step < 2; ++step) {
      int run_k1 = (step == 0) ? k1_first : !k1_first;
      uint64_t t0 = now_ns();
      if (run_k1) {
        for (int i = 0; i < iters; ++i) {
          mbcrypto_status_t st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
              MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, K1_DIGEST, 0U, 1, r, s, &high_s);
          if (st.code != MBCRYPTO_OK) return 1;
        }
        uint64_t t1 = now_ns();
        k1_us[b] = (double)(t1 - t0) / (double)iters / 1000.0;
        memcpy(k1_last_r, r, 32U);
        memcpy(k1_last_s, s, 32U);
      } else {
        for (int i = 0; i < iters; ++i) {
          mbcrypto_status_t st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
              MBCRYPTO_CURVE_P256, p256_tok, p256_gen, P256_DIGEST, 0U, 1, r, s, &high_s);
          if (st.code != MBCRYPTO_OK) return 1;
        }
        uint64_t t1 = now_ns();
        p256_us[b] = (double)(t1 - t0) / (double)iters / 1000.0;
        memcpy(p256_last_r, r, 32U);
        memcpy(p256_last_s, s, 32U);
      }
    }
  }

  if (memcmp(k1_last_r, K1_EXP_R, 32U) != 0 || memcmp(k1_last_s, K1_EXP_S, 32U) != 0) return 1;
  if (memcmp(p256_last_r, P256_EXP_R, 32U) != 0 || memcmp(p256_last_s, P256_EXP_S, 32U) != 0) return 1;

  (void)mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen);
  (void)mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, p256_tok, p256_gen);

  printf("{\"pairs\":%d,\"iters_per_batch\":%d,\"k1_sig_r\":\"", pairs, iters);
  print_hex(k1_last_r, 32U);
  printf("\",\"k1_sig_s\":\"");
  print_hex(k1_last_s, 32U);
  printf("\",\"p256_sig_r\":\"");
  print_hex(p256_last_r, 32U);
  printf("\",\"p256_sig_s\":\"");
  print_hex(p256_last_s, 32U);
  printf("\",\"secp256k1_us\":[");
  for (int i = 0; i < pairs; ++i) printf("%s%.6f", i ? "," : "", k1_us[i]);
  printf("],\"p256_us\":[");
  for (int i = 0; i < pairs; ++i) printf("%s%.6f", i ? "," : "", p256_us[i]);
  printf("]}\n");

  free(k1_us);
  free(p256_us);
  return 0;
}

int main(int argc, char **argv) {
  if (argc >= 2 && strcmp(argv[1], "--cold-only") == 0) {
    return run_cold_only();
  }
  if (argc >= 2 && strcmp(argv[1], "--invariants") == 0) {
    return run_invariants();
  }
  int pairs = 100;
  int iters = 120;
  uint32_t seed = 0x53464337U;
  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--pairs") == 0 && i + 1 < argc) pairs = atoi(argv[++i]);
    else if (strcmp(argv[i], "--iters") == 0 && i + 1 < argc) iters = atoi(argv[++i]);
    else if (strcmp(argv[i], "--seed") == 0 && i + 1 < argc) seed = (uint32_t)strtoul(argv[++i], NULL, 0);
  }
  return run_e2e(pairs, iters, seed);
}
`;
}

/**
 * Generate the CFP-020 marked non-production exclusive stage attribution C
 * harness (`sfc_ablation_attr.c`).
 * Embeds SELUNE_NONPROD_ABLATION_ARTIFACT, refuses production keys, and times
 * each exclusive stage directly against the unmodified library sources.
 */
function generateAblationAttrSource() {
  return String.raw`#define _GNU_SOURCE
#include <inttypes.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define MBCRYPTO_ENABLE_SFJ_CT 1
#include "csrc/mbcrypto.c"
#include "sfj_ct_deps/sf_jasmin_abi.h"
#include "sfj_ct_deps/sf_precomp_secp.h"
#include "sfj_ct_deps/sf_precomp_p256.h"

extern SFJ_HIDDEN int sfj_arm_dit_is_active(void);
extern SFJ_HIDDEN int32_t sfj_vault_ct_available(void);
extern SFJ_HIDDEN int32_t sfj_vault_last_dit_posture(void);

/* CFP-020 mandatory non-production ablation artifact marker & dedicated section. */
__attribute__((used, visibility("default"), section(".selune_nonprod_ablation")))
const char SELUNE_NONPROD_ABLATION_ARTIFACT[] =
    "SELUNE_NONPROD_ABLATION_ARTIFACT:v0.4.0:SYNTHETIC_INPUTS_ONLY:FORBIDDEN_IN_RELEASE";

__attribute__((used, visibility("default"), noinline))
int SELUNE_ABLATION_STAGE_HOOK(void) {
  return (int)(unsigned char)SELUNE_NONPROD_ABLATION_ARTIFACT[0];
}

static const uint8_t SYNTH_PRIV[32] = {
  0xc9,0xaf,0xa9,0xd8,0x45,0xba,0x75,0x16,0x6b,0x5c,0x21,0x57,0x67,0xb1,0xd6,0x93,
  0x4e,0x50,0xc3,0xdb,0x36,0xe8,0x9b,0x12,0x7b,0x8a,0x62,0x2b,0x12,0x0f,0x67,0x21
};
static const uint8_t K1_DIGEST[32] = {
  0xaf,0x2b,0xdb,0xe1,0xaa,0x9b,0x6e,0xc1,0xe2,0xad,0xe1,0xd6,0x94,0xf4,0x1f,0xc7,
  0x1a,0x83,0x1d,0x02,0x68,0xe9,0x89,0x15,0x62,0x11,0x3d,0x8a,0x62,0xad,0xd1,0xbf
};
static const uint8_t K1_EXP_R[32] = {
  0x43,0x23,0x10,0xe3,0x2c,0xb8,0x0e,0xb6,0x50,0x3a,0x26,0xce,0x83,0xcc,0x16,0x5c,
  0x78,0x3b,0x87,0x08,0x45,0xfb,0x8a,0xad,0x6d,0x97,0x08,0x89,0xfc,0xd7,0xa6,0xc8
};
static const uint8_t K1_EXP_S[32] = {
  0x53,0x01,0x28,0xb6,0xb8,0x1c,0x54,0x88,0x74,0xa6,0x30,0x5d,0x93,0xed,0x07,0x1c,
  0xa6,0xe0,0x50,0x74,0xd8,0x58,0x63,0xd4,0x05,0x6c,0xe8,0x9b,0x02,0xbf,0xab,0x69
};
static const uint8_t P256_DIGEST[32] = {
  0x9f,0x86,0xd0,0x81,0x88,0x4c,0x7d,0x65,0x9a,0x2f,0xea,0xa0,0xc5,0x5a,0xd0,0x15,
  0xa3,0xbf,0x4f,0x1b,0x2b,0x0b,0x82,0x2c,0xd1,0x5d,0x6c,0x15,0xb0,0xf0,0x0a,0x08
};
static const uint8_t P256_EXP_R[32] = {
  0xf1,0xab,0xb0,0x23,0x51,0x83,0x51,0xcd,0x71,0xd8,0x81,0x56,0x7b,0x1e,0xa6,0x63,
  0xed,0x3e,0xfc,0xf6,0xc5,0x13,0x2b,0x35,0x4f,0x28,0xd3,0xb0,0xb7,0xd3,0x83,0x67
};
static const uint8_t P256_EXP_S[32] = {
  0x01,0x9f,0x41,0x13,0x74,0x2a,0x2b,0x14,0xbd,0x25,0x92,0x6b,0x49,0xc6,0x49,0x15,
  0x5f,0x26,0x7e,0x60,0xd3,0x81,0x4b,0x4c,0x0c,0xc8,0x42,0x50,0xe4,0x6f,0x00,0x83
};

static volatile uint64_t g_sink = 0ULL;

static inline uint64_t now_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC_RAW, &ts);
  return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static void print_double_array(const double *arr, int n) {
  putchar('[');
  for (int i = 0; i < n; ++i) {
    printf("%s%.6f", i ? "," : "", arr[i]);
  }
  putchar(']');
}

/* Measure isolated Phase-1 SF-01 fixed-window RFC 6979 DRBG (no vault lease, no final ws wipe). */
static void run_rfc6979_phase1_once(
    const mbcrypto_curve_order_t *curve,
    sf_sign_workspace_t *ws,
    const uint8_t d_be[32],
    const uint8_t digest32[32])
{
  const uint8_t marker0 = 0x00U;
  const uint8_t marker1 = 0x01U;
  memcpy(ws->phase.drbg.x_be, d_be, 32U);
  ct_bits2octets_mod_order(ws->phase.drbg.h1, digest32, curve->n);
  memset(ws->phase.drbg.V, 0x01, 32U);
  memset(ws->phase.drbg.K, 0x00, 32U);

  mbcrypto_hmac_sha256_k32_ws(
      &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
      ws->phase.drbg.V, 32U, &marker0, 1U,
      ws->phase.drbg.x_be, 32U, ws->phase.drbg.h1, 32U,
      ws->phase.drbg.K);
  mbcrypto_hmac_sha256_k32_ws(
      &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
      ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
      ws->phase.drbg.V);
  mbcrypto_hmac_sha256_k32_ws(
      &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
      ws->phase.drbg.V, 32U, &marker1, 1U,
      ws->phase.drbg.x_be, 32U, ws->phase.drbg.h1, 32U,
      ws->phase.drbg.K);
  mbcrypto_hmac_sha256_k32_ws(
      &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
      ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
      ws->phase.drbg.V);

  ws->phase.drbg.accepted = 0U;
  ws->phase.drbg.found_mask = 0ULL;
  const uint32_t fixed_steps = 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
  for (uint32_t step = 0U; step < fixed_steps; ++step) {
    mbcrypto_hmac_sha256_k32_ws(
        &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
        ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
        ws->phase.drbg.V);
    mbcrypto_rfc6979_select_candidate_ct(
        ws->phase.drbg.k_be, ws->phase.drbg.V, curve->n, 0U,
        &ws->phase.drbg.accepted, &ws->phase.drbg.found_mask);
    mbcrypto_hmac_sha256_k32_ws(
        &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
        ws->phase.drbg.V, 32U, &marker0, 1U, NULL, 0U, NULL, 0U,
        ws->phase.drbg.K);
    mbcrypto_hmac_sha256_k32_ws(
        &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
        ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
        ws->phase.drbg.V);
  }
  load_u256_be_to_le4(ws->phase.drbg.k_be, ws->k);
  mbcrypto_secure_zero(&ws->phase.drbg, sizeof(ws->phase.drbg));
}

static void reduce_z_and_normalize_s(
    const mbcrypto_curve_order_t *curve,
    sf_sign_workspace_t *ws,
    const uint8_t digest32[32],
    uint8_t out_r[32],
    uint8_t out_s[32])
{
  load_u256_be_to_le4(digest32, ws->phase.sign.z_m);
  uint64_t z_borrow = ct_sub_u256(ws->tmp, ws->phase.sign.z_m, curve->n);
  uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - z_borrow));
  uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
  for (size_t i = 0U; i < 4U; ++i) {
    ws->phase.sign.z_m[i] =
        (ws->phase.sign.z_m[i] & keep_sub) | (ws->tmp[i] & use_sub);
  }
  uint64_t is_high_s = ct_sub_u256(ws->tmp, curve->half_n, ws->phase.sign.s_out);
  (void)ct_sub_u256(ws->tmp, curve->n, ws->phase.sign.s_out);
  uint64_t neg_mask  = mbcrypto_ct_value_barrier_u64(0ULL - is_high_s);
  uint64_t keep_mask = mbcrypto_ct_value_barrier_u64(~neg_mask);
  for (size_t i = 0U; i < 4U; ++i) {
    ws->phase.sign.s_out[i] =
        (ws->phase.sign.s_out[i] & keep_mask) | (ws->tmp[i] & neg_mask);
  }
  store_u256_le4_to_be(ws->phase.sign.r_m, out_r);
  store_u256_le4_to_be(ws->phase.sign.s_out, out_s);
}

typedef struct {
  double *vault_hot_lease;
  double *rfc6979_drbg;
  double *dit_frame;
  double *point_mul;
  double *sign_core_in_dit;
  double *scalar_arith;
  double *wipe_readback;
  double *pthread_sigmask_pair;
  double *sf02_split_recompute;
  double *ablation_e2e;
} curve_series_t;

static void alloc_series(curve_series_t *cs, int n) {
  cs->vault_hot_lease = (double *)calloc((size_t)n, sizeof(double));
  cs->rfc6979_drbg = (double *)calloc((size_t)n, sizeof(double));
  cs->dit_frame = (double *)calloc((size_t)n, sizeof(double));
  cs->point_mul = (double *)calloc((size_t)n, sizeof(double));
  cs->sign_core_in_dit = (double *)calloc((size_t)n, sizeof(double));
  cs->scalar_arith = (double *)calloc((size_t)n, sizeof(double));
  cs->wipe_readback = (double *)calloc((size_t)n, sizeof(double));
  cs->pthread_sigmask_pair = (double *)calloc((size_t)n, sizeof(double));
  cs->sf02_split_recompute = (double *)calloc((size_t)n, sizeof(double));
  cs->ablation_e2e = (double *)calloc((size_t)n, sizeof(double));
}

static void free_series(curve_series_t *cs) {
  free(cs->vault_hot_lease);
  free(cs->rfc6979_drbg);
  free(cs->dit_frame);
  free(cs->point_mul);
  free(cs->sign_core_in_dit);
  free(cs->scalar_arith);
  free(cs->wipe_readback);
  free(cs->pthread_sigmask_pair);
  free(cs->sf02_split_recompute);
  free(cs->ablation_e2e);
}

static int measure_curve(
    uint32_t curve_id,
    const uint8_t digest32[32],
    const uint8_t exp_r[32],
    const uint8_t exp_s[32],
    int pairs,
    int iters,
    int micro_iters,
    curve_series_t *out)
{
  const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
  if (!curve) return 1;

  uint64_t d_tok = 0, d_gen = 0;
  if (mbcrypto_vault_handle_alloc_from_bytes(
          curve_id, SYNTH_PRIV, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &d_tok, &d_gen).code != MBCRYPTO_OK) {
    return 1;
  }

  /* Verify end-to-end KAT once before timing and warm up workspaces. */
  uint8_t r_chk[32], s_chk[32];
  int high_s = 0;
  for (int w = 0; w < 32; ++w) {
    if (mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            curve_id, d_tok, d_gen, digest32, 0U, 1, r_chk, s_chk, &high_s).code != MBCRYPTO_OK) {
      return 1;
    }
  }
  if (memcmp(r_chk, exp_r, 32U) != 0 || memcmp(s_chk, exp_s, 32U) != 0) {
    fprintf(stderr, "ablation KAT mismatch curve=%u\n", curve_id);
    return 1;
  }

  /* Acquire dedicated mlocked workspaces for isolated stage measurements. */
  uint32_t ws_idx = 0U;
  sf_sign_workspace_t *mb_ws = NULL;
  pthread_mutex_lock(&g_secret_mu);
  int acq_ok = mbcrypto_vault_scratch_acquire_locked(&ws_idx, &mb_ws);
  pthread_mutex_unlock(&g_secret_mu);
  if (!acq_ok || !mb_ws) return 1;

  sfj_arm64_sign_ws_t *sfj_ws = sfj_arm64_ws_acquire_standalone();
  if (!sfj_ws) return 1;

  /* Derive deterministic synthetic k once for point_mul / sign_core / sf02 isolation. */
  load_u256_be_to_le4(SYNTH_PRIV, mb_ws->d);
  run_rfc6979_phase1_once(curve, mb_ws, SYNTH_PRIV, digest32);
  uint64_t d_fixed[4], k_fixed[4], z_fixed[4];
  memcpy(d_fixed, mb_ws->d, sizeof(d_fixed));
  memcpy(k_fixed, mb_ws->k, sizeof(k_fixed));
  load_u256_be_to_le4(digest32, z_fixed);
  {
    uint64_t tmp[4];
    uint64_t zb = ct_sub_u256(tmp, z_fixed, curve->n);
    uint64_t us = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - zb));
    uint64_t ks = mbcrypto_ct_value_barrier_u64(~us);
    for (size_t i = 0; i < 4; ++i) z_fixed[i] = (z_fixed[i] & ks) | (tmp[i] & us);
  }

  /* Prepare realistic maskable signal set (excludes synchronous fatal signals). */
  sigset_t block_set, old_set;
  sigfillset(&block_set);
  sigdelset(&block_set, SIGSEGV);
  sigdelset(&block_set, SIGBUS);
  sigdelset(&block_set, SIGILL);
  sigdelset(&block_set, SIGFPE);
  sigdelset(&block_set, SIGABRT);
  sigdelset(&block_set, SIGTRAP);

  secret_domain_view_t view;
  if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) return 1;

  uint64_t out_xy[8] = {0}, out_r[4] = {0}, out_s[4] = {0};
  uint64_t acc = 0ULL;

  for (int b = 0; b < pairs; ++b) {
    /* 1. Vault hot lease + handle/gen resolve + cancel-state + sfj ws acquire/release (NO wipe) */
    {
      uint64_t t0 = now_ns();
      for (int i = 0; i < micro_iters; ++i) {
        int old_c = mbcrypto_cancel_disable();
        pthread_mutex_lock(&g_secret_mu);
        uint32_t d_idx = 0U;
        uint32_t tmp_idx = 0U;
        sf_sign_workspace_t *tmp_ws = NULL;
        mbcrypto_status_t st_r = mbcrypto_secret_resolve_typed_vault_locked(
            &view, d_tok, d_gen, curve_id, &d_idx);
        int got = mbcrypto_vault_scratch_acquire_locked(&tmp_idx, &tmp_ws);
        if (st_r.code == MBCRYPTO_OK && got) {
          memcpy(tmp_ws->phase.drbg.x_be, mbcrypto_secret_slot_ptr_from_view(&view, d_idx), 32U);
          load_u256_be_to_le4(tmp_ws->phase.drbg.x_be, tmp_ws->d);
          g_vault_scratch_in_use[tmp_idx] = MBCRYPTO_SCRATCH_FREE;
        }
        pthread_mutex_unlock(&g_secret_mu);
        sfj_arm64_sign_ws_t *sw = sfj_arm64_ws_acquire_standalone();
        if (sw) {
          acc ^= (uint64_t)(uintptr_t)sw;
          sfj_arm64_ws_release_fallback(sw);
        }
        mbcrypto_cancel_restore(old_c);
      }
      uint64_t t1 = now_ns();
      out->vault_hot_lease[b] = (double)(t1 - t0) / (double)micro_iters / 1000.0;
    }

    /* 2. Exclusive Phase-1 SF-01 fixed-window RFC 6979 HMAC-SHA-256 DRBG */
    {
      uint64_t t0 = now_ns();
      for (int i = 0; i < iters; ++i) {
        run_rfc6979_phase1_once(curve, mb_ws, SYNTH_PRIV, digest32);
        acc ^= mb_ws->k[0];
      }
      uint64_t t1 = now_ns();
      out->rfc6979_drbg[b] = (double)(t1 - t0) / (double)iters / 1000.0;
    }

    /* 3. Exclusive PSTATE.DIT single-outer enter + 2x readback + restore */
    {
#if defined(__aarch64__)
      uint64_t t0 = now_ns();
      for (int i = 0; i < micro_iters; ++i) {
        uint64_t saved = sfj_arm_dit_enter();
        int db = sfj_arm_dit_is_active();
        int da = sfj_arm_dit_is_active();
        sfj_arm_dit_leave(saved);
        acc ^= (uint64_t)(db & da);
      }
      uint64_t t1 = now_ns();
      out->dit_frame[b] = (double)(t1 - t0) / (double)micro_iters / 1000.0;
#else
      out->dit_frame[b] = 0.0;
#endif
    }

    /* 4. Exclusive [k]G fixed-base CT point multiplication (inside active DIT, no DIT/wipe) */
    {
#if defined(__aarch64__)
      uint64_t outer = sfj_arm_dit_enter();
#endif
      uint64_t t0 = now_ns();
      if (curve_id == MBCRYPTO_CURVE_SECP256K1) {
        for (int i = 0; i < iters; ++i) {
#if defined(__aarch64__)
          acc ^= sfj_k1_scalar_mul_base_ct_arm_in_dit(out_xy, k_fixed, sfj_k1_ct_comb_table, sfj_ws);
#elif defined(__x86_64__)
          acc ^= sfj_k1_scalar_mul_base_ct_x86(out_xy, k_fixed, sfj_k1_ct_comb_table);
#endif
          acc ^= out_xy[0];
        }
      } else {
        for (int i = 0; i < iters; ++i) {
#if defined(__aarch64__)
          sfj_p256_scalar_mul_base_ct_arm_in_dit(out_xy, out_xy + 4, k_fixed, sfj_ws);
#elif defined(__x86_64__)
          sfj_p256_scalar_mul_base_ct_x86(out_xy, out_xy + 4, k_fixed, sfj_p256_precomp_ct_table);
#endif
          acc ^= out_xy[0];
        }
      }
      uint64_t t1 = now_ns();
#if defined(__aarch64__)
      sfj_arm_dit_leave(outer);
#endif
      out->point_mul[b] = (double)(t1 - t0) / (double)iters / 1000.0;
    }

    /* 5. Full sign core inside active DIT (no DIT enter/leave, no ws wipe) + low-S norm */
    {
#if defined(__aarch64__)
      uint64_t outer = sfj_arm_dit_enter();
#endif
      uint64_t t0 = now_ns();
      if (curve_id == MBCRYPTO_CURVE_SECP256K1) {
        for (int i = 0; i < iters; ++i) {
#if defined(__aarch64__)
          acc ^= sfj_k1_sign_core_ct_arm_in_dit(sfj_ws->out_pair, d_fixed, k_fixed, z_fixed, sfj_k1_ct_comb_table, sfj_ws);
#elif defined(__x86_64__)
          acc ^= sfj_k1_sign_core_ct_x86(sfj_ws->out_pair, d_fixed, k_fixed, z_fixed, sfj_k1_ct_comb_table);
#endif
          memcpy(mb_ws->phase.sign.r_m, sfj_ws->out_pair, 32U);
          memcpy(mb_ws->phase.sign.s_out, sfj_ws->out_pair + 4, 32U);
          reduce_z_and_normalize_s(curve, mb_ws, digest32, r_chk, s_chk);
          acc ^= s_chk[0];
        }
      } else {
        for (int i = 0; i < iters; ++i) {
#if defined(__aarch64__)
          acc ^= (uint64_t)sfj_p256_sign_core_ct_arm_in_dit(out_r, out_s, k_fixed, d_fixed, z_fixed, sfj_ws);
#elif defined(__x86_64__)
          acc ^= (uint64_t)sfj_p256_sign_core_ct_x86(out_r, out_s, k_fixed, d_fixed, z_fixed, sfj_p256_precomp_ct_table);
#endif
          memcpy(mb_ws->phase.sign.r_m, out_r, 32U);
          memcpy(mb_ws->phase.sign.s_out, out_s, 32U);
          reduce_z_and_normalize_s(curve, mb_ws, digest32, r_chk, s_chk);
          acc ^= s_chk[0];
        }
      }
      uint64_t t1 = now_ns();
#if defined(__aarch64__)
      sfj_arm_dit_leave(outer);
#endif
      double core_us = (double)(t1 - t0) / (double)iters / 1000.0;
      out->sign_core_in_dit[b] = core_us;
      double diff = core_us - out->point_mul[b];
      out->scalar_arith[b] = diff > 0.0 ? diff : 0.0;
    }

    /* 6. Exclusive wipe + volatile readback across both locked workspaces (1408 B + 768 B) */
    {
#if defined(__aarch64__)
      uint64_t outer = sfj_arm_dit_enter();
#endif
      uint64_t t0 = now_ns();
      for (int i = 0; i < micro_iters; ++i) {
        uint64_t w1 = sfj_arm64_ws_wipe_verify_all(sfj_ws);
        int w2 = mbcrypto_wipe_and_verify_mem(mb_ws, sizeof(sf_sign_workspace_t), MBCRYPTO_WIPE_CLASS_SCRATCH);
        acc ^= w1 ^ (uint64_t)w2;
      }
      uint64_t t1 = now_ns();
#if defined(__aarch64__)
      sfj_arm_dit_leave(outer);
#endif
      out->wipe_readback[b] = (double)(t1 - t0) / (double)micro_iters / 1000.0;
    }

    /* 7. Standalone pthread_sigmask enter + restore pair (OWNER-DECISION #2) */
    {
      uint64_t t0 = now_ns();
      for (int i = 0; i < micro_iters; ++i) {
        int rc1 = pthread_sigmask(SIG_BLOCK, &block_set, &old_set);
        int rc2 = pthread_sigmask(SIG_SETMASK, &old_set, NULL);
        acc ^= (uint64_t)(rc1 | rc2);
      }
      uint64_t t1 = now_ns();
      out->pthread_sigmask_pair[b] = (double)(t1 - t0) / (double)micro_iters / 1000.0;
    }

    /* 8. Supplementary SF-02 split-API r-from-k recompute + CT compare */
    {
      memcpy(mb_ws->k, k_fixed, sizeof(k_fixed));
      uint64_t t0 = now_ns();
      for (int i = 0; i < iters; ++i) {
        mbcrypto_status_t rst = sf_vault_compute_r_be32_from_k_ct(curve_id, curve, mb_ws);
        int eq = mbcrypto_ct_equal32(mb_ws->phase.sign.r_calc_be, exp_r);
        acc ^= (uint64_t)(rst.code ^ (uint32_t)eq);
      }
      uint64_t t1 = now_ns();
      out->sf02_split_recompute[b] = (double)(t1 - t0) / (double)iters / 1000.0;
    }

    /* 9. Within-ablation end-to-end sanity check */
    {
      uint64_t t0 = now_ns();
      for (int i = 0; i < iters; ++i) {
        mbcrypto_status_t st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            curve_id, d_tok, d_gen, digest32, 0U, 1, r_chk, s_chk, &high_s);
        if (st.code != MBCRYPTO_OK) return 1;
        acc ^= s_chk[0];
      }
      uint64_t t1 = now_ns();
      out->ablation_e2e[b] = (double)(t1 - t0) / (double)iters / 1000.0;
    }
  }

  g_sink ^= acc;
  sfj_arm64_ws_release_fallback(sfj_ws);
  (void)mbcrypto_vault_scratch_wipe_and_release(ws_idx, mb_ws, 0);
  (void)mbcrypto_vault_handle_wipe_and_free(curve_id, d_tok, d_gen);
  return 0;
}

int main(int argc, char **argv) {
  /* CFP-020 synthetic-inputs-only runtime guard: refuse production key environments. */
  if (getenv("SELUNE_PRODUCTION_KEY_PATH") != NULL || getenv("SELUNE_PRODUCTION_VAULT") != NULL) {
    fprintf(stderr, "CFP-020 REFUSAL: SELUNE_NONPROD_ABLATION_ARTIFACT cannot touch production keys\n");
    return 99;
  }
  g_sink ^= (uint64_t)SELUNE_ABLATION_STAGE_HOOK();

  int pairs = 100;
  int iters = 120;
  int micro_iters = 4000;
  for (int i = 1; i < argc; ++i) {
    if (strcmp(argv[i], "--pairs") == 0 && i + 1 < argc) pairs = atoi(argv[++i]);
    else if (strcmp(argv[i], "--iters") == 0 && i + 1 < argc) iters = atoi(argv[++i]);
    else if (strcmp(argv[i], "--micro-iters") == 0 && i + 1 < argc) micro_iters = atoi(argv[++i]);
  }

  /* Clock calibration overhead (empty CLOCK_MONOTONIC_RAW read pair). */
  uint64_t cal_t0 = now_ns();
  for (int i = 0; i < 50000; ++i) {
    g_sink ^= now_ns();
  }
  uint64_t cal_t1 = now_ns();
  double clock_cal_ns = (double)(cal_t1 - cal_t0) / 50000.0;

  curve_series_t k1, p256;
  alloc_series(&k1, pairs);
  alloc_series(&p256, pairs);

  if (measure_curve(MBCRYPTO_CURVE_SECP256K1, K1_DIGEST, K1_EXP_R, K1_EXP_S, pairs, iters, micro_iters, &k1) != 0) {
    return 1;
  }
  if (measure_curve(MBCRYPTO_CURVE_P256, P256_DIGEST, P256_EXP_R, P256_EXP_S, pairs, iters, micro_iters, &p256) != 0) {
    return 1;
  }

  printf("{\n");
  printf("  \"cfp020_marker\": \"%s\",\n", SELUNE_NONPROD_ABLATION_ARTIFACT);
  printf("  \"synthetic_inputs_only\": true,\n");
  printf("  \"pairs\": %d,\n", pairs);
  printf("  \"iters_per_batch\": %d,\n", iters);
  printf("  \"micro_iters_per_batch\": %d,\n", micro_iters);
  printf("  \"clock_calibration_ns\": %.4f,\n", clock_cal_ns);
  printf("  \"secp256k1\": {\n");
  printf("    \"vault_hot_lease_and_release_us\": "); print_double_array(k1.vault_hot_lease, pairs); printf(",\n");
  printf("    \"rfc6979_fixed_window_drbg_us\": "); print_double_array(k1.rfc6979_drbg, pairs); printf(",\n");
  printf("    \"dit_enter_readback_restore_us\": "); print_double_array(k1.dit_frame, pairs); printf(",\n");
  printf("    \"point_mul_base_ct_us\": "); print_double_array(k1.point_mul, pairs); printf(",\n");
  printf("    \"sign_core_in_dit_total_us\": "); print_double_array(k1.sign_core_in_dit, pairs); printf(",\n");
  printf("    \"scalar_arith_and_norm_us\": "); print_double_array(k1.scalar_arith, pairs); printf(",\n");
  printf("    \"wipe_volatile_readback_us\": "); print_double_array(k1.wipe_readback, pairs); printf(",\n");
  printf("    \"pthread_sigmask_guard_us\": "); print_double_array(k1.pthread_sigmask_pair, pairs); printf(",\n");
  printf("    \"sf02_split_recompute_check_us\": "); print_double_array(k1.sf02_split_recompute, pairs); printf(",\n");
  printf("    \"ablation_e2e_sanity_us\": "); print_double_array(k1.ablation_e2e, pairs); printf("\n");
  printf("  },\n");
  printf("  \"p256\": {\n");
  printf("    \"vault_hot_lease_and_release_us\": "); print_double_array(p256.vault_hot_lease, pairs); printf(",\n");
  printf("    \"rfc6979_fixed_window_drbg_us\": "); print_double_array(p256.rfc6979_drbg, pairs); printf(",\n");
  printf("    \"dit_enter_readback_restore_us\": "); print_double_array(p256.dit_frame, pairs); printf(",\n");
  printf("    \"point_mul_base_ct_us\": "); print_double_array(p256.point_mul, pairs); printf(",\n");
  printf("    \"sign_core_in_dit_total_us\": "); print_double_array(p256.sign_core_in_dit, pairs); printf(",\n");
  printf("    \"scalar_arith_and_norm_us\": "); print_double_array(p256.scalar_arith, pairs); printf(",\n");
  printf("    \"wipe_volatile_readback_us\": "); print_double_array(p256.wipe_readback, pairs); printf(",\n");
  printf("    \"pthread_sigmask_guard_us\": "); print_double_array(p256.pthread_sigmask_pair, pairs); printf(",\n");
  printf("    \"sf02_split_recompute_check_us\": "); print_double_array(p256.sf02_split_recompute, pairs); printf(",\n");
  printf("    \"ablation_e2e_sanity_us\": "); print_double_array(p256.ablation_e2e, pairs); printf("\n");
  printf("  }\n");
  printf("}\n");

  free_series(&k1);
  free_series(&p256);
  return 0;
}
`;
}

function compileArtifacts(opts, hostInfo) {
  const scratch = opts.scratchDir;
  const objDir = path.join(scratch, "obj");
  fs.mkdirSync(objDir, { recursive: true });

  const ffiDir = path.join(REPO_ROOT, "libs/crypto_ffi");
  const mbcryptoC = path.join(ffiDir, "csrc/mbcrypto.c");
  const mbcryptoSha = sha256File(mbcryptoC);

  const ccVersion = execQuiet(opts.cc, ["--version"]).split(/\r?\n/)[0];
  const commonFlags = [
    "-std=c11",
    "-O2",
    "-fno-lto",
    "-ffunction-sections",
    "-fdata-sections",
    "-Wall",
    "-Wextra",
    "-Wno-unused-function",
    `-I${ffiDir}`,
    `-I${path.join(ffiDir, "csrc")}`,
    `-I${path.join(ffiDir, "sfj_ct_deps")}`,
    `-DMBCRYPTO_SOURCE_SHA256="${mbcryptoSha}"`,
    `-DMBCRYPTO_STAMP_MODE="sfc_attribution"`,
  ];
  const dispatchArchFlag =
    hostInfo.arch === "arm64" ? ["-march=armv8-a"] : ["-mno-adx", "-mno-bmi2"];

  const sfjSources = [
    { name: "sfj_ct_dispatch.o", src: path.join(ffiDir, "sfj_ct_dispatch.c"), extra: dispatchArchFlag },
    { name: "sfj_ct_tables.o", src: path.join(ffiDir, "sfj_ct_tables.c"), extra: [] },
    { name: "sfj_ct_k1_asm.o", src: path.join(ffiDir, "sfj_ct_k1_asm.S"), extra: [] },
    { name: "sfj_ct_p256_asm.o", src: path.join(ffiDir, "sfj_ct_p256_asm.S"), extra: [] },
    { name: "sfj_ct_arm_k1.o", src: path.join(ffiDir, "sfj_ct_arm_k1.c"), extra: [] },
    { name: "sfj_ct_arm_p256.o", src: path.join(ffiDir, "sfj_ct_arm_p256.c"), extra: [] },
    { name: "sfj_ct_bridge.o", src: path.join(ffiDir, "sfj_ct_bridge.c"), extra: [] },
  ];

  const sfjObjs = [];
  for (const unit of sfjSources) {
    const outObj = path.join(objDir, unit.name);
    const isAsm = unit.src.endsWith(".S");
    const args = isAsm
      ? ["-c", unit.src, "-o", outObj, `-I${ffiDir}`]
      : [...commonFlags, "-DSELUNE_RELEASE_BUILD=1", ...unit.extra, "-c", unit.src, "-o", outObj];
    execFileSync(opts.cc, args, { stdio: "pipe" });
    sfjObjs.push(outObj);
  }

  const mbcryptoProdObj = path.join(objDir, "mbcrypto_prod.o");
  execFileSync(
    opts.cc,
    [
      ...commonFlags,
      "-DSELUNE_RELEASE_BUILD=1",
      "-DMBCRYPTO_ENABLE_SFJ_CT=1",
      "-pthread",
      "-c",
      mbcryptoC,
      "-o",
      mbcryptoProdObj,
    ],
    { stdio: "pipe" }
  );

  // 1. Clean production-flags end-to-end ELF
  const prodSrc = path.join(scratch, "sfc_prod_e2e.c");
  const prodElf = path.join(scratch, "sfc_prod_e2e");
  fs.writeFileSync(prodSrc, generateProdE2eSource(), "utf8");
  execFileSync(
    opts.cc,
    [
      ...commonFlags,
      "-DSELUNE_RELEASE_BUILD=1",
      "-DMBCRYPTO_ENABLE_SFJ_CT=1",
      "-pthread",
      prodSrc,
      mbcryptoProdObj,
      ...sfjObjs,
      "-Wl,--gc-sections",
      "-Wl,--build-id=sha1",
      "-o",
      prodElf,
    ],
    { stdio: "pipe" }
  );

  // 2. CFP-020 marked non-production attribution ELF
  const ablSrc = path.join(scratch, "sfc_ablation_attr.c");
  const ablElf = path.join(scratch, "sfc_ablation_attr");
  fs.writeFileSync(ablSrc, generateAblationAttrSource(), "utf8");
  execFileSync(
    opts.cc,
    [
      ...commonFlags,
      "-DSELUNE_BUILD_ABLATION_MODE=1",
      "-pthread",
      ablSrc,
      ...sfjObjs,
      "-Wl,--build-id=sha1",
      "-o",
      ablElf,
    ],
    { stdio: "pipe" }
  );

  return {
    cc_version: ccVersion,
    mbcrypto_c_sha256: mbcryptoSha,
    prodElf,
    ablElf,
  };
}

function summarizeStageWithUncertainty(samples, seed) {
  const s = summarizeSeries(samples);
  // Compute one-sample bootstrap 95% CI on median via deterministic resampling against constant 1.0 baseline.
  const ones = new Array(samples.length).fill(1.0);
  // Note: constant baseline has zero jackknife variance by design, so compute percentile 95% CI directly.
  const sorted = Float64Array.from(samples);
  sorted.sort();
  const n = sorted.length;
  let state = (seed >>> 0) || 0x53464336;
  const B = 2000;
  const meds = new Float64Array(B);
  const buf = new Float64Array(n);
  for (let b = 0; b < B; b += 1) {
    for (let i = 0; i < n; i += 1) {
      state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
      buf[i] = samples[state % n];
    }
    buf.sort();
    const mid = (n - 1) * 0.5;
    const lo = Math.floor(mid);
    const hi = Math.ceil(mid);
    meds[b] = buf[lo] + (mid - lo) * (buf[hi] - buf[lo]);
  }
  meds.sort();
  const ciLo = meds[Math.floor(0.025 * (B - 1))];
  const ciHi = meds[Math.floor(0.975 * (B - 1))];
  void ones;
  return {
    samples: s.samples,
    median_us: Number(s.median.toFixed(6)),
    p95_us: Number(s.p95.toFixed(6)),
    mean_us: Number(s.mean.toFixed(6)),
    stddev_us: Number(s.stddev.toFixed(6)),
    min_us: Number(s.min.toFixed(6)),
    max_us: Number(s.max.toFixed(6)),
    median_ci95_us: [Number(ciLo.toFixed(6)), Number(ciHi.toFixed(6))],
  };
}

function loadPinnedV032CReferences(arch) {
  const file =
    arch === "arm64"
      ? path.join(REPO_ROOT, "receipts/v032-rc-bench-muninn.json")
      : path.join(REPO_ROOT, "receipts/v032-rc-bench-huginn.json");
  if (!fs.existsSync(file)) return null;
  const j = JSON.parse(fs.readFileSync(file, "utf8"));
  const getOp = (eng, op) => {
    const ops = (j.engines && j.engines[eng] && (j.engines[eng].single_vector || j.engines[eng].ops)) || {};
    const row = ops[op];
    if (!row || row.status !== "ok") return null;
    return {
      median_us: row.median_us,
      p95_us: row.p95_us,
    };
  };
  return {
    source_receipt: path.relative(REPO_ROOT, file),
    source_receipt_sha256: sha256File(file),
    secp256k1: {
      baseline_silverfire: getOp("silverfire_native", "secp256k1_sign_ct"),
      c_reference_engine: "libsecp256k1",
      c_reference: getOp("libsecp256k1", "secp256k1_sign_ct"),
    },
    p256: {
      baseline_silverfire: getOp("silverfire_native", "p256_sign_ct"),
      c_reference_engine: "openssl",
      c_reference: getOp("openssl", "p256_sign_ct"),
    },
  };
}

function buildCurveAttribution({
  curveName,
  arch,
  prodE2eArr,
  ablData,
  sigmaskInProd,
  seed,
  attributionReceiptId,
  pinnedRef,
}) {
  const n = prodE2eArr.length;
  const exclusiveStageDefs = [
    {
      id: "vault_hot_lease_and_release",
      category: "guard_overhead",
      included_in_prod_e2e: true,
      arr: ablData.vault_hot_lease_and_release_us,
      description:
        "Hot typed vault handle/generation resolution, mutex lock/unlock, scratch lease, cancel-state guard, and sfj workspace acquire/release (excludes cold mmap/mlock and wipe).",
    },
    {
      id: "rfc6979_fixed_window_drbg",
      category: "crypto_core",
      included_in_prod_e2e: true,
      arr: ablData.rfc6979_fixed_window_drbg_us,
      description:
        "SF-01 fixed-window RFC 6979 HMAC-SHA-256 DRBG inside mlocked workspace (4 init HMACs + 5 fixed rounds x 3 HMACs = 19 HMAC-SHA-256 calls + CT selection + Phase-1 DRBG scrub).",
    },
    {
      id: "dit_enter_readback_restore",
      category: "guard_overhead",
      included_in_prod_e2e: true,
      arr: ablData.dit_enter_readback_restore_us,
      description:
        arch === "arm64"
          ? "ARMv8.4 single-outer PSTATE.DIT enter (MSR+ISB), pre/post live bit-24 readbacks (MRS), and saved-token restore (MSR+ISB)."
          : "x86-64 has no PSTATE.DIT instruction (0 us; DOITM recorded separately under A4).",
    },
    {
      id: "point_mul_base_ct",
      category: "crypto_core",
      included_in_prod_e2e: true,
      arr: ablData.point_mul_base_ct_us,
      description:
        "Exclusive constant-time fixed-base scalar multiplication [k]G and affine conversion inside active DIT frame.",
    },
    {
      id: "scalar_arith_and_norm",
      category: "crypto_core",
      included_in_prod_e2e: true,
      arr: ablData.scalar_arith_and_norm_us,
      description:
        "Exclusive scalar inversion k^-1 mod n, r*d + z mod n, s = k^-1(z + r*d) mod n, and CT low-S normalization (sign_core_in_dit minus point_mul_base_ct; zero double counting).",
    },
    {
      id: "wipe_volatile_readback",
      category: "guard_overhead",
      included_in_prod_e2e: true,
      arr: ablData.wipe_volatile_readback_us,
      description:
        "Explicit volatile zeroization + readback verification of locked sfj_arm64_sign_ws_t (1408 B) and sf_sign_workspace_t (768 B).",
    },
    {
      id: "sf02_r_from_k_check",
      category: "guard_overhead",
      included_in_prod_e2e: true,
      arr: new Array(n).fill(0.0),
      description:
        "Single-call sign_attempt_rfc6979_ct derives r directly from k inside the vault (structural SF-02 binding = 0.0 us extra recompute; split-API SF-02 recompute cost reported separately under supplementary_stages.sf02_split_recompute_check).",
    },
    {
      id: "pthread_sigmask_guard",
      category: "guard_overhead",
      included_in_prod_e2e: sigmaskInProd,
      arr: ablData.pthread_sigmask_guard_us,
      description: sigmaskInProd
        ? "Per-sign pthread_sigmask(SIG_BLOCK / SIG_SETMASK) masking maskable signals around secret ownership (active in measured production ELF)."
        : "Standalone measured pthread_sigmask(SIG_BLOCK / SIG_SETMASK) cost; NOT yet linked in frozen baseline production ELF (excluded from baseline sum_exclusive_stages_us, included in projected_v040_guard_overhead_us).",
    },
  ];

  // Build exclusive per-stage summaries and exact per-batch sums.
  const stages = {};
  const sumExclusivePerBatch = new Array(n).fill(0.0);
  const guardOverheadPerBatch = new Array(n).fill(0.0);
  const projectedV040GuardPerBatch = new Array(n).fill(0.0);

  let stageIdx = 0;
  for (const def of exclusiveStageDefs) {
    stageIdx += 1;
    const summary = summarizeStageWithUncertainty(def.arr, seed ^ (stageIdx * 0x9e37));
    stages[def.id] = {
      ...summary,
      category: def.category,
      included_in_prod_e2e: def.included_in_prod_e2e,
      description: def.description,
    };
    for (let i = 0; i < n; i += 1) {
      if (def.included_in_prod_e2e) {
        sumExclusivePerBatch[i] += def.arr[i];
        if (def.category === "guard_overhead") {
          guardOverheadPerBatch[i] += def.arr[i];
        }
      }
      if (def.category === "guard_overhead") {
        projectedV040GuardPerBatch[i] += def.arr[i];
      }
    }
  }

  const prodE2eSummary = summarizeStageWithUncertainty(prodE2eArr, seed ^ 0x55aa);
  const ablE2eSummary = summarizeStageWithUncertainty(ablData.ablation_e2e_sanity_us, seed ^ 0xaa55);
  const sumExclusiveSummary = summarizeStageWithUncertainty(sumExclusivePerBatch, seed ^ 0x33cc);
  const guardOverheadSummary = summarizeStageWithUncertainty(guardOverheadPerBatch, seed ^ 0x7711);
  const projectedGuardSummary = summarizeStageWithUncertainty(projectedV040GuardPerBatch, seed ^ 0x8822);

  // Compute scalar sum of stage medians AND per-batch residuals so accounting
  // identity `sum_exclusive_stages_us + unexplained_residual_us.median_us == production_e2e_us.median_us`
  // holds explicitly and transparently.
  const sumStageMedians = Number(
    exclusiveStageDefs
      .filter((d) => d.included_in_prod_e2e)
      .reduce((acc, d) => acc + stages[d.id].median_us, 0)
      .toFixed(6)
  );
  const sumStageP95 = Number(
    exclusiveStageDefs
      .filter((d) => d.included_in_prod_e2e)
      .reduce((acc, d) => acc + stages[d.id].p95_us, 0)
      .toFixed(6)
  );

  const residualPerBatch = prodE2eArr.map((t, i) => t - sumExclusivePerBatch[i]);
  const withinAblationResidualPerBatch = ablData.ablation_e2e_sanity_us.map(
    (t, i) => t - sumExclusivePerBatch[i]
  );
  const residualBatchSummary = summarizeSeries(residualPerBatch);
  const withinAblSummary = summarizeSeries(withinAblationResidualPerBatch);

  const residualMedianAccounting = Number(
    (prodE2eSummary.median_us - sumStageMedians).toFixed(6)
  );
  const residualP95Accounting = Number(
    (prodE2eSummary.p95_us - sumStageP95).toFixed(6)
  );

  // Paired BCa check comparing clean production ELF vs ablation sanity E2E
  // (sanity check that instrumentation did not wildly distort E2E timing).
  const crossElfBca = computeBcaRatioUcb(ablData.ablation_e2e_sanity_us, prodE2eArr, {
    quantile: 0.5,
    metric: "median",
    margin: 1.05,
    resamples: PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
    seed: seed ^ 0x4242,
  });

  // Receipt-derived C-reference budget preview (honestly shows point comparison;
  // paired C-ref closure remains OWED until Wave 2 paired interleaved runs).
  let cRefComparison = null;
  if (pinnedRef && pinnedRef[curveName] && pinnedRef[curveName].c_reference) {
    const cr = pinnedRef[curveName].c_reference;
    const previewBudget = deriveCReferenceBudget({
      cell_id: `${arch}/${curveName}`,
      reference_engine: pinnedRef[curveName].c_reference_engine,
      attribution_receipt_id: attributionReceiptId,
      attribution_receipt_sha256: pinnedRef.source_receipt_sha256,
      confirmatory_run_id: "wave2-confirmatory-pending",
      c_reference_median_us: cr.median_us,
      c_reference_p95_us: cr.p95_us,
      guard_overhead_median_us: projectedGuardSummary.median_us,
      guard_overhead_p95_us: projectedGuardSummary.p95_us,
      tolerance_factor: PREREGISTERED_SFC007_POLICY.default_c_ref_tolerance_factor,
    });
    cRefComparison = {
      reference_engine: pinnedRef[curveName].c_reference_engine,
      reference_source_receipt: pinnedRef.source_receipt,
      c_reference_median_us: cr.median_us,
      c_reference_p95_us: cr.p95_us,
      measured_guard_overhead_active_median_us: guardOverheadSummary.median_us,
      projected_v040_guard_overhead_median_us: projectedGuardSummary.median_us,
      derived_budget_median_us: Number(previewBudget.derived_budget_median_us.toFixed(6)),
      derived_budget_p95_us: Number(previewBudget.derived_budget_p95_us.toFixed(6)),
      derived_margin_ratio_median: Number(previewBudget.derived_margin_ratio_median.toFixed(6)),
      derived_margin_ratio_p95: Number(previewBudget.derived_margin_ratio_p95.toFixed(6)),
      baseline_prod_e2e_median_us: prodE2eSummary.median_us,
      baseline_prod_e2e_p95_us: prodE2eSummary.p95_us,
      baseline_vs_derived_budget_median_ok:
        prodE2eSummary.median_us <= previewBudget.derived_budget_median_us,
      baseline_vs_derived_budget_p95_ok:
        prodE2eSummary.p95_us <= previewBudget.derived_budget_p95_us,
      status: "owed",
      note:
        "Preview derived from baseline attribution against pinned v0.3.2 C-reference. Final SFC-007 closure requires Wave 2 paired interleaved candidate/reference runs on both muninn (arm64) and huginn (x86_64).",
    };
  }

  return {
    cell_id: `${arch}/${curveName}`,
    arch,
    curve: curveName,
    pairs: n,
    production_e2e_us: prodE2eSummary,
    ablation_e2e_sanity_us: ablE2eSummary,
    exclusive_stages: stages,
    supplementary_stages: {
      sf02_split_recompute_check: {
        ...summarizeStageWithUncertainty(ablData.sf02_split_recompute_check_us, seed ^ 0x6677),
        included_in_prod_e2e: false,
        description:
          "Explicit SF-02 r-from-k recomputation + CT compare cost on the split sign_scalar_ct API (not executed a second time inside single-call sign_attempt_rfc6979_ct).",
      },
      sign_core_in_dit_combined: {
        ...summarizeStageWithUncertainty(ablData.sign_core_in_dit_total_us, seed ^ 0x6688),
        included_in_prod_e2e: false,
        description:
          "Combined [k]G + scalar inversion + low-S normalization inside active DIT; decomposed into exclusive point_mul_base_ct + scalar_arith_and_norm above.",
      },
    },
    sum_exclusive_stages_us: sumStageMedians,
    sum_exclusive_stages_p95_us: sumStageP95,
    sum_exclusive_per_batch_summary_us: sumExclusiveSummary,
    guard_overhead_active_us: guardOverheadSummary,
    projected_v040_guard_overhead_us: projectedGuardSummary,
    unexplained_residual_us: {
      median_us: residualMedianAccounting,
      p95_us: residualP95Accounting,
      mean_us: Number(residualBatchSummary.mean.toFixed(6)),
      stddev_us: Number(residualBatchSummary.stddev.toFixed(6)),
      per_batch_median_us: Number(residualBatchSummary.median.toFixed(6)),
      per_batch_p95_us: Number(residualBatchSummary.p95.toFixed(6)),
      residual_pct_of_prod_median: Number(
        ((residualMedianAccounting / prodE2eSummary.median_us) * 100.0).toFixed(3)
      ),
      within_ablation_residual_median_us: Number(withinAblSummary.median.toFixed(6)),
      within_ablation_residual_pct: Number(
        ((withinAblSummary.median / ablE2eSummary.median_us) * 100.0).toFixed(3)
      ),
    },
    cross_elf_prod_vs_ablation_bca_median: {
      point_estimate_ratio: Number((crossElfBca.point_estimate_ratio ?? 0).toFixed(6)),
      ucb_one_sided: crossElfBca.ucb_one_sided !== null ? Number(crossElfBca.ucb_one_sided.toFixed(6)) : null,
      degenerate: crossElfBca.degenerate,
    },
    c_reference_budget_preview: cRefComparison,
    raw_production_e2e_us: prodE2eArr.map((v) => Number(v.toFixed(6))),
  };
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  fs.mkdirSync(opts.scratchDir, { recursive: true });
  const stage = fs.mkdtempSync(path.join(opts.scratchDir, "silverfire-attribution-"));
  opts.scratchDir = stage;
  if (opts.keepArtifacts) console.error("Build directory", stage);
  else process.once("exit", () => fs.rmSync(stage, { recursive: true, force: true }));
  const hostInfo = detectHostInfo(opts.cpu);
  const gitInfo = getGitInfo();

  console.error(
    `[sfc-attr] host=${hostInfo.hostname} arch=${hostInfo.arch} cpu=${hostInfo.pinned_cpu} (${hostInfo.pinned_core_model}) pairs=${opts.pairs}`
  );

  const built = compileArtifacts(opts, hostInfo);
  const prodSha = sha256File(built.prodElf);
  const prodBuildId = readGnuBuildId(built.prodElf);
  const ablSha = sha256File(built.ablElf);
  const ablBuildId = readGnuBuildId(built.ablElf);

  // Enforce CFP-020 guards live!
  const prodReleaseGuard = runGuardCheck("release", built.prodElf);
  if (!prodReleaseGuard.passed) {
    throw new Error(
      `CFP-020 release guard unexpectedly rejected clean production ELF: ${JSON.stringify(prodReleaseGuard.report)}`
    );
  }
  const ablModeGuard = runGuardCheck("ablation", built.ablElf, [
    "--production-build-id",
    prodBuildId,
    "--production-sha256",
    prodSha,
  ]);
  if (!ablModeGuard.passed) {
    throw new Error(
      `CFP-020 ablation guard rejected attribution ELF: ${JSON.stringify(ablModeGuard.report)}`
    );
  }
  // Live negative control: release guard MUST reject the ablation ELF!
  const ablReleaseNegControl = runGuardCheck("release", built.ablElf);
  if (ablReleaseNegControl.passed) {
    throw new Error(
      "CFP-020 NEGATIVE CONTROL FAILURE: release guard admitted SELUNE_NONPROD_ABLATION_ARTIFACT!"
    );
  }

  // Live synthetic-only env negative control: ablation binary MUST refuse production key env!
  const prodEnvNeg = spawnSync(built.ablElf, ["--pairs", "1", "--iters", "1"], {
    encoding: "utf8",
    env: { ...process.env, SELUNE_PRODUCTION_KEY_PATH: "/dev/null/forbidden-prod-key" },
  });
  const syntheticEnvGuardRejected = prodEnvNeg.status === 99;
  if (!syntheticEnvGuardRejected) {
    throw new Error(
      `CFP-020 NEGATIVE CONTROL FAILURE: ablation binary did not refuse SELUNE_PRODUCTION_KEY_PATH (exit=${prodEnvNeg.status})`
    );
  }

  const sigmaskInProd = elfReferencesSymbol(built.prodElf, "pthread_sigmask");

  // 1. Run SFC-036 production invariants on the exact measured production ELF.
  console.error("[sfc-attr] running production invariants on clean ELF...");
  const invRaw = runPinned(hostInfo, built.prodElf, ["--invariants"]);
  const invariants = JSON.parse(invRaw);

  // 2. Run cold mlock/vault admission in fresh child processes.
  console.error(`[sfc-attr] running ${opts.coldRuns} fresh-process cold mlock/vault admissions...`);
  const coldAdmissionUs = [];
  const coldFirstSignUs = [];
  const coldTotalUs = [];
  for (let i = 0; i < opts.coldRuns; i += 1) {
    const coldOut = JSON.parse(runPinned(hostInfo, built.prodElf, ["--cold-only"]));
    coldAdmissionUs.push(coldOut.cold_vault_admission_ns / 1000.0);
    coldFirstSignUs.push(coldOut.cold_first_sign_ns / 1000.0);
    coldTotalUs.push(coldOut.cold_total_ns / 1000.0);
  }

  // 3. Run clean production E2E interleaved batches.
  console.error(`[sfc-attr] running clean production E2E (${opts.pairs} batches x ${opts.iters} iters)...`);
  const prodE2e = JSON.parse(
    runPinned(hostInfo, built.prodElf, [
      "--pairs",
      String(opts.pairs),
      "--iters",
      String(opts.iters),
      "--seed",
      String(opts.seed),
    ])
  );

  // 4. Run CFP-020 ablation exclusive stage attribution.
  console.error(`[sfc-attr] running CFP-020 exclusive stage attribution (${opts.pairs} batches)...`);
  const ablData = JSON.parse(
    runPinned(hostInfo, built.ablElf, [
      "--pairs",
      String(opts.pairs),
      "--iters",
      String(opts.iters),
      "--micro-iters",
      String(opts.microIters),
    ])
  );

  const pinnedRef = loadPinnedV032CReferences(hostInfo.arch);
  const measuredAt = new Date().toISOString();
  const attributionReceiptId = `sfc-attr-${hostInfo.arch}-${gitInfo.git_head.slice(0, 12)}-${prodSha.slice(0, 12)}`;

  const k1Cell = buildCurveAttribution({
    curveName: "secp256k1",
    arch: hostInfo.arch,
    prodE2eArr: prodE2e.secp256k1_us,
    ablData: ablData.secp256k1,
    sigmaskInProd,
    seed: opts.seed ^ 0x1001,
    attributionReceiptId,
    pinnedRef,
  });

  const p256Cell = buildCurveAttribution({
    curveName: "p256",
    arch: hostInfo.arch,
    prodE2eArr: prodE2e.p256_us,
    ablData: ablData.p256,
    sigmaskInProd,
    seed: opts.seed ^ 0x2002,
    attributionReceiptId,
    pinnedRef,
  });

  const otherArch = hostInfo.arch === "arm64" ? "x86_64" : "arm64";
  const cells = {
    [`${hostInfo.arch}/secp256k1`]: k1Cell,
    [`${hostInfo.arch}/p256`]: p256Cell,
    [`${otherArch}/secp256k1`]: {
      cell_id: `${otherArch}/secp256k1`,
      arch: otherArch,
      curve: "secp256k1",
      status: "owed",
      reason: `pending_wave2_frozen_elf_run_on_${otherArch}`,
    },
    [`${otherArch}/p256`]: {
      cell_id: `${otherArch}/p256`,
      arch: otherArch,
      curve: "p256",
      status: "owed",
      reason: `pending_wave2_frozen_elf_run_on_${otherArch}`,
    },
  };

  const receiptBody = {
    schema: "silverfire.sfc.latency-attribution.v1",
    attribution_receipt_id: attributionReceiptId,
    requirements: ["SFC-006", "SFC-007", "SFC-036", "CFP-020"],
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    promotes_to_impl: false,
    phase: opts.phase,
    measured_at_utc: measuredAt,
    provenance: {
      ...gitInfo,
      frozen_code_baseline: PREREGISTERED_SFC007_POLICY.frozen_code_baseline,
      release_baseline: PREREGISTERED_SFC007_POLICY.release_baseline,
      mbcrypto_c_sha256: built.mbcrypto_c_sha256,
      compiler: built.cc_version,
      clock: "CLOCK_MONOTONIC_RAW",
      clock_calibration_ns: ablData.clock_calibration_ns,
      pthread_sigmask_linked_in_prod: sigmaskInProd,
    },
    host: hostInfo,
    production_artifact: {
      elf_sha256: prodSha,
      gnu_build_id: prodBuildId,
      ablation_marker_guard_release_passed: prodReleaseGuard.passed,
      k1_sig_r: prodE2e.k1_sig_r,
      k1_sig_s: prodE2e.k1_sig_s,
      p256_sig_r: prodE2e.p256_sig_r,
      p256_sig_s: prodE2e.p256_sig_s,
    },
    ablation_artifact: {
      elf_sha256: ablSha,
      gnu_build_id: ablBuildId,
      cfp020_marker: "SELUNE_NONPROD_ABLATION_ARTIFACT",
      cfp020_section: ".selune_nonprod_ablation",
      synthetic_inputs_only: true,
      distinct_from_production_sha256: ablSha !== prodSha,
      distinct_from_production_build_id: ablBuildId !== prodBuildId,
      ablation_mode_guard_passed: ablModeGuard.passed,
      loader_release_rejection_verified: !ablReleaseNegControl.passed,
      loader_release_rejection_exit_code: ablReleaseNegControl.exit_code,
      synthetic_env_refusal_verified: syntheticEnvGuardRejected,
    },
    production_invariants: {
      measured_elf_sha256: prodSha,
      measured_gnu_build_id: prodBuildId,
      ...invariants,
    },
    cold_mlock_vault_admission: {
      fresh_process_runs: opts.coldRuns,
      separated_from_hot_stages: true,
      vault_admission_mlock_us: summarizeSeries(coldAdmissionUs),
      first_sign_cold_us: summarizeSeries(coldFirstSignUs),
      cold_total_lifecycle_us: summarizeSeries(coldTotalUs),
    },
    cells,
    sfc007_closure_status: "owed",
    owed_cells: [`${otherArch}/secp256k1`, `${otherArch}/p256`],
    honest_notes: [
      `Wave 1 baseline attribution measured live on ${hostInfo.hostname} (${hostInfo.arch}, pinned CPU ${hostInfo.pinned_cpu}).`,
      `Host ${otherArch} cells remain honestly OWED until Wave 2 frozen-ELF qualification runs.`,
      "All latency and timing evidence remains strictly L0 (promotes_to_ct=false) and never targets permanent NonUpgradableEvidence rows.",
    ],
  };

  // Attach deterministic content digest of the canonical receipt body.
  const canonicalForDigest = JSON.stringify(receiptBody);
  const finalReceipt = {
    ...receiptBody,
    attribution_receipt_sha256: sha256String(canonicalForDigest),
  };

  fs.mkdirSync(path.dirname(opts.out), { recursive: true });
  fs.writeFileSync(opts.out, JSON.stringify(finalReceipt, null, 2) + "\n", "utf8");

  console.log(
    JSON.stringify(
      {
        status: "ok",
        out: opts.out,
        attribution_receipt_id: finalReceipt.attribution_receipt_id,
        attribution_receipt_sha256: finalReceipt.attribution_receipt_sha256,
        prod_elf_sha256: prodSha,
        abl_elf_sha256: ablSha,
        k1_prod_e2e_median_us: k1Cell.production_e2e_us.median_us,
        k1_sum_exclusive_us: k1Cell.sum_exclusive_stages_us,
        k1_residual_median_us: k1Cell.unexplained_residual_us.median_us,
        p256_prod_e2e_median_us: p256Cell.production_e2e_us.median_us,
        p256_sum_exclusive_us: p256Cell.sum_exclusive_stages_us,
        p256_residual_median_us: p256Cell.unexplained_residual_us.median_us,
        sfc007_closure_status: finalReceipt.sfc007_closure_status,
      },
      null,
      2
    )
  );
}

main();
