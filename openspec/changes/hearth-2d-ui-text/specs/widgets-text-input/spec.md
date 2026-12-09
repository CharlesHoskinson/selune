# Hearth headless text input (bevy_ui_widgets)

## ADDED Requirements

### Requirement: HUI-312 Text editing shortcuts follow host layout

When a focused text input receives a key whose only held modifier is the command key and whose character matches A, C, X or V, the Hearth text input widget shall queue select-all, copy, cut or paste, matching an ASCII logical character case-insensitively and a non-ASCII character by physical key, with Super as the command key where the host is macOS (target_os macos on native targets, a navigator platform starting with Mac or iP or a Mac user agent on wasm32) and Control elsewhere.

#### Scenario: Acceptance

- **GIVEN** a key event with logical character a on physical key Q, and one with Cyrillic es on physical key C
- **WHEN** the shortcut matcher is checked
- **THEN** the first matches a and not q, the second matches c and not a, and Enter matches nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that matches the physical key on Latin layouts
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-312 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:46`, `crates/bevy_ui_widgets/src/text_input.rs:99`, `crates/bevy_ui_widgets/src/text_input.rs:156`, `crates/bevy_ui_widgets/src/text_input.rs:179`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-313 Text navigation and deletion keys

When a focused text input with no active IME composition receives an arrow, Home, End, Backspace or Delete key with a modifier combination its host layout maps, the Hearth text input widget shall queue the matching caret move, selection extension, word, line or text-boundary move, line scroll or deletion edit on key press and stop the key event from propagating.

#### Scenario: Acceptance

- **GIVEN** a focused editable text input on a non-mac host
- **WHEN** Control and ArrowLeft are pressed
- **THEN** one word-left edit without selection extension is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that queues a single-character move
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-313 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:136`, `crates/bevy_ui_widgets/src/text_input.rs:164`, `crates/bevy_ui_widgets/src/text_input.rs:199`, `crates/bevy_ui_widgets/src/text_input.rs:215`, `crates/bevy_ui_widgets/src/text_input.rs:263`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-314 Produced text is inserted

When a focused text input in Editable mode with no active IME composition receives a key press producing non-empty text from a character or unidentified key with no modifier or Shift only, or from an unmodified Space, the Hearth text input widget shall queue an insert of that text, and queue a newline insert for an unmodified Enter where newlines are allowed.

#### Scenario: Acceptance

- **GIVEN** a focused editable text input
- **WHEN** an unidentified native key with produced text e acute is pressed
- **THEN** an insert edit with that text is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops text from unidentified keys
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-314 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:165`, `crates/bevy_ui_widgets/src/text_input.rs:248`, `crates/bevy_ui_widgets/src/text_input.rs:249`, `crates/bevy_ui_widgets/src/text_input.rs:255`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-315 Read only input refuses edits

If a text input is not in the Editable read-write mode, then the Hearth text input widget shall queue no destructive keyboard edit in ReadOnly mode and no keyboard edit of any kind in Static mode.

Deviation from Bevy v0.20.1: Bevy lets a Static text input without InteractionDisabled queue non-destructive keyboard edits such as caret moves, select-all and copy, although the Static doc says all interactions including cursor movement and selection are disallowed; Hearth queues no keyboard edit in Static mode as the doc states, citing `crates/bevy_ui_widgets/src/text_input.rs:166`, `crates/bevy_text/src/editing.rs:325` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a ReadOnly text input and a Static text input, both with content and not disabled
- **WHEN** Backspace, ArrowLeft and the command-C shortcut are pressed on each
- **THEN** the ReadOnly input queues a left move and one copy edit and nothing for Backspace, and the Static input queues no edit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that queues the left move and copy edits for the Static input, as Bevy v0.20.1 does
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

When a primary press lands inside the content box of a non-static text input with no active IME composition, the Hearth text input widget shall stop propagation and queue move-to-point for one click or shift-click extension with Shift held, select-word-at-point for two clicks and select-all for any other click count.

#### Scenario: Acceptance

- **GIVEN** an editable text input
- **WHEN** a primary press with click count 2 lands on a word
- **THEN** one select-word-at-point edit is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that selects all text on a double click
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-317 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:285`, `crates/bevy_ui_widgets/src/text_input.rs:299`, `crates/bevy_ui_widgets/src/text_input.rs:303`, `crates/bevy_ui_widgets/src/text_input.rs:305`, `crates/bevy_ui_widgets/src/text_input.rs:320`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-318 Autoscroll speed ramps and caps

The Hearth text input widget shall compute autoscroll displacement as the overflow sign times view size times a speed that ramps linearly from 0.75 to 2.0 as overflow grows to half the view size, times the frame delta, and return zero for a zero overflow or a zero view size.

#### Scenario: Acceptance

- **GIVEN** a view size of 100 and a frame delta of 1 second
- **WHEN** overflows 0, 25, minus 25, 50 and minus 100 are evaluated
- **THEN** displacements are 0, 137.5, minus 137.5, 200 and minus 200

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a constant speed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-318 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:76`, `crates/bevy_ui_widgets/src/text_input.rs:77`, `crates/bevy_ui_widgets/src/text_input.rs:80`, `crates/bevy_ui_widgets/src/text_input.rs:490`, `crates/bevy_ui_widgets/src/text_input.rs:493`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-319 Drag autoscroll lifecycle

While a primary-button drag that started on the focused text input has its pointer outside the content box and no IME composition is active or queued, the Hearth text input widget shall each frame queue a scroll-by edit, using real time and clamped so the viewport offset stays within the scrollable layout, followed by an extend-selection edit, and queue neither edit for a zero clamped scroll.

#### Scenario: Acceptance

- **GIVEN** a focused 100 by 100 text input over 300 wide text with the drag at x 100 beyond the right edge
- **WHEN** one frame at 1/60 second runs and then the pointer re-enters
- **THEN** a positive scroll-by edit is queued and then no further edit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps scrolling after the pointer re-enters
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-319 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:401`, `crates/bevy_ui_widgets/src/text_input.rs:404`, `crates/bevy_ui_widgets/src/text_input.rs:419`, `crates/bevy_ui_widgets/src/text_input.rs:442`, `crates/bevy_ui_widgets/src/text_input.rs:471`, `crates/bevy_ui_widgets/src/text_input.rs:477`, `crates/bevy_ui_widgets/src/text_input.rs:481`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-320 IME composition reaches focused input

When IME preedit, commit, enable or disable messages arrive, the Hearth text input widget shall queue set-compose, commit or clear-compose edits on the focused text input only if it is in Editable mode and not interaction-disabled, set the window IME-enabled flag to true exactly for a focused text input in Editable mode, and after layout place the window IME position at the bottom-left of the IME cursor area in window coordinates.

#### Scenario: Acceptance

- **GIVEN** a focused editable text input
- **WHEN** a preedit message with value ka arrives
- **THEN** one set-compose edit with ka is queued and window IME is enabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves window IME disabled for a focused text input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-320 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/text_input.rs:533`, `crates/bevy_ui_widgets/src/text_input.rs:541`, `crates/bevy_ui_widgets/src/text_input.rs:552`, `crates/bevy_ui_widgets/src/text_input.rs:643`, `crates/bevy_ui_widgets/src/text_input.rs:649`, `crates/bevy_ui_widgets/src/text_input.rs:610`, `crates/bevy_ui_widgets/src/text_input.rs:612`.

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
