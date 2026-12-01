#!/usr/bin/env node
// Live 1,000-Signature ECDSA (secp256k1 + P-256) Multicore Node `worker_threads`
// Scaling Benchmark & Cross-Backend Parity Gate for `libs/silverfire_mt_web/`.
//
// Measures warm persistent `node:worker_threads` pools across W in {1, 2, 4, 8, 16}
// for BOTH `wasm-gc` (`dist/sfmt_kernel.wasm`) AND `js` (`dist/sfmt_kernel.mjs`)
// PLUS live `site/ecdsa-lab/ecdsa_mbt.mjs` (`verifyModuleUrl` track), verifying
// 100% byte-identical `canonical_digest`, `verdicts`, and `first_error_slot` across
// all W and across all 3 engines, and writes:
//   openspec/changes/selune-ecdsa/receipts/silverfire-mt-web-scaling.json
//
// Strict invariants: ZERO Python, ZERO SharedArrayBuffer, ZERO external npm deps.

import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";

import {
  MtOpKind,
  MtWebPool,
  bytesToHex,
  defaultJsModuleUrl,
  defaultWasmUrl,
  runBatchSerial,
} from "../host/mt_pool.mjs";
import { encodeVerifyTripleItem } from "../host/sfmt_codec.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../..");
const RECEIPT_PATH = path.join(
  REPO_ROOT,
  "openspec/changes/selune-ecdsa/receipts/silverfire-mt-web-scaling.json",
);
const WYCHEPROOF_K1_PATH = path.join(
  REPO_ROOT,
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json",
);
const WYCHEPROOF_P256_PATH = path.join(
  REPO_ROOT,
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_test.json",
);
const ECDSA_LAB_VERIFIER_URL = new URL("./ecdsa_lab_verifier.mjs", import.meta.url).href;
const ECDSA_LAB_BUNDLE_PATH = path.join(REPO_ROOT, "site/ecdsa-lab/ecdsa_mbt.mjs");

const BATCH_SIZE = 1000;
const CHUNK_SIZE = 16;
const WORKER_COUNTS = [1, 2, 4, 8, 16];
const TIMED_RUNS = 3;
const INVALID_SLOTS = [137, 419, 611, 823, 997];
const EXPECTED_FIRST_ERROR_SLOT = INVALID_SLOTS[0];
const INVALID_SLOT_SET = new Set(INVALID_SLOTS);

function hexToBytes(hex) {
  if (hex.length % 2 !== 0) {
    throw new Error(`odd hex length: ${hex.length}`);
  }
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function compressUncompressedPubkey(uncompressedHex) {
  const raw = hexToBytes(uncompressedHex);
  if (raw.length !== 65 || raw[0] !== 0x04) {
    throw new Error(`expected 65-byte SEC1 uncompressed pubkey, got len=${raw.length}`);
  }
  const out = new Uint8Array(33);
  out[0] = (raw[64] & 1) === 1 ? 0x03 : 0x02;
  out.set(raw.subarray(1, 33), 1);
  return out;
}

function sha256Bytes(bytes) {
  const d = createHash("sha256").update(bytes).digest();
  return new Uint8Array(d.buffer, d.byteOffset, d.byteLength);
}

async function sha256File(fsPath) {
  const buf = await readFile(fsPath);
  return {
    bytes: buf.byteLength,
    sha256: createHash("sha256").update(buf).digest("hex"),
  };
}

function safeCmd(cmd, args) {
  try {
    return execFileSync(cmd, args, { encoding: "utf8" }).trim();
  } catch {
    return "unavailable";
  }
}

/**
 * Build a deterministic 1,000-signature batch from real Wycheproof valid vectors:
 * - 995 valid real signatures cycling across all distinct valid Wycheproof vectors
 * - 5 deterministic cryptographically invalid signatures at INVALID_SLOTS (1-bit flipped
 *   digest on valid DER signatures, forcing full elliptic-curve verification and yielding
 *   `VERDICT_INVALID_SIG = 1` with `first_error_slot = 137`).
 */
async function buildWycheproofBatch(jsonPath, label) {
  const doc = JSON.parse(await readFile(jsonPath, "utf8"));
  const validPool = [];
  for (const group of doc.testGroups) {
    const pk33 = compressUncompressedPubkey(group.publicKey.uncompressed);
    for (const tc of group.tests) {
      if (tc.result === "valid") {
        const msgBytes = hexToBytes(tc.msg);
        const dig32 = sha256Bytes(msgBytes);
        const sigDer = hexToBytes(tc.sig);
        validPool.push({ tcId: tc.tcId, pk33, dig32, sigDer });
      }
    }
  }
  assert.ok(validPool.length >= 100, `${label}: expected >=100 valid Wycheproof vectors, got ${validPool.length}`);

  const items = new Array(BATCH_SIZE);
  let validCount = 0;
  let invalidCount = 0;
  for (let slot = 0; slot < BATCH_SIZE; slot++) {
    const src = validPool[slot % validPool.length];
    if (INVALID_SLOT_SET.has(slot)) {
      const badDig = src.dig32.slice();
      badDig[0] ^= 0x01;
      items[slot] = encodeVerifyTripleItem(src.pk33, badDig, src.sigDer);
      invalidCount += 1;
    } else {
      items[slot] = encodeVerifyTripleItem(src.pk33, src.dig32, src.sigDer);
      validCount += 1;
    }
  }
  return {
    items,
    distinctValidVectors: validPool.length,
    totalItems: BATCH_SIZE,
    validCount,
    invalidCount,
    invalidSlots: [...INVALID_SLOTS],
  };
}

function assertReceiptsEqual(actual, expected, label) {
  assert.equal(actual.itemCount, expected.itemCount, `${label}: itemCount mismatch`);
  assert.equal(actual.firstErrorSlot, expected.firstErrorSlot, `${label}: firstErrorSlot mismatch`);
  assert.equal(
    actual.canonicalDigestHex,
    expected.canonicalDigestHex,
    `${label}: canonicalDigest mismatch`,
  );
  assert.equal(actual.verdicts.length, expected.verdicts.length, `${label}: verdicts length mismatch`);
  for (let i = 0; i < expected.verdicts.length; i++) {
    const a = actual.verdicts[i];
    const e = expected.verdicts[i];
    assert.equal(a.slot, e.slot, `${label}: slot ${i} index mismatch`);
    assert.equal(a.code, e.code, `${label}: slot ${i} code mismatch`);
    assert.equal(
      bytesToHex(a.payload),
      bytesToHex(e.payload),
      `${label}: slot ${i} payload mismatch`,
    );
  }
}

function assertExpectedVerdictCounts(receipt, batchMeta, label) {
  assert.equal(receipt.itemCount, batchMeta.totalItems, `${label}: itemCount`);
  assert.equal(receipt.firstErrorSlot, EXPECTED_FIRST_ERROR_SLOT, `${label}: firstErrorSlot`);
  let ok = 0;
  let invalidSig = 0;
  let other = 0;
  for (let i = 0; i < receipt.verdicts.length; i++) {
    const code = receipt.verdicts[i].code;
    if (code === 0) {
      assert.equal(INVALID_SLOT_SET.has(i), false, `${label}: invalid slot ${i} unexpectedly passed`);
      ok += 1;
    } else if (code === 1) {
      assert.equal(INVALID_SLOT_SET.has(i), true, `${label}: valid slot ${i} unexpectedly failed`);
      invalidSig += 1;
    } else {
      other += 1;
    }
  }
  assert.equal(ok, batchMeta.validCount, `${label}: validCount`);
  assert.equal(invalidSig, batchMeta.invalidCount, `${label}: invalidCount`);
  assert.equal(other, 0, `${label}: unexpected non-0/1 verdict codes`);
}

async function benchmarkTrack({ curveName, opKind, batchMeta, trackName, poolConfig, referenceReceipt }) {
  const rows = [];
  let w1MedianMs = null;

  for (const W of WORKER_COUNTS) {
    const pool = await MtWebPool.open({
      workers: W,
      chunkSize: CHUNK_SIZE,
      deadlineMs: 120_000,
      ...poolConfig,
    });
    try {
      if (W === 1) {
        assert.equal(pool.activeWorkers, 0, `${curveName}/${trackName} W=1 must not spawn worker threads`);
      } else {
        assert.equal(pool.activeWorkers, W, `${curveName}/${trackName} expected ${W} active workers`);
      }

      // Warmup pass on persistent workers so V8 Liftoff/TurboFan tiers up evenly across W=1..16.
      const warmRec = await pool.runBatch(opKind, batchMeta.items);
      assertExpectedVerdictCounts(warmRec, batchMeta, `${curveName}/${trackName} W=${W} warmup`);
      assertReceiptsEqual(warmRec, referenceReceipt, `${curveName}/${trackName} W=${W} warmup`);

      const runsMs = [];
      let lastReceipt = null;
      for (let r = 0; r < TIMED_RUNS; r++) {
        const t0 = performance.now();
        const rec = await pool.runBatch(opKind, batchMeta.items);
        const dt = performance.now() - t0;
        runsMs.push(dt);
        assertExpectedVerdictCounts(rec, batchMeta, `${curveName}/${trackName} W=${W} run=${r}`);
        assertReceiptsEqual(rec, referenceReceipt, `${curveName}/${trackName} W=${W} run=${r}`);
        lastReceipt = rec;
      }

      const sorted = [...runsMs].sort((a, b) => a - b);
      const medianMs = sorted[Math.floor(sorted.length / 2)];
      const minMs = sorted[0];
      const maxMs = sorted[sorted.length - 1];
      if (W === 1) {
        w1MedianMs = medianMs;
      }
      const speedup = w1MedianMs / medianMs;
      const usPerSig = (medianMs * 1000) / batchMeta.totalItems;
      const sigsPerSec = (batchMeta.totalItems * 1000) / medianMs;
      const efficiencyPct = (speedup / W) * 100;

      rows.push({
        workers: W,
        chunk_size: CHUNK_SIZE,
        median_ms: Number(medianMs.toFixed(3)),
        min_ms: Number(minMs.toFixed(3)),
        max_ms: Number(maxMs.toFixed(3)),
        runs_ms: runsMs.map((v) => Number(v.toFixed(3))),
        us_per_sig: Number(usPerSig.toFixed(2)),
        sigs_per_sec: Number(sigsPerSec.toFixed(1)),
        speedup_vs_w1: Number(speedup.toFixed(3)),
        parallel_efficiency_pct: Number(efficiencyPct.toFixed(1)),
        first_error_slot: lastReceipt.firstErrorSlot,
        canonical_digest_hex: lastReceipt.canonicalDigestHex,
        parity_verified: true,
      });
    } finally {
      await pool.close();
      assert.equal(pool.activeWorkers, 0, `${curveName}/${trackName} W=${W} must quiesce to 0 workers`);
    }
  }

  return rows;
}

function printTable(curveName, trackName, rows) {
  console.log(`\n  [${curveName} | ${trackName}] digest=${rows[0].canonical_digest_hex.slice(0, 16)}... first_err=${rows[0].first_error_slot}`);
  for (const r of rows) {
    console.log(
      `    W=${String(r.workers).padStart(2)}  median=${r.median_ms.toFixed(1).padStart(7)} ms  ` +
        `us/sig=${r.us_per_sig.toFixed(1).padStart(6)}  ` +
        `sigs/s=${r.sigs_per_sec.toFixed(1).padStart(8)}  ` +
        `speedup=${r.speedup_vs_w1.toFixed(2).padStart(5)}x  ` +
        `eff=${r.parallel_efficiency_pct.toFixed(1).padStart(5)}%`,
    );
  }
}

async function main() {
  console.log("=== SILVERFIRE_MT_WEB LIVE 1,000-SIG ECDSA MULTICORE SCALING (W=1..16) ===");
  const [k1Batch, p256Batch] = await Promise.all([
    buildWycheproofBatch(WYCHEPROOF_K1_PATH, "secp256k1"),
    buildWycheproofBatch(WYCHEPROOF_P256_PATH, "P-256"),
  ]);

  // Compute direct W=1 serial reference receipts on wasm-gc first and assert cross-engine parity.
  const k1Ref = await runBatchSerial(MtOpKind.EcdsaSecp256k1Der, k1Batch.items, {
    backend: "wasm-gc",
    chunkSize: CHUNK_SIZE,
  });
  assertExpectedVerdictCounts(k1Ref, k1Batch, "secp256k1 wasm-gc serial ref");

  const p256Ref = await runBatchSerial(MtOpKind.EcdsaP256Der, p256Batch.items, {
    backend: "wasm-gc",
    chunkSize: CHUNK_SIZE,
  });
  assertExpectedVerdictCounts(p256Ref, p256Batch, "P-256 wasm-gc serial ref");

  const workloads = [
    {
      key: "secp256k1_der_1000",
      curveName: "secp256k1 (Bitcoin strict DER, low-S)",
      opKind: MtOpKind.EcdsaSecp256k1Der,
      opKindName: "EcdsaSecp256k1Der",
      profileId: "Secp256k1BitcoinDer",
      corpus: "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json",
      batchMeta: k1Batch,
      refReceipt: k1Ref,
    },
    {
      key: "p256_der_1000",
      curveName: "P-256 (NIST secp256r1 strict DER)",
      opKind: MtOpKind.EcdsaP256Der,
      opKindName: "EcdsaP256Der",
      profileId: "P256Der",
      corpus: "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_test.json",
      batchMeta: p256Batch,
      refReceipt: p256Ref,
    },
  ];

  const tracks = [
    {
      key: "wasm_gc",
      label: "wasm-gc (dist/sfmt_kernel.wasm)",
      poolConfig: { backend: "wasm-gc" },
    },
    {
      key: "js",
      label: "js (dist/sfmt_kernel.mjs)",
      poolConfig: { backend: "js" },
    },
    {
      key: "js_ecdsa_lab",
      label: "js (site/ecdsa-lab/ecdsa_mbt.mjs via verifyModuleUrl)",
      poolConfig: { backend: "js", verifyModuleUrl: ECDSA_LAB_VERIFIER_URL },
    },
  ];

  const results = {};
  for (const w of workloads) {
    console.log(`\n--- Workload: ${w.curveName} (N=${w.batchMeta.totalItems}, valid=${w.batchMeta.validCount}, invalid=${w.batchMeta.invalidCount}, distinct_valid=${w.batchMeta.distinctValidVectors}) ---`);
    const trackResults = {};
    for (const t of tracks) {
      const rows = await benchmarkTrack({
        curveName: w.key,
        opKind: w.opKind,
        batchMeta: w.batchMeta,
        trackName: t.key,
        poolConfig: t.poolConfig,
        referenceReceipt: w.refReceipt,
      });
      printTable(w.key, t.label, rows);
      trackResults[t.key] = {
        description: t.label,
        rows,
      };
    }
    results[w.key] = {
      curve: w.curveName,
      op_kind: w.opKindName,
      op_kind_wire: w.opKind,
      ecdsa_profile_id: w.profileId,
      wycheproof_corpus: w.corpus,
      batch_size: w.batchMeta.totalItems,
      valid_count: w.batchMeta.validCount,
      invalid_count: w.batchMeta.invalidCount,
      invalid_slots: w.batchMeta.invalidSlots,
      distinct_valid_vectors: w.batchMeta.distinctValidVectors,
      expected_first_error_slot: EXPECTED_FIRST_ERROR_SLOT,
      canonical_digest_hex: w.refReceipt.canonicalDigestHex,
      all_backends_and_workers_byte_identical: true,
      tracks: trackResults,
    };
  }

  const [wasmMeta, jsMeta, labMeta] = await Promise.all([
    sha256File(fileURLToPath(defaultWasmUrl())),
    sha256File(fileURLToPath(defaultJsModuleUrl())),
    sha256File(ECDSA_LAB_BUNDLE_PATH),
  ]);

  const receipt = {
    schema_version: 1,
    measured_at_utc: new Date().toISOString(),
    component: "libs/silverfire_mt_web",
    wire_protocol: {
      name: "SFMT-v1",
      header_bytes: 32,
      endianness: "little-endian",
      aligned_with: "libs/silverfire_mt/wire.mbt",
      canonical_digest_domain: "SFMT-RECEIPT-V1\\0",
      canonical_digest_aligned_with: "libs/silverfire_mt/ops.mbt",
      supported_builtin_ops: [
        "Sha256",
        "EcdsaSecp256k1Cip49",
        "EcdsaSecp256k1Der",
        "EcdsaP256Der",
      ],
      unsupported_builtin_ops_fail_closed: ["Ed25519Verify", "ConwayUtxoPrecheck"],
      shared_array_buffer_used: false,
    },
    hardware: {
      host: os.hostname(),
      platform: os.platform(),
      arch: os.arch(),
      logical_cpus: os.cpus().length,
      total_mem_gib: Number((os.totalmem() / 1024 ** 3).toFixed(1)),
      uname: safeCmd("uname", ["-srpm"]),
    },
    toolchains: {
      node: process.version,
      moon: safeCmd("moon", ["version"]),
    },
    artifacts: {
      sfmt_kernel_wasm: {
        path: "libs/silverfire_mt_web/dist/sfmt_kernel.wasm",
        ...wasmMeta,
      },
      sfmt_kernel_mjs: {
        path: "libs/silverfire_mt_web/dist/sfmt_kernel.mjs",
        ...jsMeta,
      },
      ecdsa_lab_mjs: {
        path: "site/ecdsa-lab/ecdsa_mbt.mjs",
        ...labMeta,
      },
    },
    methodology: {
      worker_pool_runtime: "node:worker_threads (transferred ArrayBuffer chunks, zero SharedArrayBuffer)",
      worker_counts: WORKER_COUNTS,
      chunk_size: CHUNK_SIZE,
      batch_size: BATCH_SIZE,
      warmup_passes_per_pool: 1,
      timed_passes_per_pool: TIMED_RUNS,
      statistic: "median_ms",
      parity_checks:
        "Every pass asserts exact itemCount=1000, firstErrorSlot=137, 995 Valid + 5 InvalidSignature verdicts, and byte-identical canonical_digest_hex & per-slot payloads vs W=1 wasm-gc serial reference.",
    },
    workloads: results,
  };

  await mkdir(path.dirname(RECEIPT_PATH), { recursive: true });
  await writeFile(RECEIPT_PATH, `${JSON.stringify(receipt, null, 2)}\n`, "utf8");
  console.log(`\nWrote scaling receipt: ${RECEIPT_PATH}`);
  console.log("ALL 1,000-SIG ECDSA MULTICORE SCALING & CROSS-BACKEND PARITY CHECKS PASSED (0 failures).");
}

await main();
