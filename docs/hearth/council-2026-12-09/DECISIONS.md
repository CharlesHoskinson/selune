# Council decisions: Hearth owner questions (2026-12-09)

Council: three blinded seats from three model families (OpenAI GPT-6.2 Sol high via codex exec, xAI Grok 4.7 xhigh in its herdr pane, Meta Muse Wonder high in its herdr pane). Packet: QUESTIONS.md sha256 1a1a3216..., HTD-QUESTIONS.md sha256 a2adc67a.... Seat outputs: seat-codex.jsonl, seat-grok.jsonl, seat-muse.jsonl. 52 questions; majority on 46; the other 6 resolved below by lead synthesis where all seats describe the same behaviour (marked).
Rule applied: the owner asked the council to answer all questions; the lead adopts the majority (or the synthesis) as the ruling and records every dissent. Advisory council per the council skill; merge and release stay with the owner.

## Q1/EXC-HAS-001
**Ruling:** accept (grok, muse)

Accept. Android APK reads through AAssetManager are out of scope. Native uses the file reader. An Android target would be a later C cross-compile.

- codex: [reject] Add an Android-native requirement for the default APK asset reader via the NDK AAssetManager. Match asset and metadata reads, directory behavior and no watcher. Probe native cross-build and APK loading. Evidence: tree/openspec/changes/hearth-assets/proposal.md:47; ../../inputs/bevy-v0.20.1/crates/bevy_asset/src/io/android.rs:9
- grok: [accept] Accept. Android APK reads through AAssetManager are out of scope. Native uses the file reader. An Android target would be a later C cross-compile. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-assets/proposal.md:47
- muse: [accept] Accept Android AAssetManager reader exception scoped to current targets; revive as requirement if an Android target is ever added. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-assets/proposal.md:47

## Q1/EXC-HEA-001
**Ruling:** accept (grok, muse)

Accept. Hot patch of running code is not ported. The substitute is a rebuild, a scene snapshot, a restart, and one HotPatched-equivalent message.

- codex: [modify] Require compatible system code to hot-swap at a schedule boundary, preserve the live world and system state, refresh cached dispatch, and emit one HotPatched-equivalent message per applied patch. Evidence: tree/openspec/changes/hearth-ecs-data/proposal.md:55; ../../inputs/bevy-v0.20.1/crates/bevy_ecs/src/lib.rs:138
- grok: [accept] Accept. Hot patch of running code is not ported. The substitute is a rebuild, a scene snapshot, a restart, and one HotPatched-equivalent message. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-data/proposal.md:55
- muse: [accept] Accept wasm-gc+native exception for in-place hot-patching; keep reload-driver substitute and HotPatched-equivalent message as requirements. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-data/proposal.md:55

## Q1/EXC-HEA-002
**Ruling:** accept (codex, grok, muse)

Limit the exception to recovery and lock poisoning after fatal MoonBit panic or trap. Require scope restoration, cleanup and error propagation for raised errors. Preserve the HEA-227 lock interface.

- codex: [accept] Limit the exception to recovery and lock poisoning after fatal MoonBit panic or trap. Require scope restoration, cleanup and error propagation for raised errors. Preserve the HEA-227 lock interface. Evidence: tree/openspec/changes/hearth-ecs-data/proposal.md:56; receipts/W2-01-ECS-DATA.json:69
- grok: [accept] Accept. A MoonBit panic is not caught, so scope restore and lock poisoning after a panic are not observable. A raised error still restores scope state. Locks use the no_std fallback. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-data/proposal.md:56
- muse: [accept] Accept panic-recovery/poisoning exception; require error-based scope restore (HEA-110) and no_std lock fallback (HEA-227). Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-data/proposal.md:56

## Q1/EXC-HEA-003
**Ruling:** modify (codex, grok, muse)

Scope the browser exception to cross-thread blocking on the main thread. Require immediate completions and cooperative waits that yield to the browser. Keep native barrier, channel and block_on parity open pending the C FFI probe.

- codex: [modify] Scope the browser exception to cross-thread blocking on the main thread. Require immediate completions and cooperative waits that yield to the browser. Keep native barrier, channel and block_on parity open pending the C FFI probe. Evidence: tree/openspec/changes/hearth-ecs-data/proposal.md:57; /home/charl/.moon/lib/core/async/integration.mbt:49
- grok: [modify] Accept the wasm-gc half now: cooperative tasks on one thread, worker ops for cross-worker bytes, typed error if block_on cannot finish. Hold the native half until the C FFI thread and GC probe. Accept native only if that probe fails. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-data/proposal.md:57
- muse: [modify] Modify: accept wasm-gc half; native half conditional pending a C-FFI OS-thread probe of MoonBit+GC. Write probe requirement and deadline before native exception stands. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-data/proposal.md:57

## Q1/EXC-HEB-001
**Ruling:** modify (codex, grok, muse)

Specify Bevy's single-threaded executor and task pool on wasm-gc. Keep native concurrent systems, parallel queries and pool lifecycle requirements pending the C FFI probe. Scope any native exception to measured failures.

- codex: [modify] Specify Bevy's single-threaded executor and task pool on wasm-gc. Keep native concurrent systems, parallel queries and pool lifecycle requirements pending the C FFI probe. Scope any native exception to measured failures. Evidence: tree/openspec/changes/hearth-ecs-exec/proposal.md:49; ../../inputs/bevy-v0.20.1/crates/bevy_tasks/src/lib.rs:21
- grok: [modify] Accept on wasm-gc: every executor and task pool runs on one thread with the same order, skip, and output. On native, keep multi-thread behaviour required until a C FFI thread and GC probe fails. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:49
- muse: [modify] Modify: accept wasm-gc single-thread pool (Bevy does same); native exception only after failed C-FFI thread probe incl. callbacks, names, stack sizes and GC safety. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:49

## Q1/EXC-HEB-002
**Ruling:** modify (synthesis of codex reject + muse modify; grok modify)

Require opt-in host stack capture at error creation and in the panic report: native through the C host, wasm-gc through JS Error.stack via the bridge, filtered like Bevy (default filtering, full mode). SourceLoc plus the context chain is the fallback when the host reports none.

- codex: [reject] Require opt-in native stack capture at error creation and panic reporting through the C host, with default filtering and full mode. Match Bevy's browser diagnostic path and retain source locations and error context. Evidence: tree/openspec/changes/hearth-ecs-exec/proposal.md:50; /home/charl/.moon/lib/runtime/backtrace.c:169; ../../inputs/bevy-v0.20.1/crates/bevy_ecs/src/error/bevy_error.rs:208
- grok: [modify] Accept SourceLoc plus the context chain as the portable error record on both targets. On native, an optional C FFI backtrace may fill that same field later. Do not block the port on it. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:50
- muse: [modify] Modify: require host stack capture (native backtrace via C FFI, JS Error.stack via bridge) filtered like Bevy; SourceLoc+context chain only as documented fallback when host reports none. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:50

## Q1/EXC-HEB-003
**Ruling:** accept (codex, grok, muse)

Limit the exception to catching fatal MoonBit panics in systems and commands. Route explicit recoverable panic errors through the Bevy-style handler. Continue when the handler returns and preserve fatal default handling.

- codex: [accept] Limit the exception to catching fatal MoonBit panics in systems and commands. Route explicit recoverable panic errors through the Bevy-style handler. Continue when the handler returns and preserve fatal default handling. Evidence: tree/openspec/changes/hearth-ecs-exec/proposal.md:51; receipts/W2-01-ECS-DATA.json:69; ../../inputs/bevy-v0.20.1/crates/bevy_ecs/src/world/command_queue.rs:139
- grok: [accept] Accept. Fallible systems and commands raise, and the error handler runs. A panic stops the app. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:51
- muse: [accept] Accept catch-unwind exception; require raise-based fallible systems/commands routed to same error handler, panic stops app. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:51

## Q1/EXC-HEB-004
**Ruling:** accept (grok, muse)

Accept. System bodies are not patched in a running process. Reload rebuilds the module and keeps world state through scene serialization.

- codex: [modify] Use the HEA hot-swap mechanism for app and schedule integration. Require the next eligible run to use the patched body in the same app. Specify rebuild and restart as a separate development workflow. Evidence: tree/openspec/changes/hearth-ecs-exec/proposal.md:52; ../../inputs/bevy-v0.20.1/crates/bevy_app/src/hotpatch.rs:24
- grok: [accept] Accept. System bodies are not patched in a running process. Reload rebuilds the module and keeps world state through scene serialization. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:52
- muse: [accept] Accept subsecond hot-patch exception, consolidated with EXC-HEA-001; require rebuild/reload with scene-serialized world state and restart notice. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-ecs-exec/proposal.md:52

## Q1/EXC-HRN-001
**Ruling:** modify (all three converge)

wasm-gc: the render sub-app runs after the main update in the same frame with identical frame output (no exception needed: Bevy does the same on wasm32). Native: pipelined rendering stays required, subject to the native thread probe (see Q2).

- codex: [reject] Require same-frame sequential render-sub-app execution on wasm-gc. Require the pipelined render schedule on native where Bevy enables it, including the frame handoff and synchronization. Evidence: tree/openspec/changes/hearth-render-core/proposal.md:36; ../../inputs/bevy-v0.20.1/crates/bevy_render/src/lib.rs:68
- grok: [accept] Accept for wasm-gc. The render sub-app runs after the main update in the same frame. Native pipelined rendering stays in scope, subject to the thread probe. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:36
- muse: [accept] Accept wasm-gc pipelined-rendering thread exception; require same-frame sequential render sub-app (HRN-001) with identical frame output. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:36

## Q1/EXC-HRN-002
**Ruling:** reject as exception (codex, muse; grok accept describes the same fallback)

Write capability-gated requirements: compute paths where the device supports them; on WebGL2 the Bevy CPU paths (CPU batching and frustum culling, full uploads, mip generation through a gl_generate_mipmap bridge op) with the same rendered output. Only GPU residency or performance may stay an exception.

- codex: [reject] Write capability-gated compute requirements plus Bevy's WebGL2 CPU batching and frustum-culling paths. Specify browser sparse uploads and mip behavior against Bevy traces. Admit generateMipmap only if it matches a required result. Evidence: tree/openspec/changes/hearth-render-core/proposal.md:37; ../../inputs/bevy-v0.20.1/crates/bevy_render/src/batching/gpu_preprocessing.rs:110; tree/openspec/changes/hearth-render-core/specs/core-pipeline/spec.md:413
- grok: [accept] Accept on wasm-gc. GPU preprocessing, occlusion culling, compute mips, and sparse scatter use Bevy's CPU and full-upload paths. Native keeps the compute paths. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:37
- muse: [reject] Reject as parity exception: write requirements for Bevy WebGL2 CPU paths (CPU batching/culling, full uploads, gl_generate_mipmap bridge op) with same rendered output; exception only for GPU residency/performance. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:37

## Q1/EXC-HRN-003
**Ruling:** reject as exception (codex, muse)

Write requirements for the storage-buffer and bindless paths on devices that pass Bevy's feature and limit checks, and for Bevy's WebGL2 fallbacks (OIT plugin absent with the warning, uniform batched arrays, non-bindless material groups).

- codex: [reject] Require storage and bindless paths on devices that satisfy Bevy's feature and limit checks. Specify the OIT warning and skip, uniform-buffer batches and non-bindless material groups for WebGL2. Evidence: tree/openspec/changes/hearth-render-core/proposal.md:38; tree/openspec/changes/hearth-render-core/specs/core-pipeline/spec.md:367
- grok: [accept] Accept on wasm-gc. No order-independent transparency, bindless slabs, or storage-buffer arrays. Use Bevy's uniform and non-bindless fallbacks. Native keeps storage buffers. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:38
- muse: [reject] Reject as parity exception: write requirements for Bevy fallbacks (OIT plugin absent+warning HRN-201, uniform batched arrays, non-bindless groups) as the wasm-gc behaviour. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:38

## Q1/EXC-HRN-004
**Ruling:** reject as exception (codex, muse)

Write feature-gated Where-clause requirements: mesh and task draws, ray-tracing bindings, indirect-count draws and raw Vulkan hooks run where the device reports the feature (raw Vulkan on native Vulkan only); the wasm-gc device reports them absent so they are never issued, as in Bevy.

- codex: [reject] Gate mesh/task draws, acceleration-structure bindings and indirect-count draws on Bevy's device capabilities. Gate raw Vulkan hooks on native Vulkan. Specify Bevy's unavailable behavior for each, including on WebGL2. Evidence: tree/openspec/changes/hearth-render-core/proposal.md:39; ../../inputs/bevy-v0.20.1/crates/bevy_render/src/renderer/raw_vulkan_init.rs:10
- grok: [accept] Accept on wasm-gc. Mesh and task draws, ray-tracing bindings, raw Vulkan hooks, and multi-draw-indirect-count stay behind device-feature gates and are not issued. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:39
- muse: [reject] Reject as parity exception: write feature-gated Where-clause requirements; wasm-gc device reports mesh/task, ray-tracing, raw-Vulkan and indirect-count features absent so calls are never issued, as in Bevy. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:39

## Q1/EXC-HRN-005
**Ruling:** reject as exception (lead synthesis of a three-way split; all seats describe the same behaviour)

Write winit-Web parity requirements: on wasm-gc each window operation the browser cannot perform (minimise, maximise, drag, position, window level, video mode, extra OS windows) is accepted, logged once and leaves the canvas unchanged; fullscreen modes map to the Fullscreen API; canvas windows follow Bevy where it supports several canvases. Dissent: grok would keep an exception row with the same content.

- codex: [modify] Limit the exception to OS controls the browser cannot expose. Specify per-operation Bevy/winit outcomes, canvas fullscreen and supported canvas windows, including multiple canvases where Bevy supports them. Evidence: tree/openspec/changes/hearth-render-core/proposal.md:40; ../../inputs/bevy-v0.20.1/crates/bevy_winit/src/winit_windows.rs:274
- grok: [accept] Accept. Minimise, maximise, drag, position, window level, video mode, and extra OS windows are acknowledged, logged once, and leave the canvas unchanged. Fullscreen uses the Fullscreen API. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:40
- muse: [reject] Reject as parity exception: write winit-Web requirements (accept request, log once, canvas unchanged, WindowMode fullscreen maps to Fullscreen API) for all listed window ops. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-render-core/proposal.md:40

## Q1/EXC-HTD-001
**Ruling:** accept (codex, grok, muse)

Exclude Solari ray-query passes and acceleration structures from the WebGL2 profile. Require the missing-feature warning and skip under HTD-151. Keep ordinary raster PBR and require Solari on capable native devices.

- codex: [accept] Exclude Solari ray-query passes and acceleration structures from the WebGL2 profile. Require the missing-feature warning and skip under HTD-151. Keep ordinary raster PBR and require Solari on capable native devices. Evidence: tree/openspec/changes/hearth-3d/proposal.md:47; ../../inputs/bevy-v0.20.1/crates/bevy_solari/src/lib.rs:51
- grok: [accept] Accept on wasm-gc. Solari systems stay unregistered after a warning that names the missing features. Lighting falls back to raster PBR, environment maps, and light probes. Native Solari stays in scope through the Vulkan host. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:47
- muse: [accept] Accept wasm-gc Solari exception; require HTD-151 warning/unregistered systems and raster PBR fallback, native requirements unchanged. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:47

## Q1/EXC-HTD-002
**Ruling:** accept (grok, muse)

Accept on wasm-gc. No DLSS pass. Use TAA and contrast adaptive sharpening. Native DLSS is an optional feature under Q6b, not this exception.

- codex: [modify] Keep the browser exclusion for DLSS super resolution and ray reconstruction. Leave DLSS passes absent and honor the configured Bevy-supported AA mode. Keep DLSS opt-in on eligible native Vulkan hosts. Evidence: tree/openspec/changes/hearth-3d/proposal.md:48; ../../inputs/bevy-v0.20.1/crates/bevy_anti_alias/src/dlss/mod.rs:5; ../../inputs/bevy-v0.20.1/Cargo.toml:1296
- grok: [accept] Accept on wasm-gc. No DLSS pass. Use TAA and contrast adaptive sharpening. Native DLSS is an optional feature under Q6b, not this exception. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:48
- muse: [accept] Accept wasm-gc DLSS exception; require HTD-131 no-DLSS behaviour with TAA+sharpening fallback, native DLSS decided separately under Q6b licence ruling. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:48

## Q1/EXC-HTD-003
**Ruling:** modify (codex, grok, muse)

Exclude GPU meshlet rendering on WebGL2. Keep portable meshlet asset conversion and loading. Require fatal startup on explicit activation with missing features. Use ordinary meshes when the app selects the standard pipeline.

- codex: [modify] Exclude GPU meshlet rendering on WebGL2. Keep portable meshlet asset conversion and loading. Require fatal startup on explicit activation with missing features. Use ordinary meshes when the app selects the standard pipeline. Evidence: tree/openspec/changes/hearth-3d/proposal.md:49; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:120; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:217
- grok: [modify] Accept for the WebGL2 backend: log the missing features, unregister meshlet systems, keep the process running, and draw meshes on the standard pipeline. Asset conversion still runs. Re-check before this covers a WebGPU backend. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:49
- muse: [modify] Modify: accept for WebGL2 now, with automatic re-check if a WebGPU bridge is added (atomic-vec2u caveat); keep asset conversion/load and standard-pipeline rendering as requirements, HTD-100 error on WebGL2. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:49

## Q1/EXC-HUI-001
**Ruling:** modify (grok, muse)

Probe WEBGL_polygon_mode at startup (gl_has_extension). If present, draw wireframes with it and the exception falls away; if absent, the exception narrows to exact line raster and slope bias, and a GL LINES substitute (uniform colour, 1-pixel width, no slope bias) is required. Selection and edge drawing stay required.

- codex: [reject] Gate 2D wireframe drawing on Bevy's backend support. Require native polygon-line raster, color and slope bias 1.0. Test Bevy's unsupported WebGL2 outcome and reproduce it without adding a line-list renderer. Evidence: tree/openspec/changes/hearth-2d-ui-text/proposal.md:78; ../../inputs/bevy-v0.20.1/crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:59; ../../inputs/bevy-v0.20.1/crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:349
- grok: [modify] Probe WEBGL_polygon_mode at startup. If it is present, draw with it and drop this exception. If it is absent, accept the line-list substitute: GL LINES, uniform color, 1 pixel width, no slope bias. Selection and edge drawing stay required. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-2d-ui-text/proposal.md:78
- muse: [modify] Modify: require runtime probe of WEBGL_polygon_mode via gl_has_extension_arena; use native path if present. Exception narrows to exact line raster+slope bias only when absent, GL-LINES substitute required otherwise. Evidence: code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-2d-ui-text/proposal.md:78

## Q2
**Ruling:** wgpu-native + SDL3 through C FFI; probe threads first (grok, muse; codex: wgpu+winit via a thin Rust C-ABI host)

Native host: one C host. SDL3 for windows, input, monitors, gamepads and clipboard; wgpu-native (webgpu.h) on Vulkan for the GPU behind RenderDevice, with the raw Vulkan device exposed for NGX and ray queries; pthreads for render and task threads. Before the native halves of EXC-HEA-003 and EXC-HEB-001 are accepted, run a probe: MoonBit code and its GC on a C-created OS thread. Dissent: codex prefers pinning Bevy's own wgpu and winit versions behind a thin Rust C-ABI host.

- codex: [pinned wgpu and winit through C ABI] Use a thin Rust host with a C ABI to Bevy's wgpu, winit and gilrs dependency versions. Keep the OS event loop on the main thread. Use host threads and bounded queues. Probe native C FFI threading before signing exceptions. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_render/Cargo.toml:90; ../../inputs/bevy-v0.20.1/crates/bevy_winit/Cargo.toml:66; ../../inputs/bevy-v0.20.1/crates/bevy_gilrs/Cargo.toml:24; tree/openspec/changes/hearth-render-core/design.md:161
- grok: [SDL3 plus wgpu-native on Vulkan; probe threads first] Native GPU, window, input, and monitors go through one C host: SDL3 for the window and input, wgpu-native built on Vulkan for the device. Expose the raw Vulkan device for NGX and ray queries. Probe pthreads plus the MoonBit GC before accepting the native half of EXC-HEA-003 and EXC-HEB-001. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/design.md:98
- muse: [wgpu-native+SDL3 via C FFI; probe threads first] Native: wgpu-native (webgpu.h) C-FFI GPU behind RenderDevice, SDL3 C-FFI for windows/input/monitors/gamepad/clipboard, pthread C-FFI for render/task threads. Do not accept EXC-HEB-001/EXC-HEA-003 until a GC-on-FFI-thread probe runs. Evidence: tree/openspec/changes/hearth-render-core/design.md:8

## Q3
**Ruling:** separate bridge change; WebGL2 slice first; WebGPU deferred (3-0 on separate change)

Do not widen JWG beyond the JWG-008 ruling. Create a separate change for the Jenevelle bridge ops Hearth needs, WebGL2 slice first (uniform buffers, MRT/drawBuffers, instanced indexed draws, samplers, raster state, 3D and array textures, mipmaps, readback and fences, wheel, focus, fullscreen, monotonic clock, timer, console, fetch), then storage, clipboard, crypto random, PCM audio, gamepad, cursor image and download. WebGPU as a second browser backend is deferred to its own change.

- codex: [separate bridge change] Wire existing v3 ops in JWG. Add a Hearth change for required WebGL2, fetch, input/window, clipboard, localStorage, clock, crypto, PCM, readback and accessibility ops. Defer WebGPU to a separate profile against Bevy WebGPU. Evidence: tree/openspec/changes/jenevelle-wasm-gc-wiring/proposal.md:43; tree/openspec/changes/hearth-3d/design.md:78; tree/openspec/changes/hearth-assets/design.md:79; tree/openspec/changes/hearth-reflection/design.md:86; tree/openspec/changes/hearth-2d-ui-text/design.md:216
- grok: [separate change; WebGL2 slice first; WebGPU second] Separate change. WebGL2 slice first (uniform buffers, MRT, instanced draws, 3D textures, mipmaps, readback, wheel, clock, fetch, fullscreen), then WebGPU as a second backend. Defer clipboard, storage, crypto, PCM, gamepad, and gestures. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/design.md:84
- muse: [separate change; named subset now; no WebGPU yet] Do not widen JWG beyond JWG-008 ruling. New separate ABI change: WebGL2 render ops (UBO/bind-base/range, MRT/drawBuffers, drawElementsInstanced, samplers, raster state, 3D/array tex, readback/fence) plus perf_now,timer,console,fetch,storage,clipboard,wheel/focus. Defer WebGPU. Evidence: tree/openspec/changes/hearth-3d/design.md:95

## Q4
**Ruling:** drop (codex, muse; grok narrow)

Drop JWG-008 (and JWG-009, which depends on it); the ABI v3 digest stays unchanged. Cursor images and screenshot download use a MoonBit PNG encoder plus canvas-set-cursor (data URL) and download-blob ops in the separate bridge change (Q3). Dissent: grok would narrow JWG-008 to those two ops.

- codex: [drop] Remove JWG-008 and its dependent JWG-009. Encode cursor and screenshot pixels in MoonBit. Use cursor and download ops from the follow-up bridge change. Keep the existing v3 digest for the current operation set. Evidence: tree/openspec/changes/jenevelle-wasm-gc-wiring/specs/jenevelle-wasm-gc/spec.md:133; tree/openspec/changes/hearth-render-core/design.md:172; tree/openspec/changes/hearth-2d-ui-text/design.md:220
- grok: [narrow] Narrow JWG-008 to cursor-image and screenshot-download. Drop the general canvas 2D context, image-data blit, and JWG-009. The ABI v3 digest changes once for those two ops. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/jenevelle-wasm-gc-wiring/specs/jenevelle-wasm-gc/spec.md:133
- muse: [drop JWG-008; narrow substitute] Drop generic Canvas2D admission (JWG-008/JWG-009). Keep ABI v3 digest stable. Cover HRN-130/171/183 with MoonBit PNG encoder + proposed download-blob and canvas-set-cursor (data-URL) ops in the separate bridge change. Evidence: tree/openspec/changes/hearth-render-core/design.md:172

## Q5-rule
**Ruling:** fix when the code contradicts its own contract (grok, muse; codex copy-bevy)

Copy Bevy where a Bevy test or a saved format pins the result and the code matches its own documentation. Fix where the code contradicts its own comment or documentation, terminates the process, or does extra work that a Bevy test or issue marks as a bug. Record every fix as a named deviation in the requirement, citing the file:line or issue.

- codex: [copy-bevy] Reproduce observable v0.20.1 quirks per target and feature set. Record the upstream issue and an oracle case. Change the result only with a new baseline or an evidenced exception for a target that cannot reproduce it. Evidence: judgement
- grok: [fix when the code contradicts its contract] Copy a Bevy result when a test or a saved format pins it and the code matches its own contract. Fix when the code contradicts its comment, kills the process, or does extra work that Bevy's own test marks as a bug. Cite the file line or issue in the requirement. Evidence: judgement
- muse: [fix] Rule: fix by default; copy-bevy only when the behaviour is documented/test-asserted as intended, third-party-visible compatibility demonstrably depends on the exact wrong result, or no well-defined correct behaviour exists; log every fix as a named deviation with upstream ref. Evidence: judgement

## Q5a
**Ruling:** fix (grok, muse)

Outside the sphere, closest point is center plus radius times the normalized offset from the center. Inside, the point is returned unchanged. Replace the off-center scenario value.

- codex: [copy-bevy] Return the query point when it is inside or on the sphere. For outside points, use center + radius * point / length(point - center), including the off-origin result. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_shape/src/bounding/bounded3d/mod.rs:568
- grok: [fix] Outside the sphere, closest point is center plus radius times the normalized offset from the center. Inside, the point is returned unchanged. Replace the off-center scenario value. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_shape/src/bounding/bounded3d/mod.rs:579
- muse: [fix] Fix: closest_point outside = center + radius*normalize(point-center); inside unchanged. Spec off-center scenario (1,0.9486833,0) must be replaced by the geometrically correct point on the (1,0,0)/r1 sphere toward (0,3,0). Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_shape/src/bounding/bounded3d/mod.rs:579

## Q5b
**Ruling:** fix (grok, muse)

Two labeled loads of one root file start one load. The handles still resolve to the labeled sub-assets.

- codex: [copy-bevy] For the two labeled sub-assets loaded as in the upstream case, start two loads and resolve both handles. Pin that count in HAS-077. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_asset/src/lib.rs:2875
- grok: [fix] Two labeled loads of one root file start one load. The handles still resolve to the labeled sub-assets. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_asset/src/lib.rs:2881
- muse: [fix] Fix: loading test.txt#A and test.txt#B starts the underlying root load once (count 1); both handles still resolve to their labelled sub-assets, with the existing missing-label and type-mismatch errors. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_asset/src/lib.rs:2881

## Q5c
**Ruling:** copy-bevy (codex, grok)

When 3D line perspective is enabled, keep Bevy's segment vertex width without division by clip W. Preserve the separate joint width and fragment behavior.

- codex: [copy-bevy] When 3D line perspective is enabled, keep Bevy's segment vertex width without division by clip W. Preserve the separate joint width and fragment behavior. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_gizmos_render/src/pipeline_3d.rs:145; ../../inputs/bevy-v0.20.1/crates/bevy_gizmos_render/src/lines.wesl:75; ../../inputs/bevy-v0.20.1/crates/bevy_gizmos_render/src/line_joints.wesl:62
- grok: [copy-bevy] With perspective on, 3D segment screen width is the configured width divided by clip.w, and joints use the same divide. Amend HXT-174 so it no longer says segments stay unscaled. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_gizmos_render/src/lines.wesl:76
- muse: [fix] Fix: give the 3D segment pipeline PERSPECTIVE in the vertex stage too, so segment width is divided by clip w exactly like joints; 2D stays non-perspective, fragment dash/dot behaviour unchanged. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_gizmos_render/src/pipeline_3d.rs:150

## Q5d
**Ruling:** fix (grok, muse)

A 2D grid draws only segments with different endpoints. Skip the zero-cell axis. Do not emit the lattice-point segments.

- codex: [copy-bevy] Emit the zero-length lattice segments in Bevy's buffer order. Extend HXT-082 to verify the full segment sequence, including equal endpoints. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_gizmos/src/grid.rs:164; ../../inputs/bevy-v0.20.1/crates/bevy_gizmos/src/grid.rs:420
- grok: [fix] A 2D grid draws only segments with different endpoints. Skip the zero-cell axis. Do not emit the lattice-point segments. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_gizmos/src/grid.rs:170
- muse: [fix] Fix: emit no segments for a zero-cell axis, so a 2D grid produces only its nonzero x/y segments and no zero-length z entries in the gizmo buffer; visible drawing unchanged. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_gizmos/src/grid.rs:164

## Q5e
**Ruling:** fix (grok, muse)

Missing meshlet features, and MSAA other than off, log one error naming the cause and unregister the meshlet systems. The process keeps running. Asset conversion still runs.

- codex: [copy-bevy] For an enabled meshlet plugin, log missing device features or the Msaa::Off instruction and terminate with exit 1 on native. If explicitly enabled on WebGL2, report fatal status 1 to the host and stop the app loop. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:217; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:249
- grok: [fix] Missing meshlet features, and MSAA other than off, log one error naming the cause and unregister the meshlet systems. The process keeps running. Asset conversion still runs. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:224
- muse: [fix] Fix: HTD-100/HTD-101 log the same error naming the missing features / Msaa::Off, then fail recoverably (meshlet rendering disabled/startup error surfaced to the app) and never terminate the process. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:224

## Q6a
**Ruling:** keep fixed layout (codex, grok)

Keep the complemented index in the low 32 bits and the generation in the high 32 bits, with Bevy's checked conversion behavior. Document the value as opaque and scoped to the running app.

- codex: [keep fixed layout] Keep the complemented index in the low 32 bits and the generation in the high 32 bits, with Bevy's checked conversion behavior. Document the value as opaque and scoped to the running app. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_ecs/src/entity/mod.rs:559; ../../inputs/bevy-v0.20.1/crates/bevy_ecs/src/entity/mod.rs:1257; tree/openspec/changes/hearth-ecs-data/specs/ecs-entity/spec.md:5
- grok: [keep the fixed 64-bit layout] Keep HEA-001. Low 32 bits are the bitwise complement of the index. High 32 bits are the generation. Round trip alone is not enough. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_ecs/src/entity/mod.rs:1263
- muse: [copy-bevy] Keep the fixed 64-bit layout (low 32 = complement of index, high 32 = generation) as HEA-001 now states, not round-trip only. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_ecs/src/entity/mod.rs:1257

## Q6b
**Ruling:** optional native-only feature (codex, grok, muse)

Keep DLSS off by default. Integrate user-supplied NGX for supported Windows/Linux RTX Vulkan deployments. Keep NGX out of distributed Hearth artifacts pending licence review and implement support detection.

- codex: [optional native-only feature] Keep DLSS off by default. Integrate user-supplied NGX for supported Windows/Linux RTX Vulkan deployments. Keep NGX out of distributed Hearth artifacts pending licence review and implement support detection. Evidence: tree/openspec/changes/hearth-3d/design.md:58; ../../inputs/bevy-v0.20.1/crates/bevy_anti_alias/Cargo.toml:16; ../../inputs/bevy-v0.20.1/crates/bevy_anti_alias/src/dlss/mod.rs:5
- grok: [optional native-only feature] DLSS stays an optional native feature, default off, built only when the owner supplies the NVIDIA NGX SDK. Do not vendor the SDK. wasm-gc stays under EXC-HTD-002. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/design.md:58
- muse: [optional native-only feature, not core parity] Keep HTD-130 gated Where-device-supports; implement only as opt-in native feature via NGX C shim after licence/redistribution ruling. Wasm-gc stays EXC-HTD-002. Never bundle NGX SDK. Evidence: tree/openspec/changes/hearth-3d/design.md:58

## Q6c
**Ruling:** target-specific requirements (3-0 in substance)

Keep Bevy's WebGL2 limits as Where-clause requirements keyed on the backend, matching Bevy's webgl gates (one directional light, one cascade, uniform clustering and skinning, Bevy's own disable path for TAA, SSR, DoF and SSAO). No blanket wasm-gc exception; any exception is per feature with proof.

- codex: [target-specific requirements] Require one directional light and one cascade in WebGL2, and Bevy's native limits on native. For TAA, SSR, DoF and other effects, specify the observed Bevy path per backend and gate each unavailable feature separately. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/render/light.rs:229; ../../inputs/bevy-v0.20.1/Cargo.toml:1296; ../../inputs/bevy-v0.20.1/Cargo.toml:4948; ../../inputs/bevy-v0.20.1/Cargo.toml:4994
- grok: [where-clauses keyed on the backend] Keep the WebGL2 caps as Where clauses that match Bevy's webgl feature: one directional light, one cascade, and Bevy's own disable path for TAA, SSR, DoF, and SSAO. Do not make them permanent wasm-gc exceptions. A WebGPU backend is outside those gates. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/proposal.md:36
- muse: [keep as requirements; no blanket wasm exception] Keep Bevy WebGL2 limits (1 directional light, 1 cascade, uniform clustering/skinning) as wasm-gc requirements matching Bevy webgl device reports. Keep TAA/SSR/DoF etc as requirements via fragment emulation (BG-12a); exception only per-feature with proven impossibility. Evidence: tree/openspec/changes/hearth-3d/proposal.md:39

## Q6d/D01
**Ruling:** fix (grok, muse)

Gate ray-reconstruction extract and prepare on ray-reconstruction support, not super-resolution support; a ray-reconstruction camera on a device without it gets no RR pass and no panic. Add this scenario to HTD-131 as a named deviation.

- codex: [copy-bevy] Add the SR-supported, RR-unsupported camera case to HTD-131. Keep the RR support resource absent and reproduce the prepare failure when RR context creation fails. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_anti_alias/src/dlss/mod.rs:168; ../../inputs/bevy-v0.20.1/crates/bevy_anti_alias/src/dlss/prepare.rs:89
- grok: [fix] Skip ray-reconstruction prepare when the device lacks ray reconstruction. Do not expect or panic. Super resolution without ray reconstruction still runs. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_anti_alias/src/dlss/prepare.rs:98
- muse: [require graceful skip] Gate ray-reconstruction extract/prepare on DlssRayReconstructionSupported, not super-resolution support; an RR camera on a non-RR device gets no RR pass and no panic. Add this scenario to HTD-131. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/anti-aliasing/spec.md:203

## Q6d/D02
**Ruling:** assign a real id (grok, muse)

Replace HTD-NEW-ENVIRONMENT-LIGHTING-1 with the next free HTD id before implementation. Update the spec anchor, coverage.tsv, and tasks.

- codex: [keep HTD-164] Use the assigned HTD-164 for the Earth and Mars scattering presets. Retire the placeholder from the question list. Evidence: tree/openspec/changes/hearth-3d/specs/environment-lighting/spec.md:417; tree/openspec/changes/hearth-3d/coverage.tsv:626
- grok: [assign a real id] Replace HTD-NEW-ENVIRONMENT-LIGHTING-1 with the next free HTD id before implementation. Update the spec anchor, coverage.tsv, and tasks. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:4
- muse: [assign real id HTD-164] Retire HTD-NEW-ENVIRONMENT-LIGHTING-1; the scattering-medium-presets requirement is HTD-164. Re-run ears_lint --require-ids to confirm zero no-id defects. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/environment-lighting/spec.md:417

## Q6d/D03
**Ruling:** copy-bevy (codex, muse)

Keep per-axis power-of-two rounding. Require a fatal error for a non-square source at the generation check. Preserve floor division by eight, including zero workgroups on an axis below eight.

- codex: [copy-bevy] Keep per-axis power-of-two rounding. Require a fatal error for a non-square source at the generation check. Preserve floor division by eight, including zero workgroups on an axis below eight. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/atmosphere/environment.rs:191; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/atmosphere/environment.rs:333; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/light_probe/generate.rs:936
- grok: [fix] Validate an atmosphere environment-map size before generate. After power-of-two rounding it must be square and at least 8 on a side. Otherwise return an error. Do not panic and do not dispatch zero workgroups. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:5
- muse: [copy-bevy fatal behaviour] Keep HTD-047 rounding (300x256->512x256, warn); add a scenario to HTD-046/040: that validated non-square size then fails fatally in generation, and sizes below 8 generate nothing. Do not add a square check to validation. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/environment-lighting/spec.md:385

## Q6d/D04
**Ruling:** copy-bevy (codex, muse)

Amend HTD-039: whenever the IRRADIANCE_VOLUME shader def is on, environment-map diffuse is dropped view-wide, including fragments outside every volume; add an outside-volume scenario.

- codex: [copy-bevy] Extend HTD-039 to suppress environment-map diffuse outside all volumes when the Irradiance Volume shader definition is active. Keep lightmap precedence and the separate specular path. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/render/pbr_functions.wesl:695; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/render/pbr_functions.wesl:735
- grok: [fix] Set found_diffuse_indirect only for fragments inside an irradiance volume. Fragments outside every volume keep environment-map diffuse. Add that case beside HTD-039. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:6
- muse: [extend HTD-039 view-wide] Amend HTD-039: whenever the IRRADIANCE_VOLUME shader def is on, environment-map diffuse is dropped for the whole view, including fragments outside every volume; add an outside-volume scenario. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:6

## Q6d/D05
**Ruling:** copy-bevy (codex, grok)

Keep HTD-040 at log2(size) + 1 levels for positive powers of two. Test 512 yielding 10 levels including the base.

- codex: [copy-bevy] Keep HTD-040 at log2(size) + 1 levels for positive powers of two. Test 512 yielding 10 levels including the base. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/light_probe/generate.rs:397
- grok: [copy-bevy] Keep HTD-040 on the code: compute_mip_count(512) is 10. Do not change it to the doc comment's 9. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:7
- muse: [keep code value 10 mips] No spec change: HTD-040's 512->10 mips (log2+1) follows generate.rs code. Treat the compute_mip_count doc comment (9) as an upstream doc error, noted in the citation. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/environment-lighting/spec.md:185

## Q6d/D06
**Ruling:** keep HTD-166 (codex, muse)

Keep the existing HTD-166. When rotation is enabled by loader settings or the plugin default, apply a 180-degree Y rotation to the glTF scene root and preserve node-local transforms. Default off.

- codex: [keep HTD-166] Keep the existing HTD-166. When rotation is enabled by loader settings or the plugin default, apply a 180-degree Y rotation to the glTF scene root and preserve node-local transforms. Default off. Evidence: tree/openspec/changes/hearth-3d/specs/gltf-loader/spec.md:361; ../../inputs/bevy-v0.20.1/crates/bevy_gltf/src/loader/mod.rs:1044
- grok: [add a requirement] Add a real HTD requirement for GltfConvertCoordinates.rotate_scene_entity: the scene root turns half a turn about Y. Do not use a placeholder id. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:8
- muse: [keep HTD-166 with real id] Keep the split requirement as HTD-166 (scene-root half turn about Y, default off, node transforms unchanged); do not fold it into HTD-114 mesh conversion. Confirm ears_lint --require-ids passes on it. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/gltf-loader/spec.md:361

## Q6d/D07
**Ruling:** remap (grok, muse)

Point the two GPU clustering capacity constants at HTD-033 in coverage.tsv. Leave HTD-032 as it is.

- codex: [keep HTD-033 mapping] Keep both GPU clustering initial capacity constants mapped to HTD-033. Close the remap item as already applied. Evidence: tree/openspec/changes/hearth-3d/coverage.tsv:193; tree/openspec/changes/hearth-3d/specs/light-clustering/spec.md:131
- grok: [remap] Point the two GPU clustering capacity constants at HTD-033 in coverage.tsv. Leave HTD-032 as it is. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:9
- muse: [remap to HTD-033 (already done)] Both GPU_CLUSTERING_INITIAL_* capacity rows belong to HTD-033, not HTD-032; coverage.tsv already maps them there, so just close D07 and correct the question text. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/coverage.tsv:193

## Q6d/D08
**Ruling:** copy-bevy (codex, grok)

Add HTD-022 acceptance cases that cull point and spot shadow casters with a visibility range when no shadow LOD origin resolves. Include an unrestricted caster as a control.

- codex: [copy-bevy] Add HTD-022 acceptance cases that cull point and spot shadow casters with a visibility range when no shadow LOD origin resolves. Include an unrestricted caster as a control. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_light/src/lib.rs:614; ../../inputs/bevy-v0.20.1/crates/bevy_light/src/lib.rs:707
- grok: [copy-bevy] State the case on the shadow requirement: if no LOD origin can be resolved, point and spot casters that have a visibility range are culled. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:10
- muse: [state no-camera culling in HTD-022] Add a scenario to HTD-022: with no shadow-LOD origin and no camera, point/spot casters that have a visibility range are culled; casters without a range are unaffected. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/light-shadows/spec.md:181

## Q6d/D09
**Ruling:** state the precondition (grok, muse)

SSR affects only meshes drawn into the deferred G-buffer. Adding DeferredPrepass does not switch materials to deferred. Write that in HTD-092.

- codex: [make precondition explicit] Require participating surfaces to write the deferred G-buffer for SSR. Adding the SSR component inserts the required prepass components and preserves each material's selected render method. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/ssr/mod.rs:54; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/ssr/mod.rs:80
- grok: [state the precondition] SSR affects only meshes drawn into the deferred G-buffer. Adding DeferredPrepass does not switch materials to deferred. Write that in HTD-092. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:11
- muse: [state SSR precondition explicitly] Amend HTD-092: SSR reflects only meshes rendered into the deferred G-buffer; forward-rendered materials receive no SSR hit colour and fall back to the environment-map specular term. Add a forward-material scenario. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/pbr-effects/spec.md:215

## Q6d/D10
**Ruling:** follow the code gate (grok, muse)

SSAO runs only when max_storage_textures_per_shader_stage is at least 5. On WebGL2 that limit is 0, so SSAO stays off. On a WebGPU device that reports at least 5, SSAO runs. Do not add a wasm ban.

- codex: [use device limit] In HTD-091, warn and skip SSAO when max_storage_textures_per_shader_stage is below 5. Run the pass on eligible devices. Keep the warning and skipped pass as the WebGL2 acceptance case. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/ssao/mod.rs:56
- grok: [follow the code gate] SSAO runs only when max_storage_textures_per_shader_stage is at least 5. On WebGL2 that limit is 0, so SSAO stays off. On a WebGPU device that reports at least 5, SSAO runs. Do not add a wasm ban. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:12
- muse: [follow code gate on both targets] Parity target is the code gate, not the docs: SSAO runs only where max_storage_textures_per_shader_stage>=5, else warn and add no systems (HTD-091 Device limit scenario, extended to wasm-gc). Bevy's WebGL2/WebGPU doc claim is not normative. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/pbr-effects/spec.md:183

## Q6d/D11
**Ruling:** add directional limit (codex, grok)

Extend HTD-089 to match Bevy's sorted, view-layer-filtered directional selection, its caps of 10 native or 1 WebGL2, the array-layer budget, and the requirement for volumetric and shadow-map flags.

- codex: [add directional limit] Extend HTD-089 to match Bevy's sorted, view-layer-filtered directional selection, its caps of 10 native or 1 WebGL2, the array-layer budget, and the requirement for volumetric and shadow-map flags. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/render/light.rs:1235; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/render/light.rs:1763
- grok: [add the cap] State the cap: volumetric shadow-mapped directional lights are the first 10 on native and the first 1 on the WebGL2 path. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:13
- muse: [state directional cap in HTD-089] Amend HTD-089: only the first MAX_DIRECTIONAL_LIGHTS volumetric shadow-mapped directional lights contribute (10 native, 1 on WebGL2); further volumetric directional lights add no in-scatter. Add an 11-light native scenario. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:13

## Q6d/D12
**Ruling:** trim (grok, muse)

Trim statement bodies to one primary citation. Keep the other file lines on the Source line so the 500-unit warning clears.

- codex: [keep citations] Keep the citations that establish conditions and defaults. Remove redundant citations during the spec pass and accept remaining length warnings where the requirement needs the evidence. Evidence: HTD-QUESTIONS.md:14
- grok: [trim] Trim statement bodies to one primary citation. Keep the other file lines on the Source line so the 500-unit warning clears. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:14
- muse: [trim citations to zero warnings] Trim pbr-materials Source lines to the 2-3 decisive citations per requirement; keep the full citation set in coverage.tsv. Re-lint until the 17 openspec-length warnings are gone. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:14

## Q6d/D13
**Ruling:** assign a real id (grok, muse)

Replace HTD-NEW-pbr-mesh-pipeline-1 with the next free HTD id. Update the anchor, coverage.tsv, and tasks.

- codex: [keep HTD-165] Use the assigned HTD-165 for zero-bit iteration during mesh re-extraction. Retire the placeholder from the question list. Evidence: tree/openspec/changes/hearth-3d/specs/pbr-mesh-pipeline/spec.md:341; tree/openspec/changes/hearth-3d/coverage.tsv:527
- grok: [assign a real id] Replace HTD-NEW-pbr-mesh-pipeline-1 with the next free HTD id. Update the anchor, coverage.tsv, and tasks. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:15
- muse: [assign real id HTD-165] Retire HTD-NEW-pbr-mesh-pipeline-1; the zero-bit re-extraction requirement is HTD-165. Re-run ears_lint --require-ids to confirm the one no-id defect is gone. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/pbr-mesh-pipeline/spec.md:341

## Q6d/D14
**Ruling:** fix (grok, muse; same as Q5e)

Do not mirror process exit: HTD-100 and HTD-101 log the same error, then raise a recoverable fatal app error (meshlet disabled); never terminate the host process.

- codex: [copy-bevy] Keep fatal meshlet handling in HTD-100 and HTD-101. Verify the diagnostic and native process exit 1. Verify fatal app status and stopped frames on a browser host when activation is attempted. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:217; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/meshlet/mod.rs:249
- grok: [recoverable error] Do not mirror process exit. Log the error, unregister the meshlet systems, and keep running. Same rule as Q5e for HTD-100 and HTD-101. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:16
- muse: [fix, do not mirror exit] Do not mirror process exit: HTD-100/HTD-101 log the same error, then a recoverable fatal app error (meshlet disabled/startup error); never terminate the host process, consistently with Q5e. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/pbr-meshlet/spec.md:147

## Q6d/D15
**Ruling:** fix (grok, muse)

Each deferred camera reads its own pass id. Bind a per-view uniform or a dynamic offset. Do not share the first camera's id.

- codex: [copy-bevy] Add a two-camera case with distinct deferred pass IDs. Match the reference's offset-zero shared pass-ID binding and its observed output. Capture buffer order so the test identifies which ID is read. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/deferred/mod.rs:147; ../../inputs/bevy-v0.20.1/crates/bevy_pbr/src/deferred/mod.rs:399; ../../inputs/bevy-v0.20.1/crates/bevy_render/src/render_resource/uniform_buffer.rs:216
- grok: [fix] Each deferred camera reads its own pass id. Bind a per-view uniform or a dynamic offset. Do not share the first camera's id. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:17
- muse: [fix, do not copy the bug] Do not replicate the static pass-id binding: bind the deferred pass-id uniform per view (dynamic offset or per-view buffer) so each deferred camera reads its own id. Add a two-deferred-camera scenario to HTD-082. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/pbr-prepass-deferred/spec.md:82

## Q6d/D16
**Ruling:** copy-bevy (codex, grok)

Keep HTD-144 at 2n taps for a positive sample setting n. Test the half-open shader range from -n through n-1.

- codex: [copy-bevy] Keep HTD-144 at 2n taps for a positive sample setting n. Test the half-open shader range from -n through n-1. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_post_process/src/motion_blur/mod.rs:102; ../../inputs/bevy-v0.20.1/crates/bevy_post_process/src/motion_blur/motion_blur.wesl:68
- grok: [copy-bevy] Keep HTD-144 on the shader: 2 times samples taps. Do not change it to the doc comment's 2n+1. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:18
- muse: [keep shader value 2n taps] No spec change: HTD-144 already states 2*samples taps following motion_blur.wesl:68. Treat the mod.rs:102 doc (2n+1) as an upstream doc error, noted in the citation. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/specs/post-processing/spec.md:299

## Q6d/D17
**Ruling:** keep HTD-163 scenario (codex, grok, muse)

State in HTD-163 that the history flag is present exactly when any extracted Solari view uses ReSTIR. Test the final view toggling off, and map both the resource and its setter to HTD-163.

- codex: [keep HTD-163 scenario] State in HTD-163 that the history flag is present exactly when any extracted Solari view uses ReSTIR. Test the final view toggling off, and map both the resource and its setter to HTD-163. Evidence: ../../inputs/bevy-v0.20.1/crates/bevy_solari/src/realtime/prepare.rs:99; tree/openspec/changes/hearth-3d/specs/solari/spec.md:393; tree/openspec/changes/hearth-3d/coverage.tsv:958
- grok: [keep] Keep the previous-frame flag as an HTD-163 scenario. Leave the setup system on HTD-153. Do not split a new requirement. Evidence: /home/charl/code/selune-cells-bevy/run/council/HTD-QUESTIONS.md:19
- muse: [keep as HTD-163 scenario, remap setup fn] Keep the previous-frame-data behaviour as HTD-163's Edge scenario (no split requirement); move the coverage row for setup_raytracing_scene_needs_previous_frame_data from HTD-153 to HTD-163, alongside the flag struct row. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-3d/coverage.tsv:958

## Q6e/HRF-055
**Ruling:** rename (codex, grok, muse)

Use Add missing registrations. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links.

- codex: [rename] Use Add missing registrations. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links. Evidence: tree/openspec/changes/hearth-reflection/specs/reflect-registry/spec.md:43
- grok: [rename] Rename to Add a registration. It stores a new type and reports false when the type exists. Update the heading, slug, tasks link, and coverage anchor. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-reflection/specs/reflect-registry/spec.md:43
- muse: [rename] Rename to 'Add a registration without overwriting' (HRF-056 keeps 'Overwrite a registration'); update spec slug, tasks.md anchor and trace names, keep id HRF-055. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-reflection/specs/reflect-registry/spec.md:43

## Q6e/HRF-069
**Ruling:** rename (codex, grok, muse)

Use Skip dynamic type dependencies during registration. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links.

- codex: [rename] Use Skip dynamic type dependencies during registration. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links. Evidence: tree/openspec/changes/hearth-reflection/specs/reflect-registry/spec.md:461
- grok: [rename] Rename to Dynamic dependencies are not registered. The registered type is stored. Its dynamic enum, tuple, struct, map, list, array, tuple, and function dependencies are not. Update the anchors. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-reflection/specs/reflect-registry/spec.md:461
- muse: [rename] Rename to 'Dynamic field types are not registered'; update slug/anchors, keep id HRF-069. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_reflect/src/lib.rs:748

## Q6e/HRF-175
**Ruling:** rename (codex, grok, muse)

Use Spawn a scene on each system run. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links.

- codex: [rename] Use Spawn a scene on each system run. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links. Evidence: tree/openspec/changes/hearth-reflection/specs/scene/spec.md:621
- grok: [rename] Rename to Scene spawn system runs every time. The system calls the scene function and spawns on each run. Update the anchors. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-reflection/specs/scene/spec.md:621
- muse: [rename] Rename to 'Scene spawn systems' (or 'Spawn systems run on every run'); update slug/anchors, keep id HRF-175. Evidence: /home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1/crates/bevy_scene/src/spawn_system.rs:14

## Q6e/HRF-208
**Ruling:** rename (codex, grok, muse)

Use Keyed settings group serialization. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links.

- codex: [rename] Use Keyed settings group serialization. Keep the requirement ID and UID. Update the anchor, manifest, MARS trace and task links. Evidence: tree/openspec/changes/hearth-reflection/specs/settings/spec.md:115; receipts/W3-HRF-CORRECT.json:187
- grok: [rename] Rename to Settings groups with a key. The key covers enums, tuple structs, and unit structs. Update the anchors. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-reflection/specs/settings/spec.md:115
- muse: [rename] Rename to 'Keyed settings groups use a key'; update slug/anchors, keep id HRF-208. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/hearth-reflection/specs/settings/spec.md:129

## Q7a
**Ruling:** yes (codex, muse; grok no)

Install Playwright as a pinned local devDependency with browser download skipped, pointed at the cached headless shell, only for the JWG-017 frame-loop test. Not acted on in this pass (implementation step). Dissent: grok would drive the cached shell without installing.

- codex: [yes] Pin Playwright as a local npm dev dependency with a lockfile. Launch the cached headless Chromium executable and require evidence that frame callbacks and draws originate in wasm-gc. Evidence: tree/docs/jenevelle-wasm-gc/WIRING-GAPS.md:163; tree/docs/jenevelle-wasm-gc/WIRING-GAPS.md:169
- grok: [no] Do not npm install Playwright. Drive the cached chrome-headless-shell directly, or through the Playwright already bundled with scrapling. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/docs/jenevelle-wasm-gc/WIRING-GAPS.md:175
- muse: [yes] Install Node playwright locally (devDependency, pinned), with browser download skipped and executablePath pointed at the cached chromium_headless_shell-1248, solely for scripts/verify-wasm-gc-wiring.mjs (JWG-017). Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/docs/jenevelle-wasm-gc/WIRING-GAPS.md:175

## Q7b
**Ruling:** start now (3-0)

Start implementation now, scoped: Hearth phase-1 core natively plus the v3 MoonBit bridge generator. Not acted on in this pass.

- codex: [start now] Start the host-free native Phase 1 core and existing-manifest v3 MoonBit import generator now. Apply these rulings in parallel. Resolve the relevant spec changes and host probes before implementing affected host paths. Evidence: tree/openspec/changes/selune-bevy-port/proposal.md:20; tree/openspec/changes/jenevelle-wasm-gc-wiring/specs/jenevelle-wasm-gc/spec.md:7
- grok: [start now] Start the phase-1 native core now, and start the v3 generator with JWG-008 narrowed to the two ops. Do not start render or 3D code until the separate bridge change is written. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/selune-bevy-port/proposal.md:13
- muse: [start now, scoped] Start now on Hearth phase-1 core natively (HRT-001..068, one native test each) plus the v3 MoonBit bridge generator (JWG-001..003); hold later-phase and 3D implementation until this council's decisions are signed into the specs. Evidence: /home/charl/code/selune-cells-bevy/run/council/tree/openspec/changes/selune-bevy-port/proposal.md:20
