# Design: hearth-3d

## Shape of the port

Hearth 3D is a set of packages under `libs/hearth` (names follow the capabilities: `light`, `pbr`, `gltf`, `anti_alias`, `post_process`, `solari`). Each package has two layers:

- **Host-free layer**: components, resources, defaults, validation, cluster assignment, cascade bounds, fog falloff, compensation curves, glTF parsing and labels, meshlet asset encoding, Solari allocators. It uses no `extern` and builds for `native` and `wasm-gc` with the same `.mbti`. Requirements that live only here have "Bridge ops: none (host-free)" in their spec entry.
- **Render layer**: extraction into the render world, pipeline keys and specialisation, bind groups, passes. It talks to a `RenderDevice` trait object with two implementations: the Jenevelle WebGL2 device on wasm-gc (ABI v3 ops below) and a native GPU device (bridge gap BG-15). The render graph, phases, `ViewTarget`, camera and mesh assets come from the `bevy_render`, `bevy_core_pipeline`, `bevy_camera` and `bevy_mesh` ports owned by other cells; this change states only what the six crates add on top.

A requirement that says "on the WebGL2 path" describes the wasm-gc device; Hearth reports the same device limits Bevy's `webgl` feature reports (`crates/bevy_pbr/src/render/light.rs:229-244`, `crates/bevy_light/src/cascade.rs:143-152`, `crates/bevy_pbr/src/cluster/mod.rs:64-90`, `crates/bevy_post_process/src/bloom/mod.rs:286`), so the downlevel behaviour matches Bevy on WebGL2.

## Rust features without a MoonBit counterpart (INVENTORY.md section 2)

These are design work, not exceptions. The behaviour is in the requirements; the strategy is here.

| Rust feature in these crates | Example | MoonBit strategy |
| --- | --- | --- |
| Derives: `Component`, `Resource`, `Reflect`, `ExtractComponent`, `ShaderType`, `AsBindGroup` (F1, F6) | `StandardMaterial` (`crates/bevy_pbr/src/pbr_material.rs:27`), `StandardMaterialUniform` (`:1027`) | Pre-build generator (the `libs/jenevelle/codegen` pattern) emits component registration, a reduced `TypeInfo`, `ToJson`/`FromJson` for settings, and std140 or std430 packing functions for every `ShaderType` record. The packing layout is tested byte for byte against the WGSL struct layout. |
| `encase` uniform layout through `ShaderType` | `GpuLights` (`crates/bevy_pbr/src/render/light.rs:209`) | Generated `write_std140(buf : Bytes, offset : Int)`; WebGL2 padding fields (`crates/bevy_pbr/src/deferred/mod.rs:44-49`) are emitted only for the wasm-gc device. |
| Generic materials `MaterialPlugin<M>`, `ExtendedMaterial<B, E>` (F3) | `crates/bevy_pbr/src/material.rs:427`, `crates/bevy_pbr/src/extended_material.rs:151` | `trait Material` with a generated material id; pipelines and caches are keyed by `(MaterialId, key)`; the extension pair is a struct of two trait objects. |
| `Send`/`Sync`, parallel extraction and `Mutex` (F7) | `DefaultGltfImageSampler(Arc<Mutex<..>>)` (`crates/bevy_gltf/src/lib.rs:176`) | Single-threaded `Ref` cell; the main world and render world run in sequence. |
| Bit flags (`bitflags!`) | `MeshPipelineKey` (`crates/bevy_pbr/src/render/mesh.rs:3095`), `StandardMaterialFlags` (`crates/bevy_pbr/src/pbr_material.rs:985`) | `UInt64` constants with the same bit positions, so key round trips (Bevy test `mesh_key_msaa_samples`, HTD-068) hold. |
| `AtomicU64` bitsets | `atomic_u64_zero_bit_iter` (`crates/bevy_pbr/src/render/mesh.rs:4889`) | Plain `FixedArray[UInt64]` (one thread); the iteration order requirement is unchanged. |
| `async` asset loaders (F9) | `GltfLoader` (`crates/bevy_gltf/src/loader/mod.rs:144`), `MeshletMeshLoader` (`crates/bevy_pbr/src/meshlet/asset.rs:196`) | MoonBit `async fn` over the `bevy_asset` port's reader; on wasm-gc the reader uses OPFS ops and the fetch gap BG-13. |
| Shaders in WESL/WGSL, compiled by naga | `crates/bevy_pbr/src/render/*.wesl` | Shader sources are ported once per target by the generator: GLSL ES 3.00 for the wasm-gc device (with the `WEBGL2` shader definitions Bevy uses, e.g. `crates/bevy_pbr/src/render/mesh.rs:3620`) and WGSL for the native device. Shader digests are pinned as in Jenevelle v6 (`inputs/seat-a-jenevelle.md` line 111). |
| Trait objects with type ids for extension handlers (F3) | `ErasedGltfExtensionHandler` (`crates/bevy_gltf/src/loader/extensions/mod.rs:281`) | `&GltfExtensionHandler` trait objects in a registry `Array`; the claimed extension names are strings. |

## External crate boundary

Versions are from each crate's `Cargo.toml` in `inputs/bevy-v0.20.1`. No external source was downloaded; rows that rely on documented behaviour say "source not pinned".

| Crate | Version | Used by | Requirements that depend on it | Port strategy |
| --- | --- | --- | --- | --- |
| gltf | 1.4.0 (features KHR_lights_punctual, KHR_materials_transmission, _ior, _specular, _volume, _unlit, _emissive_strength, KHR_texture_transform, extras, extensions, names, utils) | bevy_gltf | HTD-102..HTD-122, HTD-062 | Port in MoonBit: JSON and GLB container parse, accessors, the listed KHR extensions. Jenevelle `v4_gltf` is prior art. Source not pinned. |
| serde, serde_json | 1.0, 1.0.140 | bevy_gltf | HTD-106, HTD-105 | Replace with MoonBit `@json` and derived `FromJson` with per-field defaults. |
| base64 | 0.23.0 | bevy_gltf | HTD-110, HTD-102 | Port (data URI decode). |
| percent-encoding | 2.1 | bevy_gltf | HTD-111 | Port (URI decode). |
| async-lock | 3.0 | bevy_gltf | HTD-102 | Replace with single-threaded async. |
| wgpu | 30 | bevy_solari | HTD-150..HTD-163 | Replace with the Hearth `RenderDevice`; ray queries and BLAS/TLAS need a native host extern (BG-16). Source not pinned. |
| wgpu-types | 30 | bevy_pbr, bevy_light, bevy_gltf | every render requirement; HTD-112, HTD-115 | Replace with MoonBit enums for formats, topologies, features and limits. |
| naga (through bevy_render and wgpu) | not a direct dependency | all shaders | every render requirement | Replace with pre-translated GLSL ES 3.00 and WGSL (above). Source not pinned. |
| bytemuck | 1 | bevy_pbr, bevy_solari | HTD-051, HTD-094, HTD-158 | Replace with explicit little-endian packing into `Bytes`. |
| bitflags | 2.3 | bevy_pbr | HTD-051, HTD-068 | Replace with `UInt64` constants. |
| fixedbitset | 0.5 | bevy_pbr, bevy_gltf | HTD-067, HTD-108 | Port (small bitset). |
| bitvec | 1 (meshlet_processor) | bevy_pbr | HTD-096 | Port (bitset). |
| smallvec, arrayvec | 1, 0.7 | bevy_pbr, bevy_light, bevy_gltf, bevy_post_process | none directly (storage only) | Replace with `Array`. |
| indexmap | 2 | bevy_pbr | HTD-058 | Replace with MoonBit `Map` (insertion ordered). |
| offset-allocator | 0.2 | bevy_pbr | HTD-066, HTD-041 | Port in MoonBit (pure allocator). Source not pinned. |
| range-alloc | 0.1 (meshlet) | bevy_pbr | HTD-099 | Port in MoonBit. |
| lz4_flex | 0.13, frame format (meshlet) | bevy_pbr | HTD-094 | Port LZ4 frame encode and decode in MoonBit, so meshlet files stay readable by Bevy. Source not pinned. |
| meshopt | 0.6.2 (meshlet_processor) | bevy_pbr | HTD-096 | Port the meshoptimizer clusterisation and simplification used by `from_mesh`; output must satisfy the meshlet invariants, not match bytes. Source not pinned. |
| metis | 0.2.2 (meshlet_processor) | bevy_pbr | HTD-096 | Port graph partitioning (or a native host extern on native only, with the MoonBit port on wasm-gc). Source not pinned. |
| itertools | 0.14 | bevy_pbr, bevy_gltf | none directly | Replace with MoonBit iterators. |
| half | 2.7.1 | bevy_light | HTD-044 | Port f16 conversion. |
| nonmax, static_assertions | 0.5, 1 | bevy_pbr | none directly | Replace with `Option` and tests. |
| thiserror, derive_more | 2, 2 | all | error requirements (HTD-016, HTD-095, HTD-097, HTD-108, HTD-110, HTD-112, HTD-122, HTD-140, HTD-176, HTD-177) | Replace with MoonBit `suberror` types carrying the same messages. |
| tracing | 0.1 | all | warning and error requirements (HTD-007, HTD-079, HTD-100, HTD-101, HTD-128, HTD-131, HTD-151, HTD-168, HTD-169, HTD-175, HTD-178) | Replace with the `bevy_log` port. |
| dlss_wgpu | 6.0.0 (optional, feature dlss) | bevy_anti_alias | HTD-130, HTD-131 | Native: host extern through a C shim to the NVIDIA NGX SDK. Council ruling Q6b: an optional native-only feature, off by default, for supported Windows/Linux RTX Vulkan hosts, built only against an NGX SDK the user supplies; NGX stays out of distributed Hearth artifacts pending licence review, and support detection is required (HTD-131). wasm-gc: EXC-HTD-002. Source not pinned. |
| uuid | 1.21.0 (optional, feature dlss) | bevy_anti_alias | HTD-130 | Port (parse and format the DLSS project id). |

## Bridge ops (ABI v3, `selune.web.v3`)

Op names are those of `docs/jenevelle-wasm-gc/WIRING-GAPS.md`. Each spec entry lists the groups it needs.

| Group | Ops |
| --- | --- |
| OP-FRAME | `bridge_handshake_v3`, `bridge_dispose_v3`, `handle_release_v3`, `arena_register`, `canvas_get_context_webgl2`, `canvas_set_size`, `raf_request`, `raf_cancel`, `gl_viewport`, `gl_clear_color`, `gl_clear` |
| OP-PROGRAM | `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_create_program`, `gl_attach_shader`, `gl_link_program`, `gl_use_program`, `gl_get_uniform_location_arena`, `gl_uniform_1i`, `gl_uniform_1f`, `gl_uniform_f32v_arena`, `gl_uniform_mat4_arena` |
| OP-GEOM | `gl_create_buffer`, `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_buffer_sub_data_arena`, `gl_delete_buffer`, `gl_create_vertex_array`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_i_pointer`, `gl_vertex_attrib_divisor`, `gl_enable_vertex_attrib_array`, `gl_delete_vertex_array`, `gl_draw_arrays`, `gl_draw_arrays_instanced`, `gl_draw_elements` |
| OP-TEX | `gl_create_texture`, `gl_active_texture`, `gl_bind_texture`, `gl_tex_image_2d_arena`, `gl_tex_sub_image_2d_arena`, `gl_tex_parameter_i`, `gl_delete_texture` |
| OP-FBO | `gl_create_framebuffer`, `gl_bind_framebuffer`, `gl_framebuffer_texture_2d`, `gl_check_framebuffer_status`, `gl_blit_framebuffer`, `gl_delete_framebuffer` |
| OP-STATE | `gl_enable`, `gl_disable`, `gl_blend_func`, `gl_depth_func`, `gl_depth_mask` |
| OP-CAPS | `gl_has_extension_arena`, `gl_get_error`, `gl_is_context_lost` |
| OP-IO | `opfs_get_root`, `opfs_get_dir_arena`, `opfs_get_file_arena`, `opfs_file_read_into_arena`, `opfs_create_writable`, `opfs_writable_write_arena`, `opfs_writable_close` |

Today only `handle_release_v3` and the OPFS and Web Locks ops have a MoonBit `extern` (WIRING-GAPS.md summary); every other op above needs the wiring track (change `jenevelle-wasm-gc-wiring`) before a wasm-gc requirement can run.

## Bridge gaps

Ops or host capabilities that ABI v3 does not have. Proposed op names follow the ABI v3 naming style; they are proposals for the wiring track, not edits to it.

| ID | Missing capability | Proposed ops | Requirements that need it |
| --- | --- | --- | --- |
| BG-01 | Uniform buffer objects (views, lights, clusters, materials, skins) | `gl_get_uniform_block_index_arena`, `gl_uniform_block_binding`, `gl_bind_buffer_base`, `gl_bind_buffer_range` | HTD-009, HTD-011, HTD-023, HTD-031..HTD-032, HTD-051..HTD-052, HTD-054, HTD-060, HTD-066, HTD-070..HTD-073, HTD-076, HTD-087, HTD-149 |
| BG-02 | Multiple render targets (prepass normals and motion vectors, deferred G-buffer, TAA history) | `gl_draw_buffers_arena`, `gl_read_buffer` | HTD-080..HTD-082, HTD-092, HTD-127, HTD-143..HTD-144 |
| BG-03 | Instanced indexed draws (batched meshes, shadow casters) | `gl_draw_elements_instanced`, `gl_draw_range_elements` | HTD-026, HTD-058, HTD-066, HTD-070 |
| BG-04 | 3D and array textures (shadow cascades and cube arrays, irradiance volumes, fog density, lightmap slabs, tonemapping lookup textures) | `gl_tex_image_3d_arena`, `gl_tex_sub_image_3d_arena`, `gl_tex_storage_3d`, `gl_framebuffer_texture_layer` | HTD-025, HTD-037, HTD-039, HTD-041, HTD-045, HTD-053, HTD-065, HTD-072, HTD-074, HTD-089 |
| BG-05 | Texture storage, mipmaps and float parameters (environment maps, bloom mip chain, transmission copy) | `gl_tex_storage_2d`, `gl_generate_mipmap`, `gl_tex_parameter_f`, `gl_copy_tex_sub_image_2d` | HTD-034..HTD-037, HTD-040, HTD-046, HTD-093, HTD-135..HTD-136 |
| BG-06 | Compressed textures (KTX2 lookup textures, environment maps, SMAA lookup textures) | `gl_compressed_tex_image_2d_arena`, `gl_compressed_tex_image_3d_arena` | HTD-009, HTD-034, HTD-052..HTD-053, HTD-126 |
| BG-07 | Multisampled renderbuffers (MSAA, MSAA writeback) | `gl_create_renderbuffer`, `gl_bind_renderbuffer`, `gl_renderbuffer_storage_multisample`, `gl_framebuffer_renderbuffer`, `gl_delete_renderbuffer` | HTD-101, HTD-128, HTD-145 |
| BG-08 | Raster state (culling, depth bias, colour masks, separate blending, stencil) | `gl_cull_face`, `gl_front_face`, `gl_polygon_offset`, `gl_color_mask`, `gl_blend_func_separate`, `gl_blend_equation_separate`, `gl_stencil_func`, `gl_stencil_op`, `gl_stencil_mask`, `gl_clear_depth` | HTD-014, HTD-018, HTD-025..HTD-026, HTD-058, HTD-064, HTD-077..HTD-078, HTD-080, HTD-082, HTD-135 |
| BG-09 | Sampler objects (shadow comparison samplers, per-material samplers) | `gl_create_sampler`, `gl_sampler_parameter_i`, `gl_sampler_parameter_f`, `gl_bind_sampler`, `gl_delete_sampler` | HTD-018..HTD-020, HTD-025, HTD-072, HTD-115 |
| BG-10 | Pixel readback for the acceptance scenarios that read pixels | `gl_read_pixels_arena` | test harness for every render requirement |
| BG-11 | GPU timer queries for render diagnostics | `gl_create_query`, `gl_begin_query`, `gl_end_query`, `gl_get_query_parameter` (EXT_disjoint_timer_query_webgl2) | HTD-063 is CPU-side; timer queries serve the `bevy_render` diagnostics owner |
| BG-12 | Compute shaders and storage buffers. WebGL2 has neither. Two options for the owner: (a) fragment-shader emulation on WebGL2 (reductions by render-to-texture, LUTs by full-screen passes); (b) a WebGPU op family (`gpu_request_adapter`, `gpu_request_device`, `gpu_create_buffer`, `gpu_create_compute_pipeline`, `gpu_dispatch_workgroups`, ...) | see options | HTD-033, HTD-040, HTD-045..HTD-046, HTD-075, HTD-091, HTD-098..HTD-099, HTD-138, HTD-153..HTD-154, HTD-158, HTD-162 |
| BG-13 | Network fetch for glTF buffers and images by URL (ABI v3 has OPFS only) | `fetch_into_arena`, `fetch_abort` | HTD-102, HTD-111 |
| BG-14 | Image decode for glTF textures (PNG, JPEG, KTX2 transcoding); owned by the `bevy_image` port, recorded here as a dependency | `image_decode_arena` (createImageBitmap) | HTD-102, HTD-110 |
| BG-15 | Native GPU host: MoonBit native has no GPU binding. Needs a C FFI host (wgpu-native or Vulkan) behind the same `RenderDevice` trait | native `extern "C"` device | HTD-009, HTD-011, HTD-014, HTD-018..HTD-021, HTD-023, HTD-025..HTD-027, HTD-031..HTD-037, HTD-039..HTD-042, HTD-045..HTD-046, HTD-051..HTD-054, HTD-057..HTD-058, HTD-060..HTD-061, HTD-064..HTD-066, HTD-069..HTD-083, HTD-087, HTD-089, HTD-091..HTD-093, HTD-098..HTD-101, HTD-115, HTD-125..HTD-131, HTD-135..HTD-136, HTD-138, HTD-143..HTD-151, HTD-153..HTD-156, HTD-158, HTD-162..HTD-163 |
| BG-16 | Native-only extensions: Vulkan ray queries, BLAS/TLAS builds, 64-bit texture atomics, NVIDIA NGX (DLSS) | native `extern "C"` extensions; NGX per ruling Q6b only as an opt-in build against a user-supplied SDK, never bundled | HTD-098, HTD-130..HTD-131, HTD-150, HTD-153..HTD-154, HTD-156, HTD-158, HTD-163 |

Canvas 2D (JWG-008, dropped by council ruling Q4, run/council/DECISIONS.md): none of the six crates rasterises glyphs or draws with canvas 2D, so no requirement here depends on JWG-008.

## Council rulings applied (second correction pass, 2026-12-09)

Rulings from `run/council/DECISIONS.md`; each fix is written in its requirement as a "Deviation from Bevy v0.20.1" line with file:line, each copy as a "Known Bevy quirk" line.

| Ruling | Decision | Requirements |
| --- | --- | --- |
| Q1/EXC-HTD-001 | accept | HTD-151 (warning and skip), exception row EXC-HTD-001 |
| Q1/EXC-HTD-002 | accept | HTD-130, HTD-131, exception row EXC-HTD-002 |
| Q1/EXC-HTD-003 | modify (narrowed to GPU meshlet rendering on WebGL2) | HTD-098, HTD-099, HTD-100, new HTD-174 |
| Q5e, Q6d/D14 | fix: no process exit | HTD-100, HTD-101 |
| Q6b | DLSS optional native-only feature | HTD-130 |
| Q6c | WebGL2 limits as backend-keyed Where clauses | HTD-031..HTD-033, HTD-073, HTD-076, HTD-091, HTD-092, HTD-127, HTD-128, HTD-136, HTD-138, HTD-143, new HTD-170, HTD-171, HTD-173, HTD-178 |
| Q6d/D01 | fix: ray reconstruction gated on its own support | HTD-131 |
| Q6d/D02, Q6d/D13 | real ids (already HTD-164, HTD-165; no placeholder left) | HTD-164, HTD-165 |
| Q6d/D03, D04, D05 | copy-bevy | HTD-040, HTD-046, HTD-047; HTD-039; HTD-040 |
| Q6d/D06 | keep HTD-166 | HTD-166 |
| Q6d/D07 | remap (coverage already on HTD-033) | HTD-033 |
| Q6d/D08 | copy-bevy | HTD-022 |
| Q6d/D09, D10, D11 | state precondition, follow code gate, add directional limit | HTD-092, HTD-091, HTD-089 |
| Q6d/D12 | trim sentences (every requirement sentence is now under 500 UTF-16 units except where noted in corrections2.tsv) | all |
| Q6d/D15 | fix: per-view deferred pass id | HTD-082 |
| Q6d/D16 | copy-bevy | HTD-144 |
| Q6d/D17 | keep scenario, map resource and setter | HTD-163 |
| Q5-rule | further Bevy bugs found in this pass | see "Deviation" and "Known Bevy quirk" lines; listed in corrections2.tsv |

No ruling for this change names a new bridge op, so the bridge-gap table above is unchanged apart from the BG-16 NGX note.

## Evidence ceiling

| Tier | What can reach it |
| --- | --- |
| L0 | Every requirement once `libs/hearth` tests exist; today none, no code exists. Render requirements reach L0 on native only after BG-15, and on wasm-gc only after the wiring track and BG-10 (headless Chromium on WSL2 renders with SwiftShader only, WIRING-GAPS.md "Headless browser"). |
| L1 | Candidate Quint models (tasks.md section 3): cluster tiling, Solari allocators, TLAS capacity, persistent buffer ranges, specialisation cache invalidation. |
| L2 | Pure kernels through `moon prove`: HTD-085, HTD-142, HTD-134, HTD-157, HTD-159, HTD-029, HTD-017. |
| L3 | Not planned. |

## Checks

Each manifest record runs `bash checks/requirement <capability> <id>`, which prints `verdict=unsupported` and exits 69 until the implementation exists. `checks/coverage_check.mjs` (Node, run under the memory cap) checks `coverage.tsv` against the coverage denominator.

## MARS ledger

`libs/hearth/obligations_3d.mars`, module `Hearth3d`, `source drwatt` bound to this change's `requirements.json`, one row per requirement, `status open`, `scope implementation`, `role gap`, with `covers "<uid>" digest "<digest>"`. Verbs: `REFUSE` for HTD-016, HTD-095, HTD-097, HTD-108, HTD-110, HTD-112, HTD-122, HTD-140, HTD-176, HTD-177; `PROVE` for the rest. Subjects: `hearth_light`, `hearth_pbr`, `hearth_gltf`, `hearth_anti_alias`, `hearth_post_process`, `hearth_solari`.
