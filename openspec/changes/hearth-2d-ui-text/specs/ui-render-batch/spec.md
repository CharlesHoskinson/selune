# Hearth UI batching, pipelines and render pass

## ADDED Requirements

### Requirement: HUI-222 Shader flag constants match Bevy values

The Hearth UI renderer shall encode vertex flags with untextured 0, textured 1, corner bits 0, 2, 6 and 4, radial 16, fill start 32, fill end 64, conic 128, border left 256, border top 512, border right 1024, border bottom 2048, border all 3840 and invert 4096.

#### Scenario: Acceptance

- **GIVEN** a textured image node and an outer color node
- **WHEN** their vertices are prepared
- **THEN** the image vertices carry flags 1 and the outer color vertices carry flags 4096

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that encodes border all as 4096
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-222 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:2028`, `crates/bevy_ui_render/src/lib.rs:2034`, `crates/bevy_ui_render/src/lib.rs:2043`, `crates/bevy_ui_render/src/lib.rs:2044`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-223 Items batch while textures agree

While preparing sorted UI items, the Hearth UI renderer shall add an untextured item to the current batch, add a textured item to a current batch that is untextured (adopting its texture) or has the same texture, and skip any item whose texture is not loaded.

#### Scenario: Acceptance

- **GIVEN** four sorted items with textures none, A, A, B whose images are loaded
- **WHEN** UI nodes are prepared
- **THEN** two batches exist, the first with image A covering three items and the second with image B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that starts a new batch for every textured item
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-223 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:2116`, `crates/bevy_ui_render/src/lib.rs:2180`, `crates/bevy_ui_render/src/lib.rs:2215`, `crates/bevy_ui_render/src/lib.rs:2418`, `crates/bevy_ui_render/src/lib.rs:2436`.

Bridge ops: `gl_buffer_data_arena`, `gl_bind_texture`, `gl_draw_elements`.

### Requirement: HUI-224 Clipped polygons emit triangle fans

When a UI item polygon is clipped to n vertices, the Hearth UI renderer shall append n vertices and n minus 2 triangles as a fan of 3 indices each for n of at least 3 and nothing for n below 3.

#### Scenario: Acceptance

- **GIVEN** an unclipped background rectangle
- **WHEN** UI nodes are prepared
- **THEN** 4 vertices and 6 indices 0,1,2,0,2,3 are appended

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits indices for a fully clipped item
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-224 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:2304`, `crates/bevy_ui_render/src/lib.rs:2336`, `crates/bevy_ui_render/src/lib.rs:2342`, `crates/bevy_ui_render/src/lib.rs:1998`, `crates/bevy_ui_render/src/lib.rs:2022`.

Bridge ops: `gl_buffer_data_arena`, `gl_vertex_attrib_pointer`, `gl_vertex_attrib_i_pointer`.

### Requirement: HUI-225 Anti alias and shadow samples defaults

The Hearth UI renderer shall default UI anti-aliasing to on and box shadow samples to 4 per camera, specialize the UI and gradient pipelines with the camera anti-alias setting, the box shadow pipeline with the sample count and the texture slice pipeline with the target format only, and blend all of them with alpha blending into the view target format.

#### Scenario: Acceptance

- **GIVEN** one camera without UI anti-alias or shadow sample components and one camera with UI anti-alias off and 6 shadow samples
- **WHEN** UI pipelines are specialized
- **THEN** the first camera keys anti-alias true and samples 4 and the second keys anti-alias false and samples 6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults box shadow samples to 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-225 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:173`, `crates/bevy_ui_render/src/lib.rs:200`, `crates/bevy_ui_render/src/lib.rs:202`, `crates/bevy_ui_render/src/pipeline.rs:49`, `crates/bevy_ui_render/src/pipeline.rs:81`, `crates/bevy_ui_render/src/box_shadow.rs:130`, `crates/bevy_ui_render/src/box_shadow.rs:161`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:141`, `crates/bevy_ui_render/src/gradient.rs:215`.

Bridge ops: `gl_create_program`, `gl_compile_shader`, `gl_link_program`, `gl_enable`, `gl_blend_func`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-226 UI pass draws after post processing

While a UI camera view has a non-empty transparent UI phase, the Hearth UI renderer shall draw that phase in one pass after the 2D or 3D post processing and before upscaling, keeping existing color, using no depth or stencil attachment and restricting drawing to any viewport rectangle set on the camera.

#### Scenario: Acceptance

- **GIVEN** a 2D camera with viewport origin 100,50 and size 400 by 300 and one UI node
- **WHEN** a frame renders
- **THEN** the UI pass runs once after post processing with viewport 100,50,400,300 and draws one indexed batch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clears the color target before drawing UI
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-226 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/render_pass.rs:24`, `crates/bevy_ui_render/src/render_pass.rs:49`, `crates/bevy_ui_render/src/render_pass.rs:59`, `crates/bevy_ui_render/src/render_pass.rs:66`, `crates/bevy_ui_render/src/lib.rs:296`, `crates/bevy_ui_render/src/render_pass.rs:241`, `crates/bevy_render/src/texture/texture_attachment.rs:74`.

Bridge ops: `gl_bind_framebuffer`, `gl_viewport`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-227 Texture change starts a new batch

If a sorted UI item has a texture different from the non-default texture of the current batch, then the Hearth UI renderer shall not add that item to the current batch.

#### Scenario: Acceptance

- **GIVEN** two sorted image items with loaded textures A and B
- **WHEN** UI nodes are prepared
- **THEN** two batches exist with images A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws texture B items with texture A bound
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-227 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:2186`, `crates/bevy_ui_render/src/lib.rs:2180`, `crates/bevy_ui_render/src/lib.rs:2190`.

Bridge ops: `gl_bind_texture`.
