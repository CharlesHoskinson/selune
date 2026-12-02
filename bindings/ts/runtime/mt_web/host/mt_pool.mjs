// Universal ESM Multicore Worker Pool (`node:worker_threads` + Browser Web Workers).
// Strictly adheres to SAFE-MULTICORE-SPEC.md:
// - STRICTLY VERIFY-ONLY workers: zero signing keys, custody secrets, or secret handles
//   are ever exposed on the Web/JS multicore surface (trust anchor is the operator-pinned
//   Wasm/JS kernel bundle plus optional `expectedBuildDigest` / `expectedArtifactDigest` pins).
// - ZERO SharedArrayBuffer / COOP-COEP dependency (transferred ArrayBuffer chunks only)
// - Clean W = 1 direct in-process serial fast path (zero worker IPC tax)
// - Persistent warm workers verified by fail-closed SFMT READY(worker_id, pid, build_digest, table_digest)
// - Dynamic chunk leasing (chunkSize 1..=256, default 16) + exact slot-coverage validation
// - Explicit quiescence on timeout/cancel/close:
//     * Node: awaits `Promise.all(workers.map(w => w.terminate()))` BEFORE returning
//     * Browser: explicit `DRAINED` ack on normal release; generation retirement on force-terminate
// - Worker crash / uncaught error -> whole-batch typed `WorkerLost` (never fake crypto error)
// - Final slot-order canonical merge executed in MoonBit (`wasm-gc` or `js` kernel)

import {
  DEFAULT_CHUNK_SIZE,
  DEFAULT_DEADLINE_MS,
  HostToWorkerMsgType,
  MAX_CHUNK_SIZE,
  MAX_WORKERS,
  MIN_CHUNK_SIZE,
  MIN_WORKERS,
  MtBatchError,
  MtMsgType,
  MtOpKind,
  VERDICT_INVALID_ITEM,
  WorkerToHostMsgType,
  asUint8Array,
  bytesEqual,
  decodeBatchReceipt,
  decodeChunkResponseFrame,
  decodeHeader,
  decodeReadyFrame,
  decodeWorkerToHost,
  defaultJsModuleUrl,
  defaultWasmUrl,
  encodeChunkRequestFrame,
  encodeChunkResponseFrame,
  encodeMergeBundle,
  isAllZero32,
  loadMoonBitKernel,
  loadWasmBytes,
  normalizeCustomVerdict,
  parseExpectedDigest32,
} from "./sfmt_codec.mjs";

export {
  DEFAULT_CHUNK_SIZE,
  DEFAULT_DEADLINE_MS,
  HostToWorkerMsgType,
  MAX_CHUNK_SIZE,
  MAX_WORKERS,
  MIN_CHUNK_SIZE,
  MIN_WORKERS,
  MtBatchError,
  MtMsgType,
  MtOpKind,
  VALID_VERDICT_CODES,
  VERDICT_INVALID_ITEM,
  VERDICT_INVALID_SIG,
  VERDICT_MALFORMED_CRYPTO,
  VERDICT_NOT_LINKED_YET,
  VERDICT_OK,
  WorkerToHostMsgType,
  bytesToHex,
  computeModuleGraphDigest,
  decodeChunkResponseFrame,
  decodeHostToWorker,
  decodeWorkerToHost,
  defaultJsModuleUrl,
  defaultWasmUrl,
  loadMoonBitKernel,
  normalizeCustomVerdict,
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

  const expectedBuildDigest = parseExpectedDigest32(
    raw.expectedBuildDigest,
    "expectedBuildDigest",
  );
  const expectedTableDigest = parseExpectedDigest32(
    raw.expectedTableDigest,
    "expectedTableDigest",
  );
  const expectedArtifactDigest = parseExpectedDigest32(
    raw.expectedArtifactDigest,
    "expectedArtifactDigest",
  );
  const expectedVerifierDigest = parseExpectedDigest32(
    raw.expectedVerifierDigest,
    "expectedVerifierDigest",
  );

  return {
    workers,
    chunkSize,
    deadlineMs,
    backend,
    runtime,
    wasmUrl: raw.wasmUrl ?? defaultWasmUrl(),
    wasmBytes: raw.wasmBytes ? asUint8Array(raw.wasmBytes) : null,
    jsModuleUrl: raw.jsModuleUrl ?? defaultJsModuleUrl(),
    expectedBuildDigest,
    expectedTableDigest,
    expectedArtifactDigest,
    expectedVerifierDigest,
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

function assertKernelDigests(kernel, cfg) {
  const hostBuildDigest = kernel.buildDigest();
  const hostTableDigest = kernel.tableDigest();
  if (isAllZero32(hostBuildDigest)) {
    throw new MtBatchError("HandshakeMismatch", "host kernel build_digest is missing or all-zero");
  }
  if (isAllZero32(hostTableDigest)) {
    throw new MtBatchError("HandshakeMismatch", "host kernel table_digest is missing or all-zero");
  }
  if (cfg.expectedArtifactDigest) {
    const art = typeof kernel.artifactDigest === "function" ? kernel.artifactDigest() : null;
    if (!art || isAllZero32(art) || !bytesEqual(art, cfg.expectedArtifactDigest)) {
      throw new MtBatchError(
        "HandshakeMismatch",
        "kernel artifact_digest mismatch against expectedArtifactDigest",
      );
    }
  }
  if (cfg.expectedVerifierDigest) {
    const vd = typeof kernel.verifierDigest === "function" ? kernel.verifierDigest() : null;
    if (!vd || isAllZero32(vd) || !bytesEqual(vd, cfg.expectedVerifierDigest)) {
      throw new MtBatchError(
        "HandshakeMismatch",
        "verifier module digest mismatch against expectedVerifierDigest",
      );
    }
  }
  if (cfg.expectedBuildDigest && !bytesEqual(hostBuildDigest, cfg.expectedBuildDigest)) {
    throw new MtBatchError(
      "HandshakeMismatch",
      "kernel build_digest mismatch against expectedBuildDigest",
    );
  }
  if (cfg.expectedTableDigest && !bytesEqual(hostTableDigest, cfg.expectedTableDigest)) {
    throw new MtBatchError(
      "HandshakeMismatch",
      "kernel table_digest mismatch against expectedTableDigest",
    );
  }
  return {
    expectedBuildDigest: cfg.expectedBuildDigest ?? hostBuildDigest,
    expectedTableDigest: cfg.expectedTableDigest ?? hostTableDigest,
  };
}

function makeDeadlineError(startTime, deadlineMs) {
  const elapsedMs = Math.max(1, Math.round(nowMs() - startTime));
  return new MtBatchError(
    "DeadlineExceeded",
    `batch exceeded deadline of ${deadlineMs}ms (elapsed ${elapsedMs}ms)`,
    { elapsedMs },
  );
}

function checkSerialControls(signal, startTime, deadlineMs) {
  if (signal && signal.aborted) {
    throw new MtBatchError("Cancelled", "batch cancelled by caller");
  }
  if (nowMs() - startTime >= deadlineMs) {
    throw makeDeadlineError(startTime, deadlineMs);
  }
}

function awaitWithSerialControls(maybePromise, signal, startTime, deadlineMs) {
  if (!maybePromise || typeof maybePromise.then !== "function") {
    checkSerialControls(signal, startTime, deadlineMs);
    return maybePromise;
  }
  checkSerialControls(signal, startTime, deadlineMs);
  const remainingMs = Math.max(0, startTime + deadlineMs - nowMs());
  if (remainingMs <= 0) {
    Promise.resolve(maybePromise).catch(() => {});
    throw makeDeadlineError(startTime, deadlineMs);
  }
  return new Promise((resolve, reject) => {
    let settled = false;
    let timer = null;
    const cleanup = () => {
      if (timer !== null) {
        clearTimeout(timer);
        timer = null;
      }
      if (signal) {
        signal.removeEventListener("abort", onAbort);
      }
    };
    const onAbort = () => {
      if (settled) return;
      settled = true;
      cleanup();
      reject(new MtBatchError("Cancelled", "batch cancelled by caller"));
    };
    if (signal) {
      if (signal.aborted) {
        Promise.resolve(maybePromise).catch(() => {});
        onAbort();
        return;
      }
      signal.addEventListener("abort", onAbort, { once: true });
    }
    timer = setTimeout(() => {
      if (settled) return;
      settled = true;
      cleanup();
      reject(makeDeadlineError(startTime, deadlineMs));
    }, remainingMs);

    Promise.resolve(maybePromise).then(
      (val) => {
        if (settled) return;
        settled = true;
        cleanup();
        try {
          checkSerialControls(signal, startTime, deadlineMs);
          resolve(val);
        } catch (err) {
          reject(err);
        }
      },
      (err) => {
        if (settled) return;
        settled = true;
        cleanup();
        reject(err);
      },
    );
  });
}

/**
 * Direct in-process serial reference execution (`W = 1`, zero worker IPC tax)
 * with fail-closed `AbortSignal` cancellation and absolute deadline enforcement
 * checked before work runs, between items, and before returning a receipt.
 */
export async function runBatchSerial(opKind, items, options = {}) {
  const cfg = validateConfig({ ...options, workers: 1 });
  const signal = options.signal ?? null;
  const startTime = nowMs();
  const deadlineMs = cfg.deadlineMs;
  // Fail closed immediately on an already-aborted signal BEFORE loading or running anything.
  checkSerialControls(signal, startTime, deadlineMs);

  const kernel =
    options.kernel ??
    (await awaitWithSerialControls(
      loadMoonBitKernel({
        backend: cfg.backend,
        wasmUrl: cfg.wasmUrl,
        wasmBytes: cfg.wasmBytes,
        jsModuleUrl: cfg.jsModuleUrl,
        verifyModuleUrl: cfg.verifyModuleUrl,
      }),
      signal,
      startTime,
      deadlineMs,
    ));
  assertKernelDigests(kernel, cfg);
  let customFn = cfg.verifyFn;
  if (!customFn && cfg.verifyModuleUrl) {
    const userMod = await awaitWithSerialControls(
      import(cfg.verifyModuleUrl),
      signal,
      startTime,
      deadlineMs,
    );
    customFn = userMod[cfg.verifyExportName] ?? userMod.default;
    if (typeof customFn !== "function") {
      throw new MtBatchError(
        "InvalidConfig",
        `verifyModuleUrl '${cfg.verifyModuleUrl}' missing '${cfg.verifyExportName}'`,
      );
    }
    if (typeof userMod.warmup === "function") {
      const warmupRes = await awaitWithSerialControls(
        userMod.warmup(),
        signal,
        startTime,
        deadlineMs,
      );
      if (
        warmupRes === false ||
        (warmupRes !== undefined &&
          warmupRes !== null &&
          typeof warmupRes === "object" &&
          warmupRes.ok !== true)
      ) {
        throw new MtBatchError(
          "WorkerFailed",
          `verifyModuleUrl '${cfg.verifyModuleUrl}' warmup failed: ${String(warmupRes?.error ?? warmupRes?.status ?? "WarmupFailed")}`,
        );
      }
      if (typeof userMod.getWarmupStatus === "function") {
        const st = userMod.getWarmupStatus();
        if (!st || st.ok !== true) {
          throw new MtBatchError(
            "WorkerFailed",
            `verifyModuleUrl '${cfg.verifyModuleUrl}' getWarmupStatus failed: ${String(st?.error ?? st?.status ?? "WarmupFailed")}`,
          );
        }
      }
    }
  }
  checkSerialControls(signal, startTime, deadlineMs);
  const epoch = BigInt(options.epoch ?? 1);
  const n = items.length;
  const u8Items = new Array(n);
  for (let i = 0; i < n; i++) {
    u8Items[i] = asUint8Array(items[i]);
  }
  const chunkSize = n === 0 ? 1 : Math.min(cfg.chunkSize, n);
  const frames = [];
  for (let start = 0; start < n; start += chunkSize) {
    checkSerialControls(signal, startTime, deadlineMs);
    const end = Math.min(start + chunkSize, n);
    const slice = u8Items.slice(start, end);
    if (customFn) {
      const verdicts = new Array(slice.length);
      for (let i = 0; i < slice.length; i++) {
        checkSerialControls(signal, startTime, deadlineMs);
        const res = await awaitWithSerialControls(
          customFn(opKind, slice[i]),
          signal,
          startTime,
          deadlineMs,
        );
        verdicts[i] = normalizeCustomVerdict(start + i, res);
      }
      frames.push(encodeChunkResponseFrame(epoch, opKind, start, verdicts));
    } else if (opKind === MtOpKind.Sha256) {
      const verdicts = new Array(slice.length);
      for (let i = 0; i < slice.length; i++) {
        checkSerialControls(signal, startTime, deadlineMs);
        const digest = kernel.sha256Item(slice[i]);
        checkSerialControls(signal, startTime, deadlineMs);
        verdicts[i] = {
          slot: start + i,
          code: 0,
          payload: digest,
        };
      }
      frames.push(encodeChunkResponseFrame(epoch, opKind, start, verdicts));
    } else {
      const reqFrame = encodeChunkRequestFrame(epoch, opKind, start, slice);
      frames.push(kernel.executeChunkFrame(reqFrame));
      checkSerialControls(signal, startTime, deadlineMs);
    }
  }
  checkSerialControls(signal, startTime, deadlineMs);
  const bundle = encodeMergeBundle(epoch, opKind, n, 1, chunkSize, frames);
  const rawReceipt = kernel.mergeResponseBundle(bundle);
  const receipt = decodeBatchReceipt(rawReceipt);
  checkSerialControls(signal, startTime, deadlineMs);
  return receipt;
}

export class MtWebPool {
  #cfg;
  #kernel;
  #expectedBuildDigest;
  #expectedTableDigest;
  #workers = [];
  #startingWorkers = new Set();
  #startupPromise = null;
  #startupAbort = null;
  #generation = 0;
  #epoch = 0n;
  #closing = false;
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

  constructor(cfg, kernel, customSerialFn = null, expectedDigests = null) {
    this.#cfg = cfg;
    this.#kernel = kernel;
    const digests = expectedDigests ?? assertKernelDigests(kernel, cfg);
    this.#expectedBuildDigest = digests.expectedBuildDigest;
    this.#expectedTableDigest = digests.expectedTableDigest;
    this.#customSerialFn = customSerialFn;
  }

  static async open(rawConfig = {}) {
    const cfg = validateConfig(rawConfig);
    // Load wasm bytes ONCE in host so host & all workers verify and instantiate
    // the exact same snapshot (zero disk/fetch TOCTOU across workers).
    if (cfg.backend === "wasm-gc" && !cfg.wasmBytes) {
      cfg.wasmBytes = await loadWasmBytes(cfg.wasmUrl);
    }
    const kernel = await loadMoonBitKernel({
      backend: cfg.backend,
      wasmUrl: cfg.wasmUrl,
      wasmBytes: cfg.wasmBytes,
      jsModuleUrl: cfg.jsModuleUrl,
      verifyModuleUrl: cfg.verifyModuleUrl,
    });
    const expectedDigests = assertKernelDigests(kernel, cfg);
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
        const warmupRes = await userMod.warmup();
        if (
          warmupRes === false ||
          (warmupRes !== undefined &&
            warmupRes !== null &&
            typeof warmupRes === "object" &&
            warmupRes.ok !== true)
        ) {
          throw new MtBatchError(
            "WorkerFailed",
            `verifyModuleUrl '${cfg.verifyModuleUrl}' warmup failed: ${String(warmupRes?.error ?? warmupRes?.status ?? "WarmupFailed")}`,
          );
        }
        if (typeof userMod.getWarmupStatus === "function") {
          const st = userMod.getWarmupStatus();
          if (!st || st.ok !== true) {
            throw new MtBatchError(
              "WorkerFailed",
              `verifyModuleUrl '${cfg.verifyModuleUrl}' getWarmupStatus failed: ${String(st?.error ?? st?.status ?? "WarmupFailed")}`,
            );
          }
        }
      }
    }
    const pool = new MtWebPool(cfg, kernel, customSerialFn, expectedDigests);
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
    for (const h of this.#startingWorkers) {
      if (!h.terminated) live += 1;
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

  get buildDigest() {
    return this.#kernel.buildDigest();
  }

  get artifactDigest() {
    return this.#kernel.artifactDigest();
  }

  get tableDigest() {
    return this.#kernel.tableDigest();
  }

  get verifierDigest() {
    return typeof this.#kernel.verifierDigest === "function"
      ? this.#kernel.verifierDigest()
      : null;
  }

  #spawnGeneration(externalSignal = null) {
    if (this.#closed || this.#closing) {
      return Promise.reject(
        new MtBatchError("Cancelled", "pool is closing or closed before worker startup"),
      );
    }

    const abortController = new AbortController();
    let onExternalAbort = null;
    if (externalSignal) {
      if (externalSignal.aborted) {
        abortController.abort();
      } else {
        onExternalAbort = () => abortController.abort();
        externalSignal.addEventListener("abort", onExternalAbort, { once: true });
      }
    }

    this.#startupAbort = abortController;
    this.#generation += 1;
    const gen = this.#generation;
    const handles = [];

    const startupTask = (async () => {
      try {
        if (this.#closed || this.#closing || abortController.signal.aborted) {
          throw new MtBatchError("Cancelled", "pool closed during worker startup");
        }
        if (this.#cfg.runtime === "node") {
          const { Worker } = await import("node:worker_threads");
          if (this.#closed || this.#closing || abortController.signal.aborted) {
            throw new MtBatchError("Cancelled", "pool closed during worker startup");
          }
          const workerUrl = new URL("./mt_worker_node.mjs", import.meta.url);
          for (let i = 0; i < this.#cfg.workers; i++) {
            if (this.#closed || this.#closing || abortController.signal.aborted) {
              throw new MtBatchError("Cancelled", "pool closed during worker startup");
            }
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
            const handle = this.#wrapNodeWorker(w, i, gen);
            handles.push(handle);
            this.#startingWorkers.add(handle);
          }
        } else {
          const workerUrl = new URL("./mt_worker_browser.mjs", import.meta.url);
          for (let i = 0; i < this.#cfg.workers; i++) {
            if (this.#closed || this.#closing || abortController.signal.aborted) {
              throw new MtBatchError("Cancelled", "pool closed during worker startup");
            }
            const w = this.#cfg.browserWorkerFactory
              ? this.#cfg.browserWorkerFactory(workerUrl, i, gen)
              : new Worker(workerUrl, { type: "module" });
            const handle = this.#wrapBrowserWorker(w, i, gen);
            handles.push(handle);
            this.#startingWorkers.add(handle);
            const initMsg = {
              type: HostToWorkerMsgType.INIT,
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

        // Wait for ALL workers to complete READY handshake & verify (buildDigest, tableDigest),
        // aborting immediately if close() or cancel() fires mid-startup.
        await Promise.all(
          handles.map((h) =>
            this.#awaitReadyHandshake(h, this.#cfg.handshakeTimeoutMs, abortController.signal),
          ),
        );

        // Strict post-close publication rejection: never publish workers into #workers
        // if close() or cancellation arrived before publication!
        if (this.#closed || this.#closing || abortController.signal.aborted) {
          throw new MtBatchError("Cancelled", "pool closed before worker generation publication");
        }

        this.#workers = handles;
        for (const h of handles) {
          this.#startingWorkers.delete(h);
        }
      } catch (err) {
        if (handles.length > 0) {
          await this.#forceTerminateHandles(handles);
          for (const h of handles) {
            this.#startingWorkers.delete(h);
          }
        }
        throw err;
      } finally {
        if (externalSignal && onExternalAbort) {
          externalSignal.removeEventListener("abort", onExternalAbort);
        }
        if (this.#startupAbort === abortController) {
          this.#startupAbort = null;
        }
        if (this.#startupPromise === startupTask) {
          this.#startupPromise = null;
        }
      }
    })();

    this.#startupPromise = startupTask;
    return startupTask;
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
      let decoded;
      try {
        decoded = decodeWorkerToHost(msg);
      } catch (err) {
        if (handle.onMessage) handle.onMessage(null, err);
        return;
      }
      if (decoded.type === WorkerToHostMsgType.DRAINED) {
        this.#stats.drainedAcksReceived += 1;
        if (handle.onDrained) handle.onDrained(decoded);
        return;
      }
      if (handle.onMessage) handle.onMessage(decoded, null);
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
      let decoded;
      try {
        decoded = decodeWorkerToHost(msg);
      } catch (err) {
        if (handle.onMessage) handle.onMessage(null, err);
        return;
      }
      if (decoded.type === WorkerToHostMsgType.DRAINED) {
        this.#stats.drainedAcksReceived += 1;
        if (handle.onDrained) handle.onDrained(decoded);
        return;
      }
      if (handle.onMessage) handle.onMessage(decoded, null);
    };
    worker.onerror = (err) => {
      if (handle.generation !== this.#generation || handle.terminating || handle.terminated) return;
      if (handle.onFault) handle.onFault(err);
    };
    return handle;
  }

  #awaitReadyHandshake(handle, timeoutMs, abortSignal = null) {
    return new Promise((resolve, reject) => {
      let done = false;
      const cleanup = () => {
        clearTimeout(timer);
        handle.onMessage = null;
        handle.onFault = null;
        if (abortSignal) {
          abortSignal.removeEventListener("abort", onAbort);
        }
      };

      const onAbort = () => {
        if (done) return;
        done = true;
        cleanup();
        reject(
          new MtBatchError(
            "Cancelled",
            `worker ${handle.workerId} startup aborted before READY`,
          ),
        );
      };

      const timer = setTimeout(() => {
        if (done) return;
        done = true;
        cleanup();
        reject(
          new MtBatchError(
            "SpawnFailed",
            `worker ${handle.workerId} READY handshake timed out after ${timeoutMs}ms`,
          ),
        );
      }, timeoutMs);

      if (abortSignal) {
        if (abortSignal.aborted) {
          onAbort();
          return;
        }
        abortSignal.addEventListener("abort", onAbort, { once: true });
      }

      handle.onFault = (err) => {
        if (done) return;
        done = true;
        cleanup();
        reject(
          new MtBatchError(
            "SpawnFailed",
            `worker ${handle.workerId} failed during startup: ${err?.message ?? String(err)}`,
          ),
        );
      };

      handle.onMessage = (msg, decodeErr) => {
        if (done) return;
        if (decodeErr) {
          done = true;
          cleanup();
          reject(decodeErr);
          return;
        }
        if (msg.type === WorkerToHostMsgType.ERROR) {
          done = true;
          cleanup();
          reject(
            new MtBatchError(
              "ProtocolError",
              `worker ${handle.workerId} reported ERROR during startup (code=${msg.code}): ${msg.message}`,
              { verdictCode: msg.code },
            ),
          );
          return;
        }
        if (msg.type !== WorkerToHostMsgType.READY) {
          done = true;
          cleanup();
          reject(
            new MtBatchError(
              "ProtocolError",
              `worker ${handle.workerId} sent unexpected '${msg.type}' before READY`,
              { verdictCode: VERDICT_INVALID_ITEM },
            ),
          );
          return;
        }
        done = true;
        cleanup();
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
   * Abort any in-flight worker-generation startup, await its teardown promise, and
   * ensure every handle tracked in `#startingWorkers` has confirmed termination.
   */
  async #terminateStartingWorkers() {
    if (this.#startupAbort) {
      this.#startupAbort.abort();
    }
    if (this.#startupPromise) {
      await Promise.allSettled([this.#startupPromise]);
    }
    if (this.#startingWorkers.size > 0) {
      const stray = [...this.#startingWorkers];
      await this.#forceTerminateHandles(stray);
      for (const h of stray) {
        this.#startingWorkers.delete(h);
      }
    }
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
                  h.postMessage({ type: HostToWorkerMsgType.DRAIN, generation: gen });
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
   * Request cancellation of an active batch (including mid-startup replacement generation)
   * and return a promise that resolves ONLY AFTER confirmed worker quiescence (`activeWorkers === 0`).
   */
  async cancelActiveBatch() {
    if (this.#startupAbort) {
      this.#startupAbort.abort();
    }
    if (this.#inFlightBatch && typeof this.#inFlightBatch.cancel === "function") {
      await Promise.allSettled([this.#inFlightBatch.cancel()]);
    }
    if (this.#startupPromise || this.#startingWorkers.size > 0) {
      await this.#terminateStartingWorkers();
    }
    if (this.#terminatePromise) {
      await this.#terminatePromise;
    }
  }

  async runBatch(opKind, items, options = {}) {
    if (this.#closed || this.#closing) {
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
    // Enforces identical AbortSignal, cancelActiveBatch(), close(), and deadline controls.
    if (this.#cfg.workers === 1 || n === 0) {
      const signal = options.signal ?? null;
      if (signal && signal.aborted) {
        this.#epoch += 1n;
        throw new MtBatchError("Cancelled", "batch cancelled by caller");
      }
      const serialAbort = new AbortController();
      let onExternalAbort = null;
      if (signal) {
        onExternalAbort = () => serialAbort.abort();
        signal.addEventListener("abort", onExternalAbort, { once: true });
      }
      let resolveBatchDone;
      const batchDonePromise = new Promise((r) => {
        resolveBatchDone = r;
      });
      const serialCancel = async () => {
        serialAbort.abort();
        await batchDonePromise;
      };
      this.#inFlightBatch = { cancel: serialCancel };
      this.#epoch += 1n;
      try {
        const receipt = await runBatchSerial(opKind, u8Items, {
          ...this.#cfg,
          chunkSize: effectiveChunkSize,
          deadlineMs: effectiveDeadlineMs,
          signal: serialAbort.signal,
          epoch: this.#epoch,
          kernel: this.#kernel,
          verifyFn: this.#customSerialFn,
        });
        if (this.#closed || this.#closing || serialAbort.signal.aborted) {
          throw new MtBatchError("Cancelled", "batch cancelled by caller");
        }
        this.#stats.batchesCompleted += 1;
        return receipt;
      } catch (err) {
        this.#epoch += 1n;
        throw err;
      } finally {
        if (signal && onExternalAbort) {
          signal.removeEventListener("abort", onExternalAbort);
        }
        if (this.#inFlightBatch && this.#inFlightBatch.cancel === serialCancel) {
          this.#inFlightBatch = null;
        }
        resolveBatchDone();
      }
    }

    // Reserve `#inFlightBatch` BEFORE awaiting prior termination or replacement-generation
    // startup so concurrent `close()`, `cancelActiveBatch()`, or `runBatch()` observe and
    // synchronize on the exact startup lifecycle with zero race window.
    let startupCancelled = false;
    const startupCancel = async () => {
      startupCancelled = true;
      await this.#terminateStartingWorkers();
      await this.#terminateActivePoolQuiescent({ drainFirst: false });
    };
    this.#inFlightBatch = { cancel: startupCancel };

    try {
      // If a prior generation is still terminating, wait for full quiescence before respawning.
      if (this.#terminatePromise) {
        await this.#terminatePromise;
      }

      if (startupCancelled || this.#closed || this.#closing) {
        throw new MtBatchError("Cancelled", "batch cancelled before worker startup");
      }

      // If a prior fault/timeout retired the worker generation, respawn a fresh clean generation
      // unless caller explicitly disabled autoRespawn.
      if (this.#workers.length === 0) {
        if (options.autoRespawn === false) {
          throw new MtBatchError("SpawnFailed", "worker generation was retired and autoRespawn=false");
        }
        await this.#spawnGeneration(options.signal ?? null);
      }

      if (startupCancelled || this.#closed || this.#closing) {
        await this.#terminateStartingWorkers();
        await this.#terminateActivePoolQuiescent({ drainFirst: false });
        throw new MtBatchError("Cancelled", "pool closed during batch startup");
      }
    } catch (err) {
      if (this.#inFlightBatch && this.#inFlightBatch.cancel === startupCancel) {
        this.#inFlightBatch = null;
      }
      throw err;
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
            type: HostToWorkerMsgType.CHUNK_REQ,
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

        handle.onMessage = (msg, decodeErr) => {
          if (settled) return;
          if (decodeErr) {
            void failQuiescent(decodeErr);
            return;
          }
          if (msg.type === WorkerToHostMsgType.ERROR) {
            void failQuiescent(
              new MtBatchError(
                "ProtocolError",
                `worker ${handle.workerId} reported ERROR (code=${msg.code}): ${msg.message}`,
                { verdictCode: msg.code },
              ),
            );
            return;
          }
          if (msg.type !== WorkerToHostMsgType.CHUNK_RESP) {
            void failQuiescent(
              new MtBatchError(
                "ProtocolError",
                `worker ${handle.workerId} sent unexpected '${msg.type}' during batch`,
                { verdictCode: VERDICT_INVALID_ITEM },
              ),
            );
            return;
          }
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

          // Strictly validate every verdict code in CHUNK_RESP is in VALID_VERDICT_CODES
          // ({0, 1, 2, 250, 251}) fail-closed before admitting to the batch merge!
          try {
            decodeChunkResponseFrame(respBytes);
          } catch (err) {
            void failQuiescent(
              err instanceof MtBatchError
                ? err
                : new MtBatchError("ProtocolError", String(err?.message ?? err), {
                    verdictCode: VERDICT_INVALID_ITEM,
                  }),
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
   * - Immediately sets `#closing = true` and aborts any in-progress worker startup.
   * - Concurrent `close()` and `cancel()` callers share the exact same termination barrier.
   * - Awaits BOTH `#startupPromise` (terminating every `#startingWorkers` handle) AND
   *   `#inFlightBatch.cancel()`, then terminates every published `#workers` handle via
   *   `Promise.allSettled(...)` BEFORE clearing `#workers` or resolving `#closePromise`.
   * - Rejects any post-close worker publication so zero workers can ever outlive `close()`.
   */
  close() {
    if (this.#closePromise) {
      return this.#closePromise;
    }
    this.#closing = true;
    this.#closed = true;
    if (this.#startupAbort) {
      this.#startupAbort.abort();
    }
    this.#closePromise = (async () => {
      try {
        const hadInFlight = Boolean(this.#inFlightBatch) || Boolean(this.#startupPromise);
        await this.#terminateStartingWorkers();
        if (this.#inFlightBatch && typeof this.#inFlightBatch.cancel === "function") {
          await Promise.allSettled([this.#inFlightBatch.cancel()]);
        }
        await this.#terminateActivePoolQuiescent({ drainFirst: !hadInFlight });
        // Final post-teardown sweep guarantees 0 starting or published workers remain.
        await this.#terminateStartingWorkers();
        if (this.#workers.length > 0) {
          await this.#terminateActivePoolQuiescent({ drainFirst: false });
        }
      } finally {
        this.#closing = false;
      }
    })();
    return this.#closePromise;
  }
}
