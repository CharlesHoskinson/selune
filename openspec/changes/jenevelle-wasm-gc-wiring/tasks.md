# Tasks: Jenevelle Wasm-GC wiring

## 1. Spec

- [x] Write requirements JWG-001 .. JWG-019 in `requirements.json` and `specs/jenevelle-wasm-gc/spec.md`.
- [x] Lint: factory EARS linter `--openspec --require-ids --json` on spec.md gives 19 requirements, 0 defects, equal to the manifest length 19; `drwatt --root openspec/changes/jenevelle-wasm-gc-wiring validate` gives `Validated 19 requirements.`; `./bin/selune mars check libs/jenevelle/obligations_wasm_gc.mars` gives `OK module=JenevelleWasmGcWiring rows=19 diagnostics=0 stale_sources=0` (receipt run/receipts/W1-01-WIRING-SPEC.json).
- [x] After council ruling Q4: factory EARS linter `--openspec --require-ids` on spec.md gives 17 requirements (the linter counts only `## ADDED Requirements`; the 2 headings under `## REMOVED Requirements` are not counted), 0 defects, equal to the manifest length 17; `drwatt --root openspec/changes/jenevelle-wasm-gc-wiring validate` gives `Validated 17 requirements.`; `./bin/selune mars check libs/jenevelle/obligations_wasm_gc.mars --fresh` gives `OK module=JenevelleWasmGcWiring rows=17 diagnostics=0 stale_sources=0` (receipt run/receipts/W4-HBR-BRIDGE.json).
- [x] Owner ruling on canvas 2D (JWG-008) and the ABI digest change: Council ruling Q4, /home/charl/code/selune-cells-bevy/run/council/DECISIONS.md. JWG-008 and JWG-009 are removed (spec.md `## REMOVED Requirements`); the ABI v3 digest stays unchanged.

## 2. Generator

- [ ] [JWG-001](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-001-generated-v3-import-declarations) Emit MoonBit Wasm-GC declarations from `abi_v3_allowlist()` in `libs/jenevelle/codegen/abi_v3.mbt`; add a `--abi-v3` output path in `codegen/cli/main.mbt`.
- [ ] [JWG-002](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-002-declaration-drift-refusal) Regenerate-and-compare check.
- [ ] [JWG-003](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-003-generated-import-ownership) Move the 12 OPFS imports into generated files; scan for hand-written `selune.web.v3` imports.

## 3. Ports

- [ ] [JWG-004](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-004-explicit-bootstrap-attachment) Build `GlHostBridge` and `WasmAudioV3Bridge` from generated imports in the explicit bootstrap.
- [ ] [JWG-005](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-005-webgl2-operation-routing) Route each WebGL2 port call; compare traces with the JS target.
- [ ] [JWG-006](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-006-arena-texture-upload) Arena texture upload.
- [ ] [JWG-007](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-007-single-upload-per-presented-frame) Present a CPU framebuffer with one upload.
- [ ] [JWG-010](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-010-frame-loop-scheduling) Frame loop through `raf_request`.
- [ ] [JWG-011](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-011-frame-loop-stop) Stop through `raf_cancel`.
- [ ] [JWG-012](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-012-keyboard-delivery) Key listener delivery.
- [ ] [JWG-013](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-013-pointer-delivery) Pointer listener delivery.
- [ ] [JWG-014](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-014-arena-audio-decode) Arena audio decode.
- [ ] [JWG-015](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-015-sample-playback) Buffer source playback.

## 4. Loader and exit gate

- [ ] [JWG-016](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-016-wasm-gc-only-loader) Wasm-GC only loader from `emit_abi_v3_loader_mjs`.
- [ ] [JWG-017](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-017-wasm-gc-frame-loop-exit-gate) Fixture module, `scripts/verify-wasm-gc-wiring.mjs`, headless Chromium receipt.
- [ ] [JWG-018](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-018-fixture-key-response) Injected key press changes the frame.
- [ ] [JWG-019](specs/jenevelle-wasm-gc/spec.md#requirement-jwg-019-javascript-fallback-detection) Fallback detection.
- [ ] Run SWB3-001, SWB3-002, SWB3-004, SWB3-020 and SWB3-070 on the wired build as regression gates.
