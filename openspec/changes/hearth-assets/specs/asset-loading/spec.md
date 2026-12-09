# Hearth assets: Asset loaders and meta

## ADDED Requirements

### Requirement: HAS-079 Asset loader contract

When an asset loader runs, the Hearth asset module shall pass it a reader for the asset bytes, the settings from the meta file or the loader defaults, and a load context, and store the returned asset or report the loader error with the path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:32`, `crates/bevy_asset/src/loader.rs:55`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a loader that parses text
- **WHEN** a.txt is loaded
- **THEN** the loader receives the file bytes and default settings and its asset is stored

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that passes the meta bytes to the loader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-079 fails

### Requirement: HAS-080 Loaded asset values

The Hearth asset module shall give a loaded asset access to its value, its labeled sub-assets by label and by id, its label list and its type, and downcast a type-erased loaded asset only to its stored type.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:144`, `crates/bevy_asset/src/loader.rs:220`, `crates/bevy_asset/src/loader.rs:302`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an erased loaded asset of type A with label x
- **WHEN** it is downcast to A and to B
- **THEN** the downcast to A succeeds with label x and the downcast to B returns the erased asset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that downcasts to any type
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-080 fails

### Requirement: HAS-081 Labeled assets in a load context

When a loader adds a labeled sub-asset to its load context, the Hearth asset module shall give it a handle for the root path with that label, record it as a dependency-free sub-asset of the root, and make it available by label to later steps of the same load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:377`, `crates/bevy_asset/src/loader.rs:488`, `crates/bevy_asset/src/loader.rs:622`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a loader that adds sub-assets A and B to a.cool.ron
- **WHEN** the load finishes
- **THEN** a.cool.ron#A and a.cool.ron#B resolve to those assets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops sub-assets added through a scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-081 fails

### Requirement: HAS-082 Load context dependencies

When a loader loads another path or reads raw bytes of another asset through its load context, the Hearth asset module shall record that path as a dependency of the asset being loaded and resolve the path relative to the loading asset.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:578`, `crates/bevy_asset/src/loader.rs:693`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a loader for a that loads b through its context
- **WHEN** a finishes loading
- **THEN** b is a dependency of a and the recursive state of a waits for b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not record read bytes as a dependency
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-082 fails

### Requirement: HAS-083 Nested immediate loads

When a loader performs an immediate nested load, the Hearth asset module shall load the dependency inside the current load, return its value and record it as a dependency, or fail that load with the unsupported sub-asset error for a nested path with a label.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader_builders.rs:32`, `crates/bevy_asset/src/lib.rs:2026`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `error_on_nested_immediate_load_of_subasset` (crates/bevy_asset/src/lib.rs:2026), `immediate_nested_asset_loads_dependency` (crates/bevy_asset/src/lib.rs:2961).

#### Scenario: Acceptance

- **GIVEN** a loader that immediately loads a.cool.ron#A
- **WHEN** the load runs
- **THEN** it fails with a message that contains Requested to load an asset path (a.cool.ron#A) with a subasset, but this is unsupported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the root asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-083 fails

### Requirement: HAS-084 Unapproved nested loads

If a loader requests a nested load of an unapproved path while the mode is Deny, then the Hearth asset module shall give that dependency the default handle and still finish the outer load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:2256`, `crates/bevy_asset/src/lib.rs:2285`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `unapproved_path_deny_does_not_panic_in_nested_load` (crates/bevy_asset/src/lib.rs:2256), `unapproved_path_deny_does_not_panic_in_nested_untyped_load` (crates/bevy_asset/src/lib.rs:2285).

#### Scenario: Acceptance

- **GIVEN** a loader whose asset depends on ../dep.cool.ron in Deny mode
- **WHEN** the asset is loaded
- **THEN** it is Loaded and its dependency field holds the default handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics in the loader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-084 fails

### Requirement: HAS-085 Asset meta files

The Hearth asset module shall read and write asset meta files in RON with the meta format version 1.0 and an asset action of Load with a loader and settings, Process with a processor and settings, or Ignore, plus processed info for processed assets.

Source: Bevy v0.20.1 `crates/bevy_asset/src/meta.rs:31`, `crates/bevy_asset/src/meta.rs:70`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a meta file with meta_format_version 1.0 and a Load action
- **WHEN** it is deserialised
- **THEN** the action names the loader and holds its settings

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts format version 2.0 without error
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-085 fails
