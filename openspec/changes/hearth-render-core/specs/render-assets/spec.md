# Hearth render assets, meshes on the GPU, textures, materials and readback

## ADDED Requirements

### Requirement: HRN-067 Render asset extraction and preparation

When a source asset whose render asset usage includes the render world is added or modified, the Hearth render asset plugin shall extract it into the render world during extraction and prepare it into its GPU form in the PrepareAssets set, storing the result in RenderAssets under the same asset id in place of any previous GPU form.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:135`, `crates/bevy_render/src/render_asset.rs:293`, `crates/bevy_render/src/render_asset.rs:393`, `crates/bevy_render/src/render_asset.rs:452`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a mesh asset added to the main world
- **WHEN** one update runs
- **THEN** RenderAssets holds a prepared GPU mesh under the same asset id

#### Scenario: Edge case

- **GIVEN** a mesh asset whose render asset usage is main world only
- **WHEN** one update runs
- **THEN** RenderAssets holds no GPU mesh for that asset id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-067 fails

### Requirement: HRN-068 Render asset unload after extraction

Where a source asset is marked for the render world only, the Hearth render asset plugin shall move its heavy data into the render world and leave the main-world asset with metadata only.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:349`, `crates/bevy_render/src/render_asset.rs:353`, `crates/bevy_render/src/texture/gpu_image.rs:43`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an image asset marked render-world only
- **WHEN** it is extracted
- **THEN** the main-world image keeps its size and format but holds no pixel data

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-068 fails

### Requirement: HRN-069 Removed render assets

When the last handle to a source asset is dropped, the Hearth render asset plugin shall remove its prepared GPU form from RenderAssets and call the unload hook of its render asset type in the next PrepareAssets run.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:335`, `crates/bevy_render/src/render_asset.rs:444`, `crates/bevy_render/src/render_asset.rs:445`.

Bridge ops: `gl_delete_buffer`.

#### Scenario: Acceptance

- **GIVEN** a prepared mesh asset
- **WHEN** every handle to the mesh is dropped and one update runs
- **THEN** RenderAssets no longer holds the mesh and the unload hook ran once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-069 fails

### Requirement: HRN-070 Retry of render asset preparation

If preparing a render asset returns the retry-next-update error, then the Hearth render asset plugin shall keep the extracted asset in PrepareNextFrameAssets and prepare it again on the next update, dropping the queued copy in favour of a newer extraction or a removal of the same asset in that update.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:403`, `crates/bevy_render/src/render_asset.rs:431`, `crates/bevy_render/src/render_asset.rs:470`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a material whose texture is not prepared yet
- **WHEN** preparation returns retry and the texture is then prepared
- **THEN** the material is prepared on the following update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-070 fails

### Requirement: HRN-071 Render asset dependency order

Where a render asset plugin names another render asset type as a dependency, the Hearth render asset plugin shall run the preparation of the dependent type after the preparation of the dependency in the same frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:148`, `crates/bevy_render/src/render_asset.rs:169`, `crates/bevy_render/src/render_asset.rs:181`, `crates/bevy_render/src/mesh/mod.rs:46`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh render asset plugin that depends on the GPU image type
- **WHEN** both assets are added and one update runs
- **THEN** the image prepares before the mesh in that frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-071 fails

### Requirement: HRN-072 Per-frame upload byte limit

Where a per-frame upload byte limit is set, the Hearth render asset plugin shall defer to the next frame each asset with a known byte length once the bytes written in that frame reach the limit, finishing the asset that crosses it, never deferring assets without a byte length, and resetting the count in the render Cleanup set.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:415`, `crates/bevy_render/src/render_asset.rs:574`, `crates/bevy_render/src/lib.rs:440`, `crates/bevy_render/src/lib.rs:472`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a limit of 1000 bytes and three assets of 600 bytes each
- **WHEN** one frame prepares assets
- **THEN** two assets prepare in that frame and the third prepares in the next frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-072 fails

### Requirement: HRN-073 Erased render assets

The Hearth erased render asset plugin shall extract, prepare, retry, budget and remove type-erased render assets with the same rules as typed render assets, keyed by the untyped asset id, except that a render-world-only asset is removed from its main-world collection on extraction.

Source: Bevy v0.20.1 `crates/bevy_render/src/erased_render_asset.rs:123`, `crates/bevy_render/src/erased_render_asset.rs:280`, `crates/bevy_render/src/erased_render_asset.rs:338`, `crates/bevy_render/src/erased_render_asset.rs:372`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an erased material asset added and later every handle to it dropped
- **WHEN** one update runs before and one after the handles are dropped
- **THEN** the erased asset store holds it after the first and not after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-073 fails

### Requirement: HRN-074 Render asset diagnostics

Where a render asset diagnostic plugin is added, the Hearth diagnostics shall read the number of prepared assets of that type during each extraction and record it in the next PreUpdate under render_asset/<render asset type name>, or erased_render_asset/<type name> for erased render assets.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/render_asset_diagnostic_plugin.rs:70`, `crates/bevy_render/src/diagnostic/render_asset_diagnostic_plugin.rs:60`, `crates/bevy_render/src/diagnostic/render_asset_diagnostic_plugin.rs:27`, `crates/bevy_render/src/diagnostic/erased_render_asset_diagnostic_plugin.rs:31`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the render asset diagnostic plugin for render meshes and three meshes prepared in an earlier frame
- **WHEN** two further updates run
- **THEN** the diagnostic for the render mesh path reports 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-074 fails

### Requirement: HRN-075 Mesh allocator diagnostics

Where the mesh allocator diagnostic plugin is added, the Hearth diagnostics shall read the mesh allocator slab count, total slab size in bytes and number of index allocations during each extraction and record them in the next PreUpdate.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/mesh_allocator_diagnostic_plugin.rs:78`, `crates/bevy_render/src/diagnostic/mesh_allocator_diagnostic_plugin.rs:63`, `crates/bevy_render/src/mesh/allocator.rs:357`, `crates/bevy_render/src/slab_allocator.rs:980`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the plugin and two allocated indexed meshes
- **WHEN** two further updates run
- **THEN** the allocation count diagnostic reports 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-075 fails

### Requirement: HRN-076 GPU render diagnostics

Where the render diagnostics plugin is added, the Hearth diagnostics shall record the CPU elapsed time in milliseconds of each closed render span under render/<span path>/elapsed_cpu and, only where the device reports the TIMESTAMP_QUERY and TIMESTAMP_QUERY_INSIDE_ENCODERS features, also TIMESTAMP_QUERY_INSIDE_PASSES for a span inside a pass, and fewer than 256 timestamps were written in that frame, its GPU elapsed time in milliseconds under render/<span path>/elapsed_gpu, moving them into the diagnostics store in PreUpdate.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/mod.rs:67`, `crates/bevy_render/src/diagnostic/mod.rs:127`, `crates/bevy_render/src/diagnostic/internal.rs:248`, `crates/bevy_render/src/diagnostic/internal.rs:330`, `crates/bevy_render/src/diagnostic/internal.rs:334`, `crates/bevy_render/src/diagnostic/internal.rs:338`, `crates/bevy_render/src/diagnostic/internal.rs:515`, `crates/bevy_render/src/diagnostic/internal.rs:523`, `crates/bevy_render/src/diagnostic/internal.rs:573`, `crates/bevy_render/src/diagnostic/internal.rs:727`.

Bridge ops: none (host-free); bridge gaps: `gl_query_timestamp`, `gl_create_query`.

#### Scenario: Acceptance

- **GIVEN** the render diagnostics plugin and a pass span named main_pass
- **WHEN** one frame renders and the next update runs
- **THEN** the diagnostics store holds a CPU time entry for render/main_pass/elapsed_cpu

#### Scenario: Edge case

- **GIVEN** the render diagnostics plugin on a WebGL2 device, which reports no TIMESTAMP_QUERY feature, and a pass span named main_pass
- **WHEN** one frame renders and the next update runs
- **THEN** the diagnostics store holds render/main_pass/elapsed_cpu and no render/main_pass/elapsed_gpu entry

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-076 fails

### Requirement: HRN-077 Mesh render asset

When a mesh asset is prepared, the Hearth renderer shall produce a render mesh holding its vertex count, AABB center, vertex buffer layout, buffer info with index count and index format, and pipeline key bits for its primitive topology and, where morph support is enabled, morph target presence.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/mod.rs:236`, `crates/bevy_render/src/mesh/mod.rs:265`, `crates/bevy_render/src/mesh/mod.rs:284`.

Bridge ops: `gl_create_vertex_array`, `gl_vertex_attrib_pointer`, `gl_enable_vertex_attrib_array`.

#### Scenario: Acceptance

- **GIVEN** a triangle list mesh of 3 vertices with u16 indices
- **WHEN** it is prepared
- **THEN** the render mesh reports triangle list, indexed with u16 and 3 vertices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-077 fails

### Requirement: HRN-078 Mesh allocator slabs

The Hearth mesh allocator shall place each extracted mesh's vertex data and any index, metadata and morph target data in slabs keyed by element layout, sharing a general slab among equal layouts except that each of these gets its own slab: data whose size is at or above the smaller of the large threshold and the maximum slab size, vertex data where the adapter lacks the BASE_VERTEX downlevel flag as on WebGL2, and metadata where the device reports zero storage buffers per shader stage as on WebGL2, and return the buffer slice of each part.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/allocator.rs:229`, `crates/bevy_render/src/mesh/allocator.rs:420`, `crates/bevy_render/src/mesh/allocator.rs:441`, `crates/bevy_render/src/mesh/allocator.rs:459`, `crates/bevy_render/src/mesh/allocator.rs:467`, `crates/bevy_render/src/lib.rs:625`, `crates/bevy_render/src/slab_allocator.rs:682`, `crates/bevy_render/src/slab_allocator.rs:699`, `crates/bevy_render/src/mesh/allocator.rs:309`.

Bridge ops: `gl_create_buffer`, `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a platform with base-vertex support and two small meshes with the same vertex layout
- **WHEN** both are allocated
- **THEN** their vertex slices lie in one slab at different ranges

#### Scenario: Edge case

- **GIVEN** an adapter without the BASE_VERTEX downlevel flag such as WebGL2 and two meshes with the same vertex layout
- **WHEN** both are allocated
- **THEN** each vertex slice lies in its own slab

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-078 fails

### Requirement: HRN-079 Mesh allocator frees on change

When a mesh is re-extracted, modified in place or removed, the Hearth mesh allocator shall free its previous allocations of every element class before allocating new data.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/allocator.rs:249`, `crates/bevy_render/src/mesh/allocator.rs:629`, `crates/bevy_render/src/mesh/allocator.rs:640`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with vertex, index and morph data
- **WHEN** it is re-extracted without morph data
- **THEN** its morph allocation is freed and the slab space returns

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-079 fails

### Requirement: HRN-080 Mesh allocator slab stability

When the same mesh data is re-extracted or modified in place without a change of size, the Hearth mesh allocator shall keep the slab count and total slab size unchanged and reclaim the slab of a replaced vertex layout.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/allocator.rs:629`, `crates/bevy_render/src/slab_allocator.rs:532`, `crates/bevy_render/src/slab_allocator.rs:958`, `crates/bevy_render/src/mesh/allocator.rs:1025`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh allocated once
- **WHEN** it is re-extracted ten times
- **THEN** the slab count and total slab size stay the same

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-080 fails

### Requirement: HRN-081 Morph target textures

Where the morph cargo feature is enabled and the device reports zero storage buffers per shader stage as on WebGL2, the Hearth renderer shall pack a mesh's morph target displacements into a 3D R32Float image with width and height at most 2048 and one layer per target, and create no image for a mesh with more than 256 targets or too many components.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/morph.rs:46`, `crates/bevy_render/src/mesh/morph.rs:54`, `crates/bevy_render/src/mesh/morph.rs:58`, `crates/bevy_render/src/mesh/morph.rs:82`, `crates/bevy_render/src/mesh/morph.rs:137`, `crates/bevy_render/src/mesh/morph.rs:173`, `crates/bevy_render/src/mesh/mod.rs:273`, `crates/bevy_render/src/lib.rs:625`, `crates/bevy_mesh/src/morph.rs:12`, `crates/bevy_mesh/src/morph.rs:15`.

Bridge ops: none (host-free); bridge gaps: `gl_tex_image_3d`.

#### Scenario: Acceptance

- **GIVEN** a platform without storage buffers and a mesh with 2 morph targets of 3000 vertices
- **WHEN** its morph image is built
- **THEN** the image width and height are at most 2048, it has 2 layers and it holds every displacement

#### Scenario: Edge case

- **GIVEN** a platform with storage buffers and a mesh with morph targets
- **WHEN** the mesh is prepared
- **THEN** no morph image is created and the displacements are stored in a mesh allocator morph target slab

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-081 fails

### Requirement: HRN-082 GPU images

When an image asset is prepared, the Hearth renderer shall create a GPU image holding a texture, reusing an unchanged and writable previous texture, a view from the image's view descriptor or the default one, the image's own sampler or else the default sampler, and its texture descriptor, and report the aspect ratio as width divided by height.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/gpu_image.rs:63`, `crates/bevy_render/src/texture/gpu_image.rs:70`, `crates/bevy_render/src/texture/gpu_image.rs:149`, `crates/bevy_render/src/texture/gpu_image.rs:165`, `crates/bevy_render/src/texture/gpu_image.rs:186`.

Bridge ops: `gl_create_texture`, `gl_bind_texture`, `gl_tex_image_2d_arena`, `gl_tex_parameter_i`.

#### Scenario: Acceptance

- **GIVEN** an 8 by 4 RGBA image
- **WHEN** it is prepared
- **THEN** the GPU image size is 8 by 4 and its aspect ratio is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-082 fails

### Requirement: HRN-083 Fallback images

The Hearth renderer shall provide 1 by 1 opaque white fallback images for each texture view dimension with 6 layers for cube views, a zero-valued fallback, a cube fallback and a lazily created fallback per sample count and format, and bind the fallback for the binding's dimension to each optional image binding that has no handle.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/fallback_image.rs:67`, `crates/bevy_render/src/texture/fallback_image.rs:144`, `crates/bevy_render/src/texture/fallback_image.rs:208`, `crates/bevy_render/src/texture/fallback_image.rs:259`, `crates/bevy_render/macros/src/as_bind_group.rs:634`, `crates/bevy_render/macros/src/as_bind_group.rs:636`, `crates/bevy_render/macros/src/as_bind_group.rs:589`.

Bridge ops: `gl_create_texture`, `gl_tex_image_2d_arena`; bridge gaps: `gl_tex_image_3d`.

#### Scenario: Acceptance

- **GIVEN** a material whose optional 2D image binding has no image handle
- **WHEN** the bind group prepares
- **THEN** the binding uses the white 1 by 1 2D fallback image

#### Scenario: Edge case

- **GIVEN** a material whose image handle is set but the image is not prepared yet
- **WHEN** the bind group prepares
- **THEN** preparation returns the retry-next-update error and no fallback image is bound

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-083 fails

### Requirement: HRN-084 Texture cache

The Hearth texture cache shall return an untaken cached texture with an equal descriptor before creating a new one, clear every taken flag at each Cleanup update, and drop a texture at the third Cleanup update counted from the frame of its last request.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/texture_cache.rs:38`, `crates/bevy_render/src/texture/texture_cache.rs:92`, `crates/bevy_render/src/texture/texture_cache.rs:99`, `crates/bevy_render/src/texture/mod.rs:42`.

Bridge ops: `gl_create_texture`, `gl_delete_texture`.

#### Scenario: Acceptance

- **GIVEN** a cached texture requested only in frame 1
- **WHEN** frames 1, 2 and 3 run
- **THEN** the cache still holds it after frame 2 and no longer holds it after frame 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-084 fails

### Requirement: HRN-085 Manual texture views

The Hearth renderer shall let a camera target a manual texture view registered under a handle and use the view size and format for that target.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:243`, `crates/bevy_render/src/camera.rs:265`, `crates/bevy_render/src/camera.rs:298`, `crates/bevy_render/src/texture/manual_texture_view.rs:54`.

Bridge ops: `gl_create_framebuffer`, `gl_framebuffer_texture_2d`.

#### Scenario: Acceptance

- **GIVEN** a manual texture view of 64 by 64 registered under handle 1 and a camera targeting it
- **WHEN** the camera extracts
- **THEN** the camera target size is 64 by 64

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-085 fails

### Requirement: HRN-086 Colour and depth attachments

The Hearth renderer shall clear a colour attachment that has a clear colour on its first use and load it on later uses, and clear a depth or stencil attachment that has a clear value on each use up to and including its first storing use, loading it after that until it is prepared for a new frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/texture_attachment.rs:41`, `crates/bevy_render/src/texture/texture_attachment.rs:286`, `crates/bevy_render/src/texture/texture_attachment.rs:298`, `crates/bevy_render/src/texture/texture_attachment.rs:376`.

Bridge ops: `gl_clear_color`, `gl_clear`; bridge gaps: `gl_invalidate_framebuffer`.

#### Scenario: Acceptance

- **GIVEN** a colour attachment with a red clear value used by two passes
- **WHEN** one frame renders
- **THEN** the first pass clears to red and the second pass loads the first pass output

#### Scenario: Edge case

- **GIVEN** a depth attachment with a clear value used by a pass that discards and then by two passes that store
- **WHEN** one frame renders
- **THEN** the first two passes clear and the third pass loads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-086 fails

### Requirement: HRN-087 Material bind group allocation

The Hearth renderer shall allocate each prepared material a binding id, placing a material that uses bindless resources in the first slab that accepts it and reusing that slab's most recently freed slot, and placing every other material, including any material on a device that fails Bevy's bindless feature and limit checks such as WebGL2, in the most recently freed bind group index with slot 0, before opening a new slot or group.

Source: Bevy v0.20.1 `crates/bevy_render/src/material_bind_groups.rs:568`, `crates/bevy_render/src/material_bind_groups.rs:959`, `crates/bevy_render/src/material_bind_groups.rs:1100`, `crates/bevy_render/src/material_bind_groups.rs:2198`, `crates/bevy_render/src/material_bind_groups.rs:2384`, `crates/bevy_render/src/material_bind_groups.rs:2444`, `crates/bevy_render/src/material_bind_groups.rs:2747`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** two non-bindless materials allocated and the first freed
- **WHEN** a third material is allocated
- **THEN** it takes the freed bind group index with slot 0

#### Scenario: Edge case

- **GIVEN** a material declaring bindless resources on a WebGL2 device, which reports zero storage buffers per shader stage and no TEXTURE_BINDING_ARRAY feature
- **WHEN** two such materials are allocated
- **THEN** they take bind group indices 0 and 1, each with slot 0, and no bindless slab is created

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-087 fails

### Requirement: HRN-088 Bindless material slabs

Where a material declares a bindless slab resource limit that resolves above 1 and the device reports the TEXTURE_BINDING_ARRAY feature, also BUFFER_BINDING_ARRAY when the material has buffer binding arrays, at least one storage buffer per shader stage and at least the material's sampler binding count times that limit binding-array sampler elements per shader stage, the Hearth renderer shall place the material in bindless slabs, admitting it into a slab only if the slab is empty or the slab's allocated resource count plus the new resources the material needs stays within the slab resource limit, and the slab has a freed slot or at most 65535 live allocations, else trying the next slab or creating one, and write each material slot's resource indices into the slab's index tables.

Source: Bevy v0.20.1 `crates/bevy_render/src/material_bind_groups.rs:2198`, `crates/bevy_render/macros/src/as_bind_group.rs:990`, `crates/bevy_render/src/material_bind_groups.rs:2747`, `crates/bevy_render/src/material_bind_groups.rs:959`, `crates/bevy_render/src/material_bind_groups.rs:1091`, `crates/bevy_render/src/material_bind_groups.rs:1105`, `crates/bevy_render/src/material_bind_groups.rs:836`, `crates/bevy_render/src/render_resource/bindless.rs:32`, `crates/bevy_render/src/render_resource/bindless.rs:307`.

Bridge ops: none (host-free); bridge gaps: `binding-arrays`.

#### Scenario: Acceptance

- **GIVEN** one bindless slab whose allocated resource count equals its slab resource limit
- **WHEN** a material needing one new resource is allocated
- **THEN** it is placed in a new slab and the index table entries of its slot point at its resources

#### Scenario: Edge case

- **GIVEN** an empty bindless slab and a material needing more resources than the slab resource limit
- **WHEN** the material is allocated
- **THEN** it is placed in that slab

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-088 fails

### Requirement: HRN-089 GPU readback

While an entity holds a Readback component, the Hearth renderer shall copy the texture, the whole buffer or the buffer range into a mappable buffer after the render commands of each frame whose named texture or buffer is prepared, and trigger ReadbackComplete on that entity with the copied bytes during a later extraction.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_readback.rs:294`, `crates/bevy_render/src/renderer/mod.rs:104`, `crates/bevy_render/src/gpu_readback.rs:401`, `crates/bevy_render/src/gpu_readback.rs:275`, `crates/bevy_render/src/gpu_readback.rs:82`, `crates/bevy_render/src/gpu_readback.rs:305`, `crates/bevy_render/src/gpu_readback.rs:335`.

Known Bevy quirk: texture readback bytes keep wgpu's row padding, each row rounded up to a multiple of 256 bytes, `crates/bevy_render/src/gpu_readback.rs:431`.

Bridge ops: none (host-free); bridge gaps: `gl_read_pixels_arena`, `gl_get_buffer_sub_data_arena`, `gl_fence_sync`.

#### Scenario: Acceptance

- **GIVEN** an entity with a readback of a 4-byte buffer holding 1, 2, 3, 4
- **WHEN** one frame renders and the copy completes
- **THEN** ReadbackComplete fires on the entity with bytes 1, 2, 3, 4

#### Scenario: Edge case

- **GIVEN** an entity with a texture readback of an image that is not prepared yet
- **WHEN** one frame renders and the image is prepared before the next frame
- **THEN** no copy is issued in the first frame and the copy is issued in the next frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-089 fails

### Requirement: HRN-090 One-shot readback

When an entity holds ReadbackOnce, the Hearth renderer shall issue its readback copy once, in the first frame whose source is prepared, and despawn the entity after triggering its first ReadbackComplete.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_readback.rs:118`, `crates/bevy_render/src/gpu_readback.rs:58`, `crates/bevy_render/src/gpu_readback.rs:145`, `crates/bevy_app/src/sub_app.rs:575`, `crates/bevy_app/src/main_schedule.rs:290`.

Deviation from Bevy v0.20.1: Bevy removes Readback and ReadbackOnce in the next First schedule without checking whether a copy was issued or completed and never despawns the entity, so a ReadbackOnce spawned in Startup never fires, contradicting the ReadbackOnce doc comment that the entity is despawned after the first ReadbackComplete, `crates/bevy_render/src/gpu_readback.rs:118`, `crates/bevy_render/src/gpu_readback.rs:145`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity spawned during Update with ReadbackOnce for a prepared 4-byte buffer holding 1, 2, 3, 4
- **WHEN** updates run until the copy completes and two more updates run
- **THEN** ReadbackComplete fires exactly once with bytes 1, 2, 3, 4 and the entity is despawned after it

#### Scenario: Edge case

- **GIVEN** an entity spawned with ReadbackOnce for a prepared buffer during Startup
- **WHEN** updates run until the copy completes
- **THEN** ReadbackComplete fires exactly once and the entity is then despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-090 fails

### Requirement: HRN-257 Pipeline statistics diagnostics

Where the render diagnostics plugin is added and the device reports the PIPELINE_STATISTICS_QUERY feature, the Hearth diagnostics shall record for each of the first 128 pass spans of a frame the vertex_shader_invocations, clipper_invocations, clipper_primitives_out and fragment_shader_invocations counts under render/<span path>/ for a render pass and the compute_shader_invocations count for a compute pass.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/internal.rs:261`, `crates/bevy_render/src/diagnostic/internal.rs:353`, `crates/bevy_render/src/diagnostic/internal.rs:463`, `crates/bevy_render/src/diagnostic/internal.rs:642`, `crates/bevy_render/src/diagnostic/internal.rs:671`, `crates/bevy_render/src/diagnostic/mod.rs:159`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** the render diagnostics plugin on a device with PIPELINE_STATISTICS_QUERY and a render pass span named main_pass
- **WHEN** one frame renders and the statistics buffer is mapped
- **THEN** the diagnostics hold render/main_pass/vertex_shader_invocations, clipper_invocations, clipper_primitives_out and fragment_shader_invocations and no compute_shader_invocations entry

#### Scenario: Edge case

- **GIVEN** the render diagnostics plugin on a WebGL2 device, which lacks PIPELINE_STATISTICS_QUERY, and a render pass span named main_pass
- **WHEN** one frame renders and the next update runs
- **THEN** only render/main_pass/elapsed_cpu is recorded for that span

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-257 fails

### Requirement: HRN-258 Readback failures without process exit

If a Readback buffer range ends past the end of its buffer or mapping a readback buffer fails, then the Hearth renderer shall log an error, issue or deliver no data for that request and trigger no ReadbackComplete for it, and keep running.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_readback.rs:337`, `crates/bevy_render/src/gpu_readback.rs:341`, `crates/bevy_render/src/gpu_readback.rs:408`, `crates/bevy_render/src/gpu_readback.rs:409`.

Deviation from Bevy v0.20.1: Bevy panics on a range past the buffer end and on a failed map, terminating the process, `crates/bevy_render/src/gpu_readback.rs:341`, `crates/bevy_render/src/gpu_readback.rs:409`.

Bridge ops: none (host-free); bridge gaps: `gl_get_buffer_sub_data_arena`, `gl_fence_sync`.

#### Scenario: Acceptance

- **GIVEN** an entity with Readback buffer_range of start 8 and size 8 on a 12-byte buffer
- **WHEN** one frame renders and two more updates run
- **THEN** an error is logged, no ReadbackComplete fires for the entity and the app keeps running

#### Scenario: Edge case

- **GIVEN** an entity with Readback buffer_range of start 4 and size 8 on a 12-byte buffer
- **WHEN** one frame renders and the copy completes
- **THEN** ReadbackComplete fires with the 8 bytes at offsets 4 to 11 and no error is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-258 fails
