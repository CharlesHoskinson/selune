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

Source: Bevy v0.20.1 `crates/bevy_sprite/src/text2d.rs:102`, `crates/bevy_sprite/src/text2d.rs:106`, `crates/bevy_sprite/src/text2d.rs:151`, `crates/bevy_text/src/text_access.rs:140`, `crates/bevy_text/src/text_access.rs:171`, `crates/bevy_text/src/text_access.rs:181`, `crates/bevy_sprite/src/text2d.rs:398`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-013 Text2d layout uses the largest scale factor

When 2D text, its layout, bounds or hinting change, the chosen scale factor differs from the stored layout scale factor, or the primary window logical size changes for text using viewport sizes, the Hearth 2D text layout shall lay the text out at the largest target scale factor among all cameras that see sprite class entities and whose render layers intersect the text layers, multiply explicit bounds by that factor, drop the width bound under no wrap line breaking, skip text that no such camera sees, and log an error and skip the text for this frame on a fatal layout error.

Deviation from Bevy v0.20.1: Bevy sets its viewport-changed flag when the window size is unchanged (`crates/bevy_sprite/src/text2d.rs:198`), reuses the previous scale factor when the entity mask equals the previous winning camera mask instead of taking the maximum its comment promises (`crates/bevy_sprite/src/text2d.rs:232`), and panics on fatal text errors (`crates/bevy_sprite/src/text2d.rs:302`, `crates/bevy_sprite/src/text2d.rs:332`); Hearth flags only real size changes, always takes the maximum over intersecting cameras, and logs an error and skips the entity instead of terminating (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** camera A on layers 0 and 1 with target scale factor 1 and camera B on layer 1 with target scale factor 2, both seeing sprite class entities, a Text2d entity E1 on layer 0 queried first, and a Text2d entity E2 on layers 0 and 1 with bounds width 100 and wrapping line breaks
- **WHEN** the layout pass runs, and on the next frame the primary window logical size is unchanged for a Text2d entity E3 whose font size uses viewport units
- **THEN** E1 is laid out at scale factor 1, E2 at scale factor 2 with layout bounds width 200, and E3 is not re-laid out on the unchanged frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy: it reuses the previous scale factor when the entity mask equals the previous winning camera mask, laying out E2 at 1, and flags the viewport as changed when its size is unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-013 fails

Source: Bevy v0.20.1 `crates/bevy_sprite/src/text2d.rs:203`, `crates/bevy_sprite/src/text2d.rs:237`, `crates/bevy_sprite/src/text2d.rs:249`, `crates/bevy_sprite/src/text2d.rs:255`, `crates/bevy_sprite/src/text2d.rs:259`, `crates/bevy_sprite/src/text2d.rs:198`, `crates/bevy_sprite/src/text2d.rs:232`, `crates/bevy_sprite/src/text2d.rs:302`, `crates/bevy_sprite/src/text2d.rs:332`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-014 Text2d bounds use logical size

When 2D text layout info changes on an entity without a frustum culling opt out, the Hearth 2D text layout shall set its bounding box to a size equal to the explicit bounds or else the layout size divided by the layout scale factor, centred at minus anchor times that size, with zero depth.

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

Where 2D text is enabled, the Hearth sprite renderer shall extract each view visible 2D text block as background rectangles for sections with a background color, then for a block with a 2D text shadow its glyphs and decorations offset by the shadow offset in the shadow color, then glyphs in their section text color with white as fallback, then underline and strikethrough rectangles in their own color or else the text color.

#### Scenario: Acceptance

- **GIVEN** a Text2d entity with a red text color, no background color and a default Text2dShadow component
- **WHEN** the extract pass runs
- **THEN** the extracted list holds the shadow glyph quads in black offset by (4, -4) before the red glyph quads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extracts glyphs before their shadow
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-015 fails

Source: Bevy v0.20.1 `crates/bevy_sprite_render/src/text2d/mod.rs:69`, `crates/bevy_sprite_render/src/text2d/mod.rs:87`, `crates/bevy_sprite_render/src/text2d/mod.rs:111`, `crates/bevy_sprite_render/src/text2d/mod.rs:155`, `crates/bevy_sprite_render/src/text2d/mod.rs:203`, `crates/bevy_sprite_render/src/text2d/mod.rs:217`, `crates/bevy_sprite_render/src/text2d/mod.rs:253`, `crates/bevy_sprite_render/src/lib.rs:92`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
