# Hearth assets: Asset loaders and meta

## ADDED Requirements

### Requirement: HAS-079 Asset loader contract

When an asset loader runs, the Hearth asset module shall pass it a reader for the asset bytes, the loader settings from a meta file that exists and that the meta check allows reading, or else from the loader default meta, after the settings transform stored with the handle and then any caller settings transform, and a load context for the asset path, finish the returned asset with that context, and report a loader error as an asset loader error that names the path and the loader, or a loader panic as a loader panic error that names the path and the loader.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:85`, `crates/bevy_asset/src/server/mod.rs:581`, `crates/bevy_asset/src/server/mod.rs:1379`, `crates/bevy_asset/src/server/mod.rs:1396`, `crates/bevy_asset/src/server/mod.rs:1481`, `crates/bevy_asset/src/server/mod.rs:1507`, `crates/bevy_asset/src/server/mod.rs:1512`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a loader that parses text and no meta file for a.txt
- **WHEN** a.txt is loaded
- **THEN** the loader receives the bytes of a.txt and its default settings and its returned asset is stored for a.txt

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that passes the meta bytes to the loader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-079 fails

### Requirement: HAS-080 Loaded asset values

The Hearth asset module shall give a loaded asset access to its value, its labeled sub-assets by label and by id and its label list, report the stored type of a type-erased loaded asset, and downcast, take or get a type-erased loaded asset only as its stored type, returning the erased asset from a failed downcast and none from a failed take or get.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:180`, `crates/bevy_asset/src/loader.rs:190`, `crates/bevy_asset/src/loader.rs:201`, `crates/bevy_asset/src/loader.rs:251`, `crates/bevy_asset/src/loader.rs:261`, `crates/bevy_asset/src/loader.rs:302`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an erased loaded asset of type A with label x
- **WHEN** it is downcast to B and the returned erased asset is then downcast to A
- **THEN** the downcast to B returns the erased asset unchanged and the downcast to A succeeds with label x

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that downcasts to any type
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-080 fails

### Requirement: HAS-081 Labeled assets in a load context

When a loader adds a labeled sub-asset to its load context, the Hearth asset module shall return the handle for the root path with that label, store the sub-asset with the dependencies of its own nested context, replace any earlier sub-asset with the same label, and make it available by label and by id for the rest of the load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:467`, `crates/bevy_asset/src/loader.rs:488`, `crates/bevy_asset/src/loader.rs:502`, `crates/bevy_asset/src/loader.rs:546`, `crates/bevy_asset/src/loader.rs:635`.

Known Bevy quirk (copied): adding a second sub-asset under an existing label silently replaces the first, which a TODO says should probably be an error, citing `crates/bevy_asset/src/loader.rs:519`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_dependencies` (crates/bevy_asset/src/lib.rs:1064), `loading_two_subassets_does_not_start_two_loads` (crates/bevy_asset/src/lib.rs:2844).

#### Scenario: Acceptance

- **GIVEN** a loader for test.txt that adds sub-assets A and B to its load context
- **WHEN** test.txt#A and test.txt#B are loaded
- **THEN** the handles for test.txt#A and test.txt#B resolve to the assets the loader added under those labels

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops sub-assets added through a scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-081 fails

### Requirement: HAS-082 Load context dependencies

When a loader starts a deferred load of another path or reads the raw bytes of another asset through its load context, the Hearth asset module shall use that path as given from its asset source root without resolving it against the loading asset, record the handle of each deferred load as a dependency whether or not dependency loading is enabled, except a default handle returned for an empty or refused path, fail a byte read of an empty path with the empty path error, and record a path whose bytes were read as a loader dependency with its processed full hash in a hash-populating load and a default hash in any other load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader.rs:578`, `crates/bevy_asset/src/loader.rs:693`, `crates/bevy_asset/src/loader_builders.rs:113`, `crates/bevy_asset/src/loader_builders.rs:136`, `crates/bevy_asset/src/loader_builders.rs:227`, `crates/bevy_asset/src/loader_builders.rs:255`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_dependencies` (crates/bevy_asset/src/lib.rs:1064).

#### Scenario: Acceptance

- **GIVEN** a.cool.ron that lists foo/b.cool.ron and c.cool.ron as dependencies
- **WHEN** a.cool.ron is loaded
- **THEN** its handles point to foo/b.cool.ron and c.cool.ron at the source root and the recursive load state of a.cool.ron waits for them

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not record the deferred handle as a dependency
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-082 fails

### Requirement: HAS-083 Nested immediate loads

When a loader performs an immediate nested load, the Hearth asset module shall fail with the empty path error for an empty path or the unsupported sub-asset error for a path with a label, and otherwise load the asset inside the current load with the settings of its meta file, or of the loader default meta for a load from a supplied reader or without a read meta file, after any settings override, return its value or fail on a type mismatch, and record the path as a loader dependency with its processed hash.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader_builders.rs:266`, `crates/bevy_asset/src/loader_builders.rs:277`, `crates/bevy_asset/src/loader_builders.rs:304`, `crates/bevy_asset/src/loader_builders.rs:338`, `crates/bevy_asset/src/loader.rs:651`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `error_on_nested_immediate_load_of_subasset` (crates/bevy_asset/src/lib.rs:2026), `immediate_nested_asset_loads_dependency` (crates/bevy_asset/src/lib.rs:2961).

#### Scenario: Acceptance

- **GIVEN** a loader that immediately loads a.cool.ron#A
- **WHEN** the load runs
- **THEN** it fails with a message that contains Requested to load an asset path (a.cool.ron#A) with a subasset, but this is unsupported

#### Scenario: Nested value

- **GIVEN** a.immediate whose loader immediately loads b.defer, whose loader defers a load of c.txt
- **WHEN** a.immediate is loaded
- **THEN** the value of b.defer is returned inside the load and the handle to c.txt it holds becomes loaded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the root asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-083 fails

### Requirement: HAS-084 Unapproved nested loads

If a loader requests a deferred nested load, typed, erased or untyped, of an unapproved path while dependencies are loaded and the mode is Deny without override or is Forbid, then the Hearth asset module shall log the unapproved path error, return the default handle without starting a load or recording a dependency, and still finish the outer load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/loader_builders.rs:113`, `crates/bevy_asset/src/loader_builders.rs:227`, `crates/bevy_asset/src/server/mod.rs:375`, `crates/bevy_asset/src/server/mod.rs:450`, `crates/bevy_asset/src/server/mod.rs:2075`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `unapproved_path_deny_does_not_panic_in_nested_load` (crates/bevy_asset/src/lib.rs:2256), `unapproved_path_deny_does_not_panic_in_nested_untyped_load` (crates/bevy_asset/src/lib.rs:2285).

#### Scenario: Acceptance

- **GIVEN** dependent.cool.ron that depends on ../a.cool.ron in Deny mode
- **WHEN** dependent.cool.ron is loaded
- **THEN** it is Loaded and its dependency list holds only the default handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics in the loader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-084 fails

### Requirement: HAS-085 Asset meta files

The Hearth asset module shall write new asset meta files in pretty-printed RON with LF line endings on every target and meta_format_version 1.0, an asset action of Load with a loader and settings, Process with a processor and settings, or Ignore, omitting absent processed info, and read meta files back from RON without checking the format version.

Source: Bevy v0.20.1 `crates/bevy_asset/src/meta.rs:31`, `crates/bevy_asset/src/meta.rs:54`, `crates/bevy_asset/src/meta.rs:63`, `crates/bevy_asset/src/meta.rs:188`, `crates/bevy_asset/src/loader.rs:106`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `writes_default_meta_for_loader` (crates/bevy_asset/src/lib.rs:3065).

#### Scenario: Acceptance

- **GIVEN** a registered loader CoolTextLoader with unit settings
- **WHEN** the default meta file for abc.cool.ron is written
- **THEN** the file holds meta_format_version 1.0 and a Load action naming bevy_asset::tests::CoolTextLoader with settings () and no processed info

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes meta_format_version 2.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-085 fails
