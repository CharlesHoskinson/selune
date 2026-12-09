# Hearth assets: Asset ids and handles

## ADDED Requirements

### Requirement: HAS-001 Asset index bit packing

When an asset index is converted to a 64-bit value, the Hearth asset module shall place the generation in the upper 32 bits and the slot index in the lower 32 bits, so that converting that value back yields an equal index.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:23`, `crates/bevy_asset/src/assets.rs:32`, `crates/bevy_asset/src/assets.rs:38`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `asset_index_round_trip` (crates/bevy_asset/src/assets.rs:755).

#### Scenario: Acceptance

- **GIVEN** an asset index with generation 7 and slot 42
- **WHEN** it is converted to bits and back
- **THEN** the bits equal 7 shifted left by 32 plus 42 and the round trip returns generation 7 and slot 42

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps the two halves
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

The Hearth asset module shall use the UUID with the 128-bit value 200809721996911295814598172825939264631 as the default asset id and the UUID with the 128-bit value 108428345662029828789348721013522787528 as the invalid asset id.

Source: Bevy v0.20.1 `crates/bevy_asset/src/id.rs:49`, `crates/bevy_asset/src/id.rs:57`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the asset id type of any asset
- **WHEN** the default id and the invalid id are read
- **THEN** their UUIDs equal the two stated 128-bit values and the default handle refers to the default id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the nil UUID as the default id
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-003 fails

### Requirement: HAS-004 Untyped asset id conversion

The Hearth asset module shall convert an untyped asset id to a typed asset id of its stored asset type, and return a type id mismatch error that names the expected and the found type for a different asset type.

Source: Bevy v0.20.1 `crates/bevy_asset/src/id.rs:177`, `crates/bevy_asset/src/id.rs:252`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `conversion` (crates/bevy_asset/src/id.rs:561).

#### Scenario: Acceptance

- **GIVEN** an untyped id created from an id of asset type A
- **WHEN** it is converted to a typed id of asset type B with the fallible conversion
- **THEN** a type mismatch error naming A and B is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a typed id of B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-004 fails

### Requirement: HAS-005 Asset id equality order and hash

The Hearth asset module shall treat a typed asset id and its untyped form as equal, give them equal hashes, and order ids of one asset type by their index or UUID value.

Source: Bevy v0.20.1 `crates/bevy_asset/src/id.rs:501`, `crates/bevy_asset/src/id.rs:515`, `crates/bevy_asset/src/id.rs:544`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `equality` (crates/bevy_asset/src/id.rs:501), `ordering` (crates/bevy_asset/src/id.rs:515), `hashing` (crates/bevy_asset/src/id.rs:544).

#### Scenario: Acceptance

- **GIVEN** two typed ids built from UUID_1 smaller than UUID_2 and their untyped forms
- **WHEN** they are compared and hashed
- **THEN** each typed id equals and hashes like its untyped form and the UUID_1 id orders first

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hashes the type id only for untyped ids
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-005 fails

### Requirement: HAS-006 Handle kinds and accessors

The Hearth asset module shall represent a handle either as a strong handle that holds an asset index, an optional path and a shared reference count, or as a UUID handle, and report its id, path, strength and UUID kind from that representation.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:115`, `crates/bevy_asset/src/handle.rs:211`.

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

The Hearth asset module shall compare, order and hash a typed handle and an untyped handle by their asset ids only, so that a typed handle equals its untyped form.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:731`, `crates/bevy_asset/src/handle.rs:752`, `crates/bevy_asset/src/handle.rs:781`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `equality` (crates/bevy_asset/src/handle.rs:731), `ordering` (crates/bevy_asset/src/handle.rs:752), `hashing` (crates/bevy_asset/src/handle.rs:781).

#### Scenario: Acceptance

- **GIVEN** a typed handle and the untyped handle made from it
- **WHEN** they are compared and hashed
- **THEN** they are equal, hash equally and order like their ids

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that compares handle pointers instead of ids
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-007 fails

### Requirement: HAS-008 Untyped handle conversion

The Hearth asset module shall convert an untyped handle to a typed handle of its stored asset type with the same id, path and strength, and return a type id mismatch error that names the expected and the found type from the fallible conversion to a different asset type.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:456`, `crates/bevy_asset/src/handle.rs:548`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `conversion` (crates/bevy_asset/src/handle.rs:798).

#### Scenario: Acceptance

- **GIVEN** an untyped handle for asset type A
- **WHEN** it is converted to a typed handle of B
- **THEN** a type mismatch error is returned and the strong count is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a typed handle of B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-008 fails

### Requirement: HAS-009 Strong handle drop and asset release

When the last strong handle to an asset stored by index is dropped, the Hearth asset module shall queue an Unused event for that id at the next asset tracking pass, remove the asset with a Removed event, and recycle its index.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:570`, `crates/bevy_asset/src/assets.rs:492`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an asset added to a collection and its only strong handle
- **WHEN** the handle is dropped and the asset tracking systems run
- **THEN** an Unused event and a Removed event are sent for that id and the asset is gone

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps assets after the last strong handle is dropped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-009 fails

### Requirement: HAS-010 Handle templates

When a handle template is resolved during scene initialisation, the Hearth asset module shall produce a handle by loading the template path through the asset server for a path template, by cloning the stored handle for a handle template, or by adding the stored asset value once for a value template.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:252`, `crates/bevy_asset/src/handle.rs:270`, `crates/bevy_asset/src/handle.rs:282`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** three handle templates: a path, a handle and an inline asset value
- **WHEN** a scene that holds them is initialised
- **THEN** the first starts a load of the path, the second equals the stored handle and the third refers to a newly added asset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the inline value once per resolution
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-010 fails

### Requirement: HAS-011 Reflected handle round trip

When a handle is rebuilt from its reflected value, the Hearth asset module shall accept the value only for a matching asset type id and keep the same strong reference, so that the strong count rises by one per rebuilt handle.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:820`, `crates/bevy_asset/src/handle.rs:874`, `crates/bevy_asset/src/reflect.rs:232`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `strong_handle_reflect_clone` (crates/bevy_asset/src/handle.rs:820), `handle_from_reflect_verifies_type_id` (crates/bevy_asset/src/handle.rs:874), `handle_try_apply_verifies_type_id` (crates/bevy_asset/src/handle.rs:911), `handle_from_reflect_and_try_apply` (crates/bevy_asset/src/handle.rs:934).

#### Scenario: Acceptance

- **GIVEN** a strong handle with strong count 3 and its reflected clone
- **WHEN** the reflected value is converted back to a handle and applied to a handle of another asset type
- **THEN** the strong count becomes 4 and the conversion to the other type is rejected

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the type id check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-011 fails

### Requirement: HAS-012 Reflected asset access

When assets are accessed through the reflected asset type data, the Hearth asset module shall add, insert, get, mutate, remove, count and list assets of that type in the world with the same effects as the typed asset collection.

Source: Bevy v0.20.1 `crates/bevy_asset/src/reflect.rs:27`, `crates/bevy_asset/src/reflect.rs:46`, `crates/bevy_asset/src/reflect.rs:51`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_reflect_asset_operations` (crates/bevy_asset/src/reflect.rs:541).

#### Scenario: Acceptance

- **GIVEN** reflected asset data for an asset type with one string field
- **WHEN** an asset is added, edited through the reflected mutable access and removed
- **THEN** the length is 1 after the add, the field reads edited, and the length is 0 after the removal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose reflected removal leaves the asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-012 fails

### Requirement: HAS-013 Handle serialisation

When a handle is serialised through the handle serialisation processor, the Hearth asset module shall write its asset path for a loaded asset, its UUID for a UUID handle, and for an ephemeral handle either the default handle silently, the default handle with a logged warning, or a serialisation error according to the ephemeral handle behaviour.

Source: Bevy v0.20.1 `crates/bevy_asset/src/reflect.rs:278`, `crates/bevy_asset/src/reflect.rs:288`, `crates/bevy_asset/src/reflect.rs:498`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `roundtrip_reflect_serialize_handles` (crates/bevy_asset/src/reflect.rs:596).

#### Scenario: Acceptance

- **GIVEN** a value with a path handle, a UUID handle and a handle to a manually added asset
- **WHEN** it is serialised with the Silent behaviour and deserialised
- **THEN** the path handle reloads the same path, the UUID handle is equal, and the manual one becomes the default handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that serialises asset indices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-013 fails

### Requirement: HAS-014 Render asset usages

The Hearth asset module shall default render asset usages to both the main world flag and the render world flag, with the main world flag as bit 0 and the render world flag as bit 1.

Source: Bevy v0.20.1 `crates/bevy_asset/src/render_asset.rs:32`, `crates/bevy_asset/src/render_asset.rs:40`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default render asset usages value
- **WHEN** its bits are read
- **THEN** it equals 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to the render world only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-014 fails
