// Universal ESM Multicore Worker Pool (`node:worker_threads` + Browser Web Workers).
// Strictly adheres to SAFE-MULTICORE-SPEC.md:
// - ZERO SharedArrayBuffer / COOP-COEP dependency (transferred ArrayBuffer chunks only)
// - Clean W = 1 direct in-process serial fast path (zero worker IPC tax)
// - Persistent warm workers verified by SFMT READY(worker_id, pid, build_digest, table_digest)
// - Dynamic chunk leasing (chunkSize 1..=256, default 16) + exact slot-coverage validation
// - Explicit quiescence on timeout/cancel/close:
//     * Node: awaits `Promise.all(workers.map(w => w.terminate()))` BEFORE returning
//     * Browser: explicit `DRAINED` ack on normal release; generation retirement on force-terminate
// - Worker crash / uncaught error -> whole-batch typed `WorkerLost` (never fake crypto error)
// - Final slot-order canonical merge executed in MoonBit (`wasm-gc` or `js` kernel)

import {
  DEFAULT_CHUNK_SIZE,
  DEFAULT_DEADLINE_MS,
  MAX_CHUNK_SIZE,
  MAX_WORKERS,
  MIN_CHUNK_SIZE,
  MIN_WORKERS,
  MtBatchError,
  MtMsgType,
  MtOpKind,
  asUint8Array,
  bytesEqual,
  decodeBatchReceipt,
  decodeHeader,
  decodeReadyFrame,
  defaultJsModuleUrl,
  defaultWasmUrl,
  encodeChunkRequestFrame,
  encodeChunkResponseFrame,
  encodeMergeBundle,
  loadMoonBitKernel,
} from "./sfmt_codec.mjs";

export {
  DEFAULT_CHUNK_SIZE,
  DEFAULT_DEADLINE_MS,
  MAX_CHUNK_SIZE,
  MAX_WORKERS,
  MIN_CHUNK_SIZE,
  MIN_WORKERS,
  MtBatchError,
  MtMsgType,
  MtOpKind,
  bytesToHex,
  defaultJsModuleUrl,
  defaultWasmUrl,
  loadMoonBitKernel,
} from "./sfmt_codec.mjs";

function isNodeRuntime() {
  return (
    typeof process === "object" &&
    process !== null &&
    process.versions &&
    typeof process.versions.node === "string"
  );
}

function nowMs() {
  return typeof performance === "object" && typeof performance.now === "function"
    ? performance.now()
    : Date.now();
}

function toOwnedBuffer(u8) {
  if (u8.byteOffset === 0 && u8.byteLength === u8.buffer.byteLength) {
    return u8.buffer;
  }
  return u8.slice().buffer;
}

function validateConfig(raw = {}) {
  const workers = raw.workers ?? 1;
  const chunkSize = raw.chunkSize ?? DEFAULT_CHUNK_SIZE;
  const deadlineMs = raw.deadlineMs === 0 || raw.deadlineMs === undefined
    ? DEFAULT_DEADLINE_MS
    : raw.deadlineMs;
  const backend = raw.backend ?? "wasm-gc";
  const runtime = raw.runtime ?? (isNodeRuntime() ? "node" : "browser");

  if (!Number.isInteger(workers) || workers < MIN_WORKERS || workers > MAX_WORKERS) {
    throw new MtBatchError("InvalidConfig", `workers must be in [1, 32], got ${workers}`);
  }
  if (!Number.isInteger(chunkSize) || chunkSize < MIN_CHUNK_SIZE || chunkSize > MAX_CHUNK_SIZE) {
    throw new MtBatchError("InvalidConfig", `chunkSize must be in [1, 256], got ${chunkSize}`);
  }
  if (!Number.isFinite(deadlineMs) || deadlineMs < 1) {
    throw new MtBatchError("InvalidConfig", `deadlineMs must be positive, got ${deadlineMs}`);
  }
  if (backend !== "wasm-gc" && backend !== "js") {
    throw new MtBatchError("InvalidConfig", `backend must be "wasm-gc" or "js", got ${backend}`);
  }
  if (runtime !== "node" && runtime !== "browser") {
    throw new MtBatchError("InvalidConfig", `runtime must be "node" or "browser", got ${runtime}`);
  }
  if (workers > 1 && typeof raw.verifyFn === "function" && !raw.verifyModuleUrl) {
    throw new MtBatchError(
      "InvalidConfig",
      "multi-worker custom verification requires verifyModuleUrl (inline verifyFn is only valid for W=1)",
    );
  }

  return {
    workers,
    chunkSize,
    deadlineMs,
    backend,
    runtime,
    wasmUrl: raw.wasmUrl ?? defaultWasmUrl(),
    wasmBytes: raw.wasmBytes ? asUint8Array(raw.wasmBytes) : null,
    jsModuleUrl: raw.jsModuleUrl ?? defaultJsModuleUrl(),
    verifyModuleUrl: raw.verifyModuleUrl ?? null,
    verifyExportName: raw.verifyExportName ?? "verifyItem",
    verifyFn: raw.verifyFn ?? null,
    handshakeTimeoutMs: raw.handshakeTimeoutMs ?? 15_000,
    drainTimeoutMs: raw.drainTimeoutMs ?? 2_000,
    browserWorkerFactory: raw.browserWorkerFactory ?? null,
    nodeWorkerFactory: raw.nodeWorkerFactory ?? null,
    faultHook: raw.faultHook ?? null,
  };
}

/**
 * Direct in-process serial reference execution (`W = 1`, zero worker IPC tax).
 */
export async function runBatchSerial(opKind, items, options = {}) {
  const cfg = validateConfig({ ...options, workers: 1 });
  const kernel =
    options.kernel ??
    (await loadMoonBitKernel({
      backend: cfg.backend,
      wasmUrl: cfg.wasmUrl,
      wasmBytes: cfg.wasmBytes,
      jsModuleUrl: cfg.jsModuleUrl,
    }));
  let customFn = cfg.verifyFn;
  if (!customFn && cfg.verifyModuleUrl) {
    const userMod = await import(cfg.verifyModuleUrl);
    customFn = userMod[cfg.verifyExportName] ?? userMod.default;
    if (typeof customFn !== "function") {
      throw new MtBatchError(
        "InvalidConfig",
        `verifyModuleUrl '${cfg.verifyModuleUrl}' missing '${cfg.verifyExportName}'`,
      );
    }
    if (typeof userMod.warmup === "function") {
      await userMod.warmup();
    }
  }
  const epoch = BigInt(options.epoch ?? 1);
  const n = items.length;
  const u8Items = new Array(n);
  for (let i = 0; i < n; i++) {
    u8Items[i] = asUint8Array(items[i]);
  }
  const chunkSize = n === 0 ? 1 : Math.min(cfg.chunkSize, n);
  const frames = [];
  for (let start = 0; start < n; start += chunkSize) {
    const end = Math.min(start + chunkSize, n);
    const slice = u8Items.slice(start, end);
    if (customFn) {
      const verdicts = new Array(slice.length);
      for (let i = 0; i < slice.length; i++) {
        const res = await customFn(opKind, slice[i]);
        verdicts[i] = {
          slot: start + i,
          code: res.code | 0,
          payload: asUint8Array(res.payload ?? new Uint8Array(0)),
        };
      }
      frames.push(encodeChunkResponseFrame(epoch, opKind, start, verdicts));
    } else if (opKind === MtOpKind.Sha256) {
      const verdicts = new Array(slice.length);
      for (let i = 0; i < slice.length; i++) {
        verdicts[i] = {
          slot: start + i,
          code: 0,
          payload: kernel.sha256Item(slice[i]),
        };
      }
      frames.push(encodeChunkResponseFrame(epoch, opKind, start, verdicts));
    } else {
      const reqFrame = encodeChunkRequestFrame(epoch, opKind, start, slice);
      frames.push(kernel.executeChunkFrame(reqFrame));
    }
  }
  const bundle = encodeMergeBundle(epoch, opKind, n, 1, chunkSize, frames);
  const rawReceipt = kernel.mergeResponseBundle(bundle);
  return decodeBatchReceipt(rawReceipt);
}

export class MtWebPool {
  #cfg;
  #kernel;
  #expectedBuildDigest;
  #expectedTableDigest;
  #workers = [];
  #generation = 0;
  #epoch = 0n;
  #closed = false;
  #inFlightBatch = null;
  #terminatePromise = null;
  #closePromise = null;
  #customSerialFn = null;
  #stats = {
    batchesCompleted: 0,
    staleRepliesIgnored: 0,
    generationsRetired: 0,
    drainedAcksReceived: 0,
  };

  constructor(cfg, kernel, customSerialFn = null) {
    this.#cfg = cfg;
    this.#kernel = kernel;
    this.#expectedBuildDigest = kernel.buildDigest();
    this.#expectedTableDigest = kernel.tableDigest();
    this.#customSerialFn = customSerialFn;
  }

  static async open(rawConfig = {}) {
    const cfg = validateConfig(rawConfig);
    const kernel = await loadMoonBitKernel({
      backend: cfg.backend,
      wasmUrl: cfg.wasmUrl,
      wasmBytes: cfg.wasmBytes,
      jsModuleUrl: cfg.jsModuleUrl,
    });
    let customSerialFn = cfg.verifyFn;
    if (cfg.workers === 1 && !customSerialFn && cfg.verifyModuleUrl) {
      const userMod = await import(cfg.verifyModuleUrl);
      customSerialFn = userMod[cfg.verifyExportName] ?? userMod.default;
      if (typeof customSerialFn !== "function") {
        throw new MtBatchError(
          "InvalidConfig",
          `verifyModuleUrl '${cfg.verifyModuleUrl}' missing '${cfg.verifyExportName}'`,
        );
      }
      if (typeof userMod.warmup === "function") {
        await userMod.warmup();
      }
    }
    const pool = new MtWebPool(cfg, kernel, customSerialFn);
    if (cfg.workers > 1) {
      await pool.#spawnGeneration();
    }
    return pool;
  }

  get workers() {
    return this.#cfg.workers;
  }

  get activeWorkers() {
    let live = 0;
    for (let i = 0; i < this.#workers.length; i++) {
      if (!this.#workers[i].terminated) live += 1;
    }
    return live;
  }

  get generation() {
    return this.#generation;
  }

  get backend() {
    return this.#cfg.backend;
  }

  get runtime() {
    return this.#cfg.runtime;
  }

  get closed() {
    return this.#closed;
  }

  get stats() {
    return { ...this.#stats };
  }

  async #spawnGeneration() {
    this.#generation += 1;
    const gen = this.#generation;
    const handles = [];

    try {
      if (this.#cfg.runtime === "node") {
        const { Worker } = await import("node:worker_threads");
        const workerUrl = new URL("./mt_worker_node.mjs", import.meta.url);
        for (let i = 0; i < this.#cfg.workers; i++) {
          const workerOpts = {
            workerData: {
              workerId: i,
              generation: gen,
              backend: this.#cfg.backend,
              wasmUrl: this.#cfg.wasmUrl,
              wasmBytes: this.#cfg.wasmBytes,
              jsModuleUrl: this.#cfg.jsModuleUrl,
              verifyModuleUrl: this.#cfg.verifyModuleUrl,
              verifyExportName: this.#cfg.verifyExportName,
              epoch: this.#epoch,
              faultHook: this.#cfg.faultHook,
            },
          };
          const w = this.#cfg.nodeWorkerFactory
            ? this.#cfg.nodeWorkerFactory(Worker, workerUrl, workerOpts, i, gen)
            : new Worker(workerUrl, workerOpts);
          handles.push(this.#wrapNodeWorker(w, i, gen));
        }
      } else {
        const workerUrl = new URL("./mt_worker_browser.mjs", import.meta.url);
        for (let i = 0; i < this.#cfg.workers; i++) {
          const w = this.#cfg.browserWorkerFactory
            ? this.#cfg.browserWorkerFactory(workerUrl, i, gen)
            : new Worker(workerUrl, { type: "module" });
          const handle = this.#wrapBrowserWorker(w, i, gen);
          handles.push(handle);
          const initMsg = {
            type: "INIT",
            workerId: i,
            generation: gen,
            backend: this.#cfg.backend,
            wasmUrl: this.#cfg.wasmUrl,
            wasmBytes: this.#cfg.wasmBytes ? this.#cfg.wasmBytes.slice().buffer : null,
            jsModuleUrl: this.#cfg.jsModuleUrl,
            verifyModuleUrl: this.#cfg.verifyModuleUrl,
            verifyExportName: this.#cfg.verifyExportName,
            epoch: this.#epoch,
          };
          if (initMsg.wasmBytes) {
            handle.postMessage(initMsg, [initMsg.wasmBytes]);
          } else {
            handle.postMessage(initMsg);
          }
        }
      }

      // Wait for ALL workers to complete READY handshake & verify (buildDigest, tableDigest).
      await Promise.all(
        handles.map((h) => this.#awaitReadyHandshake(h, this.#cfg.handshakeTimeoutMs)),
      );
      this.#workers = handles;
    } catch (err) {
      await this.#forceTerminateHandles(handles);
      throw err;
    }
  }

  #wrapNodeWorker(worker, workerId, generation) {
    const handle = {
      workerId,
      generation,
      kind: "node",
      raw: worker,
      ready: false,
      busy: false,
      lease: null,
      terminating: false,
      terminated: false,
      terminatePromise: null,
      onMessage: null,
      onFault: null,
      onDrained: null,
      postMessage(msg, transferList) {
        if (transferList && transferList.length > 0) {
          worker.postMessage(msg, transferList);
        } else {
          worker.postMessage(msg);
        }
      },
      terminate() {
        if (handle.terminatePromise) {
          return handle.terminatePromise;
        }
        handle.terminating = true;
        handle.terminatePromise = (async () => {
          try {
            await worker.terminate();
          } catch {
            // Already exited
          } finally {
            handle.terminated = true;
          }
        })();
        return handle.terminatePromise;
      },
    };
    worker.on("message", (msg) => {
      if (handle.generation !== this.#generation) return;
      if (msg && msg.type === "DRAINED") {
        this.#stats.drainedAcksReceived += 1;
        if (handle.onDrained) handle.onDrained(msg);
        return;
      }
      if (handle.onMessage) handle.onMessage(msg);
    });
    worker.on("error", (err) => {
      if (handle.generation !== this.#generation || handle.terminating || handle.terminated) return;
      if (handle.onFault) handle.onFault(err);
    });
    worker.on("exit", (code) => {
      if (handle.terminating || handle.terminated) {
        handle.terminated = true;
        return;
      }
      handle.terminated = true;
      if (handle.generation !== this.#generation) return;
      if (handle.onFault) {
        handle.onFault(new Error(`worker ${workerId} exited unexpectedly with code ${code}`));
      }
    });
    return handle;
  }

  #wrapBrowserWorker(worker, workerId, generation) {
    const handle = {
      workerId,
      generation,
      kind: "browser",
      raw: worker,
      ready: false,
      busy: false,
      lease: null,
      terminating: false,
      terminated: false,
      terminatePromise: null,
      onMessage: null,
      onFault: null,
      onDrained: null,
      postMessage(msg, transferList) {
        if (transferList && transferList.length > 0) {
          worker.postMessage(msg, transferList);
        } else {
          worker.postMessage(msg);
        }
      },
      terminate() {
        if (handle.terminatePromise) {
          return handle.terminatePromise;
        }
        handle.terminating = true;
        handle.terminatePromise = (async () => {
          try {
            await worker.terminate();
          } catch {
            // Already terminated
          } finally {
            handle.terminated = true;
          }
        })();
        return handle.terminatePromise;
      },
    };
    worker.onmessage = (event) => {
      if (handle.generation !== this.#generation) return;
      const msg = event && typeof event === "object" && "data" in event ? event.data : event;
      if (msg && msg.type === "DRAINED") {
        this.#stats.drainedAcksReceived += 1;
        if (handle.onDrained) handle.onDrained(msg);
        return;
      }
      if (handle.onMessage) handle.onMessage(msg);
    };
    worker.onerror = (err) => {
      if (handle.generation !== this.#generation || handle.terminating || handle.terminated) return;
      if (handle.onFault) handle.onFault(err);
    };
    return handle;
  }

  #awaitReadyHandshake(handle, timeoutMs) {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        handle.onMessage = null;
        handle.onFault = null;
        reject(
          new MtBatchError(
            "SpawnFailed",
            `worker ${handle.workerId} READY handshake timed out after ${timeoutMs}ms`,
          ),
        );
      }, timeoutMs);

      handle.onFault = (err) => {
        clearTimeout(timer);
        handle.onMessage = null;
        handle.onFault = null;
        reject(
          new MtBatchError(
            "SpawnFailed",
            `worker ${handle.workerId} failed during startup: ${err?.message ?? String(err)}`,
          ),
        );
      };

      handle.onMessage = (msg) => {
        if (!msg || msg.type !== "READY") return;
        clearTimeout(timer);
        handle.onMessage = null;
        handle.onFault = null;
        try {
          const hs = decodeReadyFrame(msg.frame);
          if (hs.workerId !== handle.workerId) {
            throw new MtBatchError(
              "HandshakeMismatch",
              `worker_id mismatch: expected ${handle.workerId}, got ${hs.workerId}`,
            );
          }
          if (!bytesEqual(hs.buildDigest, this.#expectedBuildDigest)) {
            throw new MtBatchError(
              "HandshakeMismatch",
              `worker ${handle.workerId} build_digest mismatch`,
            );
          }
          if (!bytesEqual(hs.tableDigest, this.#expectedTableDigest)) {
            throw new MtBatchError(
              "HandshakeMismatch",
              `worker ${handle.workerId} table_digest mismatch`,
            );
          }
          handle.ready = true;
          resolve(hs);
        } catch (err) {
          reject(err);
        }
      };
    });
  }

  async #forceTerminateHandles(handles) {
    // Retire generation immediately so any late events from old handles are unconditionally dropped.
    this.#generation += 1;
    this.#stats.generationsRetired += 1;
    for (const h of handles) {
      h.onMessage = null;
      h.onFault = null;
      h.onDrained = null;
      h.busy = false;
      h.lease = null;
    }
    await Promise.allSettled(handles.map((h) => h.terminate()));
  }

  /**
   * Shared per-generation quiescence barrier: every concurrent `close()`, `cancel()`,
   * timeout, or worker-fault caller awaits the EXACT SAME termination promise until all
   * workers have confirmed exit via `Promise.allSettled(...)`, and `#workers` is cleared
   * ONLY AFTER termination completes.
   */
  async #terminateActivePoolQuiescent({ drainFirst = false } = {}) {
    if (this.#terminatePromise) {
      return await this.#terminatePromise;
    }
    const handles = this.#workers;
    if (handles.length === 0) {
      return;
    }
    const runTermination = (async () => {
      try {
        if (drainFirst) {
          const gen = this.#generation;
          const drainTimeoutMs = this.#cfg.drainTimeoutMs;
          const drainPromises = handles.map(
            (h) =>
              new Promise((resolve) => {
                const timer = setTimeout(() => {
                  h.onDrained = null;
                  resolve(false);
                }, drainTimeoutMs);
                h.onDrained = () => {
                  clearTimeout(timer);
                  h.onDrained = null;
                  resolve(true);
                };
                try {
                  h.postMessage({ type: "DRAIN", generation: gen });
                } catch {
                  clearTimeout(timer);
                  h.onDrained = null;
                  resolve(false);
                }
              }),
          );
          await Promise.allSettled(drainPromises);
        }
        await this.#forceTerminateHandles(handles);
      } finally {
        if (this.#workers === handles) {
          this.#workers = [];
        }
        if (this.#terminatePromise === runTermination) {
          this.#terminatePromise = null;
        }
      }
    })();
    this.#terminatePromise = runTermination;
    return await runTermination;
  }

  /**
   * Request cancellation of an active batch and return a promise that resolves ONLY
   * AFTER confirmed worker quiescence (`activeWorkers === 0`).
   */
  async cancelActiveBatch() {
    if (this.#inFlightBatch && typeof this.#inFlightBatch.cancel === "function") {
      await this.#inFlightBatch.cancel();
    }
    if (this.#terminatePromise) {
      await this.#terminatePromise;
    }
  }

  async runBatch(opKind, items, options = {}) {
    if (this.#closed) {
      throw new MtBatchError("InvalidConfig", "pool is closed");
    }
    if (this.#inFlightBatch) {
      throw new MtBatchError("InvalidConfig", "another batch is already active on this pool");
    }
    const effectiveChunkSize = options.chunkSize ?? this.#cfg.chunkSize;
    if (
      !Number.isInteger(effectiveChunkSize) ||
      effectiveChunkSize < MIN_CHUNK_SIZE ||
      effectiveChunkSize > MAX_CHUNK_SIZE
    ) {
      throw new MtBatchError("InvalidConfig", `chunkSize must be in [1, 256], got ${effectiveChunkSize}`);
    }
    const effectiveDeadlineMs =
      options.deadlineMs === 0 || options.deadlineMs === undefined
        ? this.#cfg.deadlineMs
        : options.deadlineMs;
    if (!Number.isFinite(effectiveDeadlineMs) || effectiveDeadlineMs < 1) {
      throw new MtBatchError("InvalidConfig", `deadlineMs must be positive, got ${effectiveDeadlineMs}`);
    }

    const n = items.length;
    const u8Items = new Array(n);
    for (let i = 0; i < n; i++) {
      u8Items[i] = asUint8Array(items[i]);
    }

    // W = 1 direct in-process serial fast path (ZERO worker IPC tax!)
    if (this.#cfg.workers === 1 || n === 0) {
      this.#epoch += 1n;
      const receipt = await runBatchSerial(opKind, u8Items, {
        ...this.#cfg,
        chunkSize: effectiveChunkSize,
        epoch: this.#epoch,
        kernel: this.#kernel,
        verifyFn: this.#customSerialFn,
      });
      this.#stats.batchesCompleted += 1;
      return receipt;
    }

    // If a prior generation is still terminating, wait for full quiescence before respawning.
    if (this.#terminatePromise) {
      await this.#terminatePromise;
    }

    // If a prior fault/timeout retired the worker generation, respawn a fresh clean generation
    // unless caller explicitly disabled autoRespawn.
    if (this.#workers.length === 0) {
      if (this.#closed) {
        throw new MtBatchError("InvalidConfig", "pool is closed");
      }
      if (options.autoRespawn === false) {
        throw new MtBatchError("SpawnFailed", "worker generation was retired and autoRespawn=false");
      }
      await this.#spawnGeneration();
    }

    const batchEpoch = ++this.#epoch;
    const batchGen = this.#generation;
    const startTime = nowMs();
    const workers = this.#workers;
    const responseFrames = [];
    let nextSlot = 0;
    let completedSlots = 0;
    let settled = false;
    let failPromise = null;
    let deadlineTimer = null;

    const signal = options.signal ?? null;

    return await new Promise((resolve, reject) => {
      const cleanupTimers = ({ keepInFlight = false } = {}) => {
        if (deadlineTimer !== null) {
          clearTimeout(deadlineTimer);
          deadlineTimer = null;
        }
        if (signal && onAbort) {
          signal.removeEventListener("abort", onAbort);
        }
        for (const h of workers) {
          h.onMessage = null;
          h.onFault = null;
          h.busy = false;
          h.lease = null;
        }
        if (!keepInFlight) {
          this.#inFlightBatch = null;
        }
      };

      const failQuiescent = (err) => {
        if (failPromise) return failPromise;
        if (settled) return Promise.resolve();
        settled = true;
        // Revoke epoch immediately before terminating workers.
        this.#epoch += 1n;
        cleanupTimers({ keepInFlight: true });
        failPromise = (async () => {
          try {
            await this.#terminateActivePoolQuiescent({ drainFirst: false });
          } finally {
            this.#inFlightBatch = null;
          }
          reject(err);
        })();
        return failPromise;
      };

      const onAbort = () =>
        failQuiescent(new MtBatchError("Cancelled", "batch cancelled by caller"));

      this.#inFlightBatch = { cancel: onAbort };

      if (signal) {
        if (signal.aborted) {
          onAbort();
          return;
        }
        signal.addEventListener("abort", onAbort, { once: true });
      }

      deadlineTimer = setTimeout(() => {
        const elapsedMs = Math.max(1, Math.round(nowMs() - startTime));
        void failQuiescent(
          new MtBatchError(
            "DeadlineExceeded",
            `batch exceeded deadline of ${effectiveDeadlineMs}ms (elapsed ${elapsedMs}ms)`,
            { elapsedMs },
          ),
        );
      }, effectiveDeadlineMs);

      const dispatchNext = (handle) => {
        if (settled || nextSlot >= n) return;
        const startSlot = nextSlot;
        const endSlot = Math.min(startSlot + effectiveChunkSize, n);
        const itemCount = endSlot - startSlot;
        nextSlot = endSlot;

        const slice = u8Items.slice(startSlot, endSlot);
        let reqBytes;
        try {
          reqBytes = encodeChunkRequestFrame(batchEpoch, opKind, startSlot, slice);
        } catch (err) {
          void failQuiescent(err);
          return;
        }

        handle.busy = true;
        handle.lease = { startSlot, itemCount, epoch: batchEpoch };
        const reqBuf = toOwnedBuffer(reqBytes);
        handle.postMessage(
          {
            type: "CHUNK_REQ",
            generation: batchGen,
            epoch: batchEpoch,
            frame: reqBuf,
          },
          [reqBuf],
        );
      };

      for (const handle of workers) {
        handle.onFault = (err) => {
          const lease = handle.lease;
          void failQuiescent(
            new MtBatchError(
              "WorkerLost",
              `worker ${handle.workerId} failed mid-batch: ${err?.message ?? String(err)}`,
              {
                workerId: handle.workerId,
                startSlot: lease ? lease.startSlot : 0,
                itemCount: lease ? lease.itemCount : 0,
              },
            ),
          );
        };

        handle.onMessage = (msg) => {
          if (settled) return;
          if (!msg || msg.type !== "CHUNK_RESP") return;
          if (msg.generation !== batchGen) {
            this.#stats.staleRepliesIgnored += 1;
            return;
          }

          let respBytes;
          let hdr;
          try {
            respBytes = asUint8Array(msg.frame);
            hdr = decodeHeader(respBytes);
          } catch (err) {
            void failQuiescent(
              err instanceof MtBatchError
                ? err
                : new MtBatchError("ProtocolError", String(err?.message ?? err)),
            );
            return;
          }

          // Stale-epoch reply safely discarded without touching lease or batch state!
          if (hdr.epoch < batchEpoch) {
            this.#stats.staleRepliesIgnored += 1;
            return;
          }
          if (hdr.epoch > batchEpoch) {
            void failQuiescent(
              new MtBatchError("ProtocolError", `unexpected future epoch ${hdr.epoch} > ${batchEpoch}`),
            );
            return;
          }
          if (hdr.msgType !== MtMsgType.ChunkResp) {
            void failQuiescent(
              new MtBatchError("ProtocolError", `unexpected msgType ${hdr.msgType} in worker reply`),
            );
            return;
          }

          const lease = handle.lease;
          if (
            !lease ||
            hdr.startSlot !== lease.startSlot ||
            hdr.itemCount !== lease.itemCount ||
            hdr.opKind !== opKind
          ) {
            void failQuiescent(
              new MtBatchError(
                "ProtocolError",
                `worker ${handle.workerId} replied with mismatched slot lease`,
              ),
            );
            return;
          }

          handle.busy = false;
          handle.lease = null;
          responseFrames.push(respBytes);
          completedSlots += hdr.itemCount;

          if (completedSlots === n) {
            settled = true;
            cleanupTimers();
            try {
              const bundle = encodeMergeBundle(
                batchEpoch,
                opKind,
                n,
                workers.length,
                effectiveChunkSize,
                responseFrames,
              );
              const rawReceipt = this.#kernel.mergeResponseBundle(bundle);
              const receipt = decodeBatchReceipt(rawReceipt);
              this.#stats.batchesCompleted += 1;
              resolve(receipt);
            } catch (err) {
              reject(err);
            }
            return;
          }

          dispatchNext(handle);
        };
      }

      // Kick off initial dynamic chunk leases across all ready workers.
      for (const handle of workers) {
        if (nextSlot < n && !settled) {
          dispatchNext(handle);
        }
      }
    });
  }

  /**
   * Graceful shutdown with shared quiescence barrier (`#closePromise`):
   * - Concurrent `close()` and `cancel()` callers share the exact same termination promise.
   * - If a batch is in flight, awaits its cancellation & forced worker termination first.
   * - Otherwise drains idle workers (`DRAIN` -> `DRAINED`) then awaits `Promise.allSettled(terminate)`.
   * - Never clears `#workers` or resolves until every worker has confirmed exit.
   */
  close() {
    if (this.#closePromise) {
      return this.#closePromise;
    }
    this.#closed = true;
    this.#closePromise = (async () => {
      const hadInFlight = Boolean(this.#inFlightBatch);
      if (this.#inFlightBatch && typeof this.#inFlightBatch.cancel === "function") {
        await this.#inFlightBatch.cancel();
      }
      await this.#terminateActivePoolQuiescent({ drainFirst: !hadInFlight });
    })();
    return this.#closePromise;
  }
}
