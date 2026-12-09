# Design: hearth-render-core

## Targets and hosts

Hearth renders through a host on each target.

- wasm-gc: the Jenevelle ABI v3 bridge (`selune.web.v3`, 123 ops, docs/jenevelle-wasm-gc/WIRING-GAPS.md). It is WebGL2 only. Each requirement lists the ops it needs on a "Bridge ops" line in its spec.md section; ops that ABI v3 lacks are listed as bridge gaps below. The wiring change jenevelle-wasm-gc-wiring is not edited.
- native: no Selune package binds a GPU API, a window system or a second thread for MoonBit native yet. Finding F-1, resolved by council ruling Q2 (2026-12-09): one C host reached through MoonBit C FFI, with wgpu-native (`webgpu.h`) on Vulkan behind RenderDevice (the raw Vulkan device exposed for raw Vulkan hooks, NGX and ray queries), SDL3 for windows, input, monitors, gamepads and clipboard, and pthreads for the render and task threads. Before pipelined rendering on native (HRN-011, HRN-012) is implemented, a probe must show MoonBit code and its GC running on a C-created OS thread; until then those requirements stay open. Dissent (codex seat): pin Bevy's own wgpu and winit versions behind a thin Rust C-ABI host. These appear as bridge gaps `native-gpu-host`, `native-window-host`, `native-thread-spawn` and `native-channel`; the native host is specified in the hearth-native-host change (HNH).

Feature-gated behaviour follows Bevy's own gates: requirements that need compute shaders, storage buffers, mesh shaders, multi-draw or Vulkan are written as "Where the device supports ..." sentences or name Bevy's fallback (for example HRN-107, HRN-106, HRN-201, HRN-044). On wasm-gc the device reports those features absent, as wgpu does for WebGL2, so the gated calls are never issued and Bevy's WebGL2 fallback requirements apply (council rulings Q1/EXC-HRN-002..005 and Q6c: WebGL2 limits are backend-keyed Where-clause requirements, never a blanket wasm-gc exception). The only remaining exception, EXC-HRN-002 in proposal.md, covers GPU residency and performance, not output.

## MoonBit strategy for Rust features (INVENTORY.md section 2)

| Rust feature | Where it appears here | MoonBit strategy |
| --- | --- | --- |
| F1 derive and proc macros | AsBindGroup, ShaderType (encase), ExtractComponent, ExtractResource, RenderLabel, ShaderLabel, DrawFunctionLabel, Specialize, SpecializerKey | Pre-build generator (the `libs/jenevelle/codegen` pattern) reads annotations and writes the impls: HRN-051, HRN-246, HRN-030, HRN-064, HRN-063 |
| F2 SystemParam over arity, all_tuples | RenderCommand tuples, IntoBinding arrays, bind group entry tuples | Generator emits fixed arities used by the engine; render commands compose as an Array of trait objects run in order (HRN-092) |
| F3 TypeId and Any | DrawFunctions keyed by type, erased pipeline and material keys, MeshTag type ids, erased render assets | Generated per-type ids from a global counter; erased keys carry the id and a boxed value with a typed downcast (HRN-243, HRN-073, HRN-229) |
| F4 raw pointers, unsafe | AtomicPod blobs, buffer byte casts, slab copies | Typed FixedArray and Bytes with explicit little-endian writers; no unsafe |
| F5 lifetimes | TrackedRenderPass<'a>, query items | Pass objects own references for one frame; reuse after the frame is a runtime error |
| F6 Reflect | Reflect derives on components | Not required by any behaviour here; generated TypeInfo where scenes need it |
| F7 Send/Sync, threads | pipelined rendering, atomic buffers, Mutex diagnostics | Single thread on wasm-gc, render sub-app after the main update in the same frame as Bevy on wasm32 (ruling Q1/EXC-HRN-001); native render thread through the native host (F-1); atomics become plain fields on one thread |
| F9 async | pipeline creation tasks, readback map_async | Synchronous compile and link on wasm-gc with state Creating for one cache pass; MoonBit async fn on native |
| dyn traits | Draw, CameraProjection, RenderCommand, SlabItem | MoonBit trait objects (`&Draw`) |

## Boundary table (external crates)

Versions come from each crate's Cargo.toml in inputs/bevy-v0.20.1. No external source was downloaded; "source not pinned" marks behaviour taken from the crate's documentation or from Bevy's use of it.

| Crate | Version (Cargo.toml) | Requirements that depend on it | Port strategy |
| --- | --- | --- | --- |
| wgpu | 30 (bevy_render/Cargo.toml) | all render-app, render-resources, render-phases and render-views requirements | replace: wasm-gc uses the Jenevelle WebGL2 ABI v3 ops; native needs a host GPU API (F-1). Behaviour that Bevy takes from wgpu (limits, downlevel flags, buffer mapping, indirect fallbacks) is restated in the requirements; source not pinned |
| wgpu-types | 30 (bevy_render, bevy_camera, bevy_mesh, bevy_material, bevy_winit optional) | texture formats, vertex formats, limits, descriptors: HRN-240, HRN-120, HRN-227 | port in MoonBit as plain enums and records; source not pinned |
| encase | 0.12 (bevy_render, bevy_mesh, bevy_material) | HRN-246, HRN-041, HRN-042 | port in MoonBit: std140/std430 writers emitted by the pre-build generator; source not pinned |
| encase_derive_impl | 0.12 (bevy_encase_derive) | HRN-246 | replace with the Hearth pre-build generator (INVENTORY.md F1) |
| glam | 0.33.2 (bevy_render, bevy_mesh optional) | camera, projection, primitive and mesh transform maths: HRN-135, HRN-148, HRN-217 | port in MoonBit (shared with the bevy_math port); source not pinned |
| image | 0.25.2 (bevy_render) | HRN-130, HRN-082 | port the PNG encoder in MoonBit (council ruling Q4); source not pinned |
| bytemuck | 1.5 (bevy_render, bevy_mesh, bevy_winit optional) | byte views of buffer data: HRN-034, HRN-038 | replace with explicit little-endian writers into Bytes/FixedArray |
| offset-allocator | 0.2 (bevy_render) | HRN-065, HRN-066 | port in MoonBit (TLSF-style offset allocator); source not pinned |
| async-channel | 2.3.0 (bevy_render) | HRN-011 | host extern on native (bridge gap native-channel); not used on wasm-gc (Bevy compiles pipelined rendering out on wasm32, ruling Q1/EXC-HRN-001) |
| hexasphere | 19.0 (bevy_mesh) | HRN-234 | port in MoonBit (icosphere subdivision); source not pinned |
| half | 2.4.1 (bevy_mesh) | HRN-210 | port in MoonBit (f16 conversion) |
| bevy_mikktspace | optional dependency of bevy_mesh (not under crates/) | HRN-215 | port in MoonBit; source not pinned |
| raw-window-handle | 0.6 (bevy_window) | HRN-170 | replace: canvas handle on wasm-gc, native window host handle (F-1) |
| winit | 0.30 (bevy_winit) | capability winit-host | replace with the Hearth host window backend over Jenevelle ops (wasm-gc) and a native window host (F-1); behaviour copied from bevy_winit; source not pinned |
| accesskit, accesskit_winit | 0.24, 0.33 (bevy_winit) | HRN-184 | replace with a DOM ARIA mirror (bridge gap dom-aria-mirror) on wasm-gc; native platform adapter via host extern; source not pinned |
| serde | 1 (bevy_camera, bevy_mesh optional, bevy_window optional) | HRN-221 | replace with generated ToJson/FromJson (INVENTORY.md F6) |
| smallvec, indexmap, bitflags, nonmax, itertools, weak-table | 1, 2, 2, 0.5, 0.14, 0.4 | container and flag types across all capabilities | replace with MoonBit Array, Map, Int bit masks and Option |
| thiserror, derive_more, downcast-rs, variadics_please, static_assertions, approx | 2, 2, 2, 2.0, 1, 0.5 | error types, derives, downcasting (F3) and tuple impls (F2) | replace: MoonBit error enums, trait objects and generator output |
| tracing, profiling, tracy-client | 0.1, 1 (optional), 0.19.0 (optional) | logging of warnings named in requirements; Tracy GPU spans are NOT-API | replace with the Hearth logger; Tracy not ported |

## Jenevelle ABI v3 ops used

| Op | Requirements |
| --- | --- |
| `bridge_dispose_v3` | HRN-174 |
| `bridge_handshake_v3` | HRN-005, HRN-174, HRN-250 |
| `canvas_add_key_listener` | HRN-165, HRN-180, HRN-268 |
| `canvas_add_pointer_listener` | HRN-165, HRN-180, HRN-268 |
| `canvas_exit_pointer_lock` | HRN-164 |
| `canvas_get_context_webgl2` | HRN-005, HRN-007, HRN-128, HRN-170, HRN-250, HRN-251 |
| `canvas_get_rect` | HRN-177, HRN-266, HRN-268 |
| `canvas_pointer_lock_active` | HRN-164 |
| `canvas_remove_listener` | HRN-180 |
| `canvas_request_pointer_lock` | HRN-164 |
| `canvas_set_size` | HRN-128, HRN-157, HRN-177, HRN-178, HRN-268 |
| `gl_active_texture` | HRN-050 |
| `gl_attach_shader` | HRN-058 |
| `gl_bind_buffer` | HRN-094 |
| `gl_bind_framebuffer` | HRN-017, HRN-121, HRN-272, HRN-273 |
| `gl_bind_texture` | HRN-050, HRN-082, HRN-277 |
| `gl_bind_vertex_array` | HRN-094 |
| `gl_blend_func` | HRN-186, HRN-187, HRN-196 |
| `gl_blit_framebuffer` | HRN-116, HRN-196, HRN-197 |
| `gl_buffer_data_arena` | HRN-014, HRN-034, HRN-036, HRN-037, HRN-041, HRN-042, HRN-047, HRN-067, HRN-106, HRN-252 |
| `gl_buffer_sub_data_arena` | HRN-013, HRN-034, HRN-037, HRN-039, HRN-045, HRN-048, HRN-065, HRN-078, HRN-249, HRN-274 |
| `gl_clear` | HRN-017, HRN-086, HRN-140, HRN-185 |
| `gl_clear_color` | HRN-086, HRN-140, HRN-185 |
| `gl_compile_shader` | HRN-014, HRN-058, HRN-059 |
| `gl_create_buffer` | HRN-014, HRN-034, HRN-036, HRN-037, HRN-041, HRN-047, HRN-056, HRN-065, HRN-067, HRN-078, HRN-252 |
| `gl_create_framebuffer` | HRN-085, HRN-121, HRN-190 |
| `gl_create_program` | HRN-014, HRN-058 |
| `gl_create_shader` | HRN-014, HRN-058 |
| `gl_create_texture` | HRN-014, HRN-056, HRN-082, HRN-083, HRN-084 |
| `gl_create_vertex_array` | HRN-077 |
| `gl_delete_buffer` | HRN-034, HRN-056, HRN-069 |
| `gl_delete_texture` | HRN-056, HRN-084 |
| `gl_depth_func` | HRN-186, HRN-187 |
| `gl_depth_mask` | HRN-186 |
| `gl_draw_arrays` | HRN-009, HRN-091, HRN-095, HRN-194, HRN-196, HRN-197, HRN-198, HRN-199 |
| `gl_draw_arrays_instanced` | HRN-095, HRN-101, HRN-106 |
| `gl_draw_elements` | HRN-009, HRN-091, HRN-095, HRN-101, HRN-187 |
| `gl_enable` | HRN-186, HRN-187 |
| `gl_enable_vertex_attrib_array` | HRN-077 |
| `gl_framebuffer_texture_2d` | HRN-085, HRN-121, HRN-190 |
| `gl_get_error` | HRN-010 |
| `gl_get_uniform_location_arena` | HRN-050 |
| `gl_has_extension_arena` | HRN-006, HRN-007 |
| `gl_is_context_lost` | HRN-010 |
| `gl_link_program` | HRN-014, HRN-058 |
| `gl_shader_source_arena` | HRN-058 |
| `gl_tex_image_2d_arena` | HRN-014, HRN-082, HRN-083 |
| `gl_tex_parameter_i` | HRN-057, HRN-082 |
| `gl_uniform_1i` | HRN-050 |
| `gl_uniform_f32v_arena` | HRN-199 |
| `gl_uniform_mat4_arena` | HRN-119 |
| `gl_use_program` | HRN-094 |
| `gl_vertex_attrib_divisor` | HRN-106 |
| `gl_vertex_attrib_pointer` | HRN-077, HRN-209 |
| `gl_viewport` | HRN-017, HRN-098, HRN-128, HRN-272 |
| `raf_cancel` | HRN-001, HRN-174, HRN-248 |
| `raf_request` | HRN-001, HRN-009, HRN-174, HRN-175, HRN-248 |

## Bridge gaps

Ops or host services that ABI v3 (123 ops) does not have. Names are proposals. Council ruling Q3 (2026-12-09): these ops go to a separate Jenevelle bridge change (not created here), WebGL2 slice first (uniform buffers, MRT and drawBuffers, instanced indexed draws, samplers, raster state, 3D and array textures, mipmaps, readback and fences, wheel, focus, fullscreen, monotonic clock, timer, console, fetch), then storage, clipboard, crypto random, PCM audio, gamepad, cursor image and download; WebGPU as a second browser backend is deferred to its own change. The wiring change jenevelle-wasm-gc-wiring is not widened beyond the JWG-008 ruling (Q4: JWG-008 and JWG-009 dropped, ABI v3 digest unchanged).

| Gap | Needed host behaviour | Requirements | Note |
| --- | --- | --- | --- |
| `binding-arrays` | WebGL2 has no binding arrays; no op can supply them | HRN-054, HRN-088, HRN-253 | wasm-gc: the device fails Bevy's bindless checks, so the non-bindless requirements apply (ruling Q1/EXC-HRN-003); native: native GPU host |
| `canvas-set-cursor` | set CSS `cursor` on the canvas (keyword or a PNG data URL `url(data:image/png;base64,...) x y` made by the MoonBit PNG encoder) | HRN-171, HRN-183 | new op (ruling Q4; bridge change second slice) |
| `compute-dispatch` | compute pipeline dispatch | HRN-039, HRN-108, HRN-110, HRN-203, HRN-204 | wasm-gc: never issued on WebGL2, Bevy's CPU paths apply (ruling Q1/EXC-HRN-002; residual exception EXC-HRN-002 covers performance only); native: native GPU host |
| `document-set-title` | `document.title` setter | HRN-157, HRN-177, HRN-178 | new op |
| `dom-aria-mirror` | mirror an accessibility tree into DOM ARIA nodes and route DOM actions back | HRN-184 | new interface (accessibility) |
| `download-blob` | trigger a browser download of a byte blob (PNG bytes from the MoonBit encoder) with a file name | HRN-130 | new op (ruling Q4; bridge change second slice) |
| `drag-drop-listener` | canvas `dragover`/`drop` listener delivering file names and bytes | HRN-165 | new op |
| `fullscreen-request` | Fullscreen API request and exit on the canvas | HRN-178, HRN-267 | new op |
| `gl_bind_buffer_base` | `bindBufferBase(UNIFORM_BUFFER, ...)` for uniform blocks | HRN-013, HRN-041, HRN-050, HRN-118, HRN-127, HRN-249, HRN-261 | new WebGL2 op |
| `gl_bind_buffer_range` | `bindBufferRange` for dynamic uniform offsets | HRN-042, HRN-043, HRN-046, HRN-087, HRN-119 | new WebGL2 op |
| `gl_blend_color` | `blendColor` | HRN-098 | new WebGL2 op |
| `gl_blend_func_separate` | `blendFuncSeparate` and `blendEquationSeparate` | HRN-058 | new WebGL2 op |
| `gl_clear_depth` | `clearDepth` and `clearBufferfv/fi` per attachment | HRN-186 | new WebGL2 op |
| `gl_color_mask` | `colorMask` | HRN-058 | new WebGL2 op |
| `gl_copy_buffer_sub_data` | `copyBufferSubData` for slab growth | HRN-065, HRN-252 | new WebGL2 op |
| `gl_create_query` | `createQuery`/`beginQuery`/`endQuery`/`getQueryParameter` | HRN-076 | new WebGL2 op |
| `gl_create_sampler` | `createSampler`/`samplerParameteri`/`bindSampler` | HRN-014, HRN-057 | new WebGL2 op |
| `gl_cull_face` | `cullFace` (with `gl_enable(CULL_FACE)`) | HRN-058 | new WebGL2 op |
| `gl_draw_buffers` | `drawBuffers` for multiple render targets (prepass, deferred) | HRN-190, HRN-193, HRN-273 | new WebGL2 op |
| `gl_draw_elements_instanced` | `drawElementsInstanced` | HRN-095, HRN-101 | new WebGL2 op |
| `gl_fence_sync` | `fenceSync`/`clientWaitSync` to complete readbacks without stalling | HRN-089, HRN-129, HRN-258 | new WebGL2 op |
| `gl_front_face` | `frontFace` | HRN-058 | new WebGL2 op |
| `gl_generate_mipmap` | `generateMipmap` | HRN-277 | new WebGL2 op (ruling Q1/EXC-HRN-002) |
| `gl_get_buffer_sub_data_arena` | `getBufferSubData` into the staging arena | HRN-089, HRN-258 | new WebGL2 op |
| `gl_get_parameter` | `getParameter` for renderer, vendor and limits (with `WEBGL_debug_renderer_info`) | HRN-006, HRN-019 | new WebGL2 op |
| `gl_get_shader_info_log` | `getShaderInfoLog`/`getProgramInfoLog`/`getShaderParameter`/`getProgramParameter` | HRN-058, HRN-059 | new WebGL2 op |
| `gl_invalidate_framebuffer` | `invalidateFramebuffer` for discard store ops | HRN-086 | new WebGL2 op |
| `gl_polygon_offset` | `polygonOffset` for depth bias | HRN-058 | new WebGL2 op |
| `gl_query_timestamp` | `EXT_disjoint_timer_query_webgl2` timestamps | HRN-076 | new op; extension availability varies by browser |
| `gl_read_pixels_arena` | `readPixels` into the staging arena (screenshots, texture readback) | HRN-089, HRN-129 | new WebGL2 op |
| `gl_renderbuffer_storage_multisample` | `createRenderbuffer`/`renderbufferStorageMultisample`/`framebufferRenderbuffer` for MSAA | HRN-116 | new WebGL2 op |
| `gl_scissor` | `scissor` (with `gl_enable(SCISSOR_TEST)`) | HRN-098 | new WebGL2 op |
| `gl_stencil_func` | `stencilFunc`/`stencilOp`/`stencilMask` | HRN-098 | new WebGL2 op |
| `gl_tex_image_2d_depth` | depth texture upload/allocation formats in `texImage2D`/`texStorage2D` | HRN-188 | extend `gl_tex_image_2d_arena` format set |
| `gl_tex_image_3d` | `texImage3D`/`texSubImage3D` for 3D and array textures (morph targets, LUTs) | HRN-081, HRN-083, HRN-194, HRN-275 | new WebGL2 op |
| `gl_tex_image_cube` | cube map face uploads (`TEXTURE_CUBE_MAP_*` targets) | HRN-200 | extend `gl_tex_image_2d_arena` targets |
| `gl_uniform_block_binding` | `getUniformBlockIndex`/`uniformBlockBinding` | HRN-058, HRN-274 | new WebGL2 op |
| `host-timer` | host timer (`setTimeout`) to wake the loop for Reactive update modes | HRN-175 | new op |
| `ime-composition-listener` | `compositionstart/update/end` listener for IME | HRN-165 | new op |
| `integer-render-targets` | integer colour attachments (`RGBA32UI`, `R8UI`) with `clearBufferuiv` | HRN-193, HRN-273 | extend texture and clear ops |
| `native-channel` | bounded channel between the main and render threads | HRN-011 | no native host is defined (finding F-1) |
| `native-gpu-host` | a GPU API on the native target (for example wgpu-native `webgpu.h` through MoonBit C FFI) | HRN-007, HRN-008, HRN-018, HRN-096, HRN-097, HRN-103, HRN-108, HRN-110, HRN-202, HRN-203, HRN-204, HRN-251, HRN-256, HRN-257, HRN-259 | no native host is defined (finding F-1) |
| `native-thread-spawn` | spawn and join a render thread on the native target | HRN-011, HRN-012 | no native host is defined (finding F-1) |
| `native-window-host` | OS window, event loop, monitors and raw handles on the native target | HRN-163, HRN-170, HRN-174, HRN-177, HRN-182, HRN-270 | no native host is defined (finding F-1) |
| `page-visibility-listener` | `visibilitychange` listener for app lifecycle | HRN-166 | new op |
| `screen-details` | `window.screen` / Window Management API for monitor size, scale and refresh rate | HRN-169, HRN-182, HRN-271 | new op |
| `storage-buffers` | shader storage buffers | HRN-202 | wasm-gc: WebGL2 reports 0 storage buffers per stage, so Bevy's uniform and non-bindless fallbacks and the OIT not-loaded warning apply (ruling Q1/EXC-HRN-003); native: native GPU host |
| `window-device-pixel-ratio` | `devicePixelRatio` read and change listener (`matchMedia` resolution query) | HRN-160, HRN-179 | new op |
| `window-focus-listener` | window `focus`/`blur` listener | HRN-165, HRN-181 | new op |
| `window-resize-listener` | canvas `ResizeObserver` or window `resize` listener | HRN-165, HRN-179 | new op |

Canvas 2D (JWG-008), council ruling Q4: dropped. HRN-130, HRN-171 and HRN-183 encode RGBA pixels to PNG with a MoonBit encoder and use `canvas-set-cursor` (data URL) and `download-blob` from the separate bridge change (Q3). No canvas 2D context is needed.

## Evidence ceiling

Every requirement is at L0 (no implementation, no runner). `checks/requirement` reports `unsupported` and exits 69 for every id. Model-level evidence (L2) is possible later for the pure state machines listed in tasks.md section 3; GPU output needs a frame receipt (headless Chromium gives SwiftShader software rendering only, WIRING-GAPS.md "Headless browser").

## MARS ledger

`libs/hearth/obligations_render_core.mars`, module HearthRenderCore, one `requirement` row per HRN id at `status open`, `scope implementation`, `role gap`, bound with `covers "<uid>" digest "<digest>"` to requirements.json. If-then refusals use `REFUSE`; every other row uses `PROVE`.

## Checks

- `checks/requirement <capability> <id>`: the DrWatt `check` argv of every record; stub until implementation.
- `checks/coverage_check.mjs`: compares coverage.tsv with run/coverage/<crate>.tsv as multisets and checks every mapped id.
