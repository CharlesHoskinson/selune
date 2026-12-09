# Hearth accessibility resources and nodes (bevy_a11y)

## ADDED Requirements

### Requirement: HUI-440 Accessibility requested defaults to off

When the accessibility plugin is added, the Hearth accessibility plugin shall initialise the accessibility-requested flag to false.

#### Scenario: Acceptance

- **GIVEN** an app with the accessibility plugin
- **WHEN** the app runs one update
- **THEN** the accessibility-requested flag reads false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that initialises the flag to true
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-440 fails

Source: Bevy v0.20.1 `crates/bevy_a11y/src/lib.rs:107`, `crates/bevy_a11y/src/lib.rs:279`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-441 Accessibility requested flag is shared

When the accessibility-requested flag is set to a value, the Hearth accessibility plugin shall return that value from every later read of the flag, including reads through clones of the resource.

#### Scenario: Acceptance

- **GIVEN** an accessibility-requested resource and a clone of it
- **WHEN** the original is set to true
- **THEN** a read through the clone returns true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies the flag on clone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-441 fails

Source: Bevy v0.20.1 `crates/bevy_a11y/src/lib.rs:121`, `crates/bevy_a11y/src/lib.rs:133`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-442 Managed accessibility updates default to on

When the accessibility plugin is added, the Hearth accessibility plugin shall initialise the manage-accessibility-updates setting to true and return the last value set on later reads.

#### Scenario: Acceptance

- **GIVEN** an app with the accessibility plugin
- **WHEN** the setting is read, then set to false and read again
- **THEN** the reads return true and then false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that initialises the setting to false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-442 fails

Source: Bevy v0.20.1 `crates/bevy_a11y/src/lib.rs:165`, `crates/bevy_a11y/src/lib.rs:173`, `crates/bevy_a11y/src/lib.rs:178`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-443 Accessibility node tree parenting

When an entity with an accessibility node has a parent that also has an accessibility node, the Hearth accessibility plugin shall place the entity node as a child of the parent node, and otherwise as a child of the primary window node.

#### Scenario: Acceptance

- **GIVEN** entity P with an accessibility node, child E with an accessibility node, and entity F with an accessibility node whose parent has none
- **WHEN** the accessibility update set runs
- **THEN** E is a child of P in the accessibility tree and F is a child of the primary window node

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places every node under the primary window
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-443 fails

Source: Bevy v0.20.1 `crates/bevy_a11y/src/lib.rs:196`, `crates/bevy_a11y/src/lib.rs:209`, `crates/bevy_a11y/src/lib.rs:227`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-444 Action requests are delivered as messages

When the host reports an assistive technology action request, the Hearth accessibility plugin shall deliver it as one action-request message that carries the unchanged action request.

#### Scenario: Acceptance

- **GIVEN** a system that reads action-request messages
- **WHEN** the host reports one focus action request for node 7
- **THEN** the system reads exactly one message whose action is focus and whose target is node 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops action requests
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-444 fails

Source: Bevy v0.20.1 `crates/bevy_a11y/src/lib.rs:86`, `crates/bevy_a11y/src/lib.rs:91`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
