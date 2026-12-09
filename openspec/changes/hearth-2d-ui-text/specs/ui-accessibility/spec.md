# Hearth UI accessibility node sync

## ADDED Requirements

### Requirement: HUI-206 Widget accessibility roles and labels

When a button, image node or label component changes, the Hearth UI accessibility shall set the accessibility role to button, image for an image node that is not a button, or label, set the label of buttons and images to the space-joined text spans of the last UI child that has text and clear it for a button or image with no text child, and set the value of labels to their own space-joined text spans.

#### Scenario: Acceptance

- **GIVEN** a button entity with two text children reading A and B
- **WHEN** the accessibility systems run
- **THEN** the button accessibility node has role button and label B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that joins the text of every child into the label
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-206 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/accessibility.rs:98`, `crates/bevy_ui/src/accessibility.rs:129`, `crates/bevy_ui/src/accessibility.rs:159`, `crates/bevy_ui/src/accessibility.rs:33`, `crates/bevy_ui/src/accessibility.rs:195`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-207 Accessible label component

When an accessible label component is inserted or removed, the Hearth UI accessibility shall set the label of the entity accessibility node to the component text on insertion and clear that label on removal.

#### Scenario: Acceptance

- **GIVEN** an entity with an accessible label reading Save
- **WHEN** the label component is removed
- **THEN** the accessibility node label reads Save and then has no label

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the label after removal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-207 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/accessibility.rs:213`, `crates/bevy_ui/src/accessibility.rs:217`, `crates/bevy_ui/src/accessibility.rs:222`, `crates/bevy_ui/src/accessibility.rs:231`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-208 Accessibility bounds and transforms

When the computed node or global transform of an accessible UI node or the global transform of its accessible parent changes, the Hearth UI accessibility shall set its bounds to a rectangle centred on the origin with the node size, and set its transform to its global transform relative to an accessible direct parent, or to its global transform for a node without one, clearing it for an identity or non-finite transform.

#### Scenario: Acceptance

- **GIVEN** an accessible node without a parent, of size 100 by 40 with an identity UI global transform
- **WHEN** the accessibility systems run
- **THEN** the bounds are minus 50, minus 20 to 50, 20 and no transform is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports bounds from the top left corner
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-208 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/accessibility.rs:53`, `crates/bevy_ui/src/accessibility.rs:63`, `crates/bevy_ui/src/accessibility.rs:73`, `crates/bevy_ui/src/accessibility.rs:81`, `crates/bevy_ui/src/accessibility.rs:86`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
