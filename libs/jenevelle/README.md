<p align="center">
  <img src="../../design/art/jenevelle/01-jenevelle-hero-emblem.png" alt="Jenevelle — MoonBit Web Runtime" width="360" />
</p>

# Jenevelle — `libs/jenevelle` (`hoskinson/jenevelle`)

Jenevelle is a MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`) web runtime with zero external `.mooncakes` dependencies. It provides curated WebIDL bindings, a live Wasm-GC DOM bridge, fault-injectable browser and network ports, a pure TEA `QueryCache`, transactional `IndexedDB` storage, an Elm Architecture runtime, SSR hydration, a typed router, a DevTools/MCP harness, and an accessible headless widget kit across `native`, `js`, and `wasm-gc`.

## Implementation Status

| Scope | Specification / Ledger | Status | Verification Evidence |
|---|---|---|---|
| **v1 Core Runtime & WebIDL** (`SWB-001`–`SWB-028`) | [selune-web](../../openspec/changes/selune-web/proposal.md) · [obligations.mars](obligations.mars) (`module Jenevelle`) | **Library implemented** | Byte-identical `.mbti` across `native`, `js`, and `wasm-gc`. `9/9` v1 `moon prove` pure-Int SMT kernels (default and machine-int). `12/12` live strict-CSP two-tab Chromium E2E suites (0 console, page, or CSP errors). MARS `obligations.mars` maps `28/28` behavioral EARS rows honestly as `status open` / `role gap`. |
| **v1 App Migration** (`games/selunecraft/src/browser/`) | [tasks.md](../../openspec/changes/selune-web/tasks.md) | **Pending follow-up** | App migration remains open until `games/selunecraft/src/browser/` migrates to Jenevelle. |
| **v2 Wasm-GC DOM Bridge** (`SWB2-001`–`SWB2-006`) | [selune-web-v2](../../openspec/changes/selune-web-v2/proposal.md) · [obligations_v2.mars](obligations_v2.mars) (`module JenevelleV2`) | **Implemented; checks passed** | Dual Wasm-GC artifacts (`app_fast` JS string builtins + `app_baseline` chunked UTF-16). Positive 104-op WebIDL allowlist codegen (rejecting tampered `@js` bodies fail-closed) + mandatory strict-integer `selune_abi_version` and SHA-256 ABI manifest digest (`selune_abi_digest_word`) pinned strictly to generated `ABI_MANIFEST_DIGEST` before start. Brotli `-q 11` JS glue `8,876` bytes (`<= 16,384` byte limit). Real first-DOM-commit 30+30 cold-load streaming vs buffered startup benchmarks in Chromium `158.0.8127.88` (all `<= 110%` of buffered baseline). Live strict-CSP Chromium tests pass for 8 UTF-16 edge strings, version/non-integer-version/digest/missing-export/override-bypass `AbiMismatch` rejection, wrong-MIME buffered fallback, denied-Wasm CSP `CspBlocked` (with narrowed CSP error matching), retained document-event target slot ownership transfer, and deterministic handle/listener/timer/rAF/microtask disposal. |
| **v2 Typed Networking** (`SWB2-007`–`SWB2-015`) | [selune-web-v2](../../openspec/changes/selune-web-v2/proposal.md) · [obligations_v2.mars](obligations_v2.mars) | **Implemented; checks passed** | `38/38` cross-target tests (`native`, `js`, `wasm-gc`). Live Chromium HTTP (17 checks: JSON/text/bytes, status/codec/transport errors, cancel, deadline, replayable GET retry, non-replayable POST no-retry, CORS/header/redirect policy denials, Fetch download progress, policy-gated XHR upload progress), live WebSocket (FIFO queues, heartbeat, reconnect without replay), and live Fetch SSE (split UTF-8/CRLF, `Last-Event-ID` resume, empty-ID reset, HTTP 204 stop). `EventSourceNative` supports `"message"` plus non-reserved declared `SseRequest.event_names`; requesting reserved `"open"` or `"error"` routes to `FetchStreamSse` under `AutoSelect` (or fallback) and fails closed with `UnsupportedCapability` when `NativeEventSource` is forced; arbitrary undeclared named events also require `FetchStreamSse`. |
| **v2 Query Cache** (`SWB2-016`–`SWB2-023`) | [selune-web-v2](../../openspec/changes/selune-web-v2/proposal.md) · [obligations_v2.mars](obligations_v2.mars) | **Implemented; checks passed** | `21/21` cross-target tests (`native`, `js`, `wasm-gc`). Pure MoonBit TEA reducer with zero JS FFI. Live Chromium tests wire `QueryCache` to `BrowserHttpPort` for shared single-flight deduplication, SWR refresh, tag/prefix invalidation, optimistic mutation rollback on HTTP 500, focus/visibility coalescing, and bounded eviction. |
| **v2 IndexedDB Storage** (`SWB2-024`–`SWB2-030`) | [selune-web-v2](../../openspec/changes/selune-web-v2/proposal.md) · [obligations_v2.mars](obligations_v2.mars) | **Implemented; checks passed** | `26/26` cross-target tests (`native`, `js`, `wasm-gc`). Live Chromium tests verify schema upgrades and migration rollback, atomic multi-store `ThenStep` transactions and abort rollback, duplicate-key secondary-index pagination (asc/desc), two-tab `versionchange`/`blocked`+cancel/`BroadcastChannel`/reconciliation/Web Locks, SHA-256 backup export and atomic revision-checked restore, and genuine offline full-page reload of one `8 MiB` `Blob` (`8,388,608` bytes) and one `8 MiB` `Uint8Array` (`8,388,608` bytes) with SHA-256 equality and 0 network hits. |
| **v5 3D PBR & Shaded Viewport** (`SWB5-*`) | [v5_render](v5_render/) · [v5_shader](v5_shader/) · [v5_postfx](v5_postfx/) | **Implemented** | `10` pure-MoonBit packages (`v5_proofs`, `v5_material`, `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, `v5_render`, `v5_browser`) with `8` dual-prelude proved pure-integer kernels, canonical WGSL/GLSL ES 3.00 emission, and strict-CSP content-addressed deferred manifests. |
| **v5 2D Parallax & Atmospheric Perspective** (`SWBP-001`–`SWBP-046`) | [jenevelle-parallax-2d](../../openspec/changes/jenevelle-parallax-2d/proposal.md) · [obligations_parallax.mars](../../openspec/changes/jenevelle-parallax-2d/obligations_parallax.mars) · [Guide](../../docs/JENEVELLE-PARALLAX-2D-GUIDE.md) | **Implemented; WebGL2 passed, HW WebGPU unknown** | Byte-identical `.mbti` on `native`, `js`, and `wasm-gc`. `24/24` dual-prelude `moon prove` goals (`v5_parallax_proofs`, `0` axioms/sorry). `5/5` Quint invariants, `5/5` witnesses, `5/5` diagonal single-fault mutants, and `3/3` behavioral negative controls. `loader-budget.mjs --with-browser` passed (`app_fast` `3,741` B, `app_baseline` `3,740` B, `0` parallax fetches on default 3D boot). Live Chromium WebGL2 (`RGBA16F` linear FBO + single sRGB display pass) and production `/app_fast` + `/app_baseline` routes passed. Real WGSL WebGPU pipeline ran on SwiftShader (`software_webgpu`, `SWBP-045` hardware WebGPU remains `unknown`). |
| **EffectUI Deferred Features** | [effectui-port-analysis.md](../../openspec/changes/selune-web/effectui-port-analysis.md) | **Deferred** | Drag/Drop and pointer capture, high-level Canvas/HtmlImages ports, `WaitForPaint`, `Head`, and `Locator`/`Story`/`Play`. |

## Package Layout

All packages produce byte-identical `pkg.generated.mbti` signatures across `native`, `js`, and `wasm-gc`. All `188/188` tests pass with `--frozen --deny-warn` on `native`, `js`, and `wasm-gc`.

| Package | Purpose | Tests / Proofs |
|---|---|---|
| [`proofs/`](proofs/) (`hoskinson/jenevelle/proofs`) | `14` pure-Int SMT kernels (`proof_enabled = true`): `9` v1 kernels in [`web_prove.mbt`](proofs/web_prove.mbt) and `5` v2 kernels in [`web_v2_prove.mbt`](proofs/web_v2_prove.mbt) (`advance_dom_slot_generation`, `grow_retry_delay`, `admit_charged_bytes`, `elapsed_for_cache`, `advance_storage_revision`), wired directly into production call sites in `src/`, `net/`, `query/`, and `idb/`. | **14/14** `moon prove` (default + `prelude_proof_machine_int`, `.mlw` audit `bad=0`, `user_axioms=0`, `5/5` v2 negative controls rejected) |
| [`idl/`](idl/jenevelle.webidl) | Curated WebIDL subset manifest covering DOM, Storage, EventTarget, Focus, Timers, Blob, Canvas handle, Audio, History, Location, MediaQuery, and Web Locks (`SWB-001`, `SWB-002`, `SWB-022`, `SWB2-002`). | Generator input |
| [`codegen/`](codegen/generator.mbt) (`hoskinson/jenevelle/codegen`) | Pure-MoonBit `.webidl` parser and transactional generator emitting target-split `src/web_api_js.mbt`, `src/web_api_other.mbt`, `src/web_api_wasm_gc.mbt`, `wasm_bridge/glue/abi_manifest.json`, and `wasm_bridge/glue/selune_wasm_gc_bridge.mjs` under an exclusive publish lock from a curated positive allowlist. | **13/13** tests (`native`, `js`, `wasm-gc`) |
| [`src/`](src/) (`hoskinson/jenevelle/src`) | Core runtime library: events and O(1) `MessageLog` (`types.mbt`), element-aware HTML/URL/CSP sink safety (`safety.mbt`), browser/storage/audio ports (`ports.mbt`), `Host` trait with `TestHost`/`BrowserHost`/`ModalStack` (`host.mbt`), keyed LIS `VNode[Msg]` reconciler (`vdom.mbt`), TEA `Runtime` (`runtime.mbt`), SSR `HtmlServer`/`Hydrator` (`ssr.mbt`), `RouteTable`/`BrowserRouter` (`router.mbt`), `ReplayLog`/`TestHarness`/`McpDevtoolsBridge` (`devtools.mbt`), and live Wasm-GC DOM bridge (`wasm_bridge.mbt`, `web_api_wasm_gc.mbt`). | **79/79** tests (`native`, `js`, `wasm-gc`) |
| [`wasm_bridge/`](wasm_bridge/) (`app_fast`, `app_baseline`, `glue/`) | Dual Wasm-GC browser artifacts (`app_fast` with `wasm:js-string` builtins and `app_baseline` with chunked UTF-16 fallback) plus static strict-CSP ESM glue (`selune_wasm_gc_bridge.mjs`, `8,876` bytes Brotli) and SHA-256-digested `abi_manifest.json`. | Built for `wasm-gc` + live Chromium verified |
| [`kit/`](kit/) (`hoskinson/jenevelle/kit`) | `8` accessible headless widget state machines with keyboard navigation, focus containment/restoration, and WAI-ARIA attributes (`Dialog`, `Popover`, `Menu`, `Tabs`, `Toast`, `Form`, `VirtualList`, `FocusTrap`). | **11/11** tests (`native`, `js`, `wasm-gc`) |
| [`net/`](net/) (`hoskinson/jenevelle/net`) | Typed `HttpPort`, `WebSocketPort`, and `SsePort` contracts, strict origin/credential/header/redirect policy, bounded retries and queues, deterministic `MockHttpPort`/`MockWebSocketPort`/`MockSsePort`, and thin JS host adapters (`net_js.mbt`). | **38/38** tests (`native`, `js`, `wasm-gc`) |
| [`query/`](query/) (`hoskinson/jenevelle/query`) | Pure-TEA `QueryCache[V]` reducer with canonical query keys, shared single-flight deduplication, monotonic `staleTime`/`gcTime` SWR and GC, exact/tag/prefix invalidation, optimistic mutation rollback, dependency gating, cursor pagination, focus/visibility coalescing, and bounded eviction. | **21/21** tests (`native`, `js`, `wasm-gc`) |
| [`idb/`](idb/) (`hoskinson/jenevelle/idb`) | Transactional `IndexedDbPort`, typed schema migrations, closed `TxPlan`/`ThenStep` execution (zero foreign awaits inside `IDBTransaction`), secondary-index range cursors, pure-MoonBit SHA-256 backup/restore, `BrowserIndexedDb` (`idb_js.mbt`), and deterministic `MockIndexedDbPort`. | **26/26** tests (`native`, `js`, `wasm-gc`) |
| [`browser_e2e/`](browser_e2e/) (`hoskinson/jenevelle/browser_e2e`) | JS ESM live browser harness combining v1 (`main.mbt`, `12/12` strict-CSP two-tab suites) and v2 (`v2_e2e.mbt` + `run_v2_e2e.mjs`, `9/9` strict-CSP suites including dual Wasm-GC startup benchmark, HTTP/WS/SSE, live `QueryCache`, two-tab `IndexedDB`, and offline `8 MiB` `Blob` + `8 MiB` `Uint8Array` full-page reload). | **12/12** v1 + **9/9** v2 suites passed in live Chromium `158.0.8127.88` (`0` errors) |
| [`bench/`](bench/main.mbt) (`hoskinson/jenevelle/bench`) | Reproducible `--target js --release` Node ESM and live Chromium microbenchmark suite with deterministic FNV-1a integrity checksums. | Reproducible Node ESM + Chromium harness |
| [`v5_proofs/`](v5_proofs/) .. [`v5_browser/`](v5_browser/) | Jenevelle v5 PBR materials, dual-backend WGSL/GLSL ES 3.00 shaders, lighting, IBL/PMREM, linear HDR post-processing, lookdev ROI metrics, hardware WebGPU qualification, frame authority, and deferred strict-CSP browser shell. | Multi-target (`native`, `js`, `wasm-gc`) + dual-prelude `v5_proofs` |
| [`v5_parallax_proofs/`](v5_parallax_proofs/) (`hoskinson/jenevelle/v5_parallax_proofs`) | `7` pure-Int SMT kernels (`proof_enabled = true`) for Euclidean floor phase, strip divisibility, overflow-safe strip offsets, inclusive chunk windows, capacity bounds, and foreground margin policy, called directly by `v5_parallax/`. | **24/24** `moon prove` (default + `prelude_proof_machine_int`, `0` axioms/sorry) + **4/4** tests x 3 targets |
| [`v5_parallax/`](v5_parallax/) & [`js_export/`](v5_parallax/js_export/) | Multi-plane 2D parallax planner (`BigInt` rationals, `O(old + new)` bounded chunk pools, sparse props, depth-coupled zoom with invariant pivot), linear atmospheric perspective haze (1px sky LUT, half-open alpha bounds, atlas `ScreenRow`, gameplay bypass), linear WGSL/GLSL layer + single-encode display shaders, byte-verified evidence gate, and deferred ESM bridge (`parallax-2d-bridge.mjs`). See [JENEVELLE-PARALLAX-2D-GUIDE.md](../../docs/JENEVELLE-PARALLAX-2D-GUIDE.md). | **9/9** tests x 3 targets + live Chromium WebGL2, Dawn WebGPU pipeline, and `/app_fast` + `/app_baseline` routes |

## Audited JS Adapter Boundaries

All domain logic runs in pure MoonBit. Target-private JS adapters (`src/web_api_js.mbt`, `wasm_bridge/glue/selune_wasm_gc_bridge.mjs`, `net/net_js.mbt`, `idb/idb_js.mbt`) remain strict-CSP static ES modules with zero `eval`, zero `new Function`, and zero inline scripts:
- **Wasm-GC bridge (`selune_wasm_gc_bridge.mjs`):** Performs standalone Wasm-GC and `wasm:js-string` execution probes, enforces mandatory strict-integer `selune_abi_version` (`2`) and 256-bit SHA-256 `selune_abi_digest_word` manifest verification before start, tracks generation-tagged handles with host slot ownership transfer on retain and fail-closed retirement, clears active timers/rAFs and guards microtasks on `dispose()`, and supports streaming instantiation with buffered fallback.
- **Networking (`net_js.mbt`):** Encapsulates Fetch, policy-gated same-origin XHR upload progress, WebSocket, Fetch SSE (`FetchStreamSse`), and native `EventSource` (`EventSourceNative`) behind callback and `AbortHandle` boundaries. On `EventSourceNative`, unnamed `"message"` events use `onmessage` and explicitly declared non-reserved `SseRequest.event_names` use `addEventListener` (all listeners are detached and `es.close()` is called on error or abort). Reserved lifecycle names (`"open"`, `"error"`) are never silently dropped: `AutoSelect` (or `NativeEventSource` with `allow_fetch_fallback=true`) automatically selects `FetchStreamSse`, while forced `NativeEventSource` (`allow_fetch_fallback=false`) fails closed with `UnsupportedCapability`; arbitrary server-discovered (undeclared) named SSE events also require `FetchStreamSse` because browser `EventSource` has no wildcard event API.
- **IndexedDB (`idb_js.mbt`):** Executes all dependent `ThenStep` continuations synchronously inside native `onsuccess` callbacks with zero foreign `await` inside any `IDBTransaction`, and runs `Blob` readbacks, `StorageManager` calls, and Web Locks strictly outside transactions.

## Architecture & Upstream Attribution

Jenevelle (`libs/jenevelle`) is an **MIT-attributed architectural port and MoonBit reimplementation** of the core web runtime patterns of **[Effect UI](https://github.com/Effect-TS/ui)** (`Effect-TS/ui`, commit `1b89db4f3f99ea4996fc6b5065a0c3a25c728fad`, MIT License — Copyright (c) 2023 Effectful Technologies Inc).

Key design choices documented in [effectui-port-analysis.md](../../openspec/changes/selune-web/effectui-port-analysis.md):
- Non-generic `Host` trait over an opaque, host-scoped, generation-tagged `NodeId` arena.
- `js` and explicit-bootstrap `wasm-gc` as live browser runtimes, with `native` and headless `wasm-gc` exposing byte-identical `.mbti` public interfaces.
- Callback and `AbortHandle` async FFI keeping JS `Promise`s strictly inside target-private adapters.

## Specifications & Traceability

- **v1 OpenSpec & EARS manifest (`SWB-001`–`SWB-028`):** `../../openspec/changes/selune-web/` ([proposal.md](../../openspec/changes/selune-web/proposal.md), [requirements.json](../../openspec/changes/selune-web/requirements.json), [tasks.md](../../openspec/changes/selune-web/tasks.md))
- **v2 OpenSpec & EARS manifest (`SWB2-001`–`SWB2-030`):** `../../openspec/changes/selune-web-v2/` ([proposal.md](../../openspec/changes/selune-web-v2/proposal.md), [requirements.json](../../openspec/changes/selune-web-v2/requirements.json), [tasks.md](../../openspec/changes/selune-web-v2/tasks.md)) — OpenSpec strict validation clean (`valid: true`, `0` issues).
- **2D Parallax OpenSpec, EARS manifest & guide (`SWBP-001`–`SWBP-046`):** `../../openspec/changes/jenevelle-parallax-2d/` ([proposal.md](../../openspec/changes/jenevelle-parallax-2d/proposal.md), [design.md](../../openspec/changes/jenevelle-parallax-2d/design.md), [requirements.json](../../openspec/changes/jenevelle-parallax-2d/requirements.json), [obligations_parallax.mars](../../openspec/changes/jenevelle-parallax-2d/obligations_parallax.mars)), [JENEVELLE-PARALLAX-2D-GUIDE.md](../../docs/JENEVELLE-PARALLAX-2D-GUIDE.md).
- **MARS obligation ledgers** (checked by `mars1 1.1.0`, which accepts `mars 1.0` and `mars 1.1`):
  - v1: [obligations.mars](obligations.mars) (`module Jenevelle`, `38` rows: `1` constants block, `9/9` proved `x-moonprove` pure-Int arithmetic kernels, and `28` behavioral EARS rows tracked honestly as `status open` / `role gap`).
  - v2: [obligations_v2.mars](obligations_v2.mars) (`module JenevelleV2`, `35` rows: `5/5` proved `x-moonprove` pure-Int arithmetic kernels and `30/30` mapped v2 behavioral EARS rows tracked honestly as `status open` / `role gap`, with `mars check` `diagnostics=0`, `coverage=30/30`, and `audit: OK JenevelleV2`).
- **In-source SMT kernels (`moon prove`):** [proofs/web_prove.mbt](proofs/web_prove.mbt) (`9` v1 goals) and [proofs/web_v2_prove.mbt](proofs/web_v2_prove.mbt) (`5` v2 goals) — `14/14` goals proved on default and `prelude_proof_machine_int` preludes with `.mlw` audit `bad=0` and `user_axioms=0`.

## Multi-Cell Bootstrap Integration

Multi-cell Jenevelle work sessions initialize through [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md) on MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`):

- **Preflight & Dreamscape:** Checks RC3 dependencies via `./bin/selune doctor --strict-tier 1 --json`, verifies the 16 GiB Dreamscape ramdisk ([`libs/ramdisk/README.md`](../ramdisk/README.md)), and probes Dreamscape workspaces (including `ws-jenevelle`), DBOS, and `$CELLS_ROOT/registry.db` read-only (`mode=ro`, `PRAGMA quick_check`) while respecting the Dreamscape v0.3 cutover guard (`format_version.v030.marker`).
- **Observe-only DBOS & offline planning:** Keeps DBOS observe-only during startup and plans offline test invocations with [`./bin/selune dbos plan`](../dbos/README.md) (for example, `./bin/selune dbos plan test jenevelle "$(git rev-parse HEAD)" run_1`).

## Verification Commands

```bash
# OpenSpec strict validation (from repo root)
npx -y @fission-ai/openspec@2.2.0 validate selune-web-v2 --strict --json

# MARS check, coverage, and audit (from repo root)
./bin/selune mars check libs/jenevelle/obligations_v2.mars --fresh
./bin/selune mars coverage libs/jenevelle/obligations_v2.mars
./bin/selune mars audit libs/jenevelle/obligations_v2.mars

# Regenerate v1 and v2 WebIDL outputs (from libs/jenevelle)
moon run --frozen --target js codegen/cli -- --all

# Dual-prelude SMT proofs (14/14 goals) and .mlw audit (from libs/jenevelle)
moon prove --frozen --deny-warn proofs
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" \
  moon prove --frozen --deny-warn proofs

# Multi-target checks, tests (155/155 x 3), and .mbti parity (from libs/jenevelle)
for t in native js wasm-gc; do
  moon check --frozen --deny-warn --target "$t"
  moon test --frozen --deny-warn --target "$t"
done
for pkg in proofs codegen src kit net query idb wasm_bridge/app_fast wasm_bridge/app_baseline browser_e2e; do
  for t in native js wasm-gc; do
    moon info --frozen --target "$t" "$pkg"
  done
done

# Build browser artifacts and run live strict-CSP Chromium E2E (9/9 v2 + 12/12 v1 suites)
moon build --frozen --deny-warn --target js --release browser_e2e
moon build --frozen --deny-warn --target wasm-gc --release wasm_bridge/app_fast
moon build --frozen --deny-warn --target wasm-gc --release wasm_bridge/app_baseline
node browser_e2e/run_v2_e2e.mjs

# Verify Jenevelle 2D Parallax proofs, cross-target tests, Quint model, and 46-requirement sweep
moon prove --frozen --deny-warn v5_parallax_proofs
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" \
  moon prove --frozen --deny-warn v5_parallax_proofs
for t in native js wasm-gc; do
  moon test --frozen --deny-warn --target "$t" v5_parallax_proofs v5_parallax
done
(cd ../.. && bash spec/jenevelle_parallax/run_parallax_quint.sh)
(cd ../.. && bash tools/jenevelle-v5-qa/parallax/run_acceptance_sweep.sh)
```

## Turnkey Browser Runtime (`libs/jenevelle/runtime`)

`libs/jenevelle/runtime/` ships a zero-dependency WebGL2 GPU runtime (`JenevelleRuntime`) for Jenevelle v5 scenes. Every module uses static ES imports with zero `fetch()`, `eval()`, `new Function()`, or dynamic `import()`. Apps run unchanged under strict CSP (`default-src 'self'`, `img-src 'self'`) and inside offline `file://` demos bundled by `bundle_file_demo.mjs`.

| Module | Role |
|---|---|
| [`runtime/math.mjs`](runtime/math.mjs) | Column-major `mat4` / `normalMat3` transforms, AABB screen projection, IEEE-754 binary16 packing (`float32ToFloat16Array`), sRGB lookup tables, canonical rational formatting (`toRationalStr`), and a pure-JS FIPS 180-4 `sha256Hex` fallback when `crypto.subtle` is absent on `file://`. |
| [`runtime/gltf-pbr.mjs`](runtime/gltf-pbr.mjs) | glTF 2.0 `.glb` binary parser and WebGL2 uploader (`parseAndUploadGlb`). Decodes embedded PNG/JPEG/WebP textures via `createImageBitmap(Blob)` under `img-src 'self'`, uploads sRGB color/emissive maps and linear PBR data maps with mipmaps and up to 8x anisotropy, extracts `KHR_materials_emissive_strength`, `KHR_materials_clearcoat`, `KHR_materials_transmission`, `KHR_materials_volume`, and `KHR_materials_ior`, and computes articulated node hierarchies (`computeModelWorldMatrices`). |
| [`runtime/ibl-pmrem.mjs`](runtime/ibl-pmrem.mjs) | Split-Sum GGX BRDF LUT (`64x64` `RGBA16F`), GPU-prefiltered `256px` 8-mip specular PMREM cubemap (`maxMip = 7`, `LINEAR_MIPMAP_LINEAR`) for the high-contrast `STUDIO_ROOM_IBL` profile or custom equirectangular HDR buffers (`createEquirectIbl`), and L2 Spherical Harmonics diffuse irradiance. |
| [`runtime/postfx-bloom-agx.mjs`](runtime/postfx-bloom-agx.mjs) | 4x MSAA `RGBA16F` linear HDR renderbuffer with `DEPTH24_STENCIL8` (clamped to `MAX_SAMPLES` with fallback), 4-level multi-mip HDR bloom pyramid (`threshold: 1.05`, `intensity: 0.24`, firefly clamp `<= 6.0`), exact `v5_postfx` AgX / ACESFilmic / Neutral tonemappers, radial vignette, single IEC 61966-2-1 sRGB OETF, post-tonemap FXAA 3.11 (enabled by default), and 1-LSB spatial dither. |
| [`runtime/flow-system.mjs`](runtime/flow-system.mjs) | `JenevelleFlowSystem` GPU renderer for premultiplied-alpha conduits (quadratic Bezier and Catmull-Rom Bishop-frame tubes), capsule packets with tapered trails, pulse rings, and atmospheric motes, all bounded by a hue-preserving soft-shoulder HDR cap (`<= 2.2`) with optional planar-reflection clipping (`clipPlaneY`). |
| [`runtime/camera-controller.mjs`](runtime/camera-controller.mjs) | `JenevelleOrbitController` providing critically damped orbit yaw/pitch, camera-space pan, exponential dolly zoom, eased focus moves (`setTargetPose`), `update(dt)`, instant `snap()`, and optional DOM pointer/wheel bindings. |
| [`runtime/jenevelle-runtime.mjs`](runtime/jenevelle-runtime.mjs) · [`runtime/index.mjs`](runtime/index.mjs) | `JenevelleRuntime` entry class combining HiDPI `pixelRatio` sizing and full multi-FBO `resize(w, h, dpr)`, Cook-Torrance GGX PBR, screen-space mipped transmission and `KHR_materials_volume` absorption, a depth/view-normal prepass feeding bilateral-denoised GTAO on indirect light only, an auto-fitted `2048x2048` PCSS directional shadow map, half-res Fresnel planar floor reflections over a zero-edge obsidian ground, 3D atmospheric depth haze with optional `splitX`, `setEnvironmentEquirect()`, MoonBit `v5_parallax` UBO interop, honest WebGPU probing (`probeWebGpu`), and `getDiagnostics()`. |

```js
import { JenevelleOrbitController, JenevelleRuntime } from "./libs/jenevelle/runtime/index.mjs";

const runtime = JenevelleRuntime.create(canvas, {
  width: 1280,
  height: 720,
  pixelRatio: Math.min(window.devicePixelRatio || 1, 2),
  msaaSamples: 4,
  gtao: { enabled: true, radius: 0.55, intensity: 1.15, bias: 0.025 },
  bloom: { enabled: true, threshold: 1.05, knee: 0.35, intensity: 0.24 },
  tonemap: "AgX",
  fxaa: true,
  shadows: { enabled: true, size: 2048 },
  floor: { enabled: true, planarReflection: true, roughness: 0.18 },
});

const orbit = new JenevelleOrbitController({ position: [3.2, 2.4, 4.8], target: [0, 0.9, 0] });
await runtime.uploadGlb("hero", glbUint8Array);
runtime.renderFrame({
  camera: orbit.update(1 / 60),
  meshes: [{ model: "hero" }],
  haze: { enabled: false, strength: 0.0, splitX: -1.0, near: 6.0, far: 26.0 },
  time: 1.0,
});
```

```bash
# Live strict-CSP Chromium + offline file:// bundler verification (0 console/CSP/GL errors)
systemd-run --user --scope -q -p MemoryMax=6G -p MemorySwapMax=2G -- \
  node libs/jenevelle/runtime/test_runtime_chromium.mjs
```
