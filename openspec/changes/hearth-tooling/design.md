# Design: hearth-tooling

## Shape of the port

- Each Bevy crate becomes a MoonBit package under `libs/hearth`: `hearth_animation`, `hearth_gizmos`, `hearth_gizmos_render`, `hearth_dev_tools`, `hearth_camera_controller`, `hearth_internal` (plugin groups) and `hearth_android` (Android glue). The MARS subjects use the same names.
- Every package builds on the Wave 1 ECS, schedule, app, state and time packages (HRT-001..HRT-068) and refers to their behaviour instead of restating it. Schedule placement in these requirements (PreUpdate, PostUpdate, Last, FixedMain contexts, system sets and ordering) relies on HRT-039/HRT-040 (Main order).
- Host-free logic (clip and graph data, curve sampling, blending, gizmo buffers and shapes, camera controller math, label resolution, CI event dispatch, schedule data collection) is plain MoonBit and runs the same on native and wasm-gc. Render-facing parts go through the bridge op groups below.
- Floating-point behaviour follows Bevy: `f32` where Bevy uses `f32` (MoonBit `Float`) and `f64` where it uses `f64` (MoonBit `Double`; the pan-orbit controller computes in `DVec3`/`DQuat`). Transcendental functions (`exp`, `atan2`, `sin`, `cos`) use the same libm as the Wave 1 math layer so native and wasm-gc agree to the bit.

### Animation target id width (HXT-004)

Bevy hashes each name length as `usize::to_le_bytes()` (`crates/bevy_animation/src/lib.rs:1371`), so Bevy's own ids are 8-byte-length hashes on 64-bit native targets and 4-byte-length hashes on `wasm32`. Parity per target means Hearth pins 8 bytes on native and 4 bytes on wasm-gc. Consequence, inherited from Bevy: an id computed on native does not equal the id of the same path on wasm-gc, so assets that store ids (for example serialised graphs with mask groups) do not move between targets. The owner may prefer one width on both targets; that would be a deliberate divergence from Bevy on one target and would need an exception row. This is listed in tasks.md 1.6.

## Rust features without a MoonBit counterpart (INVENTORY.md section 2)

| Feature | Where it appears here | Strategy |
| --- | --- | --- |
| F1 derive macros | `#[derive(AnimationEvent)]` (`crates/bevy_animation/macros/src/lib.rs:14`), `#[derive(GizmoConfigGroup)]` (`crates/bevy_gizmos/macros/src/lib.rs:12`), Reflect, Component, Resource, Message derives | A trait implemented by hand or emitted by the Wave 1 code generator. The derive row maps to the requirement that uses the trait (HXT-006, HXT-057); the macro helper fn is NOT-API. |
| F2 SystemParam | `Gizmos` (`crates/bevy_gizmos/src/gizmos.rs:143`) with validation | A Wave 1 system parameter record with an explicit validate step that returns the same error (HXT-062). |
| F3 TypeId / Any | gizmo config store keyed by group type, animation evaluator ids, label priority registry by type id | Stable type keys from the Wave 1 type registry; `downcast-rs` becomes a sum type or a registry lookup. |
| F4 unsafe storage | animation evaluation state, `thread_local` evaluator caches | Safe arrays and maps; per-worker caches become per-system state (MoonBit has one thread per wasm-gc instance). |
| F5 lifetimes | `GizmoBuffer<'w, 's>`, `ArrowBuilder<'a>` builder borrows | Builder records that hold the buffer handle and flush on an explicit `finish`, matching Bevy's `Drop` flush (one draw per builder). |
| F6 Reflect | `AnimatedField` field lookup by name and tuple index (`crates/bevy_animation/src/animation_curves.rs:250`) | Field accessors generated per component; a bad field name aborts as in Bevy (HXT-040). |
| F7 Send/Sync | screen recording worker thread (`crates/bevy_dev_tools/src/easy_screenshot.rs:202`) | A Wave 1 task pool task on native; the recorder is native-only (HXT-118). |
| F8 type-keyed events | `DollyZoomTrigger`, `LookToTrigger`, `RecordScreen`, `ZoomEvent`, `RenderDebugOverlayEvent`, `AnimationEvent` observers | Wave 1 typed messages and observers. |
| F9 async | asset loaders (`AnimationGraphAssetLoader`) | The Wave 1 asset path (callbacks over OP-IO). |
| F10 command queues | `Commands` in gizmo, dev tool and skybox systems | Wave 1 command queues. |

## External crate boundary

| Crate | Version (Cargo.toml) | Used by | Dependent requirements | Port strategy |
| --- | --- | --- | --- | --- |
| petgraph | 0.8 (`serde-1`) | bevy_animation | HXT-022..HXT-033 | MoonBit adjacency list with stable node indices, edges kept in insertion order, postorder walk with sorted children. Source not pinned. |
| ron | 0.12 | bevy_animation, bevy_dev_tools | HXT-027, HXT-029, HXT-030, HXT-123, HXT-124, HXT-127 | Shared RON reader and writer in MoonBit (also needed by other Wave 2 changes); pretty output with "\n" newlines as in Bevy's `PrettyConfig`. Source not pinned. |
| serde | 1 | bevy_animation, bevy_dev_tools | same as ron | Hand-written or generated encode and decode per type. Source not pinned. |
| blake3 | 1.0 | bevy_animation | HXT-004 | Port BLAKE3 to MoonBit and check it against the official BLAKE3 test vectors plus ids computed by Bevy v0.20.1 on both target widths. Source not pinned. |
| uuid | 1.21.0 (`v4`; `js` feature on wasm32) | bevy_animation | HXT-004 | Only `from_u128` and the version 5 / variant bit setting of `Uuid::from_sha1_bytes` (`Builder::from_sha1_bytes`) are used; port those two functions. Source not pinned. |
| downcast-rs | 2 | bevy_animation | HXT-042, HXT-043 | Replaced by sum types (F3). Source not pinned. |
| thiserror | 2 / 2.0 | bevy_animation, bevy_dev_tools | error requirements (HXT-028, HXT-030, HXT-051, HXT-128) | Error enums with the same messages. Source not pinned. |
| derive_more | 2 (`from`) | bevy_animation | none (conversions) | Plain constructor functions. Source not pinned. |
| either | 1.13 | bevy_animation | HXT-044 | Sum type. Source not pinned. |
| thread_local | 1 | bevy_animation | HXT-044 | Per-system state (F4). Source not pinned. |
| smallvec | 1 | bevy_animation | HXT-002 | Plain arrays. Source not pinned. |
| bitvec | 1 | bevy_animation | HXT-033 | Bit array over `UInt64` words. Source not pinned. |
| tracing | 0.1 | bevy_animation, bevy_gizmos_render, bevy_dev_tools | every requirement that logs (for example HXT-041, HXT-162, HXT-114) | Wave 1 log facade with the same levels and messages; warn-once state per call site. Source not pinned. |
| bytemuck | 1.0 | bevy_gizmos_render | HXT-162 | Explicit little-endian packing into arena bytes for `gl_buffer_data_arena`. Source not pinned. |
| x264 | 0.5.0 (not on Windows, feature `screenrecording`) | bevy_dev_tools | HXT-118, HXT-120 | Native-only binding to libx264 through a native host (BG-08); no web counterpart is needed because Bevy's recorder does not build for `wasm32` (it links libx264 and spawns a std thread). Source not pinned. |
| android-activity | 0.6 (Android only) | bevy_android | HXT-170 | Android NDK host glue (BG-10). Source not pinned. |
| syn, quote | 2.0, 1.0 | the two macro crates | none at run time | Not ported: proc-macro build dependencies (F1). |

"Source not pinned" means no copy of the crate source is under `inputs/`; the behaviour above is taken from Bevy's use of the crate only.

## Bridge ops (ABI v3, `selune.web.v3`)

Op names are the WIRING-GAPS op names. Group used by each requirement is on its "Bridge ops" line.

| Group | Ops | Requirements |
| --- | --- | --- |
| OP-FRAME | `raf_request`, `raf_cancel`, `canvas_get_rect`, `canvas_set_size` | 3 |
| OP-INPUT | `canvas_add_pointer_listener`, `canvas_add_key_listener`, `canvas_remove_listener`, `canvas_request_pointer_lock`, `canvas_exit_pointer_lock`, `canvas_pointer_lock_active` | 22 |
| OP-GL-LINES | `gl_create_program`, `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_attach_shader`, `gl_link_program`, `gl_use_program`, `gl_create_buffer`, `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_buffer_sub_data_arena`, `gl_create_vertex_array`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_enable_vertex_attrib_array`, `gl_vertex_attrib_divisor`, `gl_draw_arrays_instanced`, `gl_draw_arrays`, `gl_get_uniform_location_arena`, `gl_uniform_f32v_arena`, `gl_uniform_mat4_arena`, `gl_enable`, `gl_disable`, `gl_blend_func`, `gl_depth_func`, `gl_depth_mask`, `gl_viewport` | 13 |
| OP-GL-TEX | `gl_create_texture`, `gl_bind_texture`, `gl_active_texture`, `gl_tex_image_2d_arena`, `gl_tex_sub_image_2d_arena`, `gl_tex_parameter_i`, `gl_create_framebuffer`, `gl_bind_framebuffer`, `gl_framebuffer_texture_2d`, `gl_check_framebuffer_status`, `gl_uniform_1i` | 10 |
| OP-IO | `opfs_get_root`, `opfs_get_dir_arena`, `opfs_get_file_arena`, `opfs_file_read_into_arena`, `opfs_create_writable`, `opfs_writable_write_arena`, `opfs_writable_close` (native: the host file system) | 17 |

Pointer events cover mouse, pen and touch, so the touch look of the free camera uses OP-INPUT. Cursor locking for the free camera uses pointer lock, which also hides the cursor.

## Bridge gaps

| ID | Missing op or host | Needed by | Note |
| --- | --- | --- | --- |
| BG-01 | Uniform buffer objects: `gl_get_uniform_block_index_arena`, `gl_uniform_block_binding`, `gl_bind_buffer_base`, `gl_bind_buffer_range` (same ops as hearth-3d BG-01) | HXT-111, HXT-113, HXT-161, HXT-162, HXT-165, HXT-174, HXT-181 | The line gizmo uniform (`crates/bevy_gizmos_render/src/lib.rs:224`, with its WebGL 2 padding field at `:236`) and the grid and debug overlay uniforms are bound as uniform blocks. Workaround without the gap: plain `gl_uniform_f32v_arena` per field. |
| BG-02 | Wheel input: `canvas_add_wheel_listener` (deltaX, deltaY, deltaMode) | HXT-135, HXT-144 | ABI v3 has pointer and key listeners only (ops 14-16). Bevy reads `AccumulatedMouseScroll` converted to lines with `MouseScrollPixelsPerLine`. |
| BG-03 | Confined cursor grab: `canvas_set_cursor_grab` with a confined mode | HXT-098 | Browsers offer pointer lock only, no confinement. Bevy itself falls back where the platform lacks Confined (`crates/bevy_window/src/window.rs:767`: "macOS doesn't support Confined and falls back to None"; `crates/bevy_winit/src/winit_windows.rs:445`). Bevy on the web takes the same path: `set_cursor_grab` tries winit's Confined mode and on failure sets grab mode None (`crates/bevy_winit/src/winit_windows.rs:445-447`), and browsers have no confinement, so Bevy on wasm32 runs the drag with an unconfined cursor. Until the gap closes, wasm-gc does the same; this is Bevy behaviour, so no exception is proposed. |
| BG-04 | Pixel readback: `gl_read_pixels_arena` (same as hearth-3d BG-10) | HXT-117, HXT-118, HXT-125 | Screenshots and recorded frames read the rendered window. |
| BG-05 | Browser download of a byte buffer: `host_download_arena` (file name, bytes) | HXT-117, HXT-125 | On `wasm32` Bevy's `save_to_disk` builds a Blob and clicks a download link (`crates/bevy_render/src/view/window/screenshot.rs:208`); OPFS ops cannot show a download. PNG, JPEG and BMP encoding is MoonBit code. |
| BG-06 | Native GPU host (same as hearth-3d BG-15) | HXT-106, HXT-113, HXT-160, HXT-161, HXT-167, HXT-168, HXT-175, HXT-176, HXT-177, HXT-180, HXT-181 | Native rendering of gizmos, overlays, grid and skybox camera. |
| BG-07 | Clocks: `host_monotonic_now_ns` and `host_wall_clock_ms` | HXT-117, HXT-118, HXT-148, HXT-149, HXT-150 | ABI v3 lists no clock op. The pan-orbit input queues use `bevy_platform::time::Instant` (`crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:11`); screenshot and recording names use milliseconds since the Unix epoch. If the Wave 1 time source already reads a monotonic clock, only the wall clock is missing. |
| BG-08 | H.264 encoder on native: libx264 binding | HXT-118, HXT-120 | Native-only, as in Bevy (x264 0.5.0, not Windows). |
| BG-09 | Text rasterisation through `bevy_text` and UI (no canvas 2D path: JWG-008 dropped by council ruling Q4; glyphs rasterise in MoonBit) | HXT-100, HXT-101, HXT-107, HXT-109, HXT-115, HXT-168 | FPS text, diagnostics overlay rows and pointer debug panels are UI text; they depend on the hearth-2d-ui-text change. |
| BG-10 | Android NDK host | HXT-170 | `android-activity` 0.6 application handle. |
| BG-11 | Multisampled render targets (same as hearth-3d BG-07) | HXT-161 | The line pipelines use the view MSAA sample count (`crates/bevy_gizmos_render/src/pipeline_3d.rs:143`). |
| BG-12 | Storage buffers (WebGPU or native) | HXT-106, HXT-180 | The frame time graph material reads a storage buffer; Bevy skips it on WebGL 2 with a warning (HXT-104), so on wasm-gc the warning is the parity behaviour and the graph needs BG-06 on native. |

## Evidence ceiling

- Tier L0: specification only. No requirement has a runner; `checks/requirement` prints `verdict=unsupported` and exits 69 for every id.
- The four checks of this change show that the specification is well formed and complete against the coverage TSVs. They say nothing about the behaviour of any Hearth code.
- Source lines were resolved mechanically from `inputs/bevy-v0.20.1` by anchor text; five were checked again by hand (receipt `spot_check`).

## Checks

1. `python3 -I /home/charl/code/software-factory/skills/ears/scripts/ears_lint.py --openspec --require-ids specs/<capability>/spec.md` for each of the 12 capabilities: 0 defects.
2. `drwatt --root openspec/changes/hearth-tooling validate`: 185 requirements, equal to the number of `### Requirement:` headings.
3. `./bin/selune mars check libs/hearth/obligations_tooling.mars`: OK with 185 rows.
4. `node checks/coverage_check.mjs coverage.tsv . <run/coverage> <selune-bevy-port/requirements.json> bevy_animation bevy_gizmos bevy_gizmos_render bevy_dev_tools bevy_camera_controller bevy_android bevy_dylib bevy_internal`: 0 unmapped, 0 unknown ids.

## MARS ledger

`libs/hearth/obligations_tooling.mars`, module `HearthTooling`, holds one row per requirement: status open, role gap, priority MUST, a trace to the spec anchor, the statement, a note with the Bevy source lines and the planned check, and a `covers` line with the uid and statement digest from requirements.json. Rows for "If ..., then ..." statements use `SHALL REFUSE`; all others use `SHALL PROVE`.
