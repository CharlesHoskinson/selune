# Hearth ECS entities: identifiers, allocation and entity table

## ADDED Requirements

### Requirement: HEA-001 Entity bit round trip

The Hearth entity type shall convert an entity to an opaque 64-bit value, meaningful only within the running app and not for saving or exchange between runs, whose low 32 bits are the bitwise complement of the index and whose high 32 bits are the generation, and convert that value back to an equal entity with the same index and generation.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:566` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:578`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with index 3735928559 and generation 1521348621, and the 64-bit value 1095216660684
- **WHEN** the entity is converted to bits and back, and the value is converted to an entity
- **THEN** the round trip yields an equal entity with the same index and generation, and the value yields index 4294967091 and generation 255

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the generation when it converts bits to an entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-001 fails

Bevy tests used as scenario evidence: `entity_bits_roundtrip`, `entity_const`.

### Requirement: HEA-002 Checked entity construction rejects the reserved index

If a raw index value equals the reserved value 4294967295, or a 64-bit entity value has low 32 bits of zero, then the Hearth entity type shall return no entity and no entity index from the checked constructors.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:553` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:592`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the raw index values 4294967295 and 42, and the 64-bit value 4294967296
- **WHEN** entities and entity indices are built from the raw index values through the checked raw-index constructors, and an entity is built from the 64-bit value through the checked bits conversion
- **THEN** the constructors return no value for 4294967295 and for 4294967296, and return index 42 with the first generation for 42

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the reserved index in the checked constructor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-002 fails

### Requirement: HEA-003 Generations order under wrapping

The Hearth entity generation shall compare a generation to another as equal for a wrap-around difference, first minus second, of 0, greater for a difference from 1 to 2147483647, and less for any other difference.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:329` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:327`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the generation G1 one version after the first generation, G2 that is 2147483648 versions after G1, and G3 one version after G2
- **WHEN** G1 is compared approximately with the first generation, with itself, with G2 and with G3
- **THEN** the results are greater, equal, less and greater, and a generation reached by wrapping past 4294967295 compares greater than the generation one version before it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares raw generation bits without wrapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-003 fails

Bevy tests used as scenario evidence: `entity_comparison`, `entity_generation_is_approximately_ordered`.

### Requirement: HEA-004 Generation advance reports aliasing

When a generation advances by a version count, the Hearth entity generation shall return the generation increased by that count modulo 4294967296 and report whether the addition wrapped past 4294967295, which means the result can alias an earlier identifier.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:289` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:288`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the first generation and the generation 4294967295
- **WHEN** each is advanced by one version
- **THEN** the first advance yields generation 1 with no alias and the second yields generation 0 with a possible alias

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that always reports no alias
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-004 fails

### Requirement: HEA-005 Entity display form

The Hearth entity type shall format an entity for display and for debugging as its index, the letter v and its generation, or as PLACEHOLDER for the placeholder entity, padded to any requested width and alignment.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:675` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:662`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with index 42 and the first generation, and the placeholder entity
- **WHEN** both are formatted for display and for debugging, and the first is also formatted left-aligned to width 5 and right-aligned to width 6
- **THEN** the text is 42v0 for the first in both forms and PLACEHOLDER for the second in both forms, and the padded forms are 42v0 followed by one space and two spaces followed by 42v0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that formats the placeholder entity with its raw index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-005 fails

Bevy tests used as scenario evidence: `entity_debug`, `entity_display`.

### Requirement: HEA-006 Allocator never repeats a live identifier

The Hearth entity allocator shall return either a freed entity value unchanged or an entity with a never-issued index and the first generation, so that no value is returned again before it is freed.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/remote_allocator.rs:857` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:781`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an allocator that has handed out 4096 entities, all of which are then freed
- **WHEN** 5000 more entities are allocated
- **THEN** no two entities allocated in either round are equal within that round, and every reused entity equals a freed value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a live identifier from the free list twice
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-006 fails

Bevy tests used as scenario evidence: `allocator`, `uniqueness`.

### Requirement: HEA-007 Batch allocation returns distinct entities

When entities are allocated in one call for a count, the Hearth entity allocator shall return exactly the requested number of distinct entities, taking available freed entities first and fresh indices for the rest.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/remote_allocator.rs:868` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:791`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an allocator with 3 freed identifiers that have been released to its shared free list
- **WHEN** 8 entities are allocated in one call
- **THEN** the call yields 8 entities, no two are equal, and 3 of them are the freed identifiers

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields the last freed identifier twice
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-007 fails

Bevy tests used as scenario evidence: `allocation_order_correctness`.

### Requirement: HEA-008 Remote allocation stays unique

While a remote allocator is connected to its source allocator, the Hearth remote allocator shall return only entities that the source allocator hands out to no other caller.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/remote_allocator.rs:877` (behaviour); type or entry point `bevy_ecs/src/entity/remote_allocator.rs:1072`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source allocator and a connected remote allocator
- **WHEN** both allocate entities alternately
- **THEN** the union of all returned entities contains no duplicate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the remote allocator reuse an index the source just handed out
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-008 fails

Bevy tests used as scenario evidence: `uniqueness`.

### Requirement: HEA-009 Remote allocator reports disconnection

When the source allocator of a remote allocator is dropped or replaced because the world entities are cleared, the Hearth remote allocator shall report itself closed.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/remote_allocator.rs:988` (behaviour); type or entry point `bevy_ecs/src/entity/remote_allocator.rs:1084`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a remote allocator built from a world allocator, which reports not closed
- **WHEN** the world is dropped, or in a second run the world entities are cleared
- **THEN** the remote allocator reports closed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the remote allocator open forever
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-009 fails

### Requirement: HEA-010 Allocated but not spawned

The Hearth entity table shall report an allocated entity as valid and not spawned until the entity is spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:907` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:913`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity allocated without spawning
- **WHEN** validity and spawned state are queried before and after spawn
- **THEN** it is valid and not spawned before spawn, and valid and spawned after

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports every allocated entity as spawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-010 fails

### Requirement: HEA-011 Lookup of an entity that is not spawned

If a spawned-entity lookup names an entity whose generation differs from the current generation of its index or whose index has no location, then the Hearth entity table shall return an entity-not-spawned error that distinguishes an invalid entity from a valid entity that is not spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:849` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:846`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a despawned entity E with a live entity that reuses the index of E, and an entity F allocated but not spawned
- **WHEN** E and F are looked up as spawned entities
- **THEN** the lookup of E returns the invalid-entity error with the current generation and the lookup of F returns the valid-but-not-spawned error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the location of the entity that reuses the index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-011 fails

### Requirement: HEA-012 Spawned count is separate from allocated count

The Hearth entity table shall count as spawned only the entity indices that currently have a location, excluding indices that are allocated but not spawned or despawned.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1097` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:1096`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with a starting spawned count S, in which 5 entities are then spawned, 1 of them despawned, and 2 more entities allocated but not spawned
- **WHEN** the spawned count and the any-spawned flag are read
- **THEN** the spawned count is S plus 4 and any-spawned is true, while an entity table with no index that has a location reports 0 and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that counts allocated indices as spawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-012 fails

Bevy tests used as scenario evidence: `spawning_with_manual_entity_allocation`.

### Requirement: HEA-013 Spawn and despawn ticks

When an entity is spawned or despawned, the Hearth entity table shall record the world change tick of that event for the entity index and report it for the entity of the current generation, or of the previous generation for an index without a location.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1017` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:1036`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world at change tick T
- **WHEN** an entity E is spawned, despawned without freeing at tick U, and its index is spawned again as the new entity
- **THEN** E reports tick T after spawn and tick U after despawn, and E reports no tick once its index is spawned again

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the spawn tick after despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-013 fails

Bevy tests used as scenario evidence: `entity_spawn_despawn_tracking`.

### Requirement: HEA-014 Spawn and despawn caller locations

Where caller location tracking is enabled, as by the Bevy track_location feature, when an entity is spawned or despawned, the Hearth entity table shall record the source location of the spawning call at spawn and of the despawning call once the despawn observers and hooks have run.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1804` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:1023`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a build with caller location tracking enabled
- **WHEN** an entity is spawned at one call site and despawned at another
- **THEN** the entity reports the spawn site after spawn and inside its on-remove hook, and the despawn site after despawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records the location of the world method instead of the caller
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-014 fails

Bevy tests used as scenario evidence: `entity_spawn_despawn_tracking`, `update_despawned_by_after_observers`, `spawned_by_set_before_flush`.

### Requirement: HEA-015 Spawn at a given identifier

If spawning at a given identifier is requested for an identifier that is invalid or already spawned, then the Hearth world shall return a spawn error and spawn nothing.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:923` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1093`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a spawned entity E, an allocated entity F and an entity G whose generation is stale
- **WHEN** spawn at E, spawn at F and spawn at G are requested
- **THEN** spawn at E returns the already-spawned error, spawn at G returns the invalid error, and spawn at F succeeds with F live

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a second entity over E
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-015 fails

Bevy tests used as scenario evidence: `spawning_with_manual_entity_allocation`.

### Requirement: HEA-016 Despawn without free

When an entity is despawned without freeing, the Hearth world shall return the identifier with the same index and the next generation without releasing it to the allocator, and for an entity that is not spawned return no identifier from the plain form and an entity-not-spawned despawn error from the fallible form.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1868` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1655`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a live entity E and an entity F allocated but not spawned
- **WHEN** E and F are despawned without freeing and 100 entities are allocated
- **THEN** the result for E has the index of E and the next generation, no allocation returns it, the plain form returns no identifier for F, and the fallible form returns the valid-but-not-spawned despawn error for F

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that frees the index after a no-free despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-016 fails

Bevy tests used as scenario evidence: `spawning_with_manual_entity_allocation`.

### Requirement: HEA-017 Entity hash spreads index bits

The Hearth entity hasher shall hash an entity as its 64-bit value multiplied with wrap-around by 11400714817187610625, which keeps the low 32 bits equal to the low 32 bits of that value.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/hash.rs:76` (behaviour); type or entry point `bevy_ecs/src/entity/hash.rs:32`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** first-generation entities with index 3237998080 and with index 3237998080 plus i for i from 1 to 255, and first-generation entities with index 12648430 and with that index with one bit flipped
- **WHEN** each is hashed with the entity hasher
- **THEN** the low 32 bits of the first hash minus the hash for i equal i, and the top seven hash bits for every flipped bit differ from those for 12648430

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hashes the index without mixing into the top bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-017 fails

Bevy tests used as scenario evidence: `entity_hash_keeps_similar_ids_together`, `entity_hash_id_bitflip_affects_high_7_bits`.

### Requirement: HEA-018 World identifiers are unique

The Hearth world identifier source shall give each new world identifier a value that differs from every earlier identifier, and return no identifier from an exhausted supply of values.

Source: Bevy v0.20.1 `bevy_ecs/src/world/identifier.rs:36` (behaviour); type or entry point `bevy_ecs/src/world/identifier.rs:27`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty process
- **WHEN** 50 world identifiers are created
- **THEN** the 50 identifiers are pairwise different

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reuses the identifier of the first world
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-018 fails

Bevy tests used as scenario evidence: `world_ids_unique`.

### Requirement: HEA-239 Entity table length counts allocated indices

The Hearth entity table shall report as its length the number of entity indices that the allocator has handed out, without padding to the capacity of its storage.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1079` (behaviour as documented: the count of currently allocated entity indices); type or entry point `bevy_ecs/src/entity/mod.rs:1082`.
Deviation from Bevy v0.20.1: Bevy returns the length of its metadata table, which grows only when an index gets a location or is freed and is then padded to the vector capacity, so the result contradicts its own documentation; Hearth returns the documented count (ruling Q5-rule), citing `bevy_ecs/src/entity/mod.rs:972` and `bevy_ecs/src/entity/mod.rs:974`. No Bevy test pins the padded value.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a new entity table and its allocator
- **WHEN** 3 entity indices are allocated, then the first one is spawned
- **THEN** the length is 3 after the allocation and still 3 after the spawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the storage capacity as the length
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-239 fails
