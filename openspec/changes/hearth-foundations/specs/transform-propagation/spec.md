# Hearth transform propagation (bevy_transform)

## ADDED Requirements

### Requirement: HFD-128 Hierarchy propagation

When transform propagation runs, the Hearth transform plugin shall set the global transform of each changed or orphaned parentless childless entity and each root with children to its local transform, and of each descendant to its parent global transform composed with its local transform, the multi_threaded build (in Bevy default_platform features) recomputing every root and descendant not skipped by the static subtree optimization and the serial build recomputing only a root whose transform changed, global transform was added or parent link was removed and the descendants below a changed transform, parent link or added global transform, including after parent removal and index reuse, and let a filtered system copy on demand helper results into global transforms, skipping failures.

#### Scenario: Acceptance

- **GIVEN** a root at (1, 0, 0) with a child at (0, 2, 0) and a grandchild at (0, 0, 3)
- **WHEN** the propagation systems run
- **THEN** the grandchild global translation is (1, 2, 3), and after removing the parent link of the child its global translation is (0, 2, 0)

#### Scenario: Reattach in one frame

- **GIVEN** a parent and a child both at local translation (1, 1, 1) after one propagation, the child at global (2, 2, 2)
- **WHEN** the child parent link is removed and the child is added back to the same parent before the next propagation
- **THEN** the global transforms of parent and child are unchanged

#### Scenario: Entity index reuse

- **GIVEN** 256 roots at (10 + i, 0, 0) each with 8 children at (0, 1 + slot, 0) after one propagation
- **WHEN** every child is despawned and replacements are spawned reusing the freed indices before the next propagation
- **THEN** every child global transform equals its root local transform composed with its own local transform

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the grandchild global transform at its local transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-128 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/systems.rs:11`, `crates/bevy_transform/src/systems.rs:42`, `crates/bevy_transform/src/systems.rs:334`, `crates/bevy_transform/src/systems.rs:406`, `crates/bevy_transform/src/systems.rs:505`, `crates/bevy_transform/src/systems.rs:678`, `crates/bevy_transform/src/systems.rs:766`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-129 Hierarchy cycles are rejected

If transform propagation visits a child whose parent link names a different entity than the parent whose children list holds it, as when an entity is made its own parent, then the Hearth transform plugin shall panic before propagating into that child, with the malformed hierarchy message in the serial build and a bare equality assertion in the multi_threaded build, which checks only the children it does not skip.

#### Scenario: Acceptance

- **GIVEN** a root with a child and a grandchild, where the child parent link is forced to name the child itself while the root children list still holds the child
- **WHEN** the propagation systems run
- **THEN** propagation panics before writing the grandchild global transform

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the parent link check and recurses without terminating
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-129 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/systems.rs:358`, `crates/bevy_transform/src/systems.rs:458`, `crates/bevy_transform/src/systems.rs:714`, `crates/bevy_transform/src/systems.rs:1100`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-130 Static subtree optimization

While static transform optimizations are enabled, which is the default, the Hearth transform plugin shall mark the tree changed flag of each entity with a changed transform or parent link, an added global transform or a removed parent link and of its ancestors, stopping at an ancestor already handled (in the serial build one whose flag was changed since the last run other than by being added, in the multi_threaded build one already visited in this run), and, in the multi_threaded build only, skip propagation into a root with an unmarked flag and into a child with an unmarked flag whose parent global transform is unchanged, giving the same global transforms as with the optimization disabled.

#### Scenario: Acceptance

- **GIVEN** a root with subtree A holding a leaf L and an unchanged subtree B, after one propagation
- **WHEN** the local transform of L is changed and propagation runs once with the optimization enabled and once, on a copy, with it disabled
- **THEN** the tree flags of L, A and the root are marked and that of B is not, and both runs give the same global transforms

#### Scenario: Disabled

- **GIVEN** static transform optimizations set to disabled
- **WHEN** the mark dirty trees system runs after a leaf transform changes
- **THEN** no tree flag is marked and every global transform is still recomputed correctly

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips a subtree whose leaf changed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-130 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/systems.rs:89`, `crates/bevy_transform/src/systems.rs:100`, `crates/bevy_transform/src/systems.rs:111`, `crates/bevy_transform/src/systems.rs:137`, `crates/bevy_transform/src/systems.rs:524`, `crates/bevy_transform/src/systems.rs:707`, `crates/bevy_transform/src/components/transform.rs:75`, `crates/bevy_transform/src/components/transform.rs:705`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-131 Transform plugin schedule

The Hearth transform plugin shall initialize static transform optimizations as enabled, register the check that the parent of an entity with a global transform also has one, and run the dirty tree marking, parent propagation and parentless sync systems chained in that order in the transform propagate set in both PostStartup and PostUpdate, so that global transforms are current after startup and after every update.

#### Scenario: Acceptance

- **GIVEN** an app with the transform plugin and a system that moves an entity in Update
- **WHEN** one update runs
- **THEN** the global transform reflects the move at the end of the update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs propagation only in PostStartup
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-131 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/plugins.rs:13`, `crates/bevy_transform/src/plugins.rs:20`, `crates/bevy_transform/src/plugins.rs:23`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-132 On demand global transform

The Hearth transform helper shall compute the global transform of an entity on demand by composing each ancestor local transform onto its own local transform up to the root, without reading stored global transforms, and return no such entity for a missing entity, missing transform naming the entity or ancestor without a transform, and malformed hierarchy for a missing ancestor.

#### Scenario: Acceptance

- **GIVEN** a root at (1, 0, 0) with a child at (0, 1, 0), before propagation
- **WHEN** compute_global_transform is called for the child
- **THEN** the result has translation (1, 1, 0)

#### Scenario: Matches propagation

- **GIVEN** a chain of three entities with translations x, y and z, rotations of a quarter turn about y, a third turn about z and a half turn about x, and scales 2, 1.5 and 0.3, after one update with the transform plugin
- **WHEN** compute_global_transform is called for the leaf
- **THEN** its affine equals the propagated leaf global transform within the default absolute tolerance

#### Scenario: Errors

- **GIVEN** a despawned entity, an entity without a transform, and a child whose parent link is forced, bypassing the relationship hooks, to name a despawned entity
- **WHEN** compute_global_transform is called for each
- **THEN** it returns no such entity, missing transform naming that entity, and malformed hierarchy respectively

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the local transform of the child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-132 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/helper.rs:21`, `crates/bevy_transform/src/helper.rs:28`, `crates/bevy_transform/src/helper.rs:52`, `crates/bevy_transform/src/helper.rs:69`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-133 Reparent keeping world placement

When an entity is reparented in place, by setting a new parent or removing its parent, the Hearth transform commands shall make the hierarchy change as the commands are applied and set its local transform to its stored global transform made relative to the new parent stored global transform, or decomposed with no parent, leaving the local transform unchanged for a missing needed global transform or a missing transform and making no change at all for a nonexistent new parent entity, so that its world placement is unchanged.

#### Scenario: Acceptance

- **GIVEN** a child at world (5, 0, 0) and a new parent at world (2, 0, 0)
- **WHEN** set_parent_in_place is applied
- **THEN** the child local translation is (3, 0, 0) and its world translation stays (5, 0, 0)

#### Scenario: Remove in place

- **GIVEN** a child at local (3, 0, 0) under a parent at world (2, 0, 0), after propagation
- **WHEN** remove_parent_in_place is applied
- **THEN** the child has no parent and its local translation is (5, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the old local transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-133 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/commands.rs:9`, `crates/bevy_transform/src/commands.rs:32`, `crates/bevy_transform/src/commands.rs:46`, `crates/bevy_transform/src/commands.rs:68`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
