// Deferred v5 module (NEVER eagerly imported in initial closure): Capability Probe.
// Captures verbatim WebGPU adapter.info fields and observed texture/sampler stage limits.

export const DEFERRED_KIND = "capability_probe";

export async function probeGraphicsCapabilities() {
  const result = {
    webgpuAvailable: false,
    webgl2Available: false,
    isFallbackAdapter: null,
    adapterInfo: { vendor: "", architecture: "", device: "", description: "" },
    limits: {
      maxSampledTexturesPerShaderStage: null,
      maxSamplersPerShaderStage: null,
      MAX_TEXTURE_IMAGE_UNITS: null,
    },
  };
  if (typeof navigator !== "undefined" && navigator.gpu && typeof navigator.gpu.requestAdapter === "function") {
    try {
      const adapter = await navigator.gpu.requestAdapter();
      if (adapter) {
        result.webgpuAvailable = true;
        result.isFallbackAdapter = typeof adapter.isFallbackAdapter === "boolean" ? adapter.isFallbackAdapter : null;
        const info = adapter.info || {};
        result.adapterInfo = {
          vendor: typeof info.vendor === "string" ? info.vendor : "",
          architecture: typeof info.architecture === "string" ? info.architecture : "",
          device: typeof info.device === "string" ? info.device : "",
          description: typeof info.description === "string" ? info.description : "",
        };
        if (adapter.limits) {
          result.limits.maxSampledTexturesPerShaderStage = adapter.limits.maxSampledTexturesPerShaderStage ?? null;
          result.limits.maxSamplersPerShaderStage = adapter.limits.maxSamplersPerShaderStage ?? null;
        }
      }
    } catch {
      result.webgpuAvailable = false;
    }
  }
  if (typeof document !== "undefined") {
    try {
      const c = document.createElement("canvas");
      const gl = c.getContext("webgl2");
      if (gl) {
        result.webgl2Available = true;
        result.limits.MAX_TEXTURE_IMAGE_UNITS = gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS);
      }
    } catch {
      result.webgl2Available = false;
    }
  }
  return result;
}
