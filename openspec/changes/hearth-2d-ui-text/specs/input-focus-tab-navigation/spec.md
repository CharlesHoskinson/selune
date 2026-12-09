# Hearth tab navigation (bevy_input_focus)

## ADDED Requirements

### Requirement: HUI-256 Tab order sorted by group then index

The Hearth tab navigation shall collect visible entities with a tab index of 0 or more, skipping entities whose inherited visibility is false together with their subtrees and not descending into nested tab groups below a tab-indexed or plain child, sort them stably by tab group order and then by tab index, and return the next or previous entry with wrap-around, the first entry for First or for Next without a listed focus, and the last entry for Last or for Previous without a listed focus.

Known Bevy quirk, copied (council rule Q5-rule): a non-modal tab group that is a direct child of another non-modal tab group is gathered twice, once through its parent group and once as its own group, so its entities appear twice in the order, `crates/bevy_input_focus/src/tab_navigation.rs:357`.

#### Scenario: Acceptance

- **GIVEN** non-modal group order 0 with entities 1 and 2 at tab index 0 and 1, and non-modal group order 1 with entities 3 and 4 at tab index 0 and 1
- **WHEN** Next from 2, Previous from 3, First with no focus and Last with no focus are requested
- **THEN** results are 3, 2, 1 and 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders entities by spawn order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-256 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:291`, `crates/bevy_input_focus/src/tab_navigation.rs:308`, `crates/bevy_input_focus/src/tab_navigation.rs:318`, `crates/bevy_input_focus/src/tab_navigation.rs:342`, `crates/bevy_input_focus/src/tab_navigation.rs:351`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-257 Tab navigation errors

If no entity holds both a tab group and children, then the Hearth tab navigation shall return the no-tab-groups error from navigate and initialize, with the Tab key observer only logging a warning and leaving focus and focus-visible unchanged.

#### Scenario: Acceptance

- **GIVEN** a world whose only tab group entity has no children
- **WHEN** navigate is called with Next
- **THEN** the result is the no-tab-groups error and input focus is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the window as the next entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-257 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:163`, `crates/bevy_input_focus/src/tab_navigation.rs:196`, `crates/bevy_input_focus/src/tab_navigation.rs:227`, `crates/bevy_input_focus/src/tab_navigation.rs:455`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-258 Modal tab group confines navigation

While the nearest tab group ancestor of the focused entity is modal, the Hearth tab navigation shall gather focusable entities only from the children of that modal group, all with group index 0.

#### Scenario: Acceptance

- **GIVEN** a modal group with M1 at tab index 0 and M2 at tab index 1, and a non-modal group with N1 at tab index 0
- **WHEN** Next is requested with M2 focused
- **THEN** the result is M1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus out of the modal group to N1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-258 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:202`, `crates/bevy_input_focus/src/tab_navigation.rs:274`, `crates/bevy_input_focus/src/tab_navigation.rs:276`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-259 Tab key moves focus and shows it

When a Tab key press that is not a repeat reaches an observer attached at Startup to a primary window, the Hearth tab navigation plugin shall navigate Previous with ShiftLeft or ShiftRight held and Next otherwise, and on success stop propagation, focus the result with cause Navigated and set focus-visible to true.

#### Scenario: Acceptance

- **GIVEN** a primary window and one tab group holding two tab-indexed entities with the first focused
- **WHEN** Tab is pressed
- **THEN** the second entity is focused and focus-visible reads true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores Shift and always moves forward
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-259 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:415`, `crates/bevy_input_focus/src/tab_navigation.rs:436`, `crates/bevy_input_focus/src/tab_navigation.rs:442`, `crates/bevy_input_focus/src/tab_navigation.rs:450`.

Bridge ops: `canvas_add_key_listener`.

### Requirement: HUI-260 Tab group without focusable entities

If the gathered tab groups hold no focusable entity, then the Hearth tab navigation shall return the no-focusable-entities error.

#### Scenario: Acceptance

- **GIVEN** one tab group whose only child has tab index minus 1
- **WHEN** navigate is called with Next
- **THEN** the result is the no-focusable-entities error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the child with the negative index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-260 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:303`, `crates/bevy_input_focus/src/tab_navigation.rs:344`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-261 Focus outside tab groups still moves

If the current focus has no tab group ancestor and Tab is pressed with a next entity available, then the Hearth tab navigation plugin shall focus that next entity and set focus-visible to true despite the no-tab-group-for-current-focus error.

#### Scenario: Acceptance

- **GIVEN** the primary window focused and one tab group with entity A at index 0
- **WHEN** Tab is pressed
- **THEN** A is focused and focus-visible reads true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves focus on the window after the error
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-261 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:248`, `crates/bevy_input_focus/src/tab_navigation.rs:458`.

Bridge ops: `canvas_add_key_listener`.

### Requirement: HUI-262 Non modal navigation skips modal groups

While the focused entity has no modal tab group as its nearest tab group ancestor, the Hearth tab navigation shall gather focusable entities from every non-modal tab group in ascending order and skip modal groups and their subtrees.

#### Scenario: Acceptance

- **GIVEN** a non-modal group with N1 at tab index 0 and N2 at tab index 1 and a modal group with M1 at tab index 0, N2 focused
- **WHEN** Next is requested
- **THEN** the result is N1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus into the modal group
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-262 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:287`, `crates/bevy_input_focus/src/tab_navigation.rs:291`, `crates/bevy_input_focus/src/tab_navigation.rs:357`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
