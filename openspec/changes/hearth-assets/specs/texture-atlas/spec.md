# Hearth assets: Texture atlases

## ADDED Requirements

### Requirement: HAS-125 Grid atlas layout

When a texture atlas layout is built from a grid, the Hearth image module shall create one rectangle of the tile size per cell, left to right and top to bottom, starting at the given offset with the given padding only between cells, and set the layout size to the tiles plus the inner padding without the offset.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas.rs:145`, `crates/bevy_image/src/texture_atlas.rs:155`, `crates/bevy_image/src/texture_atlas.rs:167`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** tiles of 16 by 16, 2 columns, 2 rows, padding 2 and offset 1
- **WHEN** the layout is built
- **THEN** the second rectangle starts at 19,1, the third at 1,19, the fourth at 19,19, and the layout size is 34 by 34

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds padding before the first cell
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-125 fails

### Requirement: HAS-126 Atlas sections

The Hearth image module shall return the rectangle of the section index of a texture atlas from its layout, and return no rectangle for a missing layout or for an index outside the layout.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas.rs:223`, `crates/bevy_image/src/texture_atlas.rs:224`, `crates/bevy_image/src/texture_atlas.rs:225`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an atlas with a 4-section layout and index 2
- **WHEN** its rectangle is read and the index is set to 9
- **THEN** the first read gives section 2 and the second gives none

#### Scenario: Missing layout

- **GIVEN** an atlas whose layout handle is not in the layout assets
- **WHEN** its rectangle is read
- **THEN** none is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clamps the index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-126 fails

### Requirement: HAS-127 Atlas sources

When the sources of a built atlas are queried, the Hearth image module shall return the section index of a source texture, an atlas handle with that index, and its section rectangle in pixels and in UV coordinates divided by the layout size, and return none for a texture that was not added with an asset id.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas.rs:42`, `crates/bevy_image/src/texture_atlas.rs:53`, `crates/bevy_image/src/texture_atlas.rs:63`, `crates/bevy_image/src/texture_atlas.rs:76`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 64 by 64 atlas with a source at 0,0 to 32,32
- **WHEN** its UV rectangle is read
- **THEN** it is 0,0 to 0.5,0.5

#### Scenario: Unknown texture

- **GIVEN** an atlas built from one texture added without an asset id
- **WHEN** the section index of that texture id is read
- **THEN** none is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns pixel rectangles as UVs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-127 fails

### Requirement: HAS-128 Atlas builder

When a texture atlas is built, the Hearth image module shall pack the added textures plus padding starting at the initial size (default 256 by 256) and doubling each side up to the maximum size (default 2048 by 2048), copy them into an image of the atlas format (default Rgba8UnormSrgb) converting other formats and leaving blank, with a logged error, the section of a texture that cannot be converted, index sections in insertion order without the padding, and return a not enough space error for textures that do not fit at the maximum size, a wrong format error for a texture of another format with conversion off and an uninitialized source texture error for a texture without pixel data.

Source: Bevy v0.20.1 `crates/bevy_image/src/texture_atlas_builder.rs:58`, `crates/bevy_image/src/texture_atlas_builder.rs:221`, `crates/bevy_image/src/texture_atlas_builder.rs:261`, `crates/bevy_image/src/texture_atlas_builder.rs:272`, `crates/bevy_image/src/texture_atlas_builder.rs:282`, `crates/bevy_image/src/texture_atlas_builder.rs:287`, `crates/bevy_image/src/texture_atlas_builder.rs:153`, `crates/bevy_image/src/texture_atlas_builder.rs:164`, `crates/bevy_image/src/texture_atlas_builder.rs:132`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a builder with initial size 32 by 32, max size 64 by 64 and three 40 by 40 textures
- **WHEN** it is built
- **THEN** a not enough space error is returned

#### Scenario: Initial size above maximum

- **GIVEN** a builder with the default initial size 256 by 256, max size 64 by 64 and one 1 by 1 texture
- **WHEN** it is built
- **THEN** a not enough space error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that exceeds the max size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-128 fails

### Requirement: HAS-129 Dynamic atlas builder

When a texture is added to a dynamic atlas builder, the Hearth image module shall allocate a rectangle of the texture size plus padding inside the atlas size minus padding, place the texture after the top and left padding, copy it into the atlas image, add the section to the layout and return its index, or return a failed to allocate space error or an uninitialized atlas or source texture error for an image without pixel data, and panic for an atlas image without main-world usage once space is allocated.

Source: Bevy v0.20.1 `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:48`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:72`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:84`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:88`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:90`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:105`.

Known Bevy quirk (copied): Bevy asserts that the atlas image has the MAIN_WORLD usage and panics otherwise; the add method documents that usage as the caller's responsibility, so the panic marks misuse of a documented precondition and Hearth keeps it (council rule Q5-rule), citing `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:56`, `crates/bevy_image/src/dynamic_texture_atlas_builder.rs:77`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `allocate_textures` (crates/bevy_image/src/dynamic_texture_atlas_builder.rs:174), `allocate_textures_with_padding` (crates/bevy_image/src/dynamic_texture_atlas_builder.rs:281).

#### Scenario: Acceptance

- **GIVEN** a 12 by 12 dynamic atlas with padding 1
- **WHEN** three 3 by 3 textures are added
- **THEN** their sections are 1,1 to 4,4, then 5,1 to 8,4, then 1,5 to 4,8, as in the Bevy test allocate_textures_with_padding

#### Scenario: Atlas without main-world usage

- **GIVEN** a 12 by 12 dynamic atlas whose atlas image has only render-world usage
- **WHEN** a 3 by 3 texture is added
- **THEN** the call panics with a message that names the MAIN_WORLD usage flag, as in Bevy v0.20.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores padding
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-129 fails
