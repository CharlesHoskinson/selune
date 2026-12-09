// Lightweight zero-dependency deferred loader for `@jenevelle/runtime/eager` (SWB6-089).
// Stays well below the pinned 16 KiB (16,384 bytes) compressed size cap and loads heavy
// runtime subsystems on demand via static-specifier dynamic `import(...)`.

export const EAGER_LOADER_MAX_COMPRESSED_BYTES = 16384;
export const EAGER_LOADER_VERSION = "6.0.0";

export const SUBSYSTEM_SPECIFIERS = Object.freeze({
  runtime: "./jenevelle-runtime.mjs",
  webgpu: "./webgpu-backend.mjs",
  assets: "./asset-pipeline.mjs",
  devtools: "./devtools-helpers.mjs",
  controllers: "./controllers.mjs",
  math: "./math-entry.mjs",
  scene: "./scene-graph.mjs",
  geometry: "./geometry.mjs",
  animation: "./animation-audio.mjs",
  shaders: "./shader-node-ir.mjs",
  bridge: "./moonbit-bridge.mjs",
  full: "./index.mjs",
});

function createLoaderRefusalError(code, message, details = null) {
  const err = new Error(message);
  err.name = "JenevelleLoaderRefusalError";
  err.code = code;
  err.refused = true;
  err.ok = false;
  err.requirement = "SWB6-089";
  err.details = details;
  return err;
}

/**
 * Probe host graphics and runtime capabilities without importing heavy modules.
 */
export async function probeCapabilities(options = {}) {
  const opts = options && typeof options === "object" ? options : {};
  const requestAdapter = opts.requestAdapter !== false;
  const checkWebGL2 = opts.probeWebGL2 !== false;

  const nav = typeof navigator !== "undefined" ? navigator : null;
  const gpuApi = nav && nav.gpu && typeof nav.gpu.requestAdapter === "function" ? nav.gpu : null;

  let webgpuAdapterAvailable = false;
  let webgpuIsFallback = false;
  let webgpuInfo = null;
  if (gpuApi && requestAdapter) {
    try {
      const adapter = await gpuApi.requestAdapter({ powerPreference: "high-performance" });
      if (adapter) {
        webgpuAdapterAvailable = true;
        webgpuIsFallback = Boolean(adapter.isFallbackAdapter);
        const info = adapter.info || (typeof adapter.requestAdapterInfo === "function"
          ? await adapter.requestAdapterInfo().catch(() => null)
          : null);
        if (info && typeof info === "object") {
          webgpuInfo = {
            vendor: String(info.vendor || ""),
            architecture: String(info.architecture || ""),
            device: String(info.device || ""),
            description: String(info.description || ""),
          };
        }
      }
    } catch {
      webgpuAdapterAvailable = false;
    }
  }

  let webgl2Available = false;
  if (checkWebGL2) {
    try {
      const probeCanvas =
        opts.canvas ||
        (typeof OffscreenCanvas === "function"
          ? new OffscreenCanvas(1, 1)
          : typeof document !== "undefined" && typeof document.createElement === "function"
            ? document.createElement("canvas")
            : null);
      if (probeCanvas && typeof probeCanvas.getContext === "function") {
        const gl = probeCanvas.getContext("webgl2");
        webgl2Available = Boolean(gl);
      }
    } catch {
      webgl2Available = false;
    }
  }

  const webgpuHardware = webgpuAdapterAvailable && !webgpuIsFallback;
  const recommendedBackend = webgpuHardware ? "webgpu" : webgl2Available ? "webgl2" : "none";

  return {
    loaderVersion: EAGER_LOADER_VERSION,
    maxCompressedBytes: EAGER_LOADER_MAX_COMPRESSED_BYTES,
    webgpuApi: Boolean(gpuApi),
    webgpuAdapter: webgpuAdapterAvailable,
    webgpuIsFallback,
    webgpuInfo,
    webgl2: webgl2Available,
    wasm: typeof WebAssembly === "object",
    audio:
      typeof globalThis !== "undefined" &&
      (typeof globalThis.AudioContext === "function" ||
        typeof globalThis.webkitAudioContext === "function"),
    offscreenCanvas: typeof OffscreenCanvas === "function",
    crossOriginIsolated: Boolean(
      typeof globalThis !== "undefined" && globalThis.crossOriginIsolated,
    ),
    devicePixelRatio:
      typeof globalThis !== "undefined" && typeof globalThis.devicePixelRatio === "number"
        ? globalThis.devicePixelRatio
        : 1,
    recommendedBackend,
  };
}

/**
 * Dynamically import an allowlisted runtime subsystem on demand.
 */
export function loadSubsystem(name) {
  switch (name) {
    case "runtime":
      return import("./jenevelle-runtime.mjs");
    case "webgpu":
      return import("./webgpu-backend.mjs");
    case "assets":
      return import("./asset-pipeline.mjs");
    case "devtools":
      return import("./devtools-helpers.mjs");
    case "controllers":
      return import("./controllers.mjs");
    case "math":
      return import("./math-entry.mjs");
    case "scene":
      return import("./scene-graph.mjs");
    case "geometry":
      return import("./geometry.mjs");
    case "animation":
      return import("./animation-audio.mjs");
    case "shaders":
      return import("./shader-node-ir.mjs");
    case "bridge":
      return import("./moonbit-bridge.mjs");
    case "full":
      return import("./index.mjs");
    default:
      return Promise.reject(
        createLoaderRefusalError(
          "UNKNOWN_SUBSYSTEM",
          `Unknown @jenevelle/runtime subsystem: ${String(name)}`,
          { requested: String(name), allowed: Object.keys(SUBSYSTEM_SPECIFIERS) },
        ),
      );
  }
}

export function loadRuntime() {
  return loadSubsystem("runtime");
}

export function loadWebGpuBackend() {
  return loadSubsystem("webgpu");
}

export function loadAssetPipeline() {
  return loadSubsystem("assets");
}

export function loadDevtools() {
  return loadSubsystem("devtools");
}

export function loadControllers() {
  return loadSubsystem("controllers");
}

export function loadMath() {
  return loadSubsystem("math");
}

/**
 * Defer importing `./jenevelle-runtime.mjs` until a canvas is ready, then construct the runtime.
 */
export async function createRuntimeLazy(canvas, options = {}) {
  if (!canvas || typeof canvas.getContext !== "function") {
    throw createLoaderRefusalError(
      "INVALID_CANVAS",
      "createRuntimeLazy requires an HTMLCanvasElement or OffscreenCanvas",
    );
  }
  const mod = await loadRuntime();
  return mod.JenevelleRuntime.create(canvas, options);
}

/**
 * Create a cached eager-loader coordinator for multi-subsystem deferred loading.
 */
export function createEagerLoader(options = {}) {
  const opts = options && typeof options === "object" ? options : {};
  const cache = new Map();
  const loaded = new Set();

  function load(name) {
    if (cache.has(name)) {
      return cache.get(name);
    }
    const pending = loadSubsystem(name).then(
      (mod) => {
        loaded.add(name);
        return mod;
      },
      (err) => {
        cache.delete(name);
        throw err;
      },
    );
    cache.set(name, pending);
    return pending;
  }

  return {
    version: EAGER_LOADER_VERSION,
    maxCompressedBytes: EAGER_LOADER_MAX_COMPRESSED_BYTES,
    probeCapabilities: (probeOpts) => probeCapabilities(probeOpts || opts.probeOptions),
    loadSubsystem: load,
    loadRuntime: () => load("runtime"),
    loadWebGpuBackend: () => load("webgpu"),
    loadAssetPipeline: () => load("assets"),
    loadDevtools: () => load("devtools"),
    loadControllers: () => load("controllers"),
    loadMath: () => load("math"),
    createRuntime: async (canvas, runtimeOptions = {}) => {
      const mod = await load("runtime");
      return mod.JenevelleRuntime.create(canvas, runtimeOptions);
    },
    isLoaded: (name) => loaded.has(name),
    listLoaded: () => Array.from(loaded),
    resetCache: () => {
      cache.clear();
      loaded.clear();
    },
  };
}
