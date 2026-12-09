# Hearth UI box shadows, gradients and texture slices

## ADDED Requirements

### Requirement: HUI-229 Box shadow geometry from spread and blur

When a visible UI node has a box shadow that is not fully transparent with a positive shadow size on both axes, the Hearth UI renderer shall extract a shadow of node size plus spread, translated by the resolved offset, with corner radii scaled by the spread ratio and drawn bounds of shadow size plus 6 times the blur radius.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 at scale factor 1 with a box shadow of spread 10 px, blur 5 px and offset 4 px, 4 px
- **WHEN** shadows are extracted
- **THEN** one shadow exists with size 110 by 55, bounds 140 by 85 and translation offset 4,4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the 6 times blur margin from the shadow bounds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-229 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/box_shadow.rs:44`, `crates/bevy_ui_render/src/box_shadow.rs:188`, `crates/bevy_ui_render/src/box_shadow.rs:210`, `crates/bevy_ui_render/src/box_shadow.rs:328`, `crates/bevy_ui_render/src/box_shadow.rs:339`, `crates/bevy_ui_render/src/box_shadow.rs:364`, `crates/bevy_ui_render/src/box_shadow.rs:403`.

Bridge ops: `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-230 Gradient line length from angle

The Hearth UI renderer shall compute the linear gradient line length for angle a and node size s as the absolute difference of the projections onto the vector sin a, minus cos a of the two opposite corners selected by the vector quadrant, measured from the node center.

#### Scenario: Acceptance

- **GIVEN** node size 100 by 50
- **WHEN** the line length is computed for angle 0 and for angle pi over 2
- **THEN** the lengths are 50 and 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the node diagonal as the gradient length for every angle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-230 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/gradient.rs:117`, `crates/bevy_ui_render/src/gradient.rs:121`, `crates/bevy_ui_render/src/gradient.rs:134`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-231 Gradient color stops are resolved

When a linear or radial background or border gradient is extracted, the Hearth UI renderer shall resolve explicit stops in ascending position order, place an implicit first stop at the smaller of 0 and the smallest explicit stop, an implicit last stop at the larger of the line length and the largest explicit stop, evenly space implicit interior stops between their explicit neighbours, and draw a single-color gradient as two stops of that color at 0 and 100 percent.

#### Scenario: Acceptance

- **GIVEN** a linear gradient of angle 0 on a node 100 by 100 with three stops red, green and blue at auto positions
- **WHEN** gradients are extracted
- **THEN** the stop positions are 0, 50 and 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places all implicit stops at position 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-231 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/gradient.rs:227`, `crates/bevy_ui_render/src/gradient.rs:263`, `crates/bevy_ui_render/src/gradient.rs:294`, `crates/bevy_ui_render/src/gradient.rs:312`, `crates/bevy_ui_render/src/gradient.rs:314`, `crates/bevy_ui_render/src/gradient.rs:343`, `crates/bevy_ui_render/src/gradient.rs:466`, `crates/bevy_ui_render/src/gradient.rs:706`.

Bridge ops: `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-232 Sliced and tiled images use slicer

While an image node is visible with a sliced or tiled image mode, the Hearth UI renderer shall extract it to the texture slicer at the image layer offset with its source rectangle offset by the atlas rectangle minimum, swap the atlas u bounds for flip x and the v bounds for flip y, and not extract it as a plain image.

#### Scenario: Acceptance

- **GIVEN** a sliced image node with image rect 0,0 to 16,16 and an atlas rect 32,0 to 48,16
- **WHEN** texture slices are extracted
- **THEN** one slice item exists with source rectangle 32,0 to 48,16 and no plain image item exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws a sliced image twice, once stretched and once sliced
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-232 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:219`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:320`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:349`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:466`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:629`, `crates/bevy_ui_render/src/lib.rs:950`.

Bridge ops: `gl_bind_texture`, `gl_draw_elements`; plus a host capability that ABI v3 lacks, see design.md Bridge gaps.

### Requirement: HUI-233 Gradient segments and fill flags

When gradients are prepared, the Hearth UI renderer shall emit one quad segment per pair of adjacent stops with distinct positions plus the last pair even with equal positions (with a transparent start color for such a last pair after earlier segments), set fill end 64 on the last pair and fill start 32 on the first emitted segment whose start position is above 0, and draw each gradient item as its own indexed batch.

#### Scenario: Acceptance

- **GIVEN** an unclipped linear gradient with stops at 0, 50 and 100
- **WHEN** gradients are prepared
- **THEN** two segments are emitted, the first without fill start and the second with fill end, in one batch of 12 indices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a zero-length segment for two stops at the same position in the middle of the gradient
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-233 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/gradient.rs:835`, `crates/bevy_ui_render/src/gradient.rs:928`, `crates/bevy_ui_render/src/gradient.rs:944`, `crates/bevy_ui_render/src/gradient.rs:947`, `crates/bevy_ui_render/src/gradient.rs:984`, `crates/bevy_ui_render/src/gradient.rs:1059`.

Bridge ops: `gl_buffer_data_arena`, `gl_draw_elements`.

### Requirement: HUI-234 Radial and conic gradient resolution

When a radial or conic gradient is extracted, the Hearth UI renderer shall resolve the radial center and shape size with a stop line length equal to the shape width, mark radial vertices with flag 16 and direction equal to the shape width over height or 1 for zero height, and sort conic stop angles clamped to 0 to 2 pi with implicit conic stops spread between 0 and 2 pi and conic vertices marked with flag 128 carrying the start angle.

#### Scenario: Acceptance

- **GIVEN** a conic gradient with three stops red, green and blue without angles
- **WHEN** gradients are extracted
- **THEN** the stop angles are 0, pi and 2 pi

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves conic stop angles above 2 pi unclamped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-234 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/gradient.rs:548`, `crates/bevy_ui_render/src/gradient.rs:571`, `crates/bevy_ui_render/src/gradient.rs:607`, `crates/bevy_ui_render/src/gradient.rs:624`, `crates/bevy_ui_render/src/gradient.rs:642`, `crates/bevy_ui_render/src/gradient.rs:898`, `crates/bevy_ui_render/src/gradient.rs:901`, `crates/bevy_ui_render/src/gradient.rs:903`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-235 Gradient pipeline per color space

The Hearth UI renderer shall specialize one gradient pipeline per interpolation color space, anti-alias setting and target format, with the color space selecting the matching shader define, and convert stop colors into that color space before upload.

#### Scenario: Acceptance

- **GIVEN** two gradients on one camera, one interpolated in Srgba and one in Oklaba
- **WHEN** gradients are queued
- **THEN** two distinct gradient pipelines exist and the Srgba one carries the IN_SRGB define

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates every gradient in linear RGB
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-235 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/gradient.rs:138`, `crates/bevy_ui_render/src/gradient.rs:185`, `crates/bevy_ui_render/src/gradient.rs:197`, `crates/bevy_ui_render/src/gradient.rs:747`, `crates/bevy_ui_render/src/gradient.rs:940`.

Bridge ops: `gl_create_program`, `gl_compile_shader`, `gl_link_program`.

### Requirement: HUI-236 Nine slice and tile repeat values

When a texture slice item is prepared, the Hearth UI renderer shall use as target size the item size times the node inverse scale factor, compute image slice extents as the slicer border over the image size, target extents scaled by the smaller of the target to image size ratio and the max corner scale, repeat 1 for stretch sides and for untiled image axes, and target extent over image extent times stretch value for tiled sides and tiled image axes.

#### Scenario: Acceptance

- **GIVEN** a 30 by 30 image with slicer border 10 on all sides, max corner scale 1 and stretch modes, drawn at 60 by 60
- **WHEN** slices are prepared
- **THEN** the slices are 1/3, 1/3, 2/3, 2/3, the target border is 1/6, 1/6, 5/6, 5/6 and every repeat is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that scales slice corners beyond the max corner scale
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-236 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:475`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:639`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:777`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:789`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:854`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:863`.

Bridge ops: `gl_buffer_data_arena`, `gl_draw_elements`.

### Requirement: HUI-237 Each box shadow draws alone

When box shadows are prepared, the Hearth UI renderer shall draw each shadow as its own indexed batch over a quad of the shadow bounds with texture coordinates 0 to 1, clipped to the node clip, carrying the shadow color, size, radii and blur radius.

#### Scenario: Acceptance

- **GIVEN** two nodes each with one box shadow
- **WHEN** shadows are prepared
- **THEN** two shadow batches of 6 indices each exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that merges shadows of different nodes into one draw
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-237 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/box_shadow.rs:466`, `crates/bevy_ui_render/src/box_shadow.rs:511`, `crates/bevy_ui_render/src/box_shadow.rs:517`, `crates/bevy_ui_render/src/box_shadow.rs:559`, `crates/bevy_ui_render/src/box_shadow.rs:571`, `crates/bevy_ui_render/src/box_shadow.rs:635`.

Bridge ops: `gl_buffer_data_arena`, `gl_draw_elements`.
