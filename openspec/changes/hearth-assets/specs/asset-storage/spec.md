# Hearth assets: Asset storage and events

## ADDED Requirements

### Requirement: HAS-015 Add asset to collection

When an asset is added to an asset collection, the Hearth asset module shall reserve an index (a recycled index with its generation incremented, or else the next new index at generation 0), store the asset, queue an Added event for its id and return a strong handle to it.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:401`, `crates/bevy_asset/src/assets.rs:73`.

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

When an asset is inserted for a UUID id, or for an index id whose slot is live at the same generation, the Hearth asset module shall store it, replacing any previous asset, and queue a Modified event for an id that already held an asset or an Added event for an id that held none.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:329`, `crates/bevy_asset/src/assets.rs:372`, `crates/bevy_asset/src/assets.rs:383`, `crates/bevy_asset/src/assets.rs:143`.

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

If an asset is inserted at an index id whose slot was removed after its last handle dropped, or whose generation differs from the current generation of that slot, then the Hearth asset module shall return an invalid generation error (Removed for the removed slot or for an index the allocator has never handed out, Occupied with the current generation for the mismatch), store nothing and queue no event.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:143`, `crates/bevy_asset/src/assets.rs:383`, `crates/bevy_asset/src/assets.rs:732`.

Deviation from Bevy v0.20.1: Bevy indexes its slot vector directly after the flush, so an index id at or past the next unallocated index (reachable through the public AssetIndex::from_bits or an id from another collection) panics; Hearth returns the Removed error instead, per Q5-rule (process termination) and the test comment "This should not panic", citing `crates/bevy_asset/src/assets.rs:149`, `crates/bevy_asset/src/assets.rs:38`, `crates/bevy_asset/src/lib.rs:2398`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `insert_dropped_handle_returns_error` (crates/bevy_asset/src/lib.rs:2379).

#### Scenario: Acceptance

- **GIVEN** an index id from a reserved handle that was dropped, after the tracking pass has removed its slot and before the index is reserved again
- **WHEN** an asset is inserted at that id
- **THEN** an invalid generation error of kind Removed for that index is returned and the collection is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that stores the asset in the removed slot
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-017 fails

### Requirement: HAS-018 Asset lookup and iteration

The Hearth asset module shall return the asset stored for an id whose generation matches, report whether an id is present, and list the ids and assets of a collection with index ids first in ascending index order and UUID ids after, with its length equal to the number of stored assets.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:430`, `crates/bevy_asset/src/assets.rs:365`, `crates/bevy_asset/src/assets.rs:520`, `crates/bevy_asset/src/assets.rs:525`, `crates/bevy_asset/src/assets.rs:533`.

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

When a mutable borrow of an asset from the tracked accessor is mutably dereferenced or converted into its inner reference, the Hearth asset module shall queue one Modified event for its id at the drop of the borrow, or at the conversion itself for the inner reference conversion, with no event for a borrow that is only read, for a missing id, for the untracked accessor or for the bypass and untracked conversions.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:440`, `crates/bevy_asset/src/assets.rs:635`, `crates/bevy_asset/src/assets.rs:665`, `crates/bevy_asset/src/assets.rs:681`, `crates/bevy_asset/src/assets.rs:460`, `crates/bevy_asset/src/assets.rs:641`, `crates/bevy_asset/src/assets.rs:652`.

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

When an asset is removed from an asset collection, the Hearth asset module shall return the stored asset and queue a Removed event for its id, except for the untracked removal, which queues no event, and return nothing with no event for an id that holds no asset.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:470`, `crates/bevy_asset/src/assets.rs:483`, `crates/bevy_asset/src/assets.rs:185`.

Deviation from Bevy v0.20.1: Bevy indexes its slot vector directly after the flush, so removing an index id at or past the next unallocated index panics; Hearth returns nothing with no event, as for any id that holds no asset, per Q5-rule (process termination), citing `crates/bevy_asset/src/assets.rs:191`.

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

The Hearth asset module shall publish the queued Added, Modified, Removed and Unused events of each asset type as messages, in queue order, in PostUpdate within the asset event system set, and only on frames with a non-empty queue.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:592`, `crates/bevy_asset/src/assets.rs:617`, `crates/bevy_asset/src/lib.rs:680`, `crates/bevy_asset/src/event.rs:50`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with an asset type and a reader of its events
- **WHEN** an asset is added in Update
- **THEN** a reader that runs after the asset event system set in that frame sees one Added event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that publishes events in PreUpdate of the next frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-022 fails

### Requirement: HAS-023 Load failure events

If an asset load fails, then the Hearth asset module shall mark the load state Failed and send a typed load failure event and an untyped load failure event, each holding the asset id, the asset path and the load error, from the asset server event handler in PreUpdate.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1920`, `crates/bevy_asset/src/server/mod.rs:211`, `crates/bevy_asset/src/event.rs:10`, `crates/bevy_asset/src/event.rs:28`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_error_events` (crates/bevy_asset/src/lib.rs:1869).

#### Scenario: Acceptance

- **GIVEN** a reader of an unstable memory source that fails a read
- **WHEN** an asset is loaded from that source
- **THEN** a typed failure event arrives whose path is on that source and whose error is a reader IO error, and the load state of its id is Failed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sends only the untyped event
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-023 fails

### Requirement: HAS-024 Asset tracking pass

The Hearth asset module shall run the asset tracking pass of each asset type in PreUpdate after the internal asset server event handler, inside the asset tracking system set.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:686`, `crates/bevy_asset/src/lib.rs:422`, `crates/bevy_asset/src/assets.rs:570`.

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

While a query uses the asset changed filter for a component that refers to an asset id, the Hearth asset module shall match an entity only when an Added or Modified event for the referenced asset was recorded by the asset event system set since the system last ran and after the filter first created its change table, with no match for a component change alone, for a LoadedWithDependencies event, which is written by the asset server and never queued, or for an asset whose last queued event was Removed or Unused.

Source: Bevy v0.20.1 `crates/bevy_asset/src/asset_changed.rs:297`, `crates/bevy_asset/src/asset_changed.rs:83`, `crates/bevy_asset/src/asset_changed.rs:195`, `crates/bevy_asset/src/asset_changed.rs:262`, `crates/bevy_asset/src/assets.rs:600`, `crates/bevy_asset/src/server/mod.rs:209`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `should_conflict` (crates/bevy_asset/src/asset_changed.rs:352), `handle_filter_pos_ok` (crates/bevy_asset/src/asset_changed.rs:373), `added` (crates/bevy_asset/src/asset_changed.rs:446), `changed` (crates/bevy_asset/src/asset_changed.rs:468).

#### Scenario: Acceptance

- **GIVEN** an Update system that adds asset 0 on frame 2, assets 1 and 2 on frame 4 and another asset 3 on every frame from frame 5, each spawned on an entity
- **WHEN** a PostUpdate system after the asset event system set counts filter matches per asset over five frames
- **THEN** the per-asset counts after each frame are 0000, 1000, 1000, 1110, 1111

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that matches every entity each frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-025 fails

### Requirement: HAS-026 World asset shortcuts

When an asset is added or loaded, or a load builder is created, through the world extension methods, the Hearth asset module shall behave as an add to the asset collection, a load through the asset server or a load builder of the asset server of that world.

Source: Bevy v0.20.1 `crates/bevy_asset/src/direct_access_ext.rs:25`, `crates/bevy_asset/src/direct_access_ext.rs:33`, `crates/bevy_asset/src/direct_access_ext.rs:41`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a world with the asset plugin resources
- **WHEN** an asset is added and a path is loaded through the world extension
- **THEN** the collection holds the added asset under the returned strong handle with an Added event queued, and the loaded handle has the same id as an asset server load of the same path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose world load bypasses the server path cache
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-026 fails

### Requirement: HAS-027 Asset dependency visiting

When the dependencies of a derived asset are visited, the Hearth asset module shall report the id of every handle, untyped handle or untyped asset id in the fields marked as dependencies of the struct or of the current enum variant, including those held in options, arrays, slices, boxes, vectors, deques, hash and btree sets, and hash and btree map values.

Source: Bevy v0.20.1 `crates/bevy_asset/macros/src/lib.rs:46`, `crates/bevy_asset/src/lib.rs:474`, `crates/bevy_asset/src/lib.rs:492`, `crates/bevy_asset/src/lib.rs:546`, `crates/bevy_asset/src/lib.rs:562`, `crates/bevy_asset/macros/src/lib.rs:67`.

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

When an asset type is initialised on an app, the Hearth asset module shall register the collection handle provider and the loaded and failed event senders with the asset server, insert its asset collection as an ambiguity-allowed resource, register its handle type, its asset event message and its typed load failure message, and add its event system in PostUpdate and its tracking system in PreUpdate, and where an asset processor exists also register a separate handle provider with its own index allocator with the processor server.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:656`, `crates/bevy_asset/src/lib.rs:661`, `crates/bevy_asset/src/server/mod.rs:204`.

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

### Requirement: HAS-160 Mutable iteration events

When the mutable iterator of an asset collection is advanced, the Hearth asset module shall queue one Modified event for every live index slot it passes, including reserved slots that hold no asset, and for every UUID asset it yields, whether or not the asset is written.

Known Bevy quirk (copied): the Modified event for a reserved slot is queued before the value check, so an empty reserved slot also produces Modified; no Bevy comment, test or issue marks it as a bug, citing `crates/bevy_asset/src/assets.rs:713`.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:560`, `crates/bevy_asset/src/assets.rs:696`, `crates/bevy_asset/src/assets.rs:713`, `crates/bevy_asset/src/assets.rs:722`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a collection with one added asset, one reserved handle with no stored asset, and one UUID asset
- **WHEN** the mutable iterator is run to the end without writing
- **THEN** 2 items are yielded and 3 Modified events are queued, for the added index, the reserved empty index and the UUID id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that queues Modified only for slots that hold an asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-160 fails
