# Hearth assets: Asset storage and events

## ADDED Requirements

### Requirement: HAS-015 Add asset to collection

When an asset is added to an asset collection, the Hearth asset module shall reserve a new index, store the asset, queue an Added event for its id and return a strong handle to it.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:401`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an empty collection
- **WHEN** an asset is added
- **THEN** the collection holds 1 asset, the handle is strong and an Added event is sent at the next asset event pass

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a weak id instead of a strong handle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-015 fails

### Requirement: HAS-016 Insert by id

When an asset is inserted for an id, the Hearth asset module shall store it and queue a Modified event for an id that already held an asset or an Added event for an id that held none.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:329`, `crates/bevy_asset/src/assets.rs:383`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a collection with an asset at a UUID id
- **WHEN** a second asset is inserted at that id and a third at a new UUID
- **THEN** events Modified and Added are queued in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that queues Added for a replacement
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-016 fails

### Requirement: HAS-017 Stale generation rejection

If an asset is inserted at an index id whose slot was removed or whose generation differs from the current generation of that slot, then the Hearth asset module shall return an invalid generation error and store nothing.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:732`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `insert_dropped_handle_returns_error` (crates/bevy_asset/src/lib.rs:2379).

#### Scenario: Acceptance

- **GIVEN** an index id whose handle was dropped and whose slot was recycled
- **WHEN** an asset is inserted at that id
- **THEN** an invalid generation error of kind Removed is returned and the collection is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that overwrites the recycled slot
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-017 fails

### Requirement: HAS-018 Asset lookup and iteration

The Hearth asset module shall return the asset stored for an id, report whether an id is present, and list the ids and assets of a collection, with its length equal to the number of stored assets.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:430`, `crates/bevy_asset/src/assets.rs:520`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a collection with assets at two index ids and one UUID id
- **WHEN** it is queried
- **THEN** len is 3, ids lists the three ids and each lookup returns its asset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves UUID assets out of iteration
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-018 fails

### Requirement: HAS-019 Tracked mutable access

When an asset is borrowed mutably through a tracked accessor and written through that borrow, the Hearth asset module shall queue one Modified event for its id, with no event for untracked accessors or for a mutable borrow that is only read.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:440`, `crates/bevy_asset/src/assets.rs:665`, `crates/bevy_asset/src/assets.rs:681`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `assets_mut_change_detection` (crates/bevy_asset/src/assets.rs:765).

#### Scenario: Acceptance

- **GIVEN** a collection with one asset
- **WHEN** it is borrowed mutably and only read, then borrowed and written, then borrowed untracked and written
- **THEN** exactly one Modified event is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that queues Modified on every mutable borrow
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-019 fails

### Requirement: HAS-020 Asset removal

When an asset is removed from an asset collection, the Hearth asset module shall return the stored asset and queue a Removed event for its id, except for the untracked removal, which queues no event.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:470`, `crates/bevy_asset/src/assets.rs:483`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a collection with two assets
- **WHEN** one is removed and the other is removed untracked
- **THEN** both assets are returned and one Removed event is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that queues no event for the tracked removal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-020 fails

### Requirement: HAS-021 Strong handle from id

The Hearth asset module shall return a new strong handle for an index id that is in the collection, counting it as a duplicate handle of that index, and return no handle for an id that is not in the collection or that is a UUID id.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:412`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a collection with an asset at an index id and another at a UUID id
- **WHEN** strong handles are requested for both and for a missing index id
- **THEN** only the index id yields a strong handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns strong handles for UUID ids
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-021 fails

### Requirement: HAS-022 Asset events

The Hearth asset module shall publish the queued Added, Modified, Removed, Unused and LoadedWithDependencies events of each asset type as messages in PostUpdate within the asset event system set, and only on frames that queued at least one event.

Source: Bevy v0.20.1 `crates/bevy_asset/src/event.rs:50`, `crates/bevy_asset/src/lib.rs:726`, `crates/bevy_asset/src/assets.rs:596`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with an asset type and a reader of its events
- **WHEN** an asset is added in Update
- **THEN** the reader sees one Added event in the same frame after PostUpdate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that publishes events in PreUpdate of the next frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-022 fails

### Requirement: HAS-023 Load failure events

If an asset load fails, then the Hearth asset module shall send a typed load failure event and an untyped load failure event, each holding the asset id, the asset path and the load error.

Source: Bevy v0.20.1 `crates/bevy_asset/src/event.rs:10`, `crates/bevy_asset/src/event.rs:28`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_error_events` (crates/bevy_asset/src/lib.rs:1869).

#### Scenario: Acceptance

- **GIVEN** a reader of an unstable memory source that fails a read
- **WHEN** an asset is loaded from that source
- **THEN** a failure event with the path on that source arrives and the load state is Failed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sends only the untyped event
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-023 fails

### Requirement: HAS-024 Asset tracking pass

The Hearth asset module shall run the asset tracking pass of each asset type in PreUpdate after the internal asset server event handler, inside the asset tracking system set.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:720`, `crates/bevy_asset/src/lib.rs:420`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with one asset type
- **WHEN** the PreUpdate schedule order is read
- **THEN** the tracking system of that type runs after the asset server event handler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that tracks assets in PostUpdate
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-024 fails

### Requirement: HAS-025 Asset changed filter

While a query uses the asset changed filter for a component that refers to an asset id, the Hearth asset module shall match an entity only for a referenced asset that was added, modified or loaded with dependencies since the system last ran, or for a changed component.

Source: Bevy v0.20.1 `crates/bevy_asset/src/asset_changed.rs:127`, `crates/bevy_asset/src/asset_changed.rs:446`, `crates/bevy_asset/src/lib.rs:457`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `should_conflict` (crates/bevy_asset/src/asset_changed.rs:352), `handle_filter_pos_ok` (crates/bevy_asset/src/asset_changed.rs:373), `added` (crates/bevy_asset/src/asset_changed.rs:446), `changed` (crates/bevy_asset/src/asset_changed.rs:468).

#### Scenario: Acceptance

- **GIVEN** four entities that refer to assets that are added one frame at a time
- **WHEN** a system that counts matches with the filter runs each frame
- **THEN** the counts follow the Bevy test sequence 0000, 1000, 1000, 1110, 1111

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that matches every entity each frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-025 fails

### Requirement: HAS-026 World asset shortcuts

When an asset is added or loaded through the world extension methods, the Hearth asset module shall behave as an add to the asset collection or a load through the asset server of that world.

Source: Bevy v0.20.1 `crates/bevy_asset/src/direct_access_ext.rs:9`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a world with the asset plugin resources
- **WHEN** an asset is added and a path is loaded through the world extension
- **THEN** the returned handles equal those from the collection add and the server load

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose world load bypasses the server path cache
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-026 fails

### Requirement: HAS-027 Asset dependency visiting

When the dependencies of an asset are visited, the Hearth asset module shall report the id of every handle in the fields marked as dependencies, including handles held in options, arrays, slices, boxes, vectors, sets and map values.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:454`, `crates/bevy_asset/src/lib.rs:469`, `crates/bevy_asset/macros/src/lib.rs:18`, `crates/bevy_asset/macros/src/lib.rs:37`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an asset type with a dependency field holding a vector of two handles and an option of one handle
- **WHEN** its dependencies are visited
- **THEN** the three ids are reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips handles inside options
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-027 fails

### Requirement: HAS-028 Asset type registration

When an asset type is initialised on an app, the Hearth asset module shall insert its asset collection as an ambiguity-allowed resource, register its handle type, its asset event message and its load failure message, and add its event and tracking systems.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:571`, `crates/bevy_asset/src/lib.rs:656`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `ignore_system_ambiguities_on_assets` (crates/bevy_asset/src/lib.rs:2006).

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin
- **WHEN** an asset type is initialised and two systems both write its collection
- **THEN** the collection exists and the schedule reports no ambiguity for it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not register the failure message
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-028 fails
