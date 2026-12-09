# Hearth transform propagation (bevy_transform)

## ADDED Requirements

### Requirement: HFD-128 Hierarchy propagation

When transform propagation runs, the Hearth transform plugin shall set the global transform of every root entity to its local transform and of every child to its parent global transform composed with its local transform, including after a child is reparented, a parent is removed, or an entity index is reused.

#### Scenario: Acceptance

- **GIVEN** a root at (1, 0, 0) with a child at (0, 2, 0) and a grandchild at (0, 0, 3)
- **WHEN** the propagation systems run
- **THEN** the grandchild global translation is (1, 2, 3), and after removing the parent link of the child its global translation is (0, 2, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the grandchild global transform at its local transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-128 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/systems.rs:11`, `crates/bevy_transform/src/systems.rs:42`, `crates/bevy_transform/src/systems.rs:334`, `crates/bevy_transform/src/systems.rs:505`, `crates/bevy_transform/src/systems.rs:766`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-129 Hierarchy cycles are rejected

If transform propagation meets a hierarchy in which an entity is its own ancestor, then the Hearth transform plugin shall stop with an error that names the malformed hierarchy instead of looping forever.

#### Scenario: Acceptance

- **GIVEN** two entities that are each other parent
- **WHEN** the propagation systems run
- **THEN** propagation stops with the malformed hierarchy error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that loops without terminating
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-129 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/systems.rs:1100`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-130 Static subtree optimization

While static transform optimizations are enabled, which is the default, the Hearth transform plugin shall mark the tree changed on ancestors of every entity whose transform, parent or global transform changed and skip propagation into unmarked subtrees, with results equal to full propagation.

#### Scenario: Acceptance

- **GIVEN** a hierarchy with one changed leaf and many unchanged subtrees
- **WHEN** propagation runs with the optimization enabled and disabled
- **THEN** both runs give the same global transforms and the enabled run visits only the marked subtree

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips a subtree whose leaf changed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-130 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/systems.rs:89`, `crates/bevy_transform/src/systems.rs:100`, `crates/bevy_transform/src/systems.rs:111`, `crates/bevy_transform/src/components/transform.rs:705`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-131 Transform plugin schedule

The Hearth transform plugin shall run the propagation systems as one chained transform propagate set in PostStartup and PostUpdate, so that global transforms are current after startup and after every update.

#### Scenario: Acceptance

- **GIVEN** an app with the transform plugin and a system that moves an entity in Update
- **WHEN** one update runs
- **THEN** the global transform reflects the move at the end of the update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs propagation only in PostStartup
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-131 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/plugins.rs:13`, `crates/bevy_transform/src/plugins.rs:20`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-132 On demand global transform

The Hearth transform helper shall compose the transforms from the root down to compute the global transform of an entity on demand, and return the no such entity, missing transform or malformed hierarchy error for a missing entity, a missing transform or a missing ancestor.

#### Scenario: Acceptance

- **GIVEN** a root at (1, 0, 0) with a child at (0, 1, 0), before propagation
- **WHEN** compute_global_transform is called for the child
- **THEN** the result has translation (1, 1, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the local transform of the child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-132 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/helper.rs:21`, `crates/bevy_transform/src/helper.rs:28`, `crates/bevy_transform/src/helper.rs:69`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-133 Reparent keeping world placement

When an entity is given a new parent in place or has its parent removed in place, the Hearth transform commands shall change its local transform so that its global transform is unchanged.

#### Scenario: Acceptance

- **GIVEN** a child at world (5, 0, 0) and a new parent at world (2, 0, 0)
- **WHEN** set_parent_in_place is applied
- **THEN** the child local translation is (3, 0, 0) and its world translation stays (5, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the old local transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-133 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/commands.rs:9`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
