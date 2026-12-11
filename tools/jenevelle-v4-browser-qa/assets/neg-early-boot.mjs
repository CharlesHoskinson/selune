// Negative-control script for `/neg/early-boot` (`R1-H04` / `SWB4-030`):
// Intentionally violates progressive startup ordering by instantiating WasmGC
// synchronously BEFORE `first_html_paint` and `controls_hydrated` so the D2
// startup-ordering checker MUST detect and reject it.

const marks = {};
const t0 = performance.now();
marks.module_instantiated = t0;
marks.gpu_context_created = t0 + 0.5;
marks.glb_decoded = t0 + 1.0;

fetch("/assets/v4_runtime.wasm")
  .then((r) => r.arrayBuffer())
  .then((buf) => WebAssembly.instantiate(buf, {}))
  .then(() => {
    requestAnimationFrame(() => {
      marks.first_html_paint = performance.now();
      marks.controls_hydrated = performance.now() + 1.0;
      marks.scene_activated = performance.now() + 2.0;
      window.__jenevelleGetState = () => ({
        startupMarks: { ...marks },
        backend: "webgl2",
        backendProbe: { webgpuAvailable: false, webgl2Available: true, selected: "webgl2" },
      });
    });
  });
