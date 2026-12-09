# Hearth tilemap chunks and tile orientation

## ADDED Requirements

### Requirement: HUI-035 Tile transform centres tiles in a chunk

The Hearth tilemap chunk shall place the tile at a given position at x equal to position x times tile width plus half a tile width minus half the chunk width, and at y computed the same way from the height, with z 0.

#### Scenario: Acceptance

- **GIVEN** a chunk of 2 by 2 tiles with display size 16 by 16
- **WHEN** the tile transform for position (0, 0) and (1, 1) is computed
- **THEN** the translations are (-8, -8, 0) and (8, 8, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places the tile corner instead of the tile centre
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-035 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:56`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:69`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-036 Tilemap chunk mesh material and updates

When a tilemap chunk is inserted while its tile data length equals chunk width times height, the Hearth tilemap chunk shall attach a rectangle mesh of chunk size times tile display size taken from a per size mesh cache and a new tilemap material holding the tileset, a new tile data image of the packed tiles and the chunk alpha mode.

#### Scenario: Acceptance

- **GIVEN** two chunks of 4 by 4 tiles with display size 8 by 8 and tile data of length 16
- **WHEN** the chunks are inserted
- **THEN** both share one 32 by 32 mesh handle and each holds its own tilemap material and tile data image

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a new mesh per chunk of equal size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-036 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:137`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:152`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:164`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:169`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:171`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:187`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-037 Tile data defaults and packing

The Hearth tilemap chunk shall default a tile to index 0, white, visible and default orientation, pack it as index, sRGB 8 bit color and flags equal to visible plus orientation shifted left by 1 in an unsigned 16 bit RGBA image with nearest sampling, and pack an empty tile with index 65535 so the shader discards it.

#### Scenario: Acceptance

- **GIVEN** a tile with index 3, visible, orientation rotate 90
- **WHEN** it is packed
- **THEN** the packed index is 3 and the flags are 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that packs the visible flag above the orientation bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-037 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:97`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:118`, `crates/bevy_sprite_render/src/tilemap_chunk/tilemap_chunk_material.rs:64`, `crates/bevy_sprite_render/src/tilemap_chunk/tilemap_chunk_material.rs:83`, `crates/bevy_sprite_render/src/tilemap_chunk/tilemap_chunk_material.rs:103`, `crates/bevy_sprite_render/src/tilemap_chunk/tilemap_chunk_material.wesl:51`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-038 Y down tile rows are reversed

When tile data is converted from y down order, the Hearth tilemap chunk shall reverse the row order and keep the order within each row, with tile lookup by position reading index x plus y times width.

#### Scenario: Acceptance

- **GIVEN** a 2 by 3 chunk with y down indices 1, 2, 3, 4, 5, 6
- **WHEN** it is converted
- **THEN** the stored indices are 5, 6, 3, 4, 1, 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reverses each row instead of the row order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-038 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:256`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:267`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:289`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:319`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-039 Tile orientation bit encoding

The Hearth tile orientation shall encode horizontal mirror as bit 4, vertical mirror as bit 2 and diagonal mirror as bit 1, with rotate 90 equal to 3, rotate 180 equal to 6, rotate 270 equal to 5, and construction from three mirror flags returning the matching orientation.

#### Scenario: Acceptance

- **GIVEN** no orientation
- **WHEN** from_bools is called with false, true, true
- **THEN** the result is rotate 90 and its mirror flags read false, true, true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that encodes rotate 90 as the diagonal bit alone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-039 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:40`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:43`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:54`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:63`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:191`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:200`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-040 Tile orientation composition and inverse

The Hearth tile orientation shall map a position by the orientation such that applying one orientation then a second equals applying their composition, and applying an orientation then its inverse returns the original position.

#### Scenario: Acceptance

- **GIVEN** the position (1, 2)
- **WHEN** rotate 90 is applied, and rotate 90 then its inverse is applied
- **THEN** the results are (-2, 1) and (1, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns rotate 90 as its own inverse
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-040 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:95`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:111`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:138`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:251`, `crates/bevy_sprite_render/src/tilemap_chunk/tile_orientation.rs:281`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-041 Tilemap chunk rejects wrong tile data length

If tilemap chunk tile data length differs from chunk width times height, then the Hearth tilemap chunk shall skip building or updating the chunk mesh, material and tile data image and log a warning that names the expected length before the actual length.

Deviation from Bevy v0.20.1: on tile data updates Bevy formats its "Expected {}, got {}" warning with the actual length first and the expected length second (`crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:215`), unlike its insert hook (`crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:154`); Hearth reports expected then actual on both paths (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a 4 by 4 chunk inserted with tile data of length 15, and a second valid 4 by 4 chunk
- **WHEN** the first chunk is inserted, and the tile data of the second is then replaced with data of length 17 and one update runs
- **THEN** the first chunk gets no mesh or material and a warning says expected 16, got 15, and the second chunk image is unchanged and a warning says expected 16, got 17

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy and logs expected 17, got 16 on the update path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-041 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:152`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:161`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:213`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:222`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-449 Tilemap chunk tile data updates

When the tile data of a tilemap chunk that holds a tilemap material changes and its length equals chunk width times height, the Hearth tilemap chunk shall replace the bytes of the material tile data image with the newly packed tiles and mark the material changed while keeping its fields.

#### Scenario: Acceptance

- **GIVEN** an inserted 4 by 4 chunk with tile data of length 16 whose first tile has tileset index 0
- **WHEN** the first tile is set to tileset index 7 and one update runs
- **THEN** the chunk keeps the same material and tile data image handles, the first packed u16 of the image is 7, and the material reports a change

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores tile data changes after insertion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-449 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:199`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:207`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:229`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:236`, `crates/bevy_sprite_render/src/tilemap_chunk/mod.rs:250`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
