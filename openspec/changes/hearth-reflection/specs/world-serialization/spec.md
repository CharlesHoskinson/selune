# Hearth world serialization: dynamic worlds, world assets and instance spawning

## ADDED Requirements

### Requirement: HRF-130 Dynamic world from a world

When a dynamic world is built from a world with a type registry, the Hearth world serializer shall capture every entity with each of its components whose type is registered with component type data, and every resource whose type is registered with resource type data.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:72`, `crates/bevy_world_serialization/src/dynamic_world.rs:25`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world with two entities holding registered components and one unregistered component, and one registered resource
- **WHEN** a dynamic world is built from it
- **THEN** the dynamic world holds both entities with only the registered components and the one resource

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-130
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-130 fails

### Requirement: HRF-131 Builder extraction of entities

When entities are extracted with the dynamic world builder, the Hearth world serializer shall add each extracted entity once, in extraction order, with clones made through from reflect of each allowed registered component.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:243`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:293`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world with entities A and B holding two registered components each
- **WHEN** B, A and B are extracted and the builder is built
- **THEN** the dynamic world holds B then A, each once, with both components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-131
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-131 fails

### Requirement: HRF-132 Builder removes empty entities

When empty entities are removed from a dynamic world builder, the Hearth world serializer shall drop every extracted entity that holds no component.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:251`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a builder holding an entity with no registered component and one with a component
- **WHEN** empty entities are removed and the builder is built
- **THEN** only the entity with a component remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-132
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-132 fails

### Requirement: HRF-133 Builder extraction of resources

When resources are extracted with the dynamic world builder, the Hearth world serializer shall add each allowed registered resource of the world once.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:373`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world with one registered resource
- **WHEN** resources are extracted twice and the builder is built
- **THEN** the dynamic world holds the resource once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-133
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-133 fails

### Requirement: HRF-134 Component and resource filters

While a dynamic world builder holds a component filter or a resource filter, the Hearth world serializer shall extract only the component or resource types that the filter allows.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:103`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:142`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a builder that denies component B and allows only resource R
- **WHEN** an entity with components A and B and resources R and S are extracted
- **THEN** the dynamic world holds component A and resource R only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-134
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-134 fails

### Requirement: HRF-135 World filter semantics

The Hearth world serializer shall treat a world filter as allow-all, deny-all, an allow list or a deny list, allow exactly the types on an allow list or the types missing from a deny list, and remove a type from the list of the opposite rule on each allow or deny call.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_filter.rs:14`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an allow-all filter
- **WHEN** type A is denied, then type B is denied, then type A is allowed
- **THEN** the filter is a deny list holding B only, and A is allowed while B is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-135
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-135 fails

### Requirement: HRF-136 Write a dynamic world into a world

When a dynamic world is written into a world with an entity map, the Hearth world serializer shall spawn one new entity per dynamic entity not yet in the map, record each in the map, insert its components and the resources, and remap every entity reference inside them through the map.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:92`, `crates/bevy_world_serialization/src/dynamic_world.rs:211`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with entities 1 and 2 where component Parent on 2 references 1, and a world that already holds other entities
- **WHEN** the dynamic world is written with an empty entity map
- **THEN** two new entities exist and the Parent component on the second references the first new entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-136
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-136 fails

### Requirement: HRF-137 Entity map leaves other components alone

When a dynamic world is written into a world, the Hearth world serializer shall leave unchanged every component of an existing entity whose type the dynamic world does not hold.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:313`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world entity holding component C that references another entity, and a dynamic world mapped onto that entity without C
- **WHEN** the dynamic world is written
- **THEN** component C still references its original entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-137
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-137 fails

### Requirement: HRF-138 Unregistered types on write

If a dynamic world or world asset holds a component, resource or value type that is not registered or lacks component or resource type data, then the Hearth world serializer shall return a spawn error that names the type.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:110`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world holding a component type that the registry lacks
- **WHEN** the dynamic world is written into a world
- **THEN** an unregistered-component error names the type path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-138
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-138 fails

### Requirement: HRF-139 World serialization format

When a dynamic world is serialized, the Hearth world serializer shall write a RON map with a resources field that maps each resource type path to its value and an entities field that maps each entity identifier to a map whose components field maps each component type path to its value.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:229`, `crates/bevy_world_serialization/src/serde.rs:24`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with resource R and entity 4294967296 holding component Foo
- **WHEN** it is serialized
- **THEN** the RON text has resources with R and entities with key 4294967296 holding components with Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-139
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-139 fails

### Requirement: HRF-140 World deserialization

When world RON text is deserialized with a type registry, the Hearth world serializer shall build a dynamic world whose resources and entities equal those that were serialized.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/serde.rs:221`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the RON text of a dynamic world with one resource and two entities
- **WHEN** it is deserialized and serialized again
- **THEN** the deserialized world has one resource and two entities and the second text equals the first

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-140
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-140 fails

### Requirement: HRF-141 Binary world formats

When a dynamic world is serialized to a non-self-describing binary format or to MessagePack and deserialized with the same format, the Hearth world serializer shall reproduce a dynamic world equal to the source.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/serde.rs:904`, `crates/bevy_world_serialization/src/serde.rs:945`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with two entities and nested components
- **WHEN** it is written to postcard bytes and read back
- **THEN** the read world equals the source

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-141
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-141 fails

### Requirement: HRF-142 World asset

The Hearth world serializer shall hold a world asset as an owned world that can be built from a dynamic world, cloned with a type registry and written into another world with an entity map.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset.rs:23`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with one entity
- **WHEN** a world asset is built from it, cloned and written into a new world
- **THEN** the new world holds an entity with the same components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-142
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-142 fails

### Requirement: HRF-143 World asset loader

When an asset file with extension scn or scn.ron is loaded, the Hearth world serializer shall deserialize it as world RON text into a dynamic world asset and report a loader error for unreadable or malformed text.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_loader.rs:19`.

Host: native: file read through the asset reader host extern; wasm-gc: asset bytes through the bevy_asset reader (opfs_file_read_into_arena for OPFS paths; HTTP fetch is a bevy_asset bridge gap).

#### Scenario: Acceptance

- **GIVEN** a file level.scn.ron holding valid world RON and a file bad.scn holding malformed text
- **WHEN** both are loaded
- **THEN** level.scn.ron yields a dynamic world and bad.scn yields a loader error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-143
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-143 fails

### Requirement: HRF-144 Queued instance spawning

When a world asset or dynamic world is queued for spawning, the Hearth world instance spawner shall return a new instance identifier and spawn the instance, under the given parent for a child spawn, during the first spawner run after the asset has loaded.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:184`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:440`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world asset handle that is still loading
- **WHEN** it is queued for spawning and the spawner system runs before and after the load completes
- **THEN** no entity is spawned before the load and the instance entities exist after it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-144
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-144 fails

### Requirement: HRF-145 Immediate instance spawning

When a world asset or dynamic world is spawned synchronously, the Hearth world instance spawner shall write the instance into the world before returning its instance identifier, or return a spawn error for a missing asset.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:312`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:273`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a loaded dynamic world and an unknown handle
- **WHEN** each is spawned synchronously
- **THEN** the first returns an instance whose entities exist and the second returns a non-existent-world error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-145
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-145 fails

### Requirement: HRF-146 Instance ready event

When a world instance spawned under a parent becomes ready, the Hearth world instance spawner shall trigger one instance-ready event on the parent entity with the instance identifier.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:33`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:543`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an observer of instance-ready events on parent entity P
- **WHEN** a world asset is spawned as a child of P and the spawner runs
- **THEN** the observer sees one event for P with the returned instance identifier and the instance reports ready

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-146
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-146 fails

### Requirement: HRF-147 Instance despawning

When an instance or all instances of a world asset or dynamic world are despawned, the Hearth world instance spawner shall remove every entity of each affected instance from the world and forget the instances.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:218`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:204`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two spawned instances of one world asset
- **WHEN** one instance is despawned and then all instances of the asset are despawned
- **THEN** the first despawn removes only that instance entities and the second removes the rest

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-147
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-147 fails

### Requirement: HRF-148 Unregister an instance

When an instance is unregistered, the Hearth world instance spawner shall forget the instance and keep all of its entities in the world.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:223`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a spawned instance with three entities
- **WHEN** the instance is unregistered
- **THEN** the three entities still exist and the instance is no longer known

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-148
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-148 fails

### Requirement: HRF-149 Respawn after asset change

When a world asset or dynamic world with spawned instances changes, the Hearth world instance spawner shall rewrite each of its instances from the changed asset through the same entity map.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:358`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:388`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a spawned instance of a world asset whose component value is 1
- **WHEN** the asset is modified to value 2 and the spawner runs
- **THEN** the instance entity holds value 2 and no new entity is spawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-149
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-149 fails

### Requirement: HRF-150 World root components

When a world asset root or dynamic world root component is added to an entity, the Hearth world instance spawner shall spawn the referenced world as children of that entity and require transform and visibility components on it.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/components.rs:23`, `crates/bevy_world_serialization/src/components.rs:41`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity given a dynamic world root component for a loaded dynamic world
- **WHEN** the spawner runs
- **THEN** the world entities are children of that entity and the entity has transform and visibility components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-150
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-150 fails

### Requirement: HRF-151 World serialization plugin

When the world serialization plugin is added, the Hearth world serializer shall register the world asset and dynamic world asset types, the world asset loader, the instance spawner resource and the spawner system.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/lib.rs:55`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin
- **WHEN** the world serialization plugin is added
- **THEN** the asset types, the loader for scn files and the spawner resource are present

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-151
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-151 fails
