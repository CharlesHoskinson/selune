# Hearth render assets, meshes on the GPU, textures, materials and readback

## ADDED Requirements

### Requirement: HRN-067 Render asset extraction and preparation

When a source asset is added or modified, the Hearth render asset plugin shall extract it into the render world and prepare it into its GPU form in the PrepareAssets set, storing the result in RenderAssets under the same asset id.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:47`, `crates/bevy_render/src/render_asset.rs:118`, `crates/bevy_render/src/render_asset.rs:220`, `crates/bevy_render/src/render_asset.rs:393`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a mesh asset added to the main world
- **WHEN** one update runs
- **THEN** RenderAssets holds a prepared GPU mesh under the same asset id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-067 fails

### Requirement: HRN-068 Render asset unload after extraction

Where a source asset is marked for the render world only, the Hearth render asset plugin shall move its heavy data into the render world and leave the main-world asset with metadata only.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:58`, `crates/bevy_render/src/render_asset.rs:349`.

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

When a source asset is removed, the Hearth render asset plugin shall remove its prepared GPU form from RenderAssets and call the unload hook of its render asset type.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:89`, `crates/bevy_render/src/render_asset.rs:445`.

Bridge ops: `gl_delete_buffer`.

#### Scenario: Acceptance

- **GIVEN** a prepared mesh asset
- **WHEN** the source asset is removed and one update runs
- **THEN** RenderAssets no longer holds the mesh and the unload hook ran once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-069 fails

### Requirement: HRN-070 Retry of render asset preparation

If preparing a render asset returns the retry-next-update error, then the Hearth render asset plugin shall keep the extracted asset in PrepareNextFrameAssets and prepare it again on the next update.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:20`, `crates/bevy_render/src/render_asset.rs:379`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:118`, `crates/bevy_render/src/render_asset.rs:157`.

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

Where a per-frame upload byte limit is set, the Hearth render asset plugin shall stop preparing further assets in a frame once the bytes written reach the limit, finishing the asset that crosses it and resetting the count at each extraction.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_asset.rs:509`, `crates/bevy_render/src/render_asset.rs:532`, `crates/bevy_render/src/render_asset.rs:541`, `crates/bevy_render/src/render_asset.rs:549`.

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

The Hearth erased render asset plugin shall extract, prepare, retry and remove type-erased render assets with the same rules as typed render assets, keyed by the untyped asset id.

Source: Bevy v0.20.1 `crates/bevy_render/src/erased_render_asset.rs:39`, `crates/bevy_render/src/erased_render_asset.rs:99`, `crates/bevy_render/src/erased_render_asset.rs:197`, `crates/bevy_render/src/erased_render_asset.rs:372`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an erased material asset added and later removed
- **WHEN** two updates run around the removal
- **THEN** the erased asset store holds it after the first and not after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-073 fails

### Requirement: HRN-074 Render asset diagnostics

Where a render asset diagnostic plugin is added, the Hearth diagnostics shall record each frame the number of prepared assets of that type under the path render_asset/<type name>.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/render_asset_diagnostic_plugin.rs:13`, `crates/bevy_render/src/diagnostic/erased_render_asset_diagnostic_plugin.rs:17`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the render asset diagnostic plugin for meshes and three prepared meshes
- **WHEN** one frame runs
- **THEN** the diagnostic for the mesh path reports 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-074 fails

### Requirement: HRN-075 Mesh allocator diagnostics

Where the mesh allocator diagnostic plugin is added, the Hearth diagnostics shall record each frame the mesh allocator slab count, total slab size and allocation count.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/mesh_allocator_diagnostic_plugin.rs:19`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the plugin and two allocated meshes
- **WHEN** one frame runs
- **THEN** the allocation count diagnostic reports at least 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-075 fails

### Requirement: HRN-076 GPU render diagnostics

Where the render diagnostics plugin is added and the device supports timestamp queries, the Hearth diagnostics shall record the CPU and GPU elapsed time of each named render pass and span and publish them under render/<span name>.

Source: Bevy v0.20.1 `crates/bevy_render/src/diagnostic/mod.rs:64`, `crates/bevy_render/src/diagnostic/mod.rs:139`, `crates/bevy_render/src/diagnostic/internal.rs:45`.

Bridge ops: none (host-free); bridge gaps: `gl_query_timestamp`, `gl_create_query`.

#### Scenario: Acceptance

- **GIVEN** the render diagnostics plugin and a pass span named main_pass
- **WHEN** one frame renders
- **THEN** the diagnostics store holds a CPU time entry for render/main_pass

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-076 fails

### Requirement: HRN-077 Mesh render asset

When a mesh asset is prepared, the Hearth renderer shall produce a render mesh holding its vertex count, primitive topology, vertex buffer layout, index format, morph target presence and buffer info.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/mod.rs:132`, `crates/bevy_render/src/mesh/mod.rs:157`, `crates/bevy_render/src/mesh/mod.rs:183`.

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

The Hearth mesh allocator shall store vertex, index, morph target and metadata data of each mesh in slabs grouped by element class and layout, and return the buffer slice of each stored part.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/allocator.rs:47`, `crates/bevy_render/src/mesh/allocator.rs:156`, `crates/bevy_render/src/mesh/allocator.rs:309`, `crates/bevy_render/src/mesh/allocator.rs:320`.

Bridge ops: `gl_create_buffer`, `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** two meshes with the same vertex layout
- **WHEN** both are allocated
- **THEN** their vertex slices lie in one slab at different ranges

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-078 fails

### Requirement: HRN-079 Mesh allocator frees on change

When a mesh is re-extracted, modified in place or removed, the Hearth mesh allocator shall free its previous allocations of every element class before allocating new data.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/allocator.rs:856`, `crates/bevy_render/src/mesh/allocator.rs:891`, `crates/bevy_render/src/mesh/allocator.rs:921`, `crates/bevy_render/src/mesh/allocator.rs:971`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/allocator.rs:1025`, `crates/bevy_render/src/mesh/allocator.rs:1136`, `crates/bevy_render/src/mesh/allocator.rs:1142`, `crates/bevy_render/src/mesh/allocator.rs:1155`.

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

The Hearth renderer shall pack the morph target displacements of a mesh into a 3D image no wider than 2048 texels and allocate it through the morph target allocator.

Source: Bevy v0.20.1 `crates/bevy_render/src/mesh/morph.rs:29`, `crates/bevy_render/src/mesh/morph.rs:46`, `crates/bevy_mesh/src/morph.rs:12`.

Bridge ops: none (host-free); bridge gaps: `gl_tex_image_3d`.

#### Scenario: Acceptance

- **GIVEN** a mesh with 2 morph targets of 3000 vertices
- **WHEN** its morph image is built
- **THEN** the image width is at most 2048 and holds every displacement

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-081 fails

### Requirement: HRN-082 GPU images

When an image asset is prepared, the Hearth renderer shall create a GPU image with a texture, a default view, a sampler and its size, and report its aspect ratio as width divided by height.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/gpu_image.rs:17`, `crates/bevy_render/src/texture/gpu_image.rs:186`, `crates/bevy_render/src/texture/gpu_image.rs:198`.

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

The Hearth renderer shall provide 1 by 1 white fallback images for each texture dimension, a zero-valued fallback, a cube fallback and a fallback per sample count and format for bindings whose image is missing.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/fallback_image.rs:23`, `crates/bevy_render/src/texture/fallback_image.rs:59`, `crates/bevy_render/src/texture/fallback_image.rs:65`, `crates/bevy_render/src/texture/fallback_image.rs:251`.

Bridge ops: `gl_create_texture`, `gl_tex_image_2d_arena`; bridge gaps: `gl_tex_image_3d`.

#### Scenario: Acceptance

- **GIVEN** a material binding whose image handle is not loaded
- **WHEN** the bind group prepares
- **THEN** the binding uses the white 1 by 1 fallback image

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-083 fails

### Requirement: HRN-084 Texture cache

The Hearth texture cache shall return an untaken cached texture with an equal descriptor before creating a new one and drop each texture left unused for 3 consecutive updates.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/texture_cache.rs:31`, `crates/bevy_render/src/texture/texture_cache.rs:38`, `crates/bevy_render/src/texture/texture_cache.rs:92`.

Bridge ops: `gl_create_texture`, `gl_delete_texture`.

#### Scenario: Acceptance

- **GIVEN** a cached texture requested in frame 1
- **WHEN** no frame requests it for 3 updates
- **THEN** the cache no longer holds it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-084 fails

### Requirement: HRN-085 Manual texture views

The Hearth renderer shall let a camera target a manual texture view registered under a handle and use the view size and format for that target.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/manual_texture_view.rs:12`, `crates/bevy_render/src/texture/manual_texture_view.rs:54`.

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

The Hearth renderer shall clear a colour or depth attachment with its clear value on its first use in a frame and load the stored contents on every later use in that frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/texture/texture_attachment.rs:13`, `crates/bevy_render/src/texture/texture_attachment.rs:198`, `crates/bevy_render/src/texture/texture_attachment.rs:243`.

Bridge ops: `gl_clear_color`, `gl_clear`; bridge gaps: `gl_invalidate_framebuffer`.

#### Scenario: Acceptance

- **GIVEN** a colour attachment with a red clear value used by two passes
- **WHEN** one frame renders
- **THEN** the first pass clears to red and the second pass loads the first pass output

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-086 fails

### Requirement: HRN-087 Material bind group allocation

The Hearth renderer shall allocate each prepared material a binding id in a material bind group slab, reusing a slot freed by an unloaded material before it opens a new slot.

Source: Bevy v0.20.1 `crates/bevy_render/src/material_bind_groups.rs:82`, `crates/bevy_render/src/material_bind_groups.rs:604`, `crates/bevy_render/src/material_bind_groups.rs:650`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** two materials allocated and the first freed
- **WHEN** a third material is allocated
- **THEN** it takes the freed slot

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-087 fails

### Requirement: HRN-088 Bindless material slabs

Where the device supports bindless resources, the Hearth renderer shall store up to the slab resource limit of materials in each bindless slab and map each material slot to an index in its index table.

Source: Bevy v0.20.1 `crates/bevy_render/src/material_bind_groups.rs:94`, `crates/bevy_render/src/material_bind_groups.rs:121`, `crates/bevy_render/src/material_bind_groups.rs:2198`, `crates/bevy_render/src/material_bind_groups.rs:2876`.

Bridge ops: none (host-free); bridge gaps: `binding-arrays`.

#### Scenario: Acceptance

- **GIVEN** a bindless material type with a limit of 4 and 5 materials
- **WHEN** all 5 are allocated
- **THEN** two slabs exist and the index table lookup of each slot returns its index

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-088 fails

### Requirement: HRN-089 GPU readback

When an entity holds a Readback component, the Hearth renderer shall copy the named texture, buffer or buffer range to the CPU after the frame renders and trigger ReadbackComplete on that entity with the bytes.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_readback.rs:38`, `crates/bevy_render/src/gpu_readback.rs:85`, `crates/bevy_render/src/gpu_readback.rs:157`.

Bridge ops: none (host-free); bridge gaps: `gl_read_pixels_arena`, `gl_get_buffer_sub_data_arena`, `gl_fence_sync`.

#### Scenario: Acceptance

- **GIVEN** an entity with a readback of a 4-byte buffer holding 1, 2, 3, 4
- **WHEN** one frame renders and the copy completes
- **THEN** ReadbackComplete fires on the entity with bytes 1, 2, 3, 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-089 fails

### Requirement: HRN-090 One-shot readback

When an entity holds ReadbackOnce, the Hearth renderer shall remove the Readback and ReadbackOnce components from the entity after the first readback request is submitted.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_readback.rs:125`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity spawned with ReadbackOnce for a texture
- **WHEN** two frames render
- **THEN** ReadbackComplete fires once and the components are gone

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-090 fails
