# Hearth 2D mesh materials, phases and wireframes

## ADDED Requirements

### Requirement: HUI-025 Color material defaults

The Hearth color material shall default to white with blend alpha mode, choose opaque for an opaque color and blend for a translucent color, and register magenta as the default handle material.

#### Scenario: Acceptance

- **GIVEN** no material
- **WHEN** color materials are made from opaque red and from red with alpha 0.5
- **THEN** their alpha modes are opaque and blend

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults opaque colors to blend
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-025 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/color_material.rs:12`, `crates/bevy_sprite_render/src/mesh2d/color_material.rs:27`, `crates/bevy_sprite_render/src/mesh2d/color_material.rs:40`, `crates/bevy_sprite_render/src/mesh2d/color_material.rs:51`, `crates/bevy_sprite_render/src/mesh2d/color_material.rs:56`, `crates/bevy_sprite_render/src/mesh2d/color_material.rs:72`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-026 Alpha modes shape fragment output

The Hearth 2D material shaders shall output alpha 1 in opaque mode, discard fragments with alpha below the cutoff and output alpha 1 otherwise in mask mode, and keep the sampled alpha in blend mode.

#### Scenario: Acceptance

- **GIVEN** a color material in mask mode with cutoff 0.5
- **WHEN** fragments with alpha 0.4 and 0.6 are shaded
- **THEN** the first is discarded and the second is written with alpha 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes masked fragments with their sampled alpha
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-026 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/color_material.rs:94`, `crates/bevy_sprite_render/src/mesh2d/color_material.rs:115`, `crates/bevy_sprite_render/src/mesh2d/color_material.wesl:98`, `crates/bevy_sprite_render/src/mesh2d/color_material.wesl:108`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-027 Material trait defaults and extension

The Hearth 2D material shall default to the built in shaders, a depth bias of 0, the opaque alpha mode and bind group index 2, with an extended material taking each shader, depth bias and alpha mode from its extension where set and from its base otherwise.

#### Scenario: Acceptance

- **GIVEN** an extended material whose base is a blend color material and whose extension sets no alpha mode
- **WHEN** the alpha mode is read
- **THEN** the result is blend

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the opaque default instead of the base alpha mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-027 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/material.rs:72`, `crates/bevy_sprite_render/src/mesh2d/material.rs:152`, `crates/bevy_sprite_render/src/mesh2d/material.rs:163`, `crates/bevy_sprite_render/src/mesh2d/material.rs:167`, `crates/bevy_sprite_render/src/mesh2d/material.rs:260`, `crates/bevy_sprite_render/src/mesh2d/extended_material.rs:88`, `crates/bevy_sprite_render/src/mesh2d/extended_material.rs:96`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-028 Material alpha mode selects render phase

When a visible 2D mesh with a loaded material is queued, the Hearth 2D mesh renderer shall bin opaque materials into the opaque 2D phase, bin mask materials into the alpha mask 2D phase, and add blend materials to the transparent 2D phase with sort key equal to mesh z plus depth bias.

#### Scenario: Acceptance

- **GIVEN** three 2D meshes with opaque, mask and blend materials, the blend mesh at z 2 with depth bias 0.5
- **WHEN** the meshes are queued
- **THEN** one item lands in each phase and the transparent item has sort key 2.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sorts blend meshes without the depth bias
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-028 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/material.rs:986`, `crates/bevy_sprite_render/src/mesh2d/material.rs:623`, `crates/bevy_sprite_render/src/mesh2d/material.rs:1116`, `crates/bevy_sprite_render/src/mesh2d/material.rs:1139`, `crates/bevy_sprite_render/src/mesh2d/material.rs:1191`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-029 Mesh2d pipeline blend and depth

The Hearth 2D mesh renderer shall build blend keyed pipelines with alpha blending and no depth writes, other pipelines with no blending and depth writes, all with greater or equal depth comparison and no face culling, and enable fragment discard for mask keyed pipelines.

#### Scenario: Acceptance

- **GIVEN** a mesh pipeline key with the blend alpha bit and another with no alpha bits
- **WHEN** both pipelines are specialized
- **THEN** the first blends and writes no depth, the second does not blend and writes depth, and neither culls faces

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes depth for blended meshes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-029 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:74`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:448`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:832`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:846`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:876`, `crates/bevy_sprite_render/src/mesh2d/material.rs:631`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-030 Mesh2d pipeline key round trips

The Hearth 2D mesh renderer shall encode the blend and discard bits as bits 2 and 3, the target format from bit 6, and the sample count as its base 2 logarithm below the base mesh strip index bits, with decoding returning the encoded sample count and format.

#### Scenario: Acceptance

- **GIVEN** no key
- **WHEN** a key is built from 8 samples and blend alpha
- **THEN** msaa_samples returns 8 and the blend alpha bit is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that loses the sample count when blend bits are added
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-030 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:620`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:624`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:658`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:662`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:697`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-031 Material changes trigger respecialization

When a 2D mesh or its material handle or material asset changes, or either component is removed, the Hearth 2D mesh renderer shall rebuild or drop that entity pipeline in the next render and retry entities with unloaded materials on later frames.

#### Scenario: Acceptance

- **GIVEN** a 2D mesh drawn with an opaque color material
- **WHEN** its material alpha mode is changed to blend
- **THEN** in the next frame the mesh is drawn in the transparent phase

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the stale opaque pipeline
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-031 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/material.rs:397`, `crates/bevy_sprite_render/src/mesh2d/material.rs:718`, `crates/bevy_sprite_render/src/mesh2d/material.rs:768`, `crates/bevy_sprite_render/src/mesh2d/material.rs:814`, `crates/bevy_sprite_render/src/mesh2d/material.rs:1479`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:137`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-032 Mesh2d instance uniforms and batching

The Hearth 2D mesh renderer shall write each mesh instance uniform with the transposed world transform, its inverse transpose, the material slot, the tag and a default metadata index of 0, batch meshes sharing mesh and material except meshes that disable automatic batching, and use uniform buffer batches on hosts without storage buffers.

#### Scenario: Acceptance

- **GIVEN** two 2D meshes sharing one mesh and one material, one of them with automatic batching disabled
- **WHEN** the opaque phase is prepared
- **THEN** they are drawn in two draws rather than one batch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that batches meshes that opted out of automatic batching
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-032 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:180`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:196`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:202`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:243`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:258`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:298`, `crates/bevy_sprite_render/src/mesh2d/material.rs:1112`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-033 Wireframe selection and color

Where the 2D wireframe plugin is added, the Hearth 2D wireframe renderer shall give a wireframe material to meshes with the wireframe marker, remove it from meshes with the no wireframe marker, apply it to unmarked meshes exactly as long as the global setting is on, and color each wireframe with its wireframe color or else the default color.

#### Scenario: Acceptance

- **GIVEN** global wireframes on, mesh A with no marker, mesh B with the no wireframe marker and mesh C with the wireframe marker and a red wireframe color
- **WHEN** one update runs
- **THEN** A has the global material in the default color, B has none and C has a red material

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the global wireframe to meshes with the no wireframe marker
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-033 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:69`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:426`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:586`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:614`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:642`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-034 Wireframes draw triangle edges

When a mesh with a wireframe material renders, the Hearth 2D wireframe renderer shall draw every triangle edge of the mesh as a line in its wireframe color after the main 2D pass, on native and on wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a red wireframe on a square mesh of two triangles
- **WHEN** the frame renders on each target
- **THEN** the square outline and its diagonal are drawn in red over the filled square

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fills the wireframe triangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-034 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:61`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:346`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:349`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:351`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:306`.

Bridge ops: `gl_create_buffer`, `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_draw_elements`, `gl_uniform_f32v_arena`, `gl_use_program`.
