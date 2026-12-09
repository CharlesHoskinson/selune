# Hearth editable text and text edits

## ADDED Requirements

### Requirement: HUI-081 Editable text defaults

The Hearth editable text shall default to cursor margins of 0.2, cursor width 0.2, a blink period of 1 second, no character limit, 1 visible line, no visible width, newlines disallowed, an editable read write mode and a cursor style of slate 700 caret, sky 300 selection, sky 400 unfocused selection and radius 0.

#### Scenario: Acceptance

- **GIVEN** a default editable text and cursor style
- **WHEN** their fields are read
- **THEN** they match the listed defaults and the read write mode reads editable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults allow newlines to true
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-081 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:159`, `crates/bevy_text/src/editing.rs:100`, `crates/bevy_text/src/editing.rs:319`, `crates/bevy_text/src/cursor.rs:32`, `crates/bevy_text/src/editing.rs:189`, `crates/bevy_text/src/editing.rs:195`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-082 Initial text queues cursor at end

When editable text is created with initial text, the Hearth editable text shall hold that text and queue one text end edit without selection.

#### Scenario: Acceptance

- **GIVEN** no editable text
- **WHEN** editable text is created with hello
- **THEN** the value reads hello and pending edits holds exactly text end false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places the cursor at the start
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-082 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:181`, `crates/bevy_text/src/editing.rs:202`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-083 Pending edits applied in order

When pending edits are applied, the Hearth editable text shall apply them in first in first out order and keep an unresolved clipboard paste together with all later edits queued for the next frame.

#### Scenario: Acceptance

- **GIVEN** editable text with edits insert a, paste with a pending clipboard read, insert b
- **WHEN** pending edits are applied
- **THEN** the value reads a, the pending paste is kept and insert b stays queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies insert b before the paste
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-083 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:207`, `crates/bevy_text/src/editing.rs:220`, `crates/bevy_text/src/editing.rs:242`, `crates/bevy_text/src/editing.rs:259`, `crates/bevy_text/src/editing.rs:265`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-084 Clear resets text and pending edits

When editable text is cleared, the Hearth editable text shall set the text to empty, drop pending edits and any pending paste, and queue a text start edit so later edits use a fresh cursor.

#### Scenario: Acceptance

- **GIVEN** editable text hello world with all text selected
- **WHEN** it is cleared and then backspace or insert x is applied
- **THEN** backspace leaves the value empty and insert x leaves the value x

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the old selection after clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-084 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:288`, `crates/bevy_text/src/editing.rs:416`, `crates/bevy_text/src/editing.rs:422`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-085 Text edit change event per generation

When the editor generation differs from the stored editable text generation after edits are applied, the Hearth editable text shall trigger one text edit change event for that entity.

#### Scenario: Acceptance

- **GIVEN** an editable text entity with a queued move right edit
- **WHEN** the apply text edits system runs
- **THEN** one text edit change event targets that entity even though the value is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that triggers the event only on value changes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-085 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:338`, `crates/bevy_text/src/editing.rs:365`, `crates/bevy_text/src/editing.rs:375`, `crates/bevy_text/src/editing.rs:308`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-086 Insert filter and character limit

If an insert contains a character rejected by the filter, or would make the text exceed the character limit after removing the selection, then the Hearth editable text shall not change the text.

#### Scenario: Acceptance

- **GIVEN** editable text abc with a limit of 4 and a digits-rejecting filter
- **WHEN** insert 1, then insert de, then select c and insert de
- **THEN** the first two leave abc and the third gives abde

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the selection length in the limit check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-086 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:583`, `crates/bevy_text/src/text_edit.rs:589`, `crates/bevy_text/src/text_edit.rs:599`, `crates/bevy_text/src/editing.rs:314`, `crates/bevy_text/src/editing.rs:332`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-087 Destructive edit classification

The Hearth editable text shall classify cut, paste, insert, backspace, backspace word, delete, delete word, IME compose and IME commit edits as destructive and every other edit as non-destructive.

#### Scenario: Acceptance

- **GIVEN** the edits cut, copy, IME commit and scroll by
- **WHEN** is destructive is queried
- **THEN** the results are true, false, true and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that classifies copy as destructive
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-087 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:30`, `crates/bevy_text/src/text_edit.rs:226`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-088 IME compose preedit

When an IME compose edit with a non-empty value is applied, the Hearth editable text shall show the value as preedit text at the cursor, exclude it from the text value and report composing as true.

#### Scenario: Acceptance

- **GIVEN** editable text ab
- **WHEN** IME compose ka is applied
- **THEN** the value reads ab and is composing is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that includes the preedit text in the value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-088 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:21`, `crates/bevy_text/src/text_edit.rs:452`, `crates/bevy_text/src/editing.rs:299`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-089 Keyboard edits reveal the caret

When a text or keyboard edit is applied, the Hearth editable text shall reveal the caret in the viewport and leave the viewport unchanged for pointer edits.

#### Scenario: Acceptance

- **GIVEN** a 40 by 40 viewport over a long Fira Mono line scrolled right by 1000
- **WHEN** text start is applied
- **THEN** the horizontal offset reads 0; after text end then scroll by minus 1000 and plus 1000 the offset returns to the text end reveal offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the viewport in place after text start
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-089 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:276`, `crates/bevy_text/src/text_edit.rs:332`, `crates/bevy_text/src/text_edit.rs:442`, `crates/bevy_text/src/text_edit.rs:486`, `crates/bevy_text/src/text_edit.rs:707`, `crates/bevy_text/src/text_edit.rs:678`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-090 Caret reveal rectangle uses zero advance

The Hearth editable text shall extend the caret rectangle by the advance of the 0 glyph of the focused run font, or by 0.6 times the font size where no 0 glyph exists, and keep that extended caret inside the viewport after reveal.

#### Scenario: Acceptance

- **GIVEN** an empty right-aligned editor of width 100 with a 100 by 40 viewport
- **WHEN** text end is applied
- **THEN** the offset x is above 0 and the caret x is below the viewport right edge

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a zero-width caret for reveal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-090 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:501`, `crates/bevy_text/src/text_edit.rs:517`, `crates/bevy_text/src/text_edit.rs:524`, `crates/bevy_text/src/text_edit.rs:729`, `crates/bevy_text/src/text_edit.rs:758`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-091 IME commit and clear compose

When an IME commit edit is applied, the Hearth editable text shall clear the preedit and insert the committed value only for a value that passes the filter and keeps the text within the character limit.

#### Scenario: Acceptance

- **GIVEN** editable text ab composing ka with a limit of 4
- **WHEN** IME commit ka is applied, then IME commit xyz
- **THEN** the value reads abka after the first commit and stays abka after the second, and is composing is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inserts a commit that exceeds the limit
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-091 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:218`, `crates/bevy_text/src/text_edit.rs:453`, `crates/bevy_text/src/text_edit.rs:461`, `crates/bevy_text/src/text_edit.rs:463`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
