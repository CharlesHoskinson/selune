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

When the viewport scrolls by lines, the Hearth text viewport shall move by the distance between visual line starts, interpolate fractional amounts across the next line interval in the scroll direction, and clamp to the last line bottom.

#### Scenario: Acceptance

- **GIVEN** a 100 by 40 viewport at offset 5 over lines starting 0, 10, 25, 45 and 70 ending 100
- **WHEN** it scrolls by 3 lines and then by minus 1 line
- **THEN** the offsets read 50 and then 30, and scrolling 1000 lines in 10 lines of 20 with a 60 high viewport gives 140

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that snaps the offset to line starts
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-094 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:144`, `crates/bevy_text/src/scroll.rs:210`, `crates/bevy_text/src/scroll.rs:219`, `crates/bevy_text/src/scroll.rs:224`, `crates/bevy_text/src/scroll.rs:299`, `crates/bevy_text/src/scroll.rs:314`, `crates/bevy_text/src/scroll.rs:339`, `crates/bevy_text/src/scroll.rs:355`, `crates/bevy_text/src/scroll.rs:369`, `crates/bevy_text/src/scroll.rs:383`, `crates/bevy_text/src/scroll.rs:394`, `crates/bevy_text/src/scroll.rs:409`, `crates/bevy_text/src/scroll.rs:424`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-095 Caret reveal with margins and lines

When the caret leaves the margin-inset reveal region, the Hearth text viewport shall scroll each axis by the distance that returns it to the region, centre a caret larger than the region, align vertical moves to the next line start in the scroll direction, and clamp to the layout bounds.

#### Scenario: Acceptance

- **GIVEN** a 100 by 100 viewport at 50,50 over 15 lines of 20 in content 300 by 300 with margins 0.2
- **WHEN** the caret 140,80 to 142,100 is revealed
- **THEN** the offset reads 62,50, and a caret 95,0 to 110,20 in content 100 by 20 with a 50 by 20 viewport gives 60,0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the reveal margins
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-095 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/scroll.rs:92`, `crates/bevy_text/src/scroll.rs:104`, `crates/bevy_text/src/scroll.rs:129`, `crates/bevy_text/src/scroll.rs:261`, `crates/bevy_text/src/scroll.rs:496`, `crates/bevy_text/src/scroll.rs:515`, `crates/bevy_text/src/scroll.rs:550`, `crates/bevy_text/src/scroll.rs:578`, `crates/bevy_text/src/scroll.rs:613`, `crates/bevy_text/src/scroll.rs:630`, `crates/bevy_text/src/scroll.rs:647`, `crates/bevy_text/src/scroll.rs:666`, `crates/bevy_text/src/scroll.rs:711`, `crates/bevy_text/src/scroll.rs:738`.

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
