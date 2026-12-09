# Hearth 2D text components, layout and extraction

## ADDED Requirements

### Requirement: HUI-012 Text2d component defaults

Where 2D text is enabled, the Hearth 2D text component shall store the given string, default its shadow to offset 4 and minus 4 in black, and iterate spans and inline boxes depth first without entering children of an inline box.

#### Scenario: Acceptance

- **GIVEN** a Text2d root with a span holding an inline box of size 20 by 10 that has its own span child, and a tail span
- **WHEN** the 2D text reader iterates the root
- **THEN** the entities and depths are root 0, span 1, inline box 2, tail 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that visits the span nested inside the inline box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-012 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/text2d.rs:102`, `crates/bevy_sprite/src/text2d.rs:106`, `crates/bevy_sprite/src/text2d.rs:133`, `crates/bevy_sprite/src/text2d.rs:143`, `crates/bevy_sprite/src/text2d.rs:154`, `crates/bevy_sprite/src/text2d.rs:398`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-013 Text2d layout uses the largest scale factor

When 2D text changes or its target scale factor changes, the Hearth 2D text layout shall lay it out at the largest scale factor among cameras whose render layers intersect the text layers, with explicit bounds multiplied by that factor.

#### Scenario: Acceptance

- **GIVEN** a Text2d entity seen by two cameras with scale factors 1 and 2 and bounds width 100
- **WHEN** the layout pass runs
- **THEN** the layout scale factor is 2 and the layout bounds width is 200

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the first camera scale factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-013 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/text2d.rs:167`, `crates/bevy_sprite/src/text2d.rs:240`, `crates/bevy_sprite/src/text2d.rs:249`, `crates/bevy_sprite/src/text2d.rs:263`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-014 Text2d bounds use logical size

When 2D text layout info changes, the Hearth 2D text layout shall set a bounding box whose size equals the explicit bounds or the layout size divided by the scale factor, placed relative to the anchor, with zero depth.

#### Scenario: Acceptance

- **GIVEN** a Text2d entity laid out at scale factor 2
- **WHEN** the bounds pass runs
- **THEN** twice the half extents equals the layout size divided by 2 on both axes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the physical layout size for the bounding box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-014 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/text2d.rs:343`, `crates/bevy_sprite/src/text2d.rs:357`, `crates/bevy_sprite/src/text2d.rs:367`, `crates/bevy_sprite/src/text2d.rs:576`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-015 Text2d glyph and shadow extraction

Where 2D text is enabled, the Hearth sprite renderer shall extract each visible 2D text block as background rectangles, then shadow glyphs offset by the shadow offset in the shadow color, then glyphs in their section text color with white as fallback.

#### Scenario: Acceptance

- **GIVEN** a Text2d entity with a red text color and a default shadow
- **WHEN** the extract pass runs
- **THEN** the extracted list holds the shadow glyph quads in black offset by (4, -4) before the red glyph quads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extracts glyphs before their shadow
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-015 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/text2d/mod.rs:24`, `crates/bevy_sprite_render/src/text2d/mod.rs:102`, `crates/bevy_sprite_render/src/text2d/mod.rs:111`, `crates/bevy_sprite_render/src/text2d/mod.rs:203`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
