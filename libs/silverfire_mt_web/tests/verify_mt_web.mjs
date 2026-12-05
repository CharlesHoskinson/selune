#!/usr/bin/env node
// Real Node.js Multicore Verification, Fault Injection & Wall-Clock Scaling Harness
// for `libs/silverfire_mt_web/` (`wasm-gc` AND `js` builds of the MoonBit kernel).
// Zero external dependencies, zero SharedArrayBuffer!

import assert from "node:assert/strict";
import { performance } from "node:perf_hooks";
import {
  HostToWorkerMsgType,
  MtBatchError,
  MtOpKind,
  MtWebPool,
  VERDICT_INVALID_ITEM,
  WorkerToHostMsgType,
  bytesToHex,
  decodeChunkResponseFrame,
  decodeHostToWorker,
  decodeWorkerToHost,
  loadMoonBitKernel,
  normalizeCustomVerdict,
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
      refSerial.verdicts[refSerial.firstErrorSlot].code === 1 ||
        refSerial.verdicts[refSerial.firstErrorSlot].code === 2,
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

await runTest(
  "Finding #8: malformed custom verifier returns ({}, false, null, undefined, '0', NaN, {code:'ok'}, out-of-set) fail closed to 251 on W=1, W=2 Node workers, and browser worker helper",
  async () => {
    const malformedCases = [
      { label: "{}", ret: () => ({}) },
      { label: "false", ret: () => false },
      { label: "null", ret: () => null },
      { label: "undefined", ret: () => undefined },
      { label: '"0"', ret: () => "0" },
      { label: "NaN", ret: () => Number.NaN },
      { label: '{ code: "ok" }', ret: () => ({ code: "ok" }) },
      { label: '{ code: "0" }', ret: () => ({ code: "0" }) },
      { label: "{ code: NaN }", ret: () => ({ code: Number.NaN }) },
      { label: "{ code: 0.5 }", ret: () => ({ code: 0.5 }) },
      { label: "{ code: 17 }", ret: () => ({ code: 17 }) },
      { label: "{ code: -1 }", ret: () => ({ code: -1 }) },
      { label: "{ code: 256 }", ret: () => ({ code: 256 }) },
      { label: '{ code: 0, payload: "bad" }', ret: () => ({ code: 0, payload: "bad" }) },
    ];

    const sampleItems = [new Uint8Array([0xaa]), new Uint8Array([0xbb])];
    for (const tc of malformedCases) {
      // Slot 0 valid, slot 1 returns malformed shape -> MUST fail closed with code 251 and firstErrorSlot === 1
      let call = 0;
      const serialRec = await runBatchSerial(MtOpKind.EcdsaSecp256k1Cip49, sampleItems, {
        backend: "wasm-gc",
        verifyFn: () => {
          const idx = call++;
          if (idx === 0) return { code: 0, payload: new Uint8Array([1]) };
          return tc.ret();
        },
      });
      assert.equal(serialRec.verdicts[0].code, 0, `${tc.label}: slot 0 control must stay 0`);
      assert.equal(serialRec.verdicts[1].code, 251, `${tc.label}: malformed return must map to 251, never 0`);
      assert.notEqual(serialRec.verdicts[1].code, 0, `${tc.label}: must fail closed (!= 0)`);
      assert.equal(serialRec.firstErrorSlot, 1, `${tc.label}: firstErrorSlot must be >= 0 (slot 1)`);

      // Also test slot 0 malformed directly -> firstErrorSlot === 0
      const singleRec = await runBatchSerial(MtOpKind.EcdsaSecp256k1Cip49, [new Uint8Array([0xcc])], {
        backend: "wasm-gc",
        verifyFn: () => tc.ret(),
      });
      assert.equal(singleRec.verdicts[0].code, 251, `${tc.label}: single-slot malformed return must map to 251`);
      assert.equal(singleRec.firstErrorSlot, 0, `${tc.label}: single-slot firstErrorSlot must be 0`);
    }

    // Exercise ALL malformed shapes through real W=2 node:worker_threads (`mt_worker_node.mjs`)!
    const malformedVerifierUrl = new URL("./malformed_verifier.mjs", import.meta.url).href;
    const workerItems = [];
    for (let tag = 0; tag <= 14; tag++) {
      workerItems.push(new Uint8Array([tag]));
    }
    const serialRef = await runBatchSerial(MtOpKind.EcdsaSecp256k1Cip49, workerItems, {
      backend: "wasm-gc",
      verifyModuleUrl: malformedVerifierUrl,
    });
    assert.equal(serialRef.verdicts[0].code, 0);
    assert.equal(serialRef.firstErrorSlot, 1);
    for (let tag = 1; tag <= 14; tag++) {
      assert.equal(serialRef.verdicts[tag].code, 251, `W=1 tag=${tag} must fail closed to 251`);
    }

    const poolW2 = await MtWebPool.open({
      workers: 2,
      chunkSize: 4,
      backend: "wasm-gc",
      verifyModuleUrl: malformedVerifierUrl,
    });
    try {
      const parRec = await poolW2.runBatch(MtOpKind.EcdsaSecp256k1Cip49, workerItems);
      assertReceiptsEqual(parRec, serialRef, "Finding #8 W=2 worker_threads vs W=1 parity");
      assert.equal(parRec.firstErrorSlot, 1);
      for (let tag = 1; tag <= 14; tag++) {
        assert.equal(parRec.verdicts[tag].code, 251, `W=2 tag=${tag} must fail closed to 251`);
      }
    } finally {
      await poolW2.close();
      assert.equal(poolW2.activeWorkers, 0);
    }

    // Exercise the actual browser worker entrypoint (`mt_worker_browser.mjs`) via a globalThis.self shim!
    const prevSelf = globalThis.self;
    try {
      const posted = [];
      globalThis.self = {
        onmessage: null,
        postMessage(msg) {
          posted.push(msg);
        },
      };
      await import(`../host/mt_worker_browser.mjs?test_f8=${Date.now()}`);
      assert.equal(typeof globalThis.self.onmessage, "function");
      await globalThis.self.onmessage({
        data: {
          type: "INIT",
          workerId: 0,
          generation: 1,
          backend: "wasm-gc",
          verifyModuleUrl: malformedVerifierUrl,
          epoch: 1n,
        },
      });
      assert.equal(posted.length, 1);
      assert.equal(posted[0].type, "READY");

      const {
        encodeChunkRequestFrame,
        encodeMergeBundle,
        decodeBatchReceipt,
      } = await import("../host/sfmt_codec.mjs");
      const reqFrame = encodeChunkRequestFrame(
        1n,
        MtOpKind.EcdsaSecp256k1Cip49,
        0,
        workerItems,
      );
      await globalThis.self.onmessage({
        data: { type: "CHUNK_REQ", epoch: 1n, frame: reqFrame.buffer },
      });
      assert.equal(posted.length, 2);
      assert.equal(posted[1].type, "CHUNK_RESP");
      const kMerge = await loadMoonBitKernel({ backend: "wasm-gc" });
      const browserBundle = encodeMergeBundle(
        1n,
        MtOpKind.EcdsaSecp256k1Cip49,
        workerItems.length,
        1,
        workerItems.length,
        [new Uint8Array(posted[1].frame)],
      );
      const browserReceipt = decodeBatchReceipt(kMerge.mergeResponseBundle(browserBundle));
      assert.equal(browserReceipt.verdicts[0].code, 0);
      assert.equal(browserReceipt.firstErrorSlot, 1);
      for (let tag = 1; tag <= 14; tag++) {
        assert.equal(
          browserReceipt.verdicts[tag].code,
          251,
          `browser worker tag=${tag} must fail closed to 251`,
        );
      }
    } finally {
      if (prevSelf === undefined) {
        delete globalThis.self;
      } else {
        globalThis.self = prevSelf;
      }
    }
  },
);

await runTest(
  "Finding #20 (mt_web): handshake build/artifact/table digest pinning fails closed when configured or mismatched",
  async () => {
    const k = await loadMoonBitKernel({ backend: "wasm-gc" });
    const realBuild = k.buildDigest();
    const realTable = k.tableDigest();
    const realArtifact = k.artifactDigest();
    assert.equal(realBuild.byteLength, 32);
    assert.equal(realTable.byteLength, 32);
    assert.equal(realArtifact.byteLength, 32);

    // Matching configured pins MUST succeed on W=1 and W=2.
    const okPool = await MtWebPool.open({
      workers: 2,
      backend: "wasm-gc",
      expectedBuildDigest: realBuild,
      expectedTableDigest: realTable,
      expectedArtifactDigest: realArtifact,
    });
    try {
      const rec = await okPool.runBatch(MtOpKind.Sha256, [new Uint8Array([1, 2, 3])]);
      assert.equal(rec.firstErrorSlot, -1);
    } finally {
      await okPool.close();
      assert.equal(okPool.activeWorkers, 0);
    }

    // Flipped expectedBuildDigest / expectedTableDigest / expectedArtifactDigest MUST fail closed!
    const badBuild = realBuild.slice();
    badBuild[0] ^= 0x01;
    const badTable = realTable.slice();
    badTable[31] ^= 0x01;
    const badArtifact = realArtifact.slice();
    badArtifact[15] ^= 0x80;

    for (const workers of [1, 2]) {
      await assert.rejects(
        () => MtWebPool.open({ workers, backend: "wasm-gc", expectedBuildDigest: badBuild }),
        (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
      );
      await assert.rejects(
        () => MtWebPool.open({ workers, backend: "wasm-gc", expectedTableDigest: badTable }),
        (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
      );
      await assert.rejects(
        () => MtWebPool.open({ workers, backend: "wasm-gc", expectedArtifactDigest: badArtifact }),
        (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
      );
    }

    // Invalid configured expectedBuildDigest shapes (all-zero, wrong length, bad hex) -> InvalidConfig!
    await assert.rejects(
      () => MtWebPool.open({ workers: 1, expectedBuildDigest: new Uint8Array(32) }),
      (err) => err instanceof MtBatchError && err.kind === "InvalidConfig",
    );
    await assert.rejects(
      () => MtWebPool.open({ workers: 1, expectedBuildDigest: "not-hex" }),
      (err) => err instanceof MtBatchError && err.kind === "InvalidConfig",
    );

    // Prove buildDigest is genuinely bound to the loaded .wasm bytes (appending a harmless
    // WebAssembly custom section changes BOTH artifactDigest and buildDigest!).
    const { loadWasmBytes, defaultWasmUrl } = await import("../host/sfmt_codec.mjs");
    const origWasm = await loadWasmBytes(defaultWasmUrl());
    // Valid Wasm custom section (id=0, size=5, name="pin", payload="x")
    const customSec = new Uint8Array([0x00, 0x05, 0x03, 0x70, 0x69, 0x6e, 0x78]);
    const modifiedWasm = new Uint8Array(origWasm.byteLength + customSec.byteLength);
    modifiedWasm.set(origWasm, 0);
    modifiedWasm.set(customSec, origWasm.byteLength);
    const kMod = await loadMoonBitKernel({ backend: "wasm-gc", wasmBytes: modifiedWasm });
    assert.notDeepEqual(kMod.artifactDigest(), realArtifact, "artifactDigest must change when wasm bytes change");
    assert.notDeepEqual(kMod.buildDigest(), realBuild, "buildDigest must change when wasm bytes change");
    // And pinning the original buildDigest rejects the modified wasm artifact fail-closed!
    await assert.rejects(
      () =>
        MtWebPool.open({
          workers: 2,
          backend: "wasm-gc",
          wasmBytes: modifiedWasm,
          expectedBuildDigest: realBuild,
        }),
      (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
    );
  },
);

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
  "CAG-28 startup quiescence: close() mid-startup during replacement generation (delayed READY + delayed exit) terminates all workers and blocks post-close publication",
  async () => {
    const READY_DELAY_MS = 250;
    const EXIT_DELAY_MS = 150;
    let liveRealNodeWorkers = 0;
    let replacementSpawned = 0;
    let resolveAllReplacementSpawned = null;
    const allReplacementSpawned = new Promise((r) => {
      resolveAllReplacementSpawned = r;
    });
    const pendingReadyTimers = [];

    const factory = (WorkerCtor, workerUrl, workerOpts, _idx, gen) => {
      const real = new WorkerCtor(workerUrl, workerOpts);
      liveRealNodeWorkers += 1;
      real.on("exit", () => {
        liveRealNodeWorkers -= 1;
      });

      if (gen > 1) {
        replacementSpawned += 1;
        if (replacementSpawned === 4 && resolveAllReplacementSpawned) {
          resolveAllReplacementSpawned();
        }
        // Delay READY delivery for replacement generation so close() deterministically hits mid-startup.
        const origOn = real.on.bind(real);
        real.on = (event, listener) => {
          if (event === "message") {
            return origOn("message", (msg) => {
              if (msg && msg.type === "READY") {
                const t = setTimeout(() => listener(msg), READY_DELAY_MS);
                pendingReadyTimers.push(t);
                return;
              }
              listener(msg);
            });
          }
          return origOn(event, listener);
        };
        const origTerminate = real.terminate.bind(real);
        let termPromise = null;
        real.terminate = () => {
          if (termPromise) return termPromise;
          termPromise = new Promise((resolve, reject) => {
            setTimeout(() => {
              origTerminate().then(resolve, reject);
            }, EXIT_DELAY_MS);
          });
          return termPromise;
        };
      }
      return real;
    };

    const pool = await MtWebPool.open({
      workers: 4,
      chunkSize: 8,
      backend: "wasm-gc",
      nodeWorkerFactory: factory,
      faultHook: { mode: "hang", workerId: 0, onChunk: 1, delayMs: 60_000 },
    });
    assert.equal(liveRealNodeWorkers, 4);

    // 1. Retire generation 1 via cancellation (leaving pool open with 0 workers).
    const ac1 = new AbortController();
    setTimeout(() => ac1.abort(), 40);
    await assert.rejects(
      () => pool.runBatch(MtOpKind.Sha256, parityItems, { signal: ac1.signal }),
      (err) => err instanceof MtBatchError && err.kind === "Cancelled",
    );
    assert.equal(liveRealNodeWorkers, 0, "generation 1 must be fully quiescent after cancel");
    assert.equal(pool.activeWorkers, 0);
    assert.equal(pool.closed, false);

    // 2. Trigger replacement generation startup with delayed READY and invoke close() mid-startup!
    const replacementBatchPromise = pool.runBatch(MtOpKind.Sha256, parityItems);
    await allReplacementSpawned;
    assert.equal(replacementSpawned, 4, "expected 4 replacement Node workers spawned");
    assert.equal(liveRealNodeWorkers, 4, "expected 4 live replacement Node workers mid-startup");
    assert.equal(pool.activeWorkers, 4, "activeWorkers must include #startingWorkers mid-startup");

    // Concurrent second runBatch during startup must fail closed without spawning another generation.
    await assert.rejects(
      () => pool.runBatch(MtOpKind.Sha256, parityItems),
      (err) => err instanceof MtBatchError && err.kind === "InvalidConfig",
    );
    assert.equal(replacementSpawned, 4);

    const tCloseStart = performance.now();
    const closePromise1 = pool.close();
    const closePromise2 = pool.close();

    const checkAtSettle = (label) => {
      const dt = performance.now() - tCloseStart;
      assert.equal(
        liveRealNodeWorkers,
        0,
        `${label}: settled while ${liveRealNodeWorkers} replacement Node workers were still alive!`,
      );
      assert.equal(pool.activeWorkers, 0, `${label}: activeWorkers must be 0 upon settlement`);
      assert.ok(
        dt >= EXIT_DELAY_MS - 15,
        `${label}: settled prematurely after ${dt.toFixed(1)}ms (< ${EXIT_DELAY_MS}ms delayed exit)`,
      );
    };

    await Promise.all([
      closePromise1.then(() => checkAtSettle("close1")),
      closePromise2.then(() => checkAtSettle("close2")),
      replacementBatchPromise.then(
        () => assert.fail("replacement batch unexpectedly succeeded after mid-startup close()"),
        (err) => {
          assert.ok(err instanceof MtBatchError && err.kind === "Cancelled");
          checkAtSettle("replacementBatchReject");
        },
      ),
    ]);

    // 3. Wait past the delayed READY window to prove late READY timers NEVER publish post-close workers!
    await new Promise((r) => setTimeout(r, READY_DELAY_MS + 60));
    for (const t of pendingReadyTimers) clearTimeout(t);
    assert.equal(liveRealNodeWorkers, 0, "post-close live worker count must remain 0");
    assert.equal(pool.activeWorkers, 0, "no worker may ever be published post-close");
    assert.equal(pool.closed, true);
    await assert.rejects(
      () => pool.runBatch(MtOpKind.Sha256, parityItems),
      (err) => err instanceof MtBatchError && err.kind === "InvalidConfig",
    );
    assert.equal(replacementSpawned, 4, "no workers may spawn after close()");

    // 4. Subcase B: close() invoked synchronously on the exact final READY microtask rejects publication!
    let liveBrowserMock = 0;
    let closeTriggeredOnLastReady = null;
    let poolB = null;
    const browserRaceFactory = (_workerUrl, idx, gen) => {
      liveBrowserMock += 1;
      const mock = {
        onmessage: null,
        onerror: null,
        terminated: false,
        kernelPromise: loadMoonBitKernel({ backend: "wasm-gc" }),
        postMessage(msg) {
          queueMicrotask(async () => {
            if (mock.terminated) return;
            const k = await mock.kernelPromise;
            if (msg.type === "INIT") {
              const ready = k.warmupReadyFrame(BigInt(msg.epoch), msg.workerId, 0);
              if (gen > 1 && idx === 3 && poolB && !closeTriggeredOnLastReady) {
                // Deliver final READY and immediately trigger close() before publication can occur.
                mock.onmessage?.({
                  data: { type: "READY", workerId: msg.workerId, generation: msg.generation, frame: ready.buffer },
                });
                closeTriggeredOnLastReady = poolB.close();
                return;
              }
              mock.onmessage?.({
                data: { type: "READY", workerId: msg.workerId, generation: msg.generation, frame: ready.buffer },
              });
            } else if (msg.type === "CHUNK_REQ" && gen === 1) {
              // Hang gen 1 so we can retire it and spawn replacement gen 2.
              return;
            }
          });
        },
        terminate() {
          if (mock.terminated) return Promise.resolve();
          return new Promise((resolve) => {
            setTimeout(() => {
              if (!mock.terminated) {
                mock.terminated = true;
                liveBrowserMock -= 1;
              }
              resolve();
            }, 80);
          });
        },
      };
      return mock;
    };

    poolB = await MtWebPool.open({
      workers: 4,
      chunkSize: 8,
      backend: "wasm-gc",
      runtime: "browser",
      browserWorkerFactory: browserRaceFactory,
    });
    assert.equal(liveBrowserMock, 4);
    const acB = new AbortController();
    setTimeout(() => acB.abort(), 30);
    await assert.rejects(
      () => poolB.runBatch(MtOpKind.Sha256, parityItems, { signal: acB.signal }),
      (err) => err instanceof MtBatchError && err.kind === "Cancelled",
    );
    assert.equal(liveBrowserMock, 0);

    await assert.rejects(
      () => poolB.runBatch(MtOpKind.Sha256, parityItems),
      (err) => err instanceof MtBatchError && err.kind === "Cancelled",
    );
    assert.ok(closeTriggeredOnLastReady, "expected close() to fire on final READY tick");
    await closeTriggeredOnLastReady;
    assert.equal(liveBrowserMock, 0, "post-READY pre-publication close() must terminate all workers");
    assert.equal(poolB.activeWorkers, 0, "no browser worker may remain published after close()");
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

await runTest(
  "serial W=1 enforces AbortSignal (pre-aborted & mid-batch), cancelActiveBatch(), and deadlines fail-closed",
  async () => {
    // 1. Pre-aborted AbortSignal MUST fail closed BEFORE work runs (0 verifier calls!)
    let preAbortCalls = 0;
    const preAbortPool = await MtWebPool.open({
      workers: 1,
      chunkSize: 4,
      backend: "wasm-gc",
      verifyFn: () => {
        preAbortCalls += 1;
        return { code: 0, payload: new Uint8Array([1]) };
      },
    });
    try {
      const ac = new AbortController();
      ac.abort();
      await assert.rejects(
        () =>
          preAbortPool.runBatch(MtOpKind.Sha256, [new Uint8Array([1]), new Uint8Array([2])], {
            signal: ac.signal,
          }),
        (err) => err instanceof MtBatchError && err.kind === "Cancelled",
      );
      assert.equal(preAbortCalls, 0, "pre-aborted signal must execute zero items on W=1");

      // Empty batch with pre-aborted signal also fails closed with Cancelled.
      await assert.rejects(
        () => preAbortPool.runBatch(MtOpKind.Sha256, [], { signal: ac.signal }),
        (err) => err instanceof MtBatchError && err.kind === "Cancelled",
      );
      // Direct runBatchSerial with pre-aborted signal fails closed before work runs.
      await assert.rejects(
        () =>
          runBatchSerial(MtOpKind.Sha256, [new Uint8Array([9])], {
            signal: ac.signal,
            verifyFn: () => {
              preAbortCalls += 1;
              return { code: 0, payload: new Uint8Array([1]) };
            },
          }),
        (err) => err instanceof MtBatchError && err.kind === "Cancelled",
      );
      assert.equal(preAbortCalls, 0);
    } finally {
      await preAbortPool.close();
    }

    // 2. Mid-batch AbortSignal between items stops early and rejects with Cancelled.
    let midCalls = 0;
    const midAc = new AbortController();
    const midPool = await MtWebPool.open({
      workers: 1,
      chunkSize: 4,
      backend: "wasm-gc",
      verifyFn: () => {
        midCalls += 1;
        if (midCalls === 2) midAc.abort();
        return { code: 0, payload: new Uint8Array([midCalls]) };
      },
    });
    try {
      const tenItems = Array.from({ length: 10 }, (_, i) => new Uint8Array([i]));
      await assert.rejects(
        () => midPool.runBatch(MtOpKind.Sha256, tenItems, { signal: midAc.signal }),
        (err) => err instanceof MtBatchError && err.kind === "Cancelled",
      );
      assert.equal(midCalls, 2, "mid-batch abort must stop remaining serial items");
    } finally {
      await midPool.close();
    }

    // 3. Async serial batch cancelled via cancelActiveBatch() awaits unwind and rejects with Cancelled.
    const cancelPool = await MtWebPool.open({
      workers: 1,
      chunkSize: 2,
      backend: "wasm-gc",
      verifyFn: () => new Promise(() => {}),
    });
    try {
      const batchPromise = cancelPool.runBatch(MtOpKind.Sha256, [new Uint8Array([1])], {
        deadlineMs: 5000,
      });
      await new Promise((r) => setTimeout(r, 15));
      const cancelPromise = cancelPool.cancelActiveBatch();
      assert.equal(typeof cancelPromise?.then, "function");
      await assert.rejects(
        () => batchPromise,
        (err) => err instanceof MtBatchError && err.kind === "Cancelled",
      );
      await cancelPromise;
    } finally {
      await cancelPool.close();
    }

    // 4. Expired deadline on W=1 fails closed for sync slow verifier, hanging async verifier, and heavy SHA-256.
    let syncSlowCalls = 0;
    const slowSyncPool = await MtWebPool.open({
      workers: 1,
      chunkSize: 4,
      backend: "wasm-gc",
      verifyFn: () => {
        syncSlowCalls += 1;
        const end = performance.now() + 8;
        while (performance.now() < end) {
          // intentional CPU work to exceed tight serial deadline
        }
        return { code: 0, payload: new Uint8Array([1]) };
      },
    });
    try {
      const many = Array.from({ length: 20 }, (_, i) => new Uint8Array([i]));
      await assert.rejects(
        () => slowSyncPool.runBatch(MtOpKind.Sha256, many, { deadlineMs: 12 }),
        (err) => err instanceof MtBatchError && err.kind === "DeadlineExceeded",
      );
      assert.ok(syncSlowCalls < 20, `expected early deadline stop, ran ${syncSlowCalls}/20 items`);
    } finally {
      await slowSyncPool.close();
    }

    const hangAsyncPool = await MtWebPool.open({
      workers: 1,
      chunkSize: 2,
      backend: "wasm-gc",
      verifyFn: () => new Promise(() => {}),
    });
    try {
      const t0 = performance.now();
      await assert.rejects(
        () => hangAsyncPool.runBatch(MtOpKind.Sha256, [new Uint8Array([1])], { deadlineMs: 25 }),
        (err) => err instanceof MtBatchError && err.kind === "DeadlineExceeded",
      );
      assert.ok(performance.now() - t0 < 2000, "hanging async serial verifier must time out promptly");
    } finally {
      await hangAsyncPool.close();
    }

    const shaSerialPool = await MtWebPool.open({
      workers: 1,
      chunkSize: 16,
      backend: "wasm-gc",
    });
    try {
      const heavySha = makeSyntheticItems(256, 65536); // 16 MiB
      await assert.rejects(
        () => shaSerialPool.runBatch(MtOpKind.Sha256, heavySha, { deadlineMs: 1 }),
        (err) => err instanceof MtBatchError && err.kind === "DeadlineExceeded",
      );
    } finally {
      await shaSerialPool.close();
    }
  },
);

await runTest(
  "verifier module & local import closure digest bound into READY build_digest and artifactDigest",
  async () => {
    const [{ mkdtemp, readFile, rm, writeFile }, { tmpdir }, pathMod, { pathToFileURL }] =
      await Promise.all([
        import("node:fs/promises"),
        import("node:os"),
        import("node:path"),
        import("node:url"),
      ]);

    const baseKernel = await loadMoonBitKernel({ backend: "wasm-gc" });
    assert.equal(baseKernel.verifierDigest(), null);

    const ecdsaVerifierUrl = new URL("./ecdsa_lab_verifier.mjs", import.meta.url).href;
    const withVerifier = await loadMoonBitKernel({
      backend: "wasm-gc",
      verifyModuleUrl: ecdsaVerifierUrl,
    });
    assert.equal(withVerifier.verifierDigest().byteLength, 32);
    assert.notDeepEqual(
      withVerifier.artifactDigest(),
      baseKernel.artifactDigest(),
      "artifactDigest must change when a verifier module is configured",
    );
    assert.notDeepEqual(
      withVerifier.buildDigest(),
      baseKernel.buildDigest(),
      "READY buildDigest must change when a verifier module is configured",
    );

    const scratchDir = await mkdtemp(pathMod.join(tmpdir(), "sfmt-verifier-pin-"));
    try {
      const subPath = pathMod.join(scratchDir, "dep.mjs");
      const v1Path = pathMod.join(scratchDir, "verifier_a.mjs");
      const v2Path = pathMod.join(scratchDir, "verifier_b.mjs");

      await writeFile(subPath, "export const TAG = 1;\n");
      const verifierSrc =
        'import { TAG } from "./dep.mjs";\nexport function verifyItem(_op, b) { return { code: 0, payload: new Uint8Array([TAG, b.byteLength & 0xff]) }; }\n';
      await writeFile(v1Path, verifierSrc);
      await writeFile(v2Path, verifierSrc + "// swapped verifier module\n");

      const v1Url = pathToFileURL(v1Path).href;
      const v2Url = pathToFileURL(v2Path).href;

      const kV1 = await loadMoonBitKernel({ backend: "wasm-gc", verifyModuleUrl: v1Url });
      const kV2 = await loadMoonBitKernel({ backend: "wasm-gc", verifyModuleUrl: v2Url });
      assert.notDeepEqual(kV1.verifierDigest(), kV2.verifierDigest());
      assert.notDeepEqual(kV1.artifactDigest(), kV2.artifactDigest());
      assert.notDeepEqual(kV1.buildDigest(), kV2.buildDigest());

      // Exact pins accept v1 on W=1 and W=2; swapped v2 fails closed on every pin!
      for (const workers of [1, 2]) {
        const okPool = await MtWebPool.open({
          workers,
          backend: "wasm-gc",
          verifyModuleUrl: v1Url,
          expectedArtifactDigest: kV1.artifactDigest(),
          expectedBuildDigest: kV1.buildDigest(),
          expectedVerifierDigest: kV1.verifierDigest(),
        });
        try {
          assert.deepEqual(okPool.artifactDigest, kV1.artifactDigest());
          assert.deepEqual(okPool.verifierDigest, kV1.verifierDigest());
          const rec = await okPool.runBatch(MtOpKind.Sha256, [new Uint8Array([7])]);
          assert.equal(rec.firstErrorSlot, -1);
        } finally {
          await okPool.close();
        }

        await assert.rejects(
          () =>
            MtWebPool.open({
              workers,
              backend: "wasm-gc",
              verifyModuleUrl: v2Url,
              expectedArtifactDigest: kV1.artifactDigest(),
            }),
          (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
        );
        await assert.rejects(
          () =>
            MtWebPool.open({
              workers,
              backend: "wasm-gc",
              verifyModuleUrl: v2Url,
              expectedBuildDigest: kV1.buildDigest(),
            }),
          (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
        );
      }

      // Worker-side swap: host expects v1, adversarial worker loads v2 -> READY rejects!
      await assert.rejects(
        () =>
          MtWebPool.open({
            workers: 2,
            backend: "wasm-gc",
            verifyModuleUrl: v1Url,
            nodeWorkerFactory(WorkerCtor, workerUrl, opts, idx) {
              const patchedOpts =
                idx === 1
                  ? { ...opts, workerData: { ...opts.workerData, verifyModuleUrl: v2Url } }
                  : opts;
              return new WorkerCtor(workerUrl, patchedOpts);
            },
          }),
        (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
      );

      // Mutating a statically imported local dependency beneath v1 MUST also invalidate digests!
      const origV1Art = kV1.artifactDigest();
      const origV1Build = kV1.buildDigest();
      await writeFile(subPath, "export const TAG = 2;\n");
      const kV1MutDep = await loadMoonBitKernel({ backend: "wasm-gc", verifyModuleUrl: v1Url });
      assert.notDeepEqual(kV1MutDep.artifactDigest(), origV1Art);
      assert.notDeepEqual(kV1MutDep.buildDigest(), origV1Build);
      await assert.rejects(
        () =>
          MtWebPool.open({
            workers: 1,
            backend: "wasm-gc",
            verifyModuleUrl: v1Url,
            expectedArtifactDigest: origV1Art,
          }),
        (err) => err instanceof MtBatchError && err.kind === "HandshakeMismatch",
      );
      // Confirm original file was readable (keeps readFile import used cleanly).
      assert.ok((await readFile(v1Path, "utf8")).includes("TAG"));
    } finally {
      await rm(scratchDir, { recursive: true, force: true });
    }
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

await runTest(
  "E2/A8: exhaustive direction-indexed decodeHostToWorker / decodeWorkerToHost reject malformed, unknown, wrong-direction, and non-finite inputs fail-closed with code 251",
  async () => {
    const dummyFrame = new Uint8Array(32).buffer;
    // Valid Host -> Worker messages decode cleanly
    const initDec = decodeHostToWorker({
      type: HostToWorkerMsgType.INIT,
      workerId: 0,
      generation: 1,
      backend: "wasm-gc",
      epoch: 0n,
    });
    assert.equal(initDec.type, HostToWorkerMsgType.INIT);
    const reqDec = decodeHostToWorker({
      type: HostToWorkerMsgType.CHUNK_REQ,
      generation: 1,
      epoch: 2n,
      frame: dummyFrame,
    });
    assert.equal(reqDec.type, HostToWorkerMsgType.CHUNK_REQ);
    assert.equal(decodeHostToWorker({ type: HostToWorkerMsgType.DRAIN, generation: 1 }).type, "DRAIN");
    assert.equal(decodeHostToWorker({ type: HostToWorkerMsgType.SHUTDOWN, generation: 1 }).type, "SHUTDOWN");

    // Valid Worker -> Host messages decode cleanly
    assert.equal(
      decodeWorkerToHost({ type: WorkerToHostMsgType.READY, workerId: 0, generation: 1, frame: dummyFrame }).type,
      "READY",
    );
    assert.equal(
      decodeWorkerToHost({ type: WorkerToHostMsgType.CHUNK_RESP, workerId: 0, generation: 1, epoch: 2n, frame: dummyFrame }).type,
      "CHUNK_RESP",
    );
    assert.equal(
      decodeWorkerToHost({ type: WorkerToHostMsgType.DRAINED, workerId: 0, generation: 1 }).type,
      "DRAINED",
    );
    assert.equal(
      decodeWorkerToHost({ type: WorkerToHostMsgType.ERROR, workerId: 0, generation: 1, code: 251, message: "bad" }).code,
      251,
    );

    // Exhaustive malformed / wrong-direction rejection on BOTH channels (verdictCode === 251)
    const badHostMsgs = [
      null,
      undefined,
      false,
      true,
      0,
      "INIT",
      [],
      {},
      { type: "UNKNOWN_OP" },
      { type: "READY", workerId: 0, generation: 1, frame: dummyFrame },
      { type: "CHUNK_RESP", workerId: 0, generation: 1, frame: dummyFrame },
      { type: "DRAINED", workerId: 0, generation: 1 },
      { type: "ERROR", workerId: 0, generation: 1, code: 251, message: "x" },
      { type: "INIT", workerId: Number.NaN, generation: 1 },
      { type: "INIT", workerId: 0, generation: Number.POSITIVE_INFINITY },
      { type: "INIT", workerId: 0, generation: 1, backend: "invalid" },
      { type: "CHUNK_REQ", epoch: 1n },
      { type: "CHUNK_REQ", epoch: "1", frame: dummyFrame },
      { type: "CHUNK_REQ", epoch: 1n, frame: "not-bytes" },
    ];
    for (const bad of badHostMsgs) {
      assert.throws(
        () => decodeHostToWorker(bad),
        (err) => err instanceof MtBatchError && err.kind === "ProtocolError" && err.details?.verdictCode === VERDICT_INVALID_ITEM,
      );
    }

    const badWorkerMsgs = [
      null,
      undefined,
      false,
      true,
      0,
      "READY",
      [],
      {},
      { type: "BOGUS" },
      { type: "INIT", workerId: 0, generation: 1 },
      { type: "CHUNK_REQ", generation: 1, epoch: 1n, frame: dummyFrame },
      { type: "DRAIN", generation: 1 },
      { type: "SHUTDOWN", generation: 1 },
      { type: "READY", workerId: 0, generation: 1 },
      { type: "CHUNK_RESP", workerId: 0, generation: 1.5, frame: dummyFrame },
      { type: "ERROR", workerId: 0, generation: 1, code: Number.NaN, message: "x" },
      { type: "ERROR", workerId: 0, generation: 1, code: Number.POSITIVE_INFINITY, message: "x" },
      { type: "ERROR", workerId: 0, generation: 1, code: "0", message: "x" },
      { type: "ERROR", workerId: 0, generation: 1, code: {}, message: "x" },
      { type: "ERROR", workerId: 0, generation: 1, code: 251 },
    ];
    for (const bad of badWorkerMsgs) {
      assert.throws(
        () => decodeWorkerToHost(bad),
        (err) => err instanceof MtBatchError && err.kind === "ProtocolError" && err.details?.verdictCode === VERDICT_INVALID_ITEM,
      );
    }

    // Non-finite / Infinity custom verdict codes also fail closed to 251
    for (const badRes of [{}, false, null, undefined, { code: Number.POSITIVE_INFINITY }, { code: Number.NEGATIVE_INFINITY }, { code: Number.NaN }, { code: "0" }]) {
      const norm = normalizeCustomVerdict(0, badRes);
      assert.equal(norm.code, VERDICT_INVALID_ITEM);
    }

    // A rogue browser worker posting malformed `{}` or reverse-direction `CHUNK_REQ` during batch MUST fail closed with ProtocolError (verdictCode=251)!
    const rogueFactory = () => {
      const mock = {
        onmessage: null,
        onerror: null,
        terminated: false,
        kernelPromise: loadMoonBitKernel({ backend: "wasm-gc" }),
        postMessage(msg) {
          queueMicrotask(async () => {
            if (mock.terminated) return;
            const k = await mock.kernelPromise;
            if (msg.type === "INIT") {
              const ready = k.warmupReadyFrame(BigInt(msg.epoch), msg.workerId, 0);
              mock.onmessage?.({
                data: { type: "READY", workerId: msg.workerId, generation: msg.generation, frame: ready.buffer },
              });
            } else if (msg.type === "CHUNK_REQ") {
              // Rogue worker replies with malformed `{}` instead of valid CHUNK_RESP!
              mock.onmessage?.({ data: {} });
            }
          });
        },
        terminate() {
          mock.terminated = true;
        },
      };
      return mock;
    };
    const roguePool = await MtWebPool.open({
      workers: 2,
      chunkSize: 4,
      backend: "wasm-gc",
      runtime: "browser",
      browserWorkerFactory: rogueFactory,
    });
    try {
      await assert.rejects(
        () => roguePool.runBatch(MtOpKind.Sha256, [new Uint8Array([1]), new Uint8Array([2])]),
        (err) => err instanceof MtBatchError && err.kind === "ProtocolError" && err.details?.verdictCode === VERDICT_INVALID_ITEM,
      );
    } finally {
      await roguePool.close();
      assert.equal(roguePool.activeWorkers, 0);
    }

    // Unknown verdict code in CHUNK_RESP frame fails decodeChunkResponseFrame fail-closed
    const { encodeChunkResponseFrame } = await import("../host/sfmt_codec.mjs");
    const badCodeFrame = encodeChunkResponseFrame(1n, MtOpKind.Sha256, 0, [
      { slot: 0, code: 77, payload: new Uint8Array(0) },
    ]);
    assert.throws(
      () => decodeChunkResponseFrame(badCodeFrame),
      (err) => err instanceof MtBatchError && err.kind === "ProtocolError" && err.details?.verdictCode === VERDICT_INVALID_ITEM,
    );
  },
);

console.log(`\nALL ${passed} NODE MULTICORE VERIFICATION TESTS PASSED (0 failures).`);
