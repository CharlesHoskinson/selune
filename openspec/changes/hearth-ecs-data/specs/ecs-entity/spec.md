# Hearth ECS entities: identifiers, allocation and entity table

## ADDED Requirements

### Requirement: HEA-001 Entity bit round trip

The Hearth entity type shall convert an entity to a 64-bit value and back to an equal entity with the same index and generation.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:566` (behaviour); type or entry point `bevy_ecs/src/entity/mod.rs:264`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with index 7 and generation 3
- **WHEN** the entity is converted to bits and the bits are converted back
- **THEN** the result equals the original entity and reports index 7 and generation 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the generation when it converts bits to an entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-001 fails

Bevy tests used as scenario evidence: `entity_niche_optimization`, `entity_bits_roundtrip`, `entity_const`.

### Requirement: HEA-002 Checked entity construction rejects the reserved index

If a raw value names the reserved maximum entity index, then the Hearth entity type shall return no entity from the checked constructors.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:592`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the raw index value 4294967295
- **WHEN** an entity and an entity index are built from it through the checked constructors
- **THEN** both constructors return no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the reserved index in the checked constructor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-002 fails

### Requirement: HEA-003 Generations order under wrapping

The Hearth entity generation shall order a later generation of an index after an earlier generation under wrapping comparison.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:327`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a generation G and the generation reached from G after one version and after a wrap past the maximum
- **WHEN** the two generations are compared approximately
- **THEN** the later generation compares greater in both cases

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares raw generation bits without wrapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-003 fails

Bevy tests used as scenario evidence: `entity_comparison`, `entity_generation_is_approximately_ordered`.

### Requirement: HEA-004 Generation advance reports aliasing

When a generation advances by a version count, the Hearth entity generation shall report whether the advance wrapped into a generation that can alias an earlier identifier.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:288`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the first generation and the last generation before wrap
- **WHEN** each is advanced by one version
- **THEN** the first advance reports no alias and the wrapping advance reports a possible alias

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that always reports no alias
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-004 fails

### Requirement: HEA-005 Entity display form

The Hearth entity type shall format an entity as its index, the letter v and its generation, except for the placeholder entity, which it formats as PLACEHOLDER.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:673`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with index 1 and generation 2, and the placeholder entity
- **WHEN** both are formatted for display and for debugging
- **THEN** the text is 1v2 for the first and PLACEHOLDER for the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that formats the placeholder entity with its raw index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-005 fails

Bevy tests used as scenario evidence: `entity_debug`, `entity_display`.

### Requirement: HEA-006 Allocator never repeats a live identifier

The Hearth entity allocator shall hand out an entity identifier again only after that identifier was freed.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:781`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an allocator that has handed out 1000 entities and freed 500 of them
- **WHEN** 1000 more entities are allocated
- **THEN** no allocated identifier equals one that is still allocated and not freed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a live identifier from the free list twice
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-006 fails

Bevy tests used as scenario evidence: `allocator`.

### Requirement: HEA-007 Batch allocation returns distinct entities

When two or more entities are allocated in one call, the Hearth entity allocator shall return the requested number of distinct entities.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:791`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an allocator with 3 freed identifiers
- **WHEN** 8 entities are allocated in one call
- **THEN** the call yields 8 entities and no two are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields the last freed identifier twice
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-007 fails

### Requirement: HEA-008 Remote allocation stays unique

While a remote allocator is connected to its source allocator, the Hearth remote allocator shall return only entities that the source allocator hands out to no other caller.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/remote_allocator.rs:1072` (behaviour); type or entry point `bevy_ecs/src/entity/remote_allocator.rs:1045`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source allocator and a connected remote allocator
- **WHEN** both allocate entities alternately
- **THEN** the union of all returned entities contains no duplicate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the remote allocator reuse an index the source just handed out
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-008 fails

Bevy tests used as scenario evidence: `chunk_capacity_sums`, `chunk_indexing`, `buffer_len_encoding`, `uniqueness`, `allocation_order_correctness`.

### Requirement: HEA-009 Remote allocator reports disconnection

When the source allocator of a remote allocator is dropped, the Hearth remote allocator shall report itself closed.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/remote_allocator.rs:1084`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a remote allocator built from a world allocator
- **WHEN** the world is dropped
- **THEN** the remote allocator reports closed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the remote allocator open forever
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-009 fails

### Requirement: HEA-010 Allocated but not spawned

The Hearth entity table shall report an allocated entity as valid and not spawned until the entity is spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:913`.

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

If a spawned-entity lookup names an entity whose index is not spawned or whose generation differs from the current generation, then the Hearth entity table shall return an entity-not-spawned error.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:846`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a despawned entity E and a live entity that reuses the index of E
- **WHEN** E is looked up as a spawned entity
- **THEN** the lookup returns an entity-not-spawned error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the location of the entity that reuses the index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-011 fails

### Requirement: HEA-012 Spawned count is separate from allocated count

The Hearth entity table shall count spawned entities separately from allocated entity indices.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1096`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with 4 spawned entities and 2 entities allocated but not spawned
- **WHEN** both counts are read
- **THEN** the spawned count is 4 and the allocated index count is at least 6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that counts allocated indices as spawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-012 fails

### Requirement: HEA-013 Spawn and despawn ticks

When an entity is spawned or despawned, the Hearth entity table shall record the world change tick of that event for the entity index.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1036`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world at change tick T
- **WHEN** an entity is spawned, the tick advances, and the entity is despawned
- **THEN** the index reports tick T after spawn and the later tick after despawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the spawn tick after despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-013 fails

Bevy tests used as scenario evidence: `entity_spawn_despawn_tracking`.

### Requirement: HEA-014 Spawn and despawn caller locations

Where caller location tracking is enabled, when an entity is spawned or despawned, the Hearth entity table shall record the source location of the spawning or despawning call.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1023`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a build with caller tracking enabled
- **WHEN** an entity is spawned at one call site and despawned at another
- **THEN** the entity reports the spawn site after spawn and the despawn site after despawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records the location of the world method instead of the caller
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-014 fails

Bevy tests used as scenario evidence: `update_despawned_by_after_observers`, `spawned_by_set_before_flush`.

### Requirement: HEA-015 Spawn at a given identifier

If spawning at a given identifier is requested for an identifier that is invalid or already spawned, then the Hearth world shall return a spawn error and spawn nothing.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1078`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a spawned entity E and an allocated entity F
- **WHEN** spawn at E and spawn at F are requested
- **THEN** spawn at E returns a spawn error and spawn at F succeeds with F live

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a second entity over E
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-015 fails

Bevy tests used as scenario evidence: `spawning_with_manual_entity_allocation`.

### Requirement: HEA-016 Despawn without free

When an entity is despawned without freeing, the Hearth world shall return the identifier with its next generation and keep that identifier out of the allocator.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1621`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a live entity E
- **WHEN** E is despawned without freeing and 100 entities are allocated
- **THEN** the returned identifier has the index of E and the next generation, and no allocation returns it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that frees the index after a no-free despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-016 fails

### Requirement: HEA-017 Entity hash spreads index bits

The Hearth entity hasher shall produce hashes in which a flip of any one index bit changes the top seven hash bits.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/mod.rs:1421` (behaviour); type or entry point `bevy_ecs/src/entity/hash.rs:32`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities that differ in one index bit
- **WHEN** each is hashed with the entity hasher
- **THEN** the top seven bits of the two hashes differ for every bit position

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hashes the index without mixing into the top bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-017 fails

Bevy tests used as scenario evidence: `entity_hash_keeps_similar_ids_together`, `entity_hash_id_bitflip_affects_high_7_bits`.

### Requirement: HEA-018 World identifiers are unique

The Hearth world identifier source shall give each new world an identifier that differs from every earlier world identifier.

Source: Bevy v0.20.1 `bevy_ecs/src/world/identifier.rs:27`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty process
- **WHEN** three worlds are created
- **THEN** their three identifiers are pairwise different

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reuses the identifier of the first world
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-018 fails

Bevy tests used as scenario evidence: `world_ids_unique`, `world_id_system_param`, `world_id_cannot_be_exclusive_system_param`.
