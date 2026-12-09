# Hearth tab navigation (bevy_input_focus)

## ADDED Requirements

### Requirement: HUI-256 Tab order sorted by group then index

The Hearth tab navigation shall order focusable entities by tab group order and then by tab index, skip negative tab indices and hidden entities, and wrap Next and Previous at the ends.

#### Scenario: Acceptance

- **GIVEN** group 0 with entities 1 and 2 at index 0 and 1, and group 1 with entities 3 and 4
- **WHEN** Next from 2, Previous from 3, First and Last with no focus
- **THEN** results are 3, 2, 1 and 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders entities by spawn order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-256 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:291`, `crates/bevy_input_focus/src/tab_navigation.rs:308`, `crates/bevy_input_focus/src/tab_navigation.rs:318`, `crates/bevy_input_focus/src/tab_navigation.rs:342`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-257 Tab navigation errors

If the world holds no tab group, then the Hearth tab navigation shall return the no-tab-groups error and leave focus unchanged.

#### Scenario: Acceptance

- **GIVEN** a world with no tab group
- **WHEN** navigate is called with Next
- **THEN** the result is the no-tab-groups error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the window as the next entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-257 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:196`, `crates/bevy_input_focus/src/tab_navigation.rs:303`, `crates/bevy_input_focus/src/tab_navigation.rs:251`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-258 Modal tab group confines navigation

While the focus lies inside a modal tab group, the Hearth tab navigation shall gather focusable entities only from that group.

#### Scenario: Acceptance

- **GIVEN** a modal group with entities M1 and M2 and a non-modal group with N1
- **WHEN** Next is requested from M2
- **THEN** the result is M1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus out of the modal group to N1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-258 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:274`, `crates/bevy_input_focus/src/tab_navigation.rs:287`, `crates/bevy_input_focus/src/tab_navigation.rs:94`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-259 Tab key moves focus and shows it

When Tab is pressed without repeat on input that bubbles to the primary window, the Hearth tab navigation plugin shall move focus to the next entity, or to the previous entity with Shift held, and set focus-visible to true.

#### Scenario: Acceptance

- **GIVEN** a primary window and one tab group holding two tab-indexed entities with the first focused
- **WHEN** Tab is pressed
- **THEN** the second entity is focused and focus-visible reads true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores Shift and always moves forward
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-259 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:427`, `crates/bevy_input_focus/src/tab_navigation.rs:442`, `crates/bevy_input_focus/src/tab_navigation.rs:453`.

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

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:303`.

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

While the focus lies outside every modal tab group, the Hearth tab navigation shall gather focusable entities only from non-modal tab groups and skip the subtrees of modal groups.

#### Scenario: Acceptance

- **GIVEN** a non-modal group with N1 and N2 and a modal group with M1, N2 focused
- **WHEN** Next is requested
- **THEN** the result is N1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus into the modal group
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-262 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:287`, `crates/bevy_input_focus/src/tab_navigation.rs:357`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
