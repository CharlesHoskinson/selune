# Hearth bridge ops (ABI v4 candidate)

## Why

Hearth, the MoonBit port of Bevy v0.20.1, runs on wasm-gc through the Jenevelle bridge. ABI v3 (`selune.web.v3`, 123 operations, `libs/jenevelle/wasm_bridge/glue/abi_v3_manifest.json`) lacks ops that the nine hearth-* changes list in their design.md "Bridge gap" tables: uniform buffers, multiple render targets, instanced indexed draws, samplers, raster state, 3D textures, mipmaps, readback, wheel and focus input, clocks, timers, console, fetch, storage, clipboard, randomness, PCM audio, gamepads, cursor images and downloads, among others. Council ruling Q3 (/home/charl/code/selune-cells-bevy/run/council/DECISIONS.md) puts these ops into this separate change, WebGL2 slice first, and keeps the wiring change jenevelle-wasm-gc-wiring to the existing v3 ops. Council ruling Q4 drops canvas 2D and keeps the ABI v3 digest unchanged; the cursor image and download blob ops here replace the canvas 2D path.

## What changes

A new op set, the ABI v4 candidate, with its own allowlist, manifest, glue and digest. ABI v3 is not edited. One EARS requirement per op group, in the order of ruling Q3.

| Capability | EARS ids | Delivery |
| --- | --- | --- |
| webgl2-slice | HBR-001 .. HBR-013 | uniform buffers, render targets, instanced indexed draws, samplers, raster state, 3D and array textures, texture storage and mipmaps (incl. `gl_generate_mipmap`), readback and fences, capability probes (incl. WEBGL_polygon_mode), compressed textures, multisampled renderbuffers, timer queries, shader diagnostics |
| host-slice | HBR-014 .. HBR-019 | wheel, window focus, fullscreen, monotonic and wall clocks, host timer, console |
| web-services | HBR-020 .. HBR-027 | fetch, local storage, clipboard text, crypto random bytes, PCM audio, gamepad polling, cursor image (PNG data URL), download blob |
| platform-extras | HBR-028 .. HBR-038 | pointer identity and pressure, IME composition, accessibility mirror, local fonts, navigator information, error stack, document title, display metrics, screen details, page visibility, file drop |

Ledger: `libs/hearth/obligations_bridge_ops.mars` (module HearthBridgeOps, 38 open rows). Gap map: `gap-map.tsv` with its check `checks/gap_map_check.mjs` (design.md "Gap map").

## Non-goals

- WebGPU as a second browser backend: deferred to its own change (ruling Q3).
- Native hosts (GPU, window, threads, file watching, HTTP, audio device, clipboard, encoders, Android): not Jenevelle browser ops.
- Canvas 2D (ruling Q4).
- Any change to ABI v3, its manifest, glue or digest.
- A rumble op (`gamepad_vibrate`): exceeds Bevy web parity; owner decision (design.md F2).

## Milestones

1. WebGL2 slice (HBR-001 .. HBR-013) in the candidate allowlist, manifest and glue, with a headless Chromium receipt.
2. Host slice (HBR-014 .. HBR-019).
3. Web services (HBR-020 .. HBR-027).
4. Platform extras (HBR-028 .. HBR-038).
5. Owner decision to promote the candidate to ABI v4 and fix its module name and digest.
