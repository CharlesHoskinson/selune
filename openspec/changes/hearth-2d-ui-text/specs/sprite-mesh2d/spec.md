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

The Hearth color material and sprite mesh material shaders shall output alpha 1 in opaque mode, discard fragments with alpha below the cutoff and output alpha 1 otherwise in mask mode, and keep the sampled alpha in blend mode.

#### Scenario: Acceptance

- **GIVEN** a color material in mask mode with cutoff 0.5
- **WHEN** fragments with alpha 0.4 and 0.6 are shaded
- **THEN** the first is discarded and the second is written with alpha 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes masked fragments with their sampled alpha
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-026 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/color_material.rs:131`, `crates/bevy_sprite_render/src/mesh2d/color_material.wesl:87`, `crates/bevy_sprite_render/src/mesh2d/color_material.wesl:98`, `crates/bevy_sprite_render/src/mesh2d/color_material.wesl:108`, `crates/bevy_sprite_render/src/sprite_mesh/functions.wesl:232`, `crates/bevy_sprite_render/src/sprite_mesh/functions.wesl:254`.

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

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:831`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:846`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:850`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:876`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:886`, `crates/bevy_sprite_render/src/mesh2d/material.rs:623`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-030 Mesh2d pipeline key round trips

The Hearth 2D mesh renderer shall encode the blend and discard bits as bits 2 and 3, the sRGB and Oklab compositing bits as bits 4 and 5, the target format code from bit 6, and the trailing zero count of the sample count masked to 3 bits directly below the base mesh strip index bits, decode the sample count as 2 raised to those 3 bits and the format from its code, and log an error and skip a view whose target format has no code.

Deviation from Bevy v0.20.1: Bevy panics through expect when a view target format has no code (`crates/bevy_sprite_render/src/mesh2d/mesh.rs:672`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:684`); Hearth logs an error, specializes and queues no 2D meshes for that view and keeps running (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** no key
- **WHEN** a key is built from 8 samples and blend alpha, and 2D meshes are queued for a view whose target format has no code
- **THEN** msaa_samples returns 8, the blend alpha bit is set, and that view gets an error log, no 2D mesh items and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy and terminates on the unsupported target format
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-030 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:620`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:624`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:651`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:653`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:662`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:680`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:697`.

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

The Hearth 2D mesh renderer shall write each mesh instance uniform with the transposed world transform, its packed inverse transpose 3 by 3, the mesh flags, the material bind group slot, the mesh tag and a metadata index defaulting to 0, and batch meshes sharing mesh asset and material bind group except meshes that disable automatic batching.

#### Scenario: Acceptance

- **GIVEN** two 2D meshes sharing one mesh and one material, one of them with automatic batching disabled
- **WHEN** the opaque phase is prepared
- **THEN** they are drawn in two draws rather than one batch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that batches meshes that opted out of automatic batching
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-032 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:225`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:243`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:252`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:258`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:292`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:500`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:527`, `crates/bevy_sprite_render/src/mesh2d/material.rs:1109`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_bind_vertex_array`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_divisor`, `gl_use_program`, `gl_bind_texture`, `gl_active_texture`, `gl_uniform_f32v_arena`, `gl_blend_func`, `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-033 Wireframe selection and color

Where the 2D wireframe plugin is added, the Hearth 2D wireframe renderer shall give a wireframe material to meshes with the wireframe marker, remove it from meshes with the no wireframe marker or a removed wireframe marker, apply a wireframe material to unmarked 2D meshes with the global setting on and remove it with the setting off, and color each such material from the mesh wireframe color, marked or not, or else the configured default color, white by default.

Known Bevy quirk, copied (council rule Q5-rule): under the global setting an unmarked mesh that carries a wireframe color gets its own material in that color, although the default_color doc says every entity without the wireframe marker uses the default color, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:430`; the Wireframe2dColor doc and the code agree on the copied behaviour, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:398`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:628`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:647`.

#### Scenario: Acceptance

- **GIVEN** global wireframes on with the default color, mesh A with no marker, mesh B with the no wireframe marker, mesh C with the wireframe marker and a red wireframe color, and mesh D with no marker and a blue wireframe color
- **WHEN** one update runs
- **THEN** A has the global material in white, B has none, C has a red material and D has a blue material

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the wireframe color of the unmarked mesh D and gives it the global white material
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-033 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:93`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:426`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:570`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:586`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:614`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:642`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-034 Wireframes draw triangle edges

Where the 2D wireframe plugin is added on a native backend (DX12, Vulkan or Metal), the Hearth 2D wireframe renderer shall draw each wireframe mesh in line polygon mode in its wireframe color passed as 16 bytes of immediates, with a slope scaled depth bias of 1.0 for triangle topologies, after the main 2D pass and before post processing.

#### Scenario: Acceptance

- **GIVEN** a red wireframe on a square mesh of two triangles
- **WHEN** the frame renders on a native target
- **THEN** the square outline and its diagonal are drawn in red over the filled square, by a pipeline with line polygon mode and slope scaled depth bias 1.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fills the wireframe triangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-034 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:61`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:122`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:306`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:346`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:349`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:351`.

Bridge ops: none on wasm-gc (native renderer only; wasm-gc wireframes are HUI-445 and HUI-446).

### Requirement: HUI-445 Wireframe polygon mode probe on wasm-gc

Where the 2D wireframe plugin runs on wasm-gc and the WEBGL_polygon_mode extension, probed once at startup, is present, the Hearth 2D wireframe renderer shall draw wireframe meshes in line polygon mode through that extension with the wireframe color and the slope scaled depth bias of 1.0 for triangle meshes.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc host whose WebGL2 context reports WEBGL_polygon_mode and a red wireframe on a square mesh of two triangles
- **WHEN** the app starts and one frame renders
- **THEN** the extension is probed exactly once, the wireframe pipeline sets line polygon mode through the extension, and the square outline and its diagonal are drawn in red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the probe and always uses the line-list substitute
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-445 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:349`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:350`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:351`. Council ruling Q1/EXC-HUI-001 (modify), /home/charl/code/selune-cells-bevy/run/council/DECISIONS.md. Deviation from Bevy v0.20.1: Bevy documents 2D wireframes as native only (wireframe2d.rs:61-67); Hearth draws them on wasm-gc when the browser exposes the extension.

Bridge ops: `gl_has_extension_arena` (probe); setting the polygon mode through the extension has no ABI v3 op, see design.md Bridge gaps (raster state).

### Requirement: HUI-446 Wireframe line-list substitute without polygon mode

If the WEBGL_polygon_mode extension is absent on wasm-gc, then the Hearth 2D wireframe renderer shall draw every triangle edge of a wireframe mesh as a GL LINES primitive from a line-list index buffer, in the wireframe color passed as a uniform, at 1 pixel line width and with no slope scaled depth bias.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc host whose WebGL2 context does not report WEBGL_polygon_mode and a red wireframe on a square mesh of two triangles
- **WHEN** one frame renders
- **THEN** a line-list index buffer of 6 lines (12 indices) is drawn with GL LINES in red, covering the square outline and its diagonal, and no depth bias is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws nothing when the extension is absent
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-446 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:346`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:349`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:351`, `crates/bevy_sprite_render/src/mesh2d/wireframe2d.rs:306`. Council ruling Q1/EXC-HUI-001 (modify): the exception narrows to the exact line raster and slope bias on this path only. Deviation from Bevy v0.20.1: Bevy has no wasm 2D wireframe path (wireframe2d.rs:61-67); this substitute is required by the ruling.

Bridge ops: `gl_has_extension_arena`, `gl_create_buffer`, `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_draw_elements`, `gl_uniform_f32v_arena`, `gl_use_program`.

### Requirement: HUI-448 Mesh2d uniform buffer batching without storage buffers

Where the render device reports zero storage buffers per shader stage, as under WebGL2 downlevel limits, the Hearth 2D mesh renderer shall store mesh instance uniforms in batched uniform buffers sized from the device uniform buffer limits and read mesh metadata from a single uniform binding instead of an indexed storage array.

#### Scenario: Acceptance

- **GIVEN** a render device whose max storage buffers per shader stage is 0 and one 2D mesh
- **WHEN** the mesh bindings load and the mesh instance is prepared
- **THEN** the mesh bindings shader defines PER_OBJECT_BUFFER_BATCH_SIZE and METADATA_USE_UNIFORM_BUFFERS and the instance buffer is a batched uniform buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that binds a storage buffer for mesh instances on such a device
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-448 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/mesh2d/mesh.rs:180`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:192`, `crates/bevy_sprite_render/src/mesh2d/mesh.rs:201`, `crates/bevy_sprite_render/src/mesh2d/functions.wesl:50`, `crates/bevy_render/src/render_resource/gpu_array_buffer.rs:44`, `crates/bevy_render/src/render_resource/gpu_array_buffer.rs:100`, `crates/bevy_render/src/lib.rs:625`.

Bridge ops: `gl_bind_buffer`, `gl_buffer_data_arena`, `gl_uniform_f32v_arena`, `gl_use_program`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.
