# Hearth input focus resource, focus events, dispatch and acquisition (bevy_input_focus)

## ADDED Requirements

### Requirement: HUI-244 Input focus set get and clear

The Hearth input focus resource shall return from get the entity passed to the last set call, and none after clear or on a default resource.

#### Scenario: Acceptance

- **GIVEN** a default input focus resource and entity A
- **WHEN** set A with cause Navigated, read get, then clear and read get
- **THEN** get returns A and then none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the previous entity in place after clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-244 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/lib.rs:145`, `crates/bevy_input_focus/src/lib.rs:151`, `crates/bevy_input_focus/src/lib.rs:156`, `crates/bevy_input_focus/src/lib.rs:131`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-245 Focus change events follow recorded order

When the focus-change-events set runs in PostUpdate, the Hearth input focus plugin shall emit, for each recorded focus change whose entity differs from the previous focus, one focus-lost event for the previous entity followed by one focus-gained event for the new entity, and then drain the recorded changes.

#### Scenario: Acceptance

- **GIVEN** entities A, B and C with no focus
- **WHEN** set A, set B, clear and set C in one frame, then run one update
- **THEN** the log reads gained A, lost A, gained B, lost B, gained C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that coalesces changes in one frame into a single gained event
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-245 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/gained_and_lost.rs:64`, `crates/bevy_input_focus/src/gained_and_lost.rs:83`, `crates/bevy_input_focus/src/gained_and_lost.rs:88`, `crates/bevy_input_focus/src/gained_and_lost.rs:106`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-246 Redundant focus changes emit nothing

If a recorded focus change names the entity that already holds focus or clears an already empty focus, then the Hearth input focus plugin shall not emit a focus-gained or focus-lost event for that change.

#### Scenario: Acceptance

- **GIVEN** entity E focused and the event log emptied
- **WHEN** clear is called twice in one frame and one update runs
- **THEN** the log holds exactly one lost E event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a second lost event for the double clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-246 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/gained_and_lost.rs:83`, `crates/bevy_input_focus/src/gained_and_lost.rs:97`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-247 Focus events bubble to ancestors

When a focus-gained or focus-lost event is emitted for an entity, the Hearth input focus plugin shall propagate the event to every ancestor of that entity.

#### Scenario: Acceptance

- **GIVEN** parent P with child C and no focus
- **WHEN** C is focused, one update runs, then focus is cleared and one update runs
- **THEN** both C and P receive gained and then lost events

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that delivers focus events only to the focused entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-247 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/gained_and_lost.rs:33`, `crates/bevy_input_focus/src/gained_and_lost.rs:50`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-248 Focus cause and autofocus

When the autofocus component is added to an entity while the input focus resource exists, the Hearth input focus plugin shall set input focus to that entity with cause Auto.

#### Scenario: Acceptance

- **GIVEN** an app with a primary window and a startup system that spawns an autofocus entity
- **WHEN** one update runs
- **THEN** input focus holds the autofocus entity and not the primary window

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the initial-focus system override the autofocus entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-248 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/autofocus.rs:23`, `crates/bevy_input_focus/src/autofocus.rs:26`, `crates/bevy_input_focus/src/gained_and_lost.rs:16`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-249 Initial focus goes to primary window

When PostStartup runs with no focused entity and exactly one primary window, the Hearth input focus plugin shall set input focus to the primary window with cause Navigated.

#### Scenario: Acceptance

- **GIVEN** an app with the input focus plugin and one primary window
- **WHEN** the first update runs
- **THEN** input focus holds the window entity, and holds none in an app without a primary window

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves focus empty when a primary window exists
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-249 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/lib.rs:380`, `crates/bevy_input_focus/src/lib.rs:324`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-250 Focused input dispatch and bubbling

When a keyboard, gamepad button or mouse wheel message whose Cargo feature is enabled arrives in PreUpdate while exactly one primary window exists, the Hearth input dispatch plugin shall trigger a focused-input event on the focused entity, or on the primary window for an empty focus, that bubbles through parents and then to the window.

#### Scenario: Acceptance

- **GIVEN** entity B with child C, both gathering key text, and C focused
- **WHEN** four key A messages are written and one update runs
- **THEN** B and C each gathered AAAA and an unfocused sibling gathered nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that delivers focused input only to the window
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-250 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/lib.rs:394`, `crates/bevy_input_focus/src/lib.rs:401`, `crates/bevy_input_focus/src/lib.rs:243`, `crates/bevy_input_focus/src/lib.rs:347`.

Bridge ops: `canvas_add_key_listener`.

### Requirement: HUI-251 Dispatch clears focus of despawned entity

If the focused entity no longer exists when focused input is dispatched, then the Hearth input dispatch plugin shall clear input focus and deliver the input to the primary window.

#### Scenario: Acceptance

- **GIVEN** entity E focused with from_entity and then despawned
- **WHEN** one key message is written and one update runs
- **THEN** input focus reads none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the despawned entity as focus
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-251 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/lib.rs:413`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-252 Focus predicates honour visibility flag

The Hearth focus query helpers shall report is-focused for the focused entity only, is-focus-within for the focused entity and its ancestors, the visible variants as those results combined with the focus-visible flag that defaults to false, and false for all four for a missing focus resource.

#### Scenario: Acceptance

- **GIVEN** parent B with focused child C and focus-visible set to true
- **WHEN** the four predicates are evaluated for B and C
- **THEN** B is focus-within and focus-within-visible but not focused, and C is true for all four

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports visible focus while the visibility flag is false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-252 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/lib.rs:476`, `crates/bevy_input_focus/src/lib.rs:483`, `crates/bevy_input_focus/src/lib.rs:493`, `crates/bevy_input_focus/src/lib.rs:182`, `crates/bevy_input_focus/src/lib.rs:509`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-253 Acquire focus at window clears focus

When an acquire-focus request bubbles up to a window entity, the Hearth input focus plugin shall stop the request and clear input focus.

#### Scenario: Acceptance

- **GIVEN** a previously focused entity and a non-focusable child of the window
- **WHEN** an acquire-focus request is triggered on the child and one update runs
- **THEN** input focus reads none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the previous focus in place
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-253 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/lib.rs:299`, `crates/bevy_input_focus/src/lib.rs:261`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-254 Acquire focus selects tab index target

When an acquire-focus request reaches an entity with a tab index that is not a window, the Hearth tab navigation observer shall stop the request and set input focus to that entity with cause Navigated, leaving an entity that already holds focus unchanged.

#### Scenario: Acceptance

- **GIVEN** parent P with tab index 0 under the window and child C without one
- **WHEN** an acquire-focus request is triggered on C and one update runs
- **THEN** input focus holds P

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that focuses the child that has no tab index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-254 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/tab_navigation.rs:389`, `crates/bevy_input_focus/src/tab_navigation.rs:399`, `crates/bevy_input_focus/src/tab_navigation.rs:411`, `crates/bevy_input_focus/src/pointer_focus.rs:98`.

Bridge ops: `canvas_add_pointer_listener`.

### Requirement: HUI-255 Pointer press acquires focus

Where the bevy_picking feature is enabled, the Hearth pointer focus plugin shall respond to a pointer press at its original target by setting focus-visible to false and triggering one acquire-focus request on that entity with the primary window, sending no request for zero or several primary windows.

#### Scenario: Acceptance

- **GIVEN** focus-visible true and a tab-indexed entity E under the window
- **WHEN** E is pressed
- **THEN** focus-visible reads false and E is focused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that triggers acquire-focus on every ancestor of the pressed entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-255 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/pointer_focus.rs:39`, `crates/bevy_input_focus/src/pointer_focus.rs:41`, `crates/bevy_input_focus/src/pointer_focus.rs:45`, `crates/bevy_input_focus/src/lib.rs:32`.

Bridge ops: `canvas_add_pointer_listener`.
