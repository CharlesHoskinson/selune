# Hearth editable text and text edits

## ADDED Requirements

### Requirement: HUI-081 Editable text defaults

The Hearth editable text shall default to cursor margins of 0.2 on both axes, cursor width 0.2, a blink period of 1 second, no character limit, 1 visible line, no visible width, newlines disallowed, no pending edits or pending paste, the Editable read write mode and a cursor style of slate 700 caret, sky 300 selection, sky 400 unfocused selection, no selected text color override and selection radius 0.

#### Scenario: Acceptance

- **GIVEN** a default editable text and cursor style
- **WHEN** their fields are read
- **THEN** they match the listed defaults, selected text color reads none and the read write mode reads Editable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults allow newlines to true
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-081 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:159`, `crates/bevy_text/src/editing.rs:100`, `crates/bevy_text/src/editing.rs:318`, `crates/bevy_text/src/cursor.rs:32`.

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

When pending edits are applied, the Hearth editable text shall first poll a parked paste read, then apply the queued edits in first in first out order, and on a paste whose clipboard read has not resolved, which occurs only on wasm32 targets, park that read and keep all later edits queued in order for the next application.

#### Scenario: Acceptance

- **GIVEN** a wasm32 target and editable text with edits insert a, paste whose clipboard read stays pending, insert b
- **WHEN** pending edits are applied twice with the read still pending
- **THEN** after each application the value reads a, the pending paste is set and pending edits hold exactly insert b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies insert b before the paste
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-083 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:220`, `crates/bevy_text/src/editing.rs:242`, `crates/bevy_text/src/editing.rs:257`, `crates/bevy_text/src/editing.rs:262`, `crates/bevy_clipboard/src/lib.rs:232`, `crates/bevy_clipboard/src/lib.rs:243`.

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

When the apply text edits system visits an editable text entity whose editor generation differs from its stored editable text generation, the Hearth editable text shall trigger one text edit change event for that entity, whether or not any edit was queued.

#### Scenario: Acceptance

- **GIVEN** an editable text entity with a queued move right edit, and a newly spawned default editable text entity with no queued edits whose stored generation is still the default
- **WHEN** the apply text edits system runs before the text input layout system stores the new generations
- **THEN** each entity gets exactly one text edit change event, although neither value changed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that triggers the event only on value changes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-085 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/editing.rs:338`, `crates/bevy_text/src/editing.rs:353`, `crates/bevy_text/src/editing.rs:365`, `crates/bevy_text/src/editing.rs:304`, `crates/bevy_ui/src/widget/text_input_layout.rs:357`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-086 Insert filter and character limit

If an insert or paste edit contains a character rejected by the filter, or would make the character count exceed the character limit after removing the selected characters, then the Hearth editable text shall leave the text unchanged.

#### Scenario: Acceptance

- **GIVEN** editable text abc with a limit of 4 and a digits-rejecting filter
- **WHEN** insert 1, then insert de, then select c and insert de
- **THEN** the first two leave abc and the third gives abde

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the selection length in the limit check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-086 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:583`, `crates/bevy_text/src/text_edit.rs:589`, `crates/bevy_text/src/text_edit.rs:599`, `crates/bevy_text/src/text_edit.rs:312`, `crates/bevy_text/src/text_edit.rs:620`, `crates/bevy_text/src/editing.rs:313`, `crates/bevy_text/src/editing.rs:358`.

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

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:187`, `crates/bevy_text/src/text_edit.rs:452`, `crates/bevy_text/src/editing.rs:299`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-089 Keyboard edits reveal the caret

When an edit is applied from the pending edit queue, the Hearth editable text shall reveal the caret after each cut, insert, delete, IME, keyboard movement and keyboard selection edit, even one that leaves the editor unchanged, and after a paste that changed the editor generation, but not after copy, pointer or scroll edits.

#### Scenario: Acceptance

- **GIVEN** a 40 by 40 viewport with zero margins over the 20 px Fira Mono line A long line of text that can be scrolled horizontally.
- **WHEN** scroll by plus 1000 x, then copy, then text start are applied
- **THEN** the offset x is above 0 after the scroll, unchanged after the copy and 0 after text start; after text end then scroll by minus 1000 x and plus 1000 x the offset returns to the text end reveal offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the viewport in place after text start
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-089 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:286`, `crates/bevy_text/src/text_edit.rs:300`, `crates/bevy_text/src/text_edit.rs:356`, `crates/bevy_text/src/text_edit.rs:442`, `crates/bevy_text/src/text_edit.rs:472`, `crates/bevy_text/src/editing.rs:268`, `crates/bevy_text/src/text_edit.rs:707`, `crates/bevy_text/src/text_edit.rs:678`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-090 Caret reveal rectangle uses zero advance

The Hearth editable text shall widen the caret rectangle used for reveal and scroll extent to the advance of the 0 glyph in the font of the cluster at the caret, to 0.6 times that run font size where the font has no 0 glyph, and to 0.6 times the editor scale times the editor font size style where the caret has no cluster.

#### Scenario: Acceptance

- **GIVEN** an empty right-aligned editor of width 100 with a 100 by 40 viewport
- **WHEN** text end is applied
- **THEN** the offset x is above 0 and the caret x is below the viewport right edge

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a zero-width caret for reveal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-090 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:501`, `crates/bevy_text/src/text_edit.rs:511`, `crates/bevy_text/src/text_edit.rs:524`, `crates/bevy_text/src/text_edit.rs:526`, `crates/bevy_text/src/text_edit.rs:494`, `crates/bevy_text/src/text_edit.rs:550`, `crates/bevy_text/src/text_edit.rs:757`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-091 IME commit and clear compose

When an IME commit edit is applied, the Hearth editable text shall clear the preedit and insert the committed value, replacing any selection, only for a value whose characters all pass the filter and whose character count added to the whole current count, selection included, stays within the character limit.

#### Scenario: Acceptance

- **GIVEN** editable text ab composing ka with a limit of 4
- **WHEN** IME commit ka, then IME commit xyz, then select ab and IME commit xy are applied
- **THEN** the value reads abka after the first commit and stays abka after the second and third, and is composing is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that subtracts the selection length in the IME commit limit check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-091 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text_edit.rs:202`, `crates/bevy_text/src/text_edit.rs:461`, `crates/bevy_text/src/text_edit.rs:463`, `crates/bevy_text/src/text_edit.rs:464`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
