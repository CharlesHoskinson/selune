// Node.js `node:worker_threads` persistent isolated VERIFY-ONLY worker entrypoint.
// Each thread instantiates its own independent MoonBit `wasm-gc` or `js` kernel once,
// verifies positive+negative KAT public tables, posts a binary SFMT READY frame bound
// to the loaded kernel artifact digest, and processes transferred ArrayBuffer CHUNK_REQ
// frames with ZERO SharedArrayBuffer and ZERO signing keys or custody secrets.

import { parentPort, workerData } from "node:worker_threads";
import {
  MtOpKind,
  asUint8Array,
  decodeChunkRequestFrame,
  encodeChunkResponseFrame,
  loadMoonBitKernel,
  normalizeCustomVerdict,
} from "./sfmt_codec.mjs";

if (!parentPort) {
  throw new Error("mt_worker_node.mjs must be launched inside node:worker_threads");
}

const {
  workerId,
  generation,
  backend = "wasm-gc",
  wasmUrl,
  wasmBytes,
  jsModuleUrl,
  verifyModuleUrl = null,
  verifyExportName = "verifyItem",
  epoch = 0n,
  faultHook = null,
} = workerData;

function toOwnedBuffer(u8) {
  if (u8.byteOffset === 0 && u8.byteLength === u8.buffer.byteLength) {
    return u8.buffer;
  }
  return u8.slice().buffer;
}

const kernel = await loadMoonBitKernel({
  backend,
  wasmUrl,
  wasmBytes,
  jsModuleUrl,
  verifyModuleUrl,
});

let customVerifyFn = null;
if (verifyModuleUrl) {
  const userMod = await import(verifyModuleUrl);
  const fn = userMod[verifyExportName] ?? userMod.default;
  if (typeof fn !== "function") {
    throw new Error(
      `verifyModuleUrl '${verifyModuleUrl}' does not export function '${verifyExportName}'`,
    );
  }
  customVerifyFn = fn;
  if (typeof userMod.warmup === "function") {
    await userMod.warmup();
  }
}

let readyBytes = kernel.warmupReadyFrame(BigInt(epoch), workerId, process.pid);
if (faultHook && faultHook.workerId === workerId && faultHook.corruptBuildDigest) {
  readyBytes = readyBytes.slice();
  readyBytes[40] ^= 0x01;
}
if (faultHook && faultHook.workerId === workerId && faultHook.corruptTableDigest) {
  readyBytes = readyBytes.slice();
  readyBytes[72] ^= 0x01;
}

const readyBuf = toOwnedBuffer(readyBytes);
parentPort.postMessage(
  { type: "READY", workerId, generation, frame: readyBuf },
  [readyBuf],
);

let handledChunks = 0;

parentPort.on("message", async (msg) => {
  if (!msg || typeof msg !== "object") return;
  if (msg.type === "DRAIN" || msg.type === "SHUTDOWN") {
    parentPort.postMessage({ type: "DRAINED", workerId, generation: msg.generation ?? generation });
    if (msg.type === "SHUTDOWN") {
      parentPort.close();
      process.exit(0);
    }
    return;
  }
  if (msg.type !== "CHUNK_REQ") return;

  const reqBytes = asUint8Array(msg.frame);
  handledChunks += 1;

  if (
    faultHook &&
    (faultHook.workerId === undefined || faultHook.workerId === workerId) &&
    (faultHook.onChunk === undefined || faultHook.onChunk === handledChunks)
  ) {
    if (faultHook.mode === "exit") {
      process.exit(faultHook.exitCode ?? 1);
    }
    if (faultHook.mode === "throw") {
      const msgText = faultHook.message ?? "synthetic worker fault";
      setImmediate(() => {
        throw new Error(msgText);
      });
      return;
    }
    if (faultHook.mode === "hang") {
      const delayMs = faultHook.delayMs ?? 60_000;
      setTimeout(() => {}, delayMs);
      return;
    }
    if (faultHook.mode === "stale_prefix") {
      const staleEpoch = BigInt(msg.epoch) > 0n ? BigInt(msg.epoch) - 1n : 0n;
      const staleVerdicts = [{ slot: 0, code: 99, payload: new Uint8Array([0xde, 0xad]) }];
      const staleBytes = encodeChunkResponseFrame(
        staleEpoch,
        MtOpKind.Sha256,
        0,
        staleVerdicts,
      );
      const staleBuf = toOwnedBuffer(staleBytes);
      parentPort.postMessage(
        { type: "CHUNK_RESP", workerId, generation, epoch: staleEpoch, frame: staleBuf },
        [staleBuf],
      );
    }
  }

  let respBytes;
  if (customVerifyFn) {
    const req = decodeChunkRequestFrame(reqBytes);
    const verdicts = new Array(req.items.length);
    for (let i = 0; i < req.items.length; i++) {
      const res = await customVerifyFn(req.opKind, req.items[i]);
      verdicts[i] = normalizeCustomVerdict(req.startSlot + i, res);
    }
    respBytes = encodeChunkResponseFrame(req.epoch, req.opKind, req.startSlot, verdicts);
  } else {
    respBytes = kernel.executeChunkFrame(reqBytes);
  }

  const respBuf = toOwnedBuffer(respBytes);
  parentPort.postMessage(
    {
      type: "CHUNK_RESP",
      workerId,
      generation,
      epoch: msg.epoch,
      frame: respBuf,
    },
    [respBuf],
  );
});
