# Hearth text shaping, layout, measurement and section access

## ADDED Requirements

### Requirement: HUI-067 Text buffer shaping rules

When text sections are shaped, the Hearth text layout shall record every text entity in order, skip sections with empty text or a font size at or below zero, and set the viewport and rem usage flags from the section font size units.

#### Scenario: Acceptance

- **GIVEN** a root with 2 rem text and a span with 0 px text
- **WHEN** the buffer is updated with scale factor 1
- **THEN** both entities are recorded, only the root text is laid out, and the block uses rem sizes but not viewport sizes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records only laid out entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-067 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/pipeline.rs:72`, `crates/bevy_text/src/pipeline.rs:113`, `crates/bevy_text/src/pipeline.rs:118`, `crates/bevy_text/src/pipeline.rs:138`, `crates/bevy_text/src/pipeline.rs:197`, `crates/bevy_text/src/text.rs:24`, `crates/bevy_text/src/text.rs:88`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-068 Zero or negative scale factor refused

If the scale factor is at or below zero, then the Hearth text layout shall not shape the text and return the degenerate scale factor error instead.

#### Scenario: Acceptance

- **GIVEN** a text block with one span
- **WHEN** the buffer is updated with scale factor 0
- **THEN** the result is the degenerate scale factor error and no glyphs are produced

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shapes the text at scale 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-068 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/pipeline.rs:91`, `crates/bevy_text/src/error.rs:31`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-069 Rerender detection marks root blocks

When a root text font, layout, line height, letter spacing or children change, or a descendant span or inline box changes, the Hearth text layout shall set needs rerender on the nearest ancestor computed text block.

#### Scenario: Acceptance

- **GIVEN** a root text entity with a child span whose computed block has needs rerender false
- **WHEN** the span text changes and rerender detection runs
- **THEN** the root computed block reports needs rerender true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks the span instead of the root block
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-069 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:1562`, `crates/bevy_text/src/text.rs:1610`, `crates/bevy_text/src/text.rs:1637`, `crates/bevy_text/src/text.rs:117`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-070 Computed block rerender query

The Hearth text layout shall report a computed text block as needing rerender exactly for a set flag, for a viewport change on a block using viewport sizes, or for a rem size change on a block using rem sizes.

#### Scenario: Acceptance

- **GIVEN** a computed block with the flag false that uses rem sizes only
- **WHEN** needs rerender is queried with viewport changed true then rem changed true
- **THEN** the results are false then true; a default block reports true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the rem usage flag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-070 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:96`, `crates/bevy_text/src/text.rs:112`, `crates/bevy_text/src/text.rs:107`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-071 Text spans and inline boxes in layout

When a text block contains inline boxes, the Hearth text layout shall reserve each box at its text position scaled by the scale factor, defaulting box kind to out of flow, and report each box entity, kind and rectangle in the layout info.

#### Scenario: Acceptance

- **GIVEN** text ab with an in-flow inline box of 10 by 10 after a
- **WHEN** layout runs at scale factor 2
- **THEN** the layout info lists the box entity as in flow with a 20 by 20 rectangle; a default inline box reads out of flow

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults inline box kind to in flow
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-071 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/inline_box.rs:9`, `crates/bevy_text/src/inline_box.rs:27`, `crates/bevy_text/src/pipeline.rs:270`, `crates/bevy_text/src/pipeline.rs:458`, `crates/bevy_text/src/pipeline.rs:50`, `crates/bevy_text/src/parley_context.rs:25`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-072 Text measure min and max sizes

When text is measured, the Hearth text layout shall report the min size as the ceiled layout size at width 0, the max size as the ceiled unbounded layout size, and a computed size for given bounds as the ceiled layout size or zero for non-finite sizes.

#### Scenario: Acceptance

- **GIVEN** the text hello world in Fira Mono
- **WHEN** the text is measured
- **THEN** the min width equals the widest word width and the max width equals the full single-line width, both ceiled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the max size at width 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-072 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/pipeline.rs:298`, `crates/bevy_text/src/pipeline.rs:311`, `crates/bevy_text/src/pipeline.rs:332`, `crates/bevy_text/src/pipeline.rs:600`, `crates/bevy_text/src/pipeline.rs:621`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-073 Positioned glyphs and layout size

When the layout info is updated, the Hearth text layout shall emit one positioned glyph per shaped glyph at the glyph position plus atlas offset plus half the atlas rectangle, floor the position for unsmoothed fonts, and set the size to the ceiled layout width and height.

#### Scenario: Acceptance

- **GIVEN** one line of text with font smoothing none
- **WHEN** the layout info is updated
- **THEN** each glyph position equals floor of its pen position plus offset plus half its rectangle size, and the size is ceiled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the half rectangle term
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-073 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/pipeline.rs:343`, `crates/bevy_text/src/pipeline.rs:355`, `crates/bevy_text/src/pipeline.rs:429`, `crates/bevy_text/src/pipeline.rs:473`, `crates/bevy_text/src/glyph.rs:15`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-074 Layout info default and clear

When layout info is created or cleared, the Hearth text layout shall set the scale factor to 1, the size to zero, the cursor to none and empty the glyph, run, selection, preedit and inline box lists.

#### Scenario: Acceptance

- **GIVEN** layout info holding glyphs and scale factor 2
- **WHEN** it is cleared
- **THEN** scale factor reads 1, size reads zero and every list is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the previous scale factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-074 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/pipeline.rs:511`, `crates/bevy_text/src/pipeline.rs:524`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-075 Run decoration geometry

The Hearth text layout shall record one run geometry per glyph run with its section index and line bounds, and place strikethrough and underline centres at the run centre x and the line y plus half the thickness, with width equal to the run width.

#### Scenario: Acceptance

- **GIVEN** a run geometry with bounds 10,0 to 50,20, underline y 15 and thickness 2
- **WHEN** underline position and size are read
- **THEN** they return 30,16 and 40,2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that centres the underline at its top edge
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-075 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/pipeline.rs:443`, `crates/bevy_text/src/pipeline.rs:559`, `crates/bevy_text/src/pipeline.rs:567`, `crates/bevy_text/src/pipeline.rs:572`, `crates/bevy_text/src/pipeline.rs:580`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-076 Text span iteration order

When a text root is iterated, the Hearth text reader shall yield the root at index 0 and depth 0 and then each descendant text span or inline box depth first in child order with its stack depth, skip children that are neither, and return from get the item at the given index of that order.

#### Scenario: Acceptance

- **GIVEN** a root with text A whose children are span B with child span C and then inline box D
- **WHEN** the reader iterates the root and calls get with index 3
- **THEN** the items are A depth 0, B depth 1, C depth 2 and box D depth 1, and get 3 returns box D

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that visits D before C
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-076 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_access.rs:76`, `crates/bevy_text/src/text_access.rs:90`, `crates/bevy_text/src/text_access.rs:140`, `crates/bevy_text/src/text_access.rs:163`, `crates/bevy_text/src/text_access.rs:171`, `crates/bevy_text/src/text.rs:198`, `crates/bevy_text/src/text.rs:194`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-077 Text writer access skips inline boxes

When text sections are written through the text writer, the Hearth text writer shall count inline boxes toward the index, return none for an index that lands on an inline box, skip inline boxes in the for each visitors, and stop a visit once the callback returns false.

#### Scenario: Acceptance

- **GIVEN** a root with text A whose children are inline box B and then span C
- **WHEN** get is called with index 1 and with index 2, and for each text runs
- **THEN** index 1 returns none, index 2 returns span C, and for each text visits A then C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns span C for index 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-077 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_access.rs:248`, `crates/bevy_text/src/text_access.rs:300`, `crates/bevy_text/src/text_access.rs:309`, `crates/bevy_text/src/text_access.rs:479`, `crates/bevy_text/src/text_access.rs:534`, `crates/bevy_text/src/text_access.rs:543`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
