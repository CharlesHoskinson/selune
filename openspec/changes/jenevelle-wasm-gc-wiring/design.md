# Design: Jenevelle Wasm-GC wiring

## Source of the declarations

`libs/jenevelle/codegen/generator.mbt` near line 1233 (`regenerate_wasm_gc_bridge_default`) generates the **v2** outputs: `src/web_api_wasm_gc.mbt` (111 `extern "wasm"` imports from `selune.web.v2`, counted with `rg -c` on this tree), `wasm_bridge/glue/abi_manifest.json` and `selune_wasm_gc_bridge.mjs`. The v3 path is `libs/jenevelle/codegen/abi_v3.mbt`, which emits only the v3 manifest, the JS glue and the loader (`emit_abi_v3_manifest_json`, `emit_abi_v3_js_glue`, `emit_abi_v3_loader_mjs`). No generator emits MoonBit declarations for `selune.web.v3`. JWG-001 adds that emitter to `abi_v3.mbt`, fed by the same `abi_v3_allowlist()` records that feed the digest, so declarations, manifest and glue cannot disagree. The output is a generated file per consuming package (or one shared package re-exported), never a hand edit. The 12 OPFS declarations move into generated files under JWG-003.

The digest binding stays as SWB3-004 defines it: the glue compares the digest words a module exports with `abiDigestSha256`. JWG-002 adds a source-level check that regenerates into a scratch path and compares bytes.

## Attachment

Today `BrowserWebGL2Port::attach_host_bridge` (`webgl2/webgl2_wasm_gc.mbt:59`) and `BrowserWebAudioPort::attach_v3_bridge` (`webaudio/webaudio_wasm_gc.mbt:26`) take closure structs (`GlHostBridge`, `WasmAudioV3Bridge`) that only tests build. JWG-004 builds those structs from the generated imports inside the explicit browser bootstrap, for the bridge instance id that the handshake admitted. Before bootstrap the ports stay headless (SWB3-002).

## Drawing

WebGL2: every port call maps to one manifest operation (JWG-005). Texture bytes cross through the staging arena (`wasm_bridge/arena`): the port copies the MoonBit buffer into the bulk region and passes offset and length to `gl_tex_image_2d_arena` or `gl_tex_sub_image_2d_arena` (JWG-006). An indexed framebuffer can be expanded to RGBA8 in MoonBit, or uploaded as one byte per pixel with a palette texture; either way one upload per presented frame (JWG-007).

Canvas 2D: the manifest has `canvas_get_context_webgl2` and no 2D context or image data operation, and this change adds none. JWG-008 and JWG-009 are removed (Council ruling Q4, /home/charl/code/selune-cells-bevy/run/council/DECISIONS.md), so the allowlist, the manifest, the glue and the ABI v3 digest stay unchanged.

## Frame loop and input

`raf_request` (single-shot callback) and `raf_cancel` drive the loop (JWG-010, JWG-011). `canvas_add_key_listener` and `canvas_add_pointer_listener` (sync-epoch callbacks) deliver input (JWG-012, JWG-013).

## Audio

`audio_ctx_decode_arena` decodes encoded bytes from the arena (JWG-014). `audio_create_buffer_source`, `audio_source_set_buffer`, `audio_node_connect` and `audio_source_start` play a sample (JWG-015). Resume on a trusted gesture stays under SWB3-022.

## Loader and exit gate

The generated loader imports `selunecraft_app_mbt.mjs` after boot without condition. JWG-016 makes the Wasm-GC loader import no JS-target application bundle. The exit gate (JWG-017) runs a fixture module in headless Chromium: a 320 by 200 indexed framebuffer, one texture upload per frame, one injected key press that changes the drawn frame (JWG-018), and fallback detection (JWG-019). The receipt binds module, glue and loader SHA-256 and the tree, and sets `wasmGcFrameLoopAttested` true only on a run that meets all four.

## Evidence ceiling

| Ids | Ceiling | Why |
| --- | --- | --- |
| JWG-001, JWG-002, JWG-003 | L1 | generator output is a pure function of the allowlist; a MoonBit proof or exhaustive comparison is possible |
| JWG-004 .. JWG-007, JWG-010 .. JWG-019 | L0 | browser behaviour; evidence is a headless Chromium run and its receipt |

## Findings

- F1 (closed): ABI v3 has no canvas 2D operation. Council ruling Q4 dropped JWG-008 and JWG-009, so no manifest extension is made and the ABI v3 digest stays unchanged. Cursor images and screenshot downloads go to the separate change hearth-bridge-ops (ruling Q3).
- F2: `gl_pixel_store_i` and `gl_read_pixels` are absent from the manifest. A one-byte-per-pixel upload of a row length not divisible by four needs UNPACK_ALIGNMENT 1; 320 is divisible by four, so the exit gate does not need it. Pixel readback for the receipt uses the uploaded arena bytes, not `readPixels`.
- F3: The check script `scripts/verify-wasm-gc-wiring.mjs` named in every `check` argv does not exist yet; all checks are NEEDS-RUN.
- F4: The brief points at generator line 1233 as the generator of `src/web_api_wasm_gc.mbt`; that is the v2 bridge. The v3 declarations need a new emitter in `abi_v3.mbt`.
