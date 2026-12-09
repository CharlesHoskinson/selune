# Hearth assets: Asset ids and handles

## ADDED Requirements

### Requirement: HAS-001 Asset index bit packing

When an asset index is converted to an opaque 64-bit value and that value is converted back, the Hearth asset module shall return an index with the same generation and slot index.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:23`, `crates/bevy_asset/src/assets.rs:32`, `crates/bevy_asset/src/assets.rs:38`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `asset_index_round_trip` (crates/bevy_asset/src/assets.rs:755).

#### Scenario: Acceptance

- **GIVEN** an asset index with generation 7 and slot 42
- **WHEN** it is converted to bits and back
- **THEN** the round trip returns generation 7 and slot 42 (the bit layout is not required: Bevy documents the value as opaque)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose conversion back from bits drops the generation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-001 fails

### Requirement: HAS-002 Generational index reuse

When an asset index is reserved, the Hearth asset module shall take a queued recycled slot with its generation increased by one before taking the next unused slot with generation 0.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:73`, `crates/bevy_asset/src/assets.rs:89`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an allocator that handed out slots 0 and 1 and then recycled slot 0
- **WHEN** two more indices are reserved
- **THEN** the first is slot 0 with generation 1 and the second is slot 2 with generation 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reuses a recycled slot without increasing its generation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-002 fails

### Requirement: HAS-003 Default and invalid asset ids

The Hearth asset module shall use the UUID with the 128-bit value 200809721996911295814598172825939264631 as the default asset id and the UUID of the default handle, and keep the UUID with the 128-bit value 108428345662029828789348721013522787528 as the deprecated invalid asset id.

Source: Bevy v0.20.1 `crates/bevy_asset/src/id.rs:49`, `crates/bevy_asset/src/id.rs:57`, `crates/bevy_asset/src/id.rs:65`, `crates/bevy_asset/src/id.rs:89`, `crates/bevy_asset/src/handle.rs:212`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the asset id type of any asset
- **WHEN** the default id and the invalid id are read
- **THEN** their UUIDs equal the two stated 128-bit values and the default handle is a UUID handle whose id equals the default id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the nil UUID as the default id
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-003 fails

### Requirement: HAS-004 Untyped asset id conversion

When an untyped asset id is converted with the fallible conversion, the Hearth asset module shall return a typed id with the same index or UUID for a stored type id equal to the target asset type, and otherwise return a type id mismatch error that holds the target type id as expected and the stored type id as found.

Source: Bevy v0.20.1 `crates/bevy_asset/src/id.rs:252`, `crates/bevy_asset/src/id.rs:406`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `conversion` (crates/bevy_asset/src/id.rs:561).

#### Scenario: Acceptance

- **GIVEN** an untyped id created from an id of asset type A
- **WHEN** it is converted to a typed id of asset type B with the fallible conversion
- **THEN** a type id mismatch error with expected B and found A is returned, and the conversion to A returns the original typed id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a typed id of B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-004 fails

### Requirement: HAS-005 Asset id equality order and hash

The Hearth asset module shall treat a typed and an untyped asset id as equal only when their asset type ids and their index or UUID values match, hash a typed id like its untyped form, and order ids of one asset type with index ids before UUID ids, index ids by generation then slot, and UUID ids by UUID value, and order untyped ids by asset type id before the index or UUID value.

Source: Bevy v0.20.1 `crates/bevy_asset/src/id.rs:134`, `crates/bevy_asset/src/id.rs:142`, `crates/bevy_asset/src/id.rs:157`, `crates/bevy_asset/src/id.rs:293`, `crates/bevy_asset/src/id.rs:302`, `crates/bevy_asset/src/id.rs:310`, `crates/bevy_asset/src/id.rs:328`, `crates/bevy_asset/src/id.rs:358`, `crates/bevy_asset/src/id.rs:372`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `equality` (crates/bevy_asset/src/id.rs:501), `ordering` (crates/bevy_asset/src/id.rs:515), `hashing` (crates/bevy_asset/src/id.rs:544).

#### Scenario: Acceptance

- **GIVEN** two typed ids built from UUID_1 with value 123 and UUID_2 with value 456 and their untyped forms
- **WHEN** they are compared and hashed
- **THEN** each typed id equals and hashes like its untyped form, the UUID_1 id orders first in every typed and untyped pairing, and an untyped id of another asset type is unequal and unordered against the typed id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hashes the type id only for untyped ids
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-005 fails

### Requirement: HAS-006 Handle kinds and accessors

The Hearth asset module shall represent a handle either as a shared strong handle that holds an asset index, its asset type id and an optional path, or as a UUID handle, and report its id, path, strength and UUID kind from that representation, with no path for a UUID handle.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:81`, `crates/bevy_asset/src/handle.rs:115`, `crates/bevy_asset/src/handle.rs:171`, `crates/bevy_asset/src/handle.rs:183`, `crates/bevy_asset/src/handle.rs:192`, `crates/bevy_asset/src/handle.rs:198`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `from_uuid` (crates/bevy_asset/src/handle.rs:810).

#### Scenario: Acceptance

- **GIVEN** a handle created from a UUID
- **WHEN** its accessors are read
- **THEN** it reports the UUID kind, not strong, no path, and the UUID id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports UUID handles as strong
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-006 fails

### Requirement: HAS-007 Handle equality order and hash

The Hearth asset module shall compare, order and hash handles by their asset ids only, ignoring path and strength, so that a typed handle equals and hashes like its untyped form, and leave untyped handles of different asset types unordered against each other and against a typed handle.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:380`, `crates/bevy_asset/src/handle.rs:400`, `crates/bevy_asset/src/handle.rs:406`, `crates/bevy_asset/src/handle.rs:553`, `crates/bevy_asset/src/handle.rs:562`, `crates/bevy_asset/src/handle.rs:586`, `crates/bevy_asset/src/handle.rs:605`, `crates/bevy_asset/src/handle.rs:619`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `equality` (crates/bevy_asset/src/handle.rs:731), `ordering` (crates/bevy_asset/src/handle.rs:752), `hashing` (crates/bevy_asset/src/handle.rs:781).

#### Scenario: Acceptance

- **GIVEN** typed UUID handles for UUID values 123 and 456 and the untyped handles made from them
- **WHEN** they are compared and hashed
- **THEN** each typed handle equals and hashes like its untyped form and the handles for 123 order before the handles for 456

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that compares handle pointers instead of ids
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-007 fails

### Requirement: HAS-008 Untyped handle conversion

The Hearth asset module shall convert an untyped handle to a typed handle of its stored asset type with the same id, path and strength, return a type id mismatch error that names the expected and the found type from the fallible conversion to a different asset type, panic on that mismatch in the panicking conversion, and check the type only in debug builds in the debug-checked conversion.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:524`, `crates/bevy_asset/src/handle.rs:535`, `crates/bevy_asset/src/handle.rs:548`, `crates/bevy_asset/src/handle.rs:652`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `conversion` (crates/bevy_asset/src/handle.rs:798).

#### Scenario: Acceptance

- **GIVEN** an untyped UUID handle with UUID value 123 for asset type A
- **WHEN** it is converted with the fallible conversion to a typed handle of B and, separately, of A
- **THEN** the conversion to B returns a type id mismatch error with expected B and found A, and the conversion to A returns a UUID handle with UUID value 123

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a typed handle of B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-008 fails

### Requirement: HAS-009 Strong handle drop and asset release

When the asset tracking system processes the drop of the last strong handle to an asset stored by index that neither the asset server nor an extra strong handle from the strong handle upgrade keeps alive, the Hearth asset module shall queue an Unused event for that id, remove a stored value with a Removed event, and recycle the index.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:90`, `crates/bevy_asset/src/assets.rs:570`, `crates/bevy_asset/src/assets.rs:421`, `crates/bevy_asset/src/assets.rs:492`, `crates/bevy_asset/src/assets.rs:504`, `crates/bevy_asset/src/assets.rs:171`, `crates/bevy_asset/src/server/info.rs:432`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an asset added to a collection and its only strong handle
- **WHEN** the handle is dropped and the app updates so the tracking and event systems run
- **THEN** an Unused event and a Removed event are sent for that id, the asset is gone, and the next reserved index reuses the slot with generation increased by one

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps assets after the last strong handle is dropped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-009 fails

### Requirement: HAS-010 Handle templates

When a handle template is resolved during scene initialisation, the Hearth asset module shall produce a handle by loading the template path through the asset server for a path template, by cloning the stored handle for a handle template, or by adding the stored asset value once for a value template.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:322`, `crates/bevy_asset/src/handle.rs:324`, `crates/bevy_asset/src/handle.rs:325`, `crates/bevy_asset/src/handle.rs:326`, `crates/bevy_asset/src/handle.rs:337`, `crates/bevy_asset/src/handle.rs:346`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** three handle templates: a path, a handle and an inline asset value
- **WHEN** each template is built twice, the value template once through a clone of the template
- **THEN** the path builds start a load of the path, the handle builds equal the stored handle, and both value builds return the same handle to one newly added asset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the inline value once per resolution
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-010 fails

### Requirement: HAS-011 Reflected handle round trip

When a typed handle is rebuilt from a reflected strong handle value, the Hearth asset module shall return no handle for a stored asset type id that differs from the target asset type, and otherwise share the same strong reference, so that the strong count rises by one per rebuilt handle.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:131`, `crates/bevy_asset/src/handle.rs:139`, `crates/bevy_asset/src/handle.rs:142`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `strong_handle_reflect_clone` (crates/bevy_asset/src/handle.rs:820), `handle_from_reflect_verifies_type_id` (crates/bevy_asset/src/handle.rs:874), `handle_from_reflect_and_try_apply` (crates/bevy_asset/src/handle.rs:934).

#### Scenario: Acceptance

- **GIVEN** a strong handle of asset type A whose strong count is 3 after one reflected clone and one dynamic conversion
- **WHEN** the dynamic value is converted back to a handle of A and to a handle of another asset type B
- **THEN** the conversion to A returns a strong handle and the strong count becomes 4, and the conversion to B returns no handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the type id check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-011 fails

### Requirement: HAS-012 Reflected asset access

When assets are accessed through the reflected asset type data, the Hearth asset module shall get, mutate, add, insert, remove, count and list the ids of assets of that type by delegating to the typed asset collection in the world, checking the id type only in debug builds and panicking on a value to add or insert that cannot be built from its reflected form.

Source: Bevy v0.20.1 `crates/bevy_asset/src/reflect.rs:159`, `crates/bevy_asset/src/reflect.rs:164`, `crates/bevy_asset/src/reflect.rs:169`, `crates/bevy_asset/src/reflect.rs:177`, `crates/bevy_asset/src/reflect.rs:183`, `crates/bevy_asset/src/reflect.rs:189`, `crates/bevy_asset/src/reflect.rs:193`, `crates/bevy_asset/src/reflect.rs:197`, `crates/bevy_asset/src/id.rs:223`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_reflect_asset_operations` (crates/bevy_asset/src/reflect.rs:541).

#### Scenario: Acceptance

- **GIVEN** reflected asset data for an asset type with one string field
- **WHEN** an asset is added, edited through the reflected mutable access and removed
- **THEN** the length is 1 and the id list has one id after the add, the field reads edited through that id, and the length is 0 after the removal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose reflected removal leaves the asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-012 fails

### Requirement: HAS-013 Handle serialisation

When a handle is serialised through the handle serialisation processor, the Hearth asset module shall write its asset path for a strong handle with a path, its UUID for a UUID handle, and for a strong handle without a path either the default UUID silently, the default UUID with a logged warning, or a serialisation error according to the ephemeral handle behaviour, adding the asset type path for an untyped handle and returning a serialisation error for an untyped handle whose asset type is not registered.

Source: Bevy v0.20.1 `crates/bevy_asset/src/reflect.rs:288`, `crates/bevy_asset/src/reflect.rs:317`, `crates/bevy_asset/src/reflect.rs:333`, `crates/bevy_asset/src/reflect.rs:341`, `crates/bevy_asset/src/reflect.rs:342`, `crates/bevy_asset/src/reflect.rs:381`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `roundtrip_reflect_serialize_handles` (crates/bevy_asset/src/reflect.rs:596).

#### Scenario: Acceptance

- **GIVEN** a value with a path handle, a UUID handle and a handle to a manually added asset
- **WHEN** it is serialised with the Silent behaviour and deserialised
- **THEN** the path handle loads the same path again, the UUID handle is equal, and the manual one becomes the default handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that serialises asset indices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-013 fails

### Requirement: HAS-014 Render asset usages

The Hearth asset module shall default render asset usages to both the main world flag and the render world flag, with the main world flag as bit 0 and the render world flag as bit 1.

Source: Bevy v0.20.1 `crates/bevy_asset/src/render_asset.rs:34`, `crates/bevy_asset/src/render_asset.rs:36`, `crates/bevy_asset/src/render_asset.rs:49`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default render asset usages value
- **WHEN** its bits are read
- **THEN** it equals 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to the render world only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-014 fails

### Requirement: HAS-159 Reflected handle apply type check

If a reflected handle of one asset type is applied to a typed handle of another asset type, then the Hearth asset module shall return an apply error and leave the target handle unchanged.

Deviation from Bevy v0.20.1: the derived reflection apply of Handle does not check the stored asset type id, so a handle of asset type B can be overwritten with a handle of asset type A; Bevy's test handle_try_apply_verifies_type_id is ignored as a known failure tracked in issue 24111, citing `crates/bevy_asset/src/handle.rs:910`. Hearth checks the type (council rule Q5-rule: a Bevy test and issue mark it as a bug).

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:113`, `crates/bevy_asset/src/handle.rs:142`, `crates/bevy_asset/src/handle.rs:910`, `crates/bevy_asset/src/handle.rs:911`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `handle_try_apply_verifies_type_id` (crates/bevy_asset/src/handle.rs:911, ignored in Bevy as a known failure).

#### Scenario: Acceptance

- **GIVEN** a strong handle to an asset of type A and a strong handle to an asset of type B
- **WHEN** the reflected A handle is applied to the B handle
- **THEN** an apply error is returned and the B handle still has its original id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the type id check on apply, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-159 fails
