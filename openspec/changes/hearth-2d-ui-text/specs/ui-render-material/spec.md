# Hearth custom UI materials

## ADDED Requirements

### Requirement: HUI-238 UI material defaults and late loading

Where a UI material plugin is added for a material type, the Hearth UI renderer shall use the material vertex and fragment shaders with the default UI shaders for a default shader reference, sort material items at the material layer offset with default 0.05, key pipelines by target format and material data, and re-extract in the next frame a node whose material asset is not loaded yet.

#### Scenario: Acceptance

- **GIVEN** a material node at stack index 2 whose material asset finishes loading one frame after spawn
- **WHEN** two frames are extracted
- **THEN** no material item exists after the first frame and one item with sort key 2.05 exists after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that never draws a material node whose asset loaded after spawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-238 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/ui_material.rs:103`, `crates/bevy_ui_render/src/ui_material.rs:116`, `crates/bevy_ui_render/src/ui_material.rs:139`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:45`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:434`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:734`.

Bridge ops: `gl_create_program`, `gl_uniform_f32v_arena`, `gl_draw_arrays`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-239 Material nodes batch by material

When UI material nodes are prepared, the Hearth UI renderer shall merge consecutive items with the same material into one non-indexed draw of 3 vertices per fan triangle of each clipped polygon and start a new draw for a different material.

#### Scenario: Acceptance

- **GIVEN** three consecutive unclipped material items with materials M1, M1 and M2
- **WHEN** material nodes are prepared
- **THEN** two draws exist with vertex ranges 0 to 12 for M1 and 12 to 18 for M2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws material nodes with an index buffer that was never written
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-239 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/ui_material_pipeline.rs:102`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:494`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:536`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:581`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:602`, `crates/bevy_ui_render/src/ui_material_pipeline.rs:295`.

Bridge ops: `gl_buffer_data_arena`, `gl_draw_arrays`.
