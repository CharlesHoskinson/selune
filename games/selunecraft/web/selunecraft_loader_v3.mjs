// GENERATED FILE — DO NOT EDIT BY HAND.
// Generator: games/selunecraft/build_web.sh (ABI v3 Wasm-GC bootstrap, SWB3-005/006/070).
import { loadWasmV3, probeJsStringBuiltins, probeWasmGc } from "./selune_wasm_gc_bridge_v3.mjs?v=20261205v3";
async function bootWasmGcV3() {
  if (probeWasmGc()) {
    const loaded = await loadWasmV3("./selunecraft_app_wasm_gc.wasm?v=20261205v3", {
      jsStringBuiltins: probeJsStringBuiltins(),
    });
    if (typeof loaded.exports.selune_app_wasm_gc_boot === "function") {
      loaded.exports.selune_app_wasm_gc_boot(loaded.bridge.id, 1);
    }
    globalThis.__jv3_wasm_gc_instance = loaded;
  }
  await import("./selunecraft_app_mbt.mjs?v=20261205v3");
}
bootWasmGcV3();
