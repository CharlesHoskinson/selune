# Jenevelle Wasm-GC wiring

## Why

A MoonBit program compiled to Wasm-GC cannot yet draw with WebGL2, read input, run a frame loop or play Web Audio through Jenevelle. The JavaScript side of ABI v3 (module `selune.web.v3`, the operations in `libs/jenevelle/wasm_bridge/glue/abi_v3_manifest.json`) is complete. The MoonBit side declares 12 of those operations, all hand-written in `libs/jenevelle/opfs/opfs_wasm_gc.mbt`. The Wasm-GC files of `canvas`, `webgl2` and `webaudio` hold no Wasm imports and wait for closure structs that only unit tests supply. The generated loader `games/selunecraft/web/selunecraft_loader_v3.mjs` boots the Wasm module and then always imports the JavaScript-target bundle. `docs/SELUNECRAFT-V3-RELEASE-NOTES.md:78` lists the missing receipt: an interactive frame loop that runs in Wasm-GC (`wasmGcFrameLoopAttested: false`).

## What changes

| Capability | EARS ids | Delivery |
| --- | --- | --- |
| Generated MoonBit v3 import declarations | JWG-001 .. JWG-003 | `libs/jenevelle/codegen/abi_v3.mbt` emits the declarations; a check refuses drift |
| Explicit bootstrap and WebGL2 routing | JWG-004, JWG-005 | ports of one instance attach to the generated imports |
| Texture upload and presentation | JWG-006, JWG-007 | staging arena upload, one upload per presented frame |
| Frame loop | JWG-010, JWG-011 | requestAnimationFrame through the v3 import |
| Input | JWG-012, JWG-013 | key and pointer listeners through the v3 imports |
| Web Audio | JWG-014, JWG-015 | arena decode and buffer source playback |
| Loader and exit gate | JWG-016 .. JWG-019 | Wasm-GC only loader, headless Chromium receipt, fallback detection |

## Reused requirements (not restated)

These `selune-web-v3` requirements already cover a need of this change. This change cites them and does not edit their change folder or `libs/jenevelle/obligations_v3.mars`.

| Need | Existing id |
| --- | --- |
| Same public signatures on native, js and wasm-gc | SWB3-001 |
| Headless host port before explicit bootstrap | SWB3-002 |
| Positive operation allowlist | SWB3-003 |
| Refuse start on an ABI digest mismatch | SWB3-004 |
| Glue size budget | SWB3-006 |
| Handle and callback invalidation on dispose | SWB3-007 |
| Monotonic frame timestamp | SWB3-008 |
| Pointer input ownership epoch | SWB3-009 |
| Pinned WebGL2 context attributes | SWB3-011 |
| Cross-context handle refusal | SWB3-012 |
| Out-of-range upload refusal | SWB3-020 |
| Audio context resume on a trusted gesture | SWB3-022 |
| Zero-allocation warmed Wasm-GC frames | SWB3-018, SWB3-070 |
| Receipt bound to tested bytes | SWB3-074 |

## Non-goals

Porting SelûneCraft to the Wasm-GC frame loop, the worker, OPFS and IndexedDB Wasm-GC paths, the v6 runtime, and new WebGL2 calls beyond the current manifest. No manifest extension is in scope: the ABI v3 operation manifest and its digest stay unchanged.

## Removed requirements

JWG-008 (canvas 2D operation admission) and JWG-009 (canvas 2D pixel blit, which depends on it) are removed: Council ruling Q4, /home/charl/code/selune-cells-bevy/run/council/DECISIONS.md. The bridge ops Hearth needs beyond ABI v3, including the cursor image and download blob ops that replace the canvas 2D path, are specified in the separate change openspec/changes/hearth-bridge-ops (council ruling Q3).

## Milestones

1. Generator emits declarations and the drift check (JWG-001 .. JWG-003).
2. Ports attach at bootstrap; WebGL2, input, frame loop and audio routing (JWG-004 .. JWG-015).
3. Wasm-GC only loader and the exit-gate receipt (JWG-016 .. JWG-019).
