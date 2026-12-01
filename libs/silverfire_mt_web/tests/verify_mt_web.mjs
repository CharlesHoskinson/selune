#!/usr/bin/env node
// Real Node.js Multicore Verification, Fault Injection & Wall-Clock Scaling Harness
// for `libs/silverfire_mt_web/` (`wasm-gc` AND `js` builds of the MoonBit kernel).
// Zero external dependencies, zero SharedArrayBuffer!

import assert from "node:assert/strict";
import { performance } from "node:perf_hooks";
import {
  MtBatchError,
  MtOpKind,
  MtWebPool,
  bytesToHex,
  loadMoonBitKernel,
  runBatchSerial,
} from "../host/mt_pool.mjs";
import {
  MtMsgType,
  decodeBatchReceipt,
  decodeChunkRequestFrame,
  decodeHeader,
  encodeChunkResponseFrame,
  encodeErrorFrame,
  encodeHeader,
  encodeMergeBundle,
  encodeVerifyTripleItem,
} from "../host/sfmt_codec.mjs";

function makeSyntheticItems(count, byteLen) {
  const items = new Array(count);
  for (let i = 0; i < count; i++) {
    const u8 = new Uint8Array(byteLen);
    // Non-trivial deterministic pattern varying across slots & bytes
    let x = ((i + 1) * 2654435761) >>> 0;
    for (let j = 0; j < byteLen; j++) {
      x ^= (x << 13) >>> 0;
      x ^= x >>> 17;
      x ^= (x << 5) >>> 0;
      u8[j] = (x + j) & 0xff;
    }
    items[i] = u8;
  }
  return items;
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

let passed = 0;
async function runTest(name, fn) {
  const t0 = performance.now();
  await fn();
  const dt = (performance.now() - t0).toFixed(1);
  passed += 1;
  console.log(`PASS [${passed}] ${name} (${dt} ms)`);
}

// ---------------------------------------------------------------------------
// 1. Cross-backend parity matrix: W ∈ {1, 2, 4, 8, 16} × chunk ∈ {1, 8, 16, 32}
//    on BOTH `wasm-gc` AND `js` builds vs direct serial W=1!
// ---------------------------------------------------------------------------
const parityItems = makeSyntheticItems(97, 256);
const serialWasmGc = await runBatchSerial(MtOpKind.Sha256, parityItems, { backend: "wasm-gc" });
const serialJs = await runBatchSerial(MtOpKind.Sha256, parityItems, { backend: "js" });

await runTest("cross-backend serial parity: wasm-gc == js (Sha256, 97 items)", async () => {
  assert.equal(serialWasmGc.firstErrorSlot, -1);
  assertReceiptsEqual(serialJs, serialWasmGc, "serial js vs wasm-gc");
});

await runTest("32-byte SFMT v1 wire header cross-check matches libs/silverfire_mt/wire.mbt byte-for-byte", async () => {
  // Golden vector 1 matching libs/silverfire_mt/silverfire_mt_wbtest.mbt
  // (MSG_CHUNK_REQ=2, epoch=42, op=Sha256(1), start_slot=16, item_count=4, payload_len=15)
  const h1 = encodeHeader({
    msgType: MtMsgType.ChunkReq,
    epoch: 42n,
    opKind: MtOpKind.Sha256,
    startSlot: 16,
    itemCount: 4,
    payloadLen: 15,
  });
  assert.equal(h1.byteLength, 32);
  assert.equal(
    bytesToHex(h1),
    "544d4653010002002a000000000000000100000010000000040000000f000000",
    "Vector 1 32-byte LE header must match libs/silverfire_mt/wire.mbt",
  );
  const d1 = decodeHeader(h1);
  assert.equal(d1.epoch, 42n);
  assert.equal(d1.opKind, MtOpKind.Sha256);
  assert.equal(d1.startSlot, 16);
  assert.equal(d1.itemCount, 4);
  assert.equal(d1.payloadLen, 15);

  // Golden vector 2: high-entropy multi-byte LE lanes
  const h2 = encodeHeader({
    msgType: MtMsgType.ChunkResp,
    epoch: 0x0123456789abcdefn,
    opKind: MtOpKind.EcdsaP256Der,
    startSlot: 0x00010203,
    itemCount: 0x00000040,
    payloadLen: 0x00001234,
  });
  assert.equal(
    bytesToHex(h2),
    "544d465301000300efcdab896745230105000000030201004000000034120000",
    "Vector 2 32-byte LE header must match libs/silverfire_mt/wire.mbt",
  );

  // All 8 header mutation rejections matching libs/silverfire_mt/silverfire_mt_wbtest.mbt
  const mutations = [
    [0, 0x00],
    [4, 0x02],
    [6, 0x09],
    [16, 0x7f],
    [23, 0x80],
    [27, 0x80],
    [31, 0x7f],
    [31, 0xff],
  ];
  for (const [idx, val] of mutations) {
    const bad = h2.slice();
    bad[idx] = val;
    assert.throws(
      () => decodeHeader(bad),
      (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
      `mutation offset=${idx} val=0x${val.toString(16)} must fail closed`,
    );
  }
});

await runTest("built-in ECDSA (secp256k1 + P-256) parity: wasm-gc == js == ecdsa_lab across W={1,4}", async () => {
  const hexToU8 = (h) => {
    const out = new Uint8Array(h.length / 2);
    for (let i = 0; i < out.length; i++) out[i] = parseInt(h.slice(i * 2, i * 2 + 2), 16);
    return out;
  };
  const k1Pub = hexToU8("0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798");
  const k1Dig = hexToU8("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf");
  const k1Der = hexToU8("3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57");
  const k1BadDig = k1Dig.slice();
  k1BadDig[0] ^= 1;
  const k1Items = [
    encodeVerifyTripleItem(k1Pub, k1Dig, k1Der),
    encodeVerifyTripleItem(k1Pub, k1Dig, k1Der),
    encodeVerifyTripleItem(k1Pub, k1BadDig, k1Der),
    encodeVerifyTripleItem(k1Pub, k1Dig, new Uint8Array([0x30, 0x00])),
  ];

  const p256Pub = hexToU8("0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6");
  const p256Dig = hexToU8("9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08");
  const p256Der = hexToU8("3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083");
  const p256BadDig = p256Dig.slice();
  p256BadDig[0] ^= 1;
  const p256Items = [
    encodeVerifyTripleItem(p256Pub, p256Dig, p256Der),
    encodeVerifyTripleItem(p256Pub, p256BadDig, p256Der),
    encodeVerifyTripleItem(p256Pub, p256Dig, p256Der),
    encodeVerifyTripleItem(p256Pub, p256Dig, new Uint8Array([0x30, 0x00])),
  ];

  const labVerifierUrl = new URL("./ecdsa_lab_verifier.mjs", import.meta.url).href;
  for (const [op, items, expectedFirstErr] of [
    [MtOpKind.EcdsaSecp256k1Der, k1Items, 2],
    [MtOpKind.EcdsaP256Der, p256Items, 1],
  ]) {
    const ref = await runBatchSerial(op, items, { backend: "wasm-gc", chunkSize: 2 });
    assert.equal(ref.firstErrorSlot, expectedFirstErr);
    for (const cfg of [
      { backend: "wasm-gc", workers: 4 },
      { backend: "js", workers: 1 },
      { backend: "js", workers: 4 },
      { backend: "js", workers: 4, verifyModuleUrl: labVerifierUrl },
    ]) {
      const pool = await MtWebPool.open({ chunkSize: 2, ...cfg });
      try {
        const rec = await pool.runBatch(op, items);
        assertReceiptsEqual(rec, ref, `ecdsa op=${op} ${JSON.stringify(cfg)}`);
      } finally {
        await pool.close();
        assert.equal(pool.activeWorkers, 0);
      }
    }
  }
});

for (const backend of ["wasm-gc", "js"]) {
  await runTest(
    `parity matrix (${backend}): W in {1,2,4,8,16} x chunk in {1,8,16,32} == direct serial`,
    async () => {
      const workerCounts = [1, 2, 4, 8, 16];
      const chunkSizes = [1, 8, 16, 32];
      for (const W of workerCounts) {
        const pool = await MtWebPool.open({ workers: W, chunkSize: 16, backend });
        try {
          if (W === 1) {
            assert.equal(pool.activeWorkers, 0, "W=1 must not spawn worker threads");
          } else {
            assert.equal(pool.activeWorkers, W, `expected ${W} active workers`);
          }
          for (const chunkSize of chunkSizes) {
            const receipt = await pool.runBatch(MtOpKind.Sha256, parityItems, { chunkSize });
            assertReceiptsEqual(receipt, serialWasmGc, `${backend} W=${W} chunk=${chunkSize}`);
          }
        } finally {
          await pool.close();
          assert.equal(pool.activeWorkers, 0, "activeWorkers must be 0 after close()");
        }
      }
    },
  );
}

// ---------------------------------------------------------------------------
// 2. Pluggable verifier hook (`verifyModuleUrl`, simulating ecdsa_mbt/cardano_mbt)
//    preserving exact `firstErrorSlot` and `canonicalDigest` across W=1..16!
// ---------------------------------------------------------------------------
const mockVerifierUrl = new URL("./mock_verifier.mjs", import.meta.url).href;
await runTest(
  "pluggable verifyModuleUrl hook: deterministic first_error_slot & canonical_digest across W={1,2,4,8,16}",
  async () => {
    const customItems = makeSyntheticItems(80, 64);
    const refSerial = await runBatchSerial(MtOpKind.EcdsaSecp256k1Cip49, customItems, {
      backend: "wasm-gc",
      verifyModuleUrl: mockVerifierUrl,
    });
    assert.ok(refSerial.firstErrorSlot >= 0, "expected at least one deterministic app rejection");
    assert.ok(
      refSerial.verdicts[refSerial.firstErrorSlot].code === 17 ||
        refSerial.verdicts[refSerial.firstErrorSlot].code === 23,
    );

    for (const W of [1, 2, 4, 8, 16]) {
      const pool = await MtWebPool.open({
        workers: W,
        chunkSize: 8,
        backend: "wasm-gc",
        verifyModuleUrl: mockVerifierUrl,
      });
      try {
        const rec = await pool.runBatch(MtOpKind.EcdsaSecp256k1Cip49, customItems);
        assertReceiptsEqual(rec, refSerial, `pluggable W=${W}`);
      } finally {
        await pool.close();
        assert.equal(pool.activeWorkers, 0);
      }
    }

    // Multi-worker inline non-transferable verifyFn without verifyModuleUrl MUST fail closed
    await assert.rejects(
      () =>
        MtWebPool.open({
          workers: 4,
          verifyFn: () => ({ code: 0, payload: new Uint8Array(0) }),
        }),
      (err) => err instanceof MtBatchError && err.kind === "InvalidConfig",
    );
  },
);

// ---------------------------------------------------------------------------
// 3. Fault & Quiescence Tests (BOTH `wasm-gc` AND `js`!)
// ---------------------------------------------------------------------------
for (const backend of ["wasm-gc", "js"]) {
  await runTest(`fault (${backend}): worker process.exit(1) -> typed WorkerLost & activeWorkers==0`, async () => {
    const pool = await MtWebPool.open({
      workers: 4,
      chunkSize: 8,
      backend,
      faultHook: { mode: "exit", workerId: 2, onChunk: 1, exitCode: 1 },
    });
    try {
      await assert.rejects(
        () => pool.runBatch(MtOpKind.Sha256, parityItems),
        (err) =>
          err instanceof MtBatchError &&
          err.kind === "WorkerLost" &&
          err.details.workerId === 2,
      );
      assert.equal(pool.activeWorkers, 0, "all workers must be reaped before WorkerLost returns");
    } finally {
      await pool.close();
    }
  });

  await runTest(`fault (${backend}): uncaught throw inside worker -> typed WorkerLost & activeWorkers==0`, async () => {
    const pool = await MtWebPool.open({
      workers: 4,
      chunkSize: 8,
      backend,
      faultHook: { mode: "throw", workerId: 1, onChunk: 1, message: "boom" },
    });
    try {
      await assert.rejects(
        () => pool.runBatch(MtOpKind.Sha256, parityItems),
        (err) =>
          err instanceof MtBatchError &&
          err.kind === "WorkerLost" &&
          err.details.workerId === 1,
      );
      assert.equal(pool.activeWorkers, 0, "all workers must be terminated before WorkerLost returns");
    } finally {
      await pool.close();
    }
  });

  await runTest(`fault (${backend}): deadline timeout -> confirmed quiescence (activeWorkers==0) before DeadlineExceeded`, async () => {
    const pool = await MtWebPool.open({
      workers: 4,
      chunkSize: 8,
      deadlineMs: 120,
      backend,
      faultHook: { mode: "hang", workerId: 0, onChunk: 1, delayMs: 60_000 },
    });
    try {
      await assert.rejects(
        () => pool.runBatch(MtOpKind.Sha256, parityItems, { deadlineMs: 120 }),
        (err) =>
          err instanceof MtBatchError &&
          err.kind === "DeadlineExceeded" &&
          err.details.elapsedMs >= 100,
      );
      assert.equal(
        pool.activeWorkers,
        0,
        "confirmed worker termination required BEFORE DeadlineExceeded returns",
      );
    } finally {
      await pool.close();
    }
  });

  await runTest(`fault (${backend}): AbortSignal cancellation -> confirmed quiescence (activeWorkers==0) before Cancelled`, async () => {
    const pool = await MtWebPool.open({
      workers: 4,
      chunkSize: 8,
      backend,
      faultHook: { mode: "hang", workerId: 1, onChunk: 1, delayMs: 60_000 },
    });
    try {
      const ac = new AbortController();
      setTimeout(() => ac.abort(), 80);
      await assert.rejects(
        () => pool.runBatch(MtOpKind.Sha256, parityItems, { signal: ac.signal }),
        (err) => err instanceof MtBatchError && err.kind === "Cancelled",
      );
      assert.equal(pool.activeWorkers, 0, "activeWorkers must be 0 before Cancelled returns");
    } finally {
      await pool.close();
    }
  });

  await runTest(`fault (${backend}): stale-epoch CHUNK_RESP ignored safely without corrupting batch`, async () => {
    const pool = await MtWebPool.open({
      workers: 4,
      chunkSize: 16,
      backend,
      faultHook: { mode: "stale_prefix", workerId: 0, onChunk: 1 },
    });
    try {
      // Advance epoch once first so epoch > 1
      const r1 = await pool.runBatch(MtOpKind.Sha256, parityItems);
      assertReceiptsEqual(r1, serialWasmGc, `${backend} stale-epoch test`);
      assert.ok(pool.stats.staleRepliesIgnored >= 1, "expected >=1 stale reply ignored");
    } finally {
      await pool.close();
    }
  });
}

await runTest("fault: READY build_digest & table_digest mismatch -> typed HandshakeMismatch & 0 active workers", async () => {
  await assert.rejects(
    () =>
      MtWebPool.open({
        workers: 2,
        backend: "wasm-gc",
        faultHook: { workerId: 1, corruptBuildDigest: true },
      }),
    (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
  );
  await assert.rejects(
    () =>
      MtWebPool.open({
        workers: 2,
        backend: "wasm-gc",
        faultHook: { workerId: 0, corruptTableDigest: true },
      }),
    (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
  );
});

// ---------------------------------------------------------------------------
// 4. Browser Web Worker shim protocol test (zero SAB, DRAINED ack, generation retirement)
// ---------------------------------------------------------------------------
await runTest("browser runtime shim: transferred ArrayBuffer chunks, explicit DRAINED ack, and generation retirement", async () => {
  let createdMockWorkers = [];
  const browserFactory = (_workerUrl, _idx, _gen) => {
    const mock = {
      onmessage: null,
      onerror: null,
      terminated: false,
      drainedSent: false,
      kernelPromise: loadMoonBitKernel({ backend: "wasm-gc" }),
      postMessage(msg, transferList) {
        // Enforce ZERO SharedArrayBuffer in transferred messages!
        if (transferList) {
          for (const buf of transferList) {
            assert.equal(buf instanceof ArrayBuffer, true, "transferables must be ArrayBuffer");
            assert.equal(
              typeof SharedArrayBuffer !== "undefined" && buf instanceof SharedArrayBuffer,
              false,
              "SharedArrayBuffer is strictly forbidden",
            );
          }
        }
        queueMicrotask(async () => {
          if (mock.terminated) return;
          const k = await mock.kernelPromise;
          if (msg.type === "INIT") {
            const ready = k.warmupReadyFrame(BigInt(msg.epoch), msg.workerId, 0);
            mock.onmessage?.({
              data: {
                type: "READY",
                workerId: msg.workerId,
                generation: msg.generation,
                frame: ready.buffer,
              },
            });
          } else if (msg.type === "CHUNK_REQ") {
            const resp = k.executeChunkFrame(new Uint8Array(msg.frame));
            mock.onmessage?.({
              data: {
                type: "CHUNK_RESP",
                workerId: 0,
                generation: msg.generation,
                frame: resp.buffer,
              },
            });
          } else if (msg.type === "DRAIN") {
            mock.drainedSent = true;
            mock.onmessage?.({
              data: {
                type: "DRAINED",
                workerId: 0,
                generation: msg.generation,
              },
            });
          }
        });
      },
      terminate() {
        mock.terminated = true;
      },
    };
    createdMockWorkers.push(mock);
    return mock;
  };

  const pool = await MtWebPool.open({
    workers: 4,
    chunkSize: 16,
    backend: "wasm-gc",
    runtime: "browser",
    browserWorkerFactory: browserFactory,
  });
  const genBeforeClose = pool.generation;
  const receipt = await pool.runBatch(MtOpKind.Sha256, parityItems);
  assertReceiptsEqual(receipt, serialWasmGc, "browser shim W=4");
  await pool.close();
  assert.equal(pool.activeWorkers, 0);
  assert.equal(pool.stats.drainedAcksReceived, 4, "expected explicit DRAINED ack from all 4 browser workers");
  assert.ok(pool.generation > genBeforeClose, "generation must advance on close/retire");
  assert.equal(createdMockWorkers.every((w) => w.terminated && w.drainedSent), true);
});

// ---------------------------------------------------------------------------
// 4b. R1 Remediation Regression Suite: CAG-28 Quiescence, CAG-29 Digest KAT,
//     CAG-28 Overflow/Bounds, CAG-30 Strict Codec Validation
// ---------------------------------------------------------------------------
await runTest(
  "CAG-28 quiescence barrier: concurrent close() and cancel() against delayed-exit Node workers enforce confirmed quiescence (0 live workers)",
  async () => {
    const DELAY_MS = 150;
    for (const order of ["cancel_then_close", "close_then_cancel"]) {
      let liveRealNodeWorkers = 0;
      const delayedNodeWorkerFactory = (WorkerCtor, workerUrl, workerOpts) => {
        const real = new WorkerCtor(workerUrl, workerOpts);
        liveRealNodeWorkers += 1;
        real.on("exit", () => {
          liveRealNodeWorkers -= 1;
        });
        const origTerminate = real.terminate.bind(real);
        let termPromise = null;
        real.terminate = () => {
          if (termPromise) return termPromise;
          termPromise = new Promise((resolve, reject) => {
            setTimeout(() => {
              origTerminate().then(resolve, reject);
            }, DELAY_MS);
          });
          return termPromise;
        };
        return real;
      };

      const pool = await MtWebPool.open({
        workers: 4,
        chunkSize: 8,
        backend: "wasm-gc",
        nodeWorkerFactory: delayedNodeWorkerFactory,
        faultHook: { mode: "hang", workerId: 0, onChunk: 1, delayMs: 60_000 },
      });
      assert.equal(liveRealNodeWorkers, 4, `${order}: expected 4 spawned real Node workers`);

      const batchPromise = pool.runBatch(MtOpKind.Sha256, parityItems);
      // Let chunk 1 land in worker 0 so the batch is actively hung in flight.
      await new Promise((r) => setTimeout(r, 40));
      const tRaceStart = performance.now();

      let closePromise;
      let cancelPromise;
      if (order === "cancel_then_close") {
        cancelPromise = pool.cancelActiveBatch();
        closePromise = pool.close();
      } else {
        closePromise = pool.close();
        cancelPromise = pool.cancelActiveBatch();
      }
      const secondClosePromise = pool.close();

      // Observe exact state at the instant EACH promise settles!
      const observations = [];
      const checkQuiescentAtSettle = (label) => {
        const dt = performance.now() - tRaceStart;
        observations.push({
          label,
          dt,
          liveRealNodeWorkers,
          activeWorkers: pool.activeWorkers,
        });
        assert.equal(
          liveRealNodeWorkers,
          0,
          `${order}/${label}: settled while ${liveRealNodeWorkers} real Node workers were still alive!`,
        );
        assert.equal(
          pool.activeWorkers,
          0,
          `${order}/${label}: activeWorkers must be 0 upon settlement`,
        );
        assert.ok(
          dt >= DELAY_MS - 15,
          `${order}/${label}: settled prematurely after ${dt.toFixed(1)}ms (< ${DELAY_MS}ms delayed exit)`,
        );
      };

      await Promise.all([
        closePromise.then(() => checkQuiescentAtSettle("close")),
        secondClosePromise.then(() => checkQuiescentAtSettle("secondClose")),
        cancelPromise.then(() => checkQuiescentAtSettle("cancel")),
        batchPromise.then(
          () => assert.fail(`${order}: batch unexpectedly succeeded after cancel/close`),
          (err) => {
            assert.ok(err instanceof MtBatchError && err.kind === "Cancelled");
            checkQuiescentAtSettle("batchReject");
          },
        ),
      ]);
      assert.equal(observations.length, 4);
      assert.equal(liveRealNodeWorkers, 0);
      assert.equal(pool.activeWorkers, 0);
    }
  },
);

await runTest(
  "D2-03: cross-package native canonical digest KAT (Sha256 ['a','b','c'] == 29b284b7...1dec98) & unsupported built-in op fail-closed",
  async () => {
    const enc = new TextEncoder();
    const katItems = [enc.encode("a"), enc.encode("b"), enc.encode("c")];
    const expectedDigest = "29b284b78fa71992a3dd695b25b2cecbcee21b3cba70ffba95610df8bc1dec98";
    for (const backend of ["wasm-gc", "js"]) {
      const serial = await runBatchSerial(MtOpKind.Sha256, katItems, { backend, chunkSize: 1 });
      assert.equal(serial.canonicalDigestHex, expectedDigest, `${backend} serial KAT digest mismatch`);
      assert.equal(serial.firstErrorSlot, -1);

      const pool = await MtWebPool.open({ workers: 4, chunkSize: 1, backend });
      try {
        const rec = await pool.runBatch(MtOpKind.Sha256, katItems);
        assert.equal(rec.canonicalDigestHex, expectedDigest, `${backend} W=4 KAT digest mismatch`);
        assertReceiptsEqual(rec, serial, `${backend} W=4 KAT`);
      } finally {
        await pool.close();
      }

      // Unsupported built-in web ops MUST fail closed with ProtocolError when no verifyModuleUrl is supplied.
      await assert.rejects(
        () => runBatchSerial(MtOpKind.Ed25519Verify, [enc.encode("x")], { backend }),
        (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
      );
      await assert.rejects(
        () => runBatchSerial(MtOpKind.ConwayUtxoPrecheck, [enc.encode("x")], { backend }),
        (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
      );
    }
  },
);

await runTest(
  "D2-04 & D2-05: overflow-free merge & bounded caps reject huge total_items/frame_count/flen/start_slot on wasm-gc and js without traps",
  async () => {
    const makeRawBundle = (totalItems, frameCount, trailingFlen = null) => {
      const len = trailingFlen === null ? 28 : 33;
      const buf = new ArrayBuffer(len);
      const view = new DataView(buf);
      view.setBigUint64(0, 1n, true);
      view.setUint32(8, MtOpKind.Sha256, true);
      view.setUint32(12, totalItems >>> 0, true);
      view.setUint32(16, 2, true);
      view.setUint32(20, 4, true);
      view.setUint32(24, frameCount >>> 0, true);
      if (trailingFlen !== null) {
        view.setUint32(28, trailingFlen >>> 0, true);
      }
      return new Uint8Array(buf);
    };

    // Valid 1-item CHUNK_RESP with start_slot = 0x7FFFFFFF sent inside a valid merge bundle
    const overflowRespFrame = encodeChunkResponseFrame(1n, MtOpKind.Sha256, 0x7fffffff, [
      { slot: 0x7fffffff, code: 0, payload: new Uint8Array(0) },
    ]);
    const startSlotOverflowBundle = encodeMergeBundle(1n, MtOpKind.Sha256, 8, 2, 4, [
      overflowRespFrame,
    ]);

    const maliciousBundles = [
      ["huge total_items=0x7FFFFFFF", makeRawBundle(0x7fffffff, 0)],
      ["huge frame_count=0x7FFFFFFF", makeRawBundle(1, 0x7fffffff)],
      ["overflow flen=0x7FFFFFFF", makeRawBundle(1, 1, 0x7fffffff)],
      ["wraparound flen=0xFFFFFFFF", makeRawBundle(1, 1, 0xffffffff)],
      ["start_slot=0x7FFFFFFF wrap", startSlotOverflowBundle],
    ];

    for (const backend of ["wasm-gc", "js"]) {
      const kernel = await loadMoonBitKernel({ backend });
      for (const [label, bundle] of maliciousBundles) {
        const rawOut = kernel.mergeResponseBundle(bundle);
        assert.throws(
          () => decodeBatchReceipt(rawOut),
          (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
          `${backend}: ${label} must fail closed with ProtocolError`,
        );
      }
    }
  },
);

await runTest(
  "D2-15: strict sfmt_codec.mjs safe-integer & u64 BigInt range validation on encodeHeader/encodeErrorFrame/encodeMergeBundle",
  async () => {
    const validBase = {
      msgType: MtMsgType.ChunkReq,
      epoch: 0n,
      opKind: MtOpKind.Sha256,
      startSlot: 0,
      itemCount: 1,
      payloadLen: 0,
    };
    // Positive u64 boundary checks
    assert.equal(encodeHeader({ ...validBase, epoch: 0n }).byteLength, 32);
    assert.equal(encodeHeader({ ...validBase, epoch: (1n << 64n) - 1n }).byteLength, 32);
    assert.equal(encodeHeader({ ...validBase, epoch: 42 }).byteLength, 32);

    const badHeaders = [
      ["epoch negative BigInt", { ...validBase, epoch: -1n }],
      ["epoch >= 2^64 BigInt", { ...validBase, epoch: 1n << 64n }],
      ["epoch float", { ...validBase, epoch: 1.5 }],
      ["epoch NaN", { ...validBase, epoch: Number.NaN }],
      ["epoch unsafe int", { ...validBase, epoch: Number.MAX_SAFE_INTEGER + 1 }],
      ["epoch string", { ...validBase, epoch: "42" }],
      ["epoch null", { ...validBase, epoch: null }],
      ["startSlot NaN", { ...validBase, startSlot: Number.NaN }],
      ["startSlot Infinity", { ...validBase, startSlot: Number.POSITIVE_INFINITY }],
      ["startSlot float", { ...validBase, startSlot: 1.5 }],
      ["startSlot string", { ...validBase, startSlot: "16" }],
      ["startSlot > Int31", { ...validBase, startSlot: 0x80000000 }],
      ["itemCount NaN", { ...validBase, itemCount: Number.NaN }],
      ["itemCount float", { ...validBase, itemCount: 2.25 }],
      ["payloadLen NaN", { ...validBase, payloadLen: Number.NaN }],
      ["payloadLen float", { ...validBase, payloadLen: 3.5 }],
      ["opKind NaN", { ...validBase, opKind: Number.NaN }],
      ["msgType float", { ...validBase, msgType: 2.5 }],
    ];
    for (const [label, hdr] of badHeaders) {
      assert.throws(
        () => encodeHeader(hdr),
        (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
        `encodeHeader(${label}) must throw ProtocolError`,
      );
    }

    assert.throws(
      () => encodeErrorFrame(-1n, 0, 0, 0, 1, "bad"),
      (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
    );
    assert.throws(
      () => encodeErrorFrame(1n, Number.NaN, 0, 0, 1, "bad"),
      (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
    );
    assert.throws(
      () => encodeMergeBundle(1n << 64n, MtOpKind.Sha256, 1, 1, 1, []),
      (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
    );
    assert.throws(
      () => encodeMergeBundle(1n, MtOpKind.Sha256, Number.NaN, 1, 1, []),
      (err) => err instanceof MtBatchError && err.kind === "ProtocolError",
    );
  },
);

// ---------------------------------------------------------------------------
// 5. Real Wall-Clock Multicore Scaling on muninn: 2,000 × 4 KiB Sha256 batch
//    across W = 1, 2, 4, 8, 16 on BOTH `wasm-gc` AND `js`!
// ---------------------------------------------------------------------------
console.log("\n=== REAL WALL-CLOCK MULTICORE SCALING: 2,000 x 4 KiB pure-MoonBit SHA-256 ===");
const benchItems = makeSyntheticItems(2000, 4096);
const benchSummary = {};

for (const backend of ["wasm-gc", "js"]) {
  // Reference serial W=1 (direct in-process, zero worker IPC)
  const serialPool = await MtWebPool.open({ workers: 1, chunkSize: 16, backend });
  // Warmup pass so V8 JIT / TurboFan tiers up evenly across W=1..16
  await serialPool.runBatch(MtOpKind.Sha256, benchItems);

  const serialRuns = [];
  let refReceipt = null;
  for (let r = 0; r < 3; r++) {
    const t1Start = performance.now();
    refReceipt = await serialPool.runBatch(MtOpKind.Sha256, benchItems);
    serialRuns.push(performance.now() - t1Start);
  }
  serialRuns.sort((a, b) => a - b);
  const t1Ms = serialRuns[1];
  await serialPool.close();

  assert.equal(refReceipt.itemCount, 2000);
  assert.equal(refReceipt.firstErrorSlot, -1);

  const rows = [{ W: 1, ms: t1Ms, speedup: 1.0, digest: refReceipt.canonicalDigestHex }];

  for (const W of [2, 4, 8, 16]) {
    const pool = await MtWebPool.open({ workers: W, chunkSize: 16, backend });
    try {
      // Two warm passes on persistent workers so V8 TurboFan finishes tier-up before timing
      await pool.runBatch(MtOpKind.Sha256, benchItems);
      await pool.runBatch(MtOpKind.Sha256, benchItems);
      const runs = [];
      for (let r = 0; r < 3; r++) {
        const tStart = performance.now();
        const rec = await pool.runBatch(MtOpKind.Sha256, benchItems);
        runs.push(performance.now() - tStart);
        assert.equal(
          rec.canonicalDigestHex,
          refReceipt.canonicalDigestHex,
          `bench digest mismatch for ${backend} W=${W}`,
        );
        assert.equal(rec.firstErrorSlot, -1);
      }
      runs.sort((a, b) => a - b);
      const elapsedMs = runs[1];
      rows.push({
        W,
        ms: elapsedMs,
        speedup: t1Ms / elapsedMs,
        digest: refReceipt.canonicalDigestHex,
      });
    } finally {
      await pool.close();
      assert.equal(pool.activeWorkers, 0);
    }
  }

  benchSummary[backend] = rows;
  console.log(`\nBackend: ${backend} (digest=${refReceipt.canonicalDigestHex.slice(0, 16)}...)`);
  for (const r of rows) {
    console.log(
      `  W=${String(r.W).padStart(2)}  wall=${r.ms.toFixed(1).padStart(7)} ms  speedup=${r.speedup.toFixed(2)}x`,
    );
  }
}

// Verify cross-backend 2,000-block benchmark digests match bit-for-bit!
assert.equal(
  benchSummary["wasm-gc"][0].digest,
  benchSummary["js"][0].digest,
  "2000x4KiB benchmark digest must be identical across wasm-gc and js!",
);

console.log(`\nALL ${passed} NODE MULTICORE VERIFICATION TESTS PASSED (0 failures).`);
