# Hearth sprite components, anchors, slicing and bounds (bevy_sprite)

## ADDED Requirements

### Requirement: HUI-001 Sprite constructors and defaults

The Hearth sprite component shall default to the default image handle, no texture atlas, a white tint, no flips, no custom size, no rect, the auto image mode and the blend alpha mode, with each constructor changing only the fields it names.

#### Scenario: Acceptance

- **GIVEN** no sprite
- **WHEN** Sprite from_color is called with black and size 50 by 100
- **THEN** the sprite has color black, custom size 50 by 100, flip_x false, flip_y false, rect none, image mode auto and alpha mode blend

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the sprite alpha mode to opaque
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-001 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:17`, `crates/bevy_sprite/src/sprite.rs:48`, `crates/bevy_sprite/src/sprite.rs:56`, `crates/bevy_sprite/src/sprite.rs:64`, `crates/bevy_sprite/src/sprite.rs:73`, `crates/bevy_sprite/src/sprite.rs:195`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-002 Anchor constants equal Bevy offsets

The Hearth sprite anchor shall define the nine named anchors as offsets with components drawn from minus 0.5, 0 and 0.5, with bottom left equal to minus 0.5 and minus 0.5, top right equal to 0.5 and 0.5, and the default anchor equal to center at 0 and 0.

#### Scenario: Acceptance

- **GIVEN** the anchor constants
- **WHEN** as_vec is read for bottom left, center right and the default anchor
- **THEN** the results are (-0.5, -0.5), (0.5, 0.0) and (0.0, 0.0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defines top left as (-0.5, -0.5)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-002 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:303`, `crates/bevy_sprite/src/sprite.rs:307`, `crates/bevy_sprite/src/sprite.rs:315`, `crates/bevy_sprite/src/sprite.rs:318`, `crates/bevy_sprite/src/sprite.rs:323`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-003 Pixel space point mapping

When a point in sprite local space is mapped to pixel space, the Hearth sprite component shall take the texture rect from the sprite rect offset by any atlas rect minimum, else the atlas rect, else the whole image with a 1 by 1 size for an unloaded image, subtract the anchor centre, flip the y axis, scale by the texture rect size divided by the sprite size, add the texture rect centre, and return Ok exactly for results inside the texture rect with its edges included.

#### Scenario: Acceptance

- **GIVEN** a sprite with a 5 by 10 image, default anchor and no custom size
- **WHEN** points (-2, -4.5), (0, 0) and (3, 0) are mapped
- **THEN** the results are Ok (0.5, 9.5), Ok (2.5, 5.0) and Err (5.5, 5.0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns Ok for a point outside the texture rect
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-003 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:92`, `crates/bevy_sprite/src/sprite.rs:102`, `crates/bevy_sprite/src/sprite.rs:114`, `crates/bevy_sprite/src/sprite.rs:124`, `crates/bevy_sprite/src/sprite.rs:140`, `crates/bevy_sprite/src/sprite.rs:145`, `crates/bevy_math/src/rects/rect.rs:249`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-004 Pixel space point honours flips

While a sprite has flip x set, the Hearth sprite component shall negate the x offset from the sprite centre before pixel mapping.

#### Scenario: Acceptance

- **GIVEN** a sprite with a 5 by 10 image, flip_x true and the bottom left anchor
- **WHEN** the point (0.5, 9.5) is mapped
- **THEN** the result is Ok (4.5, 0.5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores flip_x during pixel mapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-004 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:119`, `crates/bevy_sprite/src/sprite.rs:124`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-005 Zero sized sprite never contains points

If the sprite size has a zero width or zero height, then the Hearth sprite component shall return an error carrying the local point relative to the sprite centre after negating x for a flip x sprite and negating y for a sprite without flip y.

#### Scenario: Acceptance

- **GIVEN** a sprite with a 5 by 10 image and custom size 0 by 0
- **WHEN** the point (30, 15) is mapped
- **THEN** the result is Err (30, -15)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that divides by the zero size and returns NaN
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-005 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:114`, `crates/bevy_sprite/src/sprite.rs:119`, `crates/bevy_sprite/src/sprite.rs:124`, `crates/bevy_sprite/src/sprite.rs:128`, `crates/bevy_sprite/src/sprite.rs:618`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-006 Image mode helper queries

The Hearth sprite image mode shall report slice use only for the sliced and tiled modes, return the scaling mode only for the scale mode, and report the slice border as out of bounds exactly for a sliced mode whose min inset plus max inset is greater than or equal to the image size on at least one axis.

#### Scenario: Acceptance

- **GIVEN** a sliced image mode with border all 10
- **WHEN** slice_border_out_of_bounds is asked for image sizes 20 by 40, 40 by 20 and 21 by 40, and a tiled mode is asked for 1 by 1
- **THEN** the answers are true, true, false and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports out of bounds only for strictly greater border sums
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-006 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:202`, `crates/bevy_sprite/src/sprite.rs:226`, `crates/bevy_sprite/src/sprite.rs:236`, `crates/bevy_sprite/src/sprite.rs:246`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-007 Border rect and slicer defaults

The Hearth texture slicer shall default to a zero border, stretch scale modes for centre and sides and a maximum corner scale of 1.0, with border rect constructors setting both insets from all, from axes as horizontal and vertical, and from a four element array as min x, max x, min y, max y.

#### Scenario: Acceptance

- **GIVEN** no slicer
- **WHEN** a default texture slicer is built and a border rect is built from the array 1, 2, 3, 4
- **THEN** max corner scale is 1.0 and the border rect has min inset (1, 3) and max inset (2, 4)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reads the four element array as min x, min y, max x, max y
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-007 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/texture_slice/border_rect.rs:10`, `crates/bevy_sprite/src/texture_slice/border_rect.rs:19`, `crates/bevy_sprite/src/texture_slice/border_rect.rs:24`, `crates/bevy_sprite/src/texture_slice/border_rect.rs:34`, `crates/bevy_sprite/src/texture_slice/border_rect.rs:49`, `crates/bevy_sprite/src/texture_slice/slicer.rs:14`, `crates/bevy_sprite/src/texture_slice/slicer.rs:47`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-008 Sprite bounds from size and anchor

When a sprite with neither a frustum culling opt out nor an automatic bounds opt out is added without bounds or has its sprite or anchor changed, the Hearth sprite plugin shall set its bounding box centre to minus anchor times size and its half extents to half the size with zero depth, taking size from custom size, then rect size, then the atlas rect for atlas sprites or the loaded image size otherwise, and leave the bounds of a sprite with no available size unset or unchanged.

#### Scenario: Acceptance

- **GIVEN** a sprite with a default image, a rect from (0, 0) to (0.5, 1.0) and the top right anchor
- **WHEN** the bounds pass runs
- **THEN** the bounding box centre is (-0.25, -0.5, 0) and half extents are (0.25, 0.5, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the image size instead of the rect size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-008 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/lib.rs:71`, `crates/bevy_sprite/src/lib.rs:130`, `crates/bevy_sprite/src/lib.rs:138`, `crates/bevy_sprite/src/lib.rs:166`, `crates/bevy_sprite/src/lib.rs:181`, `crates/bevy_sprite/src/lib.rs:196`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-009 Pixel space point honours flip y

While a sprite has flip y set, the Hearth sprite component shall keep the y offset from the sprite centre unnegated before pixel mapping.

#### Scenario: Acceptance

- **GIVEN** a sprite with a 5 by 10 image, flip_y true and the top right anchor
- **WHEN** the point (-4.5, -0.5) is mapped
- **THEN** the result is Ok (0.5, 9.5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that negates the y offset for flipped sprites
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-009 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/sprite.rs:124`, `crates/bevy_sprite/src/sprite.rs:484`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
