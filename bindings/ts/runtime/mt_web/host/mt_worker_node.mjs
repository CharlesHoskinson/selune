// Node.js `node:worker_threads` persistent isolated VERIFY-ONLY worker entrypoint.
// Each thread instantiates its own independent MoonBit `wasm-gc` or `js` kernel once,
// verifies positive+negative KAT public tables, posts a binary SFMT READY frame bound
// to the loaded kernel artifact digest, and processes transferred ArrayBuffer CHUNK_REQ
// frames with ZERO SharedArrayBuffer and ZERO signing keys or custody secrets.

import { parentPort, workerData } from "node:worker_threads";
import {
  HostToWorkerMsgType,
  MtOpKind,
  VERDICT_INVALID_ITEM,
  WorkerToHostMsgType,
  decodeChunkRequestFrame,
  decodeHostToWorker,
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
    const warmupRes = await userMod.warmup();
    if (
      warmupRes === false ||
      (warmupRes !== undefined &&
        warmupRes !== null &&
        typeof warmupRes === "object" &&
        warmupRes.ok !== true)
    ) {
      throw new Error(
        `verifyModuleUrl '${verifyModuleUrl}' warmup failed: ${String(warmupRes?.error ?? warmupRes?.status ?? "WarmupFailed")}`,
      );
    }
    if (typeof userMod.getWarmupStatus === "function") {
      const st = userMod.getWarmupStatus();
      if (!st || st.ok !== true) {
        throw new Error(
          `verifyModuleUrl '${verifyModuleUrl}' getWarmupStatus failed: ${String(st?.error ?? st?.status ?? "WarmupFailed")}`,
        );
      }
    }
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
  let decoded;
  try {
    decoded = decodeHostToWorker(msg);
  } catch (err) {
    parentPort.postMessage({
      type: WorkerToHostMsgType.ERROR,
      workerId,
      generation,
      code: VERDICT_INVALID_ITEM,
      message: String(err?.message ?? "malformed HostToWorker message"),
    });
    return;
  }

  switch (decoded.type) {
    case HostToWorkerMsgType.DRAIN:
    case HostToWorkerMsgType.SHUTDOWN: {
      parentPort.postMessage({
        type: WorkerToHostMsgType.DRAINED,
        workerId,
        generation: decoded.generation ?? generation,
      });
      if (decoded.type === HostToWorkerMsgType.SHUTDOWN) {
        parentPort.close();
        process.exit(0);
      }
      return;
    }
    case HostToWorkerMsgType.INIT: {
      parentPort.postMessage({
        type: WorkerToHostMsgType.ERROR,
        workerId,
        generation,
        code: VERDICT_INVALID_ITEM,
        message: "unexpected INIT on Node worker_threads worker",
      });
      return;
    }
    case HostToWorkerMsgType.CHUNK_REQ: {
      const reqBytes = decoded.frame;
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
          const staleEpoch = decoded.epoch > 0n ? decoded.epoch - 1n : 0n;
          const staleVerdicts = [{ slot: 0, code: 99, payload: new Uint8Array([0xde, 0xad]) }];
          const staleBytes = encodeChunkResponseFrame(
            staleEpoch,
            MtOpKind.Sha256,
            0,
            staleVerdicts,
          );
          const staleBuf = toOwnedBuffer(staleBytes);
          parentPort.postMessage(
            {
              type: WorkerToHostMsgType.CHUNK_RESP,
              workerId,
              generation,
              epoch: staleEpoch,
              frame: staleBuf,
            },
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
          type: WorkerToHostMsgType.CHUNK_RESP,
          workerId,
          generation,
          epoch: decoded.epoch,
          frame: respBuf,
        },
        [respBuf],
      );
      return;
    }
  }
});
