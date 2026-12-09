# Hearth editable text viewport scrolling

## ADDED Requirements

### Requirement: HUI-092 Viewport clamp and displacement scroll

When the viewport scrolls by a displacement, the Hearth text viewport shall add it to the offset and clamp each axis between 0 and the content size minus the viewport size, using 0 where the content is smaller.

#### Scenario: Acceptance

- **GIVEN** a 100 by 50 viewport
- **WHEN** it scrolls by 1000,1000 within content 180 by 90
- **THEN** the offset reads 80,40, and within content 80 by 40 any scroll gives 0,0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the offset exceed the content edge
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-092 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:53`, `crates/bevy_text/src/scroll.rs:62`, `crates/bevy_text/src/scroll.rs:70`, `crates/bevy_text/src/scroll.rs:77`, `crates/bevy_text/src/scroll.rs:437`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-093 Scroll to point moves least

When the viewport scrolls to a point, the Hearth text viewport shall move each axis only by the distance that brings the point inside the viewport and then clamp to the content.

#### Scenario: Acceptance

- **GIVEN** a 100 by 50 viewport at 50,50 in content 250 by 180
- **WHEN** it scrolls to 160,100 and then to 60,110
- **THEN** the offsets read 60,50 and then 60,60, and scrolling to 1000,1000 from zero gives 150,130

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that centres the point in the viewport
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-093 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:83`, `crates/bevy_text/src/scroll.rs:251`, `crates/bevy_text/src/scroll.rs:457`, `crates/bevy_text/src/scroll.rs:481`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-094 Scroll by visual lines

When the viewport scrolls by lines, the Hearth text viewport shall move by the distance between visual line starts, interpolate a fractional amount across the next line interval in the scroll direction, clamp the offset between 0 and the last line bottom minus the viewport height, and leave the offset unchanged for a layout with no lines.

#### Scenario: Acceptance

- **GIVEN** a 100 by 40 viewport at offset 5 over lines starting 0, 10, 25, 45 and 70 ending 100
- **WHEN** it scrolls by 3 lines and then by minus 1 line
- **THEN** the offsets read 50 and then 30, and scrolling 1000 lines in 10 lines of 20 with a 60 high viewport gives 140

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that snaps the offset to line starts
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-094 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:144`, `crates/bevy_text/src/scroll.rs:151`, `crates/bevy_text/src/scroll.rs:155`, `crates/bevy_text/src/scroll.rs:162`, `crates/bevy_text/src/scroll.rs:171`, `crates/bevy_text/src/scroll.rs:186`, `crates/bevy_text/src/scroll.rs:204`, `crates/bevy_text/src/scroll.rs:394`, `crates/bevy_text/src/scroll.rs:369`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-095 Caret reveal with margins and lines

When a caret is revealed, the Hearth text viewport shall leave the offset unchanged for a caret inside the region inset from each viewport edge by the margin fraction of the viewport size, using 0 for a non-finite margin and a clamp to 0 to 0.5 for a finite one, and otherwise move each axis by the least distance that brings the caret into the region, centre a caret larger than the region, snap a vertical move to the line start at or beyond the target in the scroll direction, and clamp the offset to the layout size extended to the caret far corner.

Deviation from Bevy v0.20.1: Bevy clamps the margin with clamp(0, 0.5), so a +inf margin becomes 0.5 (NaN and -inf become 0), which contradicts the EditableText cursor_margin doc saying non-finite values are treated as zero; Hearth treats every non-finite margin component as 0 and clamps finite ones to 0 to 0.5, citing `crates/bevy_text/src/scroll.rs:104` and `crates/bevy_text/src/editing.rs:138` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a 100 by 100 viewport at 50,50 over 15 lines of 20 in content 300 by 300
- **WHEN** the caret 140,80 to 142,100 is revealed with margins 0.2 and, from 50,50 again, with margins +inf
- **THEN** the offset reads 62,50 with margins 0.2 and stays 50,50 with margins +inf, and a caret 95,0 to 110,20 in content 100 by 20 with a 50 by 20 viewport and margins 0 gives 60,0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps a +inf margin to 0.5 as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the +inf reveal moves the offset to 91,40 and the requirement check for HUI-095 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:92`, `crates/bevy_text/src/scroll.rs:100`, `crates/bevy_text/src/scroll.rs:104`, `crates/bevy_text/src/scroll.rs:109`, `crates/bevy_text/src/scroll.rs:115`, `crates/bevy_text/src/scroll.rs:127`, `crates/bevy_text/src/scroll.rs:261`, `crates/bevy_text/src/scroll.rs:666`, `crates/bevy_text/src/scroll.rs:630`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-096 Scrollable layout width by line break

The Hearth text viewport shall set the scrollable width to the viewport width for character wrapping and to the greater of layout and viewport width otherwise, extended to the caret right edge for no wrap or overflowing content.

#### Scenario: Acceptance

- **GIVEN** layout width 102, viewport width 100 and caret 95,0 to 110,20
- **WHEN** the scrollable width is computed for any character, word boundary and no wrap
- **THEN** the results are 100, 110 and 110, and word boundary 150 with no caret gives 150

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extends character-wrapped text to the caret
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-096 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:233`, `crates/bevy_text/src/scroll.rs:765`, `crates/bevy_text/src/scroll.rs:780`, `crates/bevy_text/src/scroll.rs:788`, `crates/bevy_text/src/scroll.rs:801`, `crates/bevy_text/src/scroll.rs:814`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
