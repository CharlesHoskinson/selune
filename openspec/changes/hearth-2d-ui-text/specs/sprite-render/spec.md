# Hearth sprite renderer: text sprite batching and sprite mesh materials

## ADDED Requirements

### Requirement: HUI-016 Text sprite pipeline blends without depth writes

The Hearth sprite renderer shall draw extracted text sprites with standard alpha blending, no depth writes and a greater or equal depth comparison.

#### Scenario: Acceptance

- **GIVEN** a 2D camera and a Text2d entity
- **WHEN** the pipeline for the text sprites is built
- **THEN** blending is alpha blending, depth write is off and depth compare is greater or equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes text sprite depth
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-016 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/lib.rs:55`, `crates/bevy_sprite_render/src/lib.rs:75`, `crates/bevy_sprite_render/src/render/mod.rs:53`, `crates/bevy_sprite_render/src/render/mod.rs:272`, `crates/bevy_sprite_render/src/render/mod.rs:283`, `crates/bevy_sprite_render/src/render/mod.rs:284`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-017 Sprite pipeline key round trips

The Hearth sprite renderer shall encode the trailing zero count of the sample count masked to 3 bits in the top 3 key bits, the target format code from bit 4, and the sRGB or Oklab compositing space as bit 2 or bit 3 with neither bit for linear or no compositing space, decode the sample count as 2 raised to those 3 bits and the format from its code, and log an error and skip a view whose target format has no code.

Deviation from Bevy v0.20.1: Bevy panics through expect when a view target format has no code (`crates/bevy_sprite_render/src/render/mod.rs:143`, `crates/bevy_sprite_render/src/render/mod.rs:155`); Hearth logs an error, queues no sprites for that view and keeps running (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** no key
- **WHEN** a key is built from 4 samples and the Oklab compositing space, another from 4 samples and the linear compositing space, and text sprites are queued for a view whose target format has no code
- **THEN** msaa_samples returns 4 for both keys, bits 29 to 31 hold 2, bit 3 is set only in the first key and bit 2 is set in neither, and the view gets an error log, no sprite items and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy and terminates on the unsupported target format
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-017 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/render/mod.rs:96`, `crates/bevy_sprite_render/src/render/mod.rs:128`, `crates/bevy_sprite_render/src/render/mod.rs:135`, `crates/bevy_sprite_render/src/render/mod.rs:141`, `crates/bevy_sprite_render/src/render/mod.rs:151`, `crates/bevy_sprite_render/src/render/mod.rs:160`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-018 Text sprites sort by z

When text sprites are queued for a view, the Hearth sprite renderer shall add only sprites visible in that view to the transparent 2D phase with sort key equal to the sprite world z, enabling in shader tone mapping only for non HDR cameras with tone mapping on.

#### Scenario: Acceptance

- **GIVEN** two visible text sprites at z 5 and z 1
- **WHEN** the transparent phase is sorted
- **THEN** the z 1 sprite is drawn before the z 5 sprite

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sorts text sprites by insertion order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-018 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/render/mod.rs:421`, `crates/bevy_sprite_render/src/render/mod.rs:458`, `crates/bevy_sprite_render/src/render/mod.rs:502`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-019 Text sprite batching by image

When the sorted transparent phase is prepared, the Hearth sprite renderer shall merge consecutive text sprites sharing one image into one instanced batch over the 6 index quad 2, 0, 1, 1, 3, 2, start a new batch at any non sprite item or image change, skip sprites whose image has no GPU image, and drop the cached image binding for modified, removed or unused images.

#### Scenario: Acceptance

- **GIVEN** three consecutive glyph quads from one font atlas image followed by a mesh item and one more glyph quad
- **WHEN** the phase is prepared
- **THEN** two batches exist, of 3 and 1 instances

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that merges glyph quads across the mesh item
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-019 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/render/mod.rs:568`, `crates/bevy_sprite_render/src/render/mod.rs:601`, `crates/bevy_sprite_render/src/render/mod.rs:613`, `crates/bevy_sprite_render/src/render/mod.rs:614`, `crates/bevy_sprite_render/src/render/mod.rs:714`, `crates/bevy_sprite_render/src/render/mod.rs:734`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-020 Sprites draw as shared quad meshes

When a sprite is added, the Hearth sprite renderer shall give it a 2D mesh component holding one shared 1 by 1 rectangle mesh without normals that is created on first use and reused for every later sprite.

#### Scenario: Acceptance

- **GIVEN** an app with the sprite mesh plugin
- **WHEN** one sprite is spawned and updated, then a second sprite is spawned and updated
- **THEN** both entities hold the same mesh handle, and that mesh is a 1 by 1 rectangle with no normal attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a new quad mesh per sprite
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-020 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:37`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:47`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:61`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:67`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:77`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-021 Sprite material flags and alpha

The Hearth sprite renderer shall encode flip x as flag 1, flip y as 2, tile x as 4 and tile y as 8 for the tiled mode with a custom size, and the alpha mode as 0, 1 or 2 in the top 2 flag bits, with a mask cutoff equal to the mask mode value and 0.5 for other modes, write an all zero uniform for a sprite whose image has no GPU image, and log an error and skip drawing a sprite whose texture atlas layout holds no textures.

Deviation from Bevy v0.20.1: Bevy computes textures.len() - 1 for an empty atlas layout, which panics on subtraction overflow in debug builds and on the out of range index in release (`crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:134`); Hearth logs an error, skips that sprite and keeps running (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a sprite with a loaded image, flip_x true, alpha mode mask 0.3, and a second sprite with a loaded image, tiled mode with tile_x true and no custom size
- **WHEN** their material uniforms are built, and a third sprite whose texture atlas layout holds no textures is rendered
- **THEN** the first has flags 1 plus 1 shifted left by 30 and alpha cutoff 0.3, the second has flags 2 shifted left by 30 with the tile x bit clear and alpha cutoff 0.5, and the third logs an error, is not drawn and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy and terminates on the empty atlas layout
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-021 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:56`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:103`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:108`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:118`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:244`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:337`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-022 Sprite scaling modes size the quad

While a sprite uses a scale image mode with a custom size, the Hearth sprite renderer shall fit the image inside the custom size for fit modes and crop the image to fill the custom size for fill modes, keeping the image aspect ratio.

#### Scenario: Acceptance

- **GIVEN** a sprite with a 100 by 50 image and custom size 50 by 50
- **WHEN** the uniform is built in fit centre mode and in fill centre mode
- **THEN** fit centre gives a 50 by 25 quad and fill centre gives a 50 by 50 quad with UV scale (0.5, 1.0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stretches the image to the custom size in fit mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-022 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:172`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:177`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:181`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:200`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:223`, `crates/bevy_sprite/src/sprite.rs:262`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-023 Sprite slicing and tiling

While a sprite uses the sliced image mode with a custom size, the Hearth sprite renderer shall slice a border whose insets sum below the image size on both axes with corners scaled by the smallest custom to image size ratio clamped to at most the maximum corner scale and at least f32 epsilon, and draw any other border unsliced at the custom size after logging an error.

#### Scenario: Acceptance

- **GIVEN** a 30 by 30 image sliced with border all 10 and custom size 90 by 60, max corner scale 1.0
- **WHEN** its uniform is built
- **THEN** the corner scale is 1.0 and the scale vector is (3, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that scales corners above the maximum corner scale, giving corner scale 2.0 and scale vector (1.5, 1)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-023 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:258`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:264`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:266`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:271`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:275`, `crates/bevy_sprite_render/src/sprite_mesh/functions.wesl:232`, `crates/bevy_sprite/src/texture_slice/slicer.rs:28`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-024 Custom sprite materials replace the default

While an entity holds one or more custom sprite materials whose assets are loaded, the Hearth sprite renderer shall attach one extended mesh material per custom material type in place of the default sprite material, share handles between equal sprites, and restore the default material after the last custom material is removed.

#### Scenario: Acceptance

- **GIVEN** a sprite entity
- **WHEN** two custom sprite material types are inserted in one flush and then both are removed
- **THEN** the entity first holds both extended materials with a count of 2 and no default material, then only the default material

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the default sprite material alongside custom materials
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-024 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:87`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:113`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:128`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:228`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:243`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:194`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:509`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-447 Sprite mesh material cache

When a sprite whose custom sprite material count is absent or zero gains its 2D mesh or has its sprite, anchor or custom material count changed, the Hearth sprite renderer shall assign it the cached sprite mesh material of an equal sprite value and anchor whose strong handle is still alive, or else a newly added one, after evicting cache entries whose handles have all been dropped.

#### Scenario: Acceptance

- **GIVEN** an empty sprite material cache
- **WHEN** the same default sprite and anchor request a material twice, then all handles are dropped and eviction runs
- **THEN** both requests return the same handle and the cache then holds 0 buckets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a new material per sprite
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-447 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:130`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:137`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:176`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:191`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:194`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:255`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:293`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
