// Browser Web Worker (`new Worker(..., { type: "module" })`) persistent VERIFY-ONLY worker entrypoint.
// ZERO Node.js imports, ZERO SharedArrayBuffer / COOP-COEP requirement, ZERO signing/custody secrets!
// Verifies positive+negative KAT tables, binds READY.build_digest to loaded artifact SHA-256,
// and uses transferred ArrayBuffers for CHUNK_REQ/CHUNK_RESP with explicit DRAINED ack on release.

import {
  asUint8Array,
  decodeChunkRequestFrame,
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
  const msg = event.data;
  if (!msg || typeof msg !== "object") return;

  if (msg.type === "INIT") {
    workerId = msg.workerId | 0;
    generation = msg.generation | 0;
    kernel = await loadMoonBitKernel({
      backend: msg.backend ?? "wasm-gc",
      wasmUrl: msg.wasmUrl,
      wasmBytes: msg.wasmBytes ? new Uint8Array(msg.wasmBytes) : null,
      jsModuleUrl: msg.jsModuleUrl,
      verifyModuleUrl: msg.verifyModuleUrl ?? null,
    });
    if (msg.verifyModuleUrl) {
      const userMod = await import(msg.verifyModuleUrl);
      const fn = userMod[msg.verifyExportName ?? "verifyItem"] ?? userMod.default;
      if (typeof fn !== "function") {
        throw new Error(
          `verifyModuleUrl '${msg.verifyModuleUrl}' missing export '${msg.verifyExportName ?? "verifyItem"}'`,
        );
      }
      customVerifyFn = fn;
      if (typeof userMod.warmup === "function") {
        await userMod.warmup();
      }
    }
    const readyBytes = kernel.warmupReadyFrame(BigInt(msg.epoch ?? 0), workerId, 0);
    const readyBuf = toOwnedBuffer(readyBytes);
    self.postMessage(
      { type: "READY", workerId, generation, frame: readyBuf },
      [readyBuf],
    );
    return;
  }

  if (msg.type === "DRAIN" || msg.type === "SHUTDOWN") {
    self.postMessage({
      type: "DRAINED",
      workerId,
      generation: msg.generation ?? generation,
    });
    if (msg.type === "SHUTDOWN" && typeof self.close === "function") {
      self.close();
    }
    return;
  }

  if (msg.type !== "CHUNK_REQ") return;
  if (!kernel) {
    throw new Error("browser worker received CHUNK_REQ before INIT");
  }

  const reqBytes = asUint8Array(msg.frame);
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
      type: "CHUNK_RESP",
      workerId,
      generation,
      epoch: msg.epoch,
      frame: respBuf,
    },
    [respBuf],
  );
};
