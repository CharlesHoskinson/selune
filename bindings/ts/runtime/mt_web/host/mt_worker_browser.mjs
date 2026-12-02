// Browser Web Worker (`new Worker(..., { type: "module" })`) persistent VERIFY-ONLY worker entrypoint.
// ZERO Node.js imports, ZERO SharedArrayBuffer / COOP-COEP requirement, ZERO signing/custody secrets!
// Verifies positive+negative KAT tables, binds READY.build_digest to loaded artifact SHA-256,
// and uses transferred ArrayBuffers for CHUNK_REQ/CHUNK_RESP with explicit DRAINED ack on release.

import {
  HostToWorkerMsgType,
  VERDICT_INVALID_ITEM,
  WorkerToHostMsgType,
  decodeChunkRequestFrame,
  decodeHostToWorker,
  encodeChunkResponseFrame,
  loadMoonBitKernel,
  normalizeCustomVerdict,
} from "./sfmt_codec.mjs";

let workerId = 0;
let generation = 0;
let kernel = null;
let customVerifyFn = null;

function toOwnedBuffer(u8) {
  if (u8.byteOffset === 0 && u8.byteLength === u8.buffer.byteLength) {
    return u8.buffer;
  }
  return u8.slice().buffer;
}

self.onmessage = async (event) => {
  const rawMsg = event && typeof event === "object" && "data" in event ? event.data : event;
  let decoded;
  try {
    decoded = decodeHostToWorker(rawMsg);
  } catch (err) {
    self.postMessage({
      type: WorkerToHostMsgType.ERROR,
      workerId,
      generation,
      code: VERDICT_INVALID_ITEM,
      message: String(err?.message ?? "malformed HostToWorker message"),
    });
    return;
  }

  switch (decoded.type) {
    case HostToWorkerMsgType.INIT: {
      workerId = decoded.workerId;
      generation = decoded.generation;
      try {
        kernel = await loadMoonBitKernel({
          backend: decoded.backend,
          wasmUrl: decoded.wasmUrl,
          wasmBytes: decoded.wasmBytes,
          jsModuleUrl: decoded.jsModuleUrl,
          verifyModuleUrl: decoded.verifyModuleUrl,
        });
        if (decoded.verifyModuleUrl) {
          const userMod = await import(decoded.verifyModuleUrl);
          const fn = userMod[decoded.verifyExportName] ?? userMod.default;
          if (typeof fn !== "function") {
            throw new Error(
              `verifyModuleUrl '${decoded.verifyModuleUrl}' missing export '${decoded.verifyExportName}'`,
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
                `verifyModuleUrl '${decoded.verifyModuleUrl}' warmup failed: ${String(warmupRes?.error ?? warmupRes?.status ?? "WarmupFailed")}`,
              );
            }
            if (typeof userMod.getWarmupStatus === "function") {
              const st = userMod.getWarmupStatus();
              if (!st || st.ok !== true) {
                throw new Error(
                  `verifyModuleUrl '${decoded.verifyModuleUrl}' getWarmupStatus failed: ${String(st?.error ?? st?.status ?? "WarmupFailed")}`,
                );
              }
            }
          }
        }
        const readyBytes = kernel.warmupReadyFrame(decoded.epoch, workerId, 0);
        const readyBuf = toOwnedBuffer(readyBytes);
        self.postMessage(
          { type: WorkerToHostMsgType.READY, workerId, generation, frame: readyBuf },
          [readyBuf],
        );
      } catch (err) {
        kernel = null;
        customVerifyFn = null;
        self.postMessage({
          type: WorkerToHostMsgType.ERROR,
          workerId,
          generation,
          code: VERDICT_INVALID_ITEM,
          message: String(err?.message ?? "browser worker INIT/warmup failed"),
        });
      }
      return;
    }

    case HostToWorkerMsgType.DRAIN:
    case HostToWorkerMsgType.SHUTDOWN: {
      self.postMessage({
        type: WorkerToHostMsgType.DRAINED,
        workerId,
        generation: decoded.generation ?? generation,
      });
      if (decoded.type === HostToWorkerMsgType.SHUTDOWN && typeof self.close === "function") {
        self.close();
      }
      return;
    }

    case HostToWorkerMsgType.CHUNK_REQ: {
      if (!kernel) {
        self.postMessage({
          type: WorkerToHostMsgType.ERROR,
          workerId,
          generation,
          code: VERDICT_INVALID_ITEM,
          message: "browser worker received CHUNK_REQ before INIT",
        });
        return;
      }

      const reqBytes = decoded.frame;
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
      self.postMessage(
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
};
