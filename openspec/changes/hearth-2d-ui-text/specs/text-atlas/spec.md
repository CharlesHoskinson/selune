# Hearth glyph rasterisation and font atlases

## ADDED Requirements

### Requirement: HUI-078 Glyph atlas allocation and lookup

When a glyph fits no existing atlas, the Hearth font atlas shall create an atlas with side length equal to the next power of two of the glyph side plus 4 pixels of padding, at least 512, and record the glyph location for later lookup.

#### Scenario: Acceptance

- **GIVEN** the Fira Mono glyph M rasterised at size 1479 with a 1021 pixel side
- **WHEN** it is added to an empty atlas list
- **THEN** one 2048 pixel atlas is created, the glyph is found in it, and a 16 pixel glyph creates a 512 pixel atlas

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sizes the atlas without padding and fails to fit the glyph
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-078 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font_atlas.rs:11`, `crates/bevy_text/src/font_atlas.rs:45`, `crates/bevy_text/src/font_atlas.rs:74`, `crates/bevy_text/src/font_atlas.rs:79`, `crates/bevy_text/src/font_atlas.rs:94`, `crates/bevy_text/src/font_atlas.rs:138`, `crates/bevy_text/src/font_atlas.rs:168`, `crates/bevy_text/src/font_atlas.rs:263`, `crates/bevy_text/src/font_atlas.rs:287`, `crates/bevy_text/src/glyph.rs:34`, `crates/bevy_text/src/glyph.rs:53`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-079 Glyph raster conversion to RGBA

When a glyph is rasterised as a mask, the Hearth font atlas shall write white RGB with the mask alpha for antialiased smoothing, or alpha 255 above 127 and 0 otherwise for no smoothing, and set the offset to left and minus top.

#### Scenario: Acceptance

- **GIVEN** mask texels with alpha 100 and 200 and placement left 1 top 9
- **WHEN** the glyph is converted with no smoothing
- **THEN** the texels read 255,255,255,0 and 255,255,255,255, the offset reads 1,-9 and the atlas sampler is nearest

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the raw alpha for no smoothing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-079 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font_atlas.rs:195`, `crates/bevy_text/src/font_atlas.rs:219`, `crates/bevy_text/src/font_atlas.rs:234`, `crates/bevy_text/src/font_atlas.rs:257`, `crates/bevy_text/src/font_atlas.rs:58`, `crates/bevy_text/src/parley_context.rs:171`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-080 Font atlas set keys and totals

The Hearth font atlas set shall key atlases by font data id, face index, font size bits, variation hash, hinting and smoothing, report a glyph present for a key exactly where one of its atlases holds it, sum atlas image bytes, and drop every atlas on clear.

#### Scenario: Acceptance

- **GIVEN** one 512 pixel RGBA atlas for a key holding glyph 7
- **WHEN** has glyph, total bytes and clear are called
- **THEN** has glyph returns true for 7 under that key and false under a key with another size, total bytes returns 1048576, and after clear the set is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores font size in the key
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-080 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font_atlas_set.rs:12`, `crates/bevy_text/src/font_atlas_set.rs:29`, `crates/bevy_text/src/font_atlas_set.rs:33`, `crates/bevy_text/src/font_atlas_set.rs:39`, `crates/bevy_text/src/font_atlas_set.rs:52`, `crates/bevy_text/src/font_atlas.rs:15`, `crates/bevy_text/src/pipeline.rs:372`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
