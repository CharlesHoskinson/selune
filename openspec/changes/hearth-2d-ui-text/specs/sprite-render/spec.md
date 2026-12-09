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

The Hearth sprite renderer shall encode the sample count as its base 2 logarithm in the top 3 key bits, the target format code from bit 4, and the sRGB or Oklab compositing space as bits 2 and 3, with decoding returning the encoded sample count and format.

#### Scenario: Acceptance

- **GIVEN** no key
- **WHEN** a key is built from 4 samples and the Oklab compositing space
- **THEN** msaa_samples returns 4 and the Oklab compositing bit is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the raw sample count instead of its logarithm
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

When the sorted transparent phase is prepared, the Hearth sprite renderer shall merge consecutive text sprites sharing one image into one instanced batch over a 6 index quad 2, 0, 1, 1, 3, 2, start a new batch at any non sprite item or image change, and drop the cached image binding for modified, removed or unused images.

#### Scenario: Acceptance

- **GIVEN** three consecutive glyph quads from one font atlas image followed by a mesh item and one more glyph quad
- **WHEN** the phase is prepared
- **THEN** two batches exist, of 3 and 1 instances

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that merges glyph quads across the mesh item
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-019 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/render/mod.rs:553`, `crates/bevy_sprite_render/src/render/mod.rs:574`, `crates/bevy_sprite_render/src/render/mod.rs:609`, `crates/bevy_sprite_render/src/render/mod.rs:613`, `crates/bevy_sprite_render/src/render/mod.rs:734`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-020 Sprites draw as shared quad meshes

When a sprite is added, the Hearth sprite renderer shall give it the shared unit quad mesh and a sprite mesh material that is reused for every sprite with an equal sprite value and anchor and evicted from the cache once no handle to it remains.

#### Scenario: Acceptance

- **GIVEN** an empty sprite material cache
- **WHEN** the same default sprite and anchor request a material twice, then all handles are dropped and eviction runs
- **THEN** both requests return the same handle and the cache then holds 0 buckets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a new material per sprite
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-020 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:37`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:61`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:130`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:137`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:255`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-021 Sprite material flags and alpha

The Hearth sprite renderer shall encode flip x as flag 1, flip y as 2, tile x as 4, tile y as 8 and the alpha mode as 0, 1 or 2 in the top 2 flag bits, with a mask cutoff equal to the mask mode value and 0.5 for other modes.

#### Scenario: Acceptance

- **GIVEN** a sprite with flip_x true and alpha mode mask 0.3
- **WHEN** its material uniform is built
- **THEN** flags equal 1 plus 1 shifted left by 30 and the alpha cutoff is 0.3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the mask mode in the low flag bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-021 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:36`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:56`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:75`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:108`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:337`.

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

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:181`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:200`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:223`, `crates/bevy_sprite/src/sprite.rs:262`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-023 Sprite slicing and tiling

If a sliced sprite border does not fit the image, then the Hearth sprite renderer shall draw the sprite unsliced at its custom size, and a fitting border scales corners by the smaller of the custom to image size ratio and the maximum corner scale.

#### Scenario: Acceptance

- **GIVEN** a 30 by 30 image sliced with border all 10 and custom size 90 by 60, max corner scale 1.0
- **WHEN** its uniform is built
- **THEN** the corner scale is 1.0 and the scale vector is (3, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that scales corners above the maximum corner scale
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-023 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:255`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:259`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:273`, `crates/bevy_sprite_render/src/sprite_mesh/functions.wesl:232`, `crates/bevy_sprite/src/texture_slice/slicer.rs:28`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-024 Custom sprite materials replace the default

While an entity holds one or more custom sprite materials, the Hearth sprite renderer shall attach one extended mesh material per custom material type instead of the default sprite material, share handles between equal sprites, and restore the default material after the last custom material is removed.

#### Scenario: Acceptance

- **GIVEN** a sprite entity
- **WHEN** two custom sprite material types are inserted in one flush and then both are removed
- **THEN** the entity first holds both extended materials with a count of 2 and no default material, then only the default material

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the default sprite material alongside custom materials
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-024 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:43`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:218`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:228`, `crates/bevy_sprite_render/src/sprite_mesh/sprite_extended_material.rs:253`, `crates/bevy_sprite_render/src/sprite_mesh/mod.rs:194`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
