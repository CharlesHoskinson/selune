# Hearth headless text input (bevy_ui_widgets)

## ADDED Requirements

### Requirement: HUI-312 Text editing shortcuts follow host layout

When a focused text input receives a command-modified A, C, X or V key, the Hearth text input widget shall queue select-all, copy, cut or paste, using Super as the command key on macOS hosts and Control elsewhere, matching the logical character for ASCII keys and the physical key for other characters.

#### Scenario: Acceptance

- **GIVEN** a key event with logical character a on physical key Q, and one with Cyrillic es on physical key C
- **WHEN** the shortcut matcher is checked
- **THEN** the first matches a and not q, the second matches c and not a, and Enter matches nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that matches the physical key on Latin layouts
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-312 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:99`, `crates/bevy_ui_widgets/src/text_input.rs:156`, `crates/bevy_ui_widgets/src/text_input.rs:179`, `crates/bevy_ui_widgets/src/text_input.rs:46`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-313 Text navigation and deletion keys

When a focused text input receives arrow, Home, End, Backspace or Delete keys with or without Shift and word modifiers, the Hearth text input widget shall queue the matching caret move, selection extension, word move or deletion edit and stop propagation.

#### Scenario: Acceptance

- **GIVEN** a focused editable text input on a non-mac host
- **WHEN** Control and ArrowLeft are pressed
- **THEN** one word-left edit without selection extension is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that queues a single-character move
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-313 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:199`, `crates/bevy_ui_widgets/src/text_input.rs:215`, `crates/bevy_ui_widgets/src/text_input.rs:235`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-314 Produced text is inserted

When a focused editable text input receives a character, Space or unidentified key with non-empty produced text, the Hearth text input widget shall queue an insert of that text, and queue a newline insert for Enter where newlines are allowed.

#### Scenario: Acceptance

- **GIVEN** a focused editable text input
- **WHEN** an unidentified native key with produced text e acute is pressed
- **THEN** an insert edit with that text is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops text from unidentified keys
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-314 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:249`, `crates/bevy_ui_widgets/src/text_input.rs:256`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-315 Read only input refuses edits

If a text input is not in the Editable read-write mode, then the Hearth text input widget shall not queue destructive keyboard edits.

#### Scenario: Acceptance

- **GIVEN** a read-only text input with content
- **WHEN** Backspace and then the command-C shortcut are pressed
- **THEN** no edit is queued for Backspace and one copy edit is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that deletes text in a read-only input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-315 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:165`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-316 Escape blurs the text input

When a focused text input receives Escape without modifiers, the Hearth text input widget shall queue a collapse-selection edit, clear input focus and let the key event propagate to the window.

#### Scenario: Acceptance

- **GIVEN** a focused text input and a window observer for keyboard input
- **WHEN** Escape is pressed
- **THEN** focus reads none and the window observer saw the Escape event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that consumes the Escape event
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-316 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:237`, `crates/bevy_ui_widgets/src/text_input.rs:240`, `crates/bevy_ui_widgets/src/text_input.rs:246`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-317 Pointer press positions the caret

When a primary press lands inside the content box of a non-static text input, the Hearth text input widget shall queue move-to-point for one click or shift-click extension, select-word for two clicks and select-all for three or more clicks.

#### Scenario: Acceptance

- **GIVEN** an editable text input
- **WHEN** a primary press with click count 2 lands on a word
- **THEN** one select-word-at-point edit is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that selects all text on a double click
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-317 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:299`, `crates/bevy_ui_widgets/src/text_input.rs:320`, `crates/bevy_ui_widgets/src/text_input.rs:330`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-318 Autoscroll speed ramps and caps

The Hearth text input widget shall compute autoscroll displacement as the overflow sign times view size times a speed that ramps from 0.75 to 2.0 over half the view size of overflow, times the frame delta, and zero for no overflow.

#### Scenario: Acceptance

- **GIVEN** a view size of 100 and a frame delta of 1 second
- **WHEN** overflows 0, 25, minus 25, 50 and minus 100 are evaluated
- **THEN** displacements are 0, 137.5, minus 137.5, 200 and minus 200

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a constant speed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-318 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:76`, `crates/bevy_ui_widgets/src/text_input.rs:77`, `crates/bevy_ui_widgets/src/text_input.rs:80`, `crates/bevy_ui_widgets/src/text_input.rs:489`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-319 Drag autoscroll lifecycle

While a primary drag that started on the focused text input lies outside its content box, the Hearth text input widget shall queue a scroll-by edit clamped to the scrollable layout and an extend-selection edit each frame, and queue nothing after release, cancellation, focus loss, re-entry or an active IME composition.

#### Scenario: Acceptance

- **GIVEN** a focused 100 by 100 text input over 300 wide text with the drag at x 100 beyond the right edge
- **WHEN** one frame at 1/60 second runs and then the pointer re-enters
- **THEN** a positive scroll-by edit is queued and then no further edit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps scrolling after the pointer re-enters
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-319 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:387`, `crates/bevy_ui_widgets/src/text_input.rs:419`, `crates/bevy_ui_widgets/src/text_input.rs:441`, `crates/bevy_ui_widgets/src/text_input.rs:481`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-320 IME composition reaches focused input

When IME preedit, commit, enable or disable messages arrive, the Hearth text input widget shall queue set-compose, commit or clear-compose edits on the focused editable enabled text input, set the window IME-enabled flag to true exactly for a focused editable text input, and place the IME cursor area in window coordinates after layout.

#### Scenario: Acceptance

- **GIVEN** a focused editable text input
- **WHEN** a preedit message with value ka arrives
- **THEN** one set-compose edit with ka is queued and window IME is enabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves window IME disabled for a focused text input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-320 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:506`, `crates/bevy_ui_widgets/src/text_input.rs:541`, `crates/bevy_ui_widgets/src/text_input.rs:649`, `crates/bevy_ui_widgets/src/text_input.rs:612`, `crates/bevy_ui_widgets/src/text_input.rs:739`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-321 Select all on focus by cause

When a text input with the select-all-on-focus marker gains focus, the Hearth text input widget shall queue select-all at once for Navigated or Auto causes and, for the Pressed cause, queue select-all-if-collapsed at the next primary pointer release.

#### Scenario: Acceptance

- **GIVEN** a text input with the marker
- **WHEN** it gains focus by Tab navigation
- **THEN** one select-all edit is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that waits for a pointer release after Tab navigation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-321 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:700`, `crates/bevy_ui_widgets/src/text_input.rs:706`, `crates/bevy_ui_widgets/src/text_input.rs:731`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-322 Focus loss collapses selection

When a text input loses focus, the Hearth text input widget shall queue a clear-compose edit and a collapse-selection edit on it.

#### Scenario: Acceptance

- **GIVEN** a focused text input with a selection
- **WHEN** focus moves elsewhere and one update runs
- **THEN** clear-compose and collapse-selection edits are queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the selection after blur
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-322 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:667`, `crates/bevy_ui_widgets/src/text_input.rs:673`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
