# Hearth assets: Texture atlases

## ADDED Requirements

### Requirement: HAS-125 Grid atlas layout

When a texture atlas layout is built from a grid, the Hearth image module shall create one rectangle of the tile size per cell in row order, offset by the given offset and separated by the given padding between cells.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas.rs:133`, `crates/bevy_image/src/texture_atlas.rs:155`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** tiles of 16 by 16, 2 columns, 2 rows, padding 2 and offset 1
- **WHEN** the layout is built
- **THEN** the second rectangle starts at 19,1 and the third at 1,19

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds padding before the first cell
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-125 fails

### Requirement: HAS-126 Atlas sections

The Hearth image module shall return the rectangle of the section index of a texture atlas from its layout, and return no rectangle for a missing layout or for an index outside the layout.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas.rs:214`, `crates/bevy_image/src/texture_atlas.rs:223`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an atlas with a 4-section layout and index 2
- **WHEN** its rectangle is read and the index is set to 9
- **THEN** the first read gives section 2 and the second gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clamps the index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-126 fails

### Requirement: HAS-127 Atlas sources

When the sources of a built atlas are queried, the Hearth image module shall return the section index of a source texture, an atlas handle for it, and its section rectangle in pixels and in UV coordinates of the atlas size.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas.rs:33`, `crates/bevy_image/src/texture_atlas.rs:68`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 64 by 64 atlas with a source at 0,0 to 32,32
- **WHEN** its UV rectangle is read
- **THEN** it is 0,0 to 0.5,0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns pixel rectangles as UVs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-127 fails

### Requirement: HAS-128 Atlas builder

When a texture atlas is built, the Hearth image module shall pack the added textures from an initial size of 256 by 256 up to a maximum of 2048 by 2048 in Rgba8UnormSrgb with format conversion, or return a not enough space error for textures that do not fit.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas_builder.rs:54`, `crates/bevy_image/src/texture_atlas_builder.rs:203`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a builder with max size 64 by 64 and three 40 by 40 textures
- **WHEN** it is built
- **THEN** a not enough space error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that exceeds the max size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-128 fails

### Requirement: HAS-129 Dynamic atlas builder

When a texture is added to a dynamic atlas builder, the Hearth image module shall allocate a free rectangle of the texture size plus padding, copy the texture into the atlas image and add the section to the layout, or return a failed to allocate space error.

Source: Bevy v0.20.1 `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:42`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:64`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:174`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `allocate_textures` (crates/bevy_image/src/dynamic_texture_atlas_builder.rs:174), `allocate_textures_with_padding` (crates/bevy_image/src/dynamic_texture_atlas_builder.rs:281).

#### Scenario: Acceptance

- **GIVEN** a 32 by 32 dynamic atlas with padding 1
- **WHEN** six textures are added
- **THEN** their sections match the rectangles of the Bevy test allocate_textures_with_padding

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores padding
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-129 fails
