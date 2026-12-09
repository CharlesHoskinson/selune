# Hearth UI interaction state markers and their accessibility effects

## ADDED Requirements

### Requirement: HUI-157 Disabled state reaches accessibility node

When InteractionDisabled is added to or removed from an entity with an accessibility node, the Hearth UI interaction states shall set or clear the disabled flag on that node.

#### Scenario: Acceptance

- **GIVEN** an entity with an accessibility node
- **WHEN** InteractionDisabled is inserted and then removed
- **THEN** the node is disabled and then not disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the disabled flag unset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-157 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/interaction_states.rs:31`, `crates/bevy_ui/src/interaction_states.rs:33`, `crates/bevy_ui/src/interaction_states.rs:40`, `crates/bevy_ui/src/lib.rs:226`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-158 Pressed marker has no accessibility effect

When Pressed is added to an entity with an accessibility node, the Hearth UI interaction states shall leave that node unchanged.

#### Scenario: Acceptance

- **GIVEN** an entity with an accessibility node
- **WHEN** Pressed is inserted
- **THEN** the node properties are the same as before

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the toggled state on press
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-158 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/interaction_states.rs:54`, `crates/bevy_ui/src/lib.rs:226`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-159 Checked state reaches accessibility node

When Checkable or Checked is added to or removed from an entity with an accessibility node, the Hearth UI interaction states shall set toggled to the presence of Checked on adding Checkable, to true or false on adding or removing Checked, and clear it on removing Checkable.

#### Scenario: Acceptance

- **GIVEN** an entity with an accessibility node and Checked
- **WHEN** Checkable is added, Checked is removed and Checkable is removed
- **THEN** toggled is true, then false, then absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps toggled true after Checked is removed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-159 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/interaction_states.rs:59`, `crates/bevy_ui/src/interaction_states.rs:64`, `crates/bevy_ui/src/interaction_states.rs:66`, `crates/bevy_ui/src/interaction_states.rs:77`, `crates/bevy_ui/src/interaction_states.rs:85`, `crates/bevy_ui/src/interaction_states.rs:92`, `crates/bevy_ui/src/lib.rs:228`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-160 Selected state reaches accessibility node

When Selectable or Selected is added to or removed from an entity with an accessibility node, the Hearth UI interaction states shall set selected to the presence of Selected on adding Selectable, to true or false on adding or removing Selected, and clear it on removing Selectable.

#### Scenario: Acceptance

- **GIVEN** an entity with an accessibility node and no Selected
- **WHEN** Selectable is added, Selected is added and Selectable is removed
- **THEN** selected is false, then true, then absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets selected true for every Selectable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-160 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/interaction_states.rs:102`, `crates/bevy_ui/src/interaction_states.rs:106`, `crates/bevy_ui/src/interaction_states.rs:108`, `crates/bevy_ui/src/interaction_states.rs:116`, `crates/bevy_ui/src/interaction_states.rs:124`, `crates/bevy_ui/src/interaction_states.rs:131`, `crates/bevy_ui/src/lib.rs:232`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
